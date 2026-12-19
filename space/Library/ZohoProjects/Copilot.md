# Zoho Projects — Copilot Studio HTTP Trigger

Builds the weekly project payload, POSTs it to a Power Automate **"When an HTTP request is received"** flow (calling Copilot Studio's `Execute Agent` or `Execute Agent and Wait`), and logs each run under `## Copilot Dispatch Log`.

```space-lua
-- priority: 40
zoho = zoho or {}
zoho.modules = zoho.modules or {}
zoho.modules.Copilot = true
zoho.moduleVersions = zoho.moduleVersions or {}
zoho.moduleVersions.Copilot = "2.2.0"

local function mapStrings(items)
  local out = zoho.array()
  for i = 1, zoho.len(items) do out[#out + 1] = tostring(items[i] or "") end
  return out
end

local function mapList(items, fn)
  local out = zoho.array()
  for _, item in ipairs(items or {}) do out[#out + 1] = fn(item) end
  return out
end

local function mapTask(t)
  return {
    id = tostring(t.id or ""), name = tostring(t.name or ""), description = tostring(t.description or ""),
    status = tostring(t.status or ""), priority = tostring(t.priority or "None"),
    startDate = tostring(t.startDate or ""),
    dueDate = tostring(t.dueDate or ""), completedAt = tostring(t.completedAt or ""),
    assignee = tostring(t.assignee or ""), ownerSide = tostring(t.ownerSide or ""),
    milestone = tostring(t.milestone or ""), tasklist = tostring(t.tasklist or ""),
    tags = mapStrings(t.tags),
    url = tostring(t.url or ""),
  }
end

local function mapMs(m)
  return {
    id = tostring(m.id or ""), name = tostring(m.name or ""), status = tostring(m.status or ""),
    startDate = tostring(m.startDate or ""),
    dueDate = tostring(m.dueDate or ""), completedAt = tostring(m.completedAt or ""),
    percentComplete = math.floor(tonumber(m.percentComplete) or 0),
    owner = tostring(m.owner or ""), url = tostring(m.url or ""),
  }
end

local function mapIssue(b)
  return {
    id = tostring(b.id or ""), title = tostring(b.title or ""), description = tostring(b.description or ""),
    severity = tostring(b.severity or ""),
    status = tostring(b.status or ""), dueDate = tostring(b.dueDate or ""),
    createdDate = tostring(b.createdDate or ""),
    milestone = tostring(b.milestone or ""), module = tostring(b.module or ""),
    taskName = tostring(b.taskName or ""), tags = mapStrings(b.tags),
    url = tostring(b.url or ""),
  }
end

local function mapWorkload(wl)
  return {
    name = tostring(wl.name or ""),
    percentComplete = math.floor(tonumber(wl.percentComplete) or 0),
    tasksTotal = math.floor(tonumber(wl.tasksTotal) or 0),
    tasksCompleted = math.floor(tonumber(wl.tasksCompleted) or 0),
    tasksPending = math.floor(tonumber(wl.tasksPending) or 0),
    tasks = mapStrings(wl.tasks),
    completedTasks = mapStrings(wl.completedTasks),
    pendingTasks = mapStrings(wl.pendingTasks),
    issues = mapList(wl.issues, function(b)
      return {
        id = tostring(b.id or ""),
        title = tostring(b.title or ""),
        description = tostring(b.description or ""),
        severity = tostring(b.severity or ""),
        status = tostring(b.status or ""),
        taskName = tostring(b.taskName or ""),
        url = tostring(b.url or ""),
      }
    end),
  }
end

local function mapNextWeekTask(t)
  return {
    id = tostring(t.id or ""),
    name = tostring(t.name or ""),
    workload = tostring(t.workload or ""),
    status = tostring(t.status or ""),
    startDate = tostring(t.startDate or ""),
    dueDate = tostring(t.dueDate or ""),
    assignee = tostring(t.assignee or ""),
    ownerSide = tostring(t.ownerSide or ""),
    url = tostring(t.url or ""),
  }
end

local function mapPendingItem(t)
  return {
    id = tostring(t.id or ""),
    name = tostring(t.name or ""),
    workload = tostring(t.workload or ""),
    status = tostring(t.status or ""),
    dueDate = tostring(t.dueDate or ""),
    assignee = tostring(t.assignee or ""),
    ownerSide = tostring(t.ownerSide or ""),
    tags = mapStrings(t.tags),
    url = tostring(t.url or ""),
  }
end

function zoho.buildCopilotPayload(snap, opts)
  opts = opts or {}
  local p, m, w = snap.project or {}, snap.metrics or {}, snap.weekWindow or {}
  local st, comp, ms = snap.stoppers or {}, snap.completedThisWeek or {}, snap.milestones or {}
  local pend = snap.pendingActivities or {}

  local payload = {
    schemaVersion = "1.1",
    triggeredAt = opts.triggeredAt or zoho.isoNow(opts.now),
    weekWindow = {
      start = tostring(w.start or ""),
      ["end"] = tostring(w["end"] or ""),
      mode = tostring(w.mode or "iso"),
      workWeek = tostring(w.workWeek or ""),
      nextWorkWeek = tostring(w.nextWorkWeek or ""),
      nextStart = tostring(w.nextStart or ""),
      nextEnd = tostring(w.nextEnd or ""),
    },
    customer = tostring(zoho.firstNonBlank(opts.customer, snap.customer, p.name, "")),
    customerLogoUrl = tostring(zoho.firstNonBlank(opts.customerLogoUrl, snap.customerLogoUrl, "") or ""),
    pageName = tostring(zoho.firstNonBlank(opts.pageName, snap.pageName, "")),
    project = {
      id = tostring(p.id or snap.projectId or ""), portalId = tostring(snap.portalId or p.portalId or ""),
      name = tostring(p.name or ""), description = tostring(p.description or ""),
      phase = tostring(zoho.firstNonBlank(opts.phase, p.phase, "") or ""),
      status = tostring(p.status or ""),
      health = tostring(p.health or "On Track"),
      percentComplete = math.floor(tonumber(p.percentComplete) or 0),
      startDate = tostring(p.startDate or ""), endDate = tostring(p.endDate or ""),
      owner = tostring(p.owner or ""), url = tostring(p.url or ""),
    },
    completedThisWeek = { tasks = mapList(comp.tasks, mapTask), milestones = mapList(comp.milestones, mapMs) },
    stoppers = {
      overdueTasks = mapList(st.overdueTasks, mapTask),
      blockedTasks = mapList(st.blockedTasks, mapTask),
      criticalIssues = mapList(st.criticalIssues, mapIssue),
      manualNotes = tostring(opts.manualNotes ~= nil and opts.manualNotes or st.manualNotes or ""),
    },
    openIssues = mapList(snap.openIssues, mapIssue),
    milestones = {
      completed = mapList(ms.completed, mapMs),
      upcoming = mapList(ms.upcoming, mapMs),
      delayed = mapList(ms.delayed, mapMs),
    },
    workloads = mapList(snap.workloads, mapWorkload),
    nextWeekTasks = mapList(snap.nextWeekTasks, mapNextWeekTask),
    pendingActivities = {
      synergy = mapList(pend.synergy, mapPendingItem),
      customer = mapList(pend.customer, mapPendingItem),
    },
    metrics = {
      tasksTotal = math.floor(tonumber(m.tasksTotal) or 0),
      tasksCompleted = math.floor(tonumber(m.tasksCompleted) or 0),
      tasksOpen = math.floor(tonumber(m.tasksOpen) or 0),
      tasksOverdue = math.floor(tonumber(m.tasksOverdue) or 0),
      completedThisWeekCount = math.floor(tonumber(m.completedThisWeekCount) or 0),
      issuesOpen = math.floor(tonumber(m.issuesOpen) or 0),
      criticalIssuesCount = math.floor(tonumber(m.criticalIssuesCount) or 0),
      milestonesCompleted = math.floor(tonumber(m.milestonesCompleted) or 0),
      milestonesTotal = math.floor(tonumber(m.milestonesTotal) or 0),
    },
  }

  local instr = zoho.trim(opts.agentInstructions)
  if instr ~= "" then payload.agentInstructions = instr end
  return payload
end

local function extractSummary(body)
  local parsed = zoho.jsonDecode(body)
  if type(parsed) == "table" then
    local msg = zoho.firstNonBlank(parsed.summary, parsed.message, parsed.text, parsed.output, parsed.status)
    if msg then return tostring(msg):sub(1, 300) end
  end
  return type(body) == "string" and zoho.trim(body):sub(1, 300) or ""
end

function zoho.dispatchCopilot(payload, opts)
  opts = opts or {}
  local settings = zoho.getSettings()
  local url = zoho.firstNonBlank(opts.webhookUrl, settings.webhookUrl)
  if zoho.isBlank(url) or not url:match("^https?://") then
    return { ok = false, status = 0, mode = "error", error = "Missing or invalid Power Automate webhook URL. Run 'Zoho: Configure'." }
  end

  local headers = { ["Content-Type"] = "application/json", ["Accept"] = "application/json" }
  local secret = zoho.firstNonBlank(opts.webhookSecret, settings.webhookSecret)
  if not zoho.isBlank(secret) then headers["X-Webhook-Secret"] = secret end

  zoho.log("info", "Dispatching Copilot webhook", { projectId = payload.project and payload.project.id, hasSecret = not zoho.isBlank(secret) })
  local res = net.proxyFetch(url, { method = "POST", headers = headers, body = zoho.jsonEncode(payload) })
  if type(res) ~= "table" then
    zoho.log("error", "No response from Power Automate webhook")
    return { ok = false, status = 0, mode = "error", error = "No response from Power Automate webhook." }
  end

  local status = tonumber(res.status) or 0
  local summary = extractSummary(res.body)
  if res.ok and status == 202 then
    zoho.log("info", "Copilot webhook accepted (202 async)", { summary = summary })
    return { ok = true, status = 202, mode = "async", summary = summary ~= "" and summary or "Accepted (running asynchronously)" }
  elseif res.ok then
    zoho.log("info", "Copilot webhook completed (sync)", { status = status, summary = summary })
    return { ok = true, status = status, mode = "sync", summary = summary ~= "" and summary or "Completed" }
  end
  zoho.log("error", "Copilot webhook failed", { status = status, error = summary })
  return { ok = false, status = status, mode = "error", error = summary ~= "" and summary or ("HTTP " .. status) }
end

function zoho.appendDispatchLog(text, entry)
  local heading = "## " .. zoho.DISPATCH_HEADING
  local tableHeader = "| Timestamp | Status | Summary |\n| --- | --- | --- |"
  local badge = entry.ok and (entry.status == 202 and "⏳ 202 Accepted" or ("✅ " .. tostring(entry.status) .. " OK"))
    or ("❌ " .. tostring(entry.status or 0) .. " Failed")
  local msg = tostring(entry.ok and entry.summary or entry.error or ""):gsub("|", "\\|"):gsub("\r?\n", " ")
  local row = string.format("| %s | %s | %s |", entry.timestamp or zoho.isoNow(), badge, msg)

  local hStart = text:find(heading, 1, true)
  if not hStart then
    return zoho.trim(text) .. "\n\n" .. heading .. "\n\n" .. tableHeader .. "\n" .. row .. "\n"
  end
  local afterStart = hStart + #heading
  local nextH = text:find("\n## ", afterStart, true)
  local section = nextH and text:sub(hStart, nextH - 1) or text:sub(hStart)
  local tail = nextH and text:sub(nextH) or ""
  local updatedSection = section:find("| Timestamp |", 1, true)
    and (zoho.trim(section) .. "\n" .. row)
    or (zoho.trim(section) .. "\n\n" .. tableHeader .. "\n" .. row)
  return text:sub(1, hStart - 1) .. updatedSection .. (tail ~= "" and ("\n" .. tail) or "\n")
end

function zoho.triggerCopilot(opts)
  opts = opts or {}
  local pageName = opts.pageName or (editor and editor.getCurrentPage and editor.getCurrentPage())
  if zoho.isBlank(pageName) then zoho.notify("Open a customer project page first.", "error"); return nil end

  local text = zoho.readPageText(pageName)
  local fm = zoho.parseFrontmatter(text).map
  local projectId = zoho.firstNonBlank(opts.projectId, fm.zoho_project_id)
  if zoho.isBlank(projectId) then zoho.notify("Page has no zoho_project_id. Link a project first.", "error"); return nil end

  local snap = zoho.getSnapshot(projectId)
  if not snap then
    snap = zoho.syncCurrentPage({ pageName = pageName, now = opts.now })
    if not snap then return nil end
    text = zoho.readPageText(pageName)
  end

  local instructions = opts.agentInstructions
  if instructions == nil and zoho.getSettings().askInstructions and editor and editor.prompt then
    instructions = editor.prompt("Optional instructions for Copilot Studio (leave blank for default)", "")
    if instructions == nil then zoho.notify("Copilot dispatch cancelled."); return nil end
  end

  local payload = zoho.buildCopilotPayload(snap, {
    pageName = pageName,
    customer = fm.customer,
    customerLogoUrl = fm.customer_logo_url,
    phase = fm.phase,
    manualNotes = zoho.extractStoppersNotes(text),
    agentInstructions = instructions,
    now = opts.now,
  })

  local result = zoho.dispatchCopilot(payload, opts)
  result.timestamp = payload.triggeredAt
  zoho.writePageText(pageName, zoho.appendDispatchLog(text, result))

  if result.ok then
    zoho.notify("Copilot triggered (" .. result.status .. "): " .. result.summary, "info")
  else
    zoho.notify("Copilot trigger failed: " .. tostring(result.error), "error")
  end
  return result, payload
end
```
