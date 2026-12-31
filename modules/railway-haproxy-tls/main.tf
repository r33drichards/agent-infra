terraform {
  required_version = ">= 1.6"

  required_providers {
    railway = {
      source  = "terraform-community-providers/railway"
      version = "~> 0.6"
    }
  }
}

# One HAProxy TLS terminator per instance, in front of a Railway
# TCP Proxy. The entrypoint in each instance's root directory
# fetches its certificate bundle from the fixed URL, validates it
# fully (SAN hostname, key match, chain, expiry), and — with
# refresh on — re-checks hourly and rotates only to a valid,
# changed bundle. See the module README for why this pattern
# exists.
resource "railway_service" "haproxy" {
  for_each = var.instances

  name               = each.value.service_name
  project_id         = var.project_id
  source_repo        = var.source_repo
  source_repo_branch = var.source_branch
  root_directory     = each.value.root_directory
}

resource "railway_tcp_proxy" "haproxy" {
  for_each = var.instances

  application_port = 8443
  environment_id   = var.environment_id
  service_id       = railway_service.haproxy[each.key].id
}

resource "railway_variable" "pem_url" {
  for_each = var.instances

  name           = "TLS_PEM_URL"
  value          = "${var.bundle_base_url}/${each.value.bundle_key}"
  environment_id = var.environment_id
  service_id     = railway_service.haproxy[each.key].id
}

resource "railway_variable" "refresh" {
  for_each = var.instances

  name           = "TLS_REFRESH_SECONDS"
  value          = tostring(var.refresh_seconds)
  environment_id = var.environment_id
  service_id     = railway_service.haproxy[each.key].id
}

resource "railway_variable" "hostname" {
  for_each = var.instances

  name           = "TLS_EXPECTED_HOSTNAME"
  value          = each.value.hostname
  environment_id = var.environment_id
  service_id     = railway_service.haproxy[each.key].id
}

resource "railway_variable" "bundle_token" {
  for_each = var.instances

  name           = "TLS_BUNDLE_TOKEN"
  value          = var.bundle_token
  environment_id = var.environment_id
  service_id     = railway_service.haproxy[each.key].id
}
