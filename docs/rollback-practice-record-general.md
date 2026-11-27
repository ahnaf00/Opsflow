# Rollback Practice Record

Handbook 4.2: every engineer runs the pipeline, deploys, rolls back and restores at least once during the week. Each engineer's run is recorded below, from their own session, on DEV only.

| Engineer | Ticket | Practised | Rollback time | Result |
|---|---|---|---|---|
| Ahnaf Anan | D5-03.4 (Redmine #658244) | rollback | 2 s | PASS |
| Safayet Ullah Neyam | D5-03.4 (Redmine #658248) | rollback + backup/restore | 4 s (restore 5 s) | PASS |

---

# 1. Ahnaf Anan

D5-03.4 (Redmine #658244) · Run by: Ahnaf Anan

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

---

# 2. Safayet Ullah Neyam

D5-03.4 (Redmine #658248) · Run by: Safayet Ullah Neyam · Log: `~/practice-20261127-104314.log` (DEV VM)

## Test

| Field | Value |
|---|---|
| Date | Fri 27 Nov 2026, 10:43 to 10:44 UTC (16:43 Dhaka, after the 16:30 freeze; DEV only, nothing committed or changed in AWS) |
| Environment | DEV only (`opsflow-dev`, K3s in the DEV VM). PROD not changed. |
| Starting state | `deployment/opsflow-backend`, container `backend`, image `opsflow-backend:1.0.0-611c85c` (the frozen v1.0-prr commit), pod `1/1 Running` |
| Failure injected | Image set to a tag that does not exist: `opsflow-backend:bad-release` |
| Rollback method | `kubectl rollout undo` back to the previous revision |
| Rollout strategy | `RollingUpdate`, `maxUnavailable: 0`, `maxSurge: 1` |
| Also practised | MySQL backup (`mysqldump`), simulated data loss, restore, record counts checked |

## Commands

Run inside the DEV VM (`vagrant ssh`) with the practice script, which runs the steps below in order, logs everything and prints the Redmine note:

```bash
bash ~/practice-rollback-restore.sh "Safayet Ullah Neyam" --restore
```

Steps the script runs:

```bash
# A. Rollback
kubectl -n opsflow-dev get deploy opsflow-backend -o jsonpath='{.spec.template.spec.containers[0].image}'
kubectl -n opsflow-dev rollout history deploy/opsflow-backend
kubectl -n opsflow-dev set image deploy/opsflow-backend backend=opsflow-backend:bad-release   # bad release
kubectl -n opsflow-dev get pods -l app=opsflow-backend                                         # new pod fails, old pod serves
curl -s http://127.0.0.1:30080/health/ready
kubectl -n opsflow-dev rollout undo deploy/opsflow-backend                                     # roll back, timed
kubectl -n opsflow-dev rollout status deploy/opsflow-backend --timeout=180s
kubectl -n opsflow-dev get pods -l app=opsflow-backend                                         # check
curl -s http://127.0.0.1:30080/api/version

# B. Backup and restore (password read inside the pod, never printed)
P='mysql -N -uroot -p"$MYSQL_ROOT_PASSWORD" opsflow'
kubectl -n opsflow-dev exec mysql-0 -- sh -c "$P -e 'select count(*) from products; select count(*) from orders; select count(*) from order_items'"
kubectl -n opsflow-dev exec mysql-0 -- sh -c 'mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction opsflow' > ~/opsflow-dev-backup-<stamp>.sql
kubectl -n opsflow-dev exec mysql-0 -- sh -c "$P -e 'delete from order_items; delete from orders'"     # simulate data loss
kubectl -n opsflow-dev exec -i mysql-0 -- sh -c "$P" < ~/opsflow-dev-backup-<stamp>.sql                  # restore, timed
kubectl -n opsflow-dev exec mysql-0 -- sh -c "$P -e 'select count(*) from products; select count(*) from orders; select count(*) from order_items'"
curl -s http://127.0.0.1:30080/api/orders
```

## Timeline

Times in UTC (Dhaka = UTC+6).

| # | Event | UTC | Output |
|---|---|---|---|
| A0 | Current release recorded | 10:43:14 | image `opsflow-backend:1.0.0-611c85c`; history revisions 12, 13, 14, 15, 17, 18 |
| A1 | Bad release applied | 10:43:16 | `deployment.apps/opsflow-backend image updated` |
| A2 | Check while broken | 10:43:17 | new pod `opsflow-backend-8595b87c74-ffqcl 0/1 ErrImageNeverPull`; old pod `opsflow-backend-5f6f96bc88-j4fdv 1/1 Running`; `/health/ready` → `{"status":"ready","database":"connected"}` |
| A3 | `rollout undo` started | 10:43:25 | `deployment.apps/opsflow-backend rolled back` |
| A3 | Rollback finished | 10:43:29 | `deployment "opsflow-backend" successfully rolled out` |
| A4 | Check after | 10:43:29 | 1 pod `opsflow-backend-5f6f96bc88-j4fdv 1/1 Running` (the same pod as before); `/api/version` → `{"service":"opsflow-api","version":"1.0.0-611c85c","environment":"DEV"}`; image back to `opsflow-backend:1.0.0-611c85c` |
| B1 | Counts before | 10:43:31 | products 12, orders 10, order_items 13 |
| B2 | Backup taken | 10:43:33 | `opsflow-dev-backup-20261127-104314.sql`, 9810 bytes |
| B3 | Data loss simulated | 10:43:37 | orders = 0 |
| B4 | Restore started | 10:43:41 | dump fed into `mysql` in `mysql-0` |
| B5 | Restore checked | 10:43:46 | products 12, orders 10, order_items 13: matches before; `/api/orders` lists order 10 (`OF-MWVZKDCY-4BC3A8`) and earlier |

## Measurements

| Measure | Value |
|---|---|
| Bad release failing visible | 1 s after the change (`ErrImageNeverPull`, 10:43:16 → 10:43:17) |
| Rollback (`rollout undo` → rolled out) | **4 s** (10:43:25 → 10:43:29) |
| Outage during bad release and rollback | **none**: the old pod kept serving and `/health/ready` answered `ready` |
| Backup size | 9810 bytes |
| Restore | **5 s** (10:43:41 → 10:43:46) |
| Data after restore | products 12, orders 10, order_items 13, same as before: **no records lost** |
| Result | **PASS** |

## What it shows

- Same protection as in run 1: with `maxUnavailable: 0` the old pod stays until a new pod is Ready, so a release that cannot start never takes traffic.
- Here the new pod failed with `ErrImageNeverPull`, as `k8s/dev/backend.yaml` sets `imagePullPolicy: Never`: the live DEV deployment matches the manifest again since the pipeline redeployed it (`1.0.0-611c85c`).
- `rollout undo` brought back the exact image of the frozen release (`1.0.0-611c85c`); the healthy pod was never replaced.
- A rollback does not touch data. The backup and restore practice shows the separate path for data loss: a `mysqldump` taken with `--single-transaction` restored every record in 5 s. On PROD the backup must be kept off the node (DR-5, `scripts/prod/mysql-backup.sh` and `mysql-restore-verify.sh`).
- The dump stays in the DEV VM (`~/opsflow-dev-backup-20261127-104314.sql`) and is not committed.

## Redmine note (#658248)

```
Hands-on practice on DEV, 2026-11-27 (UTC), Safayet Ullah Neyam
Rollback
- 10:43:16 bad release: image opsflow-backend:bad-release -> new pod ErrImageNeverPull
- Old pod kept serving: /health/ready {"status":"ready","database":"connected"}
- 10:43:25 rollout undo -> 10:43:29 rolled out (4 s), image back to opsflow-backend:1.0.0-611c85c
Backup + restore
- 10:43:33 backup taken, 9810 bytes. Before: products 12, orders 10, order_items 13
- Data loss simulated: orders = 0
- 10:43:41 -> 10:43:46 restore (5 s)
- After restore: products 12, orders 10, order_items 13 (matches before)
Note: run at 16:43 Dhaka, after the 16:30 freeze; DEV only, nothing committed, no infrastructure changed.
Full log: /home/vagrant/practice-20261127-104314.log
```