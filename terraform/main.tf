# D3-03.1 Read-only lookups. The skeleton creates no resources.
# Resources are added per ticket in their own files:
#   network.tf   D3-03.2  VPC, public subnet, internet gateway, routes
#   security.tf  D3-03.3  security group (approved sources only)
#   iam.tf       D3-03.4  instance role + profile; D3-05 CI user
#   ecr.tf       D3-05.1  ECR repositories + lifecycle policy
#   ec2.tf       D3-04.1  EC2, EBS, Elastic IP, user-data, recovery alarm

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}
