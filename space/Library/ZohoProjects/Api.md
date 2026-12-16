# Zoho Projects — REST API v3 Client

Paginated Zoho Projects v3 client using SilverBullet v3's `net.proxyFetch`, with defensive normalization for projects, milestones, tasks, and issues (bugs).

```space-lua
-- priority: 70
zoho = zoho or {}
zoho.modules = zoho.modules or {}
zoho.modules.Api = true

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

local function label(v)
  if type(v) == "table" then
    return zoho.firstNonBlank(v.name, v.title, v.value, v.display_value, v.full_name) or ""
  end
  return zoho.trim(v)
end

local function owners(v)
  if type(v) ~= "table" then return zoho.trim(v) end
  if zoho.isArray(v) then
    local names = {}
    for _, o in ipairs(v) do
      local n = label(o)
      if n ~= "" then names[#names + 1] = n end
    end
    return table.concat(names, ", ")
  end
  return label(v)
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

local function normProject(raw, dc, portalId, projectId, portalSlug)
  local p = (type(raw.project) == "table" and raw.project)
    or (type(raw.projects) == "table" and raw.projects[1]) or raw
  local status = statusInfo(p)
  local slug = zoho.firstNonBlank(portalSlug, portalId)
  return {
    id = tostring(p.id_string or p.id or projectId),
    portalId = tostring(portalId),
    name = zoho.firstNonBlank(p.name, "Project " .. tostring(projectId)),
    status = status,
    percentComplete = math.floor(tonumber(p.percent_complete or p.completion_percentage) or 0),
    startDate = zoho.trim(p.start_date),
    endDate = zoho.trim(p.end_date),
    owner = owners(p.owner or p.owner_name),
    url = pickWebUrl(
      p.web_url,
      type(p.link) == "table" and type(p.link.web) == "table" and p.link.web.url or nil,
      webUrl(dc, slug, projectId, "")
    ),
  }
end

local function normMilestone(raw, dc, portalId, projectId, portalSlug)
  local id = tostring(raw.id_string or raw.id or "")
  local status, closed = statusInfo(raw)
  local flag = zoho.trim(raw.flag):lower()
  if flag == "completed" then closed = true end
  local slug = zoho.firstNonBlank(portalSlug, portalId)
  return {
    id = id,
    name = zoho.firstNonBlank(raw.name, "Milestone " .. id),
    status = status,
    completed = closed,
    dueDate = zoho.trim(raw.end_date or raw.due_date),
    completedAt = zoho.trim(raw.completed_on or raw.completed_time or (closed and raw.last_updated_time or "")),
    percentComplete = math.floor(tonumber(raw.percent_complete) or (closed and 100 or 0)),
    owner = owners(raw.owner or raw.owner_name),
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

local function normTask(raw, dc, portalId, projectId, portalSlug)
  local id = tostring(raw.id_string or raw.id or "")
  local status, closed = statusInfo(raw)
  local pct = math.floor(tonumber(raw.percent_complete) or (closed and 100 or 0))
  local rawDesc = raw.description or raw.desc or (type(raw.details) == "table" and raw.details.description) or ""
  local slug = zoho.firstNonBlank(portalSlug, portalId)
  return {
    id = id,
    name = zoho.firstNonBlank(raw.name, "Task " .. id),
    description = zoho.cleanDescription(rawDesc),
    status = status,
    completed = closed or pct >= 100,
    priority = zoho.firstNonBlank(label(raw.priority), "None"),
    dueDate = zoho.trim(raw.end_date or raw.due_date),
    completedAt = zoho.trim(raw.completed_time or raw.completed_on or (closed and raw.last_updated_time or "")),
    percentComplete = pct,
    assignee = owners(raw.details and raw.details.owners or raw.owners or raw.person_responsible),
    milestone = label(raw.milestone or raw.tasklist),
    url = pickWebUrl(raw.web_url, webUrl(dc, slug, projectId, "tasks/" .. id)),
  }
end

local function normIssue(raw, dc, portalId, projectId, portalSlug)
  local id = tostring(raw.id_string or raw.id or "")
  local status, closed = statusInfo(raw)
  local slug = zoho.firstNonBlank(portalSlug, portalId)
  return {
    id = id,
    title = zoho.firstNonBlank(raw.title, raw.name, "Issue " .. id),
    severity = zoho.firstNonBlank(label(raw.severity), "Normal"),
    status = status,
    isOpen = not closed,
    dueDate = zoho.trim(raw.due_date or raw.end_date),
    createdDate = zoho.trim(raw.created_time or raw.created_date),
    assignee = owners(raw.assignee or raw.assignee_name),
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

function zoho.fetchProjectBundle(projectId, portalId, opts)
  opts = opts or {}
  local dc = zoho.getSettings().dataCenter
  local base = string.format("/portal/%s/projects/%s", zoho.urlEncode(portalId), zoho.urlEncode(projectId))

  local rawProj, err = zoho.apiGet(base, nil, opts)
  if not rawProj then return nil, err end

  local rawMs, errMs = zoho.fetchAll(base .. "/milestones", { "milestones" }, opts)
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

  local portalSlug = zoho.resolvePortalSlug(portalId, opts, rawProj)

  local milestones, tasks, issues = zoho.array(), zoho.array(), zoho.array()
  for _, m in ipairs(rawMs) do milestones[#milestones + 1] = normMilestone(m, dc, portalId, projectId, portalSlug) end
  for _, t in ipairs(rawTasks) do tasks[#tasks + 1] = normTask(t, dc, portalId, projectId, portalSlug) end
  for _, b in ipairs(rawIssues) do issues[#issues + 1] = normIssue(b, dc, portalId, projectId, portalSlug) end

  return {
    project = normProject(rawProj, dc, portalId, projectId, portalSlug),
    milestones = milestones,
    tasks = tasks,
    issues = issues,
    warnings = warnings,
  }
end
```
