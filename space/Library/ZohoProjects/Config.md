# Zoho Projects — Config & Storage

Shared `zoho` namespace, compact JSON/storage helpers, and the interactive `Zoho: Configure` wizard. Secrets are stored per-browser in `clientStore`, never in Markdown files.

```space-lua
-- priority: 90
zoho = zoho or {}
zoho.VERSION = "2.2.0"
zoho.modules = zoho.modules or {}
zoho.modules.Config = true
zoho.moduleVersions = zoho.moduleVersions or {}
zoho.moduleVersions.Config = "2.2.0"
zoho._logs = zoho._logs or {}
zoho.MAX_LOGS = 100

zoho.KEYS = {
  creds = "zoho.credentials",
  token = "zoho.token",
  refreshLog = "zoho.token.refreshes",
  portalSlugs = "zoho.portal.slugs",
  snapshotPrefix = "zoho.snapshot.",
  snapshotIndex = "zoho.snapshot.index",
}

zoho.defaults = {
  dataCenter = "com",
  defaultPortalId = "",
  defaultPortalName = "",
  windowMode = "iso", -- "iso" (Mon-Sun) or "rolling7"
  perPage = 100,
  maxPages = 25,
  askInstructions = true,
  webhookUrl = "",
  webhookSecret = "",
  blockedStatuses = { "blocked", "on hold", "waiting", "paused", "stalled", "pending" },
  highPriorities = { "high", "urgent", "critical" },
  criticalSeverities = { "critical", "showstopper", "show stopper", "blocker", "sev1", "p1" },
  highSeverities = { "high", "urgent", "sev2", "p2" },
  customerPendingStatuses = { "waiting on customer", "pending customer", "waiting for customer", "client action", "customer action", "awaiting customer", "awaiting client" },
  customerTags = { "customer", "client", "external", "customer-action", "pending-customer" },
  internalDomains = {},
}

local VALID_DCS = { com = true, eu = true, ["in"] = true, ["com.au"] = true, jp = true, ca = true, sa = true, uk = true }

function zoho.trim(v)
  return v == nil and "" or (tostring(v):gsub("^%s+", ""):gsub("%s+$", ""))
end

function zoho.isBlank(v) return zoho.trim(v) == "" end

function zoho.firstNonBlank(...)
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    if v ~= nil and not zoho.isBlank(v) then return v end
  end
  return nil
end

function zoho.containsAny(text, needles)
  if type(text) ~= "string" or text == "" then return false end
  local lower = text:lower()
  for _, n in ipairs(needles or {}) do
    if n ~= "" and lower:find(n:lower(), 1, true) then return true end
  end
  return false
end

function zoho.urlEncode(v)
  return (tostring(v or ""):gsub("([^%w%-%_%.%~])", function(c)
    return string.format("%%%02X", string.byte(c))
  end))
end

function zoho.normalizeDc(dc)
  local v = zoho.trim(dc):gsub("^%.", ""):lower()
  if v == "" then return zoho.defaults.dataCenter end
  if not VALID_DCS[v] then return nil, "Unsupported Zoho data center: " .. v end
  return v
end

function zoho.isoNow(epoch)
  return os.date("!%Y-%m-%dT%H:%M:%SZ", epoch or os.time())
end

function zoho.log(level, msg, details)
  local lvl = tostring(level or "info"):lower()
  local line = "[Zoho][" .. lvl:upper() .. "] " .. tostring(msg or "")
  if details ~= nil then
    local extra = type(details) == "table" and zoho.jsonEncode(details) or tostring(details)
    line = line .. " " .. extra
  end

  local logs = zoho._logs
  if type(logs) == "table" then
    logs[#logs + 1] = { ts = zoho.isoNow(), level = lvl, message = line }
    if #logs > (zoho.MAX_LOGS or 100) then table.remove(logs, 1) end
  end

  local logged = false
  if js and js.window and js.window.console then
    local con = js.window.console
    local ok = pcall(function()
      if lvl == "error" and con.error then con.error(line)
      elseif (lvl == "warn" or lvl == "warning") and con.warn then con.warn(line)
      elseif lvl == "info" and con.info then con.info(line)
      elseif con.log then con.log(line)
      else error("no console method") end
    end)
    logged = ok
  end
  if not logged and type(print) == "function" then pcall(print, line) end
end

function zoho.notify(msg, level)
  local lvl = level or "info"
  zoho.log(lvl, msg)
  if type(editor) == "table" and type(editor.flashNotification) == "function" then
    pcall(editor.flashNotification, tostring(msg), lvl)
  end
end

-- Safe length helper: in SilverBullet Space Lua, `#t` throws
-- "attempt to get length of a table value" on plain JS objects (from JSON.parse / proxyFetch).
function zoho.len(t)
  if type(t) ~= "table" and type(t) ~= "string" then return 0 end
  local ok, n = pcall(function() return #t end)
  return (ok and type(n) == "number") and n or 0
end

-- Mark tables as JSON arrays so empty lists encode as [] rather than {}
function zoho.array(t)
  if t == nil then return setmetatable({}, { __zohoArray = true }) end
  local ok, res = pcall(setmetatable, t, { __zohoArray = true })
  if ok then return res end
  local copy = {}
  for i = 1, zoho.len(t) do copy[i] = t[i] end
  return setmetatable(copy, { __zohoArray = true })
end

function zoho.isArray(t)
  if type(t) ~= "table" then return false end
  local okMt, mt = pcall(getmetatable, t)
  if okMt and type(mt) == "table" and mt.__zohoArray then return true end
  if js and js.window and js.window.Array and js.window.Array.isArray then
    local okArr, isJsArr = pcall(function() return js.window.Array.isArray(t) end)
    if okArr and isJsArr then return true end
  end
  return zoho.len(t) > 0
end

local ESC = { ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

function zoho.jsonEncode(v)
  local kind = type(v)
  if v == nil then return "null" end
  if kind == "boolean" then return v and "true" or "false" end
  if kind == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    return (v == math.floor(v)) and string.format("%.0f", v) or string.format("%.14g", v)
  end
  if kind == "string" then
    return '"' .. v:gsub('[%c\\"]', function(c) return ESC[c] or string.format("\\u%04x", string.byte(c)) end) .. '"'
  end
  if kind ~= "table" then return zoho.jsonEncode(tostring(v)) end
  if zoho.isArray(v) then
    local out = {}
    for i = 1, zoho.len(v) do out[i] = zoho.jsonEncode(v[i]) end
    return "[" .. table.concat(out, ",") .. "]"
  end
  local keys, out = {}, {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for _, k in ipairs(keys) do
    local val = v[k]
    if val ~= nil then out[#out + 1] = zoho.jsonEncode(tostring(k)) .. ":" .. zoho.jsonEncode(val) end
  end
  return "{" .. table.concat(out, ",") .. "}"
end

local function codepointToUtf8(cp)
  if not cp or cp < 0 then return "" end
  if cp < 0x80 then return string.char(cp) end
  if cp < 0x800 then
    return string.char(0xC0 + math.floor(cp / 64), 0x80 + (cp % 64))
  end
  return string.char(
    0xE0 + math.floor(cp / 4096),
    0x80 + (math.floor(cp / 64) % 64),
    0x80 + (cp % 64)
  )
end

local function pureJsonDecode(str)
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
        if map[e] then
          out[#out + 1] = map[e]; i = i + 1
        elseif e == "u" then
          local hex = str:sub(i + 1, i + 4)
          out[#out + 1] = codepointToUtf8(tonumber(hex, 16))
          i = i + 5
        else
          out[#out + 1] = e; i = i + 1
        end
      else
        out[#out + 1] = c; i = i + 1
      end
    end
    error("unterminated JSON string")
  end
  local function parseArr()
    i = i + 1; skipWs()
    local arr = zoho.array()
    if str:sub(i, i) == "]" then i = i + 1; return arr end
    while i <= n do
      skipWs(); arr[#arr + 1] = parseVal(); skipWs()
      local c = str:sub(i, i)
      if c == "]" then i = i + 1; return arr end
      if c ~= "," then error("expected ',' in JSON array at " .. i) end
      i = i + 1
    end
    error("unterminated JSON array")
  end
  local function parseObj()
    i = i + 1; skipWs()
    local obj = {}
    if str:sub(i, i) == "}" then i = i + 1; return obj end
    while i <= n do
      skipWs()
      if str:sub(i, i) ~= '"' then error("expected string key in JSON object at " .. i) end
      local k = parseStr(); skipWs()
      if str:sub(i, i) ~= ":" then error("expected ':' in JSON object at " .. i) end
      i = i + 1; skipWs()
      obj[k] = parseVal(); skipWs()
      local c = str:sub(i, i)
      if c == "}" then i = i + 1; return obj end
      if c ~= "," then error("expected ',' in JSON object at " .. i) end
      i = i + 1
    end
    error("unterminated JSON object")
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
    if num and #num > 0 then i = i + #num; return tonumber(num) end
    error("unexpected JSON token at " .. i)
  end
  return parseVal()
end

function zoho.jsonDecode(raw)
  if type(raw) == "table" then return raw end
  if type(raw) ~= "string" or zoho.isBlank(raw) then return nil end
  if json and json.decode then
    local ok, res = pcall(json.decode, raw)
    if ok and res ~= nil then return res end
  end
  if js and js.window and js.window.JSON and js.window.JSON.parse then
    local ok, res = pcall(function() return js.window.JSON.parse(raw) end)
    if ok and res ~= nil then return res end
  end
  local ok, res = pcall(pureJsonDecode, raw)
  if ok then return res end
  zoho.log("error", "JSON decode failed", { err = tostring(res) })
  return nil, "JSON decode failed: " .. tostring(res)
end

-- clientStore helpers
function zoho.storeGet(key)
  if not clientStore or not clientStore.get then
    zoho.log("warn", "clientStore.get unavailable", { key = key })
    return nil
  end
  local ok, val = pcall(function() return clientStore.get(key) end)
  if not ok then
    zoho.log("error", "clientStore.get failed", { key = key, err = tostring(val) })
    return nil
  end
  return val
end

function zoho.storeSet(key, val)
  if not clientStore or not clientStore.set then
    zoho.log("error", "clientStore.set unavailable", { key = key })
    return false, "clientStore unavailable"
  end
  local ok, err = pcall(function() clientStore.set(key, val) end)
  if not ok then
    zoho.log("error", "clientStore.set failed", { key = key, err = tostring(err) })
    return false, tostring(err)
  end
  return true
end

function zoho.storeDel(key)
  if not clientStore then return end
  if clientStore.delete then pcall(function() clientStore.delete(key) end)
  elseif clientStore.set then pcall(function() clientStore.set(key, nil) end) end
end

function zoho.getCredentials()
  local raw = zoho.storeGet(zoho.KEYS.creds)
  if raw == nil then return nil end
  local creds, err = zoho.jsonDecode(raw)
  if type(creds) ~= "table" or zoho.isBlank(creds.clientId) or zoho.isBlank(creds.refreshToken) then
    zoho.log("warn", "Stored Zoho credentials could not be read or are incomplete", { rawType = type(raw), err = err })
    return nil
  end
  creds.dataCenter = zoho.normalizeDc(creds.dataCenter) or zoho.defaults.dataCenter
  return creds
end

function zoho.getSettings()
  local s = {}
  for k, v in pairs(zoho.defaults) do s[k] = v end
  if type(config) == "table" and type(config.get) == "function" then
    local ok, cfg = pcall(config.get, "zoho", nil)
    if ok and type(cfg) == "table" then
      for k, v in pairs(cfg) do if v ~= nil then s[k] = v end end
    end
  end
  local creds = zoho.getCredentials()
  if creds then
    for k, v in pairs(creds) do if v ~= nil and v ~= "" then s[k] = v end end
  end
  s.dataCenter = zoho.normalizeDc(s.dataCenter) or zoho.defaults.dataCenter
  return s
end

function zoho.getSnapshot(projectId)
  if zoho.isBlank(projectId) then return nil end
  local snap = zoho.jsonDecode(zoho.storeGet(zoho.KEYS.snapshotPrefix .. tostring(projectId)))
  return type(snap) == "table" and snap or nil
end

function zoho.saveSnapshot(snap)
  if type(snap) ~= "table" or zoho.isBlank(snap.projectId) then return false, "missing projectId" end
  local ok, err = zoho.storeSet(zoho.KEYS.snapshotPrefix .. tostring(snap.projectId), zoho.jsonEncode(snap))
  if not ok then return false, err end
  local rawIdx = zoho.jsonDecode(zoho.storeGet(zoho.KEYS.snapshotIndex))
  local idx = zoho.array()
  if type(rawIdx) == "table" then
    for _, v in ipairs(rawIdx) do idx[#idx + 1] = tostring(v) end
  end
  local id = tostring(snap.projectId)
  local found = false
  for _, v in ipairs(idx) do if v == id then found = true break end end
  if not found then
    idx[#idx + 1] = id
    zoho.storeSet(zoho.KEYS.snapshotIndex, zoho.jsonEncode(idx))
  end
  return true
end

function zoho.clearAllCache()
  local idx = zoho.jsonDecode(zoho.storeGet(zoho.KEYS.snapshotIndex))
  if type(idx) == "table" then
    for _, id in ipairs(idx) do zoho.storeDel(zoho.KEYS.snapshotPrefix .. tostring(id)) end
  end
  zoho.storeDel(zoho.KEYS.snapshotIndex)
  zoho.storeDel(zoho.KEYS.token)
  zoho.storeDel(zoho.KEYS.portalSlugs)
end

local CONFIG_FIELDS = {
  { key = "dataCenter",      label = "Zoho data center (com, eu, in, com.au, jp, ca, sa, uk)" },
  { key = "clientId",        label = "Zoho Self Client ID", required = true },
  { key = "clientSecret",    label = "Zoho Self Client Secret", required = true },
  { key = "refreshToken",    label = "Zoho Refresh Token (from bootstrap script)", required = true },
  { key = "defaultPortalId", label = "Default Zoho Portal ID (optional)" },
  { key = "windowMode",      label = "Weekly window: 'iso' (Mon-Sun) or 'rolling7'" },
  { key = "webhookUrl",      label = "Power Automate HTTP trigger URL (optional)" },
  { key = "webhookSecret",   label = "X-Webhook-Secret header value (optional)", ifNonBlank = "webhookUrl" },
}

function zoho.configure()
  local cur, settings = zoho.getCredentials() or {}, zoho.getSettings()
  local creds = {}
  for _, f in ipairs(CONFIG_FIELDS) do
    if not f.ifNonBlank or not zoho.isBlank(creds[f.ifNonBlank]) then
      local val = editor.prompt(f.label, tostring(cur[f.key] or settings[f.key] or ""))
      if val == nil then zoho.notify("Zoho configuration cancelled."); return false end
      val = zoho.trim(val)
      if f.required and val == "" then
        zoho.notify(f.label .. " is required.", "error"); return false
      end
      creds[f.key] = val
    else
      creds[f.key] = ""
    end
  end
  local dc, dcErr = zoho.normalizeDc(creds.dataCenter)
  if not dc then zoho.notify(dcErr, "error"); return false end
  creds.dataCenter = dc
  if creds.windowMode ~= "iso" and creds.windowMode ~= "rolling7" then creds.windowMode = "iso" end

  local ok, err = zoho.storeSet(zoho.KEYS.creds, zoho.jsonEncode(creds))
  if not ok then zoho.notify("Could not save credentials: " .. tostring(err), "error"); return false end
  zoho.storeDel(zoho.KEYS.token)
  zoho.notify("Zoho configured (" .. dc .. ").", "info")
  return true
end
```
