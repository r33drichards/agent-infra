# Concepts

Concepts explain how the system works and why it is built the
way it is. Nothing here is a procedure; for procedures see the
[how-to guides](../how-to/overview.md).

- [Architecture](architecture.md) — the pieces of the stack and
  how a message travels through them.
- [How Boat Codex bootstraps auth](boat-codex-auth.md) — the two
  credentials the agent runs on, where each one comes from, and
  why startup involves no login at all.
- [State in git, encrypted](state-in-git.md) — why the OpenTofu
  state is committed to this repository, and the encryption and
  workflow discipline that makes that safe.
