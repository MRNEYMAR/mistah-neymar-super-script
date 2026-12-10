#!/usr/bin/env bash
# MISTAH NEYMAR Alpha-6 legacy replacement preparation.
# Makes a protected rollback archive, then removes only the retired web/proxy stack.
set -Eeuo pipefail
IFS=$'\n\t'
umask 077

fail() { printf 'MISTAH NEYMAR replacement: %s\n' "$*" >&2; exit 1; }
[[ ${EUID} -eq 0 ]] || fail "Run as root: sudo bash replace-legacy.sh"
[[ -r /dev/tty ]] || fail "Run from an interactive terminal."

[[ -r /etc/os-release ]] || fail "Cannot identify this operating system."
. /etc/os-release
[[ "${ID:-}:${VERSION_ID:-}" == "ubuntu:24.04" ]] ||
  fail "This replacement preparation is intended only for Ubuntu 24.04."

SSHD_PORT="$(/usr/sbin/sshd -T 2>/dev/null | awk '$1=="port"{print $2; exit}')"
[[ "${SSHD_PORT:-}" =~ ^[0-9]+$ ]] || fail "Could not determine the effective SSH port."
systemctl is-active --quiet ssh.service || systemctl is-active --quiet ssh.socket ||
  fail "The existing SSH service/socket is not active; refusing to continue."
ss -H -lnt | awk -v p=":${SSHD_PORT}" '$4 ~ p"$" {found=1} END{exit !found}' ||
  fail "The effective SSH port ${SSHD_PORT} is not listening; refusing to continue."

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
BACKUP_DIR="/root/mistah-neymar-alpha6-migration"
BACKUP="${BACKUP_DIR}/legacy-stack-${STAMP}.tar.gz"
install -d -m 0700 "$BACKUP_DIR"

PATHS=()
for p in \
  etc/nginx etc/veltrix etc/mistah-neymar \
  etc/systemd/system/xray.service etc/systemd/system/xray@.service \
  etc/systemd/system/mistah-neymar-sshws.service \
  etc/letsencrypt etc/motd etc/cron.d/veltrix \
  usr/local/bin/xray usr/local/bin/mistah-neymar usr/local/bin/mistah_neymar usr/local/bin/menu \
  usr/local/etc/xray usr/local/share/xray var/lib/xray home/xray \
  opt/mistah-neymar opt/mistah-neymar-super-script \
  var/lib/mistah-neymar var/backups/mistah-neymar root/mistah-neymar-backups; do
  [[ -e "/$p" || -L "/$p" ]] && PATHS+=("$p")
done
(("${#PATHS[@]}" > 0)) || fail "No legacy paths were found to back up."
tar --numeric-owner --acls --xattrs -czpf "$BACKUP" -C / "${PATHS[@]}"
chmod 0600 "$BACKUP"
tar -tzf "$BACKUP" >/dev/null || fail "Backup archive verification failed."
echo "Verified backup: $BACKUP"

cat <<EOF

This will replace the retired VELTRIX-era web/proxy stack with the MISTAH NEYMAR Alpha-6 layout.

It will:
  - Stop the old Nginx, Xray and SSH-WebSocket relay services.
  - Remove the old Nginx package/configuration and Xray binary/configuration.
  - Remove old MISTAH NEYMAR/VELTRIX app wrappers and data directories after backup.
  - Remove the old Xray service account so Alpha-6 can create its managed account.
  - Leave OpenSSH configuration, port ${SSHD_PORT}, Linux SSH accounts, provider firewall,
    DNS records, and Let's Encrypt certificates untouched.

A protected rollback archive has been created above.
EOF
read -r -p "Type REPLACE LEGACY to continue: " CONFIRM </dev/tty
[[ "$CONFIRM" == "REPLACE LEGACY" ]] || fail "Cancelled. No services or files were changed."

for unit in mistah-neymar-sshws.service xray.service xray@.service nginx.service; do
  systemctl stop "$unit" >/dev/null 2>&1 || true
  systemctl disable "$unit" >/dev/null 2>&1 || true
done

# Remove only known legacy service definitions; never touch ssh.service or ssh.socket.
rm -f /etc/systemd/system/mistah-neymar-sshws.service \
      /etc/systemd/system/xray.service /etc/systemd/system/xray@.service
systemctl daemon-reload

# Purge installed Nginx packages only after their full configuration was archived.
mapfile -t NGINX_PACKAGES < <(dpkg-query -W -f='${binary:Package}\n' 'nginx*' 2>/dev/null || true)
if (("${#NGINX_PACKAGES[@]}" > 0)); then
  DEBIAN_FRONTEND=noninteractive apt-get purge -y "${NGINX_PACKAGES[@]}"
fi

rm -rf -- /etc/nginx /etc/veltrix /etc/mistah-neymar \
  /etc/cron.d/veltrix \
  /usr/local/etc/xray /usr/local/share/xray /var/lib/xray \
  /opt/mistah-neymar /opt/mistah-neymar-super-script \
  /var/lib/mistah-neymar /var/backups/mistah-neymar
rm -f -- /usr/local/bin/xray /usr/local/bin/mistah-neymar \
  /usr/local/bin/mistah_neymar /usr/local/bin/menu

# The old Xray service account is retired; Alpha-6 will create its own managed account.
if id xray >/dev/null 2>&1; then
  pgrep -u xray >/dev/null 2>&1 && fail "An xray process is still running; backup is safe, but account removal was stopped."
  userdel --remove xray >/dev/null 2>&1 || userdel xray
fi
if getent group xray >/dev/null 2>&1; then groupdel xray || true; fi

systemctl daemon-reload
systemctl reset-failed

# Confirm that the admin SSH path survived and the ports Alpha-6 needs are free.
systemctl is-active --quiet ssh.service || systemctl is-active --quiet ssh.socket ||
  fail "SSH service/socket is no longer active. Restore from $BACKUP before proceeding."
ss -H -lnt | awk -v p=":${SSHD_PORT}" '$4 ~ p"$" {found=1} END{exit !found}' ||
  fail "SSH port ${SSHD_PORT} is no longer listening. Restore from $BACKUP."
for port in 80 443 10001 10002 10085; do
  if ss -H -lnt | awk -v p=":${port}" '$4 ~ p"$" {found=1} END{exit !found}'; then
    fail "TCP port $port remains occupied. Inspect with: sudo ss -lntp. Backup: $BACKUP"
  fi
done

echo
echo "Legacy replacement preparation completed."
echo "SSH remains active on port ${SSHD_PORT}."
echo "Backup: $BACKUP"
echo "Next: run the MISTAH NEYMAR Alpha-6 quick installer from the same development branch."
echo "No Alpha-6 services have been installed yet."
