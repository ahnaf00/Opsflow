# D3-03.1 Names and tags shared by every file (AWS Usage Guidelines 5).

locals {
  # Name tag of ordinary resources: nexora-ahnaf-prod-<resource>, e.g. nexora-ahnaf-prod-vpc
  name_prefix = "nexora-${var.team_name}-${var.environment}"

  # IAM roles, instance profiles, policies, the CI user, S3, alarms, SNS: nexora-ahnaf-<purpose>
  team_prefix = "nexora-${var.team_name}"

  # Applied to everything through the provider's default_tags.
  required_tags = {
    Team        = var.team_id
    Project     = var.project
    Environment = var.environment
    Owner       = var.owner
    ManagedBy   = "terraform"
  }

  # Tag on every IAM role and user. This personal account has no team permissions boundary policy.
  iam_tags                 = { TeamName = var.team_name }
  permissions_boundary_arn = null

  # ECR repositories (handbook Appendix A: opsflow-<team>-<component>). Created in ecr.tf (D3-05.1);
  # the instance role (iam.tf) may pull from these two only.
  ecr_repositories = ["opsflow-${var.team_name}-backend", "opsflow-${var.team_name}-frontend"]

  # CloudWatch log groups the instance may write to (Guidelines 5.1: /nexora/<team>/<source>).
  log_group_prefix = "/nexora/${var.team_name}"
}
