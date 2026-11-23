# Assumptions Log

No clarification is given by the engineering lead. Where the documents are silent, the team decides and records it here.

| ID | Date | Topic | Open point | Team decision | Owner | Status |
|---|---|---|---|---|---|---|
| A-01 | 23 Nov | Kubernetes | Which distribution for DEV and PROD? | K3s in both, same version (see DR-1) | Ahnaf Anan | Draft, final Day 3 |
| A-02 | 23 Nov | DEV VM | VM provider and image | VirtualBox, `bento/ubuntu-22.04`, IP 192.168.56.10 | Ahnaf Anan | Agreed |
| A-03 | 23 Nov | DEV VM | VM size | 4 vCPU / 8 GB. Increase if monitoring runs in the VM (Day 4) | Ahnaf Anan | Agreed, review Day 4 |
| A-04 | 23 Nov | App code | Where Dockerfiles live without changing app code | `docker/` folder at repo root; `backend/`, `frontend/`, `database/` untouched | Safayet Ullah Neyam | Agreed |
| A-05 | 23 Nov | Network | Team CIDR | VPC 10.15.0.0/16, public subnet 10.15.1.0/24 (Team Access Sheet) | Safayet Ullah Neyam | Agreed |
| A-06 | 23 Nov | Network | Approved source ranges | Issued Tue 14:00; used for SG rules on 80 and 22 | Safayet Ullah Neyam | Waiting (Tue 14:00) |
| A-07 | 23 Nov | Pipeline | How Jenkins is triggered without webhooks | SCM polling of `main` and release tags | Safayet Ullah Neyam | Agreed |
| A-08 | 23 Nov | Pipeline | How Jenkins reaches PROD | SSH tunnel to the K8s API on 6443; API never public (DR-3, Day 4) | Safayet Ullah Neyam | Proposed |
| A-09 | 23 Nov | Monitoring | Where Prometheus/Grafana run | In the DEV VM, outside PROD (DR-4, Day 4) | Sumaiya Morshed | Proposed |
| A-10 | 23 Nov | Backup | Backup location | Off the instance; exact store decided in DR-5 (Day 5) | Ahnaf Anan | Open |
| A-11 | 23 Nov | Planning | Daily estimate rule | Team estimates add up to 8 h per day, as instructed | Safayet Ullah Neyam | Agreed |
| A-12 | 23 Nov | Team | Sumaiya Morshed absent Day 1 | Day 1 tasks reassigned to Safayet Ullah Neyam and Ahnaf Anan; handover Day 2 | Safayet Ullah Neyam | Agreed |
| A-13 | 23 Nov | Data | Data used | Synthetic sample data only (`database/02_seed.sql`) | Ahnaf Anan | Agreed |
