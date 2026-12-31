# agent-infra

This repository is the OpenTofu definition of one running stack:
an IRC network and its agent bridges on Railway, the HAProxy TLS
front that lets a sandboxed agent reach its bridge, the
certificate delivery that keeps that front current, and the
deployment manifest for the Boat Codex agent at the end of the
chain.

Two roots matter day to day:

- `projects/irc` owns the live Railway `irc` project. It is
  applied from CI on every merge to `main`.
- `examples/current` instantiates the shared modules with the
  live values, mostly for the Cloudflare side (the certificate
  bundle Worker, its KV namespace, and the DNS records). It is
  validated in CI but never applied from there; see its README
  for why.

State is encrypted client-side and committed to this repository.
No secret value is ever committed: credentials arrive as
variables at apply time, from protected files locally or from
Actions secrets in CI.

## How the documentation is organized

Following the Diataxis structure (the same layout the mcp-js
documentation uses):

- **Tutorials** teach by doing. Start with
  [your first change through CI](tutorials/first-change.md).
- **How-to guides** solve one task at a time: running tofu
  locally, importing a live resource, operating certificate
  delivery.
- **Concepts** explain how the system works and why it is shaped
  this way — the [architecture](concepts/architecture.md),
  [how Boat Codex bootstraps auth](concepts/boat-codex-auth.md),
  and [why the state lives in git](concepts/state-in-git.md).
- **Reference** lists what exists: the services in
  [projects/irc](reference/projects-irc.md), the
  [modules](reference/modules.md), and the
  [CI workflows and secrets](reference/ci-and-secrets.md).

## The day-to-day flow

Open a pull request to see a plan. Merge to `main` to apply.
The [CI and secrets reference](reference/ci-and-secrets.md) has
the details.
