# MISTAH NEYMAR SUPER SCRIPT

A root-operated VPS control center for SSH accounts, Xray/V2Ray proxy accounts, traffic and expiry enforcement, firewall visibility, backups, server messages, multi-domain routing, Cloudflare DNS, and Nginx WebSocket/TLS setup.

**Primary target:** Ubuntu 24.04 LTS. Debian is supported on a best-effort basis.

## Install

The installer downloads the application from the repository's `main` branch by default. The current v3.0.2 release is available on `main`; use:

```bash
wget -O install.sh "https://raw.githubusercontent.com/MRNEYMAR/mistah-neymar-super-script/main/install.sh" \
  && chmod +x install.sh \
  && sudo ./install.sh
```

The installer requires root, checks the OS and available disk space, prevents concurrent installer runs, retries apt metadata retrieval, and installs Python 3 and system utilities plus Nginx/Certbot and `unzip` (required by the official Xray installer). It downloads the selected Git ref, compiles the Python source and checks its reported application identity/version before replacing the installed copy. Existing application source is saved to a timestamped backup; if the post-install health check fails, the previous source is restored. Existing account/domain data under `/etc/veltrix` and backups under `/var/backups/veltrix` are preserved. It installs the `mistah-neymar` launcher, enables available services, runs the application's health check, and smoke-tests the installed launcher itself before completing. It does not register a domain, configure Cloudflare, issue a certificate, install Xray/V2Ray, or create proxy accounts.

To test the development branch before it is merged:

```bash
wget -O install.sh "https://raw.githubusercontent.com/MRNEYMAR/mistah-neymar-super-script/feature/v3-ubuntu24-multidomain/install.sh" \
  && chmod +x install.sh \
  && sudo env MISTAH_NEYMAR_REF=feature/v3-ubuntu24-multidomain ./install.sh
```

Review the installer before running it on a production server. Back up existing server configuration and account data first.

## Run and diagnostics

```bash
sudo mistah-neymar
sudo mistah-neymar --check
sudo mistah-neymar --version
sudo mistah-neymar --repair-https
sudo mistah-neymar --backup
sudo mistah-neymar --sweep
sudo mistah-neymar --traffic-sync
```

The interactive panel is designed for root use. `--dry-run` previews/simulates supported operations; it is not a substitute for testing on a disposable VPS.

## v3.0 multi-domain design

The intended layout is one VPS serving multiple domains. Add your domain(s) in **Domain Management**; select a primary domain if desired; assign domains to services; and link individual VLESS, VMess, or Trojan WebSocket inbounds to a domain.

The local registry is stored in `/etc/veltrix/domains.json` to preserve compatibility with existing installations and data. The legacy directory name is retained internally; the application name and user-facing interface are MISTAH NEYMAR. Domain registry changes do not buy or register a domain.

### Domain and DNS setup

1. Register/own the domain with your registrar.
2. Configure its authoritative nameservers and DNS at your DNS provider.
3. Add the domain to the local MISTAH NEYMAR registry.
4. Create the appropriate A/AAAA record(s) pointing to the new VPS. Do not reuse an old VPS IP unless it is still assigned to the new server.
5. Verify DNS resolution before enabling a public service.

### Cloudflare DNS integration

The optional Cloudflare DNS editor can verify a token, list accessible zones and records, and create/update/delete A, AAAA, CNAME, TXT, MX, NS, and CAA records. Writes show a preview and require interactive confirmation.

Create a Cloudflare API token with the minimum permissions needed:
- Zone / Zone / Read
- Zone / DNS / Edit
- Restrict access to the intended zone(s)

The token is entered using a hidden prompt and stored only on the VPS in the application data directory with mode `0600`. It is not stored in GitHub or printed in audit logs. Never commit or share the token. Revoke it in Cloudflare if compromised.

Cloudflare DNS management does not change registrar nameservers, register domains, configure Nginx, issue certificates, or change Xray/V2Ray listeners. Orange-cloud proxying supports HTTP(S)/WebSocket traffic on supported ports; it does not proxy arbitrary raw SSH or TCP/UDP protocol ports. Keep DNS-only records for services that require direct raw TCP/UDP reachability unless using a suitable separate Cloudflare product. The current API listing is limited to the first 50 zones and first 100 records per page.

### Nginx WebSocket reverse proxy and TLS

The Nginx manager can:
- Create a domain-specific HTTP WebSocket reverse-proxy site to a local upstream port.
- Validate Nginx configuration before reload/restart and roll back a rejected site.
- Request a Let's Encrypt certificate using HTTP-01 webroot validation.
- Link an existing loopback-only plain-WS VLESS, VMess, or Trojan inbound to a registered domain.
- Save the selected domain assignment against the exact protocol/inbound tag.

For Let's Encrypt HTTP-01, the domain must resolve to this VPS (or be correctly routed through a supported proxy), inbound TCP port 80 must be reachable from the public Internet, and the email address must be valid. HTTPS service also requires TCP port 443 to reach the VPS. Nginx and Certbot are installed by the installer, but certificate issuance is a separate, confirmed action inside the panel.

The protocol linker refuses to publish an inbound unless it listens on loopback. The explicit `--repair-https` migration detects a registered loopback plain-WebSocket service, selects an unused local port in 10000-19999, preserves its tag, clients and path, updates only the matching Nginx upstream, validates/restarts Xray and validates/reloads Nginx, and attempts rollback if either side fails. It requires root and interactive confirmation; it does not run automatically during installation.

### Client share-link safety

For a linked plain-WebSocket inbound, the generated VLESS/VMess/Trojan client link uses the assigned domain on port 443 with TLS **only when** the enabled Nginx site contains the expected Let's Encrypt certificate paths and both certificate files exist. If that verification fails, the generator falls back to the actual inbound transport/address rather than advertising TLS that is not confirmed.

Existing non-WS transports and Shadowsocks continue to use their inbound details. Review client output before sharing it: UUIDs and passwords are credentials.

## Existing application modules

The control center includes SSH account management; Xray/V2Ray core and inbound management; VLESS, Trojan, VMess and Shadowsocks accounts; transport/TLS helpers; per-account traffic/quota tracking; expiry enforcement; SSH welcome message/MOTD and optional banner; firewall inspection and IP blocking; verified backup/restore; SSL/DNS diagnostics; cron task management; audit log; and system health checks.

Some modules depend on the installed operating system, core version, firewall backend, kernel support, DNS state, and provider networking. The Core Server menu installs Xray using the official XTLS installer, initializes and validates its base configuration, and provides an inbound wizard for VLESS, Trojan, VMess, and Shadowsocks over TCP or WebSocket. New VLESS/Trojan/VMess defaults use ports 10000/10001/10002 (automatically advanced when occupied) instead of taking Nginx HTTPS port 443. Plain WebSocket inbounds bind to 127.0.0.1 by default so Nginx can terminate public HTTPS; direct public binding requires an explicit confirmation. Newly created inbound tags and account email labels use the MISTAH NEYMAR name. Existing deployed inbounds and stored account email labels are preserved to avoid breaking live accounts; migrate/recreate them deliberately if you need their old tags removed. Accounts are synchronized into the selected inbound and a share link is shown only when the endpoint details are usable. For public WebSocket over TLS, first configure a loopback WS inbound, link its tag to a registered domain through Nginx, and complete certificate setup; the script deliberately refuses to advertise TLS before it verifies the Nginx site and certificate files.\n\nThe dashboard's **Database Management (MariaDB)** module is an optional install. It can install/start MariaDB, list databases, and create a database with a localhost-only user whose grants are limited to that database. The generated password is shown once; save it securely. It does not expose the database on the public network or store database credentials in the application registry.\n\nThe presence of a menu item does not prove that a particular provider or live network configuration supports it.

## Validation

The GitHub Actions workflow runs on Ubuntu 24.04 and checks:
- Python source syntax compilation.
- Bash installer syntax.
- Offline unit tests for domain validation, generated VLESS/VMess/Trojan links, and targeted Nginx WebSocket upstream rewriting.

These automated checks do **not** perform a live installation, issue a real certificate, test Cloudflare credentials, or verify traffic through a provider firewall. A new VPS test is still required before production use.

## Development

- Application: `MISTAH_NEYMAR_SUPER_SCRIPT.py`
- Installer: `install.sh`
- Offline tests: `tests/`
- CI workflow: `.github/workflows/validate.yml`

The development branch is `feature/v3-ubuntu24-multidomain`. Do not use it for production until reviewed and tested.
