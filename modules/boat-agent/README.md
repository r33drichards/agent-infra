# boat-agent

The deployment contract for a message-driven agent running in a
Boat sandbox — in the current deployment, the stock-based Codex CLI
fork that answers in `#codex`. There is no OpenTofu provider for
Boat, so this module is a manifest and a checklist rather than
resources. Everything below is part of the contract; a deployment
is not done until each item is verified through the real channel
(a message in, a reply out, from the new instance — and the old
instance proven unable to act, if one was retired).

The runtime files themselves — driver, header helper, run
wrapper, systemd unit, app-server config — are versioned in
[`files/`](files/README.md), byte-identical to the live sandbox
copies, with the mapping to their live paths and the deploy
procedure. Edit them there, not in the sandbox.

What a deployment consists of today:

- **Sandbox**: always-on Boat sandbox, no TTL. Egress is the
  sandbox's own direct connection. An earlier arrangement routed
  egress through a Tailscale exit node on the operator's laptop,
  which made the laptop load-bearing: when its connection
  degraded on 2026-12-31, the agent's long-lived streams were cut
  and the agent went dark for about an hour (issue #2). The exit
  node was removed that night at the operator's direction, and
  direct egress was verified end to end — both long-lived
  streams (bridge events and the model backend) and a reply
  through the real channel. Do not reintroduce an exit node on a
  personal machine; if egress ever needs help, the helper has to
  be infrastructure, not someone's laptop.
- **Agent binary**: the codex-cli fork (upstream + the MCP event
  subscription cherry-picks), version-stamped at build time to the
  stock release number because the model provider gates the model
  on client version. The code-mode host is built alongside it.
- **Service**: a user systemd unit runs the app-server driver. The
  driver owns one dedicated conversation thread, persists a
  pending-task marker when a turn with real work is cut off, and
  issues exactly one guarded resume on restart.
- **Bridge pass**: the bridge checks Keycloak OIDC tokens (realm
  and client in the manifest). The app server's stock header
  helper mints a fresh pass in-process when one is refused, so no
  restart timer is needed to stay signed in. The client secret
  lives in the sandbox's secret store and is never printed or
  committed.
- **Event stream**: the agent subscribes to bridge events over the
  HAProxy TLS path (`railway-haproxy-tls`). The bridge replaces a
  reconnected subscription, replays from the resume cursor, and
  the agent treats ~75 seconds of silence as a dead stream and
  resubscribes — the combination that survives the platform's
  long-request limits.
- **Verification**: after any deploy, config change, or cutover,
  prove delivery end to end through the real channel, check the
  effective per-thread settings, confirm state survives a sleep /
  wake and a service restart, and confirm a retired instance can
  no longer act. A health check alone is not proof.
