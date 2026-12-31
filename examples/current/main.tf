# The current deployment, expressed through the template modules:
# the certificate delivery for vapid-toast.uk, the two HAProxy TLS
# terminators in the Railway `irc` project, and the Boat Codex
# manifest. Values inventoried 2026-12-30.
#
# This example describes what is live. The resources were created
# by other means (the Railway dashboard/API and setup-delivery.py),
# so adopting it means `tofu import` first and a careful plan
# review — see README.md in this directory.

terraform {
  required_version = ">= 1.6"

  required_providers {
    railway = {
      source  = "terraform-community-providers/railway"
      version = "~> 0.6"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }
}

provider "railway" {}    # RAILWAY_TOKEN from the environment
provider "cloudflare" {} # CLOUDFLARE_API_TOKEN from the environment

variable "bundle_token" {
  type        = string
  sensitive   = true
  description = "Certificate bundle read token. On Muse's VM: ~/workspace/cert-renewal/state/bundle-token.txt (mode 600). Never commit a value."
}

module "cert_delivery" {
  source = "../../modules/cloudflare-cert-delivery"

  account_id        = "e48d0afad3c5575cc7f0cc8031564027"
  zone_id           = "c99f79e78fc6ec6b5305037010896e27"
  zone_name         = "vapid-toast.uk"
  bundle_host_label = "certs"
  kv_title          = "cert-bundles"
  worker_name       = "cert-bundle-server"
  bundle_token      = var.bundle_token

  service_dns = {
    codex         = { target = "junction.proxy.rlwy.net" }
    codex-staging = { target = "viaduct.proxy.rlwy.net" }
  }
}

module "haproxy_tls" {
  source = "../../modules/railway-haproxy-tls"

  project_id      = "37a71c12-bee2-43f7-8fad-3ebeaea66789"
  environment_id  = "c7e27f4f-f5ef-43ca-9735-7949a42aa33a"
  source_repo     = "r33drichards/weechat-mcp"
  source_branch   = "staging-events-robustness"
  bundle_base_url = module.cert_delivery.bundle_base_url
  bundle_token    = var.bundle_token
  refresh_seconds = 3600

  instances = {
    prod = {
      service_name   = "haproxy-prod"
      root_directory = "deploy/haproxy-prod"
      bundle_key     = "prod"
      hostname       = "codex.vapid-toast.uk"
    }
    staging = {
      service_name   = "haproxy-staging"
      root_directory = "deploy/haproxy-staging"
      bundle_key     = "staging"
      hostname       = "codex-staging.vapid-toast.uk"
    }
  }
}

module "boat_codex" {
  source = "../../modules/boat-agent"

  sandbox_id      = "bx_sk66dj9q"
  agent_name      = "boat-codex"
  model           = "gpt-6.3-astra"
  reasoning       = "persistent"
  bridge_endpoint = "https://codex.vapid-toast.uk:12107/mcp"
  keycloak_realm  = "codex"
  keycloak_client = "mcp-js-service"
  systemd_unit    = "codex-appserver.service"
}
