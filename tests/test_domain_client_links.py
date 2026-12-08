import base64
import importlib.util
import json
import pathlib
import unittest
from unittest import mock

ROOT = pathlib.Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("mistah_neymar", ROOT / "MISTAH_NEYMAR_SUPER_SCRIPT.py")
APP = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(APP)


class DashboardNavigationTests(unittest.TestCase):
    def test_domain_management_shortcut_is_connected(self):
        self.assertIs(APP.DASH_ACTIONS.get("D"), APP.domain_menu)


class DomainValidationTests(unittest.TestCase):
    def test_accepts_online_and_country_code_domains(self):
        self.assertEqual(APP._valid_domain_name("VincentOdhiambo.Online"), "vincentodhiambo.online")
        self.assertEqual(APP._valid_domain_name("example.co.uk"), "example.co.uk")

    def test_rejects_ip_and_invalid_hostname(self):
        self.assertIsNone(APP._valid_domain_name("192.0.2.10"))
        self.assertIsNone(APP._valid_domain_name("-bad.example"))


class ClientLinkTests(unittest.TestCase):
    def setUp(self):
        self.domain_cfg = {
            "domains": ["example.online"],
            "services": {"vless:edge-ws": "example.online",
                         "vmess:edge-ws": "example.online",
                         "trojan:edge-ws": "example.online"},
        }
        self.inbound = {
            "tag": "edge-ws", "port": 12000, "network": "ws",
            "security": "none", "ws_path": "/tunnel", "ws_host": "",
            "sni": "", "method": "", "server_password": "",
        }

    def build(self, proto):
        rec = {"proto": proto, "uuid": "00000000-0000-4000-8000-000000000001",
               "password": "test-secret"}
        with mock.patch.object(APP, "load_domain_config", return_value=self.domain_cfg), \
             mock.patch.object(APP, "_domain_tls_ready", return_value=True), \
             mock.patch.object(APP, "server_host", return_value="origin.example"):
            return APP._client_share_info("alice", rec, self.inbound)

    def test_vless_uses_https_domain_only_when_tls_is_ready(self):
        uri, data = self.build("vless")
        self.assertIn("vless://", uri)
        self.assertIn("example.online:443", uri)
        self.assertIn("security=tls", uri)
        self.assertIn("path=%2Ftunnel", uri)
        self.assertEqual(data["domain"], "example.online")

    def test_trojan_uses_https_domain(self):
        uri, data = self.build("trojan")
        self.assertIn("trojan://", uri)
        self.assertIn("example.online:443", uri)
        self.assertIn("security=tls", uri)
        self.assertEqual(data["sni"], "example.online")

    def test_vmess_json_uses_domain_tls_and_ws_path(self):
        uri, data = self.build("vmess")
        payload = json.loads(base64.b64decode(uri[len("vmess://"): ]))
        self.assertEqual(payload["add"], "example.online")
        self.assertEqual(payload["port"], "443")
        self.assertEqual(payload["tls"], "tls")
        self.assertEqual(payload["path"], "/tunnel")
        self.assertEqual(data["sni"], "example.online")

    def test_unverified_domain_tls_does_not_emit_a_client_link(self):
        rec = {"proto": "vless", "uuid": "00000000-0000-4000-8000-000000000001"}
        with mock.patch.object(APP, "load_domain_config", return_value=self.domain_cfg), \
             mock.patch.object(APP, "_domain_tls_ready", return_value=False), \
             mock.patch.object(APP, "server_host", return_value="origin.example"):
            uri, data = APP._client_share_info("alice", rec, self.inbound)
        self.assertEqual(uri, "")
        self.assertIn("HTTPS site/certificate is not ready", data["error"])

    def test_unlinked_loopback_inbound_does_not_emit_a_client_link(self):
        rec = {"proto": "vless", "uuid": "00000000-0000-4000-8000-000000000001"}
        inbound = dict(self.inbound, listen="127.0.0.1")
        with mock.patch.object(APP, "load_domain_config", return_value={"domains": [], "services": {}}), \
             mock.patch.object(APP, "server_host", return_value="origin.example"):
            uri, data = APP._client_share_info("alice", rec, inbound)
        self.assertEqual(uri, "")
        self.assertIn("listens only on loopback", data["error"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
