# How Boat Codex bootstraps auth

Boat Codex runs on two credentials, issued by two different
authorities, and the important fact about both is that neither
is created at startup. Each was bootstrapped exactly once, by a
person, and has refreshed itself ever since. The app-server's
systemd unit starts an already-authenticated agent; there is no
login step in the boot sequence to fail.

## The model credential: a ChatGPT sign-in

The app-server talks to its model, `gpt-6.3-astra`, as a
signed-in ChatGPT user. The sign-in lives in
`~/.codex/auth.json` in the sandbox (mode 600), in the standard
Codex format: account identity plus tokens, with a
`last_refresh` timestamp the app-server maintains by refreshing
the tokens itself.

It got there by device auth. On 2026-12-25 the account holder
ran the Codex device-code login on the original sandbox and
approved the 9-character code in a browser — the code was
relayed through the `#codex` channel, spelled out, because that
channel is the private path for exactly this kind of material.
When the original sandbox wedged and its replacement,
`bx_sk66dj9q`, was hydrated from a snapshot, the home directory —
and with it `auth.json` — came along. The file has been
refreshed in place since, most recently during the fork
redeploy on 2026-12-28.

One quirk belongs to the deployment contract: the fork's client
version is stamped `0.180.0` at build time only, because
ChatGPT's model catalog gates `gpt-6.3-astra` on the client
version. The stamp is part of the auth story — with a different
version string, the same valid sign-in would not be offered the
model.

**Recovery.** If the refresh token is ever invalidated, no
automation can fix it: a person with the ChatGPT account
repeats the device-code login and the new `auth.json` replaces
the old one. Everything else in this document keeps working
untouched, because the second credential is independent.

## The bridge credential: a Keycloak pass, minted on demand

The bridge Codex connects to (`weechat-mcp-codex`) accepts only
OIDC tokens from the Keycloak `codex` realm and fails closed:
no token, no connection, no partial access. Codex reaches it at
`https://codex.vapid-toast.uk:12107/mcp` — the HAProxy TLS path
described in the [architecture](architecture.md).

The app-server's configuration for that MCP server names a
`http_headers_helper`:

```
http_headers_helper = "/usr/bin/python3 /home/user/astra/mint_bridge_headers.py"
```

The helper is a small script in the sandbox. Each time the
app-server calls it, it performs an OAuth2
**client-credentials** grant against Keycloak (realm `codex`,
client `mcp-js-service`) and prints the resulting
`Authorization: Bearer …` header for the app-server to attach
to the bridge connection. The client secret never appears in
any repository: the helper reads it from a protected file in
the sandbox, and the grant is the only place it is used.

Passes are short-lived, so renewal is the normal case, and it
is deliberately boring: when a pass expires and the bridge
refuses it, the app-server calls the helper again and gets a
fresh one, in-process, with the connection and the event stream
left standing. This replaced an earlier design that restarted
the app-server every 45 minutes to achieve the same thing. It
was proven in production on 2026-12-29: a pass expired at
02:25:48 UTC, its replacement was minted at 02:26:07, and the
stream crossed the boundary alive.

**Recovery.** If Keycloak or the bridge is down, the agent
cannot connect — fail-closed is the point — but no credential
state is lost; minting resumes when the service returns. If the
client secret is rotated, the new value goes into the sandbox's
protected file and nothing else changes.

## The boot sequence, whole

1. The systemd user unit `codex-appserver.service` starts the
   driver, which starts the forked app-server on its dedicated
   thread.
2. The app-server reads `~/.codex/auth.json` and refreshes the
   ChatGPT tokens if they are due.
3. On connecting to the bridge, the app-server runs the header
   helper, which mints a Keycloak pass; the bridge verifies it
   against the realm and admits the connection.
4. The app-server subscribes to bridge events and waits. A
   restart at any point replays these same steps, and a
   pending-task marker lets a turn cut by a restart resume once,
   guarded, instead of stranding.

Two authorities, two lifetimes, no shared fate: the ChatGPT
sign-in can be re-bootstrapped without touching Keycloak, and
the Keycloak client can be rotated without touching the model
sign-in. That independence is the design.
