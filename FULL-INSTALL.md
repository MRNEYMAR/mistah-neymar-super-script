# MISTAH NEYMAR full VPS installer

This is the interactive, one-time server bootstrap for Ubuntu 24.04 LTS. It is separate from `install.sh`:

- `install.sh` updates the MISTAH NEYMAR dashboard application and preserves server data.
- `full-install.sh` provisions a fresh proxy stack: SSH-over-HTTP relay on TCP 80, Nginx TLS on TCP 443, Xray VLESS/VMess/Trojan WebSocket inbounds, and a Shadowsocks inbound on TCP/UDP 8388.

## Run from JuiceSSH or Termius

Connect to the VPS, become root, then run:

```bash
sudo -i
wget -O full-install.sh "https://raw.githubusercontent.com/MRNEYMAR/mistah-neymar-super-script/feature/alpha6-style-full-installer/full-install.sh"
chmod +x full-install.sh
./full-install.sh
```

Enter the domain when prompted and type `YES` at the confirmation prompt. The domain must already resolve to this VPS, and inbound TCP 80 and 443 must be allowed by the VPS provider firewall. The script does not change provider firewall policy.

## Network layout

| Service | Public listener | Backend |
|---|---:|---|
| SSH over HTTP / HTTP Custom-style payload | TCP 80 | Existing local OpenSSH port |
| VLESS WebSocket + TLS | TCP 443, path `/vless` | Xray `127.0.0.1:10001` |
| Trojan WebSocket + TLS | TCP 443, path `/trojan-ws` | Xray `127.0.0.1:10002` |
| VMess WebSocket + TLS | TCP 443, path `/vmess` | Xray `127.0.0.1:10003` |
| Shadowsocks | TCP/UDP 8388 | Xray |

The SSH relay forwards only to the local OpenSSH daemon; it is not an arbitrary-destination proxy. SSH authentication remains OpenSSH authentication. Existing SSH daemon settings and accounts are not changed.

## Important safety and compatibility notes

- The full installer is for a fresh proxy-stack setup. It refuses to overwrite an existing Xray config or an Nginx server block already using the selected domain.
- The app installer runs first. Existing application data under `/etc/veltrix` is retained.
- The installer replaces the enabled stock Nginx default-site link after saving a copy in `/var/backups/veltrix/nginx-pre-mistah-neymar/`. It then uses Nginx for TLS on 443 while the SSH relay owns port 80.
- Let's Encrypt standalone renewal temporarily stops the SSH relay so Certbot can bind port 80, then starts it again if it was running. SSH-over-HTTP is briefly unavailable during renewal.
- The installer does not automatically enable UFW or alter provider firewall rules. Confirm inbound TCP 80, TCP 443, and TCP/UDP 8388 are permitted in your provider firewall and any host firewall.
- It installs empty VLESS, VMess, and Trojan client lists. Create protocol accounts in `sudo mistah-neymar` before importing client profiles. Shadowsocks' initial connection secret is stored root-only in `/etc/veltrix/full-setup.json`.
- HTTP Custom-style GET/CONNECT upgrade payload compatibility is implemented by the dedicated SSH relay. JuiceSSH and Termius connect using normal SSH to the server's TCP 80 listener only if their client supports the required custom payload/transport; the relay is specifically intended for HTTP Custom-style payload clients. A successful local service check is not proof of an authenticated Android-client connection.
- Do not share `/etc/veltrix/full-setup.json`; it contains the initial Shadowsocks credential.

## After setup

```bash
sudo mistah-neymar
sudo mistah-neymar --check
systemctl status mistah-neymar-sshws xray nginx --no-pager
```

For future dashboard updates, use the normal `install.sh` command. Do not rerun the full bootstrap as an application update.
