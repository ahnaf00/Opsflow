# D3-03.3 Security group for the PROD node (Project Handbook 5.3, AWS Usage Guidelines 3.4).
#
# IN  (each only from the approved sources in var.admin_cidrs, the office public IP /32):
#   app_port (30080)     OpsFlow web UI, the frontend NodePort, same as DEV
#   22                   SSH with a key; engineers, and Jenkins deploying to PROD (kubectl runs on the node, DR-3)
#   monitoring_ports     Prometheus in the DEV VM scrapes the node through the office IP (A-09); 9100 = node-exporter
# NO RULE, ever: 6443 (Kubernetes API), 3306 (MySQL), 10250 (kubelet), 2379-2380 (etcd).
#
# OUT: HTTP and HTTPS only. Enough for apt, the K3s installer, image pulls from ECR and other registries, and
#      AWS APIs. DNS to the VPC resolver and the instance metadata service are not filtered by security groups.

locals {
  node_services = concat(
    [
      { name = "app", port = var.app_port, desc = "OpsFlow web UI (frontend NodePort)" },
      { name = "ssh", port = 22, desc = "SSH with key; tunnel to the K8s API for Jenkins (A-08)" },
    ],
    [for p in var.monitoring_ports : { name = "metrics-${p}", port = p, desc = "Prometheus scrape from the DEV VM via the office IP (A-09)" }],
  )

  # One rule per service and approved source, e.g. "app 119.148.18.62/32".
  node_ingress_rules = {
    for r in flatten([
      for svc in local.node_services : [for cidr in var.admin_cidrs : merge(svc, { cidr = cidr })]
    ]) : "${r.name} ${r.cidr}" => r
  }

  node_egress_ports = { http = 80, https = 443 }
}

resource "aws_security_group" "node" {
  name        = "${local.name_prefix}-node-sg"
  description = "OpsFlow PROD node: app, SSH and metrics from approved sources only"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${local.name_prefix}-node-sg" }
}

resource "aws_vpc_security_group_ingress_rule" "node" {
  for_each = local.node_ingress_rules

  security_group_id = aws_security_group.node.id
  description       = each.value.desc
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
  cidr_ipv4         = each.value.cidr

  tags = { Name = "${local.name_prefix}-node-in-${each.value.name}" }
}

resource "aws_vpc_security_group_egress_rule" "node" {
  for_each = local.node_egress_ports

  security_group_id = aws_security_group.node.id
  description       = "Outbound ${upper(each.key)}: packages, K3s installer, image pulls, AWS APIs"
  ip_protocol       = "tcp"
  from_port         = each.value
  to_port           = each.value
  cidr_ipv4         = "0.0.0.0/0"

  tags = { Name = "${local.name_prefix}-node-out-${each.key}" }
}
