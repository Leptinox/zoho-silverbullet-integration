# Zoho Projects — Dashboard & Markdown Renderer

Provides `space-style` theming, inline `widget.new` action buttons, Dashboard-compatible chip/progress/bar widgets (`Library/silverbulletmd/Dashboard`), the cached `${zoho.dashboard()}` card, and the prettified Markdown snapshot rendered inside `<!-- ZOHO:START --> ... <!-- ZOHO:END -->`.

```space-style
.zoho-dashboard {
  --z-bg: var(--background-primary, #ffffff);
  --z-soft: var(--background-secondary, #f5f7fa);
  --z-border: var(--ui-surface-border-color, var(--ui-border-color, rgba(15, 23, 42, 0.14)));
  --z-text: var(--text-color, #0f172a);
  --z-muted: var(--subtle-color, var(--text-muted, #64748b));
  --z-accent: var(--tone-accent, var(--ui-accent-color, #2563eb));
  --z-good: var(--tone-success, #15803d);
  --z-good-bg: var(--tone-success-soft, rgba(22, 163, 74, 0.12));
  --z-warn: var(--tone-warning, #b45309);
  --z-warn-bg: var(--tone-warning-soft, rgba(245, 158, 11, 0.15));
  --z-bad: var(--tone-danger, #b91c1c);
  --z-bad-bg: var(--tone-danger-soft, rgba(220, 38, 38, 0.12));
  border: 1px solid var(--z-border); border-radius: 12px; background: var(--z-bg);
  color: var(--z-text); padding: 1rem 1.1rem; margin: 0.75rem 0 1rem; font-size: 0.92rem;
}
html[data-sb-scheme="dark"] .zoho-dashboard, .sb-dark .zoho-dashboard {
  --z-bg: var(--background-primary, #0f172a); --z-soft: var(--background-secondary, #172033);
  --z-border: var(--ui-surface-border-color, var(--ui-border-color, rgba(148, 163, 184, 0.25)));
  --z-text: var(--text-color, #e2e8f0); --z-muted: var(--subtle-color, var(--text-muted, #94a3b8));
  --z-good: var(--tone-success, #4ade80); --z-warn: var(--tone-warning, #fbbf24); --z-bad: var(--tone-danger, #f87171);
}
.zoho-head { display: flex; justify-content: space-between; align-items: flex-start; gap: 0.75rem; flex-wrap: wrap; }
.zoho-title { font-size: 1.1rem; font-weight: 700; }
.zoho-sub { color: var(--z-muted); font-size: 0.82rem; margin-top: 0.15rem; }
.zoho-badge { border-radius: 999px; padding: 0.2rem 0.65rem; font-size: 0.78rem; font-weight: 700; }
.zoho-health-on-track { color: var(--z-good); background: var(--z-good-bg); }
.zoho-health-at-risk  { color: var(--z-warn); background: var(--z-warn-bg); }
.zoho-health-delayed  { color: var(--z-bad);  background: var(--z-bad-bg); }
.zoho-bar-row { display: flex; align-items: center; gap: 0.65rem; margin: 0.75rem 0; font-variant-numeric: tabular-nums; }
.zoho-bar { flex: 1; height: 9px; border-radius: 999px; background: var(--z-soft); border: 1px solid var(--z-border); overflow: hidden; }
.zoho-bar-fill { height: 100%; background: linear-gradient(90deg, var(--z-accent), var(--z-good)); }
.zoho-kpis { display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 0.5rem; margin: 0.75rem 0; }
.zoho-kpi { background: var(--z-soft); border: 1px solid var(--z-border); border-radius: 8px; padding: 0.55rem 0.65rem; }
.zoho-kpi-val { font-size: 1.25rem; font-weight: 700; line-height: 1.15; font-variant-numeric: tabular-nums; }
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

/* Tone variables & fallback chip/bar/progress styles compatible with Library/silverbulletmd/Dashboard */
.zoho-tone-success { --z-tone: var(--tone-success, #15803d); --z-tone-soft: var(--tone-success-soft, rgba(22, 163, 74, 0.14)); }
.zoho-tone-warning { --z-tone: var(--tone-warning, #b45309); --z-tone-soft: var(--tone-warning-soft, rgba(245, 158, 11, 0.16)); }
.zoho-tone-danger  { --z-tone: var(--tone-danger, #b91c1c);  --z-tone-soft: var(--tone-danger-soft, rgba(220, 38, 38, 0.14)); }
.zoho-tone-info    { --z-tone: var(--tone-info, #0369a1);    --z-tone-soft: var(--tone-info-soft, rgba(2, 132, 199, 0.14)); }
.zoho-tone-accent  { --z-tone: var(--tone-accent, #6d28d9);  --z-tone-soft: var(--tone-accent-soft, rgba(124, 58, 237, 0.14)); }
.zoho-tone-neutral { --z-tone: var(--tone-neutral, #475569); --z-tone-soft: var(--tone-neutral-soft, rgba(100, 116, 139, 0.14)); }

html[data-sb-scheme="dark"] .zoho-tone-success, .sb-dark .zoho-tone-success { --z-tone: var(--tone-success, #4ade80); --z-tone-soft: var(--tone-success-soft, rgba(74, 222, 128, 0.16)); }
html[data-sb-scheme="dark"] .zoho-tone-warning, .sb-dark .zoho-tone-warning { --z-tone: var(--tone-warning, #fbbf24); --z-tone-soft: var(--tone-warning-soft, rgba(251, 191, 36, 0.16)); }
html[data-sb-scheme="dark"] .zoho-tone-danger,  .sb-dark .zoho-tone-danger  { --z-tone: var(--tone-danger, #f87171);  --z-tone-soft: var(--tone-danger-soft, rgba(248, 113, 113, 0.16)); }
html[data-sb-scheme="dark"] .zoho-tone-info,    .sb-dark .zoho-tone-info    { --z-tone: var(--tone-info, #38bdf8);    --z-tone-soft: var(--tone-info-soft, rgba(56, 189, 248, 0.16)); }
html[data-sb-scheme="dark"] .zoho-tone-accent,  .sb-dark .zoho-tone-accent  { --z-tone: var(--tone-accent, #c084fc);  --z-tone-soft: var(--tone-accent-soft, rgba(192, 132, 252, 0.16)); }
html[data-sb-scheme="dark"] .zoho-tone-neutral, .sb-dark .zoho-tone-neutral { --z-tone: var(--tone-neutral, #cbd5e1); --z-tone-soft: var(--tone-neutral-soft, rgba(148, 163, 184, 0.18)); }

.zoho-chip {
  display: inline-block;
  padding: 0 5px;
  margin: 0 1px 0 0;
  border-radius: 6px;
  font-size: 0.88em;
  line-height: inherit;
  white-space: nowrap;
  vertical-align: baseline;
  color: var(--sb-tone, var(--z-tone, var(--tone-neutral, #475569)));
  background: var(--sb-tone-soft, var(--z-tone-soft, var(--tone-neutral-soft, rgba(100, 116, 139, 0.14))));
  border: 1px solid color-mix(in srgb, var(--sb-tone, var(--z-tone, currentColor)) 25%, transparent);
}

.zoho-prog {
  display: inline-flex;
  align-items: center;
  gap: 0.35em;
  white-space: nowrap;
  vertical-align: middle;
  font-variant-numeric: tabular-nums;
}
.zoho-prog-track {
  display: inline-block;
  flex-shrink: 0;
  width: 2.6em;
  height: 0.45em;
  border-radius: 3px;
  overflow: hidden;
  background: var(--sb-tone-soft, var(--z-tone-soft, rgba(100, 116, 139, 0.22)));
}
.zoho-prog-fill {
  display: block;
  height: 100%;
  border-radius: inherit;
  background: var(--sb-tone, var(--z-tone, var(--ui-accent-color, #2563eb)));
}
.zoho-prog-val {
  font-size: 0.85em;
  color: var(--subtle-color, var(--text-muted, inherit));
  white-space: nowrap;
}

.zoho-bars {
  display: grid;
  grid-template-columns: minmax(4em, max-content) 1fr auto;
  gap: 0.3em 0.75em;
  align-items: center;
}
.zoho-bars-row {
  display: grid;
  grid-column: 1 / -1;
  grid-template-columns: subgrid;
  align-items: center;
}
.zoho-bars-label { font-size: 0.84em; }
.zoho-bars-track {
  height: 0.5em;
  min-width: 4em;
  border-radius: 3px;
  overflow: hidden;
  background: var(--sb-tone-soft, var(--z-tone-soft, rgba(100, 116, 139, 0.18)));
}
.zoho-bars-fill {
  display: block;
  height: 100%;
  border-radius: inherit;
  background: var(--sb-tone, var(--z-tone, var(--ui-accent-color, #2563eb)));
}
.zoho-bars-value {
  text-align: right;
  font-size: 0.84em;
  color: var(--subtle-color, var(--text-muted, #64748b));
  font-variant-numeric: tabular-nums;
}

/* Drop SilverBullet's inline widget box around inline chips & progress meters */
#sb-main .cm-editor .sb-lua-directive-inline:has(> .zoho-chip),
#sb-main .cm-editor .sb-lua-directive-inline:has(> .zoho-prog) {
  border: none;
  border-radius: 0;
  padding: 0;
}

@media (max-width: 640px) { .zoho-kpis { grid-template-columns: repeat(2, minmax(0, 1fr)); } }
```

```space-lua
-- priority: 50
zoho = zoho or {}
zoho.modules = zoho.modules or {}
zoho.modules.Renderer = true
zoho.moduleVersions = zoho.moduleVersions or {}
zoho.moduleVersions.Renderer = "2.2.0"

local HTML_ESC = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&#39;" }
function zoho.escHtml(s)
  return (tostring(s or ""):gsub("[&<>\"']", HTML_ESC))
end

local function escCell(s)
  return zoho.trim(tostring(s or ""):gsub("|", "\\|"):gsub("\r?\n", " "):gsub("  +", " "))
end

local VALID_TONES = {
  success = true, warning = true, danger = true,
  info = true, neutral = true, accent = true,
}

local function normalizeTone(tone)
  return VALID_TONES[tone] and tone or "neutral"
end

function zoho.healthTone(health)
  local h = tostring(health or ""):lower()
  if h == "delayed" then return "danger" end
  if h == "at risk" then return "warning" end
  if h == "on track" then return "success" end
  return "neutral"
end

function zoho.milestoneTone(state)
  local s = tostring(state or ""):lower()
  if s:find("delay", 1, true) or s:find("overdue", 1, true) then return "danger" end
  if s:find("complet", 1, true) or s:find("done", 1, true) or s:find("closed", 1, true) then return "success" end
  if s:find("upcom", 1, true) or s:find("open", 1, true) or s:find("active", 1, true) then return "info" end
  return "neutral"
end

function zoho.statusTone(status)
  local s = zoho.trim(status):lower()
  if s == "" then return "neutral" end
  if s:find("complet", 1, true) or s:find("closed", 1, true) or s:find("done", 1, true)
    or s:find("resolv", 1, true) or s:find("fixed", 1, true) or s:find("verif", 1, true) or s:find("ship", 1, true) then
    return "success"
  end
  if s:find("block", 1, true) or s:find("stall", 1, true) or s:find("reject", 1, true)
    or s:find("cancel", 1, true) or s:find("fail", 1, true) then
    return "danger"
  end
  local settings = zoho.getSettings and zoho.getSettings() or nil
  if s:find("hold", 1, true) or s:find("wait", 1, true) or s:find("paus", 1, true)
    or s:find("pend", 1, true) or s:find("defer", 1, true) or s:find("reopen", 1, true)
    or (settings and zoho.containsAny(status, settings.blockedStatuses)) then
    return "warning"
  end
  if s:find("review", 1, true) or s:find("qa", 1, true) or s:find("test", 1, true)
    or s:find("uat", 1, true) or s:find("approv", 1, true) or s:find("stag", 1, true) then
    return "accent"
  end
  if s:find("progress", 1, true) or s:find("active", 1, true) or s:find("work", 1, true)
    or s:find("start", 1, true) or s:find("assign", 1, true) or s:find("dev", 1, true) then
    return "info"
  end
  return "neutral"
end

function zoho.priorityTone(priority)
  local p = zoho.trim(priority):lower()
  if p == "" or p == "none" then return "neutral" end
  if p:find("crit", 1, true) or p:find("urgent", 1, true) or p:find("block", 1, true)
    or p:find("immed", 1, true) or p:find("p1", 1, true) or p:find("sev1", 1, true) then
    return "danger"
  end
  local settings = zoho.getSettings and zoho.getSettings() or nil
  if p:find("high", 1, true) or p:find("p2", 1, true) or p:find("sev2", 1, true)
    or (settings and zoho.containsAny(priority, settings.highPriorities)) then
    return "warning"
  end
  if p:find("med", 1, true) or p:find("norm", 1, true) or p:find("mod", 1, true) then
    return "info"
  end
  return "neutral"
end

function zoho.severityTone(severity)
  local s = zoho.trim(severity):lower()
  if s == "" or s == "none" then return "neutral" end
  local settings = zoho.getSettings and zoho.getSettings() or nil
  if (settings and zoho.containsAny(severity, settings.criticalSeverities))
    or s:find("crit", 1, true) or s:find("show", 1, true) or s:find("block", 1, true)
    or s:find("sev1", 1, true) or s:find("p1", 1, true) then
    return "danger"
  end
  if (settings and zoho.containsAny(severity, settings.highSeverities))
    or s:find("high", 1, true) or s:find("major", 1, true) or s:find("urgent", 1, true)
    or s:find("sev2", 1, true) or s:find("p2", 1, true) then
    return "warning"
  end
  if s:find("med", 1, true) or s:find("norm", 1, true) or s:find("mod", 1, true) then
    return "info"
  end
  return "neutral"
end

-- Inline chip widget styled with Library/silverbulletmd/Dashboard's `.sb-chip` & `.sb-tone-*` classes.
-- Always returns an HTML string (not a DOM node) so SilverBullet Markdown table cells render it
-- instead of stringifying `{html = {}, _isWidget = true}`.
function zoho.chip(label, tone, title)
  local t = normalizeTone(tone)
  local txt = tostring(label or "")
  local titleAttr = (title and title ~= "") and (' title="' .. zoho.escHtml(title) .. '"') or ""
  return widget.new {
    html = '<span class="sb-chip zoho-chip sb-tone-' .. t .. ' zoho-tone-' .. t .. '"' .. titleAttr .. ">"
      .. zoho.escHtml(txt) .. "</span>",
    display = "inline",
  }
end

-- Compact inline progress bar + percentage for Markdown tables.
function zoho.progress(pct)
  local n = math.max(0, math.min(100, math.floor((tonumber(pct) or 0) + 0.5)))
  local t = n >= 100 and "success" or (n >= 50 and "info" or (n > 0 and "accent" or "neutral"))
  return widget.new {
    html = string.format(
      '<span class="zoho-prog sb-tone-%s zoho-tone-%s" title="%d%%"><span class="zoho-prog-track"><span class="zoho-prog-fill" style="width:%d%%"></span></span><span class="zoho-prog-val">%d%%</span></span>',
      t, t, n, n, n
    ),
    display = "inline",
  }
end

local function buildStatusBarRows(snap)
  local counts, order = {}, {}
  local function bump(label, tone)
    local key = zoho.trim(label)
    if key == "" then key = "Unspecified" end
    if not counts[key] then
      counts[key] = { label = key, value = 0, tone = tone }
      order[#order + 1] = key
    end
    counts[key].value = counts[key].value + 1
  end
  for _, t in ipairs(snap.activeTasks or {}) do
    bump(t.status, zoho.statusTone(t.status))
  end
  local doneCount = (snap.metrics and snap.metrics.tasksCompleted) or 0
  if doneCount > 0 then
    counts["Completed"] = { label = "Completed", value = doneCount, tone = "success" }
    local seen = false
    for _, k in ipairs(order) do if k == "Completed" then seen = true break end end
    if not seen then order[#order + 1] = "Completed" end
  end
  local rows = {}
  for _, k in ipairs(order) do rows[#rows + 1] = counts[k] end
  table.sort(rows, function(a, b)
    if a.value ~= b.value then return a.value > b.value end
    return a.label < b.label
  end)
  return rows
end

local function renderBarsHtml(rows)
  if #rows == 0 then return "" end
  local maxVal = 0
  for _, r in ipairs(rows) do if r.value > maxVal then maxVal = r.value end end
  local out = { '<div class="zoho-bars">' }
  for _, r in ipairs(rows) do
    local t = normalizeTone(r.tone)
    local w = maxVal > 0 and math.floor((r.value * 100 / maxVal) + 0.5) or 0
    out[#out + 1] = string.format(
      '<div class="zoho-bars-row sb-tone-%s zoho-tone-%s"><span class="zoho-bars-label">%s</span><span class="zoho-bars-track"><span class="zoho-bars-fill" style="width:%d%%"></span></span><span class="zoho-bars-value">%d</span></div>',
      t, t, zoho.escHtml(r.label), w, r.value
    )
  end
  out[#out + 1] = "</div>"
  return table.concat(out, "")
end

-- Horizontal task status distribution bars (delegates to widgets.bars when Dashboard library is installed).
function zoho.statusBars(projectId)
  local text = ""
  if type(editor) == "table" and type(editor.getText) == "function" then
    local ok, t = pcall(editor.getText)
    if ok and type(t) == "string" then text = t end
  end
  local fm = zoho.parseFrontmatter(text).map
  local pid = zoho.firstNonBlank(projectId, fm.zoho_project_id)
  local snap = not zoho.isBlank(pid) and zoho.getSnapshot(pid) or nil
  local rows = snap and buildStatusBarRows(snap) or {}
  if type(widgets) == "table" and type(widgets.bars) == "function" then
    return widgets.bars(rows)
  end
  if #rows == 0 then
    return widget.new { html = '<div class="zoho-sub">No tasks synced.</div>', display = "block" }
  end
  return widget.new { html = renderBarsHtml(rows), display = "block" }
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

-- Deprecated: Link button removed in favor of editing frontmatter directly.
-- Kept as a no-op so existing pages containing `${zoho.linkButton()}` render cleanly.
function zoho.linkButton()
  return ""
end

local function currentTextAndFm()
  local text = ""
  if type(editor) == "table" and type(editor.getText) == "function" then
    local ok, t = pcall(editor.getText)
    if ok and type(t) == "string" then text = t end
  end
  return text, zoho.parseFrontmatter(text).map
end

local function inlineChipHtml(label, tone)
  local t = normalizeTone(tone)
  return '<span class="sb-chip zoho-chip sb-tone-' .. t .. ' zoho-tone-' .. t .. '">' .. zoho.escHtml(label) .. "</span>"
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
    stopperItems[#stopperItems + 1] = "<li>" .. inlineChipHtml("Overdue", "danger") .. " " .. zoho.escHtml(t.name) .. " (" .. zoho.escHtml(t.dueDate) .. ")" .. descSnippet(t.description) .. "</li>"
  end
  for _, b in ipairs(st.criticalIssues or {}) do
    stopperItems[#stopperItems + 1] = "<li>" .. inlineChipHtml("Critical Issue", "danger") .. " " .. zoho.escHtml(b.title) .. " (" .. zoho.escHtml(b.severity) .. ")</li>"
  end
  for _, t in ipairs(st.blockedTasks or {}) do
    stopperItems[#stopperItems + 1] = "<li>" .. inlineChipHtml(t.status ~= "" and t.status or "Blocked", zoho.statusTone(t.status)) .. " " .. zoho.escHtml(t.name) .. descSnippet(t.description) .. "</li>"
  end
  local notes = zoho.firstNonBlank(liveManualNotes, st.manualNotes)
  if notes then
    stopperItems[#stopperItems + 1] = "<li>" .. inlineChipHtml("Notes", "info") .. " " .. zoho.escHtml(notes) .. "</li>"
  end

  local stopperCls = (zoho.len(st.overdueTasks) >= 3 or zoho.len(st.criticalIssues) > 0) and "zoho-stoppers-bad"
    or (#stopperItems == 0 and "zoho-stoppers-ok" or "")
  local stopperHtml = #stopperItems > 0
    and ("<ul>" .. table.concat(stopperItems, "") .. "</ul>")
    or "<span>No active stoppers or critical issues.</span>"

  local statusRows = buildStatusBarRows(snap)
  local statusSection = #statusRows > 0
    and ('<div class="zoho-sec-lbl">Tasks by Status</div>' .. renderBarsHtml(statusRows))
    or ""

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

    statusSection,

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
      html = '<div class="zoho-sub">Click on the Sync Zoho button to get project details. Make sure <code>zoho_project_id</code> (and optionally <code>zoho_portal_id</code>) are added to this page\'s frontmatter, then click <strong>Sync Zoho</strong>.</div>',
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

-- Encode a Lua string literal that is also safe inside a Markdown table cell (no raw `|` or newlines).
local function luaCellStr(s)
  local clean = zoho.trim(tostring(s or ""):gsub("\r?\n", " "):gsub("%s+", " "))
  clean = clean:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("|", "\\124")
  return '"' .. clean .. '"'
end

local function chipExpr(label, tone, title)
  if zoho.isBlank(label) then return "—" end
  local t = normalizeTone(tone)
  if title and title ~= "" then
    return "${zoho.chip(" .. luaCellStr(label) .. ", " .. luaCellStr(t) .. ", " .. luaCellStr(title) .. ")}"
  end
  return "${zoho.chip(" .. luaCellStr(label) .. ", " .. luaCellStr(t) .. ")}"
end

local function progressExpr(pct)
  local n = math.max(0, math.min(100, math.floor((tonumber(pct) or 0) + 0.5)))
  return "${zoho.progress(" .. tostring(n) .. ")}"
end

local function shortDate(v)
  local s = zoho.trim(v)
  if s == "" then return "—" end
  local iso = s:match("^(%d%d%d%d%-%d%d%-%d%d)[T ]")
  return iso or s
end

function zoho.renderSnapshotMarkdown(snap)
  local p, win = snap.project or {}, snap.weekWindow or {}
  local out = {
    "### Project Overview",
    string.format("- **Project:** %s (`%s`)", p.name or "", p.id or ""),
    string.format("- **Owner:** %s | **Dates:** %s → %s | **Last Sync:** %s",
      not zoho.isBlank(p.owner) and p.owner or "Unassigned", shortDate(p.startDate),
      shortDate(p.endDate), snap.lastSync or ""),
  }

  -- Milestones
  local msRows = {}
  local function pushMs(list, label, tone)
    for _, ms in ipairs(list or {}) do
      msRows[#msRows + 1] = {
        chipExpr(label, tone),
        ms.name,
        shortDate(ms.dueDate),
        not zoho.isBlank(ms.owner) and ms.owner or "—",
        progressExpr(ms.percentComplete or 0),
      }
    end
  end
  pushMs(snap.milestones and snap.milestones.delayed, "Delayed", "danger")
  pushMs(snap.milestones and snap.milestones.upcoming, "Upcoming", "info")
  pushMs(snap.milestones and snap.milestones.completed, "Completed", "success")
  out[#out + 1] = "\n### Milestones\n" .. mdTable({ "State", "Milestone", "Due", "Owner", "%" }, msRows, "No milestones.")

  -- Weekly highlights
  local wkRows = {}
  for _, ms in ipairs((snap.completedThisWeek and snap.completedThisWeek.milestones) or {}) do
    wkRows[#wkRows + 1] = {
      chipExpr("Milestone", "accent"),
      ms.name,
      "—",
      not zoho.isBlank(ms.owner) and ms.owner or "—",
      shortDate(ms.completedAt),
    }
  end
  for _, t in ipairs((snap.completedThisWeek and snap.completedThisWeek.tasks) or {}) do
    local desc = (t.description and t.description ~= "") and t.description or "—"
    wkRows[#wkRows + 1] = {
      chipExpr("Task", "success"),
      t.name,
      desc,
      not zoho.isBlank(t.assignee) and t.assignee or "—",
      shortDate(t.completedAt),
    }
  end
  out[#out + 1] = string.format("\n### Completed This Week (%s → %s)\n%s",
    win.start or "", win["end"] or "", mdTable({ "Type", "Item", "Description", "Owner", "Completed" }, wkRows, "Nothing completed in this window."))

  -- Active & overdue tasks
  local overdueIds = {}
  for _, t in ipairs((snap.stoppers and snap.stoppers.overdueTasks) or {}) do overdueIds[t.id] = true end
  local taskRows = {}
  for _, t in ipairs(snap.activeTasks or {}) do
    local dueTxt = shortDate(t.dueDate)
    local dueCell = dueTxt ~= "—" and (overdueIds[t.id] and chipExpr(dueTxt, "danger", "Overdue") or dueTxt) or "—"
    local desc = (t.description and t.description ~= "") and t.description or "—"
    taskRows[#taskRows + 1] = {
      t.name,
      desc,
      chipExpr(t.status, zoho.statusTone(t.status)),
      chipExpr(t.priority, zoho.priorityTone(t.priority)),
      not zoho.isBlank(t.assignee) and t.assignee or "—",
      dueCell,
      progressExpr(t.percentComplete or 0),
    }
  end
  out[#out + 1] = "\n### Active Tasks\n" .. mdTable({ "Task", "Description", "Status", "Priority", "Assignee", "Due", "%" }, taskRows, "No open tasks.")

  -- Open issues
  local issueRows = {}
  for _, b in ipairs(snap.openIssues or {}) do
    issueRows[#issueRows + 1] = {
      b.title,
      chipExpr(b.severity, zoho.severityTone(b.severity)),
      chipExpr(b.status, zoho.statusTone(b.status)),
      not zoho.isBlank(b.assignee) and b.assignee or "—",
      shortDate(b.dueDate),
    }
  end
  out[#out + 1] = "\n### Open Issues\n" .. mdTable({ "Issue", "Severity", "Status", "Assignee", "Due" }, issueRows, "No open issues.")

  return table.concat(out, "\n")
end
```
