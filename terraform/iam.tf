# D3-03.4 Least-privilege IAM role and instance profile for the PROD node (AWS Usage Guidelines 2.4, 5.3).
#
# The instance gets its AWS permissions from this role: no access keys are ever stored on the server.
# AWS only allows the role because it is named nexora-sirius-*, carries the team permissions boundary and
# the tag TeamName = sirius. The boundary caps what the role can ever do; the policy below grants only:
#   - ECR: get a login token (cannot be limited to a repository) and pull from the two OpsFlow repositories
#   - CloudWatch Logs: write log streams in /nexora/sirius/* (the log group itself is created by Terraform)
#   - S3 (D5-03, DR-5): write and read MySQL backups under opsflow/ in the backup bucket; no delete
#     (old backups are removed by the bucket's lifecycle rule, so the node cannot wipe them)
# Nothing else: no ECR push (that is the CI user, D3-05), no EC2, IAM or SSM access, no other bucket.

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    sid     = "Ec2AssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "ec2_access" {
  statement {
    sid       = "EcrLoginToken"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid    = "EcrPullOpsFlowImages"
    effect = "Allow"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
    ]
    resources = [
      for repo in local.ecr_repositories :
      "arn:aws:ecr:${var.region}:${data.aws_caller_identity.current.account_id}:repository/${repo}"
    ]
  }

  statement {
    sid    = "CloudWatchLogsWriteTeamGroups"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:DescribeLogStreams",
      "logs:PutLogEvents",
    ]
    resources = [
      "arn:aws:logs:${var.region}:${data.aws_caller_identity.current.account_id}:log-group:${local.log_group_prefix}/*",
      "arn:aws:logs:${var.region}:${data.aws_caller_identity.current.account_id}:log-group:${local.log_group_prefix}/*:log-stream:*",
    ]
  }

  statement {
    sid       = "S3ListMysqlBackups"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = ["arn:aws:s3:::${var.backup_bucket}"]

    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = ["opsflow/*"]
    }
  }

  statement {
    sid       = "S3WriteReadMysqlBackups"
    effect    = "Allow"
    actions   = ["s3:PutObject", "s3:GetObject"]
    resources = ["arn:aws:s3:::${var.backup_bucket}/opsflow/*"]
  }
}

resource "aws_iam_role" "ec2" {
  name                 = "${local.team_prefix}-ec2"
  description          = "OpsFlow PROD node: pull OpsFlow images from ECR, write /nexora/sirius logs"
  assume_role_policy   = data.aws_iam_policy_document.ec2_assume.json
  permissions_boundary = local.permissions_boundary_arn

  tags = merge(local.iam_tags, { Name = "${local.team_prefix}-ec2" })
}

resource "aws_iam_role_policy" "ec2_access" {
  name   = "${local.team_prefix}-ec2-access"
  role   = aws_iam_role.ec2.id
  policy = data.aws_iam_policy_document.ec2_access.json
}

resource "aws_iam_instance_profile" "ec2" {
  name = "${local.team_prefix}-ec2"
  role = aws_iam_role.ec2.name

  tags = merge(local.iam_tags, { Name = "${local.team_prefix}-ec2" })
}
