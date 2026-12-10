#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
ENVIRONMENT="production"
WORK_DIR=""
export DEBIAN_FRONTEND=noninteractive

log_info() { echo "[INFO] $*"; }
log_ok()   { echo "[ OK ] $*"; }
log_err()  { echo "[ERR ] $*" >&2; }

usage() { echo "Pemakaian: sudo $0 [--env=production|staging]"; }

retry() {                       # retry <jumlah> <perintah...>
  local n=$1 i; shift
  for ((i = 1; i <= n; i++)); do
    "$@" && return 0
    log_err "Percobaan ${i}/${n} gagal: $*"
    sleep $((i * 2))
  done
  return 1
}
export -f retry

cleanup() {
  local rc=$?
  [[ -n "$WORK_DIR" && -d "$WORK_DIR" ]] && rm -rf -- "$WORK_DIR"
  (( rc != 0 )) && log_err "Deploy GAGAL (exit ${rc}). Temp dibersihkan."
  exit "$rc"
}
trap cleanup EXIT
trap 'log_err "Error di baris ${LINENO}: ${BASH_COMMAND}"' ERR
trap 'log_err "Dihentikan oleh sinyal"; exit 130' INT TERM

parse_args() {
  local arg
  for arg in "$@"; do
    case "$arg" in
      --env=*)   ENVIRONMENT="${arg#--env=}" ;;
      -h|--help) usage; exit 0 ;;
      *) log_err "Argumen tidak dikenal: ${arg}"; usage; exit 2 ;;
    esac
  done
  [[ "$ENVIRONMENT" =~ ^(production|staging)$ ]] \
    || { log_err "--env harus production atau staging"; exit 2; }
}

preflight() {
  [[ $EUID -eq 0 ]] || { log_err "Jalankan dengan sudo"; exit 1; }
  # shellcheck disable=SC1091
  . /etc/os-release
  case "$ID" in
    ubuntu|debian|rhel|rocky|almalinux|fedora) ;;
    *) log_err "OS ${ID} tidak didukung"; exit 1 ;;
  esac
}

run_step() {                    # run_step "<nama>" <skrip>
  local name=$1 script=$2 t0=$SECONDS
  log_info ">>> ${name}"
  bash "$script" --env="$ENVIRONMENT"
  log_ok "${name} selesai ($((SECONDS - t0)) detik)"
}

main() {
  parse_args "$@"
  preflight
  WORK_DIR="$(mktemp -d)"
  local t0=$SECONDS

  # Sesuaikan nama modul dengan repo kalian
  run_step "Provisioning (user, paket, database, .env)" "$SCRIPT_DIR/01_provision.sh"
  run_step "Aplikasi, systemd & Nginx"                  "$SCRIPT_DIR/02_deploy_app.sh"
  run_step "Security hardening"                         "$SCRIPT_DIR/03_configure_sec.sh"
  run_step "Backup & integrity monitoring"              "$SCRIPT_DIR/04_ops_setup.sh"

  "$REPO_ROOT/tests/verify_health.sh" --full
  log_ok "DEPLOY SUKSES dalam $((SECONDS - t0)) detik (env=${ENVIRONMENT})"
}

main "$@"