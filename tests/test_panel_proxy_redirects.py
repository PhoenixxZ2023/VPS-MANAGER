"""HTTPS reverse proxies must not send panel clients back to HTTP."""
import importlib.util
from pathlib import Path
import unittest
from unittest.mock import patch

try:
    import flask
except ImportError:
    flask = None


@unittest.skipUnless(flask, "Flask required for WSGI integration test")
class PanelProxyRedirects(unittest.TestCase):
    def test_login_logout_and_language_redirects_stay_on_public_origin(self):
        path = Path(__file__).resolve().parents[1] / "update" / "panel.py"
        spec = importlib.util.spec_from_file_location("panel_proxy_redirect_test", path)
        panel = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(panel)
        panel.app.testing = True
        client = panel.app.test_client()
        base = "http://painelssh.example.test"  # scheme as seen by internal WSGI
        secret = ("admin-fixture", panel._hash_password("password-fixture"))
        with patch.object(panel.Response, "autocorrect_location_header", True), \
             patch.object(panel.app.response_class, "autocorrect_location_header", True), \
             patch.object(panel, "start_v2_worker"), patch.object(panel, "audit"), \
             patch.object(panel, "get_panel_secret_material", return_value=secret):
            resp = client.get("/", base_url=base)
            self.assertEqual(resp.headers["Location"], "/login")
            client.get("/login", base_url=base)
            with client.session_transaction(base_url=base) as sess:
                csrf = sess["csrf"]
            resp = client.post("/language", base_url=base, data={"lang": "en", "csrf": csrf})
            self.assertEqual(resp.status_code, 303)
            self.assertEqual(resp.headers["Location"], "/login")
            self.assertIn(b"Sign in", client.get("/login", base_url=base).data)
            resp = client.post("/login", base_url=base, data={
                "username": "admin-fixture", "password": "password-fixture"
            })
            self.assertEqual(resp.headers["Location"], "/")
            with client.session_transaction(base_url=base) as sess:
                self.assertTrue(sess["auth"])
                csrf = sess["csrf"]
            resp = client.post("/logout", base_url=base, data={"csrf": csrf})
            self.assertEqual(resp.status_code, 303)
            self.assertEqual(resp.headers["Location"], "/login?bye=1")
