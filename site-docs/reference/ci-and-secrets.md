# CI and secrets

## Workflows

### `tofu` (`.github/workflows/tofu.yml`)

The path by which the stack changes. OpenTofu is pinned to
1.13.14, matching local development.

| Trigger | Jobs |
| --- | --- |
| Pull request touching `projects/`, `modules/`, `examples/`, or the workflow | Validate every root and module; plan `projects/irc` into the run summary. Nothing is applied. |
| Push to `main` (same paths), or manual dispatch | Validate; apply `projects/irc`; commit the encrypted state back to `main` (`[skip ci]`) if it changed. |

Applies are serialized by a concurrency group
(`cancel-in-progress: false` — an apply is never interrupted to
start another). The commit step fetches and soft-resets onto
the newest `main` before diffing, so a run dispatched from an
older commit no-ops instead of failing on a non-fast-forward
push.

### `Deploy Docs` (`.github/workflows/deploy-docs.yml`)

Builds this documentation with MkDocs and publishes it to
GitHub Pages on every push to `main` that touches `site-docs/`
or `mkdocs.yml`, or on manual dispatch. (The mcp-js
documentation, whose layout this follows, builds through Nix;
this repository builds with a pinned `pip` install of MkDocs —
the site configuration and structure are the same.)

## Secrets

No secret value exists in this repository. Each credential
lives in exactly one protected place and is supplied at run
time:

| Credential | Used for | Lives at | CI form |
| --- | --- | --- | --- |
| Railway workspace token | The Railway provider, in `projects/irc` | Mode-600 file on the operator's VM | `RAILWAY_TOKEN` secret |
| Bundle token | Reading the certificate bundles; the Worker's `BUNDLE_TOKEN`; HAProxy `TLS_BUNDLE_TOKEN` | Mode-600 file in the cert-renewal workspace | `TF_VAR_BUNDLE_TOKEN` secret |
| State passphrase | Unlocking the encrypted state in every root | Mode-600 file outside the repo; a copy belongs in the owner's password manager | `TF_VAR_STATE_PASSPHRASE` secret |
| Cloudflare DNS token (`agent-infra-dns`) | DNS edits for `vapid-toast.uk`: certbot challenges, the DNS records in `examples/current` | Mode-600 file on the operator's VM | Not used by CI |
| Wrangler OAuth login | Workers/KV/routes for `examples/current` | The operator's Wrangler config | Not used by CI (OAuth logins do not travel) |
| Keycloak client secret (`mcp-js-service`) | Boat Codex's bridge passes | Protected file inside the Boat sandbox | Not used by CI |
| ChatGPT sign-in | Boat Codex's model access | `~/.codex/auth.json` in the Boat sandbox | Not used by CI |
