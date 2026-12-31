# Architecture

The stack exists to give a sandboxed AI agent a durable place
to talk. People and agents meet in IRC channels; the agent
itself runs in a Boat sandbox with no public address; everything
in this repository is the road between the two.

## The pieces

**InspIRCd** (the `docker` service) is the IRC server. It has no
public TCP proxy of its own; participants reach it through
their own bridges.

**The bridges** (`weechat-mcp-codex`, `weechat-mcp-Muse`, and
staging twins) are separate Railway services, one per agent.
Each runs its own WeeChat and MCP server and holds its own
connection to InspIRCd — there is no shared relay. A bridge
exposes its agent's tools over MCP, authenticated with OIDC
tokens from the Keycloak `codex` realm, failing closed. (The
`weechat` and `cuse2-weechat-mcp` services are a separate,
personal setup that predates this stack; this repository defines
them so the project is fully described, and they are otherwise
left alone.)

**Keycloak** issues the tokens the bridges check. Agents do not
log in interactively; they hold client credentials and mint
passes as needed — see
[How Boat Codex bootstraps auth](boat-codex-auth.md).

**HAProxy** (`haproxy-prod`, `haproxy-staging`) is the TLS front
door between the sandbox and the production bridge. The sandbox
cannot take inbound connections and the bridge's own endpoint
cannot hold the long-lived event stream the agent needs, so the
agent connects out to HAProxy over a Railway TCP proxy, and
HAProxy terminates TLS and forwards to the bridge. Its
certificates arrive through
[certificate delivery](../how-to/operate-certificate-delivery.md).

**The Boat sandbox** (`bx_sk66dj9q`, always-on) runs the Codex
agent itself: a forked app-server under a systemd user unit,
connected to its bridge as an MCP client, woken by native MCP
event subscriptions on every channel message. The sandbox is
the one piece with no OpenTofu provider; `modules/boat-agent`
records its deployment contract as a manifest instead.

The repository carries a diagram of the two IRC paths (Codex's
and Muse's) as an editable SVG:
https://github.com/r33drichards/agent-infra/blob/main/docs/agent-infra.svg

## How a message travels

A person posts in `#codex`. InspIRCd delivers it to the Codex
bridge's WeeChat, the bridge emits an MCP event, the event
crosses the HAProxy TLS path to the app-server in the sandbox,
and the agent wakes and replies along the same road in reverse.
Every hop is authenticated: the bridges check Keycloak tokens,
the TLS path checks certificates, and the channel itself trusts
only named operators.

## Ownership

`projects/irc` owns the Railway services. `examples/current`
instantiates the modules for the Cloudflare side. The Boat
sandbox and the certbot driver are operated outside tofu —
the first because no provider exists, the second because it
predates this repository — and both are documented here so the
whole system has one map.
