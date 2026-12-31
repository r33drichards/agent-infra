# The irc project (projects/irc)

The `projects/irc` root manages the Railway `irc` project: 22
resources — the project, 11 services, 2 TCP proxies, and 8
HAProxy variables. Its plan against the live project is empty;
anything else is drift or an intended change.

## Services

| Service | Role |
| --- | --- |
| `docker` | InspIRCd, the IRC server. Deploys from the `master` branch. |
| `weechat-mcp-codex` | Codex's bridge: its own WeeChat + MCP server. Deploys from `staging-events-robustness`. |
| `weechat-mcp-Muse` | Muse's bridge, same shape, separate instance. Deploys from `staging-events-robustness`. |
| `weechat-mcp-staging` | The staging bridge used to prove changes before production. |
| `weechat-mcp-staging-speak` | The staging bridge's speaking twin, for tests that must not touch production channels. |
| `weechat-mcp-dip` | A bridge variant with a fixed start command; restart policy `ALWAYS`. |
| `haproxy-prod` | TLS front for the production bridge. TCP proxy `junction.proxy.rlwy.net:12107` → port 8443. |
| `haproxy-staging` | TLS front for the staging bridge. TCP proxy `viaduct.proxy.rlwy.net:28513` → port 8443. |
| `boat-mcp-host` | The Boat MCP host (scale-to-zero, `serverless = true`). |
| `weechat` | The pre-existing personal pi setup. Defined here for completeness; left alone. Its start command and volume are under `ignore_changes` because the live start command embeds a relay password. |
| `cuse2-weechat-mcp` | The pi setup's bridge companion. Likewise left alone. |

(The configuration spells the bridges' names in lowercase —
`weechat-mcp-Muse` appears as `weechat-mcp-Muse` in the
dashboard — because the Railway provider reads names back
lowercased.)

## HAProxy variables

Each HAProxy service carries four variables, set by this root:

| Variable | Meaning |
| --- | --- |
| `TLS_PEM_URL` | The fixed bundle URL for this instance (`https://certs.vapid-toast.uk/prod` or `/staging`). |
| `TLS_BUNDLE_TOKEN` | The read token for the bundle URL. Sensitive; supplied from the `bundle_token` variable, never committed. |
| `TLS_REFRESH_SECONDS` | Bundle re-fetch interval: `3600`. |
| `TLS_EXPECTED_HOSTNAME` | The hostname the fetched bundle's certificate must match (`codex.vapid-toast.uk` or `codex-staging.vapid-toast.uk`). |

## Endpoints that result

- Production bridge, via HAProxy: `https://codex.vapid-toast.uk:12107/mcp`
- Staging bridge, via HAProxy: `https://codex-staging.vapid-toast.uk:28513/mcp`
- Certificate bundles: `https://certs.vapid-toast.uk/prod` and `/staging` (token-gated)
