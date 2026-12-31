# Operate certificate delivery

The HAProxy services that front the agent bridges need TLS
certificates, and they get them from a small delivery pipeline:
certbot renews the certificates, publishes each one as a bundle
to a Cloudflare KV namespace, and a Worker serves the bundles at
fixed, token-gated URLs. Each HAProxy re-fetches its bundle
hourly and installs it only after full validation — a bad or
unchanged bundle changes nothing. The tofu side of this (the
Worker, the KV namespace, the HAProxy variables) is the
`cloudflare-cert-delivery` and `railway-haproxy-tls` modules;
the certbot driver itself lives outside this repository, in the
`cert-renewal` workspace, and runs on a monthly schedule.

## Check that delivery is healthy

Ask each endpoint for its bundle, with the token:

```sh
TOKEN="$(cat ~/workspace/cert-renewal/state/bundle-token.txt)"
curl -s -o /dev/null -w '%{http_code}\n' \
  -H "Authorization: Bearer $TOKEN" \
  https://certs.vapid-toast.uk/prod
curl -s -o /dev/null -w '%{http_code}\n' \
  -H "Authorization: Bearer $TOKEN" \
  https://certs.vapid-toast.uk/staging
```

Both should answer `200`; without the token they answer `401`,
which is also a useful check. Then confirm the certificate
actually being served matches the bundle — the HAProxy refresh
is silent when everything is fine:

```sh
echo | openssl s_client -connect codex.vapid-toast.uk:12107 \
  -servername codex.vapid-toast.uk 2>/dev/null \
  | openssl x509 -noout -dates -serial
```

## Know the rhythm

- Bundles are fetched hourly; a renewed certificate appears on
  the services within an hour of publication, with no restart.
- Renewal runs on the 1st and 15th of each month and is silent
  when nothing is due. Certificates are renewed when they are
  inside their last 30 days, so the effective deadlines are the
  expiry dates minus a month.
- A renewal that fails is reported the day it fails, not at
  expiry. If you hear nothing, delivery is working.

## Rotate the bundle token

The token is one value in three places, and all three must
agree:

1. The Worker secret `BUNDLE_TOKEN` (set through the
   `cloudflare-cert-delivery` module's `bundle_token` variable).
2. `TLS_BUNDLE_TOKEN` on both HAProxy services (the
   `railway-haproxy-tls` module's `bundle_token` variable, fed
   by `projects/irc`).
3. The copy the renewal driver reads when it publishes
   (`~/workspace/cert-renewal/state/bundle-token.txt`), and the
   `TF_VAR_BUNDLE_TOKEN` Actions secret, which is the same value
   for CI applies.

Rotate by generating a new token, updating the Actions secret
and the protected file, then applying through CI. The HAProxy
services keep serving with the old token until their variables
update, and the Worker accepts the new one as soon as it
deploys, so order the change so the Worker moves last if you
need zero failed fetches — in practice an hour of failed hourly
fetches is harmless, because the installed certificate stays
valid throughout.
