#!/usr/bin/env bash
# Offline smoke test: render JSON from the example env without a VCSA ISO.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

EXAMPLE="${ROOT_DIR}/config/examples/deploy.env.example"
OUT_DIR="${GENERATED_DIR}/test"
mkdir -p "$OUT_DIR"

info "Smoke test: ESXi target template"
OUT_ESXI="$("${SCRIPT_DIR}/generate-config.sh" --env "$EXAMPLE" --out "${OUT_DIR}/esxi.json")"
python3 - "$OUT_ESXI" <<'PY'
import json, sys
path = sys.argv[1]
with open(path) as f:
    data = json.load(f)
assert "new_vcsa" in data
assert "esxi" in data["new_vcsa"]
assert data["new_vcsa"]["network"]["system_name"]
assert data["new_vcsa"]["appliance"]["deployment_option"]
print("OK esxi json:", path)
PY

info "Smoke test: existing vCenter target template"
tmp_env="$(mktemp)"
trap 'rm -f "$tmp_env"' EXIT
# Force DEPLOY_TARGET=vc while reusing example values.
{
  sed 's/^DEPLOY_TARGET=.*/DEPLOY_TARGET=vc/' "$EXAMPLE"
} > "$tmp_env"

OUT_VC="$("${SCRIPT_DIR}/generate-config.sh" --env "$tmp_env" --out "${OUT_DIR}/vc.json")"
python3 - "$OUT_VC" <<'PY'
import json, sys
path = sys.argv[1]
with open(path) as f:
    data = json.load(f)
assert "vc" in data["new_vcsa"]
assert data["new_vcsa"]["vc"]["datacenter"]
assert data["new_vcsa"]["sso"]["domain_name"]
print("OK vc json:", path)
PY

info "All generate smoke tests passed"
