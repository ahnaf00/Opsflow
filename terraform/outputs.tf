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

output "vpc_id" {
  description = "Team Sirius PROD VPC (D3-03.2)."
  value       = aws_vpc.main.id
}

output "public_subnet_id" {
  description = "The public subnet the PROD instance runs in."
  value       = aws_subnet.public.id
}

output "availability_zone" {
  description = "The single AZ PROD runs in (record it in the architecture diagram)."
  value       = aws_subnet.public.availability_zone
}

output "node_security_group_id" {
  description = "Security group of the PROD node (D3-03.3)."
  value       = aws_security_group.node.id
}

output "node_ingress_rules" {
  description = "What the PROD node accepts, and from where."
  value       = sort([for k, r in local.node_ingress_rules : "tcp/${r.port} from ${r.cidr} (${r.name})"])
}

output "ec2_role_arn" {
  description = "IAM role the PROD node runs with (D3-03.4)."
  value       = aws_iam_role.ec2.arn
}

output "ec2_instance_profile_name" {
  description = "Instance profile attached to the PROD node in ec2.tf (D3-04.1)."
  value       = aws_iam_instance_profile.ec2.name
}

output "permissions_boundary_arn" {
  description = "Boundary every IAM role and user must carry."
  value       = local.permissions_boundary_arn
}
