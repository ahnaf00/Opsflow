# WBS: Nexora OpsFlow v1.0

**Team:** Safayet Ullah Neyam, Sumaiya Morshed, Ahnaf Anan  
**Period:** Mon 23 to Fri 27 Nov 2026 (freeze Fri 16:30), PRR Mon 30 Nov  
**Structure:** Epic = day (version D1 to D5) > Story > Task (max half day). Every item is one Redmine ticket. Days 1-2: Story = handbook work item. Days 3-5: Story = one person's block for the day (task IDs keep the handbook numbering).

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
   3.1  D3-A AWS platform: network, security, IAM & PROD host  [Ahnaf Anan, 3.5h]
         D3-03.1   Terraform skeleton + tags  [Ahnaf Anan, 0.5h]
         D3-03.2   VPC, subnet, IGW, routes  [Ahnaf Anan, 0.5h]
         D3-03.3   Security groups (SSH, app, monitoring scrape)  [Ahnaf Anan, 0.5h]
         D3-03.4   IAM role + profile  [Ahnaf Anan, 0.5h]
         D3-04.1   EC2 + EBS + K3s  [Ahnaf Anan, 0.75h]
         D3-04.2   Reboot test  [Ahnaf Anan, 0.25h]
         D3-04.3   Cost record start  [Ahnaf Anan, 0.25h]
         D3-04.4   Plan/apply evidence, DR-1 final  [Ahnaf Anan, 0.25h]
   3.2  D3-B Secure image build & monitoring base  [Sumaiya Morshed, 2.25h]
         D3-01.1   Image tagging  [Sumaiya Morshed, 0.5h]
         D3-01.2   Trivy gate  [Sumaiya Morshed, 0.75h]
         D3-01.3   DR-2 + triage table v1  [Sumaiya Morshed, 0.5h]
         D4-04.1   Prometheus + Grafana (pulled forward from Day 4)  [Sumaiya Morshed, 0.5h]
   3.3  D3-C DEV delivery & ECR  [Safayet Ullah Neyam, 2.25h]
         D3-02.1   Deploy DEV stage  [Safayet Ullah Neyam, 0.75h]
         D3-02.2   Verify stage  [Safayet Ullah Neyam, 0.5h]
         D3-02.3   Failed-run evidence  [Safayet Ullah Neyam, 0.25h]
         D3-05.1   ECR repos + lifecycle  [Safayet Ullah Neyam, 0.25h]
         D3-05.2   Pipeline push to ECR  [Safayet Ullah Neyam, 0.5h]

4  Day 4 · PROD Release & Monitoring  [All, 8h]
   4.1  D4-A PROD release path: config, promotion & deploy  [Safayet Ullah Neyam, 3.25h]
         D4-01.1   PROD config + Secrets  [Safayet Ullah Neyam, 0.5h]
         D4-01.3   2+ replicas, probes, limits  [Safayet Ullah Neyam, 0.5h]
         D4-02.1   Promotion stage + approval  [Safayet Ullah Neyam, 0.5h]
         D4-02.2   Secure PROD access, DR-3  [Safayet Ullah Neyam, 0.5h]
         D4-02.3   DEPLOY v1.0.0, digest check  [Safayet Ullah Neyam, 0.5h]
         D4-02.4   Runbook v1 (release & access section)  [Safayet Ullah Neyam, 0.25h]
         D4-02.7   Hands-on practice (Safayet Ullah Neyam)  [Safayet Ullah Neyam, 0.5h]
   4.2  D4-B PROD observability  [Sumaiya Morshed, 2.5h]
         D4-03.1   CloudWatch agent + logs  [Sumaiya Morshed, 0.5h]
         D4-03.2   Recovery alarm  [Sumaiya Morshed, 0.5h]
         D4-03.3   Cost record entry  [Sumaiya Morshed, 0.25h]
         D4-04.2   Scrape DEV  [Sumaiya Morshed, 0.5h]
         D4-04.3   Scrape PROD, DR-4  [Sumaiya Morshed, 0.25h]
         D4-02.6   Hands-on practice (Sumaiya Morshed)  [Sumaiya Morshed, 0.5h]
   4.3  D4-C PROD data & registry pull  [Ahnaf Anan, 2.25h]
         D4-01.2   MySQL on EBS  [Ahnaf Anan, 0.5h]
         D4-01.4   PROD persistence test  [Ahnaf Anan, 0.5h]
         D4-01.5   PROD pulls from ECR (moved from D3-05.3)  [Ahnaf Anan, 0.5h]
         D4-02.8   Runbook v1 (data & workloads section)  [Ahnaf Anan, 0.25h]
         D4-02.5   Hands-on practice (Ahnaf Anan)  [Ahnaf Anan, 0.5h]

5  Day 5 · Reliability, Resilience & Release Freeze  [All, 8h]
   5.1  D5-A Infra resilience & freeze check  [Safayet Ullah Neyam, 1.75h]
         D5-04.2   Timed PROD rebuild (isolated stack)  [Safayet Ullah Neyam, 0.25h]
         D5-04.3   Cost record + weekend stop  [Safayet Ullah Neyam, 0.25h]
         D5-04.5   Hardening roadmap  [Safayet Ullah Neyam, 0.25h]
         D5-04.9   Reflection (Safayet Ullah Neyam)  [Safayet Ullah Neyam, 0.5h]
         D5-04.13  Pre-freeze Redmine check  [Safayet Ullah Neyam, 0.5h]
   5.2  D5-B Monitoring, reporting & release declaration  [Sumaiya Morshed, 3h]
         D5-01.1   DEV vs PROD dashboard  [Sumaiya Morshed, 0.5h]
         D5-01.2   Availability alert test  [Sumaiya Morshed, 0.5h]
         D5-04.4   Runbook final  [Sumaiya Morshed, 0.25h]
         D5-04.6   Architecture diagram v2  [Sumaiya Morshed, 0.25h]
         D5-04.8   Trivy triage final  [Sumaiya Morshed, 0.5h]
         D5-04.10  Reflection (Sumaiya Morshed)  [Sumaiya Morshed, 0.5h]
         D5-04.12  RELEASE.md, tag v1.0-prr  [Sumaiya Morshed, 0.5h]
   5.3  D5-C PROD app & data reliability  [Ahnaf Anan, 3.25h]
         D5-02.1   Rolling update v1.0.1  [Ahnaf Anan, 0.25h]
         D5-02.2   Scale out/in  [Ahnaf Anan, 0.5h]
         D5-02.3   Bad release v1.0.2 + rollback  [Ahnaf Anan, 0.25h]
         D5-03.1   Backup job, DR-5  [Ahnaf Anan, 0.5h]
         D5-03.2   Restore + verify, RPO  [Ahnaf Anan, 0.25h]
         D5-04.1   Resilience tests, RTO/RPO  [Ahnaf Anan, 0.5h]
         D5-04.7   Decision log  [Ahnaf Anan, 0.5h]
         D5-04.11  Reflection (Ahnaf Anan)  [Ahnaf Anan, 0.5h]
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
| Safayet Ullah Neyam | 4.25 | 2.5 | 2.25 | 3.25 | 1.75 | 14 |
| Sumaiya Morshed | 0 | 2.75 | 2.25 | 2.5 | 3 | 10.5 |
| Ahnaf Anan | 3.75 | 2.75 | 3.5 | 2.25 | 3.25 | 15.5 |
| **Team** | 8 | 8 | 8 | 8 | 8 | 40 |

## 4. Deployment Requests

DEPLOY: v1.0.0 to PROD (D4, Safayet Ullah Neyam), DEPLOY: v1.0.1 rolling update to PROD (D5, Ahnaf Anan), DEPLOY: v1.0.2 deliberately bad release and rollback (D5, Ahnaf Anan), DEPLOY: v1.0-prr release declaration (D5, Sumaiya Morshed).

## 5. Day 3-5 block rules (no work depends on another person's output on the same day)

**How the blocks stay independent**
- Each person's block needs only what was finished on earlier days. Nobody waits for a teammate during the day.
- Tasks that used to feed each other are now in the same block: tagging, Trivy gate and DR-2 (D3-B); Terraform, EC2 and K3s (D3-A); DEV deploy, verify and ECR push (D3-C); PROD config, promotion and v1.0.0 deploy (D4-A); MySQL on EBS and its persistence test (D4-C); rolling update, backup/restore and resilience tests (D5-C).
- Agreed names fixed by the Day 2 DEV manifests are the only contract between blocks: Service `mysql`, the MySQL credentials Secret, and the `IMAGE_TAG` variable from the build stage. Kubernetes reconciles the PROD app and MySQL once both blocks are applied.

**Changes from the previous WBS**
- D3-05.3 (PROD pulls from ECR) moved to Day 4 as D4-01.5. It needs both the PROD host and a pushed image, which sit in two different Day 3 blocks.
- D4-04.1 (Prometheus + Grafana) pulled forward to Day 3 so Day 3 and Day 4 both stay at 8 h. It only needs the DEV VM.
- D4-02.4 Runbook v1 split into two 0.25 h sections (D4-02.4 and new D4-02.8). Sumaiya's monitoring section goes into D5-04.4 Runbook final. Each practice task means practising your own block's runbook steps unaided.
- DEPLOY v1.0.0 moves to Safayet, and v1.0.2 moves to Ahnaf. This keeps one person on the PROD Deployment during Day 5 rollout work.
- Day 4 scrape-PROD (D4-04.3) targets node and cluster metrics only. App targets are picked up by label discovery for the Day 5 dashboards.
- D5-04.2 timed rebuild runs in an isolated Terraform stack so it does not disturb live PROD.

**Remaining touch points (scheduling, not shared work)**
- Day 3: Jenkinsfile is edited by Sumaiya (build/scan stages) and Safayet (push/deploy/verify stages). Use separate branches and additive stages, then merge.
- Day 5: PROD is shared. Agree test windows at the 09:00 stand-up for Sumaiya's alert test (D5-01.2) and Ahnaf's rolling, scale and resilience tests. PROD weekend stop (D5-04.3) runs after the last window.
- Day 5: D5-04.12 (RELEASE.md, tag) and D5-04.13 (Redmine check) read the other blocks' results by nature. Run them after the 15:30 merge cutoff, before the 16:30 freeze.
