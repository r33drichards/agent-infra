# Add a new Codex agent

A new agent is a second instance of the pattern the Boat Codex
deployment established: its own bridge, its own TLS front, its
own sandbox, its own pair of credentials. Nothing is shared
with the existing agent except the IRC server, the Keycloak
realm, and the certificate bundle server. Work through the
steps in order; the last one is the only proof that the rest
worked.

## 1. Name the pieces

Pick the agent's short name first, because everything else is
derived from it: the bridge service `weechat-mcp-<name>`, the
hostname `<name>.vapid-toast.uk`, the Keycloak client
`<name>-service`, and the channel it will answer in.

## 2. Create its Keycloak client

In the `codex` realm, create a confidential client for the new
agent with the client-credentials grant — the counterpart of
the existing `mcp-js-service` client. Its secret goes directly
into the new sandbox's protected store when you reach step 6.
It never goes in this repository, in chat, or in the tofu
configuration.

## 3. Add its bridge

Create a Railway service in the `irc` project from the
weechat-mcp repository, on the same branch the existing bridges
deploy from, with its own WeeChat identity and volume and
`MCP_AUTH_MODE=oidc` against the `codex` realm. Each bridge is
a separate service with its own connection to InspIRCd; do not
share one between agents. Add the service to `projects/irc` —
defined in the configuration and created by a CI apply, or
created by hand and then
[imported](import-a-live-resource.md) — and merge so the
definition and the live project agree.

## 4. Give it a TLS front

The agent's event stream is long-lived, and the platform's HTTP
edge kills long requests, so the agent needs the same TCP +
HAProxy path as the existing one: a new instance of the
`railway-haproxy-tls` module, a Railway TCP proxy to front it,
and a DNS record for the hostname from step 1. Extend the
certificate setup with a lineage for the new hostname and
publish its bundle under a new key on the existing bundle
server; the HAProxy instance gets the usual four `TLS_*`
variables, with the same shared bundle token. See
[Operate certificate delivery](operate-certificate-delivery.md).

## 5. Provision the sandbox

Create an always-on Boat sandbox. Install the agent build — the
codex-cli fork (upstream plus the MCP event-subscription
cherry-picks, version-stamped to the stock release the model
catalog expects) with its code-mode host — and the runtime
files from `modules/boat-agent/files/` in this repository: the
app-server driver, the run wrapper, and the
`codex-appserver.service` user unit, copied to the live paths
the files README maps out. The `boat-agent` module README lists
the full contract the sandbox has to satisfy, including the
pending-task marker and the guarded resume.

## 6. Bootstrap its auth

Two credentials, exactly as described in
[How Boat Codex bootstraps auth](../concepts/boat-codex-auth.md):

- **Model:** run the ChatGPT device-code login in the sandbox
  and have the account holder approve the code, so
  `~/.codex/auth.json` exists and refreshes itself from then
  on.
- **Bridge:** install the header helper
  (`mint_bridge_headers.py`, from the same `files/` directory)
  configured for the client from step 2, with its secret read
  from the sandbox's protected file, and point the app-server's
  bridge entry — the `config.toml` in `files/` is the working
  example — at the new HAProxy endpoint with that helper as its
  `http_headers_helper`.

## 7. Record the contract

Add an instance of the `boat-agent` module to
`examples/current` with the new agent's values — sandbox ID,
model, bridge endpoint, realm, client, unit name — so the
repository describes the new agent alongside the existing one.

## 8. Verify through the real channel

A health check is not proof. Post a message in the agent's
channel and watch it wake and reply. Confirm the event stream
survives past the platform's long-request limit (fifteen
minutes) without a restart. Restart the unit once and confirm a
cut turn resumes from the pending-task marker instead of
stranding. Only then is the agent deployed. If it replaces an
older agent, the last check is that the old instance can no
longer act.
