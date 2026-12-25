import ast
import hmac
import ipaddress
import os
from pathlib import Path
import re
import tempfile
from types import SimpleNamespace
import unittest

ROOT = Path(__file__).resolve().parents[1]


class PanelProxyIdentity(unittest.TestCase):
    """Exercita a seleção de IP sem iniciar Flask ou tocar nas contas reais."""

    def trusted_address(self, peer, token, client):
        tree = ast.parse((ROOT / "update/panel.py").read_text())
        fn = next(node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name == "trusted_nginx_client")
        fn.decorator_list = []
        code = compile(ast.Module(body=[fn], type_ignores=[]), str(ROOT / "update/panel.py"), "exec")
        env = {"REMOTE_ADDR": peer, "HTTP_X_VPS_MANAGER_CLIENT_IP": client, "HTTP_X_VPS_MANAGER_PROXY_TOKEN": token}
        request = SimpleNamespace(remote_addr=peer, environ=env)
        with tempfile.TemporaryDirectory() as d:
            pin = Path(d) / "webpanel/nginx-proxy.token"
            pin.parent.mkdir()
            pin.write_text("a" * 64 + "\n")
            ns = dict(BASE_DIR=d, request=request, hmac=hmac, ipaddress=ipaddress, os=os, re=re)
            exec(code, ns)
            self.assertIsNone(ns["trusted_nginx_client"]())
        self.assertNotIn("HTTP_X_VPS_MANAGER_PROXY_TOKEN", env)
        self.assertNotIn("HTTP_X_VPS_MANAGER_CLIENT_IP", env)
        self.assertEqual(request.remote_addr, env["REMOTE_ADDR"])
        return request.remote_addr

    def test_authenticated_loopback_supplies_client_address(self):
        for value in ("192.0.2.37", "2001:db8::42"):
            with self.subTest(value=value):
                self.assertEqual(self.trusted_address("127.0.0.1", "a" * 64, value), value)

    def test_no_trust_without_token_local_peer_and_valid_address(self):
        for peer, token, value in (
            ("127.0.0.1", "", "192.0.2.37"),
            ("127.0.0.1", "b" * 64, "192.0.2.37"),
            ("192.0.2.37", "a" * 64, "192.0.2.38"),
            ("127.0.0.1", "a" * 64, "192.0.2.37, 192.0.2.38"),
        ):
            with self.subTest(peer=peer, value=value):
                self.assertEqual(self.trusted_address(peer, token, value), peer)
