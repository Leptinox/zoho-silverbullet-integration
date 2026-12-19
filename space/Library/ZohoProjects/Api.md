# Zoho Projects — REST API v3 Client

Paginated Zoho Projects v3 client using SilverBullet v3's `net.proxyFetch`, with defensive normalization for projects, milestones, tasks, and issues (bugs).

```space-lua
-- priority: 70
zoho = zoho or {}
zoho.modules = zoho.modules or {}
zoho.modules.Api = true
zoho.moduleVersions = zoho.moduleVersions or {}
zoho.moduleVersions.Api = "2.2.0"

local function apiBase(dc)
  return "https://projectsapi.zoho." .. (zoho.normalizeDc(dc) or "com") .. "/api/v3"
end

local function isApiUrl(u)
  if type(u) ~= "string" then return false end
  local l = u:lower()
  return l:find("projectsapi%.zoho%.") ~= nil
    or l:find("/api/v%d+/") ~= nil
    or l:find("/restapi/", 1, true) ~= nil
end

local function pickWebUrl(...)
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if type(v) == "string" then
      local u = zoho.trim(v)
      if u:match("^https?://") and not isApiUrl(u) then return u end
    end
  end
  return nil
end

local function extractPortalSlug(v)
  local s = zoho.trim(v)
  if s == "" then return nil end
  if s:match("^https?://") then
    if isApiUrl(s) then return nil end
    local fromUrl = s:match("/portal/([^/#?]+)")
    return (fromUrl and not zoho.isBlank(fromUrl)) and fromUrl or nil
  end
  if not s:find("[%s/:#?]") then return s end
  return nil
end

local function webUrl(dc, portalSlug, projectId, suffix)
  local base = string.format(
    "https://projects.zoho.%s/portal/%s#zp/projects/%s",
    zoho.normalizeDc(dc) or "com", zoho.urlEncode(portalSlug), zoho.urlEncode(projectId)
  )
  if not zoho.isBlank(suffix) then
    return base .. "/" .. tostring(suffix):gsub("^/+", "")
  end
  return base
end

function zoho.apiGet(path, params, opts)
  opts = opts or {}
  local token, err = zoho.getAccessToken({ force = opts.force, now = opts.now })
  if not token then return nil, err end

  local settings = zoho.getSettings()
  local url = apiBase(settings.dataCenter) .. path
  if type(params) == "table" then
    local parts = {}
    for k, v in pairs(params) do
      if v ~= nil and tostring(v) ~= "" then
        parts[#parts + 1] = zoho.urlEncode(k) .. "=" .. zoho.urlEncode(v)
      end
    end
    table.sort(parts)
    if #parts > 0 then url = url .. "?" .. table.concat(parts, "&") end
  end

  zoho.log("info", "GET " .. path, { dc = settings.dataCenter, params = params })
  local res = net.proxyFetch(url, {
    method = "GET",
    headers = { ["Authorization"] = "Bearer " .. token, ["Accept"] = "application/json" },
  })
  if type(res) ~= "table" then
    zoho.log("error", "No response from Zoho Projects", { path = path })
    return nil, "No response from Zoho Projects."
  end

  local data = zoho.jsonDecode(res.body)
  if not res.ok then
    local msg = type(data) == "table" and zoho.firstNonBlank(data.message, data.error_description, data.error)
      or (type(res.body) == "string" and res.body:sub(1, 200)) or ("HTTP " .. tostring(res.status))
    local errText = string.format("Zoho GET %s failed (%s): %s", path, tostring(res.status), tostring(msg))
    zoho.log("error", errText, { path = path, status = res.status })
    return nil, errText
  end
  return data or {}
end

local function extractList(body, keys)
  if type(body) ~= "table" then return {} end
  if zoho.isArray(body) then return body end
  local containers = { body }
  if type(body.data) == "table" then containers[#containers + 1] = body.data end
  if type(body.result) == "table" then containers[#containers + 1] = body.result end
  for _, container in ipairs(containers) do
    for _, k in ipairs(keys) do
      if type(container[k]) == "table" then return container[k] end
    end
  end
  return {}
end

local function hasMore(body, received, perPage)
  if received == 0 then return false end
  local info = type(body) == "table" and (body.page_info or body.pageInfo or body.pagination)
  if type(info) == "table" then
    if info.has_more_pages ~= nil then return info.has_more_pages == true or info.has_more_pages == "true" end
    if info.has_next_page ~= nil then return info.has_next_page == true or info.has_next_page == "true" end
    if info.has_more ~= nil then return info.has_more == true or info.has_more == "true" end
    if info.total_pages and info.page then return tonumber(info.page) < tonumber(info.total_pages) end
  end
  return received >= perPage
end

function zoho.fetchAll(path, keys, opts)
  opts = opts or {}
  local settings = zoho.getSettings()
  local perPage = tonumber(opts.perPage) or settings.perPage or 100
  local maxPages = tonumber(opts.maxPages) or settings.maxPages or 25
  local out, page = zoho.array(), 1

  while page <= maxPages do
    local body, err = zoho.apiGet(path, { page = page, per_page = perPage }, opts)
    if not body then return nil, err end
    local batch = extractList(body, keys)
    local count = 0
    for _, item in ipairs(batch) do
      out[#out + 1] = item
      count = count + 1
    end
    if not hasMore(body, count, perPage) then break end
    page = page + 1
  end
  return out
end

local function fullNameFromParts(v)
  local first = zoho.trim(v.first_name or v.firstName)
  local last = zoho.trim(v.last_name or v.lastName)
  if first ~= "" and last ~= "" then return first .. " " .. last end
  if first ~= "" then return first end
  if last ~= "" then return last end
  return nil
end

local function label(v)
  if type(v) == "table" then
    return zoho.firstNonBlank(
      v.full_name, v.fullName,
      v.display_name, v.displayName, v.displayname,
      v.name, v.title, v.value, v.display_value,
      fullNameFromParts(v),
      v.user_name, v.username, v.email, v.email_id
    ) or ""
  end
  return zoho.trim(v)
end

local function isNumericId(s)
  return type(s) == "string" and s:match("^%d+$") ~= nil and #s >= 5
end

local function userIdOf(v)
  if type(v) == "table" then
    local id = zoho.firstNonBlank(v.zpuid, v.zuid, v.id_string, v.id, v.user_id)
    return id and tostring(id) or nil
  end
  local s = zoho.trim(v)
  if isNumericId(s) then return s end
  return nil
end

local function extractOwnerList(v)
  if type(v) ~= "table" then return nil end
  if zoho.isArray(v) then return v end
  if type(v.owners) == "table" then return extractOwnerList(v.owners) or v.owners end
  if type(v.users) == "table" then return extractOwnerList(v.users) or v.users end
  if type(v.data) == "table" then return extractOwnerList(v.data) or v.data end
  return nil
end

local function singleOwnerName(v, userMap)
  if type(v) == "table" then
    local n = label(v)
    if n ~= "" then return n end
    local uid = userIdOf(v)
    if uid and userMap and userMap[uid] then return userMap[uid] end
    return ""
  end
  local s = zoho.trim(v)
  if s == "" then return "" end
  if isNumericId(s) then
    return (userMap and userMap[s]) or ""
  end
  return s
end

local function owners(v, userMap)
  if v == nil then return "" end
  if type(v) ~= "table" then return singleOwnerName(v, userMap) end
  local list = extractOwnerList(v)
  if list and zoho.isArray(list) then
    local names, seen = {}, {}
    for _, o in ipairs(list) do
      local n = singleOwnerName(o, userMap)
      if n ~= "" and not seen[n] then
        seen[n] = true
        names[#names + 1] = n
      end
    end
    return table.concat(names, ", ")
  end
  return singleOwnerName(v, userMap)
end

local function firstOwners(userMap, ...)
  for i = 1, select("#", ...) do
    local res = owners(select(i, ...), userMap)
    if res ~= "" then return res end
  end
  return ""
end

local function hasUnresolvedOwner(...)
  local anyResolved = false
  local anyUnresolvedId = false
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if v ~= nil then
      if type(v) == "table" then
        local list = extractOwnerList(v)
        if list and zoho.isArray(list) then
          local listHasId = false
          for _, o in ipairs(list) do
            if singleOwnerName(o, nil) ~= "" then
              anyResolved = true
            elseif userIdOf(o) ~= nil then
              listHasId = true
            end
          end
          if listHasId then return true end
        else
          if singleOwnerName(v, nil) ~= "" then
            anyResolved = true
          elseif userIdOf(v) ~= nil then
            anyUnresolvedId = true
          end
        end
      else
        local s = zoho.trim(v)
        if s ~= "" then
          if isNumericId(s) then anyUnresolvedId = true else anyResolved = true end
        end
      end
    end
  end
  return anyUnresolvedId and not anyResolved
end

local function parsePercent(...)
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if type(v) == "table" then
      v = zoho.firstNonBlank(v.value, v.percent, v.percentage, v.display_value)
    end
    if type(v) == "number" then
      if v == v and v ~= math.huge and v ~= -math.huge then
        return math.max(0, math.min(100, math.floor(v + 0.5)))
      end
    elseif type(v) == "string" then
      local s = zoho.trim(v):gsub("%%$", "")
      local n = tonumber(s)
      if n then
        return math.max(0, math.min(100, math.floor(n + 0.5)))
      end
    end
  end
  return nil
end

local function percentFromCounts(raw)
  if type(raw) ~= "table" then return nil end
  local tc = type(raw.task_count) == "table" and raw.task_count
    or (type(raw.tasks_count) == "table" and raw.tasks_count or nil)
  if tc then
    local closedCount = tonumber(tc.closed or tc.completed)
    local openCount = tonumber(tc.open)
    local totalCount = tonumber(tc.total) or ((closedCount and openCount) and (closedCount + openCount) or nil)
    if closedCount and totalCount and totalCount > 0 then
      return math.max(0, math.min(100, math.floor((closedCount * 100 / totalCount) + 0.5)))
    end
  end
  local closedFlat = tonumber(raw.closed_tasks_count or raw.completed_tasks_count)
  local openFlat = tonumber(raw.open_tasks_count)
  local totalFlat = tonumber(raw.total_tasks_count) or ((closedFlat and openFlat) and (closedFlat + openFlat) or nil)
  if closedFlat and totalFlat and totalFlat > 0 then
    return math.max(0, math.min(100, math.floor((closedFlat * 100 / totalFlat) + 0.5)))
  end
  return nil
end

local function entityId(v)
  if type(v) == "table" then
    local id = zoho.firstNonBlank(v.id_string, v.id)
    return id and tostring(id) or ""
  end
  return zoho.trim(v)
end

local function extractTags(rawTags)
  local out = zoho.array()
  if type(rawTags) ~= "table" then
    local s = zoho.trim(rawTags)
    if s ~= "" then out[#out + 1] = s end
    return out
  end
  local seen = {}
  local count = zoho.len(rawTags)
  for i = 1, count do
    local item = rawTags[i]
    local name = type(item) == "table"
      and (zoho.firstNonBlank(item.name, item.tag_name, item.value, item.label) or "")
      or zoho.trim(item)
    if name ~= "" and not seen[name] then
      seen[name] = true
      out[#out + 1] = name
    end
  end
  return out
end

local function extractCustomFields(rawCf)
  local out = {}
  if type(rawCf) ~= "table" then return out end
  if zoho.isArray(rawCf) then
    for i = 1, zoho.len(rawCf) do
      local item = rawCf[i]
      if type(item) == "table" then
        local k = zoho.firstNonBlank(item.label_name, item.column_name, item.name, item.field_name)
        local v = type(item.value) == "table" and label(item.value) or zoho.trim(item.value)
        if k and v ~= "" then out[tostring(k)] = v end
      end
    end
  else
    for k, v in pairs(rawCf) do
      local val = type(v) == "table" and label(v) or zoho.trim(v)
      if val ~= "" then out[tostring(k)] = val end
    end
  end
  return out
end

local function userIsClientObj(u)
  if type(u) ~= "table" then return false end
  if u.is_client_user == true or u.is_client_user == "true" or u.is_client == true then return true end
  local role = zoho.trim(label(u.role) ~= "" and label(u.role) or u.role_name):lower()
  if role:find("client", 1, true) or role:find("customer", 1, true) then return true end
  if u.client_company ~= nil and zoho.trim(label(u.client_company)) ~= "" then return true end
  return false
end

local function extractOwnerMeta(userMetaMap, ...)
  local emails, seenEmail = {}, {}
  local isClient = false
  local function inspectOne(v)
    if type(v) == "table" then
      local em = zoho.firstNonBlank(v.email, v.email_id, v.mail)
      if em and not seenEmail[em] then
        seenEmail[em] = true
        emails[#emails + 1] = tostring(em)
      end
      if userIsClientObj(v) then isClient = true end
      local uid = userIdOf(v)
      if uid and userMetaMap and userMetaMap[uid] then
        local m = userMetaMap[uid]
        if m.email and m.email ~= "" and not seenEmail[m.email] then
          seenEmail[m.email] = true
          emails[#emails + 1] = m.email
        end
        if m.isClient then isClient = true end
      end
    else
      local s = zoho.trim(v)
      if s ~= "" then
        if s:find("@", 1, true) and not seenEmail[s] then
          seenEmail[s] = true
          emails[#emails + 1] = s
        elseif isNumericId(s) and userMetaMap and userMetaMap[s] then
          local m = userMetaMap[s]
          if m.email and m.email ~= "" and not seenEmail[m.email] then
            seenEmail[m.email] = true
            emails[#emails + 1] = m.email
          end
          if m.isClient then isClient = true end
        end
      end
    end
  end

  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if v ~= nil then
      if type(v) == "table" then
        local list = extractOwnerList(v)
        if list and zoho.isArray(list) then
          for j = 1, zoho.len(list) do inspectOne(list[j]) end
        else
          inspectOne(v)
        end
      else
        inspectOne(v)
      end
    end
  end
  return table.concat(emails, ", "), isClient
end

local function statusInfo(raw)
  local st = raw.status
  local name = label(st)
  if name == "" then name = zoho.firstNonBlank(raw.status_name, "Open") end
  local closed = raw.completed == true or raw.is_completed == true
  if type(st) == "table" and st.is_closed_type ~= nil then
    closed = st.is_closed_type == true or st.is_closed_type == "true"
  elseif not closed then
    local l = name:lower()
    closed = (l == "closed" or l == "completed" or l == "done" or l == "resolved" or l == "fixed")
  end
  return name, closed
end

local function normProject(raw, dc, portalId, projectId, portalSlug, userMap)
  local p = (type(raw.project) == "table" and raw.project)
    or (type(raw.projects) == "table" and raw.projects[1]) or raw
  local status = statusInfo(p)
  local slug = zoho.firstNonBlank(portalSlug, portalId)
  return {
    id = tostring(p.id_string or p.id or projectId),
    portalId = tostring(portalId),
    name = zoho.firstNonBlank(p.name, "Project " .. tostring(projectId)),
    description = zoho.cleanDescription(p.description or p.overview or ""),
    status = status,
    percentComplete = parsePercent(
      p.percent_complete, p.completion_percentage, p.completed_percentage,
      p.percentage_completion, p.percentage, p.percent
    ) or 0,
    startDate = zoho.trim(p.start_date),
    endDate = zoho.trim(p.end_date),
    owner = firstOwners(userMap, p.owner, p.owner_name, p.owner_zpuid, p.owner_id),
    url = pickWebUrl(
      p.web_url,
      type(p.link) == "table" and type(p.link.web) == "table" and p.link.web.url or nil,
      webUrl(dc, slug, projectId, "")
    ),
  }
end

local function normMilestone(raw, dc, portalId, projectId, portalSlug, userMap)
  local id = tostring(raw.id_string or raw.id or "")
  local status, closed = statusInfo(raw)
  local flag = zoho.trim(raw.flag):lower()
  if flag == "completed" then closed = true end
  local slug = zoho.firstNonBlank(portalSlug, portalId)
  local pct = parsePercent(
    raw.completion_percentage, raw.completed_percentage, raw.percent_complete,
    raw.percentage_completion, raw.percentage, raw.percent, raw.progress, raw.completed_percent
  )
  if pct == nil or (pct == 0 and not closed) then
    local fromCounts = percentFromCounts(raw)
    if fromCounts ~= nil then pct = fromCounts end
  end
  if pct == nil then pct = closed and 100 or 0 end
  return {
    id = id,
    name = zoho.firstNonBlank(raw.name, "Milestone " .. id),
    status = status,
    completed = closed,
    startDate = zoho.trim(raw.start_date),
    dueDate = zoho.trim(raw.end_date or raw.due_date),
    completedAt = zoho.trim(raw.completed_on or raw.completed_time or (closed and raw.last_updated_time or "")),
    percentComplete = pct,
    owner = firstOwners(
      userMap,
      raw.owner, raw.owner_name, raw.owners, raw.owner_info, raw.owner_details,
      raw.assignee, raw.responsible_person, raw.owner_zpuid, raw.owner_id
    ),
    url = pickWebUrl(raw.web_url, webUrl(dc, slug, projectId, "milestones/" .. id)),
  }
end

local HTML_ENTITIES = {
  nbsp = " ", lt = "<", gt = ">", quot = '"', apos = "'", ["#39"] = "'",
}

function zoho.cleanDescription(v)
  if type(v) ~= "string" then return "" end
  local s = v:gsub("\r\n", "\n"):gsub("\r", "\n")
  s = s:gsub("<%s*[bB][rR]%s*/?%s*>", "\n")
  s = s:gsub("</%s*[pP]%s*>", "\n")
  s = s:gsub("</%s*[dD][iI][vV]%s*>", "\n")
  s = s:gsub("</%s*[tT][rR]%s*>", "\n")
  s = s:gsub("</%s*[hH][1-6]%s*>", "\n")
  s = s:gsub("<%s*[lL][iI][^>]*>", "- ")
  s = s:gsub("</%s*[lL][iI]%s*>", "\n")
  s = s:gsub("</?%a[^>]*>", "")
  s = s:gsub("&([%w#]+);", function(ent)
    local lower = ent:lower()
    if HTML_ENTITIES[lower] then return HTML_ENTITIES[lower] end
    local num = lower:match("^#(%d+)$")
    if num then
      local n = tonumber(num)
      if n and n >= 32 and n <= 126 then return string.char(n) end
    end
    return "&" .. ent .. ";"
  end)
  s = s:gsub("&[aA][mM][pP];", "&")
  local lines = {}
  for line in (s .. "\n"):gmatch("(.-)\n") do
    local t = line:gsub("[ \t]+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if t ~= "" then lines[#lines + 1] = t end
  end
  return table.concat(lines, "\n")
end

local function normTask(raw, dc, portalId, projectId, portalSlug, userMap, userMetaMap)
  local id = tostring(raw.id_string or raw.id or "")
  local status, closed = statusInfo(raw)
  local pct = parsePercent(
    raw.percent_complete, raw.completion_percentage, raw.percentage_completion,
    raw.completed_percentage, raw.percentage, raw.percent
  ) or (closed and 100 or 0)
  local rawDesc = raw.description or raw.desc or (type(raw.details) == "table" and raw.details.description) or ""
  local slug = zoho.firstNonBlank(portalSlug, portalId)
  local tl = type(raw.tasklist) == "table" and raw.tasklist or nil
  local msObj = raw.milestone or raw.phase or (tl and (tl.milestone or tl.phase)) or nil
  local milestoneId = zoho.firstNonBlank(
    entityId(raw.milestone),
    entityId(raw.phase),
    zoho.trim(raw.milestone_id),
    zoho.trim(raw.phase_id),
    tl and entityId(tl.milestone) or "",
    tl and entityId(tl.phase) or "",
    tl and zoho.trim(tl.milestone_id or tl.phase_id) or ""
  ) or ""
  local tasklistId = zoho.firstNonBlank(
    entityId(raw.tasklist),
    zoho.trim(raw.tasklist_id)
  ) or ""
  local tasklistName = label(raw.tasklist)
  local ownerEmail, isClientAssignee = extractOwnerMeta(
    userMetaMap,
    type(raw.owners_and_work) == "table" and raw.owners_and_work.owners or nil,
    raw.owners_and_work,
    raw.owners,
    type(raw.details) == "table" and raw.details.owners or nil,
    raw.assignee,
    raw.assignees,
    raw.owner,
    raw.owner_name,
    raw.person_responsible,
    raw.owner_zpuid,
    raw.owner_id
  )
  return {
    id = id,
    name = zoho.firstNonBlank(raw.name, "Task " .. id),
    description = zoho.cleanDescription(rawDesc),
    status = status,
    completed = closed or pct >= 100,
    priority = zoho.firstNonBlank(label(raw.priority), "None"),
    startDate = zoho.trim(raw.start_date),
    dueDate = zoho.trim(raw.end_date or raw.due_date),
    completedAt = zoho.trim(raw.completed_time or raw.completed_on or (closed and raw.last_updated_time or "")),
    percentComplete = pct,
    assignee = firstOwners(
      userMap,
      type(raw.owners_and_work) == "table" and raw.owners_and_work.owners or nil,
      raw.owners_and_work,
      raw.owners,
      type(raw.details) == "table" and raw.details.owners or nil,
      raw.assignee,
      raw.assignees,
      raw.owner,
      raw.owner_name,
      raw.person_responsible,
      raw.owner_zpuid,
      raw.owner_id
    ),
    assigneeEmail = ownerEmail,
    isClientAssignee = isClientAssignee,
    milestone = label(msObj or raw.tasklist),
    milestoneId = milestoneId,
    tasklist = tasklistName,
    tasklistId = tasklistId,
    tags = extractTags(raw.tags),
    customFields = extractCustomFields(raw.custom_fields or raw.customFields),
    url = pickWebUrl(raw.web_url, webUrl(dc, slug, projectId, "tasks/" .. id)),
  }
end

local function normIssue(raw, dc, portalId, projectId, portalSlug, userMap)
  local id = tostring(raw.id_string or raw.id or "")
  local status, closed = statusInfo(raw)
  local slug = zoho.firstNonBlank(portalSlug, portalId)
  local rawDesc = raw.description or raw.desc or (type(raw.details) == "table" and raw.details.description) or ""
  local msObj = raw.milestone or raw.associated_milestone or raw.phase
  local taskObj = raw.task or raw.associated_task
  return {
    id = id,
    title = zoho.firstNonBlank(raw.title, raw.name, "Issue " .. id),
    description = zoho.cleanDescription(rawDesc),
    severity = zoho.firstNonBlank(label(raw.severity), "Normal"),
    status = status,
    isOpen = not closed,
    dueDate = zoho.trim(raw.due_date or raw.end_date),
    createdDate = zoho.trim(raw.created_time or raw.created_date),
    assignee = firstOwners(
      userMap,
      raw.assignee, raw.assignee_name, raw.owners,
      type(raw.owners_and_work) == "table" and raw.owners_and_work.owners or nil,
      raw.owner, raw.owner_name, raw.assignee_zpuid, raw.assignee_id
    ),
    milestone = label(msObj),
    milestoneId = zoho.firstNonBlank(
      entityId(raw.milestone), entityId(raw.associated_milestone), entityId(raw.phase),
      zoho.trim(raw.milestone_id), zoho.trim(raw.associated_milestone_id)
    ) or "",
    module = label(raw.module),
    taskId = zoho.firstNonBlank(
      entityId(raw.task), entityId(raw.associated_task), zoho.trim(raw.task_id)
    ) or "",
    taskName = label(taskObj),
    tags = extractTags(raw.tags),
    url = pickWebUrl(raw.web_url, webUrl(dc, slug, projectId, "bugs/" .. id)),
  }
end

local function firstPortalSlug(...)
  for i = 1, select("#", ...) do
    local slug = extractPortalSlug(select(i, ...))
    if slug then return slug end
  end
  return nil
end

local function slugFromPortalObj(item)
  if type(item) ~= "table" then return nil end
  local linkWeb = type(item.link) == "table"
    and ((type(item.link.web) == "table" and item.link.web.url) or (type(item.link.portal) == "table" and item.link.portal.url))
    or (type(item.link) == "string" and item.link or nil)
  return firstPortalSlug(item.portal_url, linkWeb, item.web_url, item.portal_name, item.name)
end

local function slugFromProjectObj(raw)
  if type(raw) ~= "table" then return nil end
  local p = (type(raw.project) == "table" and raw.project)
    or (type(raw.projects) == "table" and raw.projects[1]) or raw
  if type(p) ~= "table" then return nil end
  local linkWeb = type(p.link) == "table" and type(p.link.web) == "table" and p.link.web.url or nil
  return firstPortalSlug(p.portal_url, p.web_url, linkWeb, p.portal_name)
end

function zoho.resolvePortalSlug(portalId, opts, rawProj)
  opts = opts or {}
  local pid = tostring(portalId or "")
  if pid == "" then return "" end

  local explicit = extractPortalSlug(opts.portalName)
  if explicit then return explicit end

  local settings = zoho.getSettings()
  if not zoho.isBlank(settings.defaultPortalName)
    and (zoho.isBlank(settings.defaultPortalId) or pid == tostring(settings.defaultPortalId)) then
    local cfgSlug = extractPortalSlug(settings.defaultPortalName)
    if cfgSlug then return cfgSlug end
  end

  local fromProj = slugFromProjectObj(rawProj)
  if fromProj then return fromProj end

  local rawCache = zoho.jsonDecode(zoho.storeGet(zoho.KEYS.portalSlugs))
  local cache = {}
  if type(rawCache) == "table" then
    for k, v in pairs(rawCache) do
      if type(v) == "string" and not zoho.isBlank(v) then cache[tostring(k)] = v end
    end
  end
  if cache[pid] then return cache[pid] end

  if opts.resolvePortal ~= false then
    local body, err = zoho.apiGet("/portals", nil, opts)
    if body then
      local portals = extractList(body, { "portals" })
      local updated = false
      for _, item in ipairs(portals) do
        if type(item) == "table" then
          local id = tostring(item.id_string or item.id or "")
          local slug = slugFromPortalObj(item)
          if id ~= "" and slug then
            cache[id] = slug
            updated = true
          end
        end
      end
      if updated then
        zoho.storeSet(zoho.KEYS.portalSlugs, zoho.jsonEncode(cache))
      end
    elseif err then
      zoho.log("warn", "Could not resolve portal slug; falling back to portalId", { portalId = pid, err = err })
    end
  end

  return cache[pid] or pid
end

local function buildUserMap(rawUsers)
  local map, meta = {}, {}
  for _, u in ipairs(rawUsers or {}) do
    if type(u) == "table" then
      local name = label(u)
      local em = zoho.firstNonBlank(u.email, u.email_id, u.mail) or ""
      local isClient = userIsClientObj(u)
      for _, k in ipairs({ "zpuid", "zuid", "id_string", "id", "user_id" }) do
        local id = u[k]
        if id ~= nil and zoho.trim(id) ~= "" then
          local sid = tostring(id)
          if name ~= "" then map[sid] = name end
          meta[sid] = { name = name, email = tostring(em), isClient = isClient }
        end
      end
    end
  end
  return map, meta
end

local function needsUserLookup(rawProj, rawMs, rawTasks, rawIssues)
  local p = (type(rawProj.project) == "table" and rawProj.project)
    or (type(rawProj.projects) == "table" and rawProj.projects[1]) or rawProj
  if type(p) == "table" and hasUnresolvedOwner(p.owner, p.owner_name, p.owner_zpuid, p.owner_id) then
    return true
  end
  for _, m in ipairs(rawMs or {}) do
    if type(m) == "table" and hasUnresolvedOwner(
      m.owner, m.owner_name, m.owners, m.owner_info, m.owner_details,
      m.assignee, m.responsible_person, m.owner_zpuid, m.owner_id
    ) then
      return true
    end
  end
  for _, t in ipairs(rawTasks or {}) do
    if type(t) == "table" and hasUnresolvedOwner(
      type(t.owners_and_work) == "table" and t.owners_and_work.owners or nil,
      t.owners_and_work, t.owners,
      type(t.details) == "table" and t.details.owners or nil,
      t.assignee, t.assignees, t.owner, t.owner_name, t.person_responsible,
      t.owner_zpuid, t.owner_id
    ) then
      return true
    end
  end
  for _, b in ipairs(rawIssues or {}) do
    if type(b) == "table" and hasUnresolvedOwner(
      b.assignee, b.assignee_name, b.owners,
      type(b.owners_and_work) == "table" and b.owners_and_work.owners or nil,
      b.owner, b.owner_name, b.assignee_zpuid, b.assignee_id
    ) then
      return true
    end
  end
  return false
end

local function applyMilestoneTaskProgress(milestones, tasks, tasklistToMs)
  if #milestones == 0 or #tasks == 0 then return end
  local byId, byName, nameCount, nameById = {}, {}, {}, {}
  for _, m in ipairs(milestones) do
    if m.id ~= "" then
      byId[m.id] = { sum = 0, count = 0 }
      nameById[m.id] = m.name
    end
    local key = zoho.trim(m.name):lower()
    if key ~= "" then
      nameCount[key] = (nameCount[key] or 0) + 1
      byName[key] = { sum = 0, count = 0 }
    end
  end

  for _, t in ipairs(tasks) do
    local tPct = t.completed and 100 or (tonumber(t.percentComplete) or 0)
    local msId = t.milestoneId or ""
    if msId == "" and tasklistToMs and t.tasklistId and t.tasklistId ~= "" then
      msId = tasklistToMs[t.tasklistId] or ""
      if msId ~= "" then t.milestoneId = msId end
    end
    if msId ~= "" and nameById[msId] and (zoho.isBlank(t.milestone) or t.milestone == t.tasklist) then
      t.milestone = nameById[msId]
    end
    if msId ~= "" and byId[msId] then
      byId[msId].sum = byId[msId].sum + tPct
      byId[msId].count = byId[msId].count + 1
    else
      local mKey = zoho.trim(t.milestone):lower()
      if mKey ~= "" and nameCount[mKey] == 1 and byName[mKey] then
        byName[mKey].sum = byName[mKey].sum + tPct
        byName[mKey].count = byName[mKey].count + 1
      end
    end
  end

  for _, m in ipairs(milestones) do
    if not m.completed and (tonumber(m.percentComplete) or 0) == 0 then
      local agg = (m.id ~= "" and byId[m.id] and byId[m.id].count > 0) and byId[m.id]
        or (byName[zoho.trim(m.name):lower()])
      if agg and agg.count > 0 then
        m.percentComplete = math.max(0, math.min(100, math.floor((agg.sum / agg.count) + 0.5)))
      end
    end
  end
end

function zoho.fetchProjectBundle(projectId, portalId, opts)
  opts = opts or {}
  local dc = zoho.getSettings().dataCenter
  local base = string.format("/portal/%s/projects/%s", zoho.urlEncode(portalId), zoho.urlEncode(projectId))

  local rawProj, err = zoho.apiGet(base, nil, opts)
  if not rawProj then return nil, err end

  local rawMs, errMs = zoho.fetchAll(base .. "/milestones", { "milestones", "phases" }, opts)
  if not rawMs then return nil, errMs end

  local rawTasks, errTasks = zoho.fetchAll(base .. "/tasks", { "tasks" }, opts)
  if not rawTasks then return nil, errTasks end

  local rawIssues, errIssues = zoho.fetchAll(base .. "/bugs", { "bugs", "issues" }, opts)
  local warnings = zoho.array()
  if not rawIssues then
    rawIssues = {}
    local warnMsg = "Issues skipped: " .. tostring(errIssues)
    zoho.log("warn", warnMsg)
    warnings[#warnings + 1] = warnMsg
  end

  local userMap, userMetaMap = nil, nil
  if needsUserLookup(rawProj, rawMs, rawTasks, rawIssues) then
    local rawUsers, errUsers = zoho.fetchAll(base .. "/users", { "users" }, opts)
    if rawUsers then
      userMap, userMetaMap = buildUserMap(rawUsers)
    elseif errUsers then
      zoho.log("warn", "Could not fetch project users for owner resolution", { err = errUsers })
    end
  end

  local portalSlug = zoho.resolvePortalSlug(portalId, opts, rawProj)

  local milestones, tasks, issues = zoho.array(), zoho.array(), zoho.array()
  for _, m in ipairs(rawMs) do milestones[#milestones + 1] = normMilestone(m, dc, portalId, projectId, portalSlug, userMap) end
  for _, t in ipairs(rawTasks) do tasks[#tasks + 1] = normTask(t, dc, portalId, projectId, portalSlug, userMap, userMetaMap) end
  for _, b in ipairs(rawIssues) do issues[#issues + 1] = normIssue(b, dc, portalId, projectId, portalSlug, userMap) end

  -- If any open milestone still has 0% progress and tasks only reference tasklists (no milestoneId),
  -- fetch tasklists once to map tasklistId -> milestoneId before rolling up task progress.
  local needZeroMsCheck, hasUnmappedTasklist = false, false
  for _, m in ipairs(milestones) do
    if not m.completed and (tonumber(m.percentComplete) or 0) == 0 then
      needZeroMsCheck = true
      break
    end
  end
  if needZeroMsCheck then
    for _, t in ipairs(tasks) do
      if (t.milestoneId == nil or t.milestoneId == "") and t.tasklistId and t.tasklistId ~= "" then
        hasUnmappedTasklist = true
        break
      end
    end
  end

  local tasklistToMs = nil
  if needZeroMsCheck and hasUnmappedTasklist then
    local rawTasklists, errTl = zoho.fetchAll(base .. "/tasklists", { "tasklists" }, opts)
    if rawTasklists then
      tasklistToMs = {}
      for _, tl in ipairs(rawTasklists) do
        if type(tl) == "table" then
          local tlId = entityId(tl)
          local msId = zoho.firstNonBlank(
            entityId(tl.milestone),
            entityId(tl.phase),
            zoho.trim(tl.milestone_id or tl.phase_id)
          )
          if tlId ~= "" and msId and msId ~= "" then
            tasklistToMs[tlId] = msId
          end
        end
      end
    elseif errTl then
      zoho.log("warn", "Could not fetch tasklists for milestone progress rollup", { err = errTl })
    end
  end

  applyMilestoneTaskProgress(milestones, tasks, tasklistToMs)

  return {
    project = normProject(rawProj, dc, portalId, projectId, portalSlug, userMap),
    milestones = milestones,
    tasks = tasks,
    issues = issues,
    warnings = warnings,
  }
end

local function sortedKeys(tbl)
  local keys = zoho.array()
  if type(tbl) ~= "table" then return keys end
  for k in pairs(tbl) do keys[#keys + 1] = tostring(k) end
  table.sort(keys)
  return keys
end

local function pickFields(tbl, fields)
  local out = {}
  if type(tbl) ~= "table" then return out end
  for _, k in ipairs(fields) do
    if tbl[k] ~= nil then out[k] = tbl[k] end
  end
  return out
end

-- Read-only live inspection helper: fetches one page of raw Zoho v3 responses and
-- logs exact keys + owner/progress sub-objects alongside parsed output for debugging.
function zoho.inspectProjectRaw(projectId, portalId, opts)
  opts = opts or {}
  local dc = zoho.getSettings().dataCenter
  local base = string.format("/portal/%s/projects/%s", zoho.urlEncode(portalId), zoho.urlEncode(projectId))

  local rawProj, errProj = zoho.apiGet(base, nil, opts)
  if not rawProj then return nil, errProj end

  local rawMsBody, errMs = zoho.apiGet(base .. "/milestones", { page = 1, per_page = 5 }, opts)
  local rawTaskBody, errTasks = zoho.apiGet(base .. "/tasks", { page = 1, per_page = 5 }, opts)
  local rawUsersBody, errUsers = zoho.apiGet(base .. "/users", { page = 1, per_page = 5 }, opts)
  local rawTlBody, errTl = zoho.apiGet(base .. "/tasklists", { page = 1, per_page = 5 }, opts)

  local projObj = (type(rawProj.project) == "table" and rawProj.project)
    or (type(rawProj.projects) == "table" and rawProj.projects[1]) or rawProj
  local msList = rawMsBody and extractList(rawMsBody, { "milestones", "phases" }) or {}
  local taskList = rawTaskBody and extractList(rawTaskBody, { "tasks" }) or {}
  local userList = rawUsersBody and extractList(rawUsersBody, { "users" }) or {}
  local tlList = rawTlBody and extractList(rawTlBody, { "tasklists" }) or {}
  local userMap, userMetaMap = nil, nil
  if zoho.len(userList) > 0 then userMap, userMetaMap = buildUserMap(userList) end

  local firstMs = msList[1]
  local firstTask = taskList[1]
  local firstTl = tlList[1]

  local report = {
    version = zoho.VERSION or "unknown",
    moduleVersions = zoho.moduleVersions or {},
    dc = dc,
    portalId = tostring(portalId),
    projectId = tostring(projectId),
    project = {
      keys = sortedKeys(projObj),
      ownerProgressFields = pickFields(projObj, {
        "owner", "owner_name", "owner_zpuid", "owner_id",
        "completion_percentage", "completed_percentage", "percent_complete",
        "percentage", "task_count", "tasks_count",
      }),
      parsed = normProject(rawProj, dc, portalId, projectId, portalId, userMap),
    },
    milestones = {
      error = errMs,
      topKeys = sortedKeys(rawMsBody),
      sampleCount = zoho.len(msList),
      firstKeys = sortedKeys(firstMs),
      firstOwnerProgressFields = pickFields(firstMs, {
        "id", "id_string", "name", "status", "flag", "is_completed", "completed",
        "owner", "owner_name", "owners", "owners_and_work", "owner_info", "owner_details",
        "phase_owner", "milestone_owner", "assignee", "assigned_to", "responsible_person",
        "owner_zpuid", "owner_id",
        "completion_percentage", "completed_percentage", "percent_complete",
        "percentage_completion", "percentage", "percent", "progress",
        "task_count", "tasks_count", "closed_tasks_count", "open_tasks_count", "total_tasks_count",
      }),
      firstParsed = type(firstMs) == "table" and normMilestone(firstMs, dc, portalId, projectId, portalId, userMap) or nil,
    },
    tasks = {
      error = errTasks,
      topKeys = sortedKeys(rawTaskBody),
      sampleCount = zoho.len(taskList),
      firstKeys = sortedKeys(firstTask),
      firstOwnerProgressFields = pickFields(firstTask, {
        "id", "id_string", "name", "status", "completed", "is_completed",
        "owners_and_work", "owners", "task_owners", "details", "assignee", "assignees",
        "assignee_name", "assigned_to", "owner", "owner_name", "owner_info", "owner_details",
        "users", "person_responsible", "responsible", "owner_zpuid", "owner_id",
        "completion_percentage", "completed_percentage", "percent_complete", "percentage",
        "milestone", "milestone_id", "phase", "phase_id", "tasklist", "tasklist_id",
      }),
      firstParsed = type(firstTask) == "table" and normTask(firstTask, dc, portalId, projectId, portalId, userMap, userMetaMap) or nil,
    },
    usersProbe = {
      ok = rawUsersBody ~= nil,
      error = errUsers,
      sampleCount = zoho.len(userList),
      firstKeys = sortedKeys(userList[1]),
    },
    tasklistsProbe = {
      ok = rawTlBody ~= nil,
      error = errTl,
      sampleCount = zoho.len(tlList),
      firstKeys = sortedKeys(firstTl),
      firstLinkFields = pickFields(firstTl, { "id", "id_string", "name", "milestone", "milestone_id", "phase", "phase_id" }),
    },
  }

  zoho.log("info", "Raw API inspection", report)
  return report
end
```
