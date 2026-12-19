# Zoho Projects — Commands & Page Workflows

Registers all SilverBullet v3 commands and handles syncing and linking existing pages.

```space-lua
-- priority: 30
zoho = zoho or {}
zoho.modules = zoho.modules or {}
zoho.modules.Commands = true
zoho.moduleVersions = zoho.moduleVersions or {}
zoho.moduleVersions.Commands = "2.2.0"

function zoho.readPageText(pageName)
  if type(editor) == "table" and type(editor.getCurrentPage) == "function" then
    local ok, cur = pcall(editor.getCurrentPage)
    if ok and (pageName == nil or cur == pageName) and type(editor.getText) == "function" then
      local tOk, txt = pcall(editor.getText)
      if tOk and type(txt) == "string" then return txt end
    end
  end
  if pageName and type(space) == "table" and type(space.readPage) == "function" then
    local ok, txt = pcall(space.readPage, pageName)
    if ok and type(txt) == "string" then return txt end
  end
  return ""
end

function zoho.writePageText(pageName, newText)
  if type(editor) == "table" and type(editor.getCurrentPage) == "function" then
    local ok, cur = pcall(editor.getCurrentPage)
    if ok and (pageName == nil or cur == pageName) and type(editor.setText) == "function" then
      local wOk, err = pcall(editor.setText, newText)
      return wOk, wOk and nil or tostring(err)
    end
  end
  if pageName and type(space) == "table" and type(space.writePage) == "function" then
    local ok, err = pcall(space.writePage, pageName, newText)
    return ok, ok and nil or tostring(err)
  end
  return false, "no page writer available"
end

function zoho.ensurePageScaffold(text)
  local out = text
  if not out:find("${zoho.dashboard(", 1, true) then
    local fm = zoho.parseFrontmatter(out)
    local insert = "\n${zoho.syncButton()} ${zoho.copilotButton()}\n\n${zoho.dashboard()}\n"
    if fm.endLine > 0 then
      local lines = {}
      for i = 1, fm.endLine do lines[#lines + 1] = fm.lines[i] end
      lines[#lines + 1] = insert
      for i = fm.endLine + 1, #fm.lines do lines[#lines + 1] = fm.lines[i] end
      out = table.concat(lines, "\n")
    else
      out = insert .. "\n" .. out
    end
  end
  if not out:find(zoho.BLOCK_START, 1, true) then
    out = zoho.trim(out) .. "\n\n" .. zoho.BLOCK_START .. "\n*(Click **Sync Zoho** to populate.)*\n" .. zoho.BLOCK_END .. "\n"
  end
  if not out:find("## " .. zoho.STOPPERS_HEADING, 1, true) then
    out = zoho.trim(out) .. "\n\n## " .. zoho.STOPPERS_HEADING .. "\n- Add manual customer blockers, escalations, or context here.\n"
  end
  if not out:find("## " .. zoho.DISPATCH_HEADING, 1, true) then
    out = zoho.trim(out) .. "\n\n## " .. zoho.DISPATCH_HEADING .. "\n"
  end
  return out
end

function zoho.syncCurrentPage(opts)
  opts = opts or {}
  local pageName = opts.pageName or (editor and editor.getCurrentPage and editor.getCurrentPage())
  if zoho.isBlank(pageName) then zoho.notify("Open a customer project page first.", "error"); return nil end

  local text = zoho.readPageText(pageName)
  local fm = zoho.parseFrontmatter(text).map
  local settings = zoho.getSettings()
  local projectId = zoho.firstNonBlank(opts.projectId, fm.zoho_project_id)
  local portalId = zoho.firstNonBlank(opts.portalId, fm.zoho_portal_id, settings.defaultPortalId)

  local missing = {}
  if zoho.isBlank(projectId) then missing[#missing + 1] = "zoho_project_id" end
  if zoho.isBlank(portalId) then missing[#missing + 1] = "zoho_portal_id" end
  if #missing > 0 then
    local msg = "Missing required frontmatter parameter(s): " .. table.concat(missing, ", ")
      .. ". Add them to this page's frontmatter"
      .. (zoho.isBlank(portalId) and " (or set a Default Portal ID in 'Zoho: Configure')" or "")
      .. " and try again."
    zoho.notify(msg, "error")
    return nil, msg
  end

  if type(zoho.fetchProjectBundle) ~= "function" then
    local msg = "Zoho Api module is not loaded (fetchProjectBundle is nil). Update Library/ZohoProjects/Api.md and run 'System: Reload'."
    zoho.notify(msg, "error")
    return nil, msg
  end

  local fetchOpts = {}
  for k, v in pairs(opts) do fetchOpts[k] = v end
  local portalName = zoho.firstNonBlank(opts.portalName, fm.zoho_portal_name)
  if portalName then fetchOpts.portalName = portalName end

  zoho.log("info", "Starting Zoho sync", { page = pageName, portalId = tostring(portalId), projectId = tostring(projectId) })
  local bundle, err = zoho.fetchProjectBundle(projectId, portalId, fetchOpts)
  if not bundle then zoho.notify("Zoho sync failed: " .. tostring(err), "error"); return nil, err end

  local snap = zoho.buildSnapshot(bundle, {
    customer = zoho.firstNonBlank(opts.customer, fm.customer),
    customerLogoUrl = zoho.firstNonBlank(opts.customerLogoUrl, fm.customer_logo_url),
    phase = zoho.firstNonBlank(opts.phase, fm.phase),
    pageName = pageName,
    manualNotes = zoho.extractStoppersNotes(text),
    windowMode = opts.windowMode or settings.windowMode,
    nowDay = opts.nowDay,
    now = opts.now,
    settings = settings,
  })
  zoho.saveSnapshot(snap)

  local updated = zoho.patchZohoBlock(zoho.ensurePageScaffold(text), zoho.renderSnapshotMarkdown(snap))
  updated = zoho.updateFrontmatter(updated, {
    customer = snap.customer,
    status = snap.project.status,
    zoho_project_id = tostring(projectId),
    zoho_portal_id = tostring(portalId),
    zoho_last_sync = snap.lastSync,
  })
  zoho.writePageText(pageName, updated)

  zoho.notify(string.format(
    "Zoho synced: %d tasks, %d milestones (%s)",
    snap.metrics.tasksTotal, snap.metrics.milestonesTotal, snap.project.health
  ), "info")
  return snap
end

function zoho.linkProjectToCurrentPage(opts)
  opts = opts or {}
  local pageName = opts.pageName or (editor and editor.getCurrentPage and editor.getCurrentPage())
  if zoho.isBlank(pageName) then zoho.notify("Open a page before linking.", "error"); return false end

  local text = zoho.readPageText(pageName)
  local fm = zoho.parseFrontmatter(text).map
  local settings = zoho.getSettings()

  local projectId = opts.projectId or editor.prompt("Zoho Project ID", tostring(fm.zoho_project_id or ""))
  if projectId == nil then return false end
  projectId = zoho.trim(projectId)
  if projectId == "" then zoho.notify("Zoho Project ID is required.", "error"); return false end

  local portalId = opts.portalId or editor.prompt("Zoho Portal ID (blank = default)", tostring(fm.zoho_portal_id or settings.defaultPortalId or ""))
  if portalId == nil then return false end
  portalId = zoho.firstNonBlank(portalId, settings.defaultPortalId) or ""

  local customer = opts.customer or editor.prompt("Customer name", tostring(zoho.firstNonBlank(fm.customer, pageName)))
  if customer == nil then return false end

  local updated = zoho.updateFrontmatter(zoho.ensurePageScaffold(text), {
    customer = zoho.trim(customer),
    zoho_project_id = projectId,
    zoho_portal_id = portalId,
  })
  zoho.writePageText(pageName, updated)
  zoho.notify("Linked Zoho Project " .. projectId .. ".", "info")

  if not opts.skipSync and zoho.getCredentials() and not zoho.isBlank(portalId) then
    zoho.syncCurrentPage({ pageName = pageName, projectId = projectId, portalId = portalId, now = opts.now })
  end
  return true
end

local REQUIRED_MODULES = { "Config", "Auth", "Api", "Analytics", "Renderer", "Copilot", "Commands" }

function zoho.diagnose()
  local loaded, missing, stale = zoho.array(), zoho.array(), zoho.array()
  local mods = zoho.modules or {}
  local modVers = zoho.moduleVersions or {}
  local expectedVer = zoho.VERSION or "unknown"
  for _, name in ipairs(REQUIRED_MODULES) do
    if mods[name] then
      loaded[#loaded + 1] = name
      local v = modVers[name] or "legacy"
      if expectedVer ~= "unknown" and v ~= expectedVer then
        stale[#stale + 1] = name .. "=" .. tostring(v)
      end
    else
      missing[#missing + 1] = name
    end
  end

  local creds = zoho.getCredentials()
  local settings = zoho.getSettings()
  local pageName = editor and editor.getCurrentPage and editor.getCurrentPage() or ""
  local fm = pageName ~= "" and zoho.parseFrontmatter(zoho.readPageText(pageName)).map or {}

  local report = {
    version = expectedVer,
    moduleVersions = modVers,
    loadedModules = loaded,
    missingModules = missing,
    staleModules = stale,
    configured = creds ~= nil,
    dataCenter = settings.dataCenter,
    defaultPortalId = settings.defaultPortalId,
    hasWebhook = not zoho.isBlank(settings.webhookUrl),
    currentPage = pageName,
    pageProjectId = fm.zoho_project_id or "",
    pagePortalId = fm.zoho_portal_id or "",
    recentLogs = #(zoho._logs or {}),
  }

  local hasIssue = #missing > 0 or #stale > 0
  zoho.log(hasIssue and "error" or "info", "Diagnostics report", report)
  if #missing > 0 then
    zoho.notify("Zoho diagnostics: missing modules [" .. table.concat(missing, ", ") .. "]. Check console for details.", "error")
  elseif #stale > 0 then
    zoho.notify("Zoho version mismatch (expected " .. tostring(expectedVer) .. "): stale modules [" .. table.concat(stale, ", ") .. "]. Force-update/reinstall Library/ZohoProjects and run 'System: Reload'.", "error")
  else
    zoho.notify(string.format(
      "Zoho v%s OK: all %d modules loaded (dc=%s, configured=%s). Details logged to console.",
      tostring(expectedVer), #loaded, tostring(report.dataCenter), tostring(report.configured)
    ), "info")
  end
  return report
end

function zoho.inspectCurrentPageRaw(opts)
  opts = opts or {}
  local pageName = opts.pageName or (editor and editor.getCurrentPage and editor.getCurrentPage())
  if zoho.isBlank(pageName) then zoho.notify("Open a customer project page first.", "error"); return nil end

  local text = zoho.readPageText(pageName)
  local fm = zoho.parseFrontmatter(text).map
  local settings = zoho.getSettings()
  local projectId = zoho.firstNonBlank(opts.projectId, fm.zoho_project_id)
  local portalId = zoho.firstNonBlank(opts.portalId, fm.zoho_portal_id, settings.defaultPortalId)

  local missing = {}
  if zoho.isBlank(projectId) then missing[#missing + 1] = "zoho_project_id" end
  if zoho.isBlank(portalId) then missing[#missing + 1] = "zoho_portal_id" end
  if #missing > 0 then
    local msg = "Missing required frontmatter parameter(s): " .. table.concat(missing, ", ")
    zoho.notify(msg, "error")
    return nil, msg
  end

  if type(zoho.inspectProjectRaw) ~= "function" then
    local msg = "Zoho Api module is outdated or not loaded (inspectProjectRaw is nil). Reinstall Library/ZohoProjects and run 'System: Reload'."
    zoho.notify(msg, "error")
    return nil, msg
  end

  local report, err = zoho.inspectProjectRaw(projectId, portalId, opts)
  if not report then
    zoho.notify("Zoho raw API inspection failed: " .. tostring(err), "error")
    return nil, err
  end

  zoho.notify(string.format(
    "Zoho raw API logged to browser console (v%s): %d ms, %d tasks (users=%s, tasklists=%s).",
    tostring(report.version),
    report.milestones and report.milestones.sampleCount or 0,
    report.tasks and report.tasks.sampleCount or 0,
    report.usersProbe and report.usersProbe.ok and "ok" or "err",
    report.tasklistsProbe and report.tasklistsProbe.ok and "ok" or "err"
  ), "info")
  return report
end

local function safeRun(name, fn)
  return function()
    local ok, err = pcall(fn)
    if not ok then zoho.notify(name .. " failed: " .. tostring(err), "error") end
  end
end

if type(command) == "table" and type(command.define) == "function" then
  command.define { name = "Zoho: Configure", description = "Set Zoho Self Client credentials and Copilot webhook", run = safeRun("Zoho: Configure", function() zoho.configure() end) }
  command.define { name = "Zoho: Link Project ID", description = "Link a Zoho Project ID to the current page", run = safeRun("Zoho: Link Project ID", function() zoho.linkProjectToCurrentPage() end) }
  command.define { name = "Zoho: Sync Current Project", description = "Fetch Zoho project tasks, milestones, and issues", run = safeRun("Zoho: Sync Current Project", function() zoho.syncCurrentPage() end) }
  command.define { name = "Zoho: Trigger Copilot Studio Agent", description = "Send weekly project brief to Power Automate / Copilot Studio", run = safeRun("Zoho: Trigger Copilot Studio Agent", function() zoho.triggerCopilot() end) }
  command.define { name = "Zoho: Clear Cache", description = "Clear cached Zoho snapshots and access token", run = safeRun("Zoho: Clear Cache", function() zoho.clearAllCache(); zoho.notify("Zoho cache cleared.") end) }
  command.define { name = "Zoho: Diagnose", description = "Log loaded Zoho modules, versions, config status, and page metadata to console", run = safeRun("Zoho: Diagnose", function() zoho.diagnose() end) }
  command.define { name = "Zoho: Inspect Raw API", description = "Fetch sample raw Zoho v3 project/milestone/task payloads and log keys & parsed fields to console", run = safeRun("Zoho: Inspect Raw API", function() zoho.inspectCurrentPageRaw() end) }
end
```
