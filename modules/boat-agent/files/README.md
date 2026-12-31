# Boat agent runtime files

These are the actual files the Boat Codex agent runs on, copied
byte-for-byte from the live sandbox (`bx_sk66dj9q`). The sandbox
is the one part of the stack with no OpenTofu provider, so this
directory is its source of truth: **edit here, then deploy to
the sandbox** — do not edit in the sandbox and let the copies
drift.

| File here | Live location in the sandbox | What it is |
| --- | --- | --- |
| `codex-appserver.service` | `~/.config/systemd/user/codex-appserver.service` | The user unit. Runs the wrapper, restarts it always. |
| `codex-appserver-run.sh` | `~/astra/codex-appserver-run.sh` | The wrapper. Mints a Keycloak token once at startup (a gate proving the client secret works, plus the credential for the driver's own startup bridge calls), exports `WEECHAT_BRIDGE_TOKEN`, `CODEX_INTERNAL_ORIGINATOR_OVERRIDE=codex_cli_rs` and `RUST_LOG=info`, then execs the driver. |
| `appserver_driver.py` | `~/astra/appserver_driver.py` | The driver. Points the bridge subscription at the stable inbox, spawns the fork app-server over stdio, holds the dedicated thread, tracks turns, implements the pending-task marker + one guarded resume for turns cut by a restart, and restarts the unit when a turn is wedged (repeated response-stream disconnects and no progress for five minutes — see the module docstring and issue #2). Its module docstring is the design document. |
| `mint_bridge_headers.py` | `~/astra/mint_bridge_headers.py` | The `http_headers_helper` from `config.toml`. Mints a fresh Keycloak client-credentials token (realm `codex`, client `mcp-js-service`) on every call and prints the `Authorization` header as JSON. This is what renews the bridge credential in-process; the service never restarts for token refresh. |
| `config.toml` | `~/.codex/config.toml` | The app-server's configuration: model and reasoning mode, the weechat bridge server (events + wake_on_event, the helper, the 21-tool allowlist), the computer-use and mca-rcc stdio servers, and the message.created subscription on the `codex-app` inbox. |
| `board.py` | `~/astra/board.py` | The agent's helper for its NocoDB Agent Tasks board (list / in-progress / patch). |
| `launch-codex.sh` | `~/astra/launch-codex.sh` | The manual launcher the wrapper was modelled on: mints a token the same way, exports it, and execs the stock `codex` CLI for interactive use. Not part of the service path. |

Every file here is byte-identical to the live copy; the SHA-256
of each was checked against the sandbox when it was imported.

## What is deliberately not here

Two files in the sandbox hold secret values and are never
committed, in any form:

- `~/astra/weechat-client-secret.txt` — the Keycloak client's
  secret. The helper and the wrapper read it at run time.
- `~/astra/nocodb.env` — the board helper's `XC_TOKEN`.

Also not here: the app-server binary (`~/astra/codex-app-server`,
~1.3 GB) and the code-mode host. They are build outputs of the
codex-cli fork (upstream + the MCP event-subscription
cherry-picks, version-stamped at build time); rebuild them from
the fork, never commit them.

## Deploying a change

1. Edit the file here, on a branch, and merge through a pull
   request like any other change in this repository.
2. Copy the merged file to its live location in the sandbox.
3. Apply it according to the file:
   - `mint_bridge_headers.py` takes effect on the next token
     mint — no restart needed.
   - Anything else: `systemctl --user restart
     codex-appserver.service`.
4. Verify through the real channel: post in `#codex` and watch
   the agent wake and reply, and check
   `~/astra/appserver-driver.log` for a clean startup. A
   service that merely reports "active" is not proof.
5. If the change retires this instance, prove the old one can
   no longer act before calling the cutover done.

## Retired, do not resurrect

Earlier iterations used a 45-minute token-refresh timer
(`codex-appserver-refresh.timer`), a polling wake service
(`codex-wake.service` / `codex-wake.timer`, `~/astra/wake.sh`),
and external subscription watchdogs. All are disabled and were
removed on purpose — the in-process helper and native event
subscriptions replaced them. Do not re-enable any of them; if
something looks like it needs a timer or a watchdog, the bug is
upstream of that instinct.

One mechanism added later is not in that class, and the
distinction matters. The driver's turn watchdog (issue #2,
2026-12-31) polls nothing external, mints no tokens and touches
no subscriptions: it watches the active turn's own progress
signals inside the driver, and when a turn has provably stopped
progressing — repeated response-stream disconnects and no item
progress for five minutes — its only action is to terminate the
app-server so the unit restarts and the pending-task marker
machinery performs the recovery that a manual restart otherwise
would. A turn cut off from its model backend has no in-process
mechanism to appeal to; the restart is the recovery, and the
marker makes it safe. Do not generalise this into external
pollers or symptom timers — the retired list above still stands.
