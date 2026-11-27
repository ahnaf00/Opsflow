#!/usr/bin/env bash
# Alert 8: AppRestartingOften (DEV + PROD rule, warning, fires as soon as there are >3 restarts in 15 min). LIVE test on DEV.
# A small throw-away pod (alert-test-crash) is started in opsflow-dev that exits every 5 seconds, so Kubernetes
# keeps restarting it (crash loop). The real OpsFlow pods are not touched. The test pod is deleted at the end.
# Run in the DEV VM:  bash scripts/monitoring/alert-tests/08-app-restarting-often.sh      (about 4 to 6 minutes)
# Note: the alert looks back 15 minutes, so it can take up to about 15 minutes after the pod is deleted to resolve.
#       Add --wait-resolve to keep waiting for that.
source "$(dirname "$0")/lib.sh"
NS=opsflow-dev; ALERT=AppRestartingOften; POD=alert-test-crash
need; rule_exists $ALERT

cleanup() { step "Restore: delete the test pod"; kubectl -n $NS delete pod $POD --ignore-not-found --wait=false; }
trap cleanup EXIT

step "Before: $ALERT is $(alert_state $ALERT $NS)"
step "Break: start pod $POD that crashes every 5 seconds"
kubectl -n $NS delete pod $POD --ignore-not-found >/dev/null 2>&1
cat <<YAML | kubectl -n $NS apply -f -
apiVersion: v1
kind: Pod
metadata:
  name: $POD
  labels: { app: $POD, team: sirius, env: dev, purpose: alert-test }
spec:
  restartPolicy: Always
  securityContext: { runAsNonRoot: true, runAsUser: 65534, seccompProfile: { type: RuntimeDefault } }
  containers:
    - name: crash
      image: busybox:1.36
      imagePullPolicy: IfNotPresent
      command: ["sh", "-c", "echo 'alert test: exiting with an error'; sleep 5; exit 1"]
      resources:
        requests: { cpu: 10m, memory: 8Mi }
        limits:   { cpu: 50m, memory: 16Mi }
      securityContext: { allowPrivilegeEscalation: false, readOnlyRootFilesystem: true, capabilities: { drop: [ALL] } }
YAML
wait_state $ALERT firing 480 $NS; fired=$?
kubectl -n $NS get pod $POD

trap - EXIT; cleanup
if [ "${1:-}" = "--wait-resolve" ]; then wait_state $ALERT inactive 1200 $NS; resolved=$?
else echo "Not waiting for resolve (up to ~15 min). Check $PROM/alerts later, or run with --wait-resolve."; resolved=1; fi
result $ALERT $fired $resolved
