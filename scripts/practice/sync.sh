#!/usr/bin/env bash
# Give the DEV VM the current PROD address, admin IP and the CI access key. up.sh and down.sh run it.
set -euo pipefail
. "$(dirname "$0")/common.sh"
need aws terraform vagrant; check_login; check_init

ip="$(prod_ip)"
if [ -n "$ip" ]; then
  printf %s "$ip" > "$SECRETS/prod-host"
  sed -n 's/^admin_cidrs *= *\["\([0-9.]*\)\/32"\].*/\1/p' terraform/terraform.tfvars | tr -d '\r\n' > "$SECRETS/admin-ip"
  active="$(awsc iam list-access-keys --user-name "$CI_USER" --query 'AccessKeyMetadata[?Status==`Active`].AccessKeyId' --output text | tr -d '\r')"
  stored="$(cat "$SECRETS/aws-ecr-push-id" 2>/dev/null || true)"
  if [ -n "$stored" ] && [ -s "$SECRETS/aws-ecr-push-secret" ] && grep -qw -- "$stored" <<<"$active"; then
    echo "CI access key: kept"
  else
    for id in $(awsc iam list-access-keys --user-name "$CI_USER" --query 'AccessKeyMetadata[].AccessKeyId' --output text | tr -d '\r'); do
      awsc iam delete-access-key --user-name "$CI_USER" --access-key-id "$id"
    done
    pair="$(awsc iam create-access-key --user-name "$CI_USER" --query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text | tr -d '\r')"
    read -r id secret <<<"$pair"
    printf %s "$id" > "$SECRETS/aws-ecr-push-id"
    printf %s "$secret" > "$SECRETS/aws-ecr-push-secret"
    unset pair secret
    echo "CI access key: new one stored (not printed)"
  fi
else
  rm -f "$SECRETS"/{prod-host,admin-ip,aws-ecr-push-id,aws-ecr-push-secret}
  echo "No PROD node: DEV only"
fi

if vagrant status --machine-readable | tr -d '\r' | grep -q ',state,running$'; then
  names=secrets-dir
  for f in "$SECRETS"/*; do
    case "$f" in *.pub) ;; *) names="$names,secret-$(basename "$f")" ;; esac
  done
  vagrant provision --provision-with "$names,secrets,monitoring"
else
  echo "DEV VM is not running: it gets these values at the next 'vagrant up --provision'."
fi
