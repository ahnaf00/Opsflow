# D3-05.1 Amazon ECR: one private repository per OpsFlow image (Handbook 8.2 D3-05, Appendix A; Guidelines 5.1).
#
#   opsflow-sirius-backend   opsflow-sirius-frontend      (names from local.ecr_repositories, shared with iam.tf)
#
# - Immutable tags: a pushed tag (the short commit ID) can never point to a different image, so the image tested
#   in DEV is exactly the image released to PROD (build once, promote everywhere, Handbook 3.4).
# - Basic scan on push (free), on top of the Trivy gate in the pipeline.
# - Lifecycle policy keeps storage, and cost, small (Guidelines 7.5).
# - force_delete lets terraform destroy remove the repositories with their images at clean-up (Guidelines 11.2).
# Who may use them: Jenkins pushes as nexora-sirius-ci (ci-user.tf); the PROD node pulls with its role (iam.tf).

resource "aws_ecr_repository" "app" {
  for_each = toset(local.ecr_repositories)

  name                 = each.key
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = { Name = each.key }
}

resource "aws_ecr_lifecycle_policy" "app" {
  for_each = aws_ecr_repository.app

  repository = each.value.name

  # Rules run in priority order; an image matched by a rule is never expired by a lower-priority rule,
  # so release images (v1.0.x) are protected from rule 3.
  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Remove untagged images (left over from re-pushes) after 1 day"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 1
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep the last 10 release images (tags starting with v, e.g. v1.0.0)"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["v"]
          countType     = "imageCountMoreThan"
          countNumber   = 10
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 3
        description  = "Keep the last 15 commit images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 15
        }
        action = { type = "expire" }
      },
    ]
  })
}
