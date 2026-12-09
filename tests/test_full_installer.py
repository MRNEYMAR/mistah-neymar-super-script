import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]

class FullInstallerTests(unittest.TestCase):
    def test_full_installer_is_ubuntu_interactive_and_non_destructive_to_xray(self):
        script = (ROOT / "full-install.sh").read_text()
        self.assertIn('VERSION_ID:-}', script)
        self.assertIn('24.04', script)
        self.assertIn('/dev/tty', script)
        self.assertIn('An Xray configuration already exists', script)
        self.assertIn('nginx -t', script)

    def test_proxy_layout_and_certificate_renewal_hooks(self):
        script = (ROOT / "full-install.sh").read_text()
        for item in ('10001', '10002', '10003', '8388', 'mistah-neymar-sshws',
                     'renewal-hooks/pre', 'renewal-hooks/post', 'trojan-ws', 'vless'):
            self.assertIn(item, script)

    def test_ssh_relay_only_targets_local_sshd(self):
        relay = (ROOT / "ssh_http_proxy.py").read_text()
        self.assertIn('asyncio.open_connection(self.host, self.port)', relay)
        self.assertIn('Relay("127.0.0.1", a.ssh_port)', relay)
        self.assertNotIn('CONNECT host:', relay)

if __name__ == "__main__":
    unittest.main()
