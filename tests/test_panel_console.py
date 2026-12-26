"""Check the official Telegram bot without running real service commands."""
import re
import os
import tempfile
import unittest
from unittest.mock import Mock
from test_panel_managed_accounts import functions


class OfficialBotStatus(unittest.TestCase):
    def probe(self, rc, out):
        run = Mock(return_value=(rc, out))
        data = functions("official_bot_status", run=run, re=re)["official_bot_status"]()
        run.assert_called_once_with(
            ["systemctl", "show", "--property=LoadState,ActiveState,ExecStart", "botxray.service"],
            timeout=2)
        return data

    def test_official_active_and_stopped(self):
        for state,label in (("active","Ativo"),("inactive","Parado"),("failed","Falhou")):
            with self.subTest(state=state):
                data = self.probe(0, f"LoadState=loaded\nActiveState={state}\n"
                                     "ExecStart={ argv[]=/bin/python /etc/vps-manager/core/xray/botvpsmanager.py ; }")
                self.assertEqual(data, {"active":state=="active","status":label})

    def test_missing_or_foreign_bot_is_not_reported_active(self):
        self.assertEqual(self.probe(1,"LoadState=not-found")["status"],"Bot oficial não instalado")
        data = self.probe(0,"LoadState=loaded\nActiveState=active\nExecStart=/usr/bin/python /opt/XrayTools/botxray.py --token secret")
        self.assertEqual(data,{"active":False,"status":"A unidade pertence a outro bot"})


    def test_host_lookup_stays_off_the_list_render_path(self):
        run = Mock(side_effect=AssertionError("unexpected network lookup"))
        with tempfile.TemporaryDirectory() as base:
            host = functions("get_domain", run=run, os=os, BASE_DIR=base,
                             HOST_RE=re.compile(r"^[A-Za-z0-9.]+$"))["get_domain"]
            self.assertEqual(host(lookup=False), "")
            with open(os.path.join(base, "dominio"), "w") as f:
                f.write("cliente.example")
            self.assertEqual(host(lookup=False), "cliente.example")
        run.assert_not_called()
