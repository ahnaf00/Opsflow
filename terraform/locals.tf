# D3-03.1 Names and tags shared by every file (AWS Usage Guidelines 5).

locals {
  # Name tag of ordinary resources: nexora-sirius-prod-<resource>, e.g. nexora-sirius-prod-vpc
  name_prefix = "nexora-${var.team_name}-${var.environment}"

  # IAM roles, instance profiles, policies, the CI user, S3, alarms, SNS: nexora-sirius-<purpose>
  team_prefix = "nexora-${var.team_name}"

  # Applied to everything through the provider's default_tags.
  required_tags = {
    Team        = var.team_id
    Project     = var.project
    Environment = var.environment
    Owner       = var.owner
    ManagedBy   = "terraform"
  }

  # IAM roles and users are only allowed with this tag and the permissions boundary (Guidelines 5.3).
  # Used from D3-03.4 (instance role) and D3-05 (CI user).
  iam_tags                 = { TeamName = var.team_name }
  permissions_boundary_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/BJIT-ACADEMY-YSD6-DEVOPS-CLOUD-TEAM-BOUNDARY"
}
