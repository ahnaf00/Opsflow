# D3-03.1 Input variables. Team values come from the Team Access Sheet and the AWS Usage Guidelines.
# Values that differ per engineer or are not for Git (owner, office IP) go in terraform.tfvars,
# which is git-ignored. See terraform.tfvars.example.

# ---- Account and team ----------------------------------------------------------------

variable "region" {
  description = "Team Ahnaf region. Every other region is denied by the account guardrails."
  type        = string
  default     = "ap-southeast-2"

  validation {
    condition     = var.region == "ap-southeast-2"
    error_message = "This account only allows ap-southeast-2."
  }
}

variable "aws_profile" {
  description = "AWS CLI profile on the engineer's workstation (Guidelines 2.2)."
  type        = string
  default     = "personal"
}

variable "team_name" {
  description = "Team name in lower case, used in resource names (Guidelines 5.1) and the TeamName tag."
  type        = string
  default     = "ahnaf"
}

variable "team_id" {
  description = "Value of the Team tag. The guardrails reject another team's value (Guidelines 5.2)."
  type        = string
  default     = "ahnaf"
}

variable "project" {
  description = "Value of the Project tag."
  type        = string
  default     = "nexora-opsflow"
}

variable "environment" {
  description = "Value of the Environment tag and part of every Name tag."
  type        = string
  default     = "prod"
}

variable "owner" {
  description = "Value of the Owner tag: the engineer responsible for the resources, e.g. firstname.lastname."
  type        = string

  validation {
    condition     = length(trimspace(var.owner)) > 0
    error_message = "Set owner in terraform.tfvars."
  }
}

# ---- Network (used from D3-03.2 / D3-03.3) ---------------------------------------------

variable "vpc_cidr" {
  description = "Team Ahnaf VPC range (Team Access Sheet, assumption A-05)."
  type        = string
  default     = "10.15.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block."
  }
}

variable "public_subnet_cidr" {
  description = "The single public subnet for the single-node PROD (Guidelines 3.3)."
  type        = string
  default     = "10.15.1.0/24"

  validation {
    condition     = can(cidrhost(var.public_subnet_cidr, 0))
    error_message = "public_subnet_cidr must be a valid IPv4 CIDR block."
  }
}

variable "availability_zone" {
  description = "PROD runs in one AZ, chosen explicitly (Guidelines 3.2). Change it if the instance type is not offered there."
  type        = string
  default     = "ap-southeast-2a"

  validation {
    condition     = startswith(var.availability_zone, "ap-southeast-2")
    error_message = "The availability zone must be in ap-southeast-2."
  }
}

variable "admin_cidrs" {
  description = "Approved sources: the office public IP as a /32 (Guidelines 3.4, assumption A-06). Set in terraform.tfvars."
  type        = list(string)

  validation {
    condition     = length(var.admin_cidrs) > 0 && alltrue([for c in var.admin_cidrs : can(cidrhost(c, 0)) && endswith(c, "/32")])
    error_message = "admin_cidrs must contain at least one single address in /32 form, e.g. 203.0.113.10/32. Never 0.0.0.0/0."
  }
}

# ---- Security group (used from D3-03.3) ------------------------------------------------------

variable "app_port" {
  description = "Port OpsFlow is reached on: the frontend NodePort, the same as DEV (k8s/dev/frontend-nodeport.yaml)."
  type        = number
  default     = 30080

  validation {
    condition     = var.app_port >= 30000 && var.app_port <= 32767
    error_message = "app_port must be a Kubernetes NodePort (30000-32767)."
  }
}

variable "monitoring_ports" {
  description = "Ports Prometheus in the DEV VM scrapes through the office IP (A-09, DR-4). 9100 = node-exporter, 30081 = kube-state-metrics (opsflow-prod only, D5-01.1)."
  type        = list(number)
  default     = [9100, 30081]

  validation {
    # Handbook 5.3: the Kubernetes API, etcd, kubelet and MySQL are never opened.
    condition     = alltrue([for p in var.monitoring_ports : !contains([22, 2379, 2380, 3306, 6443, 10250], p)])
    error_message = "monitoring_ports must not include 6443, 2379, 2380, 3306, 10250 or 22."
  }
}

# ---- PROD node (used from D3-04.1) ------------------------------------------------------------

variable "instance_type" {
  description = "PROD node size. 4 GiB is the practical minimum (Guidelines 4.3). c7i-flex.large (2 vCPU / 4 GiB, amd64) is allowed on the AWS Free plan; t3a.medium is not."
  type        = string
  default     = "c7i-flex.large"

  validation {
    condition     = can(regex("^((t3|t3a)[.](micro|small|medium|large)|(c7i|m7i)-flex[.]large)$", var.instance_type))
    error_message = "Allowed: t3 or t3a in micro, small, medium or large, or c7i-flex.large / m7i-flex.large (amd64 images)."
  }
}

variable "root_volume_size" {
  description = "Root disk in GiB (gp3). Sized from the DEV measurements in DR-1; at most 50 GiB (Guidelines 4.4)."
  type        = number
  default     = 30

  validation {
    condition     = var.root_volume_size >= 20 && var.root_volume_size <= 50
    error_message = "root_volume_size must be between 20 and 50 GiB."
  }
}

variable "k3s_version" {
  description = "Pinned K3s release, the same as DEV (provisioning/k3s.sh, DR-1)."
  type        = string
  default     = "v1.31.4+k3s1"
}

variable "key_pair_owner" {
  description = "Whose public key in ssh-public-keys/ becomes the EC2 key pair. Every key in that folder can log in."
  type        = string
  default     = "ahnaf.anan"
}

# ---- CloudWatch (used from D4-03) -------------------------------------------------------------

variable "log_retention_days" {
  description = "Days CloudWatch keeps the backend log. Guidelines 8.1: 1-3 days."
  type        = number
  default     = 3

  validation {
    condition     = contains([1, 3], var.log_retention_days)
    error_message = "log_retention_days must be 1 or 3 (AWS Usage Guidelines 8.1; 2 is not a CloudWatch value)."
  }
}

variable "alert_email" {
  description = "Optional e-mail for alarm notifications (SNS nexora-ahnaf-alerts). Empty = no topic. Set it in the git-ignored terraform.tfvars."
  type        = string
  default     = ""
}

# ---- MySQL backups (D5-03, DR-5) --------------------------------------------------------------

variable "backup_bucket" {
  description = "S3 bucket for the MySQL backups. Created once by scripts/aws/bootstrap-backup-bucket.sh (not by Terraform), so it survives the timed rebuild."
  type        = string
  default     = "opsflow-ahnaf-backup-1130"
}
