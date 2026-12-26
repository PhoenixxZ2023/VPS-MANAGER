import ast
import io
import os
from pathlib import Path
import re
import stat
import types
import unittest
from unittest.mock import Mock

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "update/panel.py").read_text()


def functions(*names, **ns):
    tree = ast.parse(SOURCE)
    selected = [n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name in names]
    for node in selected:
        node.decorator_list = []
    exec(compile(ast.Module(body=selected, type_ignores=[]), "panel.py", "exec"), ns)
    return ns


class ManagedAccounts(unittest.TestCase):
    def test_only_registered_unprivileged_local_clients(self):
        data = """root:x:0:0::/root:/bin/bash
ubuntu:x:1000:1000::/home/ubuntu:/bin/bash
opc:x:1001:1001::/home/opc:/bin/bash
snap_daemon:x:1500:1500::/:/bin/false
snapd-range-524288-root:x:524288:524288::/:/bin/false
unmanaged:x:1002:1002::/home/unmanaged:/bin/bash
db_service:x:1003:1003::/:/usr/sbin/nologin
sudo_user:x:1004:1004::/:/bin/false
docker_owner:x:1005:1005::/:/bin/false
sshclient:x:1022:1022::/:/bin/false
democlient:x:1023:1023::/:/usr/bin/false
interactive:x:1024:1024::/:/bin/bash
"""
        all_markers = {"limite_" + u for u in (
            "root", "ubuntu", "opc", "snap_daemon", "snapd-range-524288-root",
            "sudo_user", "docker_owner", "sshclient")}
        all_markers.update({"banner_democlient.net", "banner_interactive.net"})
        groups = [types.SimpleNamespace(gr_name="sudo", gr_gid=27, gr_mem=["sudo_user"]),
                  types.SimpleNamespace(gr_name="docker", gr_gid=1005, gr_mem=[])]
        ns = functions("managed_users", open=lambda *a, **k: io.StringIO(data),
                       grp=types.SimpleNamespace(getgrall=lambda: groups),
                       os=os, BASE_DIR="/test",
                       USER_RE=re.compile(r"^[a-z_][a-z0-9_-]{2,31}$"),
                       trusted_ssh_marker=lambda p: Path(p).name in all_markers)
        self.assertEqual(ns["managed_users"](), ["sshclient", "democlient"])

    def test_registry_marker_must_be_regular_root_owned_and_not_writable_by_others(self):
        for uid, mode, allowed in ((0, stat.S_IFREG | 0o644, True),
                                   (0, stat.S_IFREG | 0o664, False),
                                   (1000, stat.S_IFREG | 0o600, False),
                                   (0, stat.S_IFLNK | 0o777, False)):
            m = Mock(return_value=types.SimpleNamespace(st_uid=uid, st_mode=mode))
            ns = functions("trusted_ssh_marker", os=types.SimpleNamespace(stat=m), stat=stat)
            self.assertEqual(ns["trusted_ssh_marker"]("/test/limite_sshclient"), allowed)
            m.assert_called_once_with("/test/limite_sshclient", follow_symlinks=False)

    def test_mutation_routes_do_not_run_commands_for_unmanaged_accounts(self):
        run = Mock(side_effect=AssertionError("system command is not allowed"))
        ns = functions("action", "edit_ssh", managed_users=lambda: ["sshclient"],
                       toast=lambda *a: None, redirect=lambda x: x, url_for=lambda x: x,
                       wants_panel_json=lambda: False, run=run)
        for cmd in ("lock", "unlock", "delete", "renew"):
            self.assertEqual(ns["action"](cmd, "opc"), "index")
        self.assertEqual(ns["edit_ssh"]("ubuntu"), "index")
        run.assert_not_called()
