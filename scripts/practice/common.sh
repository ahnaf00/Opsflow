# Sourced by the practice scripts (laptop, Git Bash). Nothing here prints a secret.
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
export AWS_PROFILE=personal AWS_REGION=ap-southeast-2 AWS_PAGER=""
export SSH_KEY="${SSH_KEY:-$HOME/.ssh/opsflow-practice}"
SECRETS="$HOME/.opsflow-practice"
TFSTATE_BUCKET=opsflow-ahnaf-tfstate-1130
BACKUP_BUCKET=opsflow-ahnaf-backup-1130
CI_USER=nexora-ahnaf-ci
OWNER=ahnaf.anan
umask 077
die() { echo "ERROR: $*" >&2; exit 1; }
awsc() { aws --profile "$AWS_PROFILE" --region "$AWS_REGION" "$@"; }
tf() { terraform -chdir=terraform "$@"; }
need() { local t; for t in "$@"; do command -v "$t" >/dev/null 2>&1 || die "$t is not installed"; done; }
check_login() { awsc sts get-caller-identity --query Account --output text >/dev/null || die "AWS profile $AWS_PROFILE does not work"; }
check_init() { [ -f "$SSH_KEY" ] && [ -f "$SECRETS/jenkins-admin-password" ] || die "run scripts/practice/init.sh first"; }
# PROD address from the state; empty = no PROD. A state that cannot be read stops the script.
prod_ip() {
  local out
  out="$(tf output -json)" || die "cannot read the Terraform state (run up.sh first?)"
  tr -d ' \r\n' <<<"$out" | sed -n 's/.*"node_public_ip":{[^}]*"value":"\([0-9.]*\)".*/\1/p'
}
