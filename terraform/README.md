# PROD infrastructure (Terraform)

Everything for PROD on AWS is created from this folder. The console is for looking, not for building
(AWS Usage Guidelines 1.4). Team Sirius (T05): region `us-east-2`, VPC `10.15.0.0/16`, tag `Team=t05-sirius`.

| File | Ticket | Contents |
|---|---|---|
| `versions.tf` | D3-03.1 | Terraform >= 1.10, AWS provider `~> 6.74` |
| `backend.tf` | D3-03.1 | S3 state `nexora-sirius-tfstate-0408`, `use_lockfile = true` |
| `providers.tf` | D3-03.1 | Region, CLI profile, `default_tags` |
| `variables.tf`, `locals.tf` | D3-03.1 | Team values, names, tags, permissions boundary |
| `main.tf`, `outputs.tf` | D3-03.1 | Read-only lookups and outputs |
| `network.tf` | D3-03.2 | VPC, public subnet, internet gateway, routes |
| `security.tf` | D3-03.3 | Security group (approved sources only) |
| `iam.tf` | D3-03.4 | Instance role and profile (ECR pull, logs) |
| `ecr.tf` | D3-05.1 | ECR repositories and lifecycle policy |
| `ci-user.tf` | D3-05.2 | IAM user `nexora-sirius-ci` for Jenkins (ECR push only) |
| `ec2.tf` | D3-04.1 | EC2, EBS, Elastic IP, user-data |
| `cloudwatch.tf` | D4-03 | Log group `/nexora/sirius/backend` (3 days), recover and reboot alarms, optional SNS `nexora-sirius-alerts` |

## One-time set-up per engineer

```bash
aws configure --profile nexora            # your own access key; region us-east-2
aws sts get-caller-identity --profile nexora
cd terraform
cp terraform.tfvars.example terraform.tfvars   # set owner and the office /32 (git-ignored)
terraform init
```

The state bucket is created once for the whole team with `bash scripts/aws/bootstrap-tfstate.sh <owner>`.

## Every change

```bash
terraform fmt -recursive && terraform validate
terraform plan -out tfplan        # read it; paste the summary line into the ticket
terraform apply tfplan
```

Rules: one engineer applies at a time (agree in the team chat); never change managed resources in the
console; never commit `*.tfstate`, `terraform.tfvars` or `tfplan`; commit `.terraform.lock.hcl`.

## Jenkins credential for ECR (once, after `ci-user.tf` is applied)

The CI user's access key is created with the CLI so it never enters Terraform state (AWS Usage Guidelines 2.3):

```bash
aws iam create-access-key --user-name nexora-sirius-ci --profile nexora
```

Paste `AccessKeyId` and `SecretAccessKey` straight into Jenkins (Manage Jenkins > Credentials, kind
"AWS Credentials" or two "Secret text" entries, ID `aws-ecr-push`), then close the window. Never save the key in a
file, Git, Redmine, Teams or a screenshot. Record only the user name `nexora-sirius-ci` and the credential ID.
To rotate: create a new key, update Jenkins, then `aws iam delete-access-key --user-name nexora-sirius-ci --access-key-id <old id>`.
