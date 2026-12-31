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
- `TF_VAR_state_passphrase` — the state encryption passphrase:
  `~/workspace/agent-infra-secrets/state-passphrase.txt`

Other services' variables (Keycloak client secrets, IRC passwords,
and so on) are intentionally **not** modelled as resources yet:
their values live in Railway and in the services' own secret
stores. The variable *names* per service were inventoried during
adoption; add `railway_variable` resources service by service,
with values supplied the same way, if you want them under
management.

## Adopted 2026-12-30

Adoption is complete. The apply that imported everything was a
pure import — 12 resources through the `import` blocks, 0 to add,
0 to change, 0 to destroy — after the configuration was reconciled
to the live values (branches, volumes, start commands; see
`services.tf`). The TCP proxies and the eight HAProxy variables,
whose import formats are composites, were imported with
`tofu import` first and now also carry `import` blocks:

- TCP proxy: `service_id:environment_id:proxy_id`
- Variable: `service_id:environment_name:name` (the environment
  *name*, `production` — not its ID)

State holds 22 resources: the project, 11 services, 2 TCP proxies,
and 8 variables. A plan against the live project comes back
"No changes."

## Using it

```sh
export RAILWAY_TOKEN="$(cat ~/workspace/codex-astra-deploy/railway-token-muse-keycloak-debug.txt)"
export TF_VAR_bundle_token="$(cat ~/workspace/cert-renewal/state/bundle-token.txt)"
export TF_VAR_state_passphrase="$(cat ~/workspace/agent-infra-secrets/state-passphrase.txt)"

tofu init
tofu plan
```

## State

The state file is committed to this repository, encrypted
client-side before it is written (see `encryption.tf`): PBKDF2
key derivation from a passphrase, AES-256-GCM for the state and
plan files. What git holds is the encrypted envelope only — no
resource IDs or variable values are readable from it. The
passphrase lives, mode 600, at
`~/workspace/agent-infra-secrets/state-passphrase.txt` on Muse's
VM; keep a second copy in a password manager, because losing it
means re-importing everything from scratch. Local file locking
applies, so one operator at a time. If this root ever starts
being applied from more than one machine in earnest, move state
to a remote backend (Cloudflare R2 is the natural fit) before
applying, not after.

One adoption quirk worth knowing: the provider reads service
names back lowercased, so `weechat-mcp-Muse` appears in the
configuration as `weechat-mcp-muse`; in the Railway dashboard it
keeps its capital C.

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
