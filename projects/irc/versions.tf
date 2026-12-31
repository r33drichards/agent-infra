terraform {
  required_version = ">= 1.6"

  required_providers {
    railway = {
      source  = "terraform-community-providers/railway"
      version = "~> 0.6"
    }
  }
}

# Authentication comes from the RAILWAY_TOKEN environment variable.
# On Muse's VM the workspace token Robert chose to keep for Railway
# access lives, mode 600, at:
#   ~/workspace/codex-astra-deploy/railway-token-muse-keycloak-debug.txt
# Export it without printing it, e.g.:
#   export RAILWAY_TOKEN="$(cat ~/workspace/codex-astra-deploy/railway-token-muse-keycloak-debug.txt)"
provider "railway" {}
