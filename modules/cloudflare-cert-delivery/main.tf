terraform {
  required_version = ">= 1.6"

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }
}

# KV namespace holding one value per environment key
# ("staging" / "prod" in the current deployment). The renewal
# driver replaces a value atomically; consumers poll the fixed URL.
resource "cloudflare_workers_kv_namespace" "bundles" {
  account_id = var.account_id
  title      = var.kv_title
}

# The bundle server Worker. Source in worker.js next to this file
# (byte-identical to the live script as imported on 2026-12-30):
# GET /<key> returns the KV value only when the request carries
# the bundle token as an Authorization Bearer header; anything
# else is 401, unknown keys are 404. (A variant that also accepts
# the token as the final path segment exists in the renewal
# tooling but was never deployed; the live Worker is Bearer-only.)
resource "cloudflare_workers_script" "bundle_server" {
  account_id  = var.account_id
  script_name = var.worker_name

  main_module    = "worker.js"
  content_file   = "${path.module}/worker.js"
  content_sha256 = filesha256("${path.module}/worker.js")
  content_type   = "application/javascript+module"

  bindings = [
    {
      name         = "BUNDLES"
      type         = "kv_namespace"
      namespace_id = cloudflare_workers_kv_namespace.bundles.id
    },
    {
      name = "BUNDLE_TOKEN"
      type = "secret_text"
      text = var.bundle_token
    },
  ]
}

# Bundle host: a proxied placeholder AAAA record plus the Worker
# route. The 100:: address is Cloudflare's standard "worker-only"
# placeholder; all traffic is handled by the route.
resource "cloudflare_dns_record" "bundle_host" {
  zone_id = var.zone_id
  name    = var.bundle_host_label
  type    = "AAAA"
  content = "100::"
  proxied = true
  ttl     = 1
}

resource "cloudflare_workers_route" "bundle_host" {
  zone_id = var.zone_id
  pattern = "${var.bundle_host_label}.${var.zone_name}/*"
  script  = cloudflare_workers_script.bundle_server.script_name
}

# Service names (e.g. the HAProxy endpoints) as DNS-only CNAMEs to
# their TCP proxy domains. DNS-only matters: Cloudflare proxying
# would break the raw TCP proxy path.
resource "cloudflare_dns_record" "service" {
  for_each = var.service_dns

  zone_id = var.zone_id
  name    = each.key
  type    = "CNAME"
  content = each.value.target
  proxied = each.value.proxied
  ttl     = 1
}
