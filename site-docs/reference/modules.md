# Modules

Three shared modules live under `modules/`. `examples/current`
instantiates all of them with the live values; `projects/irc`
predates the modules and defines its services directly.

## cloudflare-cert-delivery

The serving side of certificate delivery: a Workers KV
namespace, the `cert-bundle-server` Worker, its route, and the
DNS records for the bundle host and the service names.

Key inputs:

| Input | Notes |
| --- | --- |
| `account_id`, `zone_id`, `zone_name` | The Cloudflare account and zone. |
| `bundle_host_label` | First label of the bundle host; default `certs`. |
| `kv_title` | KV namespace title; default `cert-bundles`. |
| `worker_name` | Default `cert-bundle-server`. |
| `bundle_token` | Sensitive. Becomes the Worker's `BUNDLE_TOKEN` secret; the same value is `TLS_BUNDLE_TOKEN` on the consumers. |
| `service_dns` | The service names (codex, codex-staging) to create records for. |

## railway-haproxy-tls

One HAProxy TLS front per entry in `instances`, each wired to
fetch its certificate bundle from the delivery module's URLs.

Key inputs:

| Input | Notes |
| --- | --- |
| `project_id`, `environment_id` | Where the services live. |
| `source_repo`, `source_branch` | What the services build from. Both instances redeploy on every push to the branch. |
| `bundle_base_url` | e.g. `https://certs.vapid-toast.uk`; each instance fetches `<base>/<key>`. |
| `bundle_token` | Sensitive; set as `TLS_BUNDLE_TOKEN` on every instance. |
| `refresh_seconds` | Bundle re-fetch interval; default `3600`. |
| `instances` | Map of per-instance settings: service name, bundle key, expected hostname, proxy port. |

## boat-agent

A manifest, not a deployment: there is no OpenTofu provider for
Boat sandboxes, so this module defines no resources. Its
variables are the deployment contract for the Boat Codex agent
and its single output, `manifest`, is the checklist a live
deployment must satisfy — sandbox ID, model, reasoning mode,
bridge endpoint, Keycloak realm and client, systemd unit. A
green plan here means the manifest is complete, not that the
sandbox matches; proof is an end-to-end message through the
real channel. The contract it records is explained in
[How Boat Codex bootstraps auth](../concepts/boat-codex-auth.md).
The agent's runtime files themselves are versioned alongside
the module, in `modules/boat-agent/files/` — the driver, the
header helper, the run wrapper, the systemd unit, and the
app-server config, byte-identical to the live sandbox copies.
