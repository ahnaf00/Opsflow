# D5-04.2 Rebuild drill: a second, short-lived node built exactly like PROD (ec2.tf), to time a rebuild
# from Terraform + runbook + the newest S3 backup without touching PROD. Off by default (count = 0).
# Used only by scripts/resilience/rebuild-drill.sh, which creates it with -var drill_node=true and
# destroys it again at the end (AWS Usage Guidelines: a second instance only briefly).
#
# Same image, size, disk, subnet, security group, instance role and first-boot script as the PROD node.
# Differences: no Elastic IP (it uses the subnet's public IP), no CloudWatch alarms, Name ...-drill.

variable "drill_node" {
  description = "true only while the rebuild drill runs (scripts/resilience/rebuild-drill.sh)."
  type        = bool
  default     = false
}

resource "aws_instance" "drill" {
  count = var.drill_node ? 1 : 0

  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.node.id]
  iam_instance_profile   = aws_iam_instance_profile.ec2.name
  key_name               = aws_key_pair.admin.key_name
  monitoring             = false

  user_data = templatefile("${path.module}/templates/user-data.sh.tftpl", {
    authorized_keys = join("\n", values(local.ssh_public_keys))
    k3s_version     = var.k3s_version
    node_name       = "${local.name_prefix}-drill"
  })

  dynamic "credit_specification" {
    for_each = startswith(var.instance_type, "t") ? [1] : []
    content {
      cpu_credits = "standard"
    }
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_size
    encrypted             = true
    delete_on_termination = true

    tags = merge(local.required_tags, { Name = "${local.name_prefix}-drill-root" })
  }

  tags = { Name = "${local.name_prefix}-drill", Purpose = "rebuild-drill" }

  # The first-boot script downloads K3s, so the way out to the internet and the role must exist first.
  depends_on = [
    aws_route_table_association.public,
    aws_vpc_security_group_egress_rule.node,
    aws_iam_role_policy.ec2_access,
  ]
}

output "drill_public_ip" {
  description = "Public IP of the rebuild-drill node while it exists (D5-04.2)."
  value       = try(aws_instance.drill[0].public_ip, "")
}
