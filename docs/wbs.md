# WBS: Nexora OpsFlow v1.0

**Team:** Safayet Ullah Neyam, Sumaiya Morshed, Ahnaf Anan  
**Period:** Mon 23 to Fri 27 Nov 2026 (freeze Fri 16:30), PRR Mon 30 Nov  
**Structure:** Epic = day (version D1 to D5) > Story > Task (max half day). Every item is one Redmine ticket. Days 1-2: Story = handbook work item. Days 3-4: Story = one person's block for the day. Day 5: Story = handbook work item, one owner each; D5-04 is shared by two owners. Task IDs keep the handbook numbering.

## 1. Work breakdown

Format: `ID  Item  [Owner, hours]`. Story and Epic hours are the sum of their Tasks.

```
0  Nexora OpsFlow v1.0 go-live

1  Day 1 · Mobilise, Plan & Design  [All, 8h]
   1.1  D1-01 Repository & access  [Safayet Ullah Neyam, 1h]
         D1-01.1   Import repo (not fork), set description  [Safayet Ullah Neyam, 0.25h]
         D1-01.2   Upstream remote + invite team and lead  [Safayet Ullah Neyam, 0.25h]
         D1-01.3   docs/, .gitignore, PR template, CONTRIBUTING  [Safayet Ullah Neyam, 0.5h]
   1.2  D1-02 Understand the engagement  [Safayet Ullah Neyam, 1.75h]
         D1-02.1   Study handbook Part 1-5, walk the team through  [Safayet Ullah Neyam, 0.5h]
         D1-02.2   Study README, run backend tests  [Ahnaf Anan, 0.5h]
         D1-02.3   Study Redmine guide, handbook Part 6-12  [Safayet Ullah Neyam, 0.5h]
         D1-02.4   Assumptions log  [Safayet Ullah Neyam, 0.25h]
   1.3  D1-03 WBS & Redmine plan  [Ahnaf Anan, 1.25h]
         D1-03.1   WBS + work-sharing agreement in docs/  [Ahnaf Anan, 0.5h]
         D1-03.2   Redmine import + plan check  [Ahnaf Anan, 0.5h]
         D1-03.3   Redmine wiki pages  [Ahnaf Anan, 0.25h]
   1.4  D1-04 Architecture design & DR-1  [Ahnaf Anan, 2h]
         D1-04.1   Architecture diagram v1  [Safayet Ullah Neyam, 1.25h]
         D1-04.2   DR-1 draft (K3s vs Kind vs Minikube)  [Ahnaf Anan, 0.5h]
         D1-04.3   Peer-review diagram v1 + DR-1  [Ahnaf Anan, 0.25h]
   1.5  D1-05 DEV VM foundation  [Ahnaf Anan, 2h]
         D1-05.1   Vagrantfile  [Ahnaf Anan, 0.5h]
         D1-05.2   Provisioning (K3s, kubectl)  [Ahnaf Anan, 1h]
         D1-05.3   Rebuild test (destroy/up)  [Ahnaf Anan, 0.25h]
         D1-05.4   Review VM PR, rebuild on a second machine  [Safayet Ullah Neyam, 0.25h]

2  Day 2 · Containers, DEV Kubernetes & Jenkins  [All, 8h]
   2.1  D2-01 Frontend & backend containerisation  [Ahnaf Anan, 2.25h]
         D2-01.1   Backend Dockerfile  [Ahnaf Anan, 1h]
         D2-01.2   Frontend Dockerfile  [Sumaiya Morshed, 1h]
         D2-01.3   Build, run, tag, record images  [Sumaiya Morshed, 0.25h]
   2.2  D2-02 Kubernetes deployment in DEV  [Ahnaf Anan, 2.25h]
         D2-02.1   Namespace, ConfigMaps, Secret handling  [Safayet Ullah Neyam, 0.5h]
         D2-02.2   Deployments, Services, probes, limits  [Ahnaf Anan, 1h]
         D2-02.3   Load images, expose to host browser  [Sumaiya Morshed, 0.5h]
         D2-02.4   DR-1 resource update  [Ahnaf Anan, 0.25h]
   2.3  D2-03 MySQL integration & persistence  [Ahnaf Anan, 1.5h]
         D2-03.1   MySQL StatefulSet + PVC  [Sumaiya Morshed, 0.75h]
         D2-03.2   DB init + backend connection  [Ahnaf Anan, 0.5h]
         D2-03.3   Persistence test  [Sumaiya Morshed, 0.25h]
   2.4  D2-04 Jenkins & first pipeline  [Safayet Ullah Neyam, 2h]
         D2-04.1   Read AWS guidelines + Team Access Sheet  [Safayet Ullah Neyam, 0.25h]
         D2-04.2   Jenkins as code  [Safayet Ullah Neyam, 0.75h]
         D2-04.3   Read-only deploy key + polling  [Safayet Ullah Neyam, 0.25h]
         D2-04.4   Jenkinsfile: test + build, first green run  [Safayet Ullah Neyam, 0.75h]

3  Day 3 · Secure Pipeline & AWS Platform  [All, 8h]
   3.1  D3-A AWS platform: network, security, IAM & PROD host  [Ahnaf Anan, 3.5h]
         D3-03.1   Terraform skeleton, tags, state handling  [Ahnaf Anan, 0.5h]
         D3-03.2   VPC, subnet, IGW, routes  [Ahnaf Anan, 0.5h]
         D3-03.3   Security groups per §5.3  [Ahnaf Anan, 0.5h]
         D3-03.4   IAM role + instance profile  [Ahnaf Anan, 0.5h]
         D3-04.1   EC2 + EBS + K3s (user data)  [Ahnaf Anan, 0.75h]
         D3-04.2   Reboot test  [Ahnaf Anan, 0.25h]
         D3-04.3   Cost record start  [Ahnaf Anan, 0.25h]
         D3-04.4   Plan/apply evidence, DR-1 final  [Ahnaf Anan, 0.25h]
   3.2  D3-B Secure image build & monitoring base  [Sumaiya Morshed, 2.25h]
         D3-01.1   Image tagging (version + short SHA)  [Sumaiya Morshed, 0.5h]
         D3-01.2   Trivy gate  [Sumaiya Morshed, 0.75h]
         D3-01.3   DR-2 + triage table v1  [Sumaiya Morshed, 0.5h]
         D4-04.1   Prometheus + Grafana in DEV VM (pulled forward)  [Sumaiya Morshed, 0.5h]
   3.3  D3-C DEV delivery & ECR  [Safayet Ullah Neyam, 2.25h]
         D3-02.1   Deploy DEV stage  [Safayet Ullah Neyam, 0.75h]
         D3-02.2   Verify DEV stage  [Safayet Ullah Neyam, 0.5h]
         D3-02.3   Failed-run evidence  [Safayet Ullah Neyam, 0.25h]
         D3-05.1   ECR repos + lifecycle policy  [Safayet Ullah Neyam, 0.25h]
         D3-05.2   Pipeline push to ECR  [Safayet Ullah Neyam, 0.5h]

4  Day 4 · PROD Release & Monitoring  [All, 8h]
   4.1  D4-01 PROD application & MySQL  [Safayet Ullah Neyam, 2.5h]
         D4-01.1   PROD namespace, config + Secrets (nothing from DEV)  [Safayet Ullah Neyam, 0.25h]
         D4-01.2   MySQL on EBS-backed storage  [Safayet Ullah Neyam, 0.5h]
         D4-01.3   Frontend + backend: 2+ replicas, probes, limits  [Safayet Ullah Neyam, 0.5h]
         D4-01.4   PROD pulls app images from ECR (instance role)  [Safayet Ullah Neyam, 0.25h]
         D4-01.5   PROD persistence test  [Safayet Ullah Neyam, 0.25h]
         D4-01.6   No new public exposure: SG + open-port check  [Safayet Ullah Neyam, 0.25h]
         D4-01.7   Hands-on practice (Safayet Ullah Neyam)  [Safayet Ullah Neyam, 0.5h]
   4.2  D4-02 Pipeline promotion to PROD, part 1: promotion path  [Ahnaf Anan, 1.75h]
         D4-02.1   Secure PROD access for Jenkins, DR-3  [Ahnaf Anan, 0.5h]
         D4-02.2   Promotion stage: tag v1.0.x, approval, same digest  [Ahnaf Anan, 0.5h]
         D4-02.3   PROD verification stage  [Ahnaf Anan, 0.25h]
         D4-02.6   Hands-on practice (Ahnaf Anan)  [Ahnaf Anan, 0.5h]
   4.3  D4-02 Pipeline promotion to PROD, part 2: release v1.0.0  [Sumaiya Morshed, 0.75h]
         D4-02.4   DEPLOY v1.0.0: tag, approve, digest check, release record  [Sumaiya Morshed, 0.5h]
         D4-02.5   Runbook v1: start, stop, release  [Sumaiya Morshed, 0.25h]
   4.4  D4-03 CloudWatch metrics, logs & alarm  [Ahnaf Anan, 1.25h]
         D4-03.1   CloudWatch agent + log group (short retention)  [Ahnaf Anan, 0.5h]
         D4-03.2   EC2 auto-recovery alarm + one justified alarm  [Ahnaf Anan, 0.5h]
         D4-03.3   Cost record entry  [Ahnaf Anan, 0.25h]
   4.5  D4-04 Team monitoring platform  [Sumaiya Morshed, 1.75h]
         D4-04.2   Scrape DEV: app + workload metrics, team/env labels  [Sumaiya Morshed, 0.5h]
         D4-04.3   Scrape PROD via the office /32 rule, DR-4  [Sumaiya Morshed, 0.5h]
         D4-04.4   All targets up: Prometheus targets evidence  [Sumaiya Morshed, 0.25h]
         D4-04.5   Hands-on practice (Sumaiya Morshed)  [Sumaiya Morshed, 0.5h]

5  Day 5 · Reliability, Resilience & Release Freeze  [All, 8h]
   5.1  D5-01 Grafana dashboards & alert  [Sumaiya Morshed, 1.5h]
         D5-01.1   Team dashboard as code: DEV vs PROD from real metrics  [Sumaiya Morshed, 0.5h]
         D5-01.2   Availability alert rule + notification  [Sumaiya Morshed, 0.25h]
         D5-01.3   Alert test: fired and resolved, timestamps  [Sumaiya Morshed, 0.25h]
         D5-01.4   Hands-on practice: rollback + restore (Sumaiya Morshed)  [Sumaiya Morshed, 0.25h]
         D5-04.10  Reflection (Sumaiya Morshed)  [Sumaiya Morshed, 0.25h]
   5.2  D5-02 Rolling update, scaling & rollback  [Ahnaf Anan, 2.25h]
         D5-02.1   Rolling update v1.0.1 via pipeline, zero downtime  [Ahnaf Anan, 0.5h]
         D5-02.2   Scale out and in, timings  [Ahnaf Anan, 0.25h]
         D5-02.3   Bad release v1.0.2 + rollback, timings  [Ahnaf Anan, 0.5h]
         D5-02.4   Rollback record in docs/  [Ahnaf Anan, 0.25h]
         D5-02.5   Hands-on practice: restore (Ahnaf Anan)  [Ahnaf Anan, 0.25h]
         D5-04.8   Runbook test as non-author  [Ahnaf Anan, 0.25h]
         D5-04.11  Reflection (Ahnaf Anan)  [Ahnaf Anan, 0.25h]
   5.3  D5-03 MySQL backup & restore  [Safayet Ullah Neyam, 1.75h]
         D5-03.1   DR-5: backup method, schedule, off-instance location  [Safayet Ullah Neyam, 0.25h]
         D5-03.2   Backup job, first backup stored off the instance  [Safayet Ullah Neyam, 0.5h]
         D5-03.3   Restore into a controlled target, verify records, RPO  [Safayet Ullah Neyam, 0.5h]
         D5-03.4   Hands-on practice: rollback (Safayet Ullah Neyam)  [Safayet Ullah Neyam, 0.25h]
         D5-04.9   Reflection (Safayet Ullah Neyam)  [Safayet Ullah Neyam, 0.25h]
   5.4  D5-04 Resilience tests, documentation & freeze  [Safayet Ullah Neyam, Sumaiya Morshed, 2.5h]
        Part 1: resilience  [Safayet Ullah Neyam, 1.25h]
         D5-04.1   Pod-kill, DB-restart, instance-reboot tests, RTO/RPO  [Safayet Ullah Neyam, 0.5h]
         D5-04.2   Timed PROD rebuild (Terraform + runbook + restore)  [Safayet Ullah Neyam, 0.5h]
         D5-04.3   Hardening roadmap, final cost record  [Safayet Ullah Neyam, 0.25h]
        Part 2: documentation & freeze  [Sumaiya Morshed, 1.25h]
         D5-04.4   Runbook final  [Sumaiya Morshed, 0.25h]
         D5-04.5   Architecture diagram v2 + future HA design  [Sumaiya Morshed, 0.25h]
         D5-04.6   Decision log DR-1 to DR-5  [Sumaiya Morshed, 0.25h]
         D5-04.7   RELEASE.md + Redmine declaration, tag v1.0-prr  [Sumaiya Morshed, 0.5h]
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
| Safayet Ullah Neyam | 3.75 | 2.5 | 2.25 | 2.5 | 3 | 14 |
| Sumaiya Morshed | 0 | 2.75 | 2.25 | 2.5 | 2.75 | 10.25 |
| Ahnaf Anan | 4.25 | 2.75 | 3.5 | 3 | 2.25 | 15.75 |
| **Team** | 8 | 8 | 8 | 8 | 8 | 40 |

## 4. Deployment Requests

DEPLOY: v1.0.0 to PROD (D4, Sumaiya Morshed), DEPLOY: v1.0.1 rolling update to PROD (D5, Ahnaf Anan), DEPLOY: v1.0.2 deliberately bad release and rollback (D5, Ahnaf Anan), DEPLOY: v1.0-prr release declaration (D5, Sumaiya Morshed).

## 5. Day 5 block rules

**One story, one owner**
- D5-01 Sumaiya Morshed, D5-02 Ahnaf Anan, D5-03 Safayet Ullah Neyam. D5-04 is split: Part 1 (resilience) Safayet Ullah Neyam, Part 2 (documentation and freeze) Sumaiya Morshed.
- Each engineer's reflection (D5-04.9 to D5-04.11) and the non-author runbook test (D5-04.8) sit in that engineer's own story, so every task in a story has one owner.
- Hands-on practice: each engineer rolls back and restores at least once this week. Day 5 tasks cover what each one has not yet done.

**Order and touch points (scheduling, not shared work)**
- 09:00 stand-up: agree PROD windows. Ahnaf Anan's rolling update, scale and rollback first; then Safayet Ullah Neyam's resilience tests and timed rebuild; Sumaiya Morshed's alert test in a window when PROD is otherwise stable.
- D5-03.2 (first backup) runs before D5-04.1 and D5-04.2, which restore from it. Both belong to Safayet Ullah Neyam.
- D5-04.8 tests Runbook v1 from Day 4, so it does not wait for D5-04.4.
- D5-04.2 timed rebuild: a second instance only briefly (AWS Guidelines), destroyed straight after.
- D5-04.7 reads the other blocks' results (RTO, RPO, digests, spend). Run it after the 15:30 merge cutoff, before the 16:30 freeze; all three engineers confirm the declaration.

**Changes from the previous WBS**
- Days 1-4 now match Redmine. Day 4: D4-01 moved to Safayet Ullah Neyam; D4-02 split into part 1 (Ahnaf Anan) and part 2 (Sumaiya Morshed); D4-03 moved to Ahnaf Anan; D4-04 stays with Sumaiya Morshed.
- PROD MySQL uses the official mysql:8.4 image, set up by hand (assumptions log). Only the backend and frontend images come from ECR.
- Day 5 uses the handbook work items as stories (D5-01 to D5-04).
