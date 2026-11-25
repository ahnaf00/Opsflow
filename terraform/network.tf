# D3-03.2 Network for the single-node PROD (AWS Usage Guidelines 3.3).
# One VPC with the team range, one public subnet in one explicitly chosen AZ, an internet gateway and a
# route table. No NAT gateway, VPN or load balancer: they are blocked and a single node does not need them.
# Tags come from default_tags in providers.tf; only Name is set here.

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "${local.name_prefix}-vpc" }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name_prefix}-igw" }
}

resource "aws_subnet" "public" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = var.public_subnet_cidr
  availability_zone = var.availability_zone

  # The instance needs internet access while user-data installs K3s at first boot, which can happen before
  # the Elastic IP (D3-04.1) is attached. Once the Elastic IP is attached it replaces this address.
  map_public_ip_on_launch = true

  tags = { Name = "${local.name_prefix}-public-${var.availability_zone}" }

  lifecycle {
    precondition {
      # Subnet is inside the VPC when it is at least as small and its address, cut to the VPC prefix,
      # is the VPC's network address.
      condition = (
        tonumber(split("/", var.public_subnet_cidr)[1]) >= tonumber(split("/", var.vpc_cidr)[1]) &&
        cidrhost("${cidrhost(var.public_subnet_cidr, 0)}/${split("/", var.vpc_cidr)[1]}", 0) == cidrhost(var.vpc_cidr, 0)
      )
      error_message = "public_subnet_cidr must be inside vpc_cidr."
    }
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = { Name = "${local.name_prefix}-public-rt" }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# ---- Objects AWS creates with every VPC -----------------------------------------------------------
# Terraform takes them over so they are tagged (untagged resources are not protected, Guidelines 5.4)
# and locked down. Nothing is attached to them.

# Default security group: no rules at all, so it allows nothing. The instance uses its own group (D3-03.3).
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.main.id

  tags = { Name = "${local.name_prefix}-default-sg-unused" }
}

# Default route table: only the built-in local route. The public subnet uses aws_route_table.public.
resource "aws_default_route_table" "default" {
  default_route_table_id = aws_vpc.main.default_route_table_id

  tags = { Name = "${local.name_prefix}-default-rt-unused" }
}

# Default network ACL: kept open (the AWS default). Filtering is done by the security group, which is
# stateful; an ACL would need extra rules for return traffic.
resource "aws_default_network_acl" "default" {
  default_network_acl_id = aws_vpc.main.default_network_acl_id

  ingress {
    protocol   = -1
    rule_no    = 100
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 0
    to_port    = 0
  }

  egress {
    protocol   = -1
    rule_no    = 100
    action     = "allow"
    cidr_block = "0.0.0.0/0"
    from_port  = 0
    to_port    = 0
  }

  tags = { Name = "${local.name_prefix}-default-nacl" }

  # The subnet joins this ACL automatically; do not fight AWS over the association.
  lifecycle {
    ignore_changes = [subnet_ids]
  }
}
