# The Railway project that hosts the IRC stack.
# Adopted from the live project; see README.md for the adoption steps.
resource "railway_project" "irc" {
  name = "irc"

  default_environment = {
    name = "production"
  }
}

import {
  to = railway_project.irc
  id = "37a71c12-bee2-43f7-8fad-3ebeaea66789"
}

locals {
  project_id     = railway_project.irc.id
  environment_id = railway_project.irc.default_environment.id
}
