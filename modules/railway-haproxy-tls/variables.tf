variable "project_id" {
  type        = string
  description = "Railway project ID the HAProxy services live in."
}

variable "environment_id" {
  type        = string
  description = "Railway environment ID (the production environment in the current deployment)."
}

variable "source_repo" {
  type        = string
  description = "GitHub repository the HAProxy images build from (the repo that also holds the bridge code, in the current deployment)."
}

variable "source_branch" {
  type        = string
  description = "Branch the HAProxy services deploy from. Warning: in the current deployment both instances redeploy on every push to this branch."
}

variable "bundle_base_url" {
  type        = string
  description = "Base URL of the certificate bundle server, e.g. https://certs.example.com (no trailing slash). Each instance fetches <base>/<key>."
}

variable "bundle_token" {
  type        = string
  sensitive   = true
  description = "Read token for the bundle URLs, set as TLS_BUNDLE_TOKEN on every instance. Never commit a value."
}

variable "refresh_seconds" {
  type        = number
  default     = 3600
  description = "How often each HAProxy re-fetches its bundle. A changed bundle is installed only after full validation; an invalid or unchanged bundle changes nothing."
}

variable "instances" {
  type = map(object({
    service_name   = string
    root_directory = string
    bundle_key     = string
    hostname       = string
  }))
  description = "One entry per HAProxy instance. bundle_key is the key under the bundle base URL; hostname is the certificate name the entrypoint requires in the bundle's SAN."
}
