"""Execute com python3 -m unittest discover -s tests (bot requer python-telegram-bot 20.7)."""
import asyncio
import importlib.machinery
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from types import SimpleNamespace
from unittest.mock import AsyncMock, patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "core/xray"))
import xray_accounts as accounts

loader = importlib.machinery.SourceFileLoader("provision", str(ROOT / "core/xray/provision"))
provision = importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name, loader))
loader.exec_module(provision)


class Integration(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.tmp = Path(temp.name)
        self.config = self.tmp / "config.json"
        self.db = self.tmp / "users.db"
        subprocess.run(
            ["bash", "-c", 'ENGINE_LIB=1 source "$1"; eng build "$2" "$3" 0 1',
             "bash", str(ROOT / "core/xray_manager.sh"), str(self.tmp / "empty"), str(self.config)],
            check=True, capture_output=True,
        )
        for target, values in [(accounts, dict(CONFIG_PATH=str(self.config), USER_DB=str(self.db))),
                               (provision, dict(CONFIG=self.config, DB=self.db, VPS=self.tmp))]:
            p = patch.multiple(target, **values)
            p.start()
            self.addCleanup(p.stop)

    def test_profiles_and_duplicate_user(self):
        original = self.config.read_bytes()
        for tag in ("vless-ws", "vless-grpc", "vless-xhttp"):
            with self.subTest(tag=tag), patch.object(accounts, "managed_tag", return_value=tag), \
                 patch.object(accounts, "_get_active_domain", return_value="vpn.example.org"), \
                 patch.object(accounts, "reload_xray_user", return_value=True):
                self.config.write_bytes(original)
                self.db.unlink(missing_ok=True)
                summary = provision.mutate("xray", "maria", ["7"])
                uuid = self.db.read_text().split("|")[1]
                self.assertTrue(summary.endswith("UUID: " + uuid))
                self.assertIn(f"{uuid}@vpn.example.org:443?", summary)
                cfg = json.loads(self.config.read_text())
                self.assertTrue(all(i["listen"] == "127.0.0.1" for i in cfg["inbounds"]))
                clients = next(i["settings"]["clients"] for i in cfg["inbounds"] if i["tag"] == tag)
                self.assertEqual(clients[0]["id"], uuid)
                with self.assertRaisesRegex(ValueError, "já existe"):
                    provision.mutate("xray", "maria", ["7"])
                self.assertEqual(len(self.db.read_text().splitlines()), 1)
                self.assertIn("removido", provision.mutate("delete", "maria", []))

    def test_runtime_failure_restores_config_and_db(self):
        original = self.config.read_bytes()
        with patch.object(accounts, "reload_xray_user", side_effect=RuntimeError("API")), \
             patch.object(subprocess, "run") as restart:
            with self.assertRaises(RuntimeError):
                provision.mutate("xray", "maria", ["7"])
            restart.assert_called_once_with(["systemctl", "restart", "xray"], check=True)
        self.assertEqual(self.config.read_bytes(), original)
        self.assertFalse(self.db.exists())

    def test_existing_ssh_does_not_change_password(self):
        with patch.object(provision, "connection_info", return_value=[]), \
             patch.object(subprocess, "run", return_value=SimpleNamespace(returncode=9)) as run:
            with self.assertRaisesRegex(ValueError, "disponível"):
                provision.request(["ssh", "maria", "teste123", "30", "3"])
            self.assertEqual([call.args[0][0] for call in run.call_args_list], ["useradd"])
        self.assertFalse((self.tmp / "limite_maria").exists())

    def test_bot_menu_routes_independent_creations(self):
        with patch.dict(os.environ, BOT_TOKEN="test", ADMIN_ID="123"):
            import botvpsmanager as bot

        async def exercise():
            msg = SimpleNamespace(reply_text=AsyncMock())
            query = SimpleNamespace(answer=AsyncMock(), edit_message_text=AsyncMock())
            update = SimpleNamespace(message=msg, callback_query=query,
                                     effective_user=SimpleNamespace(id=123),
                                     effective_chat=SimpleNamespace(type="private"))
            context = SimpleNamespace(user_data={})
            with patch.object(bot, "provision", return_value="Cadastro concluído") as provision_call:
                self.assertEqual(await bot.start(update, context), bot.SELECTING_ACTION)
                keyboard = msg.reply_text.await_args.kwargs["reply_markup"].inline_keyboard
                choices = {button.callback_data: button.text for row in keyboard for button in row}
                self.assertIn("CRIAR USUÁRIO SSH", choices["ssh_start"])
                self.assertIn("CRIAR USUÁRIO XRAY", choices["create_start"])

                query.data = "ssh_start"
                self.assertEqual(await bot.button_handler(update, context), bot.SSH_NAME)
                for value, expected in (("maria", bot.SSH_PASS), ("A Senha!", bot.SSH_DAYS),
                                        ("30", bot.SSH_LIMIT), ("3", bot.SELECTING_ACTION)):
                    msg.text = value
                    self.assertEqual(await bot.ssh_input(update, context), expected)
                provision_call.assert_called_once_with("ssh", "maria", "A Senha!", "30", "3")
                self.assertEqual(context.user_data, {})

                provision_call.reset_mock()
                query.data = "create_start"
                self.assertEqual(await bot.button_handler(update, context), bot.GET_USERNAME_CREATE)
                msg.text = "maria"
                self.assertEqual(await bot.h_create_nick(update, context), bot.GET_EXPIRY_DAYS_CREATE)
                msg.text = "30"
                self.assertEqual(await bot.h_create_days(update, context), bot.SELECTING_ACTION)
                provision_call.assert_called_once_with("xray", "maria", "30")

                for account, chat in ((99, "private"), (123, "group")):
                    provision_call.reset_mock()
                    update.effective_user.id, update.effective_chat.type = account, chat
                    self.assertIsNone(await bot.button_handler(update, context))
                    provision_call.assert_not_called()

        asyncio.run(exercise())

    def test_manager_references_validated_bot_files(self):
        import hashlib

        for menu in ("menu.sh", "update/menu"):
            text = (ROOT / menu).read_text()
            for filename in ("botvpsmanager.sh", "botvpsmanager.py", "xray_accounts.py", "provision"):
                path = ROOT / "core/xray" / filename
                digest = hashlib.sha256(path.read_bytes()).hexdigest()
                self.assertIn(f"{digest} xray/{filename}", text)
                self.assertIn(f"${{VMT_PROGRAMS[xray/{filename}]}}", text)
        installer = (ROOT / "core/xray/botvpsmanager.sh").read_text()
        self.assertIn("bin/python /etc/vps-manager/core/xray/botvpsmanager.py", installer)
        self.assertIn('systemctl stop vps-bot.service || return 1', installer)
