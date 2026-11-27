#!/usr/bin/env bash
# Alert 1: OpsflowBackendDown (DEV, critical, waits 1 min). LIVE test on DEV: the DEV backend is stopped, then restored.
# Run in the DEV VM:  bash scripts/monitoring/alert-tests/01-opsflow-backend-down.sh      (about 3 minutes)
# Side effect while it runs: the DEV site cannot serve data. Tell the team first.
source "$(dirname "$0")/lib.sh"
NS=opsflow-dev; ALERT=OpsflowBackendDown
need; rule_exists $ALERT

ORIG=$(kubectl -n $NS get deploy opsflow-backend -o jsonpath='{.spec.replicas}')
restore() { step "Restore: backend back to $ORIG replica(s)"; kubectl -n $NS scale deploy/opsflow-backend --replicas="$ORIG"; kubectl -n $NS rollout status deploy/opsflow-backend --timeout=180s; }
trap restore EXIT

step "Before: $ALERT is $(alert_state $ALERT)"
step "Break: scale the DEV backend to 0"
kubectl -n $NS scale deploy/opsflow-backend --replicas=0
wait_state $ALERT firing 240; fired=$?

trap - EXIT; restore
wait_state $ALERT inactive 180; resolved=$?
result $ALERT $fired $resolved
