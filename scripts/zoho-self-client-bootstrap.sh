#!/usr/bin/env bash
# Exchange a one-time Zoho Self Client Grant Token for a permanent Refresh Token
# and list available Zoho Projects Portal IDs.
#
# Required Self Client scopes:
#   ZohoProjects.portals.READ,ZohoProjects.projects.READ,ZohoProjects.tasks.READ,ZohoProjects.milestones.READ,ZohoProjects.bugs.READ
set -euo pipefail

DC="${ZOHO_DC:-com}"
CLIENT_ID="${ZOHO_CLIENT_ID:-}"
CLIENT_SECRET="${ZOHO_CLIENT_SECRET:-}"
GRANT_TOKEN="${ZOHO_GRANT_TOKEN:-}"

usage() {
  cat <<'EOF'
Usage: zoho-self-client-bootstrap.sh --client-id ID --client-secret SECRET --grant-token CODE [--dc com|eu|in|com.au|jp|ca|sa|uk]

Environment variables ZOHO_DC, ZOHO_CLIENT_ID, ZOHO_CLIENT_SECRET, ZOHO_GRANT_TOKEN are also supported.
EOF
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dc)            DC="$2"; shift 2 ;;
    --client-id)     CLIENT_ID="$2"; shift 2 ;;
    --client-secret) CLIENT_SECRET="$2"; shift 2 ;;
    --grant-token)   GRANT_TOKEN="$2"; shift 2 ;;
    -h|--help)       usage ;;
    *)               echo "Unknown option: $1" >&2; usage ;;
  esac
done

DC="${DC#.}"
[[ -n "$CLIENT_ID" && -n "$CLIENT_SECRET" && -n "$GRANT_TOKEN" ]] || usage

json_get() {
  local expr="$1"
  if command -v jq >/dev/null 2>&1; then
    jq -r "$expr // empty"
  else
    python3 -c 'import json,sys
data = json.load(sys.stdin)
for part in sys.argv[1].lstrip(".").split("."):
    data = data.get(part, "") if isinstance(data, dict) else ""
print(data if isinstance(data, str) else ("" if data is None else data))' "$expr"
  fi
}

echo "Exchanging Self Client grant token against accounts.zoho.${DC}..."
TOKEN_RESP="$(curl -sS -X POST "https://accounts.zoho.${DC}/oauth/v2/token" \
  --data-urlencode "grant_type=authorization_code" \
  --data-urlencode "client_id=${CLIENT_ID}" \
  --data-urlencode "client_secret=${CLIENT_SECRET}" \
  --data-urlencode "code=${GRANT_TOKEN}")"

ERROR="$(printf '%s' "$TOKEN_RESP" | json_get '.error')"
if [[ -n "$ERROR" ]]; then
  echo "Zoho token exchange failed: ${ERROR}" >&2
  echo "$TOKEN_RESP" >&2
  exit 1
fi

REFRESH_TOKEN="$(printf '%s' "$TOKEN_RESP" | json_get '.refresh_token')"
ACCESS_TOKEN="$(printf '%s' "$TOKEN_RESP" | json_get '.access_token')"

if [[ -z "$REFRESH_TOKEN" ]]; then
  echo "No refresh_token returned. Ensure your Self Client code is valid and unused." >&2
  exit 1
fi

echo ""
echo "=== Save these values in SilverBullet via 'Zoho: Configure' ==="
echo "Data Center:   ${DC}"
echo "Client ID:     ${CLIENT_ID}"
echo "Refresh Token: ${REFRESH_TOKEN}"
echo ""

if [[ -n "$ACCESS_TOKEN" ]]; then
  echo "=== Available Zoho Projects Portals ==="
  PORTALS_RESP="$(curl -sS -H "Authorization: Bearer ${ACCESS_TOKEN}" -H "Accept: application/json" \
    "https://projectsapi.zoho.${DC}/api/v3/portals" || true)"
  if command -v jq >/dev/null 2>&1; then
    printf '%s' "$PORTALS_RESP" | jq -r '
      (if type == "array" then . else (.portals // .data // []) end)[]
      | "  Portal ID: \(.id_string // .id)  |  Name: \(.name // .portal_name // "?")"
    ' 2>/dev/null || echo "  (Could not parse portals response; check Portal ID in Zoho Projects URL)"
  else
    printf '%s' "$PORTALS_RESP" | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
    items = d if isinstance(d, list) else d.get("portals") or d.get("data") or []
    for p in items:
        pid = p.get("id_string") or p.get("id") or "?"
        name = p.get("name") or p.get("portal_name") or "?"
        print(f"  Portal ID: {pid}  |  Name: {name}")
except Exception:
    print("  (Could not parse portals response; check Portal ID in Zoho Projects URL)")
'
  fi
fi
