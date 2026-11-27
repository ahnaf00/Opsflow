# Engineer Reflection: Ahnaf Anan

D5-04.11 · Team Sirius · Fri 27 Nov 2026

## What I owned

- **DEV (Tue):** Kubernetes manifests for the backend and frontend (Deployments, Services, probes, limits), the
  `opsflow-dev` namespace, the backend ConfigMap, and fixes to the MySQL startup probe and the persistence test.
- **PROD infrastructure (Wed):** the Terraform stack, which includes the S3 state with locking, the VPC and subnet,
  the security group, the IAM role with the team boundary, the EC2 node with K3s, and ECR with a push-only CI user.
- **Operations (Thu):** CloudWatch logs and the reboot alarm, SNS e-mail alerts, the exposure check (A-26) and the
  cost record.
- **Reliability (Fri):** the hourly MySQL backup to S3 and a script that restores and checks it (DR-5), and the
  rollback practice on DEV.

## Hardest problem and how I diagnosed it

On the DEV VM, the MySQL pod kept being restarted the first time it started, so the backend never became ready.

- **What I saw:** the pod restarted again and again and never reached Ready. Its logs showed MySQL was still
  initialising when it was killed.
- **First thought:** a wrong password or a bad volume.
- **What I checked:** the pod events (`kubectl describe pod`) showed that the **startup probe** was failing, so
  Kubernetes was killing a database that was healthy, just slow.
- **Cause:** the DEV VM is slow. On first start, MySQL needs a long time to initialise its data directory.
  The probe gave it only about 3 minutes (36 × 5 s), and each check (`mysqladmin ping`) was allowed only the
  default 1 s timeout.
- **Fix:** I set `timeoutSeconds: 5` and `failureThreshold: 120`, which gives MySQL up to 10 minutes to start.
  After that change, MySQL started cleanly and the persistence test passed.
- **Lesson:** a restart loop is not always the application's fault. A probe can kill a healthy but slow
  process, so I now read the events before I change the application.

## What went well

- **Backup and restore:** MySQL is backed up to S3 every hour, so RPO ≤ 1 hour. The restore into a throwaway
  MySQL took **33 s**, and a marker order I created before the backup (`OF-MWYPUCNA-1F331C`) was there after
  the restore.
- **Rollback on DEV:** a bad image was rolled back with `kubectl rollout undo` in **2 s**, with **no outage**.
  This worked because `maxUnavailable: 0` kept the old pod serving the whole time.
- **Least privilege and no secrets:** the security group allows only the office /32, the IAM policies are
  scoped, the CI user can only push to ECR, and the SNS e-mail address is kept in a git-ignored tfvars file.

## What I would do differently

- **Check live state against Git more often.** During the rollback test I found that the live DEV backend has
  `imagePullPolicy: IfNotPresent`, while the manifest says `Never`. I would add a simple drift check
  (`kubectl diff`).
- **Record times while I work, not afterwards.** I forgot to note when I applied the bad release and had to
  find the time later from the ReplicaSet.
- **Finish documentation in the same PR as the work,** instead of leaving it for the last day.

## What I learned

Terraform, K3s and AWS were easy to start with and hard to make safe. Most of my time went into security
groups, IAM limits, probes and backups, not into getting things to run. I also learned that a backup is
only proven by a restore you have actually done and timed.
