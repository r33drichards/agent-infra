output "bundle_base_url" {
  value       = "https://${var.bundle_host_label}.${var.zone_name}"
  description = "Base URL of the bundle server; bundles live at <base>/<key>."
}

output "kv_namespace_id" {
  value       = cloudflare_workers_kv_namespace.bundles.id
  description = "ID of the KV namespace storing the bundles (the renewal publisher needs it)."
}

output "worker_name" {
  value = cloudflare_workers_script.bundle_server.script_name
}
