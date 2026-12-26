"""Live reads do not touch the session or block the dashboard on probes."""
import json
import unittest
from types import SimpleNamespace
from functools import wraps
from unittest.mock import Mock

from test_panel_managed_accounts import functions


class LivePanel(unittest.TestCase):
    def test_live_route_does_not_write_session_and_reports_expiry(self):
        state = {"auth": True, "csrf": "fixture", "t": 100}
        ns = functions("live_panel_data", wraps=wraps, session=state, IDLE_SECS=50,
                       time=SimpleNamespace(time=lambda: 103), jsonify=lambda **data: data, panel_text=lambda s: s)
        route = ns["live_panel_data"](lambda: "read-only")
        self.assertEqual(route(), "read-only")
        self.assertEqual(state, {"auth": True, "csrf": "fixture", "t": 100})
        ns["time"].time = lambda: 151
        self.assertEqual(route()[1], 401)
        self.assertEqual(state["t"], 100)

    def test_ssh_fragment_refresh_reads_snapshot_each_time(self):
        snapshot = Mock(side_effect=[("first", {"total": 1}), ("second", {"total": 0})])
        ns = functions("api_ssh", ssh_cards_snapshot=snapshot, panel_html=lambda s: s,
                       jsonify=lambda **d: json.dumps(d))
        self.assertEqual(json.loads(ns["api_ssh"]())["counts"]["total"], 1)
        self.assertEqual(json.loads(ns["api_ssh"]())["counts"]["total"], 0)

    def test_delete_returns_verdict_to_browser_without_queueing_a_toast(self):
        delete = Mock(side_effect=[("err", "falhou"), ("ok", "excluída")])
        toast = Mock()
        ns = functions("action", managed_users=lambda: ["cliente"], delete_ssh_account=delete,
                       wants_panel_json=lambda: True, jsonify=lambda **d: d, toast=toast, panel_text=lambda s: s)
        self.assertEqual(ns["action"]("delete", "cliente"), ({"kind": "err", "message": "falhou"}, 409))
        self.assertEqual(ns["action"]("delete", "cliente"), ({"kind": "ok", "message": "excluída"}, 200))
        self.assertEqual(ns["action"]("delete", "opc")[1], 404)
        self.assertEqual(delete.call_count, 2)
        toast.assert_not_called()
