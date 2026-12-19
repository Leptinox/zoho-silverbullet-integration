-- End-to-end Lua 5.4 test suite for all SilverBullet v3 Space Lua modules.
-- Extracts and runs the actual ```space-lua blocks from space/Library/ZohoProjects/*.md.

local ROOT = arg[1] or "."

-- Minimal JSON decoder used only inside the test harness to simulate SilverBullet's js.window.JSON.parse
local function testJsonDecode(str)
  local i, n = 1, #str
  local function skipWs()
    while i <= n and str:sub(i, i):match("%s") do i = i + 1 end
  end
  local parseVal
  local function parseStr()
    i = i + 1
    local out = {}
    while i <= n do
      local c = str:sub(i, i)
      if c == '"' then i = i + 1; return table.concat(out) end
      if c == "\\" then
        i = i + 1
        local e = str:sub(i, i)
        local map = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }
        if map[e] then out[#out + 1] = map[e]; i = i + 1
        elseif e == "u" then
          local hex = str:sub(i + 1, i + 4)
          out[#out + 1] = utf8.char(tonumber(hex, 16))
          i = i + 5
        end
      else
        out[#out + 1] = c; i = i + 1
      end
    end
    error("unterminated string")
  end
  local function parseArr()
    i = i + 1; skipWs()
    local arr = {}
    if str:sub(i, i) == "]" then i = i + 1; return arr end
    while true do
      skipWs(); arr[#arr + 1] = parseVal(); skipWs()
      local c = str:sub(i, i)
      if c == "]" then i = i + 1; return arr end
      assert(c == ",", "expected , in array at " .. i)
      i = i + 1
    end
  end
  local function parseObj()
    i = i + 1; skipWs()
    local obj = {}
    if str:sub(i, i) == "}" then i = i + 1; return obj end
    while true do
      skipWs(); local k = parseStr(); skipWs()
      assert(str:sub(i, i) == ":", "expected : at " .. i); i = i + 1
      skipWs(); obj[k] = parseVal(); skipWs()
      local c = str:sub(i, i)
      if c == "}" then i = i + 1; return obj end
      assert(c == ",", "expected , in object at " .. i)
      i = i + 1
    end
  end
  parseVal = function()
    skipWs()
    local c = str:sub(i, i)
    if c == '"' then return parseStr() end
    if c == "[" then return parseArr() end
    if c == "{" then return parseObj() end
    if str:sub(i, i + 3) == "true" then i = i + 4; return true end
    if str:sub(i, i + 4) == "false" then i = i + 5; return false end
    if str:sub(i, i + 3) == "null" then i = i + 4; return nil end
    local num = str:match("^%-?%d+%.?%d*[eE]?[%+%-]?%d*", i)
    assert(num and #num > 0, "unexpected token at " .. i .. ": " .. str:sub(i, i + 10))
    i = i + #num
    return tonumber(num)
  end
  return parseVal()
end

-- Extract all space-lua blocks in priority order
local modules = {
  "Config.md", "Auth.md", "Api.md", "Analytics.md", "Renderer.md", "Copilot.md", "Commands.md"
}

-- Mock SilverBullet MD v3 runtime globals
local store, pages, notifications, commands, fetchQueue, promptQueue, consoleLogs = {}, {}, {}, {}, {}, {}, {}
local currentPage = nil

js = {
  window = {
    JSON = { parse = testJsonDecode },
    console = {
      log = function(m) consoleLogs[#consoleLogs + 1] = { level = "log", msg = m } end,
      info = function(m) consoleLogs[#consoleLogs + 1] = { level = "info", msg = m } end,
      warn = function(m) consoleLogs[#consoleLogs + 1] = { level = "warn", msg = m } end,
      error = function(m) consoleLogs[#consoleLogs + 1] = { level = "error", msg = m } end,
    },
  },
}
clientStore = {
  get = function(k) return store[k] end,
  set = function(k, v) store[k] = v end,
  delete = function(k) store[k] = nil end,
}
config = { get = function() return nil end }
editor = {
  getCurrentPage = function() return currentPage end,
  getText = function() return pages[currentPage] or "" end,
  setText = function(t) pages[currentPage] = t end,
  navigate = function(p) currentPage = p end,
  flashNotification = function(msg, lvl) notifications[#notifications + 1] = { msg = msg, lvl = lvl } end,
  prompt = function(label, def)
    if #promptQueue > 0 then return table.remove(promptQueue, 1) end
    return def
  end,
}
space = {
  readPage = function(p) return pages[p] or "" end,
  writePage = function(p, t) pages[p] = t end,
}
widget = { new = function(spec) return spec end }
command = { define = function(spec) commands[spec.name] = spec end }
net = {
  proxyFetch = function(url, opts)
    local fn = table.remove(fetchQueue, 1)
    assert(fn, "Unexpected net.proxyFetch call: " .. tostring(url))
    return fn(url, opts)
  end,
}

local function extractSpaceLua(path)
  local fh = assert(io.open(path, "r"))
  local content = fh:read("*a")
  fh:close()
  local blocks = {}
  for code in content:gmatch("```space%-lua\n(.-)\n```") do
    blocks[#blocks + 1] = code
  end
  assert(#blocks > 0, "No space-lua block found in " .. path)
  return table.concat(blocks, "\n")
end

for _, name in ipairs(modules) do
  local path = ROOT .. "/space/Library/ZohoProjects/" .. name
  local code = extractSpaceLua(path)
  local chunk, err = load(code, "@" .. name)
  assert(chunk, "Lua load failed for " .. name .. ": " .. tostring(err))
  chunk()
end

local passed = 0
local function test(name, fn)
  store, pages, notifications, fetchQueue, promptQueue, consoleLogs, currentPage = {}, {}, {}, {}, {}, {}, nil
  zoho._logs = {}
  fn()
  passed = passed + 1
  print("PASS: " .. name)
end

-- 1. Commands registered
test("registers all 7 SilverBullet v3 commands", function()
  local expected = {
    "Zoho: Configure", "Zoho: Link Project ID",
    "Zoho: Sync Current Project", "Zoho: Trigger Copilot Studio Agent", "Zoho: Clear Cache",
    "Zoho: Diagnose", "Zoho: Inspect Raw API",
  }
  for _, c in ipairs(expected) do assert(commands[c], "Missing command: " .. c) end
  assert(commands["Zoho: Create Customer Project"] == nil, "Removed command should not be registered")
  assert(zoho.createCustomerProject == nil, "zoho.createCustomerProject should be removed")
end)

-- 2. Auth caching + 10/10m rate-limit guard
test("Self Client token caching and 10/10m rate-limit guard", function()
  local creds = { dataCenter = "eu", clientId = "cid", clientSecret = "csec", refreshToken = "rtok" }
  store[zoho.KEYS.creds] = zoho.jsonEncode(creds)

  local calls = 0
  local function queueToken(tok)
    fetchQueue[#fetchQueue + 1] = function(url, opts)
      calls = calls + 1
      assert(url == "https://accounts.zoho.eu/oauth/v2/token")
      assert(opts.body:find("grant_type=refresh_token", 1, true))
      return { ok = true, status = 200, body = zoho.jsonEncode({ access_token = tok, expires_in = 3600 }) }
    end
  end

  queueToken("tok-1")
  local t1 = assert(zoho.getAccessToken({ now = 1000 }))
  assert(t1 == "tok-1" and calls == 1)
  -- Cached within 3300s (3600 - 300 buffer)
  local t2 = assert(zoho.getAccessToken({ now = 4200 }))
  assert(t2 == "tok-1" and calls == 1)
  -- Refreshes inside 300s safety buffer
  queueToken("tok-2")
  local t3 = assert(zoho.getAccessToken({ now = 4400 }))
  assert(t3 == "tok-2" and calls == 2)

  -- Hit 10 refreshes in 10 min window (already have 1 at 4400 inside [3800..4400]; 1000 expired)
  for k = 2, 10 do
    queueToken("tok-" .. k)
    assert(zoho.getAccessToken({ now = 4400 + k, force = true }))
  end
  local blocked, err = zoho.getAccessToken({ now = 4420, force = true })
  assert(blocked == nil and err:find("guard", 1, true), "Expected rate-limit guard error")
end)

-- 3. Weekly window + analytics + health scoring
test("ISO week, rolling7, stopper detection, and health badge rules", function()
  local tue = zoho.parseDate("2026-12-15") -- Tuesday
  local iso = zoho.weekWindow("iso", tue)
  assert(iso.start == "2026-12-14" and iso["end"] == "2026-12-20")
  local r7 = zoho.weekWindow("rolling7", tue)
  assert(r7.start == "2026-12-09" and r7["end"] == "2026-12-15")

  local bundle = {
    project = { id = "P1", portalId = "PORT1", name = "Alpha", status = "Active", percentComplete = 0 },
    milestones = {
      { id = "M1", name = "Kickoff", status = "Completed", completed = true, completedAt = "2026-12-14T12:00:00Z", dueDate = "2026-12-14" },
      { id = "M2", name = "Beta", status = "Open", completed = false, dueDate = "2026-12-10" },
    },
    tasks = {
      { id = "T1", name = "Done this week", status = "Closed", completed = true, completedAt = "2026-12-15T09:00:00Z", priority = "Normal" },
      { id = "T2", name = "Done last week", status = "Closed", completed = true, completedAt = "2026-12-10T09:00:00Z", priority = "Normal" },
      { id = "T3", name = "Late task", status = "On Hold", completed = false, dueDate = "2026-12-12", priority = "High" },
    },
    issues = {
      { id = "B1", title = "Crash", severity = "Showstopper", status = "Open", isOpen = true },
    },
  }
  local snap = zoho.buildSnapshot(bundle, { nowDay = tue, customer = "Acme", manualNotes = "- Waiting on VPN" })
  assert(snap.project.health == "Delayed")
  assert(#snap.completedThisWeek.tasks == 1 and snap.completedThisWeek.tasks[1].id == "T1")
  assert(#snap.completedThisWeek.milestones == 1 and snap.completedThisWeek.milestones[1].id == "M1")
  assert(#snap.stoppers.overdueTasks == 1 and #snap.stoppers.blockedTasks == 1 and #snap.stoppers.criticalIssues == 1)
  assert(snap.metrics.completedThisWeekCount == 2 and snap.metrics.tasksTotal == 3)
  assert(snap.project.percentComplete == 67)
end)

-- 4. Paginated sync + idempotent markdown patching + manual notes preservation + dashboard escaping
test("paginated Zoho v3 sync, idempotent patching, and HTML escaping", function()
  store[zoho.KEYS.creds] = zoho.jsonEncode({ dataCenter = "com", clientId = "c", clientSecret = "s", refreshToken = "r", defaultPortalId = "999" })
  store[zoho.KEYS.token] = zoho.jsonEncode({ accessToken = "live-tok", expiresAt = 9999999999, dc = "com", fingerprint = "c|com|1" })

  currentPage = "Customers/Acme"
  pages[currentPage] = table.concat({
    "---",
    'customer: "Acme <Corp>"',
    'zoho_project_id: "42"',
    "---",
    "",
    "# Acme",
    "${zoho.dashboard()}",
    "",
    "<!-- ZOHO:START -->",
    "old data",
    "<!-- ZOHO:END -->",
    "",
    "## Stoppers & Notes",
    "- Customer firewall port 443 blocked",
    "",
    "## Personal Meeting Notes",
    "Keep this untouched!",
  }, "\n")

  -- Project, milestones, tasks page 1, tasks page 2, bugs
  fetchQueue[#fetchQueue + 1] = function(u)
    assert(u:find("/portal/999/projects/42", 1, true))
    return { ok = true, status = 200, body = zoho.jsonEncode({ project = { id_string = "42", name = "Acme <Rollout>", status = { name = "Active" }, percent_complete = 50 } }) }
  end
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({ milestones = { { id = "1", name = "M1", end_date = "2026-12-30", status = "Open" } } }) }
  end
  fetchQueue[#fetchQueue + 1] = function(u)
    assert(u:find("page=1", 1, true))
    return { ok = true, status = 200, body = zoho.jsonEncode({ tasks = { { id = "10", name = "Task A", status = { name = "Open", is_closed_type = false }, end_date = "2026-12-20" } }, page_info = { has_more_pages = true } }) }
  end
  fetchQueue[#fetchQueue + 1] = function(u)
    assert(u:find("page=2", 1, true))
    return { ok = true, status = 200, body = zoho.jsonEncode({ tasks = { { id = "11", name = "Task B", status = { name = "Closed", is_closed_type = true }, completed_time = "2026-12-15T10:00:00Z" } }, page_info = { has_more_pages = false } }) }
  end
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({ bugs = {} }) }
  end
  fetchQueue[#fetchQueue + 1] = function(u)
    assert(u:find("/api/v3/portals", 1, true))
    return { ok = true, status = 200, body = zoho.jsonEncode({ portals = { { id = "999", portal_name = "acmecorp" } } }) }
  end

  local snap = assert(zoho.syncCurrentPage({ nowDay = zoho.parseDate("2026-12-15"), now = 1797357600 }))
  assert(snap.metrics.tasksTotal == 2 and snap.metrics.tasksCompleted == 1)
  assert(pages[currentPage]:find("Keep this untouched!", 1, true))
  assert(not pages[currentPage]:find("old data", 1, true))
  assert(pages[currentPage]:find("Task A", 1, true))
  assert(pages[currentPage]:find('status: "Active"', 1, true), "Expected status frontmatter to be synced from Zoho project")
  assert(pages[currentPage]:find('zoho_last_sync: "2026%-12%-15T'))

  local w = zoho.dashboard()
  assert(w.html:find("Acme &lt;Corp&gt;", 1, true), "Expected HTML escaping in dashboard")
  assert(not w.html:find("<Rollout>", 1, true), "Unescaped HTML tag found")
end)

-- 5. Link Project ID auto-scaffolds plain customer page
test("Link Project ID scaffolds dashboard/buttons/markers on plain pages", function()
  currentPage = "Customers/Beta"
  pages[currentPage] = "# Beta Notes\n\nExisting customer background."
  local ok = zoho.linkProjectToCurrentPage({ projectId = "777", portalId = "999", customer = "Beta Inc", skipSync = true })
  assert(ok)
  local txt = pages[currentPage]
  assert(txt:find('zoho_project_id: "777"', 1, true))
  assert(txt:find("${zoho.syncButton()}", 1, true))
  assert(not txt:find("${zoho.linkButton()}", 1, true), "Scaffold must not include linkButton")
  assert(txt:find("${zoho.dashboard()}", 1, true))
  assert(txt:find("<!-- ZOHO:START -->", 1, true))
  assert(txt:find("Existing customer background.", 1, true))
end)

-- 6. Copilot Studio trigger (200 sync + 202 async + empty arrays encode as [])
test("Copilot dispatch encodes empty arrays as [] and logs 200 sync & 202 async", function()
  store[zoho.KEYS.creds] = zoho.jsonEncode({
    dataCenter = "com", clientId = "c", clientSecret = "s", refreshToken = "r",
    webhookUrl = "https://prod.logic.azure.com/workflows/test", webhookSecret = "top-secret",
  })
  currentPage = "Customers/Acme"
  pages[currentPage] = "---\ncustomer: \"Acme\"\nzoho_project_id: \"42\"\n---\n\n## Stoppers & Notes\n- Waiting on legal\n\n## Copilot Dispatch Log\n\n## Appendix\nKeep below log."

  local snap = zoho.buildSnapshot({
    project = { id = "42", portalId = "999", name = "Acme Rollout", status = "Active", percentComplete = 80 },
    milestones = {}, tasks = {}, issues = {},
  }, { nowDay = zoho.parseDate("2026-12-15"), now = 1797357600, customer = "Acme" })
  zoho.saveSnapshot(snap)

  -- Sync 200 response
  fetchQueue[#fetchQueue + 1] = function(url, opts)
    assert(url == "https://prod.logic.azure.com/workflows/test")
    assert(opts.headers["X-Webhook-Secret"] == "top-secret")
    assert(opts.body:find('"openIssues":%[%]'), "Empty list must encode as []")
    assert(opts.body:find('"manualNotes":"%- Waiting on legal"'))
    return { ok = true, status = 200, body = zoho.jsonEncode({ summary = "Drafted sponsor email." }) }
  end
  local r200, payload = zoho.triggerCopilot({ agentInstructions = "Draft email", now = 1797357600 })
  assert(r200.ok and r200.mode == "sync" and payload.agentInstructions == "Draft email")
  assert(pages[currentPage]:find("Drafted sponsor email.", 1, true))

  -- Async 202 response
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 202, body = "" } end
  local r202 = zoho.triggerCopilot({ agentInstructions = "", now = 1797357660 })
  assert(r202.ok and r202.mode == "async")
  assert(pages[currentPage]:find("202 Accepted", 1, true))
  local logPos = pages[currentPage]:find("202 Accepted", 1, true)
  local appPos = pages[currentPage]:find("## Appendix", 1, true)
  assert(logPos and appPos and logPos < appPos, "Log row must stay before following sections")

  -- Emit live-generated payload JSON for schema verification
  local out = assert(io.open("/tmp/zoho_test_payload.json", "w"))
  out:write(zoho.jsonEncode(payload))
  out:close()
end)

-- 7. Console logging, diagnostics, and missing-module guard
test("logs errors to console and diagnoses loaded/missing modules", function()
  local report = zoho.diagnose()
  assert(#report.loadedModules == 7 and #report.missingModules == 0)
  assert(#consoleLogs >= 1 and consoleLogs[1].msg:find("%[Zoho%]%[INFO%] Diagnostics report"))

  -- Simulate Api.md failing to load (fetchProjectBundle = nil)
  local origFetch = zoho.fetchProjectBundle
  zoho.fetchProjectBundle = nil
  zoho.modules.Api = nil
  currentPage = "Customers/Broken"
  pages[currentPage] = "---\nzoho_project_id: \"123\"\nzoho_portal_id: \"456\"\n---\n"

  local snap, err = zoho.syncCurrentPage()
  assert(snap == nil and err:find("Api.md", 1, true))
  local sawError = false
  for _, entry in ipairs(consoleLogs) do
    if entry.level == "error" and entry.msg:find("Api.md", 1, true) then sawError = true end
  end
  assert(sawError, "Expected missing Api.md error to be logged to console.error")

  local brokenReport = zoho.diagnose()
  assert(#brokenReport.missingModules == 1 and brokenReport.missingModules[1] == "Api")

  -- Restore
  zoho.fetchProjectBundle = origFetch
  zoho.modules.Api = true

  -- Simulate stale module version mismatch (e.g. old Renderer.md left behind after partial update)
  local origRendererVer = zoho.moduleVersions.Renderer
  zoho.moduleVersions.Renderer = nil
  notifications = {}
  local staleReport = zoho.diagnose()
  assert(#staleReport.staleModules == 1 and staleReport.staleModules[1] == "Renderer=legacy",
    "Expected Renderer=legacy in staleModules")
  assert(#notifications >= 1 and notifications[1].lvl == "error" and notifications[1].msg:find("version mismatch", 1, true),
    "Expected version mismatch error notification")
  zoho.moduleVersions.Renderer = origRendererVer
end)

-- 8. Pure-Lua JSON decode fallback works without js.window.JSON
test("reads stored credentials via pure-Lua JSON fallback when js.window is absent", function()
  local savedJs = js
  js = nil
  store[zoho.KEYS.creds] = zoho.jsonEncode({
    dataCenter = "com",
    clientId = "1000.TEST",
    clientSecret = "secret",
    refreshToken = "1000.REFRESH",
    defaultPortalId = "777",
  })
  local creds = zoho.getCredentials()
  js = savedJs
  assert(type(creds) == "table", "Expected decoded credentials table")
  assert(creds.clientId == "1000.TEST" and creds.refreshToken == "1000.REFRESH" and creds.defaultPortalId == "777")
end)

-- 9. SilverBullet Space Lua JS-object regression: `#obj` throws "attempt to get length of a table value"
test("syncs cleanly when decoded JSON objects throw on # (Space Lua JS objects)", function()
  local jsObjMt = {
    __len = function() error("attempt to get length of a table value") end,
    __metatable = "js-object",
  }
  local jsArrMt = { __metatable = "js-array" }
  local function wrapJsValues(v)
    if type(v) ~= "table" then return v end
    local isArr = #v > 0
    for k, child in pairs(v) do v[k] = wrapJsValues(child) end
    setmetatable(v, isArr and jsArrMt or jsObjMt)
    return v
  end
  local origParse = js.window.JSON.parse
  js.window.JSON.parse = function(s) return wrapJsValues(origParse(s)) end
  js.window.Array = { isArray = function(v) return type(v) == "table" and getmetatable(v) == "js-array" end }

  store[zoho.KEYS.creds] = zoho.jsonEncode({
    dataCenter = "in", clientId = "c", clientSecret = "s", refreshToken = "r", defaultPortalId = "60065064693",
  })
  store[zoho.KEYS.token] = zoho.jsonEncode({
    accessToken = "live-tok", expiresAt = 9999999999, dc = "in", fingerprint = "c|in|1",
  })
  currentPage = "Customers/Avianca/projects/Agent 365 Asessment"
  pages[currentPage] = "---\ncustomer: \"Avianca\"\nzoho_project_id: \"358690000001022098\"\nzoho_portal_id: \"60065064693\"\n---\n"

  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({
      project = { id_string = "358690000001022098", name = "Agent 365 Assessment", status = { name = "Active" }, owner = { name = "Juan" } },
    }) }
  end
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({
      milestones = { { id = "1", name = "Discovery", status = { name = "Open" }, owner = { name = "Juan" }, end_date = "2026-12-30" } },
    }) }
  end
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({ tasks = {} }) }
  end
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({ bugs = {} }) }
  end
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({
      portals = { { id = "60065064693", portal_url = "https://projects.zoho.in/portal/synergyadvisorsbiz", name = "Synergy Advisors" } },
    }) }
  end

  local ok, snap = pcall(function()
    return zoho.syncCurrentPage({ nowDay = zoho.parseDate("2026-12-15"), now = 1797357600 })
  end)
  js.window.JSON.parse = origParse
  js.window.Array = nil
  assert(ok and type(snap) == "table", "Expected syncCurrentPage to succeed on JS objects, got: " .. tostring(snap))
  assert(snap.metrics.milestonesTotal == 1 and snap.project.owner == "Juan")
  assert(snap.project.url == "https://projects.zoho.in/portal/synergyadvisorsbiz#zp/projects/358690000001022098",
    "Unexpected project url: " .. tostring(snap.project.url))
  local w = zoho.dashboard()
  assert(w.html:find("Agent 365 Assessment", 1, true))
  assert(w.html:find('href="https://projects.zoho.in/portal/synergyadvisorsbiz#zp/projects/358690000001022098"', 1, true))
end)

-- 10. Task descriptions: HTML stripping, Markdown snapshot rendering, dashboard stopper snippets, and Copilot payload
test("syncs and displays sanitized task descriptions in snapshot, dashboard, and Copilot payload", function()
  store[zoho.KEYS.creds] = zoho.jsonEncode({ dataCenter = "com", clientId = "c", clientSecret = "s", refreshToken = "r", defaultPortalId = "999" })
  store[zoho.KEYS.token] = zoho.jsonEncode({ accessToken = "live-tok", expiresAt = 9999999999, dc = "com", fingerprint = "c|com|1" })

  currentPage = "Customers/DescTest"
  pages[currentPage] = "---\ncustomer: \"DescTest\"\nzoho_project_id: \"55\"\n---\n"

  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({ project = { id_string = "55", name = "Desc Rollout", status = { name = "Active" }, percent_complete = 50 } }) }
  end
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({ milestones = {} }) }
  end
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({
      tasks = {
        {
          id = "101",
          name = "Configure Firewall",
          description = "<p>Open <b>port 443</b> &amp; verify &lt;TLS&gt; | proxy.</p><ul><li>Staging</li><li>Prod</li></ul>",
          status = { name = "Open", is_closed_type = false },
          end_date = "2026-12-10",
        },
        {
          id = "102",
          name = "Ship Docs",
          description = "Published&nbsp;runbook&#39;s v1",
          status = { name = "Closed", is_closed_type = true },
          completed_time = "2026-12-15T10:00:00Z",
        },
        {
          id = "103",
          name = "No Desc Task",
          status = { name = "Open", is_closed_type = false },
          end_date = "2026-12-25",
        },
      },
    }) }
  end
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({ bugs = {} }) }
  end
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({ portals = { { id = "999", portal_name = "desctest" } } }) }
  end

  local snap = assert(zoho.syncCurrentPage({ nowDay = zoho.parseDate("2026-12-15"), now = 1797357600 }))
  local active1 = snap.activeTasks[1]
  assert(active1.description == "Open port 443 & verify <TLS> | proxy.\n- Staging\n- Prod", "Unexpected cleaned desc: " .. tostring(active1.description))
  assert(snap.completedThisWeek.tasks[1].description == "Published runbook's v1")
  assert(snap.activeTasks[2].description == "")

  -- Markdown tables contain Description column with escaped pipe and — fallback
  local md = pages[currentPage]
  assert(md:find("| Task | Description | Status |", 1, true), "Expected Description column in Active Tasks")
  assert(md:find("| Type | Item | Description | Owner | Completed |", 1, true), "Expected Description column in Completed This Week")
  assert(md:find("Open port 443 & verify <TLS> \\| proxy. - Staging - Prod", 1, true), "Expected sanitized & pipe-escaped description in Markdown")
  assert(md:find("Published runbook's v1", 1, true), "Expected completed task description in Markdown")
  assert(md:find("| No Desc Task | — |", 1, true), "Expected em-dash fallback for blank description")

  -- Dashboard HTML shows escaped stopper description snippet
  local w = zoho.dashboard()
  assert(w.html:find("zoho-stopper-desc", 1, true), "Expected stopper description snippet in dashboard")
  assert(w.html:find("Open port 443 &amp; verify &lt;TLS&gt;", 1, true), "Expected HTML-escaped description in dashboard")

  -- Copilot payload includes description on tasks
  local payload = zoho.buildCopilotPayload(snap, { now = 1797357600 })
  assert(payload.completedThisWeek.tasks[1].description == "Published runbook's v1")
  assert(payload.stoppers.overdueTasks[1].description == "Open port 443 & verify <TLS> | proxy.\n- Staging\n- Prod")
end)

-- 11. Dashboard-compatible chip, progress, and status bar widgets + prettified Markdown tables
test("renders Dashboard-compatible chips, progress bars, and status bars in tables and dashboard", function()
  -- Semantic tone mapping
  assert(zoho.healthTone("On Track") == "success")
  assert(zoho.healthTone("At Risk") == "warning")
  assert(zoho.healthTone("Delayed") == "danger")
  assert(zoho.statusTone("In Progress") == "info")
  assert(zoho.statusTone("Blocked") == "danger")
  assert(zoho.statusTone("On Hold") == "warning")
  assert(zoho.statusTone("In Review") == "accent")
  assert(zoho.statusTone("Closed") == "success")
  assert(zoho.statusTone("Open") == "neutral")
  assert(zoho.priorityTone("Urgent") == "danger")
  assert(zoho.priorityTone("High") == "warning")
  assert(zoho.priorityTone("Medium") == "info")
  assert(zoho.priorityTone("Low") == "neutral")
  assert(zoho.severityTone("Showstopper") == "danger")
  assert(zoho.severityTone("Major") == "warning")
  assert(zoho.severityTone("Normal") == "info")

  -- Always returns an inline HTML-string widget (never a DOM node object that breaks in Markdown tables),
  -- styled with Library/silverbulletmd/Dashboard's .sb-chip and .sb-tone-* classes
  widgets = {
    chip = function() error("zoho.chip must not delegate to DOM-returning widgets.chip") end,
    bars = function(rows)
      return { delegated = "bars", rows = rows }
    end,
  }
  local chipW = zoho.chip("Blocked <1>", "danger", "Needs review")
  assert(chipW.display == "inline" and type(chipW.html) == "string")
  assert(chipW.html:find("sb-chip", 1, true) and chipW.html:find("sb-tone-danger", 1, true))
  assert(chipW.html:find("Blocked &lt;1&gt;", 1, true) and chipW.html:find('title="Needs review"', 1, true))

  -- Inline progress bar widget
  local p0 = zoho.progress(0)
  local p50 = zoho.progress(50)
  local p100 = zoho.progress(120)
  assert(p0.html:find("sb-tone-neutral", 1, true) and p0.html:find("0%", 1, true))
  assert(p50.html:find("sb-tone-info", 1, true) and p50.html:find("50%", 1, true))
  assert(p100.html:find("sb-tone-success", 1, true) and p100.html:find("100%", 1, true))

  -- Full snapshot with special characters and ISO datetimes to verify safe Lua + Markdown escaping & compact dates
  local tue = zoho.parseDate("2026-12-15")
  local snap = zoho.buildSnapshot({
    project = { id = "P9", portalId = "PORT1", name = "Pretty Project", status = "Active", percentComplete = 60, owner = "Alice" },
    milestones = {
      { id = "M1", name = "Phase 1", status = "Open", completed = false, dueDate = "2026-12-10T17:00:00Z", owner = "Alice", percentComplete = 40 },
      { id = "M2", name = "Phase 2", status = "Completed", completed = true, completedAt = "2026-12-15T10:00:00Z", dueDate = "2026-12-15", owner = "", percentComplete = 100 },
    },
    tasks = {
      { id = "T1", name = "Fix API", description = "Investigate timeout", status = 'Blocked | "Urgent"', priority = "High", assignee = "Alice", dueDate = "2026-12-12T17:00:00Z", completed = false, percentComplete = 25 },
      { id = "T2", name = "Review PR", description = "", status = "In Review", priority = "Medium", assignee = "Bob", dueDate = "2026-12-22T17:00:00Z", completed = false, percentComplete = 80 },
      { id = "T3", name = "Ship v1", description = "Released", status = "Closed", priority = "Normal", assignee = "", completed = true, completedAt = "2026-12-14T12:00:00Z", percentComplete = 100 },
    },
    issues = {
      { id = "B1", title = "Login 500", severity = "Critical", status = "In Progress", assignee = "Bob", dueDate = "2026-12-18T17:00:00Z", isOpen = true },
    },
  }, { nowDay = tue, customer = "Acme" })
  zoho.saveSnapshot(snap)

  local md = zoho.renderSnapshotMarkdown(snap)
  assert(md:find("- **Project:** Pretty Project (`P9`)\n", 1, true), "Expected clean Project Overview line without health chip or progress bar")
  assert(not md:find('${zoho.progress(60)}', 1, true), "Project Overview should not include project progress widget")
  assert(md:find('${zoho.chip("Delayed", "danger")}', 1, true), "Expected milestone danger chip")
  assert(md:find('${zoho.chip("Completed", "success")}', 1, true), "Expected completed milestone chip")
  assert(md:find('${zoho.chip("Milestone", "accent")}', 1, true), "Expected weekly milestone type chip")
  assert(md:find('${zoho.chip("Task", "success")}', 1, true), "Expected weekly task type chip")
  assert(md:find('${zoho.chip("2026-12-12", "danger", "Overdue")}', 1, true), "Expected trimmed overdue due-date chip")
  assert(md:find("| Bob | 2026-12-22 |", 1, true), "Expected trimmed due date in Active Tasks")
  assert(md:find("| Released | — | 2026-12-14 |", 1, true), "Expected em-dash owner and trimmed completed date")
  assert(not md:find("T17:00:00Z", 1, true), "ISO time suffixes should be trimmed in rendered tables")
  assert(md:find('${zoho.chip("In Review", "accent")}', 1, true), "Expected review status chip")
  assert(md:find('${zoho.chip("Critical", "danger")}', 1, true), "Expected critical severity chip")
  assert(md:find('${zoho.progress(25)}', 1, true), "Expected inline progress widget")

  -- Every generated ${...} expression in the rendered Markdown must be valid, evaluable Space Lua returning an HTML string widget
  local exprCount = 0
  for expr in md:gmatch("%${([^}]+)}") do
    exprCount = exprCount + 1
    assert(not expr:find("|", 1, true), "Raw pipe inside table expression breaks Markdown: " .. expr)
    local fn, err = load("return " .. expr)
    assert(fn, "Invalid Lua expression in Markdown: " .. expr .. " (" .. tostring(err) .. ")")
    local res = fn()
    assert(type(res) == "table" and type(res.html) == "string", "Expected HTML-string widget from: " .. expr)
  end
  assert(exprCount >= 12, "Expected at least 12 inline widget expressions, got " .. exprCount)

  -- Status bars delegate to widgets.bars when Dashboard library is present, and fall back cleanly when absent
  local barsDelegated = zoho.statusBars("P9")
  assert(barsDelegated.delegated == "bars" and #barsDelegated.rows == 3)
  widgets = nil
  local barsFallback = zoho.statusBars("P9")
  assert(barsFallback.display == "block" and barsFallback.html:find("zoho-bars-row", 1, true))

  -- Dashboard HTML includes Tasks by Status bars and chip-styled stopper tags
  local dashHtml = zoho.renderDashboardHtml(snap, "")
  assert(dashHtml:find("Tasks by Status", 1, true) and dashHtml:find("zoho-bars", 1, true))
  assert(dashHtml:find("sb-chip", 1, true))
end)

-- 12. Frontmatter status update, removed link button, and missing frontmatter parameter notifications
test("updates frontmatter status on sync, removes link button, and reports missing frontmatter params", function()
  -- Link button is a no-op and omitted from page scaffolds
  assert(zoho.linkButton() == "", "zoho.linkButton() should be a deprecated no-op returning empty string")
  currentPage = "Customers/Gamma"
  pages[currentPage] = '---\ncustomer: "Gamma"\nstatus: ""\nzoho_project_id: ""\n---\n\n${zoho.dashboard()}\n'
  assert(not zoho.ensurePageScaffold("# Gamma\n"):find("${zoho.linkButton()}", 1, true), "Scaffold must not include linkButton")

  -- Dashboard empty state guides user to frontmatter instead of Link Zoho Project button
  local emptyDash = zoho.dashboard()
  assert(emptyDash.html:find("zoho_project_id", 1, true), "Empty dashboard should mention zoho_project_id")
  assert(not emptyDash.html:find("Link Zoho Project", 1, true), "Empty dashboard must not mention Link Zoho Project")

  -- Missing both zoho_project_id and zoho_portal_id (no default portal configured)
  notifications = {}
  local s1, err1 = zoho.syncCurrentPage()
  assert(s1 == nil and err1:find("zoho_project_id", 1, true) and err1:find("zoho_portal_id", 1, true))
  assert(#notifications == 1 and notifications[1].lvl == "error" and notifications[1].msg:find("frontmatter", 1, true))

  -- Missing only zoho_portal_id
  pages[currentPage] = '---\ncustomer: "Gamma"\nzoho_project_id: "88"\n---\n'
  notifications = {}
  local s2, err2 = zoho.syncCurrentPage()
  assert(s2 == nil and err2:find("zoho_portal_id", 1, true) and not err2:find("zoho_project_id", 1, true))
  assert(#notifications == 1 and notifications[1].lvl == "error")

  -- Missing only zoho_project_id when defaultPortalId is set
  store[zoho.KEYS.creds] = zoho.jsonEncode({ dataCenter = "com", clientId = "c", clientSecret = "s", refreshToken = "r", defaultPortalId = "999" })
  store[zoho.KEYS.token] = zoho.jsonEncode({ accessToken = "live-tok", expiresAt = 9999999999, dc = "com", fingerprint = "c|com|1" })
  pages[currentPage] = '---\ncustomer: "Gamma"\n---\n'
  notifications = {}
  local s3, err3 = zoho.syncCurrentPage()
  assert(s3 == nil and err3:find("zoho_project_id", 1, true) and not err3:find("zoho_portal_id", 1, true))
  assert(#notifications == 1 and notifications[1].lvl == "error")

  -- Updating an existing status in frontmatter on sync
  pages[currentPage] = '---\ncustomer: "Gamma"\nstatus: "Active"\nzoho_project_id: "88"\nzoho_portal_id: "999"\n---\n'
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({ project = { id_string = "88", name = "Gamma Rollout", status = { name = "On Hold" }, percent_complete = 30 } }) }
  end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ milestones = {} }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ tasks = {} }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ bugs = {} }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ portals = { { id = "999", portal_name = "gamma" } } }) } end

  local snap = assert(zoho.syncCurrentPage({ nowDay = zoho.parseDate("2026-12-15"), now = 1797357600 }))
  assert(snap.project.status == "On Hold")
  assert(pages[currentPage]:find('status: "On Hold"', 1, true), "Expected existing status frontmatter to be updated to On Hold")
  assert(not pages[currentPage]:find('status: "Active"', 1, true), "Old status value should be replaced")
end)

-- 13. Open in Zoho Projects URL format, portal slug resolution, caching, and API-URL filtering
test("builds #zp/projects/<id> web URLs, ignores API link.self.url, and caches resolved portal slug", function()
  store[zoho.KEYS.creds] = zoho.jsonEncode({
    dataCenter = "in", clientId = "c", clientSecret = "s", refreshToken = "r", defaultPortalId = "60065064693",
  })
  store[zoho.KEYS.token] = zoho.jsonEncode({
    accessToken = "live-tok", expiresAt = 9999999999, dc = "in", fingerprint = "c|in|1",
  })
  currentPage = "Customers/Synergy"
  pages[currentPage] = '---\ncustomer: "Synergy"\nzoho_project_id: "358690000001022098"\nzoho_portal_id: "60065064693"\n---\n'

  -- First sync: API returns link.self.url pointing to projectsapi (must be ignored), and /portals resolves slug
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({
      project = {
        id_string = "358690000001022098",
        name = "Synergy Rollout",
        status = { name = "Active" },
        link = { self = { url = "https://projectsapi.zoho.in/api/v3/portal/60065064693/projects/358690000001022098" } },
      },
    }) }
  end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ milestones = { { id = "M1", name = "Kickoff", status = "Open" } } }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ tasks = { { id = "T1", name = "Setup", status = "Open" } } }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ bugs = { { id = "B1", title = "Glitch", status = "Open" } } }) } end
  fetchQueue[#fetchQueue + 1] = function(u)
    assert(u == "https://projectsapi.zoho.in/api/v3/portals")
    return { ok = true, status = 200, body = zoho.jsonEncode({
      portals = { { id = "60065064693", name = "Synergy Advisors", portal_name = "synergyadvisorsbiz" } },
    }) }
  end

  local snap1 = assert(zoho.syncCurrentPage({ nowDay = zoho.parseDate("2026-12-15"), now = 1797357600 }))
  assert(snap1.project.url == "https://projects.zoho.in/portal/synergyadvisorsbiz#zp/projects/358690000001022098",
    "Unexpected project URL: " .. tostring(snap1.project.url))
  assert(snap1.milestones.upcoming[1].url == "https://projects.zoho.in/portal/synergyadvisorsbiz#zp/projects/358690000001022098/milestones/M1")
  assert(snap1.activeTasks[1].url == "https://projects.zoho.in/portal/synergyadvisorsbiz#zp/projects/358690000001022098/tasks/T1")
  assert(snap1.openIssues[1].url == "https://projects.zoho.in/portal/synergyadvisorsbiz#zp/projects/358690000001022098/bugs/B1")

  local w = zoho.dashboard()
  assert(w.html:find('<a href="https://projects.zoho.in/portal/synergyadvisorsbiz#zp/projects/358690000001022098" target="_blank" rel="noopener">Open in Zoho Projects ↗</a>', 1, true))

  -- Second sync uses cached portal slug (no /portals fetch!)
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ project = { id_string = "358690000001022098", name = "Synergy Rollout", status = { name = "Active" } } }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ milestones = {} }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ tasks = {} }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ bugs = {} }) } end

  local snap2 = assert(zoho.syncCurrentPage({ nowDay = zoho.parseDate("2026-12-15"), now = 1797357600 }))
  assert(snap2.project.url == "https://projects.zoho.in/portal/synergyadvisorsbiz#zp/projects/358690000001022098")
  assert(#fetchQueue == 0)

  -- clearAllCache clears cached portal slugs, and zoho_portal_name frontmatter overrides without /portals call
  zoho.clearAllCache()
  assert(store[zoho.KEYS.portalSlugs] == nil)
  store[zoho.KEYS.token] = zoho.jsonEncode({ accessToken = "live-tok", expiresAt = 9999999999, dc = "in", fingerprint = "c|in|1" })
  pages[currentPage] = '---\ncustomer: "Synergy"\nzoho_project_id: "358690000001022098"\nzoho_portal_id: "60065064693"\nzoho_portal_name: "customslug"\n---\n'
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ project = { id_string = "358690000001022098", name = "Synergy Rollout", status = { name = "Active" } } }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ milestones = {} }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ tasks = {} }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ bugs = {} }) } end

  local snap3 = assert(zoho.syncCurrentPage({ nowDay = zoho.parseDate("2026-12-15"), now = 1797357600 }))
  assert(snap3.project.url == "https://projects.zoho.in/portal/customslug#zp/projects/358690000001022098")

  -- Fallback to portalId if /portals fails (e.g. 403 missing scope)
  pages[currentPage] = '---\ncustomer: "Synergy"\nzoho_project_id: "358690000001022098"\nzoho_portal_id: "60065064693"\n---\n'
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ project = { id_string = "358690000001022098", name = "Synergy Rollout", status = { name = "Active" } } }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ milestones = {} }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ tasks = {} }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = true, status = 200, body = zoho.jsonEncode({ bugs = {} }) } end
  fetchQueue[#fetchQueue + 1] = function() return { ok = false, status = 403, body = zoho.jsonEncode({ message = "Insufficient scope" }) } end

  local snap4 = assert(zoho.syncCurrentPage({ nowDay = zoho.parseDate("2026-12-15"), now = 1797357600 }))
  assert(snap4.project.url == "https://projects.zoho.in/portal/60065064693#zp/projects/358690000001022098")
end)

-- 14. Zoho v3 task owners (owners_and_work, first_name/last_name, ID lookup) and milestone owner/progress
test("extracts Zoho v3 task owners, milestone owners, and milestone progress (including task rollup)", function()
  local jsObjMt = {
    __len = function() error("attempt to get length of a table value") end,
    __metatable = "js-object",
  }
  local jsArrMt = { __metatable = "js-array" }
  local function wrapJsValues(v)
    if type(v) ~= "table" then return v end
    local isArr = #v > 0
    for k, child in pairs(v) do v[k] = wrapJsValues(child) end
    setmetatable(v, isArr and jsArrMt or jsObjMt)
    return v
  end
  local origParse = js.window.JSON.parse
  js.window.JSON.parse = function(s) return wrapJsValues(origParse(s)) end
  js.window.Array = { isArray = function(v) return type(v) == "table" and getmetatable(v) == "js-array" end }

  store[zoho.KEYS.creds] = zoho.jsonEncode({
    dataCenter = "com", clientId = "c", clientSecret = "s", refreshToken = "r", defaultPortalId = "999",
  })
  store[zoho.KEYS.token] = zoho.jsonEncode({
    accessToken = "live-tok", expiresAt = 9999999999, dc = "com", fingerprint = "c|com|1",
  })
  currentPage = "Customers/OwnerProgress"
  pages[currentPage] = '---\ncustomer: "OwnerProgress"\nzoho_project_id: "500"\nzoho_portal_id: "999"\nzoho_portal_name: "acme"\n---\n'

  -- Project
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({
      project = {
        id_string = "500",
        name = "V3 Rollout",
        status = { name = "Active" },
        completion_percentage = "65%",
        owner = { zpuid = "4000000001001", first_name = "Ana", last_name = "Gomez" },
      },
    }) }
  end
  -- Milestones:
  -- M1: owner has only first_name/last_name; completion_percentage = 40
  -- M2: owner is zpuid-only (resolved via /users); NO percentage -> rolled up from tasks via task.milestone.id
  -- M3: owner is numeric ID string (resolved via /users); NO percentage -> rolled up via /tasklists
  -- M4: owner_name fallback when owner is numeric ID; task_count = { closed = 3, open = 1 } -> 75%
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({
      milestones = {
        { id = "M1", name = "Discovery", status = { name = "Open" }, end_date = "2026-12-25",
          owner = { zpuid = "4000000001001", first_name = "Ana", last_name = "Gomez" }, completion_percentage = 40 },
        { id = "M2", name = "Build", status = { name = "Open" }, end_date = "2026-12-28",
          owner = { zpuid = "4000000002002" } },
        { id = "M3", name = "Deploy", status = { name = "Open" }, end_date = "2026-12-30",
          owner_zpuid = "4000000003003" },
        { id = "M4", name = "Handover", status = { name = "Open" }, end_date = "2027-01-05",
          owner = "4000000009999", owner_name = "Diego Ruiz", task_count = { closed = 3, open = 1 } },
      },
      page_info = { has_next_page = false },
    }) }
  end
  -- Tasks:
  -- T1: v3 owners_and_work with multiple owners (full_name + first_name/last_name), milestone.id = M2, 50%
  -- T2: completed task in M2 -> with T1 (50%) and T2 (100%), M2 progress = 75%
  -- T3: v3 single assignee object, linked only by tasklist.id = TL3 -> M3 progress = 50%
  -- T4: v3 owners_and_work with zpuid-only owner (resolved via /users), linked only by tasklist.id = TL3, completed (100%) -> with T3 (0%) and T4 (100%), M3 = 50%
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({
      tasks = {
        {
          id = "T1", name = "API Integration", status = { name = "In Progress", is_closed_type = false },
          completion_percentage = 50, end_date = "2026-12-22",
          owners = {}, -- empty array must NOT block owners_and_work!
          owners_and_work = {
            work_type = "standard",
            owners = {
              { zpuid = "4000000001001", name = "Ana", full_name = "Ana Gomez" },
              { zpuid = "4000000002002", first_name = "Luis", last_name = "Vega" },
            },
          },
          milestone = { id = "M2", name = "Build" },
        },
        {
          id = "T2", name = "DB Schema", status = { name = "Closed", is_closed_type = true },
          completed_time = "2026-12-15T10:00:00Z",
          assignee = { first_name = "Carla", last_name = "Soto" },
          milestone = { id = "M2", name = "Build" },
        },
        {
          id = "T3", name = "Smoke Tests", status = { name = "Open", is_closed_type = false },
          end_date = "2026-12-29",
          owners_and_work = { owners = { { zpuid = "4000000003003" } } },
          tasklist = { id = "TL3", name = "Release Checklist" },
        },
        {
          id = "T4", name = "Cut Release Tag", status = { name = "Closed", is_closed_type = true },
          completed_time = "2026-12-14T10:00:00Z",
          owner = { email = "ops@acme.com" },
          tasklist = { id = "TL3", name = "Release Checklist" },
        },
      },
      page_info = { has_next_page = false },
    }) }
  end
  -- Bugs
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({ bugs = {} }) }
  end
  -- Users (triggered because M2, M3, T3 have zpuid-only owners)
  fetchQueue[#fetchQueue + 1] = function(u)
    assert(u:find("/portal/999/projects/500/users", 1, true), "Expected /users fetch, got: " .. tostring(u))
    return { ok = true, status = 200, body = zoho.jsonEncode({
      users = {
        { zpuid = "4000000002002", full_name = "Luis Vega" },
        { zpuid = "4000000003003", first_name = "Elena", last_name = "Mora" },
      },
    }) }
  end
  -- Tasklists (triggered because M3 has 0% and T3/T4 only have tasklistId)
  fetchQueue[#fetchQueue + 1] = function(u)
    assert(u:find("/portal/999/projects/500/tasklists", 1, true), "Expected /tasklists fetch, got: " .. tostring(u))
    return { ok = true, status = 200, body = zoho.jsonEncode({
      tasklists = {
        { id = "TL3", name = "Release Checklist", milestone = { id = "M3", name = "Deploy" } },
      },
    }) }
  end

  local ok, snap = pcall(function()
    return zoho.syncCurrentPage({ nowDay = zoho.parseDate("2026-12-15"), now = 1797357600 })
  end)
  js.window.JSON.parse = origParse
  js.window.Array = nil

  assert(ok and type(snap) == "table", "syncCurrentPage failed: " .. tostring(snap))
  assert(snap.project.owner == "Ana Gomez", "Unexpected project owner: " .. tostring(snap.project.owner))
  assert(snap.project.percentComplete == 65, "Unexpected project percent: " .. tostring(snap.project.percentComplete))

  local msById = {}
  for _, m in ipairs(snap.milestones.upcoming) do msById[m.id] = m end
  assert(msById.M1.owner == "Ana Gomez" and msById.M1.percentComplete == 40,
    string.format("M1 mismatch: owner=%s pct=%s", tostring(msById.M1.owner), tostring(msById.M1.percentComplete)))
  assert(msById.M2.owner == "Luis Vega" and msById.M2.percentComplete == 75,
    string.format("M2 mismatch: owner=%s pct=%s", tostring(msById.M2.owner), tostring(msById.M2.percentComplete)))
  assert(msById.M3.owner == "Elena Mora" and msById.M3.percentComplete == 50,
    string.format("M3 mismatch: owner=%s pct=%s", tostring(msById.M3.owner), tostring(msById.M3.percentComplete)))
  assert(msById.M4.owner == "Diego Ruiz" and msById.M4.percentComplete == 75,
    string.format("M4 mismatch: owner=%s pct=%s", tostring(msById.M4.owner), tostring(msById.M4.percentComplete)))

  local taskById = {}
  for _, t in ipairs(snap.activeTasks) do taskById[t.id] = t end
  for _, t in ipairs(snap.completedThisWeek.tasks) do taskById[t.id] = t end
  assert(taskById.T1.assignee == "Ana Gomez, Luis Vega", "Unexpected T1 assignee: " .. tostring(taskById.T1.assignee))
  assert(taskById.T1.percentComplete == 50, "Unexpected T1 pct: " .. tostring(taskById.T1.percentComplete))
  assert(taskById.T2.assignee == "Carla Soto", "Unexpected T2 assignee: " .. tostring(taskById.T2.assignee))
  assert(taskById.T3.assignee == "Elena Mora", "Unexpected T3 assignee: " .. tostring(taskById.T3.assignee))
  assert(taskById.T4.assignee == "ops@acme.com", "Unexpected T4 assignee: " .. tostring(taskById.T4.assignee))

  -- Verify rendered Markdown shows owners and non-zero milestone progress
  local md = pages[currentPage]
  assert(md:find("| Ana Gomez, Luis Vega |", 1, true), "Expected multi-owner task assignee in Markdown")
  assert(md:find("| Elena Mora |", 1, true), "Expected resolved owner in Markdown")
  assert(md:find("| Luis Vega | ${zoho.progress(75)} |", 1, true), "Expected rolled-up M2 milestone progress in Markdown")
  assert(md:find("| Elena Mora | ${zoho.progress(50)} |", 1, true), "Expected tasklist-rolled-up M3 milestone progress in Markdown")
end)

-- 15. Read-only raw API inspection command and module version reporting
test("inspects raw Zoho v3 API responses and reports module versions", function()
  store[zoho.KEYS.creds] = zoho.jsonEncode({
    dataCenter = "in", clientId = "c", clientSecret = "s", refreshToken = "r", defaultPortalId = "60065064693",
  })
  store[zoho.KEYS.token] = zoho.jsonEncode({
    accessToken = "live-tok", expiresAt = 9999999999, dc = "in", fingerprint = "c|in|1",
  })
  currentPage = "Customers/Avianca"
  pages[currentPage] = '---\ncustomer: "Avianca"\nzoho_project_id: "358690000001022098"\nzoho_portal_id: "60065064693"\n---\n'

  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({
      project = { id = "358690000001022098", name = "Avianca", owner = { name = "Dilan", email_id = "dilan@acme.com" }, completion_percentage = 60 },
    }) }
  end
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({
      milestones = { { id = "M1", name = "Stage 1", owner = { email_id = "ms@acme.com" }, completion_percentage = 0, task_count = { closed = 2, open = 2 } } },
    }) }
  end
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({
      tasks = { { id = "T1", name = "Deploy Agent", owners_and_work = { owners = { { first_name = "Juan", last_name = "G" } } }, completion_percentage = 50 } },
    }) }
  end
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = false, status = 403, body = zoho.jsonEncode({ message = "Missing users scope" }) }
  end
  fetchQueue[#fetchQueue + 1] = function()
    return { ok = true, status = 200, body = zoho.jsonEncode({ tasklists = { { id = "TL1", name = "Core", milestone = { id = "M1" } } } }) }
  end

  local report = assert(zoho.inspectCurrentPageRaw())
  assert(report.version == zoho.VERSION)
  assert(report.project.parsed.owner == "Dilan")
  assert(report.milestones.sampleCount == 1)
  assert(report.milestones.firstParsed.owner == "ms@acme.com", "Expected email_id owner extraction")
  assert(report.milestones.firstParsed.percentComplete == 50, "Expected task_count fallback when completion_percentage is 0")
  assert(report.tasks.firstParsed.assignee == "Juan G")
  assert(report.usersProbe.ok == false and report.usersProbe.error:find("403", 1, true))
  assert(report.tasklistsProbe.ok == true and report.tasklistsProbe.sampleCount == 1)

  local sawLog = false
  for _, entry in ipairs(consoleLogs) do
    if entry.msg:find("Raw API inspection", 1, true) then sawLog = true end
  end
  assert(sawLog, "Expected Raw API inspection entry in browser console logs")
end)

-- 16. Strategy A: ISO Work Week, Workloads, Next-Week Tasks, Owner-Side Classification, and Schema 1.1 Payload
test("computes ISO work weeks, workloads with task issues, next-week tasks, and Synergy vs Customer split", function()
  local tue = zoho.parseDate("2026-12-15") -- ISO WW 51
  local win = zoho.weekWindow("iso", tue)
  assert(win.workWeek == "WW 51", "Expected WW 51, got " .. tostring(win.workWeek))
  assert(win.nextWorkWeek == "WW 52", "Expected WW 52, got " .. tostring(win.nextWorkWeek))
  assert(win.nextStart == "2026-12-21" and win.nextEnd == "2026-12-27")

  -- Year rollover check: 2026-12-29 is ISO WW 53, +7d (2027-01-05) is ISO WW 01
  local dec29 = zoho.parseDate("2026-12-29")
  local rollWin = zoho.weekWindow("iso", dec29)
  assert(rollWin.workWeek == "WW 53" and rollWin.nextWorkWeek == "WW 01",
    string.format("Expected WW 53 -> WW 01, got %s -> %s", tostring(rollWin.workWeek), tostring(rollWin.nextWorkWeek)))

  local bundle = {
    project = {
      id = "P-900", portalId = "PORT-9", name = "Contoso Security",
      description = "Deploy Defender, Entra ID, and Purview.", status = "Active", percentComplete = 50,
    },
    milestones = {
      { id = "M1", name = "Milestone 1 - Cybersecurity | Defender for Endpoint", status = "Open", completed = false, startDate = "2026-12-01", dueDate = "2026-12-30", percentComplete = 0 },
      { id = "M2", name = "Data Security - Purview | IRM", status = "Open", completed = false, startDate = "2026-12-10", dueDate = "2027-01-15", percentComplete = 0 },
    },
    tasks = {
      {
        id = "T1", name = "Onboard pilot devices", status = "Closed", completed = true,
        startDate = "2026-12-08", dueDate = "2026-12-15", completedAt = "2026-12-15T10:00:00Z",
        assignee = "Juan G", assigneeEmail = "juan@synergyadvisors.biz",
        milestone = "Milestone 1 - Cybersecurity | Defender for Endpoint", milestoneId = "M1", tags = zoho.array(),
      },
      {
        id = "T2", name = "Approve firewall exceptions", status = "Waiting on Customer", completed = false,
        startDate = "2026-12-16", dueDate = "2026-12-23",
        assignee = "Alex Client", assigneeEmail = "alex@contoso.com", isClientAssignee = true,
        milestone = "Milestone 1 - Cybersecurity | Defender for Endpoint", milestoneId = "M1", tags = zoho.array(),
      },
      {
        id = "T3", name = "Configure DLP policies", status = "In Progress", completed = false,
        startDate = "2026-12-22", dueDate = "2026-12-26", percentComplete = 30,
        assignee = "Maria S", assigneeEmail = "maria@synergyadvisors.biz",
        milestone = "Data Security - Purview | IRM", milestoneId = "M2", tags = zoho.array(),
      },
      {
        id = "T4", name = "Provide sensitivity label taxonomy", status = "Open", completed = false,
        startDate = "2027-01-05", dueDate = "2027-01-10",
        assignee = "Juan G", assigneeEmail = "juan@synergyadvisors.biz",
        milestone = "Data Security - Purview | IRM", milestoneId = "M2", tags = zoho.array({ "Customer" }),
      },
    },
    issues = {
      {
        id = "B1", title = "Proxy blocks MDE telemetry", description = "Corporate proxy drops *.endpoint.security.microsoft.com",
        severity = "High", status = "Open", isOpen = true,
        taskId = "T2", taskName = "Approve firewall exceptions", milestoneId = "M1",
      },
    },
  }

  local settings = zoho.getSettings()
  settings.internalDomains = { "synergyadvisors.biz" }
  local snap = zoho.buildSnapshot(bundle, {
    nowDay = tue, customer = "Contoso", customerLogoUrl = "https://cdn.example.com/contoso.png",
    phase = "Phase 2 - Deployment", settings = settings,
  })

  assert(#snap.workloads == 2, "Expected 2 workloads")
  local wl1, wl2 = snap.workloads[1], snap.workloads[2]
  assert(wl1.name == "Milestone 1 - Cybersecurity | Defender for Endpoint")
  assert(wl1.percentComplete == 50 and #wl1.tasks == 2 and #wl1.completedTasks == 1 and #wl1.pendingTasks == 1)
  assert(#wl1.issues == 1 and wl1.issues[1].description:find("Corporate proxy", 1, true), "Expected issue description attached to workload 1")
  assert(wl2.percentComplete == 0 and #wl2.pendingTasks == 2)

  -- Pending split: T2 (Waiting on Customer / client) and T4 (Customer tag) -> customer; T3 -> synergy
  assert(#snap.pendingActivities.customer == 2, "Expected 2 customer pending items, got " .. #snap.pendingActivities.customer)
  assert(#snap.pendingActivities.synergy == 1 and snap.pendingActivities.synergy[1].id == "T3")

  -- Next week tasks: T2 (due 12-23) and T3 (starts 12-22, In Progress); T4 is in Jan so excluded
  assert(#snap.nextWeekTasks == 2, "Expected 2 next-week tasks, got " .. #snap.nextWeekTasks)

  local payload = zoho.buildCopilotPayload(snap, { now = 1797357600 })
  assert(payload.schemaVersion == "1.1")
  assert(payload.weekWindow.workWeek == "WW 51" and payload.weekWindow.nextWorkWeek == "WW 52")
  assert(payload.project.phase == "Phase 2 - Deployment")
  assert(payload.customerLogoUrl == "https://cdn.example.com/contoso.png")
  assert(#payload.workloads == 2 and #payload.nextWeekTasks == 2)
  assert(#payload.pendingActivities.customer == 2 and #payload.pendingActivities.synergy == 1)
end)

print(string.format("\nAll %d Lua test suites passed.", passed))
