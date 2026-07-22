#!/usr/bin/env bash
# Post-deployment validation for a newly deployed vCenter.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [--env FILE] [--fqdn HOST] [--timeout SECONDS]

Validate that vCenter HTTPS UI / API endpoints respond after deployment.
EOF
}

ENV_FILE="${DEFAULT_ENV_FILE}"
FQDN=""
TIMEOUT=300

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env) ENV_FILE="$2"; shift 2 ;;
    --fqdn) FQDN="$2"; shift 2 ;;
    --timeout) TIMEOUT="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown argument: $1" ;;
  esac
done

if [[ -f "$ENV_FILE" ]]; then
  load_env "$ENV_FILE"
fi

FQDN="${FQDN:-${VCSA_FQDN:-}}"
[[ -n "$FQDN" ]] || die "VCSA FQDN required (--fqdn or VCSA_FQDN in env)"

require_cmd curl

ui_url="https://${FQDN}/ui"
api_url="https://${FQDN}/api"
deadline=$((SECONDS + TIMEOUT))
info "Waiting up to ${TIMEOUT}s for vCenter endpoints on ${FQDN}"

while (( SECONDS < deadline )); do
  ui_code="$(curl -k -s -o /dev/null -w '%{http_code}' --connect-timeout 5 "$ui_url" || true)"
  api_code="$(curl -k -s -o /dev/null -w '%{http_code}' --connect-timeout 5 "$api_url" || true)"
  info "UI=${ui_code} API=${api_code}"
  # Accept any non-000 response as "service up" (auth redirects are fine).
  if [[ "$ui_code" != "000" && "$api_code" != "000" ]]; then
    info "vCenter endpoints are responding"
    info "Open: ${ui_url}"
    exit 0
  fi
  sleep 10
done

die "Timed out waiting for vCenter endpoints on ${FQDN}"
