#!/usr/bin/env bash
set -Eeuo pipefail

# MISTAH NEYMAR SUPER SCRIPT installer
# Primary target: Ubuntu 24.04 LTS. Debian 12+ is best-effort.
APP_NAME="MISTAH NEYMAR SUPER SCRIPT"
APP_VERSION="3.0.1"
INSTALL_DIR="/opt/mistah-neymar-super-script"
APP_FILE="MISTAH_NEYMAR_SUPER_SCRIPT.py"
BIN_FILE="/usr/local/bin/mistah-neymar"
REPO_URL="https://raw.githubusercontent.com/MRNEYMAR/mistah-neymar-super-script"
REPO_REF="${MISTAH_NEYMAR_REF:-main}"
DATA_DIR="/etc/veltrix"
BACKUP_DIR="/var/backups/veltrix"
LOCK_FILE="/var/lock/mistah-neymar-installer.lock"
TMP_FILE=""
STAGED_FILE=""
PREVIOUS_FILE=""
HAD_PREVIOUS=0
INSTALL_CHANGED=0

RED='\033[0;31m'; GREEN='\033[0;32m'; BLUE='\033[0;34m'; YELLOW='\033[0;33m'; RESET='\033[0m'
info(){ echo -e "${BLUE}[MISTAH NEYMAR]${RESET} $*"; }
ok(){ echo -e "${GREEN}[ OK ]${RESET} $*"; }
warn(){ echo -e "${YELLOW}[WARN]${RESET} $*"; }
die(){ echo -e "${RED}[ERROR] $*${RESET}" >&2; exit 1; }

[[ "$REPO_REF" =~ ^[A-Za-z0-9._/-]+$ && "$REPO_REF" != *".."* ]] || die "Invalid MISTAH_NEYMAR_REF value."
trap 'rc=$?; echo -e "${RED}[ERROR] Installer stopped at line ${LINENO} (exit ${rc}).${RESET}" >&2; exit "$rc"' ERR

cleanup(){
  [[ -z "$TMP_FILE" || ! -f "$TMP_FILE" ]] || rm -f "$TMP_FILE"
  [[ -z "$STAGED_FILE" || ! -f "$STAGED_FILE" ]] || rm -f "$STAGED_FILE"
}
rollback_on_failure(){
  local rc=$?
  if [[ "$rc" -ne 0 && "$INSTALL_CHANGED" -eq 1 ]]; then
    warn "Installation did not complete; restoring the previous application file."
    if [[ "$HAD_PREVIOUS" -eq 1 && -n "$PREVIOUS_FILE" && -f "$PREVIOUS_FILE" ]]; then
      cp -a "$PREVIOUS_FILE" "${INSTALL_DIR}/${APP_FILE}"
    else
      rm -f "${INSTALL_DIR}/${APP_FILE}"
    fi
  fi
  cleanup
  exit "$rc"
}
trap rollback_on_failure EXIT

echo '============================================================'
echo '                 MISTAH NEYMAR SUPER SCRIPT INSTALLER'
echo '============================================================'

[[ "${EUID}" -eq 0 ]] || die "Run with sudo: sudo ./install.sh"
command -v apt-get >/dev/null 2>&1 || die "Ubuntu/Debian with apt is required."
[[ -r /etc/os-release ]] || die "Cannot identify this Linux distribution."
. /etc/os-release
case "${ID:-}" in
  ubuntu)
    [[ "${VERSION_ID:-}" == "24.04" ]] || warn "Ubuntu ${VERSION_ID:-unknown}; Ubuntu 24.04 LTS is the primary target."
    ;;
  debian)
    warn "Debian is best-effort; Ubuntu 24.04 LTS is recommended."
    ;;
  *) die "Unsupported distribution: ${ID:-unknown}. Ubuntu or Debian is required." ;;
esac

command -v flock >/dev/null 2>&1 || die "flock is required (install util-linux)."
install -d -o root -g root -m 0755 "$(dirname "$LOCK_FILE")"
exec 9>"$LOCK_FILE"
flock -n 9 || die "Another MISTAH NEYMAR installation is already running."

if [[ -d /run/systemd/system ]]; then
  command -v systemctl >/dev/null 2>&1 || warn "systemctl is unavailable; service activation will be skipped."
else
  warn "systemd is not running; automatic service activation may not work."
fi

export DEBIAN_FRONTEND=noninteractive
info "Updating apt package lists (with retries)..."
apt-get update -o Acquire::Retries=3

info "Installing application prerequisites..."
apt-get install -y --no-install-recommends \
  python3 curl ca-certificates passwd procps iproute2 systemd cron util-linux \
  iptables ufw vnstat openssl unzip qrencode nginx certbot python3-certbot-nginx

command -v python3 >/dev/null 2>&1 || die "Python 3 installation failed."
PY_VERSION="$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3,8) else 1)' \
  || die "Python 3.8 or newer is required; found ${PY_VERSION}."

# Avoid filling a small VPS root filesystem during download and backup.
AVAIL_KB="$(df -Pk /opt | awk 'NR==2 {print $4}')"
[[ "${AVAIL_KB:-0}" =~ ^[0-9]+$ ]] || die "Could not determine free disk space on /opt."
(( AVAIL_KB >= 51200 )) || die "At least 50 MiB free space is required on /opt; available: ${AVAIL_KB} KiB."

info "Preparing application and persistent data directories..."
install -d -o root -g root -m 0755 "$INSTALL_DIR"
install -d -o root -g root -m 0700 "$DATA_DIR" "$DATA_DIR/certs" "$BACKUP_DIR"

TMP_FILE="$(mktemp "${INSTALL_DIR}/.${APP_FILE}.download.XXXXXX")"
info "Downloading ${APP_NAME} from Git ref: ${REPO_REF}"
curl --fail --location --silent --show-error --retry 3 --retry-delay 2 \
  "${REPO_URL}/${REPO_REF}/${APP_FILE}" -o "$TMP_FILE"
[[ -s "$TMP_FILE" ]] || die "Downloaded application file is empty."

info "Validating downloaded Python source..."
python3 -m py_compile "$TMP_FILE"
DOWNLOADED_VERSION="$(python3 "$TMP_FILE" --version 2>&1)"
[[ "$DOWNLOADED_VERSION" == *"MISTAH NEYMAR SUPER SCRIPT"* ]] || die "Downloaded file did not report the expected application identity."
ok "Source validation passed: ${DOWNLOADED_VERSION}"

# Keep a timestamped rollback copy; never overwrite the only previous backup.
if [[ -f "${INSTALL_DIR}/${APP_FILE}" ]]; then
  STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
  PREVIOUS_FILE="${BACKUP_DIR}/${APP_FILE}.${STAMP}.bak"
  cp -a "${INSTALL_DIR}/${APP_FILE}" "$PREVIOUS_FILE"
  chmod 0600 "$PREVIOUS_FILE"
  HAD_PREVIOUS=1
  ok "Previous application saved to ${PREVIOUS_FILE}"
fi

STAGED_FILE="$(mktemp "${INSTALL_DIR}/.${APP_FILE}.install.XXXXXX")"
install -o root -g root -m 0750 "$TMP_FILE" "$STAGED_FILE"
mv -f "$STAGED_FILE" "${INSTALL_DIR}/${APP_FILE}"
STAGED_FILE=""
rm -f "$TMP_FILE"
TMP_FILE=""
INSTALL_CHANGED=1

info "Installing command launcher..."
cat > "$BIN_FILE" <<'LAUNCHER'
#!/usr/bin/env bash
set -Eeuo pipefail
APP="/opt/mistah-neymar-super-script/MISTAH_NEYMAR_SUPER_SCRIPT.py"
# The application is intentionally root-readable only (mode 0750).
# Escalate before checking readability so ordinary users are not told it is missing.
if [[ "${EUID}" -ne 0 ]]; then
  exec sudo "$0" "$@"
fi
if [[ ! -r "$APP" ]]; then
  echo "MISTAH NEYMAR SUPER SCRIPT is not installed at $APP" >&2
  exit 1
fi
exec python3 "$APP" "$@"
LAUNCHER
chmod 0755 "$BIN_FILE"

if [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null 2>&1; then
  systemctl enable --now vnstat 2>/dev/null || warn "Could not enable vnStat; start it manually if required."
  systemctl enable --now cron 2>/dev/null || warn "Could not enable cron; scheduled tasks may need manual activation."
  systemctl enable --now nginx 2>/dev/null || warn "Could not enable Nginx; domain reverse-proxy features need it running."
else
  warn "Skipping service activation because systemd is unavailable."
fi

info "Running the application's health check..."
set +e
python3 "${INSTALL_DIR}/${APP_FILE}" --check
CHECK_RC=$?
set -e
[[ "$CHECK_RC" -eq 0 ]] || die "Health check failed (exit ${CHECK_RC}); the previous application will be restored."

# Exercise the installed launcher itself as root, not only the Python source.
LAUNCHER_VERSION="$("$BIN_FILE" --version 2>&1)" || die "Installed launcher smoke test failed."
[[ "$LAUNCHER_VERSION" == *"MISTAH NEYMAR SUPER SCRIPT"* ]] || die "Launcher returned an unexpected application identity."
ok "Launcher smoke test passed: ${LAUNCHER_VERSION}"

rm -rf "${INSTALL_DIR}/__pycache__"
INSTALL_CHANGED=0
ok "Application health check passed."

echo
echo '============================================================'
echo -e "${GREEN}MISTAH NEYMAR SUPER SCRIPT INSTALLATION COMPLETED${RESET}"
echo "Application : ${INSTALL_DIR}/${APP_FILE}"
echo "Command     : ${BIN_FILE}"
echo "Version     : ${DOWNLOADED_VERSION}"
echo "Git ref     : ${REPO_REF}"
echo "Platform    : ${PRETTY_NAME:-${ID:-Linux}}"
echo '============================================================'
echo "Start the dashboard with: sudo mistah-neymar"
echo "Run diagnostics with:     sudo mistah-neymar --check"
