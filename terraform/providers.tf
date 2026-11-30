# D3-03.1 AWS provider (AWS Usage Guidelines 6.2).
# Credentials come only from each engineer's own CLI profile on their workstation
# (aws configure --profile personal). No keys in this repository.
provider "aws" {
  region  = var.region
  profile = var.aws_profile

  # Every taggable resource gets the required tags, so nothing is created untagged (Guidelines 5.2).
  default_tags {
    tags = local.required_tags
  }
}
