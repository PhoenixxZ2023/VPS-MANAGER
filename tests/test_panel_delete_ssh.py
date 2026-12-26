"""Deletion fixtures never call userdel or write the machine's SSH settings."""
import os
from pathlib import Path
import tempfile
import unittest
from types import SimpleNamespace
from unittest.mock import Mock

from test_panel_managed_accounts import functions


class DeleteSSH(unittest.TestCase):
    def setUp(self):
        stage = tempfile.TemporaryDirectory()
        self.addCleanup(stage.cleanup)
        self.root = Path(stage.name)
        self.limit = self.root / "limite_cliente"
        self.banner = self.root / "banner_cliente.net"
        for p in (self.limit, self.banner):
            p.touch()
        self.run = Mock(return_value=(0, ""))
        self.lookup = Mock(side_effect=KeyError("cliente"))
        self.ssh = Mock(return_value=(True, ""))
        self.toast = Mock()
        self.audit = Mock()
        ns = functions(
            "delete_ssh_account", "remove_ssh_banner_block",
            run=self.run, pwd=SimpleNamespace(getpwnam=self.lookup), BASE_DIR=stage.name,
            edit_sshd_config=self.ssh, os=os, toast=self.toast, audit=self.audit,
        )
        self.delete = ns["delete_ssh_account"]

    def test_success_verifies_then_removes_files(self):
        self.delete("cliente")
        self.run.assert_called_once_with(["userdel", "--", "cliente"], timeout=30)
        self.lookup.assert_called_once_with("cliente")
        self.assertTrue(self.ssh.call_args.kwargs["reload_only"])
        self.assertFalse(self.limit.exists())
        self.assertFalse(self.banner.exists())
        self.toast.assert_called_once_with("ok", "Conta 'cliente' excluída.")

    def test_system_failure_leaves_files_in_place(self):
        for code in (1, 8, 10):
            with self.subTest(code=code):
                self.run.return_value = (code, "mensagem do sistema")
                self.delete("cliente")
                self.assertTrue(self.limit.exists())
                self.assertTrue(self.banner.exists())
                self.assertEqual(self.toast.call_args.args[0], "err")
                self.assertIn(f"exit={code}", self.audit.call_args.args[0])
        self.lookup.assert_not_called()
        self.ssh.assert_not_called()

    def test_success_exit_but_account_still_exists_does_not_remove_files(self):
        self.lookup.side_effect = None
        self.delete("cliente")
        self.assertEqual(self.toast.call_args.args[0], "err")
        self.assertTrue(self.limit.exists())
        self.assertTrue(self.banner.exists())
        self.ssh.assert_not_called()

    def test_banner_is_kept_if_cleanup_fails(self):
        self.ssh.return_value = (False, "não recarregou")
        self.delete("cliente")
        self.assertFalse(self.limit.exists())
        self.assertTrue(self.banner.exists())
        self.assertEqual(self.toast.call_args.args[0], "warn")

    def test_only_exact_generated_banner_block_is_removed(self):
        import re
        strip = functions("remove_ssh_banner_block", re=re)["remove_ssh_banner_block"]
        unrelated = "Match User clientex\n Banner /a\n"
        own = f"Match User cliente\n # comentário\n Banner {self.banner}\n"
        self.assertEqual(strip(own + unrelated, "cliente", str(self.banner)), " # comentário\n" + unrelated)
        with self.assertRaises(ValueError):
            strip(own + " PermitTTY no\n" + unrelated, "cliente", str(self.banner))

    def test_reload_failure_restores_previous_config_and_does_not_restart(self):
        path = self.root / "sshd_config"
        path.write_text("Port 22\n")
        sshd = "/test/sshd"
        run = Mock(side_effect=[(0, ""), (1, "reload failed")])
        edit = functions("edit_sshd_config", SSHD_CONFIG=path, os=os,
                         shutil=SimpleNamespace(which=lambda _: sshd), run=run)["edit_sshd_config"]
        self.assertFalse(edit(lambda _: "Port 2222\n", reload_only=True)[0])
        self.assertEqual(path.read_text(), "Port 22\n")
        self.assertEqual([c.args[0] for c in run.call_args_list],
                         [[sshd, "-t"], ["systemctl", "reload", "ssh"]])
