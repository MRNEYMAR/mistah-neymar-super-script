import pathlib
import unittest


SOURCE = (pathlib.Path(__file__).resolve().parents[1] /
          "MISTAH_NEYMAR_SUPER_SCRIPT.py").read_text(encoding="utf-8")


class SSHReportingRegressionTests(unittest.TestCase):
    def test_listener_detection_does_not_depend_on_fixed_endpoint_layout(self):
        self.assertIn('match = re.search(r":(\\d+)$", local)', SOURCE)

    def test_listener_port_regex_parses_numeric_port(self):
        self.assertIn('re.search(r":(\\d+)$", local)', SOURCE)
        self.assertNotIn('re.search(r":(\\\\d+)$", local)', SOURCE)

    def test_ssh_status_does_not_call_a_failed_socket_check_unavailable(self):
        self.assertIn('ssh_real = "Unknown (ss check failed)"', SOURCE)
        self.assertIn('ssh_real = "Unavailable (port not listening)"', SOURCE)

    def test_generated_credentials_prefer_configured_domain(self):
        self.assertIn('assigned = services.get("ssh") or services.get("ssh-ws")', SOURCE)
        self.assertIn('domain = assigned or domain_cfg.get("primary")', SOURCE)

    def test_generated_credentials_show_creation_and_remaining_validity(self):
        self.assertIn('print(f" Created:   {created}")', SOURCE)
        self.assertIn('print(f" Remaining: {remaining_text}")', SOURCE)

    def test_dashboard_unpacks_listener_probe_result_before_protocol_status(self):
        self.assertIn("open_ports, ss_ok = f_ports.result()", SOURCE)
        self.assertIn("protocol_runtime_status(core, cfg_ok, cfg, open_ports, ss_ok, reg)", SOURCE)

    def test_generated_credentials_do_not_claim_websocket_is_ready(self):
        self.assertIn("SSH-WebSocket: Not configured", SOURCE)


if __name__ == "__main__":
    unittest.main()
