# State in git, encrypted

OpenTofu needs a state file: the record of which real resources
its configuration manages. This repository keeps that record in
git, next to the configuration — an arrangement that is normally
a bad idea and is safe here only because of three disciplines
that all have to hold at once.

## The encryption

Every root carries an `encryption.tf` that turns on OpenTofu's
client-side state encryption: a key derived from a passphrase
(PBKDF2-HMAC-SHA512, 600,000 iterations) encrypts state and
plans with AES-256-GCM before anything is written to disk. What
git stores is the envelope — ciphertext, salt, and metadata.
Resource IDs, service names, and variable values that appear in
state are inside the envelope, unreadable without the
passphrase.

The passphrase itself is never committed. Locally it lives in a
mode-600 file outside the repository; in CI it is an Actions
secret. Losing it does not lose the infrastructure — the live
resources still exist — but it does lose the map, and the
recovery is to re-import everything (see
[Import a live resource](../how-to/import-a-live-resource.md)).
Keep a copy in a password manager.

## The workflow discipline

Git has no locking, so the repository substitutes process:

- Applies run in CI, serialized by a concurrency group, so two
  workflow applies can never overlap.
- After applying, the workflow commits the new state back to
  `main` itself. State commits are part of the history, marked
  `[skip ci]` so they do not trigger another run.
- The commit step rebases onto the newest `main` before pushing,
  because a run dispatched from an older commit would otherwise
  collide with a state commit that landed while it worked.
- Local applies are the one unserialized path, so they carry a
  rule: never apply locally while a workflow run is in flight.

## Why bother

The alternative — a remote state backend — is one more service
to host, secure, and authenticate to, for a stack whose whole
point is a small number of moving parts. Encrypted state in git
gives the project a complete, reviewable history of what the
infrastructure *was*, not only what the configuration *says*,
and it makes the repository self-contained: clone it, supply the
passphrase and the provider tokens, and you hold the entire
system. The trade is the discipline above. For a stack this
size, it is a good trade; the day applies need to happen from
several places at once, it stops being one.
