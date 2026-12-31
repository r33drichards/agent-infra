terraform {
  required_version = ">= 1.6"
}

# There is no OpenTofu provider for Boat sandboxes, so this module
# deliberately defines no resources. It is the deployment manifest:
# the variables are the contract, the output is the checklist a
# deployment has to satisfy, and the README describes how each item
# is provided today. Treat a green `tofu plan` here as "the
# manifest is complete", not as proof the sandbox matches — proof
# is an end-to-end message through the real channel.
locals {
  manifest = {
    agent           = var.agent_name
    sandbox_id      = var.sandbox_id
    model           = var.model
    reasoning       = var.reasoning
    bridge_endpoint = var.bridge_endpoint
    keycloak        = "${var.keycloak_realm}/${var.keycloak_client}"
    systemd_unit    = var.systemd_unit
  }
}

output "manifest" {
  value       = local.manifest
  description = "The Boat agent deployment contract. Verify against the live sandbox before trusting it."
}
