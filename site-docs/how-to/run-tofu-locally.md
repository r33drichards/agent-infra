# Run OpenTofu locally

Most changes should go through CI (see the
[tutorial](../tutorials/first-change.md)). Run tofu locally to
inspect state, debug a plan, or prepare an import. Plans and
validation are always safe. **Never run a local `apply` while a
workflow apply is in flight** — git is the state store, so two
applies at once can collide; the workflow serializes its own
runs, but it cannot see yours.

## Supply the credentials

Nothing secret is in the repository. Each root needs its
credentials as variables, read from the protected files where
they live (all mode 600, none of them committed):

```sh
cd projects/irc
export RAILWAY_TOKEN="$(cat ~/workspace/codex-astra-deploy/railway-token-muse-keycloak-debug.txt)"
export TF_VAR_bundle_token="$(cat ~/workspace/cert-renewal/state/bundle-token.txt)"
export TF_VAR_state_passphrase="$(cat ~/workspace/agent-infra-secrets/state-passphrase.txt)"
```

- `RAILWAY_TOKEN` is the Railway workspace token the provider
  authenticates with.
- `TF_VAR_bundle_token` fills the sensitive `bundle_token`
  variable (the HAProxy services' `TLS_BUNDLE_TOKEN`).
- `TF_VAR_state_passphrase` unlocks the encrypted state. Without
  it, tofu cannot read the state at all — that is the design;
  see [State in git, encrypted](../concepts/state-in-git.md).

## Inspect

```sh
tofu init
tofu plan          # what would change (expect: No changes)
tofu state list    # what this root manages
tofu show          # full state, decrypted in memory only
```

A healthy `projects/irc` plans clean against the live project.
If your plan is not clean and you did not intend a change, stop:
either the live project drifted, or your checkout is behind.
Pull first, then plan again.

## The second root

`examples/current` plans with one Cloudflare credential at a
time, because the two tokens it uses have disjoint scopes (the
Wrangler OAuth login covers Workers/KV/routes; the scoped DNS
token covers DNS). Its README documents the exact arrangement.
Do not apply the Railway services from this root — `projects/irc`
owns them.
