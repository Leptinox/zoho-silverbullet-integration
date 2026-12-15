# Zoho Projects — Config & Storage

Shared `zoho` namespace, compact JSON/storage helpers, and the interactive `Zoho: Configure` wizard. Secrets are stored per-browser in `clientStore`, never in Markdown files.

```space-lua
-- priority: 90
zoho = zoho or {}
zoho.modules = zoho.modules or {}
zoho.modules.Config = true
zoho._logs = zoho._logs or {}
zoho.MAX_LOGS = 100

zoho.KEYS = {
  creds = "zoho.credentials",
  token = "zoho.token",
  refreshLog = "zoho.token.refreshes",
  snapshotPrefix = "zoho.snapshot.",
  snapshotIndex = "zoho.snapshot.index",
}

zoho.defaults = {
  dataCenter = "com",
  defaultPortalId = "",
  projectFolder = "Customers",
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

-- Mark tables as JSON arrays so empty lists encode as [] rather than {}
function zoho.array(t)
  return setmetatable(t or {}, { __zohoArray = true })
end

function zoho.isArray(t)
  if type(t) ~= "table" then return false end
  local mt = getmetatable(t)
  return (type(mt) == "table" and mt.__zohoArray) or #t > 0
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
    for i = 1, #v do out[i] = zoho.jsonEncode(v[i]) end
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

function zoho.jsonDecode(raw)
  if type(raw) == "table" then return raw end
  if type(raw) ~= "string" or zoho.isBlank(raw) then return nil end
  if type(json) == "table" and type(json.decode) == "function" then
    local ok, res = pcall(json.decode, raw)
    if ok then return res end
  end
  if type(js) == "table" and type(js.window) == "table" and type(js.window.JSON) == "table" then
    local ok, res = pcall(js.window.JSON.parse, raw)
    if ok then return res end
  end
  return nil, "JSON decoder unavailable"
end

-- clientStore helpers
function zoho.storeGet(key)
  if type(clientStore) ~= "table" or type(clientStore.get) ~= "function" then return nil end
  local ok, val = pcall(clientStore.get, key)
  return ok and val or nil
end

function zoho.storeSet(key, val)
  if type(clientStore) ~= "table" or type(clientStore.set) ~= "function" then
    return false, "clientStore unavailable"
  end
  local ok, err = pcall(clientStore.set, key, val)
  return ok, ok and nil or tostring(err)
end

function zoho.storeDel(key)
  if type(clientStore) ~= "table" then return end
  if type(clientStore.delete) == "function" then pcall(clientStore.delete, key)
  elseif type(clientStore.set) == "function" then pcall(clientStore.set, key, nil) end
end

function zoho.getCredentials()
  local creds = zoho.jsonDecode(zoho.storeGet(zoho.KEYS.creds))
  if type(creds) ~= "table" or zoho.isBlank(creds.clientId) or zoho.isBlank(creds.refreshToken) then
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
  local idx = zoho.jsonDecode(zoho.storeGet(zoho.KEYS.snapshotIndex))
  if type(idx) ~= "table" then idx = zoho.array() end
  local id = tostring(snap.projectId)
  local found = false
  for _, v in ipairs(idx) do if tostring(v) == id then found = true break end end
  if not found then
    idx[#idx + 1] = id
    zoho.storeSet(zoho.KEYS.snapshotIndex, zoho.jsonEncode(zoho.array(idx)))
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
end

local CONFIG_FIELDS = {
  { key = "dataCenter",      label = "Zoho data center (com, eu, in, com.au, jp, ca, sa, uk)" },
  { key = "clientId",        label = "Zoho Self Client ID", required = true },
  { key = "clientSecret",    label = "Zoho Self Client Secret", required = true },
  { key = "refreshToken",    label = "Zoho Refresh Token (from bootstrap script)", required = true },
  { key = "defaultPortalId", label = "Default Zoho Portal ID (optional)" },
  { key = "projectFolder",   label = "Folder for new customer project pages" },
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
