# AWS cost record: Team Sirius (T05)

Template: AWS Usage Guidelines, Appendix B. Updated every day from Wednesday until clean-up (Guidelines 7.4).
Budget: **$10 for the whole engagement** (Tue 24 Nov 14:00 to clean-up Tue 1 Dec 12:00, Guidelines 7.1).
Region `us-east-2`; every resource carries the tag `Team=t05-sirius`.

**How the figures are made.** Spend to date comes from Billing and Cost Management (Cost Explorer, filter
`Team=t05-sirius`) where data exists; it lags up to 24 hours. Where it does not exist yet, the figure is an
**estimate** from what is running × hourly price, and is marked *(est.)*. Prices are the on-demand prices from
Guidelines 7.2 and the AWS pricing pages for us-east-2.

## Running resources

| Resource | Type / size | Price | Since | Notes |
|---|---|---|---|---|
| EC2 instance `nexora-sirius-prod-node` (`i-0eee45e5c99ae4123`) | t3a.medium, standard credits, basic monitoring | $0.0376 / hour | Thu 26 Nov 10:42 | About $0.90 a day. Stopping it stops this charge |
| EBS volume (root) | gp3, 30 GiB, encrypted | $0.08 per GB-month ($0.0033 / hour) | Thu 26 Nov 10:42 | Charged also while the instance is stopped; deleted with the instance |
| Elastic IP `3.18.216.35` | public IPv4 | $0.005 / hour | Thu 26 Nov 10:42 | Charged also while the instance is stopped |
| ECR `opsflow-sirius-backend`, `opsflow-sirius-frontend` | about 0.20 GB of images | $0.10 per GB-month | Thu 26 Nov | Lifecycle policy keeps only recent images |
| CloudWatch alarms `nexora-sirius-ec2-recover`, `nexora-sirius-ec2-reboot` | 2 standard alarms | $0.10 per alarm-month | Thu 26 Nov | About $0.0003 / hour for both |
| CloudWatch Logs `/nexora/sirius/backend` | 1 log source, 3-day retention | about $0.50 per GB ingested | Thu 26 Nov 14:17 | Backend log only: well under 1 MB a day, so cents |
| S3 `nexora-sirius-tfstate-0408` | Terraform state, a few KB | $0.023 per GB-month | Wed 25 Nov | Not made by Terraform; deleted last at clean-up |
| Free | VPC, subnet, internet gateway, route table, security group, IAM role and CI user, basic EC2 metrics | $0 | | |

**Running total: about $0.046 per hour (about $1.11 per day).** With the instance stopped: about $0.009 per hour
(EBS, Elastic IP, ECR, alarms).

## Daily log

| Date | Spend to date | Forecast to 1 Dec | Changes and actions | By |
|---|---|---|---|---|
| Wed 25 Nov | $0.10 (Cost Explorer: EC2 compute $0.093, EBS/other $0.008, S3 $0.0005, VPC $0.0002, ECR $0.00002) | n/a | PROD built with Terraform (node up about 2.5 h), images pushed to ECR, then everything destroyed with `terraform destroy` the same evening. Only the state bucket was kept. Record not started on Day 3 (D3-04.3); started here on Day 4 from Cost Explorer | Ahnaf Anan |
| Thu 26 Nov | about $0.28 *(est.: $0.10 + 4 h × $0.046, at 14:38)* | about $3.40 with the instance stopped from Fri 17:30 to Mon 07:30; about $5.70 if it runs non-stop | PROD rebuilt 10:42 (same Terraform, new IP 3.18.216.35). App deployed to `opsflow-prod`. D4-03: log group and reboot alarm added (+$0.20 per month), CloudWatch agent on the node (logs only, no paid metrics). Action: stop the instance for the weekend after the freeze (runbook) | Ahnaf Anan |
| Fri 27 Nov | | | | |
| Mon 30 Nov | | | | |
| Tue 1 Dec (final) | | | Total after clean-up; confirm nothing remains (search by the `Team` tag) | |

## How to update a row

```bash
# Spend by day for our tag (Cost Explorer is a global service: query it in us-east-1)
aws ce get-cost-and-usage --profile nexora --region us-east-1 \
  --time-period Start=2026-11-24,End=<tomorrow> --granularity DAILY --metrics UnblendedCost \
  --filter '{"Tags":{"Key":"Team","Values":["t05-sirius"]}}'

# What is running now
aws ec2 describe-instances --profile nexora --filters Name=tag:Team,Values=t05-sirius \
  --query "Reservations[].Instances[].[InstanceId,InstanceType,State.Name,LaunchTime]" --output table
```

Where Cost Explorer has no data for a day yet, add *(est.)* and use hours running × the running total above.
