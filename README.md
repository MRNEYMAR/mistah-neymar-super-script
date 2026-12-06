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
