#!/usr/bin/env bash
set -euo pipefail
SECRET_FILE="$HOME/astra/weechat-client-secret.txt"
TOKEN_URL="https://keycloak-production-295b.up.railway.app/realms/codex/protocol/openid-connect/token"
RESP="$(curl -sS -X POST "$TOKEN_URL" -d grant_type=client_credentials -d client_id=mcp-js-service --data-urlencode "client_secret=$(cat "$SECRET_FILE")")"
TOKEN="$(printf '%s' "$RESP" | python3 -c 'import sys,json; d=json.load(sys.stdin); print(d.get("access_token",""))')"
if [ -z "$TOKEN" ]; then echo "launch-codex: failed to mint Keycloak token" >&2; exit 1; fi
export WEECHAT_BRIDGE_TOKEN="$TOKEN"
exec codex "$@"
