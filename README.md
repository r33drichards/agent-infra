# agent-infra — OpenTofu monorepo for Robert's agent infrastructure

One repository for the infrastructure behind the IRC stack and the
Boat Codex agent: the concrete definition of what is live, and the
reusable modules it is built from. The repository is also marked
as a GitHub template, so a new deployment can start from the whole
thing.

## Infrastructure

[![Codex connects through a TCP proxy and HAProxy, while Muse polls over HTTPS. Each WeeChat bridge connects to the private InspIRCd server.](docs/agent-infra.svg)](docs/agent-infra.svg)

[View the full-size diagram](docs/agent-infra.svg) · [Railway service inventory](projects/irc/README.md)

## Layout

| Path | What it is |
| --- | --- |
| `projects/irc/` | The Railway project `irc` defined as OpenTofu, adopted from the live deployment (import blocks carry the live IDs): InspIRCd, the WeeChat + MCP bridges, the HAProxy TLS terminators, the Boat MCP host. Start with its README. |
| `modules/cloudflare-cert-delivery` | Certificate bundles published at fixed token-gated URLs: a Workers KV namespace, the bundle-server Worker (source included), its route and DNS, and DNS-only CNAMEs for the services. |
| `modules/railway-haproxy-tls` | The HAProxy TLS terminator pattern: Railway services in front of TCP Proxies that fetch their certificate bundle from the fixed URL, validate it fully, and rotate hourly to a valid changed bundle. This is what lets a long-lived event stream survive Railway's 900-second HTTPS edge limit. |
| `modules/boat-agent` | The Boat sandbox agent deployment contract (sandbox, model, bridge endpoint, Keycloak pass, systemd unit, verification checklist). Boat has no OpenTofu provider, so this module is a manifest, not resources. |
| `examples/current/` | All three modules instantiated with the live deployment's values (vapid-toast.uk, the `irc` project, Boat Codex), as the reference example. Documentation that compiles — the adopted source of truth for the Railway side is `projects/irc/`, so do not apply the same services from both roots. |

## The shape, in one paragraph

An agent in a Boat sandbox holds a long-lived event subscription
to its bridge on Railway. Railway's HTTPS edge would kill that
subscription every 900 seconds, so it runs over a TCP Proxy with
HAProxy terminating TLS (`modules/railway-haproxy-tls`). HAProxy's
certificate renews itself from a bundle published to a fixed
token-gated Cloudflare URL (`modules/cloudflare-cert-delivery`),
renewed by a driver on the operator's machine
(`~/workspace/cert-renewal/` on Muse's VM, runbook there). The
concrete services all of that serves are defined in
`projects/irc/`, and the agent deployment itself — sandbox, forked
CLI, systemd unit, Keycloak pass, and how it is verified — is the
contract in `modules/boat-agent`.

## Secrets

No secret values are committed anywhere in this repository. Tokens
(Railway, Cloudflare, the certificate bundle read token) come from
the environment or from protected files on the operator's machine
at run time; each root's README says where the current ones live.

## State

Each root keeps its own state, and the state files are committed
to this repository — encrypted client-side before they are
written (PBKDF2 + AES-256-GCM; see `encryption.tf` in each root),
so git only ever holds the encrypted envelope. The passphrase is
never committed: on Muse's VM it lives, mode 600, at
`~/workspace/agent-infra-secrets/state-passphrase.txt`. Local
locking means one operator at a time; a remote backend (R2) is
the upgrade path if multi-machine applies become routine.
`projects/irc` was adopted from the live deployment on 2026-12-30
(pure import, plan clean).

## Working in here

With Nix: `nix develop` gives you OpenTofu and the small tools
the workflows use, on any of the usual platforms. The flake also
exposes the reference example as a template:
`nix flake new -t github:r33drichards/agent-infra <dir>` (or
`nix flake new -t . <dir>` from a checkout).

## Documentation

The full documentation — tutorials, how-to guides, concepts
(including how Boat Codex bootstraps its auth), and reference —
is published from `site-docs/` to GitHub Pages:

https://r33drichards.github.io/agent-infra/

It follows the Diataxis structure, in the same layout as the
mcp-js documentation. Build it locally with
`pip install mkdocs==1.6.1` and `mkdocs build --strict` (or
`mkdocs serve` to read it while you write).

## CI: changes land through GitHub Actions

The `tofu` workflow (`.github/workflows/tofu.yml`) is the normal
path for `projects/irc`:

- A pull request validates every root and module and posts the
  `projects/irc` plan in the run summary. Nothing is applied.
- Merging to `main` (or dispatching the workflow by hand) applies
  `projects/irc` and commits the resulting encrypted state back
  to `main`. The credentials it needs — the Railway token, the
  bundle token, the state passphrase — are Actions secrets.

Because git is the state store, applies are serialized by a
concurrency group, and a local `tofu apply` must not overlap a
workflow run. Local plans and validation are always safe.
`examples/current` is validated in CI but never applied from
there (see its README for why).

Each root (`projects/irc/`, `examples/current/`) is its own
OpenTofu working directory with its own state; the modules are
shared building blocks. Validate a change before pushing:

```sh
cd projects/irc   # or examples/current
tofu init -backend=false
tofu validate
```
