#!/usr/bin/env bash
# Deploy a vCenter Server Appliance using the VCSA CLI installer.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [--env FILE] [--json FILE] [--precheck-only] [--skip-precheck]

Deploy (or precheck) an embedded VCSA using config/deploy.env values.

Options:
  --env FILE         Path to deploy.env
  --json FILE        Use an existing JSON template (skip generation)
  --precheck-only    Only run prechecks, do not deploy
  --skip-precheck    Skip local/DNS prechecks (still runs installer unless precheck-only)
  -h, --help         Show this help
EOF
}

ENV_FILE="${DEFAULT_ENV_FILE}"
JSON_FILE=""
PRECHECK_ONLY=false
SKIP_PRECHECK=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env) ENV_FILE="$2"; shift 2 ;;
    --json) JSON_FILE="$2"; shift 2 ;;
    --precheck-only) PRECHECK_ONLY=true; shift ;;
    --skip-precheck) SKIP_PRECHECK=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown argument: $1" ;;
  esac
done

load_env "$ENV_FILE"

if [[ -z "$JSON_FILE" ]]; then
  JSON_FILE="$("${SCRIPT_DIR}/generate-config.sh" --env "$ENV_FILE")"
fi
[[ -f "$JSON_FILE" ]] || die "JSON file not found: $JSON_FILE"

if [[ "$SKIP_PRECHECK" == "false" ]]; then
  "${SCRIPT_DIR}/precheck.sh" --env "$ENV_FILE" --json "$JSON_FILE" --skip-installer
fi

if [[ "$PRECHECK_ONLY" == "true" ]]; then
  VCSA_DEPLOY="$(resolve_vcsa_deploy)"
  args=(install --accept-eula --precheck-only)
  if [[ "$(bool_or_default "${NO_SSL_CERTIFICATE_VERIFICATION:-true}" true)" == "true" ]]; then
    args+=(--no-ssl-certificate-verification)
  fi
  args+=("$JSON_FILE")
  info "Running installer precheck only"
  exec "${VCSA_DEPLOY}" "${args[@]}"
fi

[[ "$(bool_or_default "${ACCEPT_EULA:-true}" true)" == "true" ]] || die "ACCEPT_EULA must be true to deploy"

VCSA_DEPLOY="$(resolve_vcsa_deploy)"
LOG_DIR="${LOG_DIR:-${ROOT_DIR}/logs}"
mkdir -p "$LOG_DIR"

args=(install --accept-eula)
if [[ "$(bool_or_default "${CEIP_ENABLED:-false}" false)" == "true" ]]; then
  args+=(--acknowledge-ceip)
fi
if [[ "$(bool_or_default "${NO_SSL_CERTIFICATE_VERIFICATION:-true}" true)" == "true" ]]; then
  args+=(--no-ssl-certificate-verification)
fi
if [[ "$(bool_or_default "${VERBOSE:-true}" true)" == "true" ]]; then
  args+=(--verbose)
fi
args+=(--log-dir="$LOG_DIR")
args+=("$JSON_FILE")

info "Starting VCSA deployment"
info "Installer : ${VCSA_DEPLOY}"
info "Template  : ${JSON_FILE}"
info "Log dir   : ${LOG_DIR}"
info "FQDN      : ${VCSA_FQDN}"
info "IP        : ${VCSA_IP}"

"${VCSA_DEPLOY}" "${args[@]}"
rc=$?

if [[ $rc -eq 0 ]]; then
  info "Deployment completed successfully"
  info "vSphere Client: https://${VCSA_FQDN}/ui"
  info "SSO user      : administrator@${SSO_DOMAIN:-vsphere.local}"
else
  err "Deployment failed (exit ${rc}). Check logs in ${LOG_DIR}"
fi
exit "$rc"
