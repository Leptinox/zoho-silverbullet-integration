# Zoho Projects — Self Client OAuth2

Refresh-token-only OAuth2 flow for Zoho Self Client. Caches 1-hour access tokens in `clientStore` (with a 300s safety buffer) and enforces Zoho's 10-refreshes-per-10-minutes guard.

```space-lua
-- priority: 80
zoho = zoho or {}
zoho.modules = zoho.modules or {}
zoho.modules.Auth = true
zoho.moduleVersions = zoho.moduleVersions or {}
zoho.moduleVersions.Auth = "2.1.0"

zoho.TOKEN_BUFFER_SECONDS = 300
zoho.MAX_REFRESHES = 10
zoho.REFRESH_WINDOW_SECONDS = 600

local function fingerprint(creds)
  return table.concat({
    tostring(creds.clientId or ""),
    tostring(creds.dataCenter or ""),
    tostring(#(creds.refreshToken or "")),
  }, "|")
end

local function isFresh(token, now)
  local exp = type(token) == "table" and tonumber(token.expiresAt)
  return exp ~= nil and now < (exp - zoho.TOKEN_BUFFER_SECONDS)
end

function zoho.getRefreshLog(now)
  now = now or os.time()
  local raw = zoho.jsonDecode(zoho.storeGet(zoho.KEYS.refreshLog))
  local recent = zoho.array()
  if type(raw) == "table" then
    for _, ts in ipairs(raw) do
      local t = tonumber(ts)
      if t and t > (now - zoho.REFRESH_WINDOW_SECONDS) then recent[#recent + 1] = t end
    end
  end
  return recent
end

function zoho.refreshAccessToken(creds, now)
  creds = creds or zoho.getCredentials()
  if type(creds) ~= "table" or zoho.isBlank(creds.clientId)
    or zoho.isBlank(creds.clientSecret) or zoho.isBlank(creds.refreshToken) then
    return nil, "Zoho credentials are missing or incomplete. Run 'Zoho: Configure'."
  end

  now = now or os.time()
  local log = zoho.getRefreshLog(now)
  if #log >= zoho.MAX_REFRESHES then
    local msg = string.format(
      "Token refresh guard active (%d/%d in 10 min). Wait a few minutes and retry.",
      #log, zoho.MAX_REFRESHES
    )
    zoho.log("warn", msg)
    return nil, msg
  end
  log[#log + 1] = now
  zoho.storeSet(zoho.KEYS.refreshLog, zoho.jsonEncode(zoho.array(log)))

  local dc, dcErr = zoho.normalizeDc(creds.dataCenter)
  if not dc then return nil, dcErr end

  zoho.log("info", "Refreshing Zoho OAuth access token", { dc = dc, recentRefreshes = #log })
  local res = net.proxyFetch("https://accounts.zoho." .. dc .. "/oauth/v2/token", {
    method = "POST",
    headers = {
      ["Content-Type"] = "application/x-www-form-urlencoded",
      ["Accept"] = "application/json",
    },
    body = table.concat({
      "grant_type=refresh_token",
      "client_id=" .. zoho.urlEncode(creds.clientId),
      "client_secret=" .. zoho.urlEncode(creds.clientSecret),
      "refresh_token=" .. zoho.urlEncode(creds.refreshToken),
    }, "&"),
  })

  if type(res) ~= "table" then
    zoho.log("error", "No response from Zoho accounts server", { dc = dc })
    return nil, "No response from Zoho accounts server."
  end
  local data = zoho.jsonDecode(res.body)
  if not res.ok then
    local msg = type(data) == "table" and zoho.firstNonBlank(data.error_description, data.error) or ("HTTP " .. tostring(res.status))
    local errText = "Zoho auth failed (" .. tostring(res.status) .. "): " .. tostring(msg)
    zoho.log("error", errText, { dc = dc, status = res.status })
    return nil, errText
  end
  if type(data) ~= "table" or zoho.isBlank(data.access_token) then
    zoho.log("error", "Zoho auth response missing access_token", { dc = dc, status = res.status })
    return nil, "Zoho auth response missing access_token."
  end

  local expiresIn = tonumber(data.expires_in) or 3600
  zoho.storeSet(zoho.KEYS.token, zoho.jsonEncode({
    accessToken = data.access_token,
    expiresAt = now + expiresIn,
    dc = dc,
    fingerprint = fingerprint(creds),
  }))
  return data.access_token
end

function zoho.getAccessToken(opts)
  opts = opts or {}
  local creds = opts.credentials or zoho.getCredentials()
  if type(creds) ~= "table" then
    return nil, "Zoho is not configured. Run 'Zoho: Configure'."
  end
  local now = opts.now or os.time()
  local cached = zoho.jsonDecode(zoho.storeGet(zoho.KEYS.token))
  if not opts.force and type(cached) == "table"
    and cached.fingerprint == fingerprint(creds)
    and isFresh(cached, now) then
    return cached.accessToken
  end
  return zoho.refreshAccessToken(creds, now)
end
```
