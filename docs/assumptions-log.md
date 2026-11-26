# Assumptions Log

No clarification is given by the engineering lead. Where the documents are silent, the team decides and records it here.

| ID | Date | Topic | Open point | Team decision | Owner | Status |
|---|---|---|---|---|---|---|
| A-01 | 23 Nov | Kubernetes | Which distribution for DEV and PROD? | K3s in both, same version (see DR-1) | Ahnaf Anan | Draft, final Day 3 |
| A-02 | 23 Nov | DEV VM | VM provider and image | VirtualBox, `bento/ubuntu-22.04`, IP 192.168.56.10 | Ahnaf Anan | Agreed |
| A-03 | 23 Nov | DEV VM | VM size | 4 vCPU / 8 GB. Increase if monitoring runs in the VM (Day 4). Reviewed 26 Nov: with monitoring, app and Jenkins running, 2.2 GiB used and 5.3 GiB available, so 8 GB is kept (DR-4) | Ahnaf Anan | Agreed |
| A-04 | 23 Nov | App code | Where Dockerfiles live without changing app code | `docker/` folder at repo root; `backend/`, `frontend/`, `database/` untouched | Safayet Ullah Neyam | Agreed |
| A-05 | 23 Nov | Network | Team CIDR | VPC 10.15.0.0/16, public subnet 10.15.1.0/24 (Team Access Sheet). Re-confirmed 25 Nov: the CIDR table in the AWS Usage Guidelines (3.3) prints 10.65.0.0/16 for Sirius; the team uses the Team Access Sheet value | Safayet Ullah Neyam | Agreed |
| A-06 | 23 Nov | Network | Approved source ranges | Office public IP `119.148.18.62/32`, found 25 Nov with `curl -s https://checkip.amazonaws.com` (AWS Usage Guidelines 3.4). Terraform variable `admin_cidrs` (in git-ignored `terraform.tfvars`); used for SG rules on the app port, SSH and the monitoring scrape port. If it changes: update the variable and re-apply | Ahnaf Anan | Agreed |
| A-07 | 23 Nov | Pipeline | How Jenkins is triggered without webhooks | SCM polling of `main` and release tags | Safayet Ullah Neyam | Agreed |
| A-08 | 23 Nov | Pipeline | How Jenkins reaches PROD | SSH tunnel to the K8s API on 6443; API never public (DR-3, Day 4) | Safayet Ullah Neyam | Proposed |
| A-09 | 23 Nov | Monitoring | Where Prometheus/Grafana run | In the DEV VM, outside PROD (DR-4). PROD scraped on 9100 and 30080 via the office /32 rule; DEV VM egress confirmed as the office IP on 26 Nov | Sumaiya Morshed | Agreed, see DR-4 |
| A-10 | 23 Nov | Backup | Backup location | Off the instance; exact store decided in DR-5 (Day 5) | Ahnaf Anan | Open |
| A-11 | 23 Nov | Planning | Daily estimate rule | Team estimates add up to 8 h per day, as instructed | Safayet Ullah Neyam | Agreed |
| A-12 | 23 Nov | Team | Sumaiya Morshed absent Day 1 | Day 1 tasks reassigned to Safayet Ullah Neyam and Ahnaf Anan; handover Day 2 | Safayet Ullah Neyam | Agreed |
| A-13 | 23 Nov | Data | Data used | Synthetic sample data only (`database/02_seed.sql`) | Ahnaf Anan | Agreed |
| A-15 | 24 Nov | Images | Dockerfiles used node:22, README requires Node.js 24+ | Changed to node:24-alpine (README is the client's stated requirement; 24 is current LTS). Tests and DEV re-verified | Ahnaf Anan | Agreed |
| A-14 | 25 Nov | AWS | Region, tags and names | `us-east-2`; tags Team=t05-sirius, Project=nexora-opsflow, Environment=prod, Owner, ManagedBy=terraform (+ TeamName=sirius on IAM); names per AWS Usage Guidelines 5.1 | Ahnaf Anan | Agreed |
| A-16 | 25 Nov | AWS | Region, tags and names | `us-east-2`; tags Team=t05-sirius, Project=nexora-opsflow, Environment=prod, Owner, ManagedBy=terraform (+ TeamName=sirius on IAM); names per AWS Usage Guidelines 5.1 | Ahnaf Anan | Agreed |
| A-17 | 25 Nov | Terraform | Where state is kept | S3 bucket `nexora-sirius-tfstate-0408` (versioned, encrypted, public access blocked), `use_lockfile = true`; created once by `scripts/aws/bootstrap-tfstate.sh`; deleted last at clean-up | Ahnaf Anan | Proposed |
| A-18 | 25 Nov | Terraform | Who applies | One engineer applies at a time, announced in the team chat; each engineer uses their own `nexora` CLI profile | Ahnaf Anan | Proposed |
| A-19 | 25 Nov | Network | PROD entry and monitoring ports | App on NodePort 30080, same as DEV (`k8s/dev/frontend-nodeport.yaml`); node-exporter 9100 for Prometheus in the DEV VM (A-09). Both only from the office /32 (A-06); 6443, 3306, 10250 never opened (handbook 5.3) | Ahnaf Anan | Agreed |
| A-20 | 25 Nov | IAM | What the PROD node may do in AWS | Role `nexora-sirius-ec2` with the team permissions boundary: pull from the two OpsFlow ECR repositories and write logs to `/nexora/sirius/*` only. No keys on the instance | Ahnaf Anan | Agreed |
| A-21 | 25 Nov | Access | How engineers reach the PROD node | SSH with keys only (password login off), from the office /32 only. One key per engineer: public keys in `terraform/ssh-public-keys/<name>.pub`, private keys never leave each laptop. Session Manager not used: SSH is needed anyway for the Jenkins tunnel (A-08, DR-3) | Ahnaf Anan | Agreed |
| A-22 | 25 Nov | Compute | PROD node size | `t3a.medium` (2 vCPU, 4 GiB, standard credits), gp3 root 30 GiB encrypted, Ubuntu 22.04 like DEV; to be confirmed with DEV measurements in DR-1 (#656704) | Ahnaf Anan | Proposed |
| A-23 | 26 Nov | CloudWatch | Which log source and how long to keep it | One source: the OpsFlow backend container log in `opsflow-prod`, shipped by the CloudWatch agent (instance role, no keys) to `/nexora/sirius/backend`, kept 3 days (Guidelines 8.1: 1-3 days). Log group owned by Terraform (`terraform/cloudwatch.tf`); no agent metrics, basic EC2 metrics only | Ahnaf Anan | Agreed |
| A-24 | 26 Nov | CloudWatch | Which alarm besides EC2 recovery | `nexora-sirius-ec2-reboot`: reboot when the instance status check fails for 3 minutes. Recovery only covers AWS hardware; this covers the node itself hanging (memory, full disk, kernel). Reboot is safe: the Day 3 reboot test showed K3s and the workloads return without manual steps. About $0.10/month. SNS e-mail optional (`alert_email`) | Ahnaf Anan | Agreed |
