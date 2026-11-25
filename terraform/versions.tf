# D3-03.1 Terraform and provider versions.
# Terraform 1.10+ is needed for native S3 state locking (use_lockfile), AWS Usage Guidelines 6.1.
# The exact provider build is pinned by .terraform.lock.hcl, which is committed (Guidelines 6.2).
terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.74"
    }
  }
}
