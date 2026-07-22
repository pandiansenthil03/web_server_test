#!/usr/bin/env bash
# Shared helpers for vCenter deployment scripts.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CONFIG_DIR="${ROOT_DIR}/config"
TEMPLATE_DIR="${ROOT_DIR}/templates"
GENERATED_DIR="${CONFIG_DIR}/generated"
DEFAULT_ENV_FILE="${CONFIG_DIR}/deploy.env"

# Logs go to stderr so stdout can carry machine-readable results (e.g. file paths).
log()  { printf '[%s] %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >&2; }
info() { log "INFO  $*"; }
warn() { log "WARN  $*"; }
err()  { log "ERROR $*"; }

die() {
  err "$*"
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "Required command not found: $1"
}

load_env() {
  local env_file="${1:-${ENV_FILE:-$DEFAULT_ENV_FILE}}"
  [[ -f "$env_file" ]] || die "Env file not found: $env_file (copy config/examples/deploy.env.example)"
  # shellcheck disable=SC1090
  set -a
  source "$env_file"
  set +a
  info "Loaded environment from ${env_file}"
}

# Escape a string for safe JSON embedding.
json_escape() {
  local s=$1
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//$'\n'/\\n}
  s=${s//$'\r'/\\r}
  s=${s//$'\t'/\\t}
  printf '%s' "$s"
}

# Convert comma-separated list to JSON string array.
csv_to_json_array() {
  local csv="${1:-}"
  local first=1
  printf '['
  if [[ -n "$csv" ]]; then
    IFS=',' read -r -a parts <<< "$csv"
    for part in "${parts[@]}"; do
      part="$(echo "$part" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
      [[ -n "$part" ]] || continue
      if [[ $first -eq 1 ]]; then
        first=0
      else
        printf ','
      fi
      printf '"%s"' "$(json_escape "$part")"
    done
  fi
  printf ']'
}

bool_or_default() {
  local value="${1:-}"
  local default="${2:-false}"
  case "${value,,}" in
    true|1|yes|y) echo "true" ;;
    false|0|no|n) echo "false" ;;
    "") echo "$default" ;;
    *) die "Invalid boolean value: $value" ;;
  esac
}

require_vars() {
  local missing=()
  local var
  for var in "$@"; do
    if [[ -z "${!var:-}" ]]; then
      missing+=("$var")
    fi
  done
  if (( ${#missing[@]} > 0 )); then
    die "Missing required variables: ${missing[*]}"
  fi
}

resolve_vcsa_deploy() {
  local iso_path="${VCSA_ISO_PATH:-}"
  [[ -n "$iso_path" ]] || die "VCSA_ISO_PATH is required"
  [[ -d "$iso_path" ]] || die "VCSA_ISO_PATH is not a directory: $iso_path"

  local candidates=(
    "${iso_path}/vcsa-cli-installer/lin64/vcsa-deploy"
    "${iso_path}/vcsa-cli-installer/mac/vcsa-deploy"
    "${iso_path}/vcsa-cli-installer/win32/vcsa-deploy.exe"
  )
  local c
  for c in "${candidates[@]}"; do
    if [[ -x "$c" ]] || [[ -f "$c" ]]; then
      printf '%s' "$c"
      return 0
    fi
  done
  die "Could not find vcsa-deploy under ${iso_path}/vcsa-cli-installer/"
}
