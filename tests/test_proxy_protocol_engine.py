import base64
import importlib.util
import json
import pathlib
import unittest
from unittest.mock import patch
from urllib.parse import urlparse, parse_qs, unquote


ROOT = pathlib.Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("mistah_neymar_tested", ROOT / "MISTAH_NEYMAR_SUPER_SCRIPT.py")
APP = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(APP)


class ProxyProtocolEngineTests(unittest.TestCase):

    def test_nginx_upstream_rewrite_changes_only_matching_ws_location(self):
        config = """server {\n location ^~ /vless-ws {\n  proxy_pass http://127.0.0.1:443;\n }\n location /other {\n  proxy_pass http://127.0.0.1:8443;\n }\n}\n"""
        updated, count = APP._rewrite_nginx_ws_upstream(config, "/vless-ws", 443, 10000)
        self.assertEqual(count, 1)
        self.assertIn("proxy_pass http://127.0.0.1:10000;", updated)
        self.assertIn("proxy_pass http://127.0.0.1:8443;", updated)

    def test_nginx_upstream_rewrite_refuses_nonmatching_port(self):
        config = "location /vless-ws { proxy_pass http://127.0.0.1:8443; }"
        updated, count = APP._rewrite_nginx_ws_upstream(config, "/vless-ws", 443, 10000)
        self.assertEqual(count, 0)
        self.assertEqual(updated, config)

    def test_new_protocol_identity_uses_mistah_neymar(self):
        self.assertEqual(APP._account_email("neyy", "vless"), "neyy@mistah-neymar-vless")

    def test_new_inbound_defaults_avoid_nginx_https_port(self):
        source = (ROOT / "MISTAH_NEYMAR_SUPER_SCRIPT.py").read_text(encoding="utf-8")
        self.assertIn('"vless": 10000, "trojan": 10001, "vmess": 10002', source)
        self.assertIn('listen_ip = "127.0.0.1"', source)
        self.assertIn('mistah-neymar-{proto}-{net}-{port}', source)

    def test_vless_client_uses_uuid_and_no_encryption(self):
        rec = {"proto": "vless", "uuid": "11111111-1111-4111-8111-111111111111"}
        client = APP._build_core_client("alice", rec)
        self.assertEqual(client["id"], rec["uuid"])
        self.assertEqual(client["level"], 0)

    def test_vmess_client_uses_zero_alter_id(self):
        rec = {"proto": "vmess", "uuid": "22222222-2222-4222-8222-222222222222"}
        client = APP._build_core_client("bob", rec)
        self.assertEqual(client["id"], rec["uuid"])
        self.assertEqual(client["alterId"], 0)

    def test_trojan_client_uses_account_password(self):
        rec = {"proto": "trojan", "password": "test-secret"}
        client = APP._build_core_client("carol", rec)
        self.assertEqual(client["password"], "test-secret")

    def test_syncs_vless_vmess_and_trojan_clients_to_matching_inbound(self):
        cases = [
            ("vless", {"uuid": "33333333-3333-4333-8333-333333333333"}),
            ("vmess", {"uuid": "44444444-4444-4444-8444-444444444444"}),
            ("trojan", {"password": "trojan-test-secret"}),
        ]
        for proto, credential in cases:
            with self.subTest(proto=proto):
                cfg = {"inbounds": [{
                    "tag": proto + "-in",
                    "protocol": proto,
                    "settings": {"clients": []},
                }]}
                reg = {"accounts": {
                    "testuser": {
                        "proto": proto, "inbound_tag": proto + "-in",
                        "status": "ACTIVE", "expiry": "2999-12-31",
                        **credential,
                    }
                }}
                ok, message = APP._sync_inbound_clients(cfg, reg, proto + "-in")
                self.assertTrue(ok, message)
                self.assertEqual(len(cfg["inbounds"][0]["settings"]["clients"]), 1)
                client = cfg["inbounds"][0]["settings"]["clients"][0]
                if proto == "trojan":
                    self.assertEqual(client["password"], credential["password"])
                else:
                    self.assertEqual(client["id"], credential["uuid"])

    def test_vless_share_uri_contains_transport_and_uuid(self):
        rec = {"proto": "vless", "uuid": "55555555-5555-4555-8555-555555555555"}
        inbound = {
            "tag": "vless-tcp", "port": 23456, "network": "tcp",
            "security": "none", "ws_path": "/", "ws_host": "", "sni": "",
            "listen": "0.0.0.0",
        }
        with patch.object(APP, "load_domain_config", return_value={"services": {}, "domains": []}), \
             patch.object(APP, "server_host", return_value="node.example.net"):
            uri, params = APP._client_share_info("alice", rec, inbound)
        parsed = urlparse(uri)
        self.assertEqual(parsed.scheme, "vless")
        self.assertIn(rec["uuid"], parsed.netloc)
        self.assertEqual(parse_qs(parsed.query)["type"], ["tcp"])

    def test_vmess_share_uri_decodes_to_vmess_client_json(self):
        rec = {"proto": "vmess", "uuid": "66666666-6666-4666-8666-666666666666"}
        inbound = {
            "tag": "vmess-ws", "port": 23457, "network": "ws",
            "security": "none", "ws_path": "/vmess", "ws_host": "",
            "sni": "", "listen": "0.0.0.0",
        }
        with patch.object(APP, "load_domain_config", return_value={"services": {}, "domains": []}), \
             patch.object(APP, "server_host", return_value="node.example.net"):
            uri, params = APP._client_share_info("bob", rec, inbound)
        obj = json.loads(base64.b64decode(uri.removeprefix("vmess://")))
        self.assertEqual(obj["id"], rec["uuid"])
        self.assertEqual(obj["net"], "ws")
        self.assertEqual(obj["path"], "/vmess")

    def test_trojan_share_uri_escapes_password_and_includes_port(self):
        rec = {"proto": "trojan", "password": "p@ss:word"}
        inbound = {
            "tag": "trojan-tcp", "port": 23458, "network": "tcp",
            "security": "tls", "ws_path": "/", "ws_host": "",
            "sni": "node.example.net", "listen": "0.0.0.0",
        }
        with patch.object(APP, "load_domain_config", return_value={"services": {}, "domains": []}), \
             patch.object(APP, "server_host", return_value="node.example.net"):
            uri, params = APP._client_share_info("carol", rec, inbound)
        parsed = urlparse(uri)
        self.assertEqual(parsed.scheme, "trojan")
        self.assertEqual(parsed.port, 23458)
        self.assertEqual(unquote(parsed.username), "p@ss:word")


if __name__ == "__main__":
    unittest.main()
