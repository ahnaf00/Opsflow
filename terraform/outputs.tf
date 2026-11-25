# D3-03.1 Outputs. Nothing secret is output; anything secret added later must be marked sensitive.

output "account_id" {
  description = "AWS account Terraform is working in."
  value       = data.aws_caller_identity.current.account_id
}

output "region" {
  description = "Region Terraform is working in."
  value       = data.aws_region.current.region
}

output "name_prefix" {
  description = "Prefix of every Name tag."
  value       = local.name_prefix
}

output "permissions_boundary_arn" {
  description = "Boundary every IAM role and user must carry."
  value       = local.permissions_boundary_arn
}
