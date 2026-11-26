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

output "node_instance_id" {
  description = "PROD node instance ID (D3-04.1)."
  value       = aws_instance.node.id
}

output "node_public_ip" {
  description = "Elastic IP of the PROD node: stays the same across stop/start."
  value       = aws_eip.node.public_ip
}

output "node_ami" {
  description = "Ubuntu image the node was built from (record it in DR-1)."
  value       = aws_instance.node.ami
}

output "ssh_command" {
  description = "Log in from the office network with your own key."
  value       = "ssh -i ~/.ssh/nexora-sirius-prod ubuntu@${aws_eip.node.public_ip}"
}

output "app_url" {
  description = "OpsFlow on PROD once deployed (Day 4); reachable from the office IP only."
  value       = "http://${aws_eip.node.public_ip}:${var.app_port}"
}

output "ecr_registry" {
  description = "ECR registry host for docker login / push / pull (D3-05)."
  value       = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.region}.amazonaws.com"
}

output "ecr_repository_urls" {
  description = "Full image names without tag, per repository."
  value       = { for name, repo in aws_ecr_repository.app : name => repo.repository_url }
}

output "ci_user_name" {
  description = "IAM user Jenkins pushes as. Its access key lives only in the Jenkins credential store."
  value       = aws_iam_user.ci.name
}

output "permissions_boundary_arn" {
  description = "Boundary every IAM role and user must carry."
  value       = local.permissions_boundary_arn
}

output "backend_log_group" {
  description = "CloudWatch log group the agent on the node ships the backend log to (D4-03.1)."
  value       = aws_cloudwatch_log_group.backend.name
}

output "alarm_names" {
  description = "CloudWatch alarms on the PROD node (D4-03.2)."
  value       = [aws_cloudwatch_metric_alarm.node_recover.alarm_name, aws_cloudwatch_metric_alarm.node_reboot.alarm_name]
}
