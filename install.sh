#!/usr/bin/env bash
set -Eeuo pipefail

# MISTAH NEYMAR SUPER SCRIPT installer
# Primary target: Ubuntu 24.04 LTS. Debian 12+ is supported on a best-effort basis (systemd VPS).

APP_NAME="MISTAH NEYMAR SUPER SCRIPT"
APP_VERSION="3.0-dev"
INSTALL_DIR="/opt/mistah-neymar-super-script"
APP_FILE="MISTAH_NEYMAR_SUPER_SCRIPT.py"
BIN_FILE="/usr/local/bin/mistah-neymar"
REPO_URL="https://raw.githubusercontent.com/MRNEYMAR/mistah-neymar-super-script"
REPO_REF="${MISTAH_NEYMAR_REF:-main}"

RED='\033[0;31m'; GREEN='\033[0;32m'; BLUE='\033[0;34m'; YELLOW='\033[0;33m'; RESET='\033[0m'
info(){ echo -e "${BLUE}[MISTAH NEYMAR]${RESET} $*"; }
ok(){ echo -e "${GREEN}[ OK ]${RESET} $*"; }
warn(){ echo -e "${YELLOW}[WARN]${RESET} $*"; }
die(){ echo -e "${RED}[ERROR]${RESET} $*" >&2; exit 1; }
[[ "$REPO_REF" =~ ^[A-Za-z0-9._/-]+$ && "$REPO_REF" != *".."* ]] || die "Invalid MISTAH_NEYMAR_REF value."

trap 'rc=$?; echo -e "${RED}[ERROR] Installer stopped at line ${LINENO} (exit ${rc}).${RESET}" >&2; exit "$rc"' ERR

clear || true
echo '============================================================'
echo '                 MISTAH NEYMAR SUPER SCRIPT INSTALLER'
echo '============================================================'

[[ "${EUID}" -eq 0 ]] || die "Run with sudo: sudo ./install.sh"
command -v apt-get >/dev/null 2>&1 || die "This installer supports Ubuntu/Debian systems using apt."
[[ -r /etc/os-release ]] || die "Cannot identify this Linux distribution."
# shellcheck disable=SC1091
. /etc/os-release
case "${ID:-}" in\n  ubuntu)\n    [[ "${VERSION_ID:-}" == "24.04" ]] || warn "Ubuntu ${VERSION_ID:-unknown} detected; Ubuntu 24.04 LTS is the primary tested target."\n    ;;\n  debian)\n    warn "Debian is supported on a best-effort basis; Ubuntu 24.04 LTS is recommended."\n    ;;\n  *) die "Unsupported distribution: ${ID:-unknown}. Ubuntu 24.04 LTS or Debian is required." ;;\nesac\n[[ -d /run/systemd/system ]] || warn "systemd is not running; automatic service activation may not work."

info "Checking system and package manager..."
command -v systemctl >/dev/null 2>&1 || warn "systemctl is not currently in PATH; this VPS may not use systemd."

info "Updating package lists..."
export DEBIAN_FRONTEND=noninteractive
apt-get update

info "Installing required system tools and supported optional utilities..."
apt-get install -y --no-install-recommends \
  python3 curl ca-certificates passwd procps iproute2 systemd cron \
  iptables ufw vnstat openssl qrencode nginx certbot python3-certbot-nginx

command -v python3 >/dev/null 2>&1 || die "Python 3 installation failed."
PY_VERSION="$(python3 -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3,8) else 1)' \
  || die "Python 3.8 or newer is required; found ${PY_VERSION}."

info "Creating application and data directories..."
install -d -o root -g root -m 0755 "$INSTALL_DIR"
install -d -o root -g root -m 0700 /etc/veltrix
install -d -o root -g root -m 0700 /etc/veltrix/certs
install -d -o root -g root -m 0700 /var/backups/veltrix

TMP_FILE="$(mktemp "${INSTALL_DIR}/.${APP_FILE}.XXXXXX")"
cleanup(){
  if [[ -n "${TMP_FILE:-}" && -f "$TMP_FILE" ]]; then
    rm -f "$TMP_FILE"
  fi
}
trap cleanup EXIT

info "Downloading ${APP_NAME} application from the configured GitHub repository..."
curl --fail --location --silent --show-error --retry 3 --retry-delay 2 \
  "${REPO_URL}/${REPO_REF}/${APP_FILE}" -o "$TMP_FILE"
[[ -s "$TMP_FILE" ]] || die "Downloaded application file is empty."

info "Validating the downloaded application..."
python3 -m py_compile "$TMP_FILE"

# Preserve the previous installed copy before replacing it.
if [[ -f "${INSTALL_DIR}/${APP_FILE}" ]]; then
  cp -a "${INSTALL_DIR}/${APP_FILE}" "${INSTALL_DIR}/${APP_FILE}.previous"
  chmod 0640 "${INSTALL_DIR}/${APP_FILE}.previous"
fi
install -o root -g root -m 0750 "$TMP_FILE" "${INSTALL_DIR}/${APP_FILE}"
rm -f "$TMP_FILE"
TMP_FILE=""

info "Creating the mistah-neymar command..."
cat > "$BIN_FILE" <<'LAUNCHER'
#!/usr/bin/env bash
set -Eeuo pipefail
APP="/opt/mistah-neymar-super-script/MISTAH_NEYMAR_SUPER_SCRIPT.py"
if [[ ! -r "$APP" ]]; then
  echo "MISTAH NEYMAR SUPER SCRIPT is not installed at $APP" >&2
  exit 1
fi
if [[ "${EUID}" -ne 0 ]]; then
  exec sudo python3 "$APP" "$@"
else
  exec python3 "$APP" "$@"
fi
LAUNCHER
chmod 0755 "$BIN_FILE"

# Ensure the traffic database service is enabled where systemd is available.
if command -v systemctl >/dev/null 2>&1; then
  systemctl enable --now vnstat 2>/dev/null || warn "Could not enable vnStat automatically; it can be started manually."
  systemctl enable --now cron 2>/dev/null || warn "Could not enable cron automatically; scheduled tasks may need manual activation."\n  systemctl enable --now nginx 2>/dev/null || warn "Could not enable Nginx automatically; domain reverse-proxy features will need Nginx started manually."
fi

info "Running the application's built-in installation health check..."
set +e
python3 "${INSTALL_DIR}/${APP_FILE}" --check
CHECK_RC=$?
set -e
if [[ "$CHECK_RC" -ne 0 ]]; then
  die "The application was installed, but its health check reported missing required tools or a system issue. Review the messages above before using it."
fi

# Remove bytecode cache created by the syntax check; the source remains installed.
rm -rf "${INSTALL_DIR}/__pycache__"

echo
echo '============================================================'
echo -e "${GREEN}MISTAH NEYMAR SUPER SCRIPT INSTALLATION COMPLETED${RESET}"
echo "Application : ${INSTALL_DIR}/${APP_FILE}"
echo "Command     : mistah-neymar"
echo "Version     : ${APP_VERSION}"\necho "Git ref     : ${REPO_REF}"\necho "Platform    : ${PRETTY_NAME:-${ID:-Linux}}"
echo '============================================================'
echo "Start the dashboard with: sudo mistah-neymar"
echo "Run diagnostics with:     sudo mistah-neymar --check"
