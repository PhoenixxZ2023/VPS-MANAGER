"""Testes locais do painel SSH. Sem rede ou usuários do sistema."""
import importlib.util
import re
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("wp", Path(__file__).resolve().parents[1] / "update/panel.py")
wp = importlib.util.module_from_spec(spec)
spec.loader.exec_module(wp)


class Sessions(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        wp.BASE_DIR = temp.name
        wp.AUTH_FILE = temp.name + "/auth.json"
        wp.AUDIT_FILE = temp.name + "/audit.log"
        wp._DEFAULT_USER = wp._DEFAULT_PASS = ""
        wp._sessions.clear()
        wp.app.config.update(TESTING=True, SECRET_KEY="only-for-local-tests")
        wp._save_auth_file("tester", "local-demo-password")
        self.client = wp.app.test_client()
        stats = patch.object(wp, "system_stats", return_value={"demo": True})
        stats.start()
        self.addCleanup(stats.stop)

    def login(self, c):
        html = c.get("/login").data
        token = re.search(rb'name="csrf" value="([0-9a-f]+)"', html)[1].decode()
        result = c.post("/login", data=dict(username="tester", password="local-demo-password", csrf=token))
        self.assertEqual(result.status_code, 302)
        with c.session_transaction() as s:
            self.assertNotEqual(s["csrf"], token)
            return s["sid"], s["csrf"]

    def test_headers(self):
        r = self.client.get("/login")
        self.assertEqual(r.headers["Cache-Control"], "no-store")
        self.assertIn("camera=()", r.headers["Permissions-Policy"])
        self.assertIn("HttpOnly", r.headers["Set-Cookie"])
        self.assertIn("SameSite=Lax", r.headers["Set-Cookie"])

    def test_login_form_requires_token(self):
        with patch.object(wp, "check_auth") as auth:
            self.assertEqual(self.client.post("/login").status_code, 303)
            auth.assert_not_called()

    def test_live_does_not_extend_idle(self):
        sid, _ = self.login(self.client)
        state = wp._sessions[sid]
        state["last"] -= 60
        old = state["last"]
        r = self.client.get("/api/stats")
        self.assertEqual(r.status_code, 200)
        self.assertNotIn("Set-Cookie", r.headers)
        self.assertEqual(old, state["last"])
        state["last"] -= wp.IDLE_SECS
        self.assertEqual(self.client.get("/api/stats").status_code, 401)
        self.assertEqual(self.client.get("/login").status_code, 200)

    def test_absolute(self):
        sid, _ = self.login(self.client)
        wp._sessions[sid]["start"] -= wp.ABSOLUTE_SECS
        self.assertEqual(self.client.get("/").status_code, 302)
        self.assertNotIn(sid, wp._sessions)

    def test_logout(self):
        sid, csrf = self.login(self.client)
        self.assertEqual(self.client.post("/logout", data=dict(csrf=csrf)).status_code, 303)
        self.assertNotIn(sid, wp._sessions)

    def test_credential_file_rotation(self):
        other = wp.app.test_client()
        for c in (self.client, other):
            self.login(c)
        wp._save_auth_file("tester", "new-local-password")
        for c in (self.client, other):
            self.assertEqual(c.get("/api/stats").status_code, 401)

    def test_web_password_rotation(self):
        other = wp.app.test_client()
        self.login(other)
        _, csrf = self.login(self.client)
        data = dict(csrf=csrf, current="local-demo-password", new="new-local-password", confirm="new-local-password")
        self.assertEqual(self.client.post("/change_password", data=data).status_code, 303)
        for c in (self.client, other):
            self.assertEqual(c.get("/api/stats").status_code, 401)
        self.assertFalse(wp._sessions)

    def test_share_timer_and_replacement(self):
        sid, _ = self.login(self.client)
        with wp.app.test_request_context("/"), patch.object(wp.threading, "Timer") as timer:
            wp.session["sid"] = sid
            wp._queue_share("demo", "first")
            old = timer.call_args.kwargs["args"]
            with patch.object(wp.time, "monotonic", return_value=old[1] - wp.SHARE_SECS + 1):
                wp._queue_share("demo", "second")
            timer.return_value.cancel.assert_called_once()
            wp._expire_share(*old)
            self.assertEqual(wp._sessions[sid]["share"][1], "second")
            wp._expire_share(*timer.call_args.kwargs["args"])
            self.assertEqual(wp._take_share(), (None, None))

    def test_activity_and_restart(self):
        sid, _ = self.login(self.client)
        state = wp._sessions[sid]
        state["last"] -= 65
        before = state["last"]
        with patch.object(wp, "ssh_cards_snapshot", side_effect=RuntimeError("synthetic stop")):
            with self.assertRaisesRegex(RuntimeError, "synthetic stop"):
                self.client.get("/")
        self.assertGreater(state["last"], before)
        wp._sessions.clear()
        self.assertEqual(self.client.get("/api/stats").status_code, 401)

    def test_share(self):
        sid, _ = self.login(self.client)
        other, _ = self.login(wp.app.test_client())
        with wp.app.test_request_context("/"), patch.object(wp.threading, "Timer"):
            wp.session["sid"] = sid
            wp._queue_share("demo", "sample-only")
            self.assertEqual(set(wp.session), {"sid"})
            wp.session["sid"] = other
            self.assertEqual(wp._take_share(), (None, None))
            wp.session["sid"] = sid
            self.assertEqual(wp._take_share(), ("demo", "sample-only"))
            self.assertEqual(wp._take_share(), (None, None))
            wp._queue_share("demo", "sample-only")
            wp._sessions[sid]["until"] = 0
            self.assertEqual(wp._take_share(), (None, None))


if __name__ == "__main__":
    unittest.main()
