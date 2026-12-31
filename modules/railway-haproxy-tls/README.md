# railway-haproxy-tls

The reusable pattern behind Codex's event-stream path: an HAProxy
service on Railway that terminates TLS in front of Railway's TCP
Proxy, fetching its certificate bundle from a fixed token-gated
URL (see `cloudflare-cert-delivery`) and rotating automatically
when the bundle changes.

Why it exists: Railway's HTTPS edge kills any request after 900
seconds, which breaks long-lived event streams. The TCP Proxy has
no time cap but does not terminate TLS, so something has to — that
something is this HAProxy, with a certificate for a real hostname
pointed at the proxy domain.

The entrypoint contract (implemented by the image in each
instance's root directory, not by this module):

- `TLS_PEM_URL` — where to fetch the base64 bundle (fullchain +
  key). `TLS_BUNDLE_TOKEN` is sent as a Bearer header when set.
- `TLS_REFRESH_SECONDS` — 0 (default) is the historical boot-only
  behaviour. Non-zero turns refresh mode on: re-fetch on the timer,
  install only a changed bundle that passes full validation.
- `TLS_EXPECTED_HOSTNAME` — required in refresh mode; the bundle's
  leaf SAN must contain exactly this name.
- Validation is structural and cryptographic: parse, SAN match,
  key match, chain verification, leaf expiry at least 7 days out.
  A bad bundle is rejected and the running certificate keeps
  serving. The old static hash pin and refresh mode are mutually
  exclusive — do not set `TLS_PEM_B64_SHA256` on a refresh-mode
  instance.
- One environment caveat, learned live: chain verification anchors
  at the configured trust bundle. A staging hierarchy (e.g. Let's
  Encrypt staging) is not in the public roots, so a staging
  instance needs its intermediates added as extra anchors in its
  image (the current staging image does this in its Dockerfile).
  Production chains verify against the public roots alone.
