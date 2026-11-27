#!/usr/bin/env bash
# Alert 6: DatabaseDown (DEV + PROD rule, critical, waits 2 min). LIVE test on DEV: DEV MySQL is stopped, then restored.
# Data is safe: it stays on the MySQL volume (PVC) and is used again when MySQL starts.
# Run in the DEV VM:  bash scripts/monitoring/alert-tests/06-database-down.sh      (about 4 to 5 minutes)
# Expected side effects: OpsflowBackendDown may also fire (the backend is not ready without its database).
source "$(dirname "$0")/lib.sh"
NS=opsflow-dev; ALERT=DatabaseDown
need; rule_exists $ALERT

restore() {
  step "Restore: MySQL back to 1 replica, then wait for the backend"
  kubectl -n $NS scale statefulset/mysql --replicas=1
  kubectl -n $NS rollout status statefulset/mysql --timeout=300s
  kubectl -n $NS rollout status deploy/opsflow-backend --timeout=180s
  curl -s http://127.0.0.1:30080/health/ready; echo
}
trap restore EXIT

step "Before: $ALERT is $(alert_state $ALERT $NS)"
step "Break: scale DEV MySQL to 0"
kubectl -n $NS scale statefulset/mysql --replicas=0
wait_state $ALERT firing 300 $NS; fired=$?

trap - EXIT; restore
wait_state $ALERT inactive 240 $NS; resolved=$?
result $ALERT $fired $resolved
