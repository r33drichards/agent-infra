#!/usr/bin/python3
"""Print the weechat bridge Authorization header as a JSON object.

Used as the `http_headers_helper` for the weechat MCP server in
~/.codex/config.toml. Codex runs this command when it builds the
bridge HTTP client and again whenever a bridge POST is rejected with
401/403, then retries the request with the fresh headers. Each run
mints a brand-new Keycloak client-credentials token, so the bridge
credential renews itself in-process and the app-server never has to
restart for token refresh.

stdout: {"Authorization": "Bearer <token>"}  (the helper contract)
Logs (no token material) go to ~/astra/helper-invocations.log.
"""
import json
import os
import sys
import time
import urllib.parse
import urllib.request

HOME = os.path.expanduser("~")
SECRET_FILE = os.path.join(HOME, "astra", "weechat-client-secret.txt")
TOKEN_URL = ("https://keycloak-production-295b.up.railway.app"
             "/realms/codex/protocol/openid-connect/token")
CLIENT_ID = "mcp-js-service"
LOG_PATH = os.path.join(HOME, "astra", "helper-invocations.log")


def note(msg):
    try:
        with open(LOG_PATH, "a") as f:
            f.write(f"{time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime())} {msg}\n")
    except Exception:
        pass


def mint():
    with open(SECRET_FILE) as f:
        secret = f.read().strip()
    data = urllib.parse.urlencode({
        "grant_type": "client_credentials",
        "client_id": CLIENT_ID,
        "client_secret": secret,
    }).encode()
    req = urllib.request.Request(TOKEN_URL, data=data, method="POST")
    with urllib.request.urlopen(req, timeout=20) as r:
        resp = json.load(r)
    return resp["access_token"], int(resp.get("expires_in", 0))


def main():
    last_err = None
    for attempt in (1, 2):
        try:
            token, expires_in = mint()
            note(f"mint ok (attempt {attempt}, expires_in {expires_in})")
            print(json.dumps({"Authorization": f"Bearer {token}"}))
            return 0
        except Exception as e:
            last_err = e
            note(f"mint FAILED (attempt {attempt}): {e}")
            time.sleep(1)
    print(f"mint_bridge_headers: {last_err}", file=sys.stderr)
    return 1


if __name__ == "__main__":
    sys.exit(main())
