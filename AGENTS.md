# Working in agent-infra

This file is the starting point for an agent (or a person)
arriving at this repository with no context. It tells you what
the repository is, how a change goes from an idea to live
infrastructure, and which mistakes not to make. The full
documentation is published at
https://r33drichards.github.io/agent-infra/ and lives in
`site-docs/`; read the Concepts pages there before your first
real change.

## What this is

OpenTofu definitions for one running stack: an InspIRCd IRC
server and per-agent WeeChat/MCP bridges on Railway, the
HAProxy TLS front that lets a sandboxed agent hold a long-lived
event stream, the certificate delivery that keeps that front
current, and the runtime files of the Boat Codex agent.

- `projects/irc` — the root that owns the live Railway `irc`
  project (11 services, 2 TCP proxies, 8 variables). Applied by
  CI on every merge to `main`.
- `examples/current` — the same stack expressed through the
  shared modules, holding the Cloudflare side (bundle Worker,
  KV namespace, DNS records). Validated in CI, **never applied
  for Railway services** — `projects/irc` owns those; applying
  them from both roots would fight over the same resources.
- `modules/` — `cloudflare-cert-delivery`, `railway-haproxy-tls`,
  and `boat-agent` (a manifest module: no Boat provider exists,
  so it records the agent's deployment contract; the agent's
  actual runtime files live in `modules/boat-agent/files/`).
- `site-docs/` — the documentation site (MkDocs, Diataxis).

## The rules that outrank everything else

1. **No secret is ever committed.** State files are safe to
   commit only because every root encrypts them client-side
   (see `encryption.tf`). Secret *values* — tokens, passphrases,
   client secrets, the relay password in the pi service's live
   start command — never enter this repository, a commit
   message, or a log. If a change seems to need one, it needs a
   variable and a protected file instead.
2. **The pi services are hands-off.** `weechat` and
   `cuse2-weechat-mcp` are a pre-existing personal setup defined
   here for completeness. Do not change them; the `weechat`
   service's `ignore_changes` on its start command exists
   because that command embeds a password.
3. **Retired mechanisms stay retired.** No token-refresh timers,
   no polling wake services, no subscription watchdogs for the
   Boat agent. They were replaced by in-process token minting
   and native event subscriptions, on purpose. See
   `modules/boat-agent/files/README.md`.
4. **Verification is end-to-end or it is not verification.** A
   clean plan, a green workflow, and a healthy service are
   supporting evidence. Proof is the thing itself working: a
   message in `#codex` answered by the agent, a certificate
   served with the right dates, a plan that comes back empty
   after an apply.

## Making a change, end to end

Infrastructure changes go through CI; that is the whole path:

1. Branch from `main`.
2. Make the edit. Run `tofu fmt -recursive` (or use
   `nix develop`, which provides the pinned tools).
3. Open a pull request. The `tofu` workflow validates every
   root and module and writes the `projects/irc` plan into the
   run summary. **Read the plan.** If it is not what you
   intended, fix the branch — do not merge and see.
4. Merge. The workflow applies `projects/irc` and commits the
   resulting encrypted state back to `main` (watch for the
   `tofu apply: update encrypted state [skip ci]` commit).
5. Confirm the loop closed: a follow-up plan — yours locally,
   or the next run's — reports "No changes."

Merging to `main` *is* applying to production. There is no
staging apply for this root; the staging *services* exist, the
staging *workflow* does not. Treat a merge with the care that
implies, and let the repository owner do the merging unless
they have told you otherwise.

### Running tofu locally

For inspection, imports, and debugging — not as a substitute
for the CI path, and **never while a workflow apply is in
flight** (git is the state store; applies must not overlap).
Credentials come from protected files on the operator's
machine, mode 600, never printed:

```sh
cd projects/irc
export RAILWAY_TOKEN="$(cat ~/workspace/codex-astra-deploy/railway-token-muse-keycloak-debug.txt)"
export TF_VAR_bundle_token="$(cat ~/workspace/cert-renewal/state/bundle-token.txt)"
export TF_VAR_state_passphrase="$(cat ~/workspace/agent-infra-secrets/state-passphrase.txt)"
tofu init && tofu plan
```

The passphrase has no copy in this repository; losing it means
re-importing every resource. `examples/current` additionally
uses the Cloudflare credentials (a Wrangler OAuth login for
Workers/KV/routes and a scoped DNS token for DNS — one at a
time; its README explains). Known non-issue: that root's Worker
always shows a bindings diff because secret values are never
read back. Do not apply to chase it.

### Changing the Boat agent

The agent's runtime (driver, header helper, run wrapper,
systemd unit, app-server config) is versioned in
`modules/boat-agent/files/` with a README mapping each file to
its live path in the sandbox and the deploy procedure. Edit
there, merge, copy into the sandbox, restart
`codex-appserver.service` (except the header helper, which
takes effect on the next mint), and verify in `#codex`. The
auth design is documented in `site-docs/concepts/boat-codex-auth.md`;
how to stand up a *new* agent is in
`site-docs/how-to/add-a-codex-agent.md`.

### Changing the documentation

Docs are Diataxis: a new page belongs to exactly one quadrant
(tutorials / how-to / concepts / reference), gets an entry in
the `mkdocs.yml` nav and in its quadrant's `overview.md`, and
must pass `mkdocs build --strict` locally
(`pip install mkdocs==1.6.1`). Merging deploys the site to
GitHub Pages via the Deploy Docs workflow. Write plainly, in
full sentences, with the consequence before the mechanism —
the existing pages are the style guide.

### Certificates

Renewal runs outside this repository: a certbot driver on the
operator's machine (workspace `~/workspace/cert-renewal`, with
the runbook) publishes bundles that this repository's Worker
serves and the HAProxy services fetch hourly. The monthly
check runs on the 1st and 15th. Operating procedures are in
`site-docs/how-to/operate-certificate-delivery.md`.
