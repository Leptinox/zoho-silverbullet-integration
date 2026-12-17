# Zoho Projects — Analytics, Dates & Markdown Patching

Pure-Lua date math, weekly digest classification, stopper & health calculation, YAML frontmatter helpers, and idempotent `<!-- ZOHO:START --> ... <!-- ZOHO:END -->` patching.

```space-lua
-- priority: 60
zoho = zoho or {}
zoho.modules = zoho.modules or {}
zoho.modules.Analytics = true
zoho.moduleVersions = zoho.moduleVersions or {}
zoho.moduleVersions.Analytics = "2.1.0"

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
  return {
    mode = mode,
    startDay = startDay,
    endDay = endDay,
    start = zoho.formatDay(startDay),
    ["end"] = zoho.formatDay(endDay),
  }
end

local function inWindow(dateStr, win)
  local d = zoho.parseDate(dateStr)
  return d ~= nil and d >= win.startDay and d <= win.endDay
end

function zoho.buildSnapshot(bundle, opts)
  opts = opts or {}
  local settings = opts.settings or zoho.getSettings()
  local today = opts.nowDay or zoho.todayDay(opts.now)
  local win = zoho.weekWindow(opts.windowMode or settings.windowMode, today)
  local project = bundle.project or {}

  local tasksDone, tasksOpen, overdueTasks, blockedTasks, doneTasksWeek = 0, 0, zoho.array(), zoho.array(), zoho.array()
  for _, t in ipairs(bundle.tasks or {}) do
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

  return {
    projectId = tostring(project.id or ""),
    portalId = tostring(project.portalId or ""),
    customer = zoho.firstNonBlank(opts.customer, project.name, ""),
    pageName = tostring(opts.pageName or ""),
    lastSync = opts.lastSync or zoho.isoNow(opts.now),
    weekWindow = win,
    warnings = bundle.warnings or zoho.array(),
    project = {
      id = tostring(project.id or ""),
      portalId = tostring(project.portalId or ""),
      name = tostring(project.name or ""),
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
