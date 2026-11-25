# D3-05.2 IAM user for Jenkins (AWS Usage Guidelines 2.3, 5.3). Jenkins must never use an engineer's key.
#
# - Named nexora-sirius-ci, with the team permissions boundary and TeamName = sirius, or AWS refuses it.
# - May only log in to ECR, push to and read the two OpsFlow repositories (read is needed to add the
#   release tag v1.0.x to an existing image on promotion, Day 4). Nothing else.
# - Its access key is NOT created here, so it never lands in Terraform state. Create it once with the CLI and
#   paste it only into the Jenkins credential store (terraform/README.md). Record the user name, never the key.

data "aws_iam_policy_document" "ci_ecr_push" {
  statement {
    sid       = "EcrLoginToken"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid    = "EcrPushOpsFlowImages"
    effect = "Allow"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
      "ecr:BatchGetImage",
      "ecr:DescribeImages",
    ]
    resources = [for repo in aws_ecr_repository.app : repo.arn]
  }
}

resource "aws_iam_user" "ci" {
  name                 = "${local.team_prefix}-ci"
  permissions_boundary = local.permissions_boundary_arn

  tags = merge(local.iam_tags, { Name = "${local.team_prefix}-ci" })
}

resource "aws_iam_user_policy" "ci_ecr_push" {
  name   = "${local.team_prefix}-ci-ecr-push"
  user   = aws_iam_user.ci.name
  policy = data.aws_iam_policy_document.ci_ecr_push.json
}
