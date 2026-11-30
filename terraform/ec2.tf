# D3-04.1 The PROD node: one EC2 instance with an encrypted gp3 disk, an Elastic IP and K3s installed at first boot.
# (Handbook 3.3 and 8.2 D3-04, AWS Usage Guidelines 4.3 and 4.4.)
#
# - Ubuntu 22.04 LTS amd64, the same release as the DEV VM (A-02).
# - Permissions come from the instance profile (iam.tf); no AWS keys are put on the node.
# - Firewall: the node security group (security.tf). Login: SSH keys only, one per engineer (ssh-public-keys/).
# - Costs money while it exists (c7i-flex.large about $2.60/day, 30 GB gp3 and the Elastic IP about $0.15/day):
#   apply once, record it in docs/cost-record.md, stop or destroy only through the runbook.

# Latest Ubuntu 22.04 image from Canonical. lifecycle.ignore_changes below keeps a newer image from replacing the node.
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

locals {
  # Every engineer's own public key; the private keys never leave their laptops (Guidelines 9.1).
  ssh_public_keys = {
    for f in fileset("${path.module}/ssh-public-keys", "*.pub") :
    trimsuffix(f, ".pub") => trimspace(file("${path.module}/ssh-public-keys/${f}"))
  }

  node_name = "${local.name_prefix}-node"
}

resource "aws_key_pair" "admin" {
  key_name   = "${local.name_prefix}-key"
  public_key = local.ssh_public_keys[var.key_pair_owner]

  tags = { Name = "${local.name_prefix}-key" }
}

resource "aws_instance" "node" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.node.id]
  iam_instance_profile   = aws_iam_instance_profile.ec2.name
  key_name               = aws_key_pair.admin.key_name
  monitoring             = false # basic metrics only; detailed monitoring costs extra (Guidelines 8.1)

  user_data = templatefile("${path.module}/templates/user-data.sh.tftpl", {
    authorized_keys = join("\n", values(local.ssh_public_keys))
    k3s_version     = var.k3s_version
    node_name       = local.node_name
  })

  # Burstable types only. Standard credits: unlimited mode can add charges (Guidelines 4.3).
  dynamic "credit_specification" {
    for_each = startswith(var.instance_type, "t") ? [1] : []
    content {
      cpu_credits = "standard"
    }
  }

  # IMDSv2 only; hop limit 1 so pods cannot borrow the node's IAM role.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_size
    encrypted             = true
    delete_on_termination = true # terraform destroy leaves no orphan volume (Guidelines 4.4)

    tags = merge(local.required_tags, { Name = "${local.node_name}-root" })
  }

  tags = { Name = local.node_name }

  # The first-boot script downloads K3s, so the way out to the internet and the role must exist first.
  depends_on = [
    aws_route_table_association.public,
    aws_vpc_security_group_egress_rule.node,
    aws_iam_role_policy.ec2_access,
  ]

  lifecycle {
    # A newer Ubuntu image or an edited first-boot script must not silently replace or restart PROD.
    # To roll either out, replace the node on purpose: terraform apply -replace=aws_instance.node
    ignore_changes = [ami, user_data]

    precondition {
      condition     = contains(keys(local.ssh_public_keys), var.key_pair_owner)
      error_message = "key_pair_owner must match a file ssh-public-keys/<owner>.pub."
    }
  }
}

# Fixed public address: stays the same across stop/start, so Jenkins, monitoring and SSH keep working (Guidelines 4.4).
resource "aws_eip" "node" {
  domain   = "vpc"
  instance = aws_instance.node.id

  tags = { Name = "${local.name_prefix}-eip" }

  depends_on = [aws_internet_gateway.main]
}

# The EC2 automatic-recovery alarm moved to cloudwatch.tf (D4-03), with the other CloudWatch resources.
