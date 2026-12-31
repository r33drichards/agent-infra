# Client-side state encryption (OpenTofu >= 1.7).
#
# The state file for this root is committed to the repository, so
# it is encrypted before it is written to disk: what git holds is
# an AES-256-GCM envelope keyed from a passphrase (PBKDF2-HMAC-
# SHA512, 600k iterations). The passphrase itself is never
# committed. On Muse's VM it lives, mode 600, at:
#   ~/workspace/agent-infra-secrets/state-passphrase.txt
# Robert keeps his own copy in his password manager. Supply it at
# run time:
#   export TF_VAR_state_passphrase="$(cat ~/workspace/agent-infra-secrets/state-passphrase.txt)"
#
# Losing the passphrase means losing the state (the live IDs would
# have to be re-imported from scratch), so keep a second copy.
# Rotating it later: add the new key provider, keep this one as
# the fallback chain entry, and run one apply — see the OpenTofu
# encryption documentation.
variable "state_passphrase" {
  type        = string
  sensitive   = true
  description = "Passphrase for client-side state encryption. Never commit a value; supply via TF_VAR_state_passphrase."
}

terraform {
  encryption {
    key_provider "pbkdf2" "state" {
      passphrase    = var.state_passphrase
      key_length    = 32
      iterations    = 600000
      salt_length   = 32
      hash_function = "sha512"
    }

    method "aes_gcm" "state" {
      keys = key_provider.pbkdf2.state
    }

    state {
      method = method.aes_gcm.state
    }

    plan {
      method = method.aes_gcm.state
    }
  }
}
