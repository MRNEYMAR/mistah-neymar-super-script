#!/usr/bin/env bash
# MISTAH NEYMAR — read-only live VPS repair audit
# This script does not install packages, edit files, restart services, or change firewall rules.
set -Eeuo pipefail
umask 077

[[ "${EUID}" -eq 0 ]] || { echo "Run as root: sudo bash repair-audit.sh" >&2; exit 1; }
OUT="${1:-/root/mistah-neymar-repair-audit-$(date -u +%Y%m%dT%H%M%SZ).txt}"
TMP="$(mktemp)"
trap 'rm -f "$TMP"' EXIT
exec > >(tee "$TMP") 2>&1

section(){ printf '\n===== %s =====\n' "$1"; }
run(){ printf '\n$'; printf ' %q' "$@"; printf '\n'; "$@" 2>&1 || printf '[command returned %s]\n' "$?"; }

section "IDENTITY"
date -u
hostnamectl 2>/dev/null || hostname
cat /etc/os-release 2>/dev/null | grep -E '^(PRETTY_NAME|VERSION_ID|ID)=' || true
uname -a
printf 'Uptime: '; uptime -p 2>/dev/null || true
printf 'Disk: '; df -h / /opt 2>/dev/null | tail -n +2 || true
printf 'Memory: '; free -h 2>/dev/null | awk '/Mem:/ {print $3 " used / " $2 " total"}' || true

section "SSH SAFETY"
SSHD_PORT="$(sshd -T 2>/dev/null | awk '$1=="port"{p=$2} END{print p}' || true)"
printf 'Effective sshd port: %s\n' "${SSHD_PORT:-unknown}"
systemctl is-active ssh 2>/dev/null || true
systemctl is-active sshd 2>/dev/null || true
ss -lntp 2>/dev/null | awk 'NR==1 || /sshd/ || /:22[[:space:]]/'

section "LISTENING PORTS"
ss -lntup 2>/dev/null || true

section "RELEVANT SERVICES"
for svc in xray nginx certbot.timer vnstat cron mariadb mysql mistah-neymar-sshws; do
  printf '%-28s' "$svc"
  systemctl is-active "$svc" 2>/dev/null || true
done
systemctl --no-pager --full --type=service --state=failed 2>/dev/null || true

section "NGINX VALIDATION AND DOMAIN NAMES"
if command -v nginx >/dev/null 2>&1; then
  nginx -t 2>&1 || true
  nginx -T 2>/dev/null | awk '/^[[:space:]]*server_name[[:space:]]/ {print}' | sort -u | head -n 80
else
  echo "nginx binary not found"
fi

section "XRAY VALIDATION"
XRAY="$(command -v xray 2>/dev/null || true)"
[[ -n "$XRAY" ]] || [[ ! -x /usr/local/bin/xray ]] || XRAY=/usr/local/bin/xray
if [[ -n "$XRAY" ]]; then
  "$XRAY" version 2>&1 | head -n 3 || true
  for cfg in /usr/local/etc/xray/config.json /etc/xray/config.json; do
    if [[ -f "$cfg" ]]; then
      echo "Config exists: $cfg"
      "$XRAY" run -test -config "$cfg" 2>&1 || true
      python3 - "$cfg" <<'PY'
import json,sys
try:
 d=json.load(open(sys.argv[1]))
 for i,x in enumerate(d.get("inbounds",[])):
  print("inbound[%d]: tag=%s protocol=%s listen=%s port=%s network=%s" % (
   i,x.get("tag",""),x.get("protocol",""),x.get("listen","0.0.0.0"),
   x.get("port",""),x.get("streamSettings",{}).get("network","tcp")))
except Exception as e:
 print("Could not summarize Xray JSON:",type(e).__name__,str(e))
PY
    fi
  done
else
  echo "Xray binary not found"
fi

section "DOMAIN REGISTRY (NAMES ONLY)"
for f in /etc/veltrix/domains.json /etc/mistah-neymar/domains.json; do
  if [[ -f "$f" ]]; then
    echo "Registry: $f"
    python3 - "$f" <<'PY'
import json,sys
try:
 d=json.load(open(sys.argv[1]))
 print("primary:",d.get("primary",""))
 print("domains:",", ".join(str(x) for x in d.get("domains",[])))
 print("service assignments:",len(d.get("services",{})))
except Exception as e: print("Registry parse error:",type(e).__name__)
PY
  fi
done

section "FIREWALL STATUS (NO RULE DUMP)"
if command -v ufw >/dev/null 2>&1; then ufw status 2>&1 | head -n 12; fi
if command -v nft >/dev/null 2>&1; then nft list tables 2>&1 | head -n 30; fi
if command -v iptables >/dev/null 2>&1; then iptables -S 2>/dev/null | head -n 20 || true; fi

section "CERTIFICATE SUMMARY"
if command -v certbot >/dev/null 2>&1; then
  certbot certificates 2>&1 | grep -E '^(  Certificate Name:|    Domains:|    Expiry Date:|    Certificate Path:)' || true
else
  echo "Certbot not installed"
fi

section "RECENT SERVICE LOG ERRORS"
for svc in xray nginx mistah-neymar-sshws; do
  echo "--- $svc ---"
  journalctl -u "$svc" -n 20 --no-pager -o short-iso 2>/dev/null | tail -n 20 || true
done

section "END"
echo "This report is read-only. It intentionally excludes account passwords, UUIDs, API tokens, private keys, and full firewall rules."
cp "$TMP" "$OUT"
chmod 0600 "$OUT"
echo "Audit report saved to: $OUT"
