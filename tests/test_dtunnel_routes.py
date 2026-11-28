import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "core/dtunnel"))
from haproxy_route import change


class SharedPorts(unittest.TestCase):
    def test_install_change_port_and_remove(self):
        original = ("frontend multi_front\n    bind *:80\n    bind *:8080\n"
                    "    tcp-request inspect-delay 3s\n    tcp-request content accept if { req.len gt 0 }\n"
                    "    use_backend ssh_ws if { req.len gt 0 }\n    default_backend ssh_ws\n"
                    "backend ssh_ws\n    mode tcp\n")
        with TemporaryDirectory() as tmp:
            cfg = Path(tmp) / "haproxy.cfg"
            cfg.write_text(original)
            for port in (80, 8080, 8080):
                change(cfg, port, False)
                config = cfg.read_text()
                self.assertIn(f"acl dt_port dst_port {port}", config)
                self.assertEqual(config.count("backend dtunnel_local\n"), 1)
                self.assertLess(config.index("content track-sc0"), config.index("content accept"))
            change(cfg, None, False)
            self.assertEqual(cfg.read_text(), original)
