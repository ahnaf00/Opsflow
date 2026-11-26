# WBS: Nexora OpsFlow v1.0

**Team:** Safayet Ullah Neyam, Sumaiya Morshed, Ahnaf Anan  
**Period:** Mon 23 to Fri 27 Nov 2026 (freeze Fri 16:30), PRR Mon 30 Nov  
**Structure:** Epic = day (version D1 to D5) > Story = handbook work item > Task (max half day). Every item is one Redmine ticket.

## 1. Work breakdown

Format: `ID  Item  [Owner, hours]`. Story and Epic hours are the sum of their Tasks.

```
0  Nexora OpsFlow v1.0 go-live

1  Day 1 · Mobilise, Plan & Design  [All, 8h]
   1.1  D1-01 Repository & access  [Safayet Ullah Neyam, 1h]
         D1-01.1   Import repo (not fork)  [Safayet Ullah Neyam, 0.25h]
         D1-01.2   Upstream + collaborators  [Safayet Ullah Neyam, 0.25h]
         D1-01.3   docs/, .gitignore, PR template, rules  [Safayet Ullah Neyam, 0.5h]
   1.2  D1-02 Understand the engagement  [Safayet Ullah Neyam, 1.75h]
         D1-02.1   Study handbook §1-5  [Safayet Ullah Neyam, 0.5h]
         D1-02.2   Study README, run backend tests  [Ahnaf Anan, 0.5h]
         D1-02.3   Study Redmine guide, handbook §6-12  [Safayet Ullah Neyam, 0.5h]
         D1-02.4   Assumptions log  [Safayet Ullah Neyam, 0.25h]
   1.3  D1-03 WBS & Redmine plan  [Ahnaf Anan, 1.25h]
         D1-03.1   WBS in docs/  [Ahnaf Anan, 0.5h]
         D1-03.2   Redmine import + plan check  [Ahnaf Anan, 0.5h]
         D1-03.3   Redmine wiki pages  [Ahnaf Anan, 0.25h]
   1.4  D1-04 Architecture design & DR-1  [Ahnaf Anan, 2h]
         D1-04.1   Architecture diagram v1  [Safayet Ullah Neyam, 1.25h]
         D1-04.2   DR-1 draft  [Ahnaf Anan, 0.5h]
         D1-04.3   Review diagram v1 + DR-1  [Ahnaf Anan, 0.25h]
   1.5  D1-05 DEV VM foundation  [Ahnaf Anan, 2h]
         D1-05.1   Vagrantfile  [Ahnaf Anan, 0.5h]
         D1-05.2   Provisioning (K3s)  [Ahnaf Anan, 1h]
         D1-05.3   Rebuild test  [Ahnaf Anan, 0.25h]
         D1-05.4   Review VM PR  [Safayet Ullah Neyam, 0.25h]

2  Day 2 · Containers, DEV Kubernetes & Jenkins  [All, 8h]
   2.1  D2-01 Frontend & backend containerisation  [Ahnaf Anan, 2.25h]
         D2-01.1   Backend Dockerfile  [Ahnaf Anan, 1h]
         D2-01.2   Frontend Dockerfile  [Sumaiya Morshed, 1h]
         D2-01.3   Build, tag, record images  [Sumaiya Morshed, 0.25h]
   2.2  D2-02 Kubernetes deployment in DEV  [Ahnaf Anan, 2.25h]
         D2-02.1   Namespace, ConfigMaps, Secrets  [Safayet Ullah Neyam, 0.5h]
         D2-02.2   Deployments, Services, probes  [Ahnaf Anan, 1h]
         D2-02.3   Expose to host browser  [Sumaiya Morshed, 0.5h]
         D2-02.4   DR-1 resource update  [Ahnaf Anan, 0.25h]
   2.3  D2-03 MySQL integration & persistence  [Ahnaf Anan, 1.5h]
         D2-03.1   MySQL StatefulSet + PVC  [Sumaiya Morshed, 0.75h]
         D2-03.2   DB init + backend connection  [Ahnaf Anan, 0.5h]
         D2-03.3   Persistence test  [Sumaiya Morshed, 0.25h]
   2.4  D2-04 Jenkins & first pipeline  [Safayet Ullah Neyam, 2h]
         D2-04.1   Read AWS guidelines  [Safayet Ullah Neyam, 0.25h]
         D2-04.2   Jenkins as code  [Safayet Ullah Neyam, 0.75h]
         D2-04.3   GitHub credential + polling  [Safayet Ullah Neyam, 0.25h]
         D2-04.4   Jenkinsfile: test + build  [Safayet Ullah Neyam, 0.75h]

3  Day 3 · Secure Pipeline & AWS Platform  [All, 8h]
   3.1  D3-01 Image versioning & Trivy gate  [Safayet Ullah Neyam, 1.75h]
         D3-01.1   Image tagging  [Sumaiya Morshed, 0.5h]
         D3-01.2   Trivy gate  [Safayet Ullah Neyam, 0.75h]
         D3-01.3   DR-2 + triage table v1  [Sumaiya Morshed, 0.5h]
   3.2  D3-02 Automated DEV deployment & verification  [Ahnaf Anan, 1.5h]
         D3-02.1   Deploy DEV stage  [Ahnaf Anan, 0.75h]
         D3-02.2   Verify stage  [Sumaiya Morshed, 0.5h]
         D3-02.3   Failed-run evidence  [Sumaiya Morshed, 0.25h]
   3.3  D3-03 Terraform: network, security & IAM  [Safayet Ullah Neyam, 2h]
         D3-03.1   Terraform skeleton + tags  [Safayet Ullah Neyam, 0.5h]
         D3-03.2   VPC, subnet, IGW, routes  [Safayet Ullah Neyam, 0.5h]
         D3-03.3   Security groups  [Sumaiya Morshed, 0.5h]
         D3-03.4   IAM role + profile  [Ahnaf Anan, 0.5h]
   3.4  D3-04 EC2 & Kubernetes on PROD  [Safayet Ullah Neyam, 1.5h]
         D3-04.1   EC2 + EBS + K3s  [Safayet Ullah Neyam, 0.75h]
         D3-04.2   Reboot test  [Sumaiya Morshed, 0.25h]
         D3-04.3   Cost record start  [Sumaiya Morshed, 0.25h]
         D3-04.4   Plan/apply evidence, DR-1 final  [Sumaiya Morshed, 0.25h]
   3.5  D3-05 Amazon ECR integration  [Ahnaf Anan, 1.25h]
         D3-05.1   ECR repos + lifecycle  [Ahnaf Anan, 0.25h]
         D3-05.2   Pipeline push to ECR  [Ahnaf Anan, 0.5h]
         D3-05.3   PROD pulls from ECR  [Ahnaf Anan, 0.5h]

4  Day 4 · PROD Release & Monitoring  [All, 8h]
   4.1  D4-01 PROD application & MySQL  [Ahnaf Anan, 2.75h]
         D4-01.1   PROD namespace, config + Secrets (created on PROD)  [Ahnaf Anan, 0.5h]
         D4-01.2   MySQL on EBS-backed storage  [Ahnaf Anan, 0.5h]
         D4-01.3   2+ replicas, probes, limits; entry from approved ranges  [Ahnaf Anan, 0.5h]
         D4-01.4   PROD pulls from ECR with instance role (+ MySQL mirror)  [Ahnaf Anan, 0.25h]
         D4-01.5   PROD persistence test  [Ahnaf Anan, 0.25h]
         D4-01.6   No new public exposure: SG + open-port check  [Ahnaf Anan, 0.25h]
         D4-01.7   Hands-on practice (Ahnaf Anan)  [Ahnaf Anan, 0.5h]
   4.2  D4-02 Pipeline promotion to PROD, part 1: promotion path  [Safayet Ullah Neyam, 1.75h]
         D4-02.1   Secure PROD access for Jenkins, DR-3  [Safayet Ullah Neyam, 0.5h]
         D4-02.2   Promotion stage: tag v1.0.x, approval, same digest  [Safayet Ullah Neyam, 0.5h]
         D4-02.3   PROD verification stage (rollout, health, smoke)  [Safayet Ullah Neyam, 0.25h]
         D4-02.6   Hands-on practice (Safayet Ullah Neyam)  [Safayet Ullah Neyam, 0.5h]
   4.3  D4-02 Pipeline promotion to PROD, part 2: release v1.0.0  [Sumaiya Morshed, 0.75h]
         D4-02.4   DEPLOY v1.0.0, digest check, release record  [Sumaiya Morshed, 0.5h]
         D4-02.5   Runbook v1: start, stop, release  [Sumaiya Morshed, 0.25h]
   4.4  D4-03 CloudWatch metrics, logs & alarm  [Safayet Ullah Neyam, 1h]
         D4-03.1   CloudWatch agent + log group, Terraform  [Safayet Ullah Neyam, 0.5h]
         D4-03.2   EC2 auto-recovery alarm + one justified alarm  [Safayet Ullah Neyam, 0.25h]
         D4-03.3   Cost record entry  [Safayet Ullah Neyam, 0.25h]
   4.5  D4-04 Team monitoring platform  [Sumaiya Morshed, 1.75h]
         D4-04.1   Prometheus + Grafana  [Sumaiya Morshed, 0.25h]
         D4-04.2   Scrape DEV: app + workload metrics, team/env labels  [Sumaiya Morshed, 0.5h]
         D4-04.3   Scrape PROD via the office /32 rule, DR-4  [Sumaiya Morshed, 0.25h]
         D4-04.4   All targets up: targets page evidence  [Sumaiya Morshed, 0.25h]
         D4-04.5   Hands-on practice (Sumaiya Morshed)  [Sumaiya Morshed, 0.5h]

5  Day 5 · Reliability, Resilience & Release Freeze  [All, 8h]
   5.1  D5-01 Grafana dashboards & alert  [Sumaiya Morshed, 1h]
         D5-01.1   DEV vs PROD dashboard  [Sumaiya Morshed, 0.5h]
         D5-01.2   Availability alert test  [Sumaiya Morshed, 0.5h]
   5.2  D5-02 Rolling update, scaling & rollback  [Ahnaf Anan, 1h]
         D5-02.1   Rolling update v1.0.1  [Ahnaf Anan, 0.25h]
         D5-02.2   Scale out/in  [Sumaiya Morshed, 0.5h]
         D5-02.3   Bad release v1.0.2 + rollback  [Safayet Ullah Neyam, 0.25h]
   5.3  D5-03 MySQL backup & restore  [Ahnaf Anan, 0.75h]
         D5-03.1   Backup job, DR-5  [Ahnaf Anan, 0.5h]
         D5-03.2   Restore + verify, RPO  [Safayet Ullah Neyam, 0.25h]
   5.4  D5-04 Resilience tests, documentation & freeze  [Sumaiya Morshed, 5.25h]
         D5-04.1   Resilience tests, RTO/RPO  [Ahnaf Anan, 0.5h]
         D5-04.2   Timed PROD rebuild  [Safayet Ullah Neyam, 0.25h]
         D5-04.3   Cost record + weekend stop  [Safayet Ullah Neyam, 0.25h]
         D5-04.4   Runbook final  [Sumaiya Morshed, 0.25h]
         D5-04.5   Hardening roadmap  [Safayet Ullah Neyam, 0.25h]
         D5-04.6   Architecture diagram v2  [Sumaiya Morshed, 0.25h]
         D5-04.7   Decision log  [Ahnaf Anan, 0.5h]
         D5-04.8   Trivy triage final  [Sumaiya Morshed, 0.5h]
         D5-04.9   Reflection (Safayet Ullah Neyam)  [Safayet Ullah Neyam, 0.5h]
         D5-04.10  Reflection (Sumaiya Morshed)  [Sumaiya Morshed, 0.5h]
         D5-04.11  Reflection (Ahnaf Anan)  [Ahnaf Anan, 0.5h]
         D5-04.12  RELEASE.md, tag v1.0-prr  [Sumaiya Morshed, 0.5h]
         D5-04.13  Pre-freeze Redmine check  [Ahnaf Anan, 0.5h]
```

## 2. Ownership

| Engineer | Lead area |
|---|---|
| Safayet Ullah Neyam | AWS infrastructure, CI/CD, secret management |
| Sumaiya Morshed | Reporting, monitoring |
| Ahnaf Anan | Containers, Kubernetes, MySQL data |

All three share responsibility and take tasks outside their lead area. Day 1: Sumaiya Morshed absent, her tasks reassigned to Safayet Ullah Neyam and Ahnaf Anan.

## 3. Workload (estimated hours, 8 h per day as instructed)

| Engineer | D1 | D2 | D3 | D4 | D5 | Total |
|---|---|---|---|---|---|---|
| Safayet Ullah Neyam | 4.25 | 2.5 | 2.5 | 2.75 | 1.75 | 13.75 |
| Sumaiya Morshed | 0 | 2.75 | 3 | 2.5 | 3.5 | 11.75 |
| Ahnaf Anan | 3.75 | 2.75 | 2.5 | 2.75 | 2.75 | 14.5 |
| **Team** | 8 | 8 | 8 | 8 | 8 | 40 |

## 4. Deployment Requests

DEPLOY: v1.0.0 to PROD (D4, Sumaiya Morshed), DEPLOY: v1.0.1 rolling update to PROD (D5, Ahnaf Anan), DEPLOY: v1.0.2 deliberately bad release and rollback (D5, Safayet Ullah Neyam), DEPLOY: v1.0-prr release declaration (D5, Sumaiya Morshed).
