# D3-03.1 Input variables. Team values come from the Team Access Sheet and the AWS Usage Guidelines.
# Values that differ per engineer or are not for Git (owner, office IP) go in terraform.tfvars,
# which is git-ignored. See terraform.tfvars.example.

# ---- Account and team ----------------------------------------------------------------

variable "region" {
  description = "Team Sirius region. Every other region is denied by the account guardrails."
  type        = string
  default     = "us-east-2"

  validation {
    condition     = var.region == "us-east-2"
    error_message = "Team Sirius (T05) works only in us-east-2 (AWS Usage Guidelines 3.1)."
  }
}

variable "aws_profile" {
  description = "AWS CLI profile on the engineer's workstation (Guidelines 2.2)."
  type        = string
  default     = "nexora"
}

variable "team_name" {
  description = "Team name in lower case, used in resource names (Guidelines 5.1) and the TeamName tag."
  type        = string
  default     = "sirius"
}

variable "team_id" {
  description = "Value of the Team tag. The guardrails reject another team's value (Guidelines 5.2)."
  type        = string
  default     = "t05-sirius"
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
  description = "Team Sirius VPC range (Team Access Sheet, assumption A-05)."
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
  default     = "us-east-2a"

  validation {
    condition     = startswith(var.availability_zone, "us-east-2")
    error_message = "The availability zone must be in us-east-2."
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
