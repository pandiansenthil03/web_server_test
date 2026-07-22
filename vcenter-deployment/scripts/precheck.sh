#!/usr/bin/env bash
# Run DNS/connectivity checks and VCSA template precheck.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [--env FILE] [--json FILE] [--skip-installer]

Validate environment readiness before VCSA deployment.
EOF
}

ENV_FILE="${DEFAULT_ENV_FILE}"
JSON_FILE=""
SKIP_INSTALLER=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env) ENV_FILE="$2"; shift 2 ;;
    --json) JSON_FILE="$2"; shift 2 ;;
    --skip-installer) SKIP_INSTALLER=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown argument: $1" ;;
  esac
done

load_env "$ENV_FILE"
require_vars VCSA_FQDN VCSA_IP VCSA_GATEWAY

failures=0

check() {
  local desc="$1"
  shift
  if "$@"; then
    info "PASS  ${desc}"
  else
    err "FAIL  ${desc}"
    failures=$((failures + 1))
  fi
}

info "Running local prechecks for ${VCSA_FQDN} (${VCSA_IP})"

# Forward DNS
if command -v getent >/dev/null 2>&1; then
  check "Forward DNS for ${VCSA_FQDN}" bash -c "getent hosts '${VCSA_FQDN}' | grep -q '${VCSA_IP}'"
elif command -v dig >/dev/null 2>&1; then
  check "Forward DNS for ${VCSA_FQDN}" bash -c "dig +short '${VCSA_FQDN}' | grep -qx '${VCSA_IP}'"
else
  warn "Skipping DNS checks (neither getent nor dig available)"
fi

# Reverse DNS (best-effort)
if command -v dig >/dev/null 2>&1; then
  check "Reverse DNS for ${VCSA_IP}" bash -c "dig +short -x '${VCSA_IP}' | grep -qi '${VCSA_FQDN}'"
fi

# Gateway reachability
if command -v ping >/dev/null 2>&1; then
  check "Gateway reachable (${VCSA_GATEWAY})" ping -c 1 -W 2 "${VCSA_GATEWAY}"
fi

# Target host reachability
if [[ "${DEPLOY_TARGET:-esxi}" == "esxi" ]]; then
  require_vars ESXI_HOSTNAME
  if command -v ping >/dev/null 2>&1; then
    check "ESXi reachable (${ESXI_HOSTNAME})" ping -c 1 -W 2 "${ESXI_HOSTNAME}"
  fi
else
  require_vars TARGET_VC_HOSTNAME
  if command -v ping >/dev/null 2>&1; then
    check "Target vCenter reachable (${TARGET_VC_HOSTNAME})" ping -c 1 -W 2 "${TARGET_VC_HOSTNAME}"
  fi
fi

if [[ "$SKIP_INSTALLER" == "false" ]]; then
  if [[ -z "$JSON_FILE" ]]; then
    JSON_FILE="$("${SCRIPT_DIR}/generate-config.sh" --env "$ENV_FILE")"
  fi
  [[ -f "$JSON_FILE" ]] || die "JSON file not found: $JSON_FILE"

  VCSA_DEPLOY="$(resolve_vcsa_deploy)"
  info "Using installer: ${VCSA_DEPLOY}"

  args=(install --accept-eula --precheck-only)
  if [[ "$(bool_or_default "${NO_SSL_CERTIFICATE_VERIFICATION:-true}" true)" == "true" ]]; then
    args+=(--no-ssl-certificate-verification)
  fi
  args+=("$JSON_FILE")

  info "Running vcsa-deploy precheck..."
  if "${VCSA_DEPLOY}" "${args[@]}"; then
    info "PASS  vcsa-deploy precheck"
  else
    err "FAIL  vcsa-deploy precheck"
    failures=$((failures + 1))
  fi
else
  warn "Skipping vcsa-deploy installer precheck (--skip-installer)"
fi

if (( failures > 0 )); then
  die "Precheck failed with ${failures} error(s)"
fi

info "All prechecks passed"
