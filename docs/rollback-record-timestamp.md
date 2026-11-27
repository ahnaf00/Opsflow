# Rollback record: v1.0.2 (deliberately bad release)

**Tickets:** #658239 (bad release + rollback), #658240 (this record) · **Owner:** Ahnaf Anan · **Date:** Fri 27 Nov 2026
**Evidence:** Jenkins run [#33](http://192.168.56.10:8080/job/OpsFlow%20Pipeline/33/) (console + artifact `rollback-record.txt`)

## 1. Summary

Release v1.0.2 carried a deliberate PROD-only configuration fault. The pipeline built, scanned, deployed and verified it in DEV, pushed it to ECR and, after approval, deployed it to PROD. The new backend pod never became ready, so the rollout timed out and the Deploy PROD stage failed. Jenkins then rolled PROD back automatically to the previous stable release, v1.0.1 (`1.0.0-34de97b`), without anyone logging in to the node. The old pods kept serving throughout.

## 2. Releases

| | Release | Image tag | Commit | Deployment revision |
|---|---|---|---|---|
| Stable (before) | v1.0.1 | 1.0.0-34de97b | 34de97b | backend 3, frontend 3 |
| Bad | v1.0.2 | 1.0.0-945a6f6 | 945a6f6 (merge of PR #42) | backend 4, frontend 4 |
| After rollback | v1.0.1 | 1.0.0-34de97b | 34de97b | back to the v1.0.1 template |

Bad image digests (ECR): backend `sha256:a35b25fa…67b9`, frontend `sha256:7975acff…c789`.

## 3. The fault

| Item | Value |
|---|---|
| Change | `k8s/prod/backend.yaml`: readiness probe path `/health/ready` changed to `/health/ready-broken` |
| Scope | PROD manifest only; DEV (`k8s/dev`) unchanged, so DEV deploy and verify passed |
| Effect | New backend pod Running but never Ready; rollout stuck at "1 out of 2 new replicas have been updated" |
| Why no downtime | Rolling update `maxUnavailable: 0, maxSurge: 1`: the two v1.0.1 backend pods stayed in service while the new pod failed readiness |

## 4. Timeline (UTC; Dhaka = UTC+6)

| Step | Time (UTC) | Source |
|---|---|---|
| Promotion approved (admin), release tag v1.0.2 checked on 945a6f6 | 09:38:25 to 09:38:31 | Approve PROD, Check release tag |
| v1.0.2 added to the image in ECR (same digest) | 09:39:00 to 09:39:26 | Tag release in ECR |
| T1 Deploy started (stable revisions saved) | 09:39:37 | `deploy_started` |
| T2 Failure detected (backend rollout timed out) | 09:45:05 | `failure_detected` |
| T3 Rollback started on the node | 09:45:07 | `ROLLBACK START` |
| Rollback finished on the node (both rollouts complete) | 09:45:12 | `ROLLBACK DONE` |
| T4 PROD recovered, checks passed | 09:45:14 | `recovered` |

## 5. Measured times

| Measure | Value |
|---|---|
| Detection time (T2 - T1) | **328 s** (bounded by the 300 s backend rollout timeout in `deploy.sh`) |
| Rollback on the node (`rollout undo` + rollout status) | **5 s** |
| Rollback time, failure detected to recovered (T4 - T2) | **9 s** |
| Total, deploy start to recovered (T4 - T1) | **337 s** |
| Failed user requests during release and rollback | ___ of ___ (from `bad-release-v1.0.2.log`, `grep -vc ' 200$'`) |

## 6. Rollback method

Automatic, in the Jenkins pipeline (D5-02.3):

1. Before deploying, Deploy PROD runs `scripts/prod/rollback.sh save <build-sha>` on the node over SSH (DR-3). It records the current revision of each Deployment (here: backend 3, frontend 3).
2. `deploy.sh` failed, so the stage's `post { failure }` called `prodRollback`, which ran `rollback.sh restore <build-sha>`.
3. Each Deployment whose revision changed went back with `kubectl rollout undo --to-revision=3`, then Jenkins waited for both rollouts.
4. The run ended **FAILED** on purpose: v1.0.2 was rejected; Verify PROD was skipped. MySQL was not touched.

## 7. State after rollback (from run #33)

| Check | Result |
|---|---|
| Backend pods | 2/2 ready, image `opsflow-sirius-backend:1.0.0-34de97b` |
| Frontend pods | 2/2 ready, image `opsflow-sirius-frontend:1.0.0-34de97b`; one leftover `1.0.0-945a6f6` pod was terminating when listed |
| `/health/ready` | `{"status":"ready","database":"connected"}` |
| `/api/version` | `{"service":"opsflow-api","version":"1.0.0-34de97b","environment":"PROD"}` |

## 8. Follow-up

| Item | Status |
|---|---|
| Revert the bad change on `main` (`git revert -m 1 945a6f6`) | PR #___, merged ___ |
| Pipeline run for the revert | Aborted at Approve PROD; PROD stays on v1.0.1 |
| Release tag v1.0.2 | Kept in Git and ECR as the record of the rejected release; never deployed successfully |

## 9. Lessons

- The readiness probe plus `maxUnavailable: 0` stopped a broken release from taking traffic: no outage.
- Rollback itself is fast (9 s); most of the 337 s is waiting for the 300 s rollout timeout. A shorter timeout or `progressDeadlineSeconds` would detect the failure sooner (Hardening Roadmap).
- Rollback needs no manual access to PROD: Jenkins saves the stable revisions before each deploy and restores them on failure.
