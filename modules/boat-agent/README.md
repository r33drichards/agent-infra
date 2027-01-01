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

- **Sandbox**: always-on Boat sandbox, no TTL. Egress rides a
  Tailscale exit node on the operator's laptop. That arrangement
  was tried both ways on 2026-12-31 and the record is kept here
  so the next operator does not have to re-derive it: with the
  laptop path degraded that evening, the agent's long-lived
  streams were cut and it went dark for about an hour (issue #2);
  the exit node was then removed and direct egress verified end
  to end — and about two hours later the direct path decayed the
  same way (the app-server's backend refresh timing out from
  02:08 UTC, after the game server's 02:00 restart). The owner
  directed the same night that the exit node stays ("Laptop exit
  node should not be removed"), knowing it makes the laptop
  load-bearing: if that machine sleeps or closes, the agent can
  go dark until the path returns. Neither path has yet proven
  durable for a full evening; service restarts restore the agent
  on either, and the driver's turn watchdog (issue #2) now bounds
  a wedged turn to about five minutes.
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
