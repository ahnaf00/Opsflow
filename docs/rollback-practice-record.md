# Rollback Practice Record

D5-03.4 (Redmine #658244) · Run by: Ahnaf Anan · Handbook: every engineer rolls back at least once during the week.

## Test

| Field | Value |
|---|---|
| Date | Fri 27 Nov 2026 |
| Environment | DEV only (`opsflow-dev`, K3s in the DEV VM). PROD not changed: the PROD bad release v1.0.2 and its rollback are #658239. |
| Starting state | `deployment/opsflow-backend` revision 1, image `opsflow-backend:1.0.0`, 1 replica `1/1 Running`, `/api/version` 1.0.0 |
| Failure injected | A release that cannot start: the image set to a tag that does not exist, `opsflow-backend:1.0.0-bad` |
| Rollback method | `kubectl rollout undo` back to the previous revision |
| Rollout strategy | `RollingUpdate`, `maxUnavailable: 0`, `maxSurge: 1` (`k8s/dev/backend.yaml`) |

## Commands

Run inside the DEV VM (`vagrant ssh`). On this VM `kubectl` needs `sudo` to read `/etc/rancher/k3s/k3s.yaml`.

```bash
# 1. Bad release, and how it is noticed: rollout status gives up after 60 s
sudo kubectl -n opsflow-dev set image deployment/opsflow-backend backend=opsflow-backend:1.0.0-bad
sudo kubectl -n opsflow-dev rollout status deployment/opsflow-backend --timeout=60s

# 2. Users still served?
sudo kubectl -n opsflow-dev get pods -l app=opsflow-backend
curl -s http://127.0.0.1:30080/health/ready; echo

# 3. Roll back, timed
date -u +%T; T1=$(date +%s)
sudo kubectl -n opsflow-dev rollout undo deployment/opsflow-backend
sudo kubectl -n opsflow-dev rollout status deployment/opsflow-backend --timeout=120s
date -u +%T; echo "rollback took $(( $(date +%s) - T1 ))s"

# 4. Check
sudo kubectl -n opsflow-dev rollout history deployment/opsflow-backend
sudo kubectl -n opsflow-dev get deploy opsflow-backend -o wide
curl -s http://127.0.0.1:30080/api/version; echo
```

## Timeline

Times in UTC (Dhaka = UTC+6).

| # | Event | UTC | Output |
|---|---|---|---|
| 1 | Bad release applied, new pod created | __:__:__ | `deployment.apps/opsflow-backend image updated` |
| 2 | Bad release noticed: rollout did not finish in 60 s | 1 + 60 s | `1 old replicas are pending termination...` / `error: timed out waiting for the condition` |
| 3 | Check while broken | before 10:09:04 | new pod `opsflow-backend-7884654557-6prz9 0/1 ImagePullBackOff`; old pod `opsflow-backend-5cc7dcbc7f-72t9v 1/1 Running`; `/health/ready` → `{"status":"ready","database":"connected"}` |
| 4 | `rollout undo` started | 10:09:04 | `deployment.apps/opsflow-backend rolled back` |
| 5 | Rollback finished | 10:09:06 | `deployment "opsflow-backend" successfully rolled out` |
| 6 | Check after | after 10:09:06 | image `opsflow-backend:1.0.0`; 1 pod `1/1 Running` (the same pod as before); history revisions 2, 3; `/api/version` → `{"service":"opsflow-api","version":"1.0.0","environment":"DEV"}` |

## Measurements

| Measure | Value |
|---|---|
| Time to notice the bad release | 60 s (the `rollout status` timeout) |
| Rollback (`rollout undo` → rolled out) | **2 s** (10:09:04 → 10:09:06) |
| Outage | **none**: the old pod kept serving and `/health/ready` answered `ready` during the bad release |
| Result | **PASS** |

## What it shows

- `maxUnavailable: 0` protected users: Kubernetes keeps the old pod until the new one is Ready. A release that
  never becomes Ready therefore never takes traffic.
- The rollback took 2 s because the old pod never stopped. Kubernetes only had to delete the broken pod.
  If a bad release passed its readiness check and replaced the old pods, the rollback would have to start new
  pods and would take as long as a normal rollout.
- `rollout undo` re-applies the old template as a new revision: revision 1 became revision 3. The broken
  revision 2 stays in the history.
- A rollback changes only the application image. It does not touch MySQL. If a bad release damaged data, the
  fix is a restore (`scripts/prod/mysql-restore-verify.sh`, DR-5).
- After a `rollout undo`, the cluster no longer matches the last pipeline deploy. On PROD the next release must go
  through the pipeline so Git, Jenkins and the cluster agree again.

## Found during the test

- The new pod went to `ImagePullBackOff`, not `ErrImageNeverPull`. The live DEV deployment has
  `imagePullPolicy: IfNotPresent`, but `k8s/dev/backend.yaml` says `Never`. So the live deployment differs from
  the manifest. Re-running `scripts/dev/deploy.sh <tag>` re-applies the manifest. No effect on the test.
