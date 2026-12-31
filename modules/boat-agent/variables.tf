variable "sandbox_id" {
  type        = string
  description = "Boat sandbox ID the agent runs in (always-on, no TTL in the current deployment)."
}

variable "agent_name" {
  type        = string
  default     = "codex"
  description = "Short name of the agent deployment (used in the manifest output)."
}

variable "model" {
  type        = string
  description = "Model the agent runs (name it exactly; the client version stamp that gates model access is part of the deployment contract in the README)."
}

variable "reasoning" {
  type        = string
  default     = "persistent"
  description = "Reasoning mode carried in the session metadata."
}

variable "bridge_endpoint" {
  type        = string
  description = "Public MCP endpoint of the agent's bridge, reached through the HAProxy TLS path (e.g. https://codex.example.com:12107/mcp)."
}

variable "keycloak_realm" {
  type        = string
  description = "Keycloak realm the bridge checks tokens against."
}

variable "keycloak_client" {
  type        = string
  description = "Keycloak client the agent's pass is minted for. The client secret is never a variable here; it lives in the sandbox's own secret store."
}

variable "systemd_unit" {
  type        = string
  default     = "codex-appserver.service"
  description = "User systemd unit that runs the agent's app server inside the sandbox."
}
