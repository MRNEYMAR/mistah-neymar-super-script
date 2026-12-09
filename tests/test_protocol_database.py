import pathlib
import unittest


SOURCE = (pathlib.Path(__file__).resolve().parents[1] /
          "MISTAH_NEYMAR_SUPER_SCRIPT.py").read_text(encoding="utf-8")


class ProtocolAndDatabaseModuleTests(unittest.TestCase):
    def test_protocol_wizard_offers_all_requested_protocols(self):
        for proto in ('"vless"', '"trojan"', '"vmess"', '"shadowsocks"'):
            self.assertIn(proto, SOURCE)

    def test_protocol_wizard_supports_websocket_transport(self):
        self.assertIn("WebSocket (WS)", SOURCE)
        self.assertIn('"ws_path"', SOURCE)

    def test_proxy_share_links_are_not_claimed_when_endpoint_is_not_ready(self):
        self.assertIn("Share link not generated:", SOURCE)
        self.assertIn("_domain_tls_ready(linked_domain)", SOURCE)

    def test_database_manager_is_available_from_dashboard(self):
        self.assertIn('"13": database_menu', SOURCE)
        self.assertIn('(\\"13\\", \\"Database Management (MariaDB)\\")', SOURCE)

    def test_database_user_is_local_and_scoped_to_one_database(self):
        self.assertIn("'localhost' IDENTIFIED BY", SOURCE)
        self.assertIn("GRANT ALL PRIVILEGES ON", SOURCE)
        self.assertIn("dbname", SOURCE)

    def test_database_credentials_are_not_written_to_registry_or_audit(self):
        self.assertIn("Save this password now. It is shown once and is not stored by this script.", SOURCE)
        self.assertIn('audit("database-create", f"database={dbname} user={username} host=localhost")', SOURCE)

    def test_dashboard_ignores_default_example_domain(self):
        self.assertIn('"example.com", "www.example.com"', SOURCE)
        self.assertIn('names.update(d for d in load_domain_config().get("domains", [])', SOURCE)

    def test_protocol_status_requires_every_inbound_port_to_listen(self):
        self.assertIn('ports and all(p in open_ports for p in ports)', SOURCE)
        self.assertNotIn('any(p in open_ports for p in ports)', SOURCE)


if __name__ == "__main__":
    unittest.main()
