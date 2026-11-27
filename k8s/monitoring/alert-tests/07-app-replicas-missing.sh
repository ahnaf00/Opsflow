#!/usr/bin/env bash
# Alert 7: AppReplicasMissing (DEV + PROD rule, warning, waits 5 min). LIVE test on DEV.
# The DEV frontend is asked for 2 copies of an image that does not exist: the working copy keeps serving
# (maxUnavailable 0), but only 1 of 2 planned copies is available, so the alert fires. Then DEV is restored.
# Run in the DEV VM:  bash scripts/monitoring/alert-tests/07-app-replicas-missing.sh      (about 7 to 8 minutes)
source "$(dirname "$0")/lib.sh"
NS=opsflow-dev; ALERT=AppReplicasMissing; D=opsflow-frontend
need; rule_exists $ALERT

C=$(kubectl -n $NS get deploy $D -o jsonpath='{.spec.template.spec.containers[0].name}')
IMG=$(kubectl -n $NS get deploy $D -o jsonpath='{.spec.template.spec.containers[0].image}')
REP=$(kubectl -n $NS get deploy $D -o jsonpath='{.spec.replicas}')
echo "frontend container=$C image=$IMG replicas=$REP"
restore() {
  step "Restore: image $IMG, $REP replica(s)"
  kubectl -n $NS set image deploy/$D "$C=$IMG"
  kubectl -n $NS scale deploy/$D --replicas="$REP"
  kubectl -n $NS rollout status deploy/$D --timeout=180s
}
trap restore EXIT

step "Before: $ALERT is $(alert_state $ALERT $NS)"
step "Break: frontend image -> $D:alert-test-missing, replicas -> 2"
kubectl -n $NS set image deploy/$D "$C=$D:alert-test-missing"
kubectl -n $NS scale deploy/$D --replicas=2
sleep 15; kubectl -n $NS get pods -l app=$D
curl -s -o /dev/null -w 'DEV site still answers: HTTP %{http_code}\n' http://127.0.0.1:30080/
wait_state $ALERT firing 480 $NS; fired=$?

trap - EXIT; restore
wait_state $ALERT inactive 240 $NS; resolved=$?
result $ALERT $fired $resolved
