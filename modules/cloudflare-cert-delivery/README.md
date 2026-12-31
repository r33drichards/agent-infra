# cloudflare-cert-delivery

Publishes TLS certificate bundles at fixed, token-gated URLs so a
service can fetch its current bundle at boot and on a refresh timer
instead of having a certificate pasted into its configuration.

Pieces:

- A Workers KV namespace with one value per key (the current
  deployment uses the keys `staging` and `prod`; the keys are fixed
  in `worker.js` — edit them there if you need different ones).
- A Worker (`worker.js`) that serves `GET /<key>` only to callers
  presenting the bundle token, either as an `Authorization: Bearer`
  header or as the final path segment (`/<key>/<token>`, for
  consumers whose only configuration channel is a URL). Everything
  else gets 401; unknown keys get 404.
- A proxied placeholder DNS record plus a Worker route for the
  bundle host, and optional DNS-only CNAMEs for the services
  themselves.

The renewal side (certbot + DNS-01 + publish-with-readback) is a
separate driver that runs on the operator's machine; in the current
deployment it is `~/workspace/cert-renewal/` on Muse's VM, with the
runbook there. This module covers only the Cloudflare delivery half.

Note on the current deployment: the live Worker was created by
`setup-delivery.py` in that cert-renewal directory and accepts the
Bearer form; the path-segment form is in `worker.js` here (and in
the script's source) but has not been deployed to the live Worker
yet. Adopting this module with `tofu import` will show that as a
Worker version change — deploying it is what makes the two forms
equivalent live.
