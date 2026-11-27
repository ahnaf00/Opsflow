#!/usr/bin/env bash
# Alert 9: ProdDiskAlmostFull (PROD, warning, waits 10 min). UNIT test: PROD is not touched.
# Scenario (made-up data): the PROD root disk is 90% full (10 GB free of 100 GB); a second case at 50% must NOT fire.
# promtool, inside the running Prometheus pod, evaluates the DEPLOYED alert-rules.yml against this data and checks
# that the alert does not fire while healthy, then fires with the expected labels, summary and description.
# Why not live: breaking PROD on purpose needs an agreed window with the lead (and is not allowed after the freeze).
# Run in the DEV VM:  bash scripts/monitoring/alert-tests/09-prod-disk-almost-full.sh      (a few seconds)
source "$(dirname "$0")/lib.sh"
need
TMP=$(mktemp); trap 'rm -f "$TMP"' EXIT
cat > "$TMP" <<'YAML'
rule_files: [/etc/prometheus/alert-rules.yml]
evaluation_interval: 30s
tests:
  - interval: 30s
    input_series:
      - series: 'node_filesystem_avail_bytes{job="prod-node", instance="3.18.216.35:9100", env="prod", team="sirius", node="opsflow-prod", device="/dev/root", fstype="ext4", mountpoint="/"}'
        values: '10x30'
      - series: 'node_filesystem_size_bytes{job="prod-node", instance="3.18.216.35:9100", env="prod", team="sirius", node="opsflow-prod", device="/dev/root", fstype="ext4", mountpoint="/"}'
        values: '100x30'
    alert_rule_test:
      - eval_time: 5m
        alertname: ProdDiskAlmostFull
        exp_alerts: []
      - eval_time: 12m
        alertname: ProdDiskAlmostFull
        exp_alerts:
          - exp_labels: {severity: warning, team: sirius, env: prod, job: prod-node, instance: "3.18.216.35:9100", node: opsflow-prod, device: /dev/root, fstype: ext4, mountpoint: /}
            exp_annotations:
              summary: "PROD disk is more than 85% full"
              description: "The PROD server root disk is 90% full. MySQL and logs stop working if it fills up."
  - interval: 30s
    input_series:
      - series: 'node_filesystem_avail_bytes{job="prod-node", instance="3.18.216.35:9100", env="prod", team="sirius", node="opsflow-prod", device="/dev/root", fstype="ext4", mountpoint="/"}'
        values: '50x30'
      - series: 'node_filesystem_size_bytes{job="prod-node", instance="3.18.216.35:9100", env="prod", team="sirius", node="opsflow-prod", device="/dev/root", fstype="ext4", mountpoint="/"}'
        values: '100x30'
    alert_rule_test:
      - eval_time: 12m
        alertname: ProdDiskAlmostFull
        exp_alerts: []
YAML
unit_test ProdDiskAlmostFull "$TMP"
