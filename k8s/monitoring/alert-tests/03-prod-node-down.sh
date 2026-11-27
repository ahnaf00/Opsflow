#!/usr/bin/env bash
# Alert 3: ProdNodeDown (PROD, critical, waits 2 min). UNIT test: PROD is not touched.
# Scenario (made-up data): the PROD server (node-exporter) answers for 1 minute, then stops answering.
# promtool, inside the running Prometheus pod, evaluates the DEPLOYED alert-rules.yml against this data and checks
# that the alert does not fire while healthy, then fires with the expected labels, summary and description.
# Why not live: breaking PROD on purpose needs an agreed window with the lead (and is not allowed after the freeze).
# Run in the DEV VM:  bash scripts/monitoring/alert-tests/03-prod-node-down.sh      (a few seconds)
source "$(dirname "$0")/lib.sh"
need
TMP=$(mktemp); trap 'rm -f "$TMP"' EXIT
cat > "$TMP" <<'YAML'
rule_files: [/etc/prometheus/alert-rules.yml]
evaluation_interval: 30s
tests:
  - interval: 30s
    input_series:
      - series: 'up{job="prod-node", instance="3.18.216.35:9100", env="prod", team="sirius", node="opsflow-prod"}'
        values: '1 1 0x12'
    alert_rule_test:
      - eval_time: 30s
        alertname: ProdNodeDown
        exp_alerts: []
      - eval_time: 4m
        alertname: ProdNodeDown
        exp_alerts:
          - exp_labels: {severity: critical, team: sirius, env: prod, job: prod-node, instance: "3.18.216.35:9100", node: opsflow-prod}
            exp_annotations:
              summary: "PROD node is unreachable"
              description: "node-exporter on 3.18.216.35:9100 has not answered for 2 minutes (node down, security group, or not on the office network)."
YAML
unit_test ProdNodeDown "$TMP"
