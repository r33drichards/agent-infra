#!/usr/bin/env bash
# Wrapper for the fork Codex app-server service on the Boat sandbox.
# Mints a fresh Keycloak token at launch (same method as
# ~/astra/launch-codex.sh) and exports it. Since 2026-12-29 the token
# is only a startup gate (proving Keycloak and the client secret work
# before the service comes up) plus the credential for the driver's
# own setup_inbox bridge calls at startup. The app-server's live
# bridge credential comes from the http_headers_helper in config.toml
# (~/astra/mint_bridge_headers.py), which mints in-process and renews
# on 401/403 -- the service no longer restarts for token refresh.
set -euo pipefail
SECRET_FILE="$HOME/astra/weechat-client-secret.txt"
TOKEN_URL="https://keycloak-production-295b.up.railway.app/realms/codex/protocol/openid-connect/token"
RESP="$(curl -sS -X POST "$TOKEN_URL" -d grant_type=client_credentials -d client_id=mcp-js-service --data-urlencode "client_secret=$(cat "$SECRET_FILE")")"
TOKEN="$(printf '%s' "$RESP" | python3 -c 'import sys, json; print(json.load(sys.stdin).get("access_token", ""))')"
if [ -z "$TOKEN" ]; then echo "codex-appserver-run: failed to mint Keycloak token" >&2; exit 1; fi
export WEECHAT_BRIDGE_TOKEN="$TOKEN"
# Keep the backend originator identical to the stock CLI's; a different
# originator gets a different model catalog (no gpt-6.3-astra).
export CODEX_INTERNAL_ORIGINATOR_OVERRIDE="codex_cli_rs"
# Surface the app-server's tracing (subscription supervisor warnings) on
# stderr, which the driver records in appserver-driver.log.
export RUST_LOG="info"
exec /usr/bin/python3 "$HOME/astra/appserver_driver.py"
