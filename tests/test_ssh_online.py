"""Local terminal tests without opening ports or touching accounts."""
import hashlib
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
MODULE = ROOT / "core/menu_ssh_online.sh"
PROCESSES = """0 root S sshd sshd: /usr/sbin/sshd [listener]
0 root S sshd-session sshd-session: maria [priv]
1000 maria S sshd-session sshd-session: maria@notty
1000 maria S sshd-session sshd: maria@pts/3
1001 joao_com_nome_longo S sshd sshd: joao_com_nome_longo@pts/0
1002 carla S dropbear /usr/sbin/dropbear -p 2222
1003 fernando S sshd sshd: fernando@notty
104 sshd S sshd sshd: unknown [net]
1000 maria Z sshd-session sshd-session: maria@notty
1000 maria S bash grep sshd
1000 maria S sshd-session sshd-session: other@notty
0 root S sshd sshd: root@pts/1
"""


class SshOnline(unittest.TestCase):
    def run_view(self, command, processes=PROCESSES, fail=False):
        with tempfile.TemporaryDirectory() as temp:
            ps = Path(temp) / "ps"
            ps.write_text("#!/bin/sh\n" + ("exit 1\n" if fail else 'printf "%s" "$FIXTURE"\n'))
            ps.chmod(0o755)
            clear = Path(temp) / "clear"
            clear.write_text("#!/bin/sh\nexit 0\n")
            clear.chmod(0o755)
            return subprocess.run(
                ["bash", "-c", 'declare -A T TP; SYS_LANG=pt; source "$1"; ' + command, "_", MODULE],
                env={**os.environ, "PATH": f"{temp}:{os.environ['PATH']}", "FIXTURE": processes},
                text=True, input="\n", capture_output=True, check=True,
            ).stdout

    def test_authenticated_sessions_grouped_under_full_username(self):
        result = self.run_view("vps_ssh_online_rows")
        self.assertEqual(result, "carla\t1\nfernando\t1\njoao_com_nome_longo\t1\nmaria\t2\n")

    def test_overview_is_bounded_and_option_five_lists_everyone(self):
        for file in ("menu.sh", "update/menu"):
            text = (ROOT / file).read_text()
            self.assertIn(f"{hashlib.sha256(MODULE.read_bytes()).hexdigest()} {MODULE.name}", text)
            row_count = text[text.index("if SSH_ONLINE_ROWS="):text.index("USERS_CREADOS=$(awk", text.index("if SSH_ONLINE_ROWS="))]
            renderer = (ROOT / "core/menu_theme.sh").read_text()
            self.assertIn("\nvmt_main_view\n", text)
            preview_call = next(l.strip() for l in renderer.splitlines()
                                if l.strip().startswith("vps_ssh_online_summary "))
            route = next(l for l in text.splitlines() if l.strip().startswith("[2-9]) vps_ssh_admin_action"))
            summary = self.run_view(row_count + 'printf "TOTAL=%s\\n" "$CONECTADOS"; ' + preview_call)
            self.assertIn("TOTAL=4", summary)
            self.assertIn("👤 joao_com_nome_longo", summary)
            self.assertNotIn("maria", summary)
            self.assertIn("→ 5", summary)
            listing = self.run_view('source core/menu_ssh_admin.sh; opt=5; case "$opt" in\n' + route + "\nesac")
            self.assertIn("maria → 2", listing)
            self.assertIn("joao_com_nome_longo → 1", listing)
            self.assertNotIn("root", listing)

    def test_no_users_distinguished_from_collection_failure(self):
        self.assertIn("Nenhum usuário SSH online", self.run_view("vps_ssh_online_menu", ""))
        output = self.run_view("vps_ssh_online_menu", fail=True)
        self.assertIn("Não foi possível consultar", output)
        self.assertNotIn("Nenhum", output)
