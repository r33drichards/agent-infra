# examples/current — the live deployment through the template

This root module instantiates all three template modules with the
values of the deployment that is live as of 2026-12-30: certificate
delivery on `vapid-toast.uk`, the two HAProxy services in the
Railway `irc` project, and the Boat Codex manifest.

## Adoption state (2026-12-30)

- **Cloudflare, partially imported.** The KV namespace
  (`a37a01e1f5b2404c809d556efb61c680`), the `cert-bundle-server`
  Worker, and its route (`cbd4de96471d458487a5682f1de76889`) are in
  this root's (encrypted, committed) state and plan clean, using
  the Wrangler CLI's OAuth login for API access. The three DNS
  records are **not** imported: the Wrangler OAuth grant has no
  DNS permission at all (record reads return an authentication
  error), so the provider cannot read them. They stay managed as
  before until a DNS-scoped credential exists. Their live IDs:
  bundle-host record `e0f527951aea7b2ec59c7919c14f47aa`, zone
  `c99f79e78fc6ec6b5305037010896e27`.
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
# CLOUDFLARE_API_TOKEN: the Wrangler OAuth token works for the
# Workers/KV/route reads (it is what the imports above used). It
# cannot read DNS records — see Adoption state.
tofu init
tofu validate
tofu plan   # expect: KV + route no-op, script bindings diff,
            # DNS records and Railway module as creates
```
