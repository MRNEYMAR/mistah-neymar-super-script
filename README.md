# MISTAH NEYMAR SUPER SCRIPT

A VPS control-center script with an Ubuntu/Debian installer.

## Files

- `MISTAH_NEYMAR_SUPER_SCRIPT.py` — application
- `install.sh` — installer; downloads the application from this repository's `main` branch

## Install

On a supported Ubuntu/Debian VPS, after the files are published to the repository:

```bash
wget -O install.sh "https://raw.githubusercontent.com/MRNEYMAR/mistah-neymar-super-script/main/install.sh" \
  && chmod +x install.sh \
  && sudo ./install.sh
```

The installer requires root privileges and changes system configuration. Review the script before running it on a production VPS.

## Run

```bash
sudo mistah-neymar
sudo mistah-neymar --check
```


## MISTAH NEYMAR v3.0 development

The v3.0 target platform is **Ubuntu 24.04 LTS**. The installer retains its Ubuntu/Debian systemd checks for compatibility, but Ubuntu 24.04 is the primary test target.

### Multi-domain registry

The application now includes a local multi-domain registry. It supports:
- Adding multiple fully-qualified domain names.
- Selecting and switching a primary domain.
- Removing a name from the local registry.
- Assigning a registered domain to SSH-WebSocket, VLESS, VMess, Trojan, Shadowsocks, and web/reverse-proxy service labels.
- Read-only DNS resolution checks against the VPS public IP.

The registry is stored in `/etc/veltrix/domains.json` to preserve the existing data-directory layout and avoid disrupting existing account databases during upgrade. The legacy directory name is intentionally retained for migration compatibility.

**Important current limitation:** this first development milestone stores domain metadata only. It does not yet edit Cloudflare DNS, configure Nginx, create certificates, or change protocol inbounds. Those integrations must be implemented and tested as separate guarded modules before production deployment.

### Development and validation

Run:
```bash
python3 -m py_compile MISTAH_NEYMAR_SUPER_SCRIPT.py
bash -n install.sh
```

The installer downloads the application from the repository's `main` branch. Merge reviewed changes to `main` before using the standard installation command.


### Domain extension and registry compatibility

The domain registry does **not** use a hardcoded allowlist of extensions. It validates DNS hostname syntax and therefore accepts common and newer generic suffixes such as `.com`, `.net`, `.org`, `.site`, `.online`, and multi-label country-code suffixes such as `.co.uk`. New domains can be added to the registry without a software update, provided the name is syntactically valid.

Adding a domain to the local registry does not register or purchase it. The user must own/control the domain and configure its authoritative DNS (for example, Cloudflare) to point to the VPS before live services, Nginx virtual hosts, or TLS certificates can use it.


## Cloudflare DNS integration (v3.0 development)

The multi-domain manager includes an optional Cloudflare DNS editor. It can verify the configured token, list accessible zones, list DNS records, and create, update, or delete supported records (A, AAAA, CNAME, TXT, MX, NS, and CAA). Each write operation displays a preview and requires interactive confirmation.

### API token setup

Create a Cloudflare API token in the Cloudflare dashboard. Use the least privilege required:

- Zone / DNS / Edit
- Zone / Zone / Read (needed to list zones)
- Restrict Zone Resources to the specific zone(s) that MISTAH NEYMAR should manage.

The token is entered through a hidden prompt and stored locally in the existing application data directory as `cloudflare_api_token` with file mode `0600`. It is not part of the repository, backups, or audit messages by design. Run the panel with root privileges to save or remove the token. Revoke the token from Cloudflare if it is compromised or no longer needed.

### Important boundaries

- A domain must already be added to the Cloudflare account as a zone, and its nameservers/activation must be handled with the registrar. The script does not register domains or change registrar nameservers.
- This integration changes Cloudflare DNS records only. It does not configure Nginx, certificates, Xray/V2Ray inbounds, firewall rules, or service listeners.
- The token must have access to each zone. A zone-scoped token cannot list or manage zones outside its resource scope.
- Review every preview carefully. Deleting a record is permanent; changing apex or mail-related records can interrupt a live domain.
- Cloudflare's orange-cloud proxy is for supported HTTP(S)/WebSocket traffic and supported ports; it does not proxy arbitrary SSH or raw TCP/UDP protocol ports. Leave proxy disabled for records intended for direct non-HTTP services unless a separate Cloudflare product is configured.
- API zone and DNS record listing is currently limited to the first page (50 zones / 100 records); larger accounts should be paginated in a later hardening pass.
- The feature requires network access to `api.cloudflare.com`. No Cloudflare credentials are needed for syntax validation.


### Installing a development branch for testing

The installer uses `main` by default. To test a reviewed development branch without merging it, select the ref explicitly:

```bash
wget -O install.sh "https://raw.githubusercontent.com/MRNEYMAR/mistah-neymar-super-script/feature/v3-ubuntu24-multidomain/install.sh" \
  && chmod +x install.sh \
  && sudo env MISTAH_NEYMAR_REF=feature/v3-ubuntu24-multidomain ./install.sh
```

This installs the selected branch's application code, but it still makes system changes. Back up an existing installation and its data before running it. Do not use a development ref for production until its features have been reviewed and tested.
