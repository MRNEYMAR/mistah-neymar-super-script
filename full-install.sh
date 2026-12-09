#!/usr/bin/env bash
# MISTAH NEYMAR SUPER SCRIPT — full VPS bootstrap for Ubuntu 24.04
set -Eeuo pipefail
umask 077
APP="MISTAH NEYMAR SUPER SCRIPT"
REPO="https://raw.githubusercontent.com/MRNEYMAR/mistah-neymar-super-script"
REF="${MISTAH_NEYMAR_REF:-main}"
BASE="/opt/mistah-neymar-super-script"
DATA="/etc/veltrix"
BACKUPS="/var/backups/veltrix"
DOMAIN="${1:-}"
TMP="$(mktemp -d)"
NGINX_WAS_ACTIVE=0
cleanup(){
  rc=$?
  rm -rf "$TMP"
  if [[ "$rc" -ne 0 && "$NGINX_WAS_ACTIVE" -eq 1 ]] && ! systemctl is-active --quiet mistah-neymar-sshws 2>/dev/null; then
    systemctl start nginx 2>/dev/null || true
  fi
  exit "$rc"
}
trap cleanup EXIT
fail(){ echo "[ERROR] $*" >&2; exit 1; }
info(){ echo "[MISTAH NEYMAR] $*"; }
[[ $EUID -eq 0 ]] || fail "Run with sudo: sudo ./full-install.sh"
[[ -r /dev/tty ]] || fail "Run this from JuiceSSH or Termius interactive terminal."
[[ -r /etc/os-release ]] || fail "Cannot identify OS."
. /etc/os-release
[[ "${ID:-}" == ubuntu && "${VERSION_ID:-}" == 24.04 ]] || fail "This full installer targets Ubuntu 24.04 LTS."
command -v systemctl >/dev/null && systemctl is-system-running >/dev/null 2>&1 || true
[[ -d /run/systemd/system ]] || fail "systemd is required."
if [[ -z "$DOMAIN" ]]; then read -r -p "Enter your domain (e.g. vpn.example.com): " DOMAIN </dev/tty; fi
DOMAIN="${DOMAIN,,}"
[[ "$DOMAIN" =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)+$ ]] || fail "Invalid domain name."
echo
echo "MISTAH NEYMAR full setup"
echo "Domain: $DOMAIN"
echo "This configures SSH-over-HTTP on TCP 80 and TLS proxy services on TCP 443."
echo "Existing SSH accounts and sshd settings are preserved. Existing Xray config or a conflicting Nginx domain site causes a safe stop."
read -r -p "Type YES to continue: " answer </dev/tty
[[ "$answer" == YES ]] || fail "Cancelled."
info "Checking DNS and SSH service..."
getent ahosts "$DOMAIN" >/dev/null || fail "$DOMAIN has no resolvable DNS record. Point its A record to this VPS first."
SSHD_PORT="$(sshd -T 2>/dev/null | awk '$1=="port"{port=$2} END{print port}')"
SSHD_PORT="${SSHD_PORT:-22}"
[[ "$SSHD_PORT" =~ ^[0-9]+$ ]] || fail "Could not determine effective sshd port."
ss -lnt | awk '{print $4}' | grep -Eq "[:.]$SSHD_PORT$" || fail "sshd is not listening on TCP $SSHD_PORT."
if [[ -e /usr/local/etc/xray/config.json || -e /etc/xray/config.json ]]; then
  fail "An Xray configuration already exists. Back it up and reconcile it through the dashboard; this installer will not overwrite it."
fi
if nginx -T 2>/dev/null | grep -Eq "server_name[[:space:]].*\b$DOMAIN\b"; then
  fail "Nginx already has a server block for $DOMAIN. Resolve it through the dashboard before full setup."
fi
info "Installing prerequisites and application..."
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends python3 curl ca-certificates openssl nginx certbot iproute2 unzip
install -d -m 0755 "$BASE"
install -d -m 0700 "$DATA" "$BACKUPS"
curl -fsSL --retry 3 "$REPO/$REF/install.sh" -o "$TMP/app-install.sh"
bash "$TMP/app-install.sh"
info "Checking port 80 availability for initial Let's Encrypt validation..."
if systemctl is-active --quiet nginx; then NGINX_WAS_ACTIVE=1; fi
if ss -lnt | awk '{print $4}' | grep -Eq '(:|\])80$'; then
  systemctl stop nginx
fi
if ss -lnt | awk '{print $4}' | grep -Eq '(:|\])80$'; then fail "TCP 80 is still occupied. No relay was installed."; fi
info "Requesting Let's Encrypt certificate..."
certbot certonly --standalone --non-interactive --agree-tos --register-unsafely-without-email --preferred-challenges http -d "$DOMAIN"
CERT="/etc/letsencrypt/live/$DOMAIN/fullchain.pem"
KEY="/etc/letsencrypt/live/$DOMAIN/privkey.pem"
[[ -s "$CERT" && -s "$KEY" ]] || fail "Certificate issuance did not produce certificate and key."
info "Installing Xray core..."
curl -fsSL --retry 3 https://github.com/XTLS/Xray-install/raw/main/install-release.sh -o "$TMP/xray-install.sh"
bash "$TMP/xray-install.sh" install
XRAY="$(command -v xray || true)"
[[ -n "$XRAY" ]] || XRAY="/usr/local/bin/xray"
[[ -x "$XRAY" ]] || fail "Xray binary was not installed."
XRAY_CFG="/usr/local/etc/xray/config.json"
install -d -m 0750 /usr/local/etc/xray
SS_PASS="$(openssl rand -hex 16)"
cat > "$TMP/xray.json" <<JSON
{
  "log":{"loglevel":"warning"},
  "api":{"tag":"api","services":["HandlerService","LoggerService","StatsService"]},
  "stats":{},
  "policy":{"levels":{"0":{"statsUserUplink":true,"statsUserDownlink":true}},"system":{"statsInboundUplink":true,"statsInboundDownlink":true}},
  "inbounds":[
    {"tag":"api-in","listen":"127.0.0.1","port":10085,"protocol":" dokodemo-door","settings":{"address":"127.0.0.1"}," Sniffing":{}},
    {"tag":"vless-ws","listen":"127.0.0.1","port":10001,"protocol":"vless","settings":{"clients":[],"decryption":"none"},"streamSettings":{"network":"ws","wsSettings":{"path":"/vless"}}},
    {"tag":"trojan-ws","listen":"127.0.0.1","port":10002,"protocol":"trojan","settings":{"clients":[]},"streamSettings":{"network":"ws","wsSettings":{"path":"/trojan-ws"}}},
    {"tag":"vmess-ws","listen":"127.0.0.1","port":10003,"protocol":"vmess","settings":{"clients":[]},"streamSettings":{"network":"ws","wsSettings":{"path":"/vmess"}}},
    {"tag":"shadowsocks","listen":"0.0.0.0","port":8388,"protocol":"shadowsocks","settings":{"method":"aes-128-gcm","password":"$SS_PASS","network":"tcp,udp"}}
  ],
  "outbounds":[{"protocol":"freedom","tag":"direct"},{"protocol":"blackhole","tag":"block"}],
  "routing":{"rules":[{"type":"field","inboundTag":["api-in"],"outboundTag":"api"}]}
}
JSON
# Correct Xray API inbound schema and validate before activation.
python3 - "$TMP/xray.json" <<'PY'
import json,sys
p=sys.argv[1]
d=json.load(open(p))
d["inbounds"][0]={"tag":"api-in","listen":"127.0.0.1","port":10085,"protocol":"dokodemo-door","settings":{"address":"127.0.0.1"}}
json.dump(d,open(p,"w"),indent=2)
PY
"$XRAY" run -test -config "$TMP/xray.json"
cp -a "$XRAY_CFG" "$BACKUPS/xray-config.pre-mistah-neymar.$(date -u +%Y%m%dT%H%M%SZ).json" 2>/dev/null || true
install -o root -g xray -m 0640 "$TMP/xray.json" "$XRAY_CFG" 2>/dev/null || install -o root -g root -m 0640 "$TMP/xray.json" "$XRAY_CFG"
systemctl enable --now xray
info "Installing SSH HTTP Custom relay..."
id mn-ws >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin mn-ws
install -o root -g root -m 0755 "$REPO/$REF/ssh_http_proxy.py" "$BASE/ssh_http_proxy.py" 2>/dev/null || true
# Fetch the relay from the repository path; validate it before installing.
curl -fsSL "$REPO/$REF/ssh_http_proxy.py" -o "$TMP/ssh_http_proxy.py"
python3 -m py_compile "$TMP/ssh_http_proxy.py"
install -o root -g root -m 0755 "$TMP/ssh_http_proxy.py" "$BASE/ssh_http_proxy.py"
cat > /etc/systemd/system/mistah-neymar-sshws.service <<UNIT
[Unit]
Description=MISTAH NEYMAR SSH over HTTP WebSocket relay
After=network-online.target ssh.service
Wants=network-online.target
[Service]
Type=simple
User=mn-ws
Group=mn-ws
ExecStart=/usr/bin/python3 $BASE/ssh_http_proxy.py --port 80 --ssh-port $SSHD_PORT
Restart=on-failure
RestartSec=2
UMask=0077
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=strict
ProtectHome=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictSUIDSGID=true
LockPersonality=true
RestrictAddressFamilies=AF_INET AF_INET6
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
AmbientCapabilities=CAP_NET_BIND_SERVICE
[Install]
WantedBy=multi-user.target
UNIT
cat > "$TMP/nginx.conf" <<NGINX
map \$http_upgrade \$mn_connection_upgrade { default upgrade; '' close; }
server {
 listen 443 ssl;
 listen [::]:443 ssl;
 server_name $DOMAIN;
 ssl_certificate $CERT;
 ssl_certificate_key $KEY;
 ssl_protocols TLSv1.2 TLSv1.3;
 location = /vless { proxy_pass http://127.0.0.1:10001; include /etc/nginx/proxy_params; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$mn_connection_upgrade; proxy_read_timeout 1d; proxy_buffering off; }
 location = /trojan-ws { proxy_pass http://127.0.0.1:10002; include /etc/nginx/proxy_params; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$mn_connection_upgrade; proxy_read_timeout 1d; proxy_buffering off; }
 location = /vmess { proxy_pass http://127.0.0.1:10003; include /etc/nginx/proxy_params; proxy_http_version 1.1; proxy_set_header Upgrade \$http_upgrade; proxy_set_header Connection \$mn_connection_upgrade; proxy_read_timeout 1d; proxy_buffering off; }
 location / { return 404; }
}
NGINX
install -m 0644 "$TMP/nginx.conf" "/etc/nginx/sites-available/mistah-neymar-$DOMAIN.conf"
ln -sfn "/etc/nginx/sites-available/mistah-neymar-$DOMAIN.conf" "/etc/nginx/sites-enabled/mistah-neymar-$DOMAIN.conf"
if [[ -L /etc/nginx/sites-enabled/default || -f /etc/nginx/sites-enabled/default ]]; then
  install -d -m 0700 "$BACKUPS/nginx-pre-mistah-neymar"
  cp -a /etc/nginx/sites-enabled/default "$BACKUPS/nginx-pre-mistah-neymar/default.$(date -u +%Y%m%dT%H%M%SZ)"
  rm -f /etc/nginx/sites-enabled/default
fi
nginx -t
systemctl enable --now nginx
systemctl reload nginx
systemctl enable --now mistah-neymar-sshws
# Certbot standalone renewal briefly pauses SSH-over-HTTP on port 80.
install -d -m 0755 /etc/letsencrypt/renewal-hooks/pre /etc/letsencrypt/renewal-hooks/post
cat > /etc/letsencrypt/renewal-hooks/pre/mistah-neymar-stop-sshws <<'HOOK'
#!/usr/bin/env bash
set -eu
if systemctl is-active --quiet mistah-neymar-sshws; then
  install -d -m 0700 /run/mistah-neymar
  touch /run/mistah-neymar/sshws-was-active
  systemctl stop mistah-neymar-sshws
fi
HOOK
cat > /etc/letsencrypt/renewal-hooks/post/mistah-neymar-start-sshws <<'HOOK'
#!/usr/bin/env bash
set -eu
if [[ -e /run/mistah-neymar/sshws-was-active ]]; then
  rm -f /run/mistah-neymar/sshws-was-active
  systemctl start mistah-neymar-sshws
fi
HOOK
chmod 0755 /etc/letsencrypt/renewal-hooks/pre/mistah-neymar-stop-sshws /etc/letsencrypt/renewal-hooks/post/mistah-neymar-start-sshws
systemctl enable --now certbot.timer
# Store a minimal domain record without replacing other existing domains.
python3 - "$DATA/domains.json" "$DOMAIN" <<'PY'
import json,os,sys,tempfile,datetime
p,d=sys.argv[1:]
try:
 x=json.load(open(p))
except Exception:
 x={"primary":"","domains":[],"services":{}}
if d not in x.setdefault("domains",[]): x["domains"].append(d)
if not x.get("primary"): x["primary"]=d
x.setdefault("services",{})
x["services"].update({"vless:vless-ws":d,"trojan:trojan-ws":d,"vmess:vmess-ws":d})
x["updated_at"]=datetime.datetime.now().isoformat(timespec="seconds")
fd,t=tempfile.mkstemp(dir=os.path.dirname(p))
with os.fdopen(fd,"w") as f: json.dump(x,f,indent=2); f.write("\n")
os.chmod(t,0o600); os.replace(t,p)
PY
info "Running service checks..."
systemctl is-active --quiet xray || fail "Xray is not active."
systemctl is-active --quiet nginx || fail "Nginx is not active."
systemctl is-active --quiet mistah-neymar-sshws || fail "SSH-WS relay is not active."
ss -lnt | grep -Eq '[:.]80[[:space:]]' || fail "SSH-WS port 80 is not listening."
ss -lnt | grep -Eq '[:.]443[[:space:]]' || fail "Nginx TLS port 443 is not listening."
ss -lnt | grep -q '127.0.0.1:10001' || fail "VLESS loopback listener is missing."
ss -lnt | grep -q '127.0.0.1:10002' || fail "Trojan loopback listener is missing."
ss -lnt | grep -q '127.0.0.1:10003' || fail "VMess loopback listener is missing."
cat > "$DATA/full-setup.json" <<EOF
{"domain":"$DOMAIN","ssh_port":$SSHD_PORT,"ssh_http_port":80,"tls_port":443,"vless_ws_port":10001,"trojan_ws_port":10002,"vmess_ws_port":10003,"shadowsocks_port":8388,"shadowsocks_method":"aes-128-gcm","shadowsocks_password":"$SS_PASS","installed_at":"$(date -u +%FT%TZ)"}
EOF
chmod 0600 "$DATA/full-setup.json"
echo
echo "============================================================"
echo "MISTAH NEYMAR FULL SETUP COMPLETED"
echo "Domain: $DOMAIN"
echo "SSH HTTP Custom: $DOMAIN:80 (use your Linux SSH username/password)"
echo "VLESS WS TLS: $DOMAIN:443 path /vless"
echo "Trojan WS TLS: $DOMAIN:443 path /trojan-ws"
echo "VMess WS TLS: $DOMAIN:443 path /vmess"
echo "Shadowsocks: $DOMAIN:8388 (credentials stored in $DATA/full-setup.json)"
echo
echo "Open dashboard: sudo mistah-neymar"
echo "Check services: sudo mistah-neymar --check"
echo "NOTE: create protocol accounts in the dashboard before importing client profiles."
echo "============================================================"
