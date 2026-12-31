# HAProxy TLS terminators for the Boat Codex event stream.
#
# Why these exist: Codex holds one long-lived MCP event stream to
# its bridge. Railway's HTTPS edge kills any request at 900 seconds,
# so the stream goes through Railway's TCP Proxy instead — which
# has no time cap but does not terminate TLS. These two services
# terminate TLS in front of the proxy. Certificates are fetched at
# boot (and re-fetched hourly) from fixed token-gated bundle URLs;
# see modules/ at the root of this repository and
# ~/workspace/cert-renewal/RUNBOOK.md for the renewal pipeline.
#
# haproxy-staging is the test copy of the production path; only
# Codex's bridge uses this route. Every other MCP consumer makes
# short HTTPS requests through Railway's normal edge.

resource "railway_service" "haproxy_prod" {
  name               = "haproxy-prod"
  project_id         = local.project_id
  source_repo        = "r33drichards/weechat-mcp"
  source_repo_branch = "staging-events-robustness"
  root_directory     = "deploy/haproxy-prod"
}

import {
  to = railway_service.haproxy_prod
  id = "56fdf864-d070-45c1-b926-e5a2481e26c8"
}

resource "railway_service" "haproxy_staging" {
  name               = "haproxy-staging"
  project_id         = local.project_id
  source_repo        = "r33drichards/weechat-mcp"
  source_repo_branch = "staging-events-robustness"
  root_directory     = "deploy/haproxy-staging"
}

import {
  to = railway_service.haproxy_staging
  id = "8e5b8ff9-a8ec-47d7-a325-93064f071656"
}

# TCP proxies: public endpoint -> HAProxy's 8443.
# Live values: prod    junction.proxy.rlwy.net:12107
#              staging viaduct.proxy.rlwy.net:28513
# The proxy port and domain are assigned by Railway and read back
# as attributes. Import IDs are service:environment:proxy
# composites; the variable import format is
# service:environment-NAME:name. Both formats were confirmed
# against the provider during the 2026-12-30 adoption.
resource "railway_tcp_proxy" "haproxy_prod" {
  application_port = 8443
  environment_id   = local.environment_id
  service_id       = railway_service.haproxy_prod.id
}

import {
  to = railway_tcp_proxy.haproxy_prod
  id = "56fdf864-d070-45c1-b926-e5a2481e26c8:c7e27f4f-f5ef-43ca-9735-7949a42aa33a:a39d7577-7eae-498e-a5e4-6d2e199e4dda"
}

resource "railway_tcp_proxy" "haproxy_staging" {
  application_port = 8443
  environment_id   = local.environment_id
  service_id       = railway_service.haproxy_staging.id
}

import {
  to = railway_tcp_proxy.haproxy_staging
  id = "8e5b8ff9-a8ec-47d7-a325-93064f071656:c7e27f4f-f5ef-43ca-9735-7949a42aa33a:00b12472-2601-4d9e-b0bb-da95c9204ff3"
}

# ---------------------------------------------------------------------
# Certificate-delivery variables (set on both services on
# 2026-12-30 when refresh mode went live). TLS_BUNDLE_TOKEN is the
# only secret; its value comes from var.bundle_token and is never
# committed.
# ---------------------------------------------------------------------
resource "railway_variable" "haproxy_prod_pem_url" {
  name           = "TLS_PEM_URL"
  value          = "https://certs.vapid-toast.uk/prod"
  environment_id = local.environment_id
  service_id     = railway_service.haproxy_prod.id
}

resource "railway_variable" "haproxy_prod_refresh" {
  name           = "TLS_REFRESH_SECONDS"
  value          = "3600"
  environment_id = local.environment_id
  service_id     = railway_service.haproxy_prod.id
}

resource "railway_variable" "haproxy_prod_hostname" {
  name           = "TLS_EXPECTED_HOSTNAME"
  value          = "codex.vapid-toast.uk"
  environment_id = local.environment_id
  service_id     = railway_service.haproxy_prod.id
}

resource "railway_variable" "haproxy_prod_bundle_token" {
  name           = "TLS_BUNDLE_TOKEN"
  value          = var.bundle_token
  environment_id = local.environment_id
  service_id     = railway_service.haproxy_prod.id
}

resource "railway_variable" "haproxy_staging_pem_url" {
  name           = "TLS_PEM_URL"
  value          = "https://certs.vapid-toast.uk/staging"
  environment_id = local.environment_id
  service_id     = railway_service.haproxy_staging.id
}

resource "railway_variable" "haproxy_staging_refresh" {
  name           = "TLS_REFRESH_SECONDS"
  value          = "3600"
  environment_id = local.environment_id
  service_id     = railway_service.haproxy_staging.id
}

resource "railway_variable" "haproxy_staging_hostname" {
  name           = "TLS_EXPECTED_HOSTNAME"
  value          = "codex-staging.vapid-toast.uk"
  environment_id = local.environment_id
  service_id     = railway_service.haproxy_staging.id
}

resource "railway_variable" "haproxy_staging_bundle_token" {
  name           = "TLS_BUNDLE_TOKEN"
  value          = var.bundle_token
  environment_id = local.environment_id
  service_id     = railway_service.haproxy_staging.id
}

output "codex_stream_endpoint" {
  value       = "https://${railway_tcp_proxy.haproxy_prod.domain}:${railway_tcp_proxy.haproxy_prod.proxy_port}/mcp"
  description = "Public MCP endpoint of the production event-stream path (hosted name: codex.vapid-toast.uk:12107)."
}

output "codex_stream_endpoint_staging" {
  value       = "https://${railway_tcp_proxy.haproxy_staging.domain}:${railway_tcp_proxy.haproxy_staging.proxy_port}/mcp"
  description = "Staging twin of the event-stream path (hosted name: codex-staging.vapid-toast.uk:28513)."
}
