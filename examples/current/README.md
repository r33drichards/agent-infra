# examples/current — the live deployment through the template

This root module instantiates all three template modules with the
values of the deployment that is live as of 2026-12-30: certificate
delivery on `vapid-toast.uk`, the two HAProxy services in the
Railway `irc` project, and the Boat Codex manifest.

It is documentation that compiles, not yet the source of truth for
applying changes:

- The Railway side of the same stack is defined for adoption in
  `projects/irc` in this repository; do not apply the same services
  from both roots.
- The Cloudflare pieces were created by `setup-delivery.py` (in
  `~/workspace/cert-renewal/` on Muse's VM). Their live IDs, for
  import: KV namespace `a37a01e1f5b2404c809d556efb61c680`, zone
  `c99f79e78fc6ec6b5305037010896e27`, Worker route
  `cbd4de96471d458487a5682f1de76889`, bundle-host DNS record
  `e0f527951aea7b2ec59c7919c14f47aa`.
- One known difference an import will surface: `worker.js` in this
  template also accepts the bundle token as the final path segment;
  the live Worker currently accepts the Bearer header only. That
  change is staged in the source and deploys whenever this module
  is adopted or the setup script is re-run with it.

To check the example compiles and plans against reality:

```sh
export RAILWAY_TOKEN="$(cat ~/workspace/codex-astra-deploy/railway-token-muse-keycloak-debug.txt)"
export TF_VAR_bundle_token="$(cat ~/workspace/cert-renewal/state/bundle-token.txt)"
# CLOUDFLARE_API_TOKEN must be a scoped token; the Cloudflare
# connector sign-in is a separate path and is not used here.
tofu init
tofu validate
```
