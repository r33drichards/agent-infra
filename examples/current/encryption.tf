# Client-side state encryption (OpenTofu >= 1.7). Same scheme and
# the same passphrase as projects/irc — see that root's
# encryption.tf for the full explanation. The passphrase is never
# committed; on Muse's VM it lives, mode 600, at
# ~/workspace/agent-infra-secrets/state-passphrase.txt and is
# supplied as TF_VAR_state_passphrase.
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
