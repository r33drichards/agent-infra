variable "account_id" {
  type        = string
  description = "Cloudflare account ID that owns the Worker and KV namespace."
}

variable "zone_id" {
  type        = string
  description = "Cloudflare zone ID for the DNS zone the bundle host and service names live in."
}

variable "bundle_host_label" {
  type        = string
  default     = "certs"
  description = "First DNS label of the bundle host inside the zone (e.g. \"certs\" for certs.example.com). The Worker route is <label>.<zone>/*."
}

variable "zone_name" {
  type        = string
  description = "Zone apex name, used only to build output URLs (e.g. \"example.com\")."
}

variable "kv_title" {
  type        = string
  default     = "cert-bundles"
  description = "Title of the Workers KV namespace that stores the certificate bundles."
}

variable "worker_name" {
  type        = string
  default     = "cert-bundle-server"
  description = "Name of the Worker that serves the bundles."
}

variable "bundle_token" {
  type        = string
  sensitive   = true
  description = "Read token for the bundle URLs. Set as the Worker's BUNDLE_TOKEN secret and as TLS_BUNDLE_TOKEN on the consuming services. Never commit a value."
}

variable "service_dns" {
  type = map(object({
    target  = string
    proxied = optional(bool, false)
  }))
  default     = {}
  description = "DNS-only CNAMEs for the services behind the bundle host's zone, keyed by first label. Example: { codex = { target = \"junction.proxy.rlwy.net\" } } creates codex.<zone> as a DNS-only CNAME (correct for Railway TCP Proxy endpoints, which must not be Cloudflare-proxied)."
}
