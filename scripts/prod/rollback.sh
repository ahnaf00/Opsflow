#!/usr/bin/env bash
# D5-02.3 Automatic rollback of a bad PROD release, called by Jenkins over SSH (DR-3). Runs ON THE PROD NODE.
#   rollback.sh save    <run-id>   before deploy: remember the current (stable) revision of each Deployment
#   rollback.sh restore <run-id>   after a failed deploy or verify: go back to exactly those revisions
# Only Deployments whose revision changed in this run are rolled back. MySQL is never touched.
# The run-id (Jenkins BUILD_TAG) stops a restore from using another run's saved state.
set -euo pipefail
ACTION="${1:?usage: rollback.sh save|restore <run-id>}"
RUN_ID="${2:?usage: rollback.sh save|restore <run-id>}"
NS=opsflow-prod
DEPLOYMENTS="opsflow-backend opsflow-frontend"
STATE_DIR="$HOME/opsflow-state"          # outside ~/opsflow, which every promotion replaces
STATE="$STATE_DIR/pre-deploy.env"
export KUBECONFIG="${KUBECONFIG:-/home/ubuntu/.kube/config}"

rev()   { kubectl -n "$NS" get deployment "$1" -o jsonpath='{.metadata.annotations.deployment\.kubernetes\.io/revision}' 2>/dev/null || true; }
image() { kubectl -n "$NS" get deployment "$1" -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null || true; }
var()   { echo "$1" | tr '-' '_'; }

case "$ACTION" in
  save)
    mkdir -p "$STATE_DIR"
    {
      echo "RUN_ID=$RUN_ID"
      for d in $DEPLOYMENTS; do
        echo "REV_$(var "$d")=$(rev "$d")"
        echo "IMG_$(var "$d")=$(image "$d")"
      done
    } > "$STATE"
    echo "Stable release before deploy:"
    for d in $DEPLOYMENTS; do echo "  $d revision $(rev "$d") image $(image "$d")"; done
    ;;

  restore)
    [ -f "$STATE" ] || { echo "No saved state: nothing to roll back"; exit 0; }
    if [ "$(grep '^RUN_ID=' "$STATE" | cut -d= -f2-)" != "$RUN_ID" ]; then
      echo "Saved state belongs to another run: nothing rolled back"; exit 0
    fi
    # shellcheck disable=SC1090
    . "$STATE"
    start=$(date +%s)
    echo "ROLLBACK START $(date -u +%FT%TZ)"
    changed=""
    for d in $DEPLOYMENTS; do
      before_var="REV_$(var "$d")"; before="${!before_var:-}"
      img_var="IMG_$(var "$d")";    img="${!img_var:-}"
      now=$(rev "$d")
      if [ -n "$before" ] && [ "$now" != "$before" ]; then
        echo "  $d: revision $now -> back to $before ($img)"
        kubectl -n "$NS" rollout undo deployment/"$d" --to-revision="$before"
        changed="$changed $d"
      else
        echo "  $d: unchanged (revision $now), left as is"
      fi
    done
    for d in $changed; do
      kubectl -n "$NS" rollout status deployment/"$d" --timeout=180s
    done
    end=$(date +%s)
    echo "ROLLBACK DONE  $(date -u +%FT%TZ)  duration=$((end - start))s"
    echo "--- PROD after rollback"
    kubectl -n "$NS" get pods -o custom-columns='POD:.metadata.name,READY:.status.containerStatuses[0].ready,IMAGE:.spec.containers[0].image'
    curl -fsS http://127.0.0.1:30080/health/ready; echo
    curl -fsS http://127.0.0.1:30080/api/version; echo
    ;;

  *) echo "usage: rollback.sh save|restore <run-id>"; exit 2 ;;
esac
