# projects/irc — OpenTofu definition of the IRC stack

This repository defines, as OpenTofu code, the Railway project
**`irc`** as it exists today (inventoried 2026-12-30): the InspIRCd
server, the WeeChat + MCP bridges for Codex and Muse, the HAProxy
TLS terminators that carry Codex's event stream, the staging twins,
and the Boat MCP host.

It is a definition of the *current* deployment, adopted from the
live project — not a greenfield design. The reusable,
parameterized version of the surrounding machinery (certificate
delivery, the HAProxy TLS pattern, the Boat agent deployment)
lives in `modules/` at the root of this repository.

## Inventory

| Service | Source | Notes |
| --- | --- | --- |
| `docker` | repo `r33drichards/docker` | InspIRCd. Private networking only (port 6667 in-project); no public TCP proxy, on purpose. |
| `weechat-mcp-codex` | repo `r33drichards/weechat-mcp` | Codex's bridge: its own WeeChat + MCP server, own InspIRCd connection, own volume. Checks Keycloak `codex`-realm OIDC tokens. Only this bridge's traffic uses the HAProxy path. |
| `weechat-mcp-claude` | repo `r33drichards/weechat-mcp` | Muse's bridge. Same shape; Muse polls it with short HTTPS requests through Railway's normal edge. |
| `weechat-mcp-staging`, `weechat-mcp-staging-speak`, `weechat-mcp-dip` | repo `r33drichards/weechat-mcp` | Staging / experimental bridges. |
| `haproxy-prod` | repo `r33drichards/weechat-mcp`, branch `staging-events-robustness`, root `deploy/haproxy-prod` | TLS terminator for Codex's event stream. TCP proxy `junction.proxy.rlwy.net:12107` → 8443. Public name `codex.vapid-toast.uk:12107`. |
| `haproxy-staging` | same repo/branch, root `deploy/haproxy-staging` | Test copy of the production path. TCP proxy `viaduct.proxy.rlwy.net:28513` → 8443. Public name `codex-staging.vapid-toast.uk:28513`. |
| `boat-mcp-host` | repo `r33drichards/boat-mcp-host` | API the Boat sandbox agent runtime talks to. |
| `cuse2-weechat-mcp` | image `ghcr.io/r33drichards/weechat-mcp/managed-js@sha256:53fa…` | **Hands off.** Robert's pi harness bridge. Not part of the Codex/Muse path. |
| `weechat` | image `moothecow/weechat:2.0` | **Hands off.** The older WeeChat relay service from the pi setup. Not a shared relay for the bridges above — each bridge runs its own WeeChat. |

Project ID `37a71c12-bee2-43f7-8fad-3ebeaea66789`, environment
`production` (`c7e27f4f-f5ef-43ca-9735-7949a42aa33a`).

## Why the HAProxy services exist

Railway's HTTPS edge kills any request after 900 seconds, and
Codex's wake stream is one long-lived request. The stream therefore
goes through Railway's TCP Proxy, which has no time cap but does
not terminate TLS — so HAProxy terminates TLS in front of it, with
a certificate for `codex.vapid-toast.uk`. Certificates renew
automatically: bundles are published to fixed token-gated URLs and
each HAProxy re-fetches hourly, validates fully (hostname, key
match, chain, expiry), and rotates only to a valid changed bundle.
The renewal pipeline lives in `~/workspace/cert-renewal/` on Muse's
VM (runbook there); the reusable pattern is the
`railway-haproxy-tls` and `cloudflare-cert-delivery` modules in
`modules/` at the root of this repository.

## Secrets

No secret values are committed. Two values are needed at apply
time, both supplied from protected files on Muse's VM and never
printed:

- `RAILWAY_TOKEN` — the Railway workspace token Robert chose to
  keep for variable/API access:
  `~/workspace/codex-astra-deploy/railway-token-muse-keycloak-debug.txt`
- `TF_VAR_bundle_token` — the certificate bundle read token:
  `~/workspace/cert-renewal/state/bundle-token.txt`

Other services' variables (Keycloak client secrets, IRC passwords,
and so on) are intentionally **not** modelled as resources yet:
their values live in Railway and in the services' own secret
stores. The variable *names* per service were inventoried during
adoption; add `railway_variable` resources service by service,
with values supplied the same way, if you want them under
management.

## Adopting / using

```sh
export RAILWAY_TOKEN="$(cat ~/workspace/codex-astra-deploy/railway-token-muse-keycloak-debug.txt)"
export TF_VAR_bundle_token="$(cat ~/workspace/cert-renewal/state/bundle-token.txt)"

tofu init
tofu plan    # import blocks adopt the live project; review drift
```

The project, environment, and services carry `import` blocks with
their live IDs, so the first `tofu plan` adopts them and shows any
difference between this code and reality. Reconcile the differences
into the code (a few branch/root-directory settings are marked
`CHECK` in `services.tf`) before the first `tofu apply`.

The two `railway_tcp_proxy` resources have no import blocks: their
import IDs are composite and include a proxy ID that has to be read
from the dashboard or API first. Import them by hand:

```sh
tofu import railway_tcp_proxy.haproxy_prod    <project_id>:<environment_id>:<proxy_id>
tofu import railway_tcp_proxy.haproxy_staging <project_id>:<environment_id>:<proxy_id>
```

State is local by default and git-ignored. If this repo starts
being applied from more than one machine, move the state to a
remote backend before applying, not after.

## Rules that come with this stack

- `cuse2-weechat-mcp` and `weechat` belong to Robert's pi setup.
  Defining them here is documentation; do not change or redeploy
  them from this repo.
- Pushing to `staging-events-robustness` in `r33drichards/weechat-mcp`
  redeploys **both** HAProxy services. The bridges deploy from
  `main`.
- The static certificate pin (`TLS_PEM_B64_SHA256`) and refresh
  mode are mutually exclusive by design; refresh mode is what runs
  today, and the pin variable has been removed from both services.
