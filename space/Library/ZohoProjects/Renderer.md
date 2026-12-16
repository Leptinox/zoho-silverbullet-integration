# Zoho Projects — Dashboard & Markdown Renderer

Provides `space-style` theming, inline `widget.new` action buttons, the cached `${zoho.dashboard()}` card, and the Markdown snapshot rendered inside `<!-- ZOHO:START --> ... <!-- ZOHO:END -->`.

```space-style
.zoho-dashboard {
  --z-bg: var(--background-primary, #ffffff);
  --z-soft: var(--background-secondary, #f5f7fa);
  --z-border: var(--ui-border-color, rgba(15, 23, 42, 0.14));
  --z-text: var(--text-color, #0f172a);
  --z-muted: var(--text-muted, #64748b);
  --z-accent: var(--ui-accent-color, #2563eb);
  --z-good: #15803d; --z-good-bg: rgba(22, 163, 74, 0.12);
  --z-warn: #b45309; --z-warn-bg: rgba(245, 158, 11, 0.15);
  --z-bad: #b91c1c;  --z-bad-bg: rgba(220, 38, 38, 0.12);
  border: 1px solid var(--z-border); border-radius: 12px; background: var(--z-bg);
  color: var(--z-text); padding: 1rem 1.1rem; margin: 0.75rem 0 1rem; font-size: 0.92rem;
}
html[data-sb-scheme="dark"] .zoho-dashboard, .sb-dark .zoho-dashboard {
  --z-bg: var(--background-primary, #0f172a); --z-soft: var(--background-secondary, #172033);
  --z-border: var(--ui-border-color, rgba(148, 163, 184, 0.25));
  --z-text: var(--text-color, #e2e8f0); --z-muted: var(--text-muted, #94a3b8);
  --z-good: #4ade80; --z-warn: #fbbf24; --z-bad: #f87171;
}
.zoho-head { display: flex; justify-content: space-between; align-items: flex-start; gap: 0.75rem; flex-wrap: wrap; }
.zoho-title { font-size: 1.1rem; font-weight: 700; }
.zoho-sub { color: var(--z-muted); font-size: 0.82rem; margin-top: 0.15rem; }
.zoho-badge { border-radius: 999px; padding: 0.2rem 0.65rem; font-size: 0.78rem; font-weight: 700; }
.zoho-health-on-track { color: var(--z-good); background: var(--z-good-bg); }
.zoho-health-at-risk  { color: var(--z-warn); background: var(--z-warn-bg); }
.zoho-health-delayed  { color: var(--z-bad);  background: var(--z-bad-bg); }
.zoho-bar-row { display: flex; align-items: center; gap: 0.65rem; margin: 0.75rem 0; }
.zoho-bar { flex: 1; height: 9px; border-radius: 999px; background: var(--z-soft); border: 1px solid var(--z-border); overflow: hidden; }
.zoho-bar-fill { height: 100%; background: linear-gradient(90deg, var(--z-accent), var(--z-good)); }
.zoho-kpis { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 0.5rem; margin: 0.75rem 0; }
.zoho-kpi { background: var(--z-soft); border: 1px solid var(--z-border); border-radius: 10px; padding: 0.55rem 0.65rem; }
.zoho-kpi-val { font-size: 1.25rem; font-weight: 800; line-height: 1.15; }
.zoho-kpi-lbl { color: var(--z-muted); font-size: 0.72rem; text-transform: uppercase; letter-spacing: 0.04em; }
.zoho-kpi-bad .zoho-kpi-val { color: var(--z-bad); }
.zoho-kpi-good .zoho-kpi-val { color: var(--z-good); }
.zoho-sec-lbl { color: var(--z-muted); font-size: 0.72rem; font-weight: 700; text-transform: uppercase; margin: 0.75rem 0 0.35rem; }
.zoho-ms-strip { display: flex; gap: 0.45rem; overflow-x: auto; padding-bottom: 0.2rem; }
.zoho-ms { background: var(--z-soft); border: 1px solid var(--z-border); border-left: 4px solid var(--z-accent); border-radius: 8px; padding: 0.4rem 0.6rem; min-width: 9rem; }
.zoho-ms-done { border-left-color: var(--z-good); opacity: 0.85; }
.zoho-ms-delayed { border-left-color: var(--z-bad); }
.zoho-ms-name { font-size: 0.82rem; font-weight: 600; }
.zoho-ms-meta { color: var(--z-muted); font-size: 0.72rem; }
.zoho-stoppers { background: var(--z-soft); border: 1px solid var(--z-border); border-left: 4px solid var(--z-warn); border-radius: 8px; padding: 0.55rem 0.75rem; }
.zoho-stoppers-bad { border-left-color: var(--z-bad); }
.zoho-stoppers-ok { border-left-color: var(--z-good); }
.zoho-stoppers ul { margin: 0.2rem 0 0; padding-left: 1.1rem; }
.zoho-stopper-desc { color: var(--z-muted); font-size: 0.8rem; margin-top: 0.1rem; }
.zoho-foot { display: flex; justify-content: space-between; flex-wrap: wrap; gap: 0.5rem; color: var(--z-muted); font-size: 0.76rem; border-top: 1px solid var(--z-border); margin-top: 0.8rem; padding-top: 0.5rem; }
.zoho-btn { display: inline-flex; align-items: center; gap: 0.35rem; padding: 0.38rem 0.75rem; border-radius: 8px; border: 1px solid var(--z-border, rgba(15,23,42,0.2)); background: var(--background-secondary, #f1f5f9); color: var(--text-color, #0f172a); font-size: 0.84rem; font-weight: 600; cursor: pointer; margin-right: 0.35rem; }
.zoho-btn-primary { background: #2563eb; color: #ffffff; border-color: #2563eb; }
.zoho-btn-copilot { background: #7c3aed; color: #ffffff; border-color: #7c3aed; }
@media (max-width: 640px) { .zoho-kpis { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
```

```space-lua
-- priority: 50
zoho = zoho or {}
zoho.modules = zoho.modules or {}
zoho.modules.Renderer = true

local HTML_ESC = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&#39;" }
function zoho.escHtml(s)
  return (tostring(s or ""):gsub("[&<>\"']", HTML_ESC))
end

local function escCell(s)
  return zoho.trim(tostring(s or ""):gsub("|", "\\|"):gsub("\r?\n", " "):gsub("  +", " "))
end

local function descSnippet(s, maxLen)
  local clean = zoho.trim(tostring(s or ""):gsub("\r?\n", " "):gsub("%s+", " "))
  if clean == "" then return "" end
  maxLen = maxLen or 160
  if #clean > maxLen then clean = clean:sub(1, maxLen - 1):gsub("%s+$", "") .. "…" end
  return '<div class="zoho-stopper-desc">' .. zoho.escHtml(clean) .. "</div>"
end

local function safeHref(url)
  local u = zoho.trim(url)
  return u:match("^https?://") and zoho.escHtml(u) or nil
end

local function actionBtn(label, cssClass, handler)
  return widget.new {
    html = '<button type="button" class="zoho-btn ' .. cssClass .. '">' .. zoho.escHtml(label) .. "</button>",
    display = "inline",
    events = {
      click = function()
        zoho.log("info", "Action button clicked: " .. tostring(label))
        local ok, err = pcall(handler)
        if not ok then zoho.notify(label .. " failed: " .. tostring(err), "error") end
      end,
    },
  }
end

function zoho.syncButton(label)
  return actionBtn(label or "Sync Zoho", "zoho-btn-primary", function() zoho.syncCurrentPage() end)
end

function zoho.copilotButton(label)
  return actionBtn(label or "Send Weekly Update to Copilot", "zoho-btn-copilot", function() zoho.triggerCopilot() end)
end

function zoho.linkButton(label)
  return actionBtn(label or "Link Zoho Project", "", function() zoho.linkProjectToCurrentPage() end)
end

local function currentTextAndFm()
  local text = ""
  if type(editor) == "table" and type(editor.getText) == "function" then
    local ok, t = pcall(editor.getText)
    if ok and type(t) == "string" then text = t end
  end
  return text, zoho.parseFrontmatter(text).map
end

function zoho.renderDashboardHtml(snap, liveManualNotes)
  local p, m, st = snap.project or {}, snap.metrics or {}, snap.stoppers or {}
  local health = p.health or "On Track"
  local hClass = health == "Delayed" and "zoho-health-delayed"
    or (health == "At Risk" and "zoho-health-at-risk" or "zoho-health-on-track")

  local msChips = {}
  local function addMs(list, cls, tag)
    for _, ms in ipairs(list or {}) do
      msChips[#msChips + 1] = string.format(
        '<div class="zoho-ms %s"><div class="zoho-ms-name">%s</div><div class="zoho-ms-meta">%s · %s</div></div>',
        cls, zoho.escHtml(ms.name), tag, zoho.escHtml(ms.dueDate ~= "" and ms.dueDate or "No date")
      )
    end
  end
  addMs(snap.milestones and snap.milestones.delayed, "zoho-ms-delayed", "Delayed")
  addMs(snap.milestones and snap.milestones.upcoming, "", "Upcoming")
  addMs(snap.milestones and snap.milestones.completed, "zoho-ms-done", "Done")

  local stopperItems = {}
  for _, t in ipairs(st.overdueTasks or {}) do
    stopperItems[#stopperItems + 1] = "<li><strong>Overdue:</strong> " .. zoho.escHtml(t.name) .. " (" .. zoho.escHtml(t.dueDate) .. ")" .. descSnippet(t.description) .. "</li>"
  end
  for _, b in ipairs(st.criticalIssues or {}) do
    stopperItems[#stopperItems + 1] = "<li><strong>Critical Issue:</strong> " .. zoho.escHtml(b.title) .. " (" .. zoho.escHtml(b.severity) .. ")</li>"
  end
  for _, t in ipairs(st.blockedTasks or {}) do
    stopperItems[#stopperItems + 1] = "<li><strong>Blocked/Priority:</strong> " .. zoho.escHtml(t.name) .. " (" .. zoho.escHtml(t.status) .. ")" .. descSnippet(t.description) .. "</li>"
  end
  local notes = zoho.firstNonBlank(liveManualNotes, st.manualNotes)
  if notes then
    stopperItems[#stopperItems + 1] = "<li><strong>Notes:</strong> " .. zoho.escHtml(notes) .. "</li>"
  end

  local stopperCls = (zoho.len(st.overdueTasks) >= 3 or zoho.len(st.criticalIssues) > 0) and "zoho-stoppers-bad"
    or (#stopperItems == 0 and "zoho-stoppers-ok" or "")
  local stopperHtml = #stopperItems > 0
    and ("<ul>" .. table.concat(stopperItems, "") .. "</ul>")
    or "<span>No active stoppers or critical issues.</span>"

  local href = safeHref(p.url)
  local linkHtml = href and ('<a href="' .. href .. '" target="_blank" rel="noopener">Open in Zoho Projects ↗</a>') or ""
  local pct = math.max(0, math.min(100, tonumber(p.percentComplete) or 0))
  local win = snap.weekWindow or {}

  return table.concat({
    '<div class="zoho-head"><div>',
    '<div class="zoho-title">' .. zoho.escHtml(snap.customer ~= "" and snap.customer or p.name) .. "</div>",
    '<div class="zoho-sub">' .. zoho.escHtml(p.name) .. " · " .. zoho.escHtml(p.status or "Active")
      .. (p.endDate and p.endDate ~= "" and (" · Target " .. zoho.escHtml(p.endDate)) or "") .. "</div>",
    '</div><span class="zoho-badge ' .. hClass .. '">' .. zoho.escHtml(health) .. "</span></div>",

    '<div class="zoho-bar-row"><div class="zoho-bar"><div class="zoho-bar-fill" style="width:' .. pct .. '%"></div></div>',
    "<span><strong>" .. pct .. "%</strong></span></div>",

    '<div class="zoho-kpis">',
    string.format('<div class="zoho-kpi %s"><div class="zoho-kpi-val">%d/%d</div><div class="zoho-kpi-lbl">Tasks Done (%d overdue)</div></div>',
      (m.tasksOverdue or 0) > 0 and "zoho-kpi-bad" or "", m.tasksCompleted or 0, m.tasksTotal or 0, m.tasksOverdue or 0),
    string.format('<div class="zoho-kpi"><div class="zoho-kpi-val">%d/%d</div><div class="zoho-kpi-lbl">Milestones</div></div>',
      m.milestonesCompleted or 0, m.milestonesTotal or 0),
    string.format('<div class="zoho-kpi %s"><div class="zoho-kpi-val">%d</div><div class="zoho-kpi-lbl">Open Issues (%d crit)</div></div>',
      (m.criticalIssuesCount or 0) > 0 and "zoho-kpi-bad" or "", m.issuesOpen or 0, m.criticalIssuesCount or 0),
    string.format('<div class="zoho-kpi zoho-kpi-good"><div class="zoho-kpi-val">%d</div><div class="zoho-kpi-lbl">Done This Week</div></div>',
      m.completedThisWeekCount or 0),
    "</div>",

    '<div class="zoho-sec-lbl">Milestones</div>',
    #msChips > 0 and ('<div class="zoho-ms-strip">' .. table.concat(msChips, "") .. "</div>") or '<div class="zoho-sub">No milestones synced.</div>',

    '<div class="zoho-sec-lbl">Stoppers &amp; Risks</div>',
    '<div class="zoho-stoppers ' .. stopperCls .. '">' .. stopperHtml .. "</div>",

    '<div class="zoho-foot"><span>Window: ' .. zoho.escHtml(win.start or "") .. " → " .. zoho.escHtml(win["end"] or "")
      .. " · Synced: " .. zoho.escHtml(snap.lastSync or "never") .. "</span>" .. linkHtml .. "</div>",
  }, "\n")
end

function zoho.dashboard(projectId)
  local text, fm = currentTextAndFm()
  local pid = zoho.firstNonBlank(projectId, fm.zoho_project_id)
  if zoho.isBlank(pid) then
    return widget.new {
      html = '<div class="zoho-sub">No Zoho project linked yet. Click <strong>Link Zoho Project</strong> to add a Project ID.</div>',
      display = "block",
      cssClasses = { "zoho-dashboard" },
    }
  end
  local snap = zoho.getSnapshot(pid)
  if not snap then
    return widget.new {
      html = '<div class="zoho-sub">Linked to Zoho Project <code>' .. zoho.escHtml(pid)
        .. "</code>. Click <strong>Sync Zoho</strong> to load live status.</div>",
      display = "block",
      cssClasses = { "zoho-dashboard" },
    }
  end
  return widget.new {
    html = zoho.renderDashboardHtml(snap, zoho.extractStoppersNotes(text)),
    display = "block",
    cssClasses = { "zoho-dashboard" },
  }
end

local function mdTable(headers, rows, emptyMsg)
  if #rows == 0 then return "_" .. emptyMsg .. "_" end
  local sep = {}
  for i = 1, #headers do sep[i] = "---" end
  local out = { "| " .. table.concat(headers, " | ") .. " |", "| " .. table.concat(sep, " | ") .. " |" }
  for _, r in ipairs(rows) do
    local cells = {}
    for i = 1, #headers do cells[i] = escCell(r[i] or "") end
    out[#out + 1] = "| " .. table.concat(cells, " | ") .. " |"
  end
  return table.concat(out, "\n")
end

function zoho.renderSnapshotMarkdown(snap)
  local p, win = snap.project or {}, snap.weekWindow or {}
  local out = {
    "### Project Overview",
    string.format("- **Project:** %s (`%s`) — **%s** (%d%%)", p.name or "", p.id or "", p.health or "On Track", p.percentComplete or 0),
    string.format("- **Owner:** %s | **Dates:** %s → %s | **Last Sync:** %s",
      p.owner ~= "" and p.owner or "Unassigned", p.startDate ~= "" and p.startDate or "—",
      p.endDate ~= "" and p.endDate or "—", snap.lastSync or ""),
  }

  -- Milestones
  local msRows = {}
  local function pushMs(list, badge)
    for _, ms in ipairs(list or {}) do
      msRows[#msRows + 1] = { badge, ms.name, ms.dueDate ~= "" and ms.dueDate or "—", ms.owner ~= "" and ms.owner or "—", tostring(ms.percentComplete or 0) .. "%" }
    end
  end
  pushMs(snap.milestones and snap.milestones.delayed, "🔴 Delayed")
  pushMs(snap.milestones and snap.milestones.upcoming, "🔵 Upcoming")
  pushMs(snap.milestones and snap.milestones.completed, "✅ Completed")
  out[#out + 1] = "\n### Milestones\n" .. mdTable({ "State", "Milestone", "Due", "Owner", "%" }, msRows, "No milestones.")

  -- Weekly highlights
  local wkRows = {}
  for _, ms in ipairs((snap.completedThisWeek and snap.completedThisWeek.milestones) or {}) do
    wkRows[#wkRows + 1] = { "Milestone", ms.name, "—", ms.owner, ms.completedAt }
  end
  for _, t in ipairs((snap.completedThisWeek and snap.completedThisWeek.tasks) or {}) do
    local desc = (t.description and t.description ~= "") and t.description or "—"
    wkRows[#wkRows + 1] = { "Task", t.name, desc, t.assignee, t.completedAt }
  end
  out[#out + 1] = string.format("\n### Completed This Week (%s → %s)\n%s",
    win.start or "", win["end"] or "", mdTable({ "Type", "Item", "Description", "Owner", "Completed" }, wkRows, "Nothing completed in this window."))

  -- Active & overdue tasks
  local overdueIds = {}
  for _, t in ipairs((snap.stoppers and snap.stoppers.overdueTasks) or {}) do overdueIds[t.id] = true end
  local taskRows = {}
  for _, t in ipairs(snap.activeTasks or {}) do
    local due = (t.dueDate ~= "" and t.dueDate or "—") .. (overdueIds[t.id] and " ⚠️" or "")
    local desc = (t.description and t.description ~= "") and t.description or "—"
    taskRows[#taskRows + 1] = { t.name, desc, t.status, t.priority, t.assignee, due, tostring(t.percentComplete or 0) .. "%" }
  end
  out[#out + 1] = "\n### Active Tasks\n" .. mdTable({ "Task", "Description", "Status", "Priority", "Assignee", "Due", "%" }, taskRows, "No open tasks.")

  -- Open issues
  local issueRows = {}
  for _, b in ipairs(snap.openIssues or {}) do
    issueRows[#issueRows + 1] = { b.title, b.severity, b.status, b.assignee, b.dueDate ~= "" and b.dueDate or "—" }
  end
  out[#out + 1] = "\n### Open Issues\n" .. mdTable({ "Issue", "Severity", "Status", "Assignee", "Due" }, issueRows, "No open issues.")

  return table.concat(out, "\n")
end
```
