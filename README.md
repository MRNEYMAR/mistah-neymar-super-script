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
