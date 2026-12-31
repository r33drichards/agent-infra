# examples/current — the live deployment through the template

This root module instantiates all three template modules with the
values of the deployment that is live as of 2026-12-30: certificate
delivery on `vapid-toast.uk`, the two HAProxy services in the
Railway `irc` project, and the Boat Codex manifest.

## Adoption state (2026-12-30)

- **Cloudflare, fully imported.** All six resources are in this
  root's (encrypted, committed) state: the KV namespace
  (`a37a01e1f5b2404c809d556efb61c680`), the `cert-bundle-server`
  Worker, its route (`cbd4de96471d458487a5682f1de76889`), and the
  three DNS records (bundle-host `e0f527951aea7b2ec59c7919c14f47aa`,
  `codex` `889515dd6e37de18899a04be51044ecc`, `codex-staging`
  `ec276603b442eff23dc3a5edadfff0f4`; zone
  `c99f79e78fc6ec6b5305037010896e27`). Two credentials were needed,
  because their scopes are disjoint: the Wrangler CLI's OAuth
  login (Workers/KV/routes — no DNS permission at all) for the
  first three, and the scoped API token `agent-infra-dns` (Zone
  DNS Edit + Zone Read on this zone only; on Muse's VM at
  `~/workspace/agent-infra-secrets/cloudflare-dns-token.txt`) for
  the DNS records. A consequence: a single `tofu plan` of this
  root cannot refresh all six at once — the provider takes one
  token, and each available token covers only its half. The state
  itself is complete and correct; treat this root as the
  reference, and expect to plan it one credential at a time.
- **The Worker script has one known perpetual diff.** Cloudflare
  never returns `secret_text` binding values, so every plan wants
  to re-add the `BUNDLE_TOKEN` binding. Do not apply from this
  root to chase it; the binding is present and correct live.
  Separately, `worker.js` in the module is now byte-identical to
  the live script (Bearer-header auth only). A variant that also
  accepts the token as the final path segment exists in the
  renewal tooling but was never deployed.
- **Railway: do not apply from here.** The same services are
  adopted and managed in `projects/irc`; this root's Railway
  module instances exist to show the template wired with real
  values and will always plan as creates.

## Checking it

```sh
export RAILWAY_TOKEN="$(cat ~/workspace/codex-astra-deploy/railway-token-muse-keycloak-debug.txt)"
export TF_VAR_bundle_token="$(cat ~/workspace/cert-renewal/state/bundle-token.txt)"
export TF_VAR_state_passphrase="$(cat ~/workspace/agent-infra-secrets/state-passphrase.txt)"
# CLOUDFLARE_API_TOKEN: either the Wrangler OAuth token (covers
# the Workers/KV/route half) or the agent-infra-dns token at
# ~/workspace/agent-infra-secrets/cloudflare-dns-token.txt
# (covers the DNS half). No single available token covers both —
# see Adoption state.
tofu init
tofu validate
tofu plan   # with the Wrangler token: KV + route no-op, script
            # bindings diff, DNS reads fail; with the DNS token:
            # DNS records no-op, Workers/KV reads fail. Railway
            # module always plans as creates (owned by
            # projects/irc).
```
