# Services in the `irc` project, production environment.
# Inventoried from the live project on 2026-12-30 and reconciled
# against the first adoption plan the same day: branch names,
# volumes, start commands and similar settings below are the
# values the live services actually carry, so the adoption apply
# changes nothing.

# ---------------------------------------------------------------------
# InspIRCd — the IRC server itself. Private networking only
# (port 6667 inside the project); there is deliberately no public
# TCP proxy for it.
# ---------------------------------------------------------------------
resource "railway_service" "docker" {
  name               = "docker"
  project_id         = local.project_id
  source_repo        = "r33drichards/docker"
  source_repo_branch = "master"

  volume = {
    mount_path = "/inspircd/persistent"
    name       = "inspircd-persistent"
  }
}

import {
  to = railway_service.docker
  id = "b718eff3-a9b8-4870-a1ea-29d8d5363f94"
}

# ---------------------------------------------------------------------
# WeeChat + MCP bridges. Each bridge is its own Railway service
# running its own WeeChat and MCP server in one image, with its own
# InspIRCd connection and its own volume. Both production bridges
# check Keycloak `codex`-realm OIDC tokens.
# ---------------------------------------------------------------------
resource "railway_service" "weechat_mcp_codex" {
  name               = "weechat-mcp-codex"
  project_id         = local.project_id
  source_repo        = "r33drichards/weechat-mcp"
  source_repo_branch = "main"

  volume = {
    mount_path = "/data/weechat"
    name       = "weechat-mcp-codex-data"
  }
}

import {
  to = railway_service.weechat_mcp_codex
  id = "3e31fa87-19fc-43e8-91d4-e22dd6f57088"
}

# Note: in the Railway dashboard this service is named
# "weechat-mcp-Muse", but the provider reads service names back
# lowercased, so the configuration carries the lowercase form to
# keep plans clean. (The resource label also keeps the older
# "claude" spelling; labels are local to this configuration.)
resource "railway_service" "weechat_mcp_claude" {
  name               = "weechat-mcp-muse"
  project_id         = local.project_id
  source_repo        = "r33drichards/weechat-mcp"
  source_repo_branch = "main"

  volume = {
    mount_path = "/data/weechat"
    name       = "weechat-mcp-muse-volume"
  }
}

import {
  to = railway_service.weechat_mcp_claude
  id = "0f6fe7e9-1d2e-4f75-b8d0-db806ab1daed"
}

# Staging / experimental bridges. Both staging bridges track the
# staging-events-robustness branch, like the HAProxy services.
resource "railway_service" "weechat_mcp_staging" {
  name               = "weechat-mcp-staging"
  project_id         = local.project_id
  source_repo        = "r33drichards/weechat-mcp"
  source_repo_branch = "staging-events-robustness"

  volume = {
    mount_path = "/data/weechat"
    name       = "weechat-mcp-staging-volume"
  }
}

import {
  to = railway_service.weechat_mcp_staging
  id = "fe39d8a2-0f00-43d0-b48e-93d5704c7be5"
}

resource "railway_service" "weechat_mcp_staging_speak" {
  name               = "weechat-mcp-staging-speak"
  project_id         = local.project_id
  source_repo        = "r33drichards/weechat-mcp"
  source_repo_branch = "staging-events-robustness"

  volume = {
    mount_path = "/data/weechat"
    name       = "weechat-mcp-staging-speak-volume"
  }
}

import {
  to = railway_service.weechat_mcp_staging_speak
  id = "5b8c8eeb-051e-4ba9-84cf-4db062d0b6d8"
}

resource "railway_service" "weechat_mcp_dip" {
  name                = "weechat-mcp-dip"
  project_id          = local.project_id
  source_repo         = "r33drichards/weechat-mcp"
  source_repo_branch  = "main"
  start_command       = "python /app/container_entrypoint.py"
  restart_policy_type = "ALWAYS"

  volume = {
    mount_path = "/data/weechat"
    name       = "weechat-mcp-dip-data"
  }
}

import {
  to = railway_service.weechat_mcp_dip
  id = "455fd4ad-1392-45ae-995a-df60f271ae44"
}

# ---------------------------------------------------------------------
# Boat MCP host — the API the Boat sandbox agent runtime talks to.
# Runs serverless (sleeps when idle) in the live project.
# ---------------------------------------------------------------------
resource "railway_service" "boat_mcp_host" {
  name               = "boat-mcp-host"
  project_id         = local.project_id
  source_repo        = "r33drichards/boat-mcp-host"
  source_repo_branch = "main"
  serverless         = true
}

import {
  to = railway_service.boat_mcp_host
  id = "d5916c1e-0718-49cc-bcb8-433e1a173466"
}

# ---------------------------------------------------------------------
# HANDS OFF — Robert's pi harness setup. These two services belong
# to the older pi arrangement on his DigitalOcean box and are NOT
# part of the Codex/Muse bridge path. They are defined here only
# so the project is fully described. Do not change, redeploy, or
# repurpose them.
# ---------------------------------------------------------------------
resource "railway_service" "cuse2_weechat_mcp" {
  name          = "cuse2-weechat-mcp"
  project_id    = local.project_id
  source_image  = "ghcr.io/r33drichards/weechat-mcp/managed-js@sha256:53fa2eaa06a3f170000b51fc3da77351aeeecfee215a729683b353d1aa5695d5"
  start_command = "/bin/sh -c 'while [ ! -f /data/weechat/.cuse2-cutover-approved ]; do sleep 2; done; exec /app/.venv/bin/python /app/container_entrypoint.py'"

  volume = {
    mount_path = "/data/weechat"
    name       = "cuse2-weechat-data"
  }
}

import {
  to = railway_service.cuse2_weechat_mcp
  id = "aaf0e038-572f-4524-bbcd-1f145bb6306e"
}

# The live start command of the pi WeeChat service embeds its
# relay password, so it is deliberately NOT written into this
# repository: ignore_changes keeps OpenTofu from ever proposing
# to touch it (or the volume). Manage this service in the Railway
# dashboard, not from here.
resource "railway_service" "weechat" {
  name         = "weechat"
  project_id   = local.project_id
  source_image = "moothecow/weechat:2.0"

  lifecycle {
    ignore_changes = [start_command, volume]
  }
}

import {
  to = railway_service.weechat
  id = "c55544cc-42c9-4c1d-a834-610d7e1f5b89"
}
