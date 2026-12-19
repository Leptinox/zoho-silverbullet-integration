# Zoho Projects — Analytics, Dates & Markdown Patching

Pure-Lua date math, weekly digest classification, stopper & health calculation, YAML frontmatter helpers, and idempotent `<!-- ZOHO:START --> ... <!-- ZOHO:END -->` patching.

```space-lua
-- priority: 60
zoho = zoho or {}
zoho.modules = zoho.modules or {}
zoho.modules.Analytics = true
zoho.moduleVersions = zoho.moduleVersions or {}
zoho.moduleVersions.Analytics = "2.2.0"

zoho.BLOCK_START = "<!-- ZOHO:START -->"
zoho.BLOCK_END = "<!-- ZOHO:END -->"
zoho.STOPPERS_HEADING = "Stoppers & Notes"
zoho.DISPATCH_HEADING = "Copilot Dispatch Log"

-- Civil day number (days since 1970-01-01, Howard Hinnant algorithm)
function zoho.daysFromCivil(y, m, d)
  if m <= 2 then y = y - 1 end
  local era = math.floor(y / 400)
  local yoe = y - era * 400
  local doy = math.floor((153 * (m + (m > 2 and -3 or 9)) + 2) / 5) + d - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  return era * 146097 + doe - 719468
end

function zoho.civilFromDays(z)
  z = math.floor(z) + 719468
  local era = math.floor(z / 146097)
  local doe = z - era * 146097
  local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
  local y = yoe + era * 400
  local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
  local mp = math.floor((5 * doy + 2) / 153)
  local d = doy - math.floor((153 * mp + 2) / 5) + 1
  local m = mp + (mp < 10 and 3 or -9)
  if m <= 2 then y = y + 1 end
  return y, m, d
end

function zoho.formatDay(day)
  local y, m, d = zoho.civilFromDays(day)
  return string.format("%04d-%02d-%02d", y, m, d)
end

function zoho.todayDay(epoch)
  local t = os.date("!*t", epoch or os.time())
  return zoho.daysFromCivil(t.year, t.month, t.day)
end

function zoho.parseDate(v)
  if type(v) ~= "string" then return nil end
  local s = zoho.trim(v)
  local y, m, d = s:match("^(%d%d%d%d)[%-/](%d%d)[%-/](%d%d)")
  if not y then
    local a, b, c = s:match("^(%d%d)[%-/](%d%d)[%-/](%d%d%d%d)")
    if a then
      local n1, n2 = tonumber(a), tonumber(b)
      y = c
      if n1 > 12 or (n2 <= 12 and not s:find("/", 1, true)) then d, m = n1, n2 else m, d = n1, n2 end
    end
  end
  y, m, d = tonumber(y), tonumber(m), tonumber(d)
  if not y or m < 1 or m > 12 or d < 1 or d > 31 then return nil end
  return zoho.daysFromCivil(y, m, d)
end

function zoho.isoWeekNumber(day)
  local d = math.floor(day or zoho.todayDay())
  local isoDow = ((d + 3) % 7) + 1 -- Mon=1..Sun=7
  local thursday = d + (4 - isoDow)
  local isoYear = select(1, zoho.civilFromDays(thursday))
  local jan4 = zoho.daysFromCivil(isoYear, 1, 4)
  local jan4Dow = ((jan4 + 3) % 7) + 1
  local week1Mon = jan4 - (jan4Dow - 1)
  local weekNum = math.floor((thursday - week1Mon) / 7) + 1
  return weekNum, isoYear
end

function zoho.weekWindow(mode, nowDay)
  mode = (mode == "rolling7") and "rolling7" or "iso"
  nowDay = nowDay or zoho.todayDay()
  local startDay, endDay
  if mode == "rolling7" then
    startDay, endDay = nowDay - 6, nowDay
  else
    local isoDow = ((math.floor(nowDay) + 3) % 7) + 1 -- Mon=1..Sun=7
    startDay = nowDay - (isoDow - 1)
    endDay = startDay + 6
  end
  local nextStartDay = endDay + 1
  local nextEndDay = endDay + 7
  local curWk = zoho.isoWeekNumber(nowDay)
  local nextWk = zoho.isoWeekNumber(nowDay + 7)
  return {
    mode = mode,
    startDay = startDay,
    endDay = endDay,
    start = zoho.formatDay(startDay),
    ["end"] = zoho.formatDay(endDay),
    workWeek = string.format("WW %02d", curWk),
    nextWorkWeek = string.format("WW %02d", nextWk),
    nextStartDay = nextStartDay,
    nextEndDay = nextEndDay,
    nextStart = zoho.formatDay(nextStartDay),
    nextEnd = zoho.formatDay(nextEndDay),
  }
end

local function inWindow(dateStr, win)
  local d = zoho.parseDate(dateStr)
  return d ~= nil and d >= win.startDay and d <= win.endDay
end

local function isInProgressTask(t)
  if t.completed then return false end
  local st = tostring(t.status or ""):lower()
  if st:find("progress", 1, true) or st:find("active", 1, true) or st:find("doing", 1, true) then
    return true
  end
  local pct = tonumber(t.percentComplete) or 0
  return pct > 0 and pct < 100
end

local function isNextWeekTask(t, win)
  if t.completed then return false end
  local s = zoho.parseDate(t.startDate)
  local e = zoho.parseDate(t.dueDate)
  local ns, ne = win.nextStartDay, win.nextEndDay
  if s and s >= ns and s <= ne then return true end
  if e and e >= ns and e <= ne then return true end
  if s and e and s <= ne and e >= ns then return true end
  return isInProgressTask(t)
end

function zoho.classifyOwnerSide(task, settings)
  settings = settings or zoho.getSettings()
  -- 1. Custom field explicit override (e.g., "Action Owner", "Responsibility", "Owner Side")
  if type(task.customFields) == "table" then
    for k, v in pairs(task.customFields) do
      local kl = tostring(k):lower()
      if kl:find("owner", 1, true) or kl:find("responsib", 1, true)
        or kl:find("party", 1, true) or kl:find("side", 1, true) or kl:find("action", 1, true) then
        local vl = tostring(v):lower()
        if vl:find("customer", 1, true) or vl:find("client", 1, true) or vl:find("external", 1, true) then
          return "customer"
        elseif vl:find("synergy", 1, true) or vl:find("internal", 1, true) then
          return "synergy"
        end
      end
    end
  end
  -- 2. Task status (e.g., "Waiting on Customer", "Pending Customer")
  if zoho.containsAny(task.status, settings.customerPendingStatuses) then
    return "customer"
  end
  -- 3. Task tags (e.g., "Customer", "Client")
  if type(task.tags) == "table" then
    for i = 1, zoho.len(task.tags) do
      if zoho.containsAny(tostring(task.tags[i] or ""), settings.customerTags) then
        return "customer"
      end
    end
  end
  -- 4. Zoho Client User flag
  if task.isClientAssignee == true then
    return "customer"
  end
  -- 5. Assignee email domain check (when internalDomains is configured)
  local domains = settings.internalDomains
  if type(domains) == "table" and zoho.len(domains) > 0 and not zoho.isBlank(task.assigneeEmail) then
    local emailLower = tostring(task.assigneeEmail):lower()
    local anyInternal = false
    for i = 1, zoho.len(domains) do
      local dom = zoho.trim(domains[i]):lower():gsub("^@", "")
      if dom ~= "" and emailLower:find("@" .. dom, 1, true) then
        anyInternal = true
        break
      end
    end
    return anyInternal and "synergy" or "customer"
  end
  -- 6. Default
  if zoho.isBlank(task.assignee) then return "unassigned" end
  return "synergy"
end

local function buildWorkloads(milestones, tasks, openIssues)
  local workloads = zoho.array()
  local byId, byName = {}, {}

  local function ensureWorkload(name, msId, msPct)
    local cleanName = zoho.firstNonBlank(name, "General")
    local key = cleanName:lower()
    if msId and msId ~= "" and byId[msId] then return byId[msId] end
    if byName[key] then
      if msId and msId ~= "" and byName[key].milestoneId == "" then
        byName[key].milestoneId = msId
        byId[msId] = byName[key]
      end
      return byName[key]
    end
    local wl = {
      name = cleanName,
      milestoneId = msId or "",
      _msPct = msPct,
      percentComplete = 0,
      tasksTotal = 0,
      tasksCompleted = 0,
      tasksPending = 0,
      tasks = zoho.array(),
      completedTasks = zoho.array(),
      pendingTasks = zoho.array(),
      issues = zoho.array(),
    }
    workloads[#workloads + 1] = wl
    byName[key] = wl
    if msId and msId ~= "" then byId[msId] = wl end
    return wl
  end

  for _, m in ipairs(milestones or {}) do
    ensureWorkload(m.name, m.id, tonumber(m.percentComplete))
  end

  local taskToWl = {}
  for _, t in ipairs(tasks or {}) do
    local wlName = zoho.firstNonBlank(t.milestone, t.tasklist, "General")
    local wl = ensureWorkload(wlName, t.milestoneId, nil)
    if t.id and t.id ~= "" then taskToWl[t.id] = wl end
    wl.tasksTotal = wl.tasksTotal + 1
    wl.tasks[#wl.tasks + 1] = tostring(t.name or "")
    if t.completed then
      wl.tasksCompleted = wl.tasksCompleted + 1
      wl.completedTasks[#wl.completedTasks + 1] = tostring(t.name or "")
    else
      wl.tasksPending = wl.tasksPending + 1
      wl.pendingTasks[#wl.pendingTasks + 1] = tostring(t.name or "")
    end
  end

  for _, b in ipairs(openIssues or {}) do
    local wl = nil
    if b.taskId and b.taskId ~= "" and taskToWl[b.taskId] then
      wl = taskToWl[b.taskId]
    elseif b.milestoneId and b.milestoneId ~= "" and byId[b.milestoneId] then
      wl = byId[b.milestoneId]
    elseif not zoho.isBlank(b.milestone) and byName[zoho.trim(b.milestone):lower()] then
      wl = byName[zoho.trim(b.milestone):lower()]
    elseif not zoho.isBlank(b.module) then
      local modLower = zoho.trim(b.module):lower()
      wl = byName[modLower]
      if not wl then
        for _, cand in ipairs(workloads) do
          if cand.name:lower():find(modLower, 1, true) then wl = cand; break end
        end
      end
    end
    if wl then
      wl.issues[#wl.issues + 1] = {
        id = tostring(b.id or ""),
        title = tostring(b.title or ""),
        description = tostring(b.description or ""),
        severity = tostring(b.severity or ""),
        status = tostring(b.status or ""),
        taskName = tostring(b.taskName or ""),
        url = tostring(b.url or ""),
      }
    end
  end

  for _, wl in ipairs(workloads) do
    if wl.tasksTotal > 0 then
      wl.percentComplete = math.max(0, math.min(100, math.floor((wl.tasksCompleted * 100 / wl.tasksTotal) + 0.5)))
    elseif wl._msPct ~= nil then
      wl.percentComplete = math.max(0, math.min(100, math.floor(wl._msPct + 0.5)))
    end
    wl._msPct = nil
  end
  return workloads
end

function zoho.buildSnapshot(bundle, opts)
  opts = opts or {}
  local settings = opts.settings or zoho.getSettings()
  local today = opts.nowDay or zoho.todayDay(opts.now)
  local win = zoho.weekWindow(opts.windowMode or settings.windowMode, today)
  local project = bundle.project or {}

  local tasksDone, tasksOpen, overdueTasks, blockedTasks, doneTasksWeek = 0, 0, zoho.array(), zoho.array(), zoho.array()
  local nextWeekTasks = zoho.array()
  local pendingSynergy, pendingCustomer = zoho.array(), zoho.array()
  for _, t in ipairs(bundle.tasks or {}) do
    t.ownerSide = zoho.classifyOwnerSide(t, settings)
    if t.completed then
      tasksDone = tasksDone + 1
      if inWindow(t.completedAt, win) then doneTasksWeek[#doneTasksWeek + 1] = t end
    else
      tasksOpen = tasksOpen + 1
      local due = zoho.parseDate(t.dueDate)
      if due and due < today then overdueTasks[#overdueTasks + 1] = t end
      if zoho.containsAny(t.status, settings.blockedStatuses)
        or zoho.containsAny(t.priority, settings.highPriorities) then
        blockedTasks[#blockedTasks + 1] = t
      end
      local wlName = zoho.firstNonBlank(t.milestone, t.tasklist, "General")
      local pendingItem = {
        id = tostring(t.id or ""),
        name = tostring(t.name or ""),
        workload = tostring(wlName),
        status = tostring(t.status or ""),
        dueDate = tostring(t.dueDate or ""),
        assignee = tostring(t.assignee or ""),
        ownerSide = t.ownerSide,
        tags = t.tags or zoho.array(),
        url = tostring(t.url or ""),
      }
      if t.ownerSide == "customer" then
        pendingCustomer[#pendingCustomer + 1] = pendingItem
      else
        pendingSynergy[#pendingSynergy + 1] = pendingItem
      end
      if isNextWeekTask(t, win) then
        nextWeekTasks[#nextWeekTasks + 1] = {
          id = tostring(t.id or ""),
          name = tostring(t.name or ""),
          workload = tostring(wlName),
          status = tostring(t.status or ""),
          startDate = tostring(t.startDate or ""),
          dueDate = tostring(t.dueDate or ""),
          assignee = tostring(t.assignee or ""),
          ownerSide = t.ownerSide,
          url = tostring(t.url or ""),
        }
      end
    end
  end

  local msDone, msUpcoming, msDelayed, doneMsWeek = zoho.array(), zoho.array(), zoho.array(), zoho.array()
  for _, m in ipairs(bundle.milestones or {}) do
    if m.completed then
      msDone[#msDone + 1] = m
      if inWindow(m.completedAt, win) then doneMsWeek[#doneMsWeek + 1] = m end
    else
      local due = zoho.parseDate(m.dueDate)
      local st = tostring(m.status or ""):lower()
      if (due and due < today) or st:find("delay", 1, true) or st:find("overdue", 1, true) then
        msDelayed[#msDelayed + 1] = m
      else
        msUpcoming[#msUpcoming + 1] = m
      end
    end
  end

  local openIssues, criticalIssues, highIssues = zoho.array(), zoho.array(), zoho.array()
  for _, b in ipairs(bundle.issues or {}) do
    if b.isOpen ~= false then
      openIssues[#openIssues + 1] = b
      if zoho.containsAny(b.severity, settings.criticalSeverities) then
        criticalIssues[#criticalIssues + 1] = b
      elseif zoho.containsAny(b.severity, settings.highSeverities) then
        highIssues[#highIssues + 1] = b
      end
    end
  end

  local manualNotes = zoho.trim(opts.manualNotes)
  local health = "On Track"
  if #msDelayed > 0 or #overdueTasks >= 3 or #criticalIssues > 0 then
    health = "Delayed"
  elseif #overdueTasks > 0 or #highIssues > 0 or #blockedTasks > 0 or manualNotes ~= "" then
    health = "At Risk"
  end

  local tasksTotal = zoho.len(bundle.tasks)
  local pct = tonumber(project.percentComplete) or 0
  if pct == 0 and tasksTotal > 0 then pct = math.floor((tasksDone * 100 / tasksTotal) + 0.5) end

  local workloads = buildWorkloads(bundle.milestones, bundle.tasks, openIssues)
  local defaultPhase = (#msDelayed > 0 and msDelayed[1].name) or (#msUpcoming > 0 and msUpcoming[1].name) or ""
  local phase = zoho.firstNonBlank(opts.phase, defaultPhase, "")

  return {
    projectId = tostring(project.id or ""),
    portalId = tostring(project.portalId or ""),
    customer = zoho.firstNonBlank(opts.customer, project.name, ""),
    customerLogoUrl = tostring(opts.customerLogoUrl or ""),
    pageName = tostring(opts.pageName or ""),
    lastSync = opts.lastSync or zoho.isoNow(opts.now),
    weekWindow = win,
    warnings = bundle.warnings or zoho.array(),
    project = {
      id = tostring(project.id or ""),
      portalId = tostring(project.portalId or ""),
      name = tostring(project.name or ""),
      description = tostring(project.description or ""),
      phase = tostring(phase),
      status = tostring(project.status or "Active"),
      health = health,
      percentComplete = math.max(0, math.min(100, math.floor(pct))),
      startDate = tostring(project.startDate or ""),
      endDate = tostring(project.endDate or ""),
      owner = tostring(project.owner or ""),
      url = tostring(project.url or ""),
    },
    completedThisWeek = { tasks = doneTasksWeek, milestones = doneMsWeek },
    stoppers = {
      overdueTasks = overdueTasks,
      blockedTasks = blockedTasks,
      criticalIssues = criticalIssues,
      manualNotes = manualNotes,
    },
    openIssues = openIssues,
    activeTasks = (function()
      local list = zoho.array()
      for _, t in ipairs(bundle.tasks or {}) do if not t.completed then list[#list + 1] = t end end
      return list
    end)(),
    milestones = { completed = msDone, upcoming = msUpcoming, delayed = msDelayed },
    workloads = workloads,
    nextWeekTasks = nextWeekTasks,
    pendingActivities = { synergy = pendingSynergy, customer = pendingCustomer },
    metrics = {
      tasksTotal = tasksTotal,
      tasksCompleted = tasksDone,
      tasksOpen = tasksOpen,
      tasksOverdue = #overdueTasks,
      completedThisWeekCount = #doneTasksWeek + #doneMsWeek,
      issuesOpen = #openIssues,
      criticalIssuesCount = #criticalIssues,
      milestonesCompleted = #msDone,
      milestonesTotal = zoho.len(bundle.milestones),
    },
  }
end

-- YAML frontmatter parsing & safe key updates
local function splitLines(s)
  local lines = {}
  for line in (tostring(s or "") .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = (line:gsub("\r$", ""))
  end
  if #lines > 0 and lines[#lines] == "" and s:sub(-1) == "\n" then lines[#lines] = nil end
  return lines
end

local function unquoteYaml(v)
  v = zoho.trim(v)
  if (v:sub(1, 1) == '"' and v:sub(-1) == '"') or (v:sub(1, 1) == "'" and v:sub(-1) == "'") then
    return v:sub(2, -2):gsub('\\"', '"'):gsub("\\\\", "\\")
  end
  return (v:gsub("%s+#.*$", ""))
end

local function quoteYaml(v)
  return '"' .. tostring(v or ""):gsub("\\", "\\\\"):gsub('"', '\\"') .. '"'
end

function zoho.parseFrontmatter(text)
  local lines = splitLines(text)
  local map = {}
  if lines[1] ~= "---" then return { map = map, endLine = 0, lines = lines } end
  for i = 2, #lines do
    if lines[i] == "---" then return { map = map, endLine = i, lines = lines } end
    local k, v = lines[i]:match("^([%w_%-]+):%s*(.*)$")
    if k then map[k] = unquoteYaml(v) end
  end
  return { map = map, endLine = 0, lines = lines }
end

function zoho.updateFrontmatter(text, updates)
  local fm = zoho.parseFrontmatter(text)
  local keyOrder = { "customer", "status", "zoho_project_id", "zoho_portal_id", "zoho_last_sync" }
  local keys = {}
  for _, k in ipairs(keyOrder) do if updates[k] ~= nil then keys[#keys + 1] = k end end
  for k in pairs(updates) do
    local seen = false
    for _, ok in ipairs(keys) do if ok == k then seen = true break end end
    if not seen then keys[#keys + 1] = k end
  end

  if fm.endLine == 0 then
    local head = { "---", "tags:", "  - customer-project", "  - zoho-project" }
    for _, k in ipairs(keys) do head[#head + 1] = k .. ": " .. quoteYaml(updates[k]) end
    head[#head + 1] = "---"
    local body = zoho.trim(text)
    return table.concat(head, "\n") .. (body ~= "" and ("\n\n" .. body) or "\n")
  end

  local seen, out = {}, {}
  for i = 1, fm.endLine - 1 do
    local k = fm.lines[i]:match("^([%w_%-]+):")
    if k and updates[k] ~= nil then
      out[#out + 1] = k .. ": " .. quoteYaml(updates[k])
      seen[k] = true
    else
      out[#out + 1] = fm.lines[i]
    end
  end
  for _, k in ipairs(keys) do
    if not seen[k] then out[#out + 1] = k .. ": " .. quoteYaml(updates[k]) end
  end
  for i = fm.endLine, #fm.lines do out[#out + 1] = fm.lines[i] end
  return table.concat(out, "\n")
end

-- Extract manual notes under "## Stoppers & Notes" (ignoring the template placeholder line)
function zoho.extractStoppersNotes(text)
  local lines = splitLines(text)
  local inside, collected = false, {}
  for _, line in ipairs(lines) do
    local h = line:match("^##%s+(.+)$")
    if h then
      if inside then break end
      inside = zoho.trim(h):lower() == zoho.STOPPERS_HEADING:lower()
    elseif inside then
      if not line:find("Add manual customer blockers", 1, true) then
        collected[#collected + 1] = line
      end
    end
  end
  return zoho.trim(table.concat(collected, "\n"))
end

-- Replace only the content between <!-- ZOHO:START --> and <!-- ZOHO:END -->
function zoho.patchZohoBlock(text, blockContent)
  local replacement = zoho.BLOCK_START .. "\n" .. zoho.trim(blockContent) .. "\n" .. zoho.BLOCK_END
  local s = text:find(zoho.BLOCK_START, 1, true)
  local eStart, eEnd = text:find(zoho.BLOCK_END, s or 1, true)
  if s and eEnd and eStart >= s then
    return text:sub(1, s - 1) .. replacement .. text:sub(eEnd + 1)
  end
  return zoho.trim(text) .. "\n\n" .. replacement .. "\n"
end
```
