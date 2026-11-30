#!/usr/bin/env bash
# Run ONCE on the laptop (Git Bash): makes your keys and the Jenkins password. Never overwrites an existing one.
set -euo pipefail
. "$(dirname "$0")/common.sh"
need ssh-keygen
mkdir -p "$HOME/.ssh" "$SECRETS"
newkey() { [ -f "$1" ] || ssh-keygen -q -t ed25519 -N '' -C "$2" -f "$1"; }
newkey "$SSH_KEY" ahnaf.anan
newkey "$SECRETS/github-deploy-key" opsflow-practice-jenkins
newkey "$SECRETS/prod-ssh" jenkins
[ -s "$SECRETS/jenkins-admin-password" ] || {
  pw="$(head -c 96 /dev/urandom | base64 | tr -dc 'A-Za-z0-9')"
  printf %s "${pw:0:24}" > "$SECRETS/jenkins-admin-password"
}
tr -d '\r' < "$SSH_KEY.pub" > terraform/ssh-public-keys/ahnaf.anan.pub
tr -d '\r' < "$SECRETS/prod-ssh.pub" > terraform/ssh-public-keys/jenkins.pub
echo "Keys and Jenkins password are in $SECRETS (outside the repo)."
echo "Show the Jenkins password:  cat ~/.opsflow-practice/jenkins-admin-password"
echo
echo "Add this PUBLIC key in GitHub: repo > Settings > Deploy keys > Add (leave 'Allow write access' OFF):"
cat "$SECRETS/github-deploy-key.pub"
