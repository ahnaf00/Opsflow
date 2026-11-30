#!/usr/bin/env bash
# Put the host's secrets (~/.opsflow-practice, uploaded to /home/vagrant/.opsflow) where Jenkins and the
# monitoring scripts read them. Nothing is printed. Missing files get a placeholder: DEV works without PROD.
# Run as root by jenkins.sh and by "vagrant provision --provision-with" (scripts/practice/sync.sh).
set -euo pipefail
SRC=/home/vagrant/.opsflow
DST=/var/lib/jenkins/opsflow-secrets
[ -d "$SRC" ] || { echo "secrets: no upload, left as is"; exit 0; }

put() { # put <name> <default> <dest> <owner> <mode>
  local tmp; tmp="$(mktemp)"
  if [ -s "$SRC/$1" ]; then tr -d '\r' < "$SRC/$1" > "$tmp"; else printf %s "$2" > "$tmp"; fi
  install -m "$5" -o "$4" -g "$4" "$tmp" "$3/$1"
  rm -f "$tmp"
}
install -d -m 755 /etc/opsflow
put prod-host 127.0.0.1 /etc/opsflow root 644      # 127.0.0.1 = no PROD up: the pipeline stops after DEV
put admin-ip  127.0.0.1 /etc/opsflow root 644
if [ -s "$SRC/smtp-password" ]; then put smtp-password "" /etc/opsflow root 600; fi

before="$({ cat "$DST"/* 2>/dev/null || true; } | sha256sum)"   # the folder is missing on a first run
install -d -m 700 -o jenkins -g jenkins "$DST"
put github-deploy-key   not-set "$DST" jenkins 400
put prod-ssh            not-set "$DST" jenkins 400
put aws-ecr-push-id     not-set "$DST" jenkins 400
put aws-ecr-push-secret not-set "$DST" jenkins 400
after="$(cat "$DST"/* | sha256sum)"
rm -rf "$SRC"
rm -f /var/lib/jenkins/.ssh/known_hosts_prod       # a rebuilt PROD node has a new host key

# Jenkins reads credentials at start. During vagrant up it is still stopped here.
if [ "$before" != "$after" ] && systemctl is-active --quiet jenkins; then
  systemctl restart jenkins
  for i in $(seq 1 60); do curl -fsS -o /dev/null http://localhost:8080/login 2>/dev/null && break; sleep 5; done
  echo "secrets: updated, Jenkins restarted"
else
  echo "secrets: in place"
fi
