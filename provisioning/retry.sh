# Sourced by the other scripts: network steps are retried, so one failed download does not stop vagrant up.
export DEBIAN_FRONTEND=noninteractive
retry() {
  local n
  for n in 1 2 3 4 5; do
    "$@" && return 0
    echo "retry $n failed: $*" >&2
    sleep 10
  done
  return 1
}
APT="apt-get -o DPkg::Lock::Timeout=300 -o Acquire::Retries=5"
