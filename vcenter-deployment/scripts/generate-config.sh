#!/usr/bin/env bash
# Render a VCSA CLI JSON deployment file from templates + deploy.env.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

usage() {
  cat <<EOF
Usage: $(basename "$0") [--env FILE] [--out FILE]

Generate a VCSA CLI installer JSON config from templates and environment values.

Options:
  --env FILE   Path to deploy.env (default: config/deploy.env)
  --out FILE   Output JSON path (default: config/generated/<target>.json)
  -h, --help   Show this help
EOF
}

ENV_FILE="${DEFAULT_ENV_FILE}"
OUT_FILE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --env) ENV_FILE="$2"; shift 2 ;;
    --out) OUT_FILE="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown argument: $1" ;;
  esac
done

load_env "$ENV_FILE"

DEPLOY_TARGET="${DEPLOY_TARGET:-esxi}"
case "${DEPLOY_TARGET,,}" in
  esxi)
    TEMPLATE="${TEMPLATE_DIR}/embedded_vcsa_on_esxi.json.tmpl"
    require_vars ESXI_HOSTNAME ESXI_USERNAME ESXI_PASSWORD DEPLOYMENT_NETWORK DATASTORE \
      APPLIANCE_NAME DEPLOYMENT_OPTION VCSA_FQDN VCSA_IP VCSA_PREFIX VCSA_GATEWAY \
      VCSA_ROOT_PASSWORD SSO_PASSWORD SSO_DOMAIN
    DEFAULT_OUT="${GENERATED_DIR}/embedded_vcsa_on_esxi.json"
    ;;
  vc)
    TEMPLATE="${TEMPLATE_DIR}/embedded_vcsa_on_vc.json.tmpl"
    require_vars TARGET_VC_HOSTNAME TARGET_VC_USERNAME TARGET_VC_PASSWORD \
      TARGET_DATACENTER TARGET_CLUSTER_OR_HOST DEPLOYMENT_NETWORK DATASTORE \
      APPLIANCE_NAME DEPLOYMENT_OPTION VCSA_FQDN VCSA_IP VCSA_PREFIX VCSA_GATEWAY \
      VCSA_ROOT_PASSWORD SSO_PASSWORD SSO_DOMAIN
    DEFAULT_OUT="${GENERATED_DIR}/embedded_vcsa_on_vc.json"
    ;;
  *)
    die "DEPLOY_TARGET must be 'esxi' or 'vc' (got: ${DEPLOY_TARGET})"
    ;;
esac

[[ -f "$TEMPLATE" ]] || die "Template not found: $TEMPLATE"
OUT_FILE="${OUT_FILE:-$DEFAULT_OUT}"
mkdir -p "$(dirname "$OUT_FILE")"

DNS_SERVERS_JSON="$(csv_to_json_array "${DNS_SERVERS:-}")"
THIN_DISK_MODE="$(bool_or_default "${THIN_DISK_MODE:-true}" true)"
SSH_ENABLE="$(bool_or_default "${SSH_ENABLE:-true}" true)"
CEIP_ENABLED="$(bool_or_default "${CEIP_ENABLED:-false}" false)"
IP_FAMILY="${IP_FAMILY:-ipv4}"
NETWORK_MODE="${NETWORK_MODE:-static}"
NTP_SERVERS="${NTP_SERVERS:-}"

# Prefer host tools sync when no NTP servers are configured (ESXi target only).
USE_TIME_TOOLS_SYNC=false
if [[ -z "$NTP_SERVERS" && "${DEPLOY_TARGET,,}" == "esxi" ]]; then
  USE_TIME_TOOLS_SYNC=true
fi

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

# shellcheck disable=SC2016
sed \
  -e "s|{{ESXI_HOSTNAME}}|$(json_escape "${ESXI_HOSTNAME:-}")|g" \
  -e "s|{{ESXI_USERNAME}}|$(json_escape "${ESXI_USERNAME:-}")|g" \
  -e "s|{{ESXI_PASSWORD}}|$(json_escape "${ESXI_PASSWORD:-}")|g" \
  -e "s|{{TARGET_VC_HOSTNAME}}|$(json_escape "${TARGET_VC_HOSTNAME:-}")|g" \
  -e "s|{{TARGET_VC_USERNAME}}|$(json_escape "${TARGET_VC_USERNAME:-}")|g" \
  -e "s|{{TARGET_VC_PASSWORD}}|$(json_escape "${TARGET_VC_PASSWORD:-}")|g" \
  -e "s|{{TARGET_DATACENTER}}|$(json_escape "${TARGET_DATACENTER:-}")|g" \
  -e "s|{{TARGET_CLUSTER_OR_HOST}}|$(json_escape "${TARGET_CLUSTER_OR_HOST:-}")|g" \
  -e "s|{{DEPLOYMENT_NETWORK}}|$(json_escape "${DEPLOYMENT_NETWORK:-}")|g" \
  -e "s|{{DATASTORE}}|$(json_escape "${DATASTORE:-}")|g" \
  -e "s|{{APPLIANCE_NAME}}|$(json_escape "${APPLIANCE_NAME:-}")|g" \
  -e "s|{{DEPLOYMENT_OPTION}}|$(json_escape "${DEPLOYMENT_OPTION:-tiny}")|g" \
  -e "s|{{THIN_DISK_MODE}}|${THIN_DISK_MODE}|g" \
  -e "s|{{IP_FAMILY}}|$(json_escape "${IP_FAMILY}")|g" \
  -e "s|{{NETWORK_MODE}}|$(json_escape "${NETWORK_MODE}")|g" \
  -e "s|{{VCSA_FQDN}}|$(json_escape "${VCSA_FQDN:-}")|g" \
  -e "s|{{VCSA_IP}}|$(json_escape "${VCSA_IP:-}")|g" \
  -e "s|{{VCSA_PREFIX}}|$(json_escape "${VCSA_PREFIX:-}")|g" \
  -e "s|{{VCSA_GATEWAY}}|$(json_escape "${VCSA_GATEWAY:-}")|g" \
  -e "s|{{DNS_SERVERS_JSON}}|${DNS_SERVERS_JSON}|g" \
  -e "s|{{VCSA_ROOT_PASSWORD}}|$(json_escape "${VCSA_ROOT_PASSWORD:-}")|g" \
  -e "s|{{NTP_SERVERS}}|$(json_escape "${NTP_SERVERS}")|g" \
  -e "s|{{SSH_ENABLE}}|${SSH_ENABLE}|g" \
  -e "s|{{SSO_PASSWORD}}|$(json_escape "${SSO_PASSWORD:-}")|g" \
  -e "s|{{SSO_DOMAIN}}|$(json_escape "${SSO_DOMAIN:-vsphere.local}")|g" \
  -e "s|{{CEIP_ENABLED}}|${CEIP_ENABLED}|g" \
  "$TEMPLATE" > "$tmp"

if [[ "$USE_TIME_TOOLS_SYNC" == "true" ]]; then
  # Replace ntp_servers with time_tools_sync when NTP is unset.
  python3 - "$tmp" <<'PY'
import json, sys
path = sys.argv[1]
with open(path) as f:
    data = json.load(f)
os_cfg = data["new_vcsa"]["os"]
os_cfg.pop("ntp_servers", None)
os_cfg["time_tools_sync"] = True
with open(path, "w") as f:
    json.dump(data, f, indent=4)
    f.write("\n")
PY
else
  # Validate JSON and pretty-print.
  python3 - "$tmp" <<'PY'
import json, sys
path = sys.argv[1]
with open(path) as f:
    data = json.load(f)
# Drop empty ntp_servers
os_cfg = data["new_vcsa"]["os"]
if not os_cfg.get("ntp_servers"):
    os_cfg.pop("ntp_servers", None)
with open(path, "w") as f:
    json.dump(data, f, indent=4)
    f.write("\n")
PY
fi

cp "$tmp" "$OUT_FILE"
chmod 600 "$OUT_FILE"
info "Wrote deployment JSON: ${OUT_FILE}"
printf '%s\n' "$OUT_FILE"
