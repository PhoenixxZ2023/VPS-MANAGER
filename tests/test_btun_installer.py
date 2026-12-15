"""Exercise the real menu and installer against an isolated service fixture."""
import hashlib
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import tempfile
import unittest
import zipfile


ROOT = Path(__file__).resolve().parents[1]
MODULE = ROOT / "core/btun-bhttp2.sh"


class BtunInstaller(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.bin = self.root / "btun-bhttp2"
        self.unit = self.root / "btun-bhttp2.service"
        self.archive = self.root / "server.zip"
        self.state = self.root / "active"
        self.enabled = self.root / "enabled"
        self.log = self.root / "actions"
        self.mocks = self.root / "commands"
        self.mocks.mkdir()
        data = b"#!/bin/bash\nexit 0\n"
        with zipfile.ZipFile(self.archive, "w") as z:
            z.writestr("bilola-server-linux-amd64", data)
        self.download = self.root / "remote.zip"
        self.download.write_bytes(self.archive.read_bytes())
        script = MODULE.read_text()
        script = re.sub(r'(?<=pacote_sha=)[a-f0-9]{64}', hashlib.sha256(self.archive.read_bytes()).hexdigest(), script)
        script = re.sub(r'(?<=arch=amd64; digest=)[a-f0-9]{64}', hashlib.sha256(data).hexdigest(), script)
        for old, new in [
            ("/usr/local/bin/btun-bhttp2", self.bin),
            ("/etc/systemd/system/btun-bhttp2.service", self.unit),
            ("/etc/vps-manager/core/.btun-bhttp2.lock", self.root / "lock"),
            ("/root/Servidor-BHTTP-v2-BTUN-Linux.zip", self.archive),
            ("EUID != 0", "0 != 0"),
        ]:
            script = script.replace(old, str(new))
        self.script = self.root / "module.sh"
        self.script.write_text(script)
        self.mock("uname", "echo x86_64")
        self.mock("timeout", '[[ "$SSH_UNAVAILABLE" != 1 ]]')
        self.mock("ss", """
if [[ "$*" == *":$OCCUPIED" && -n "$OCCUPIED" ]]; then
    echo 'LISTEN users:(("other",pid=8222,fd=3))'
elif [[ -f "$STATE" && "$*" == *":$(cat "$STATE")" ]]; then
    echo 'LISTEN users:(("btun",pid=5555,fd=3))'
fi
""")
        self.mock("systemctl", """
[[ $1 != --no-pager ]] || shift
printf '%s\\n' "$*" >>"$LOG"
case $1 in
   is-active) [[ -f "$STATE" ]] ;;
   is-enabled)
       [[ -f "$UNIT" ]] || { echo 'No such file or directory' >&2; exit 1; }
       [[ -f "$ENABLED" ]] ;;
   show) echo 5555 ;;
   start|restart)
       port=$(sed -nE 's/.* -listen 0\\.0\\.0\\.0:([0-9]+) .*/\\1/p' "$UNIT")
       [[ -n "$port" && "$port" != "$BROKEN" ]] || exit 1
       printf '%s' "$port" >"$STATE" ;;
   stop) rm -f "$STATE" ;;
   enable) touch "$ENABLED" ;;
   disable) rm -f "$ENABLED"; [[ "$*" != *--now* ]] || rm -f "$STATE" ;;
   daemon-reload|status) ;;
   *) exit 7 ;;
esac
""")
        self.mock("journalctl", "exit 0")
        self.mock("ssh-keyscan", "echo 'localhost ssh-ed25519 sample-key'")
        self.mock("ssh-keygen", "echo '256 SHA256:ABcd0123456789+/AbCdEfGhIjKlMnOpQrStUvWxYz9 localhost (ED25519)'")
        self.mock("curl", """
[[ "$*" == *https://raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main/core/btun/1.0.44/* ]] || exit 2
[[ "${DOWNLOAD_FAIL:-}" != yes ]] || exit 22
while (( $# )); do
    if [[ $1 == --output ]]; then
        cp -- "$MOCK_DOWNLOAD" "$2"
        exit $?
    fi
    shift
done
exit 2
""")

    def mock(self, name, body):
        tool = self.mocks / name
        tool.write_text("#!/bin/bash\n" + body + "\n")
        tool.chmod(0o755)

    def run_menu(self, menu, keys, terminal=False, **flags):
        entry = (ROOT / menu).read_text()
        module_hash = hashlib.sha256(MODULE.read_bytes()).hexdigest()
        self.assertIn(f"{module_hash} btun-bhttp2.sh", entry)
        protocols = ROOT / "core/menu_protocolos.sh"
        fingerprints = ROOT / "core/menu_ssh_fingerprint.sh"
        self.assertIn(f"{hashlib.sha256(fingerprints.read_bytes()).hexdigest()} menu_ssh_fingerprint.sh", entry)
        self.assertIn(f"{hashlib.sha256(protocols.read_bytes()).hexdigest()} menu_protocolos.sh", entry)
        # Run the actual protocol menu and legacy BHTTP submenu without VPS initialization.
        legacy = ROOT / "core/menu_bhttp.sh"
        self.assertIn(f"{hashlib.sha256(legacy.read_bytes()).hexdigest()} menu_bhttp.sh", entry)
        env = dict(os.environ, PATH=f"{self.mocks}:{os.environ['PATH']}",
                   TERM="xterm" if terminal else "dumb", NO_COLOR="", STATE=str(self.state), ENABLED=str(self.enabled),
                   UNIT=str(self.unit), LOG=str(self.log), MOCK_DOWNLOAD=str(self.download), **flags)
        cmd = ["bash", "-c", 'declare -A T=() TP=(); source "$1"; source "$2"; source "$3"; source "$4"; menu_instaladores',
               "test", self.script, protocols, fingerprints, legacy]
        if terminal:
            cmd = ["script", "-qec", shlex.join(map(str, cmd)), "/dev/null"]
        run = subprocess.run(cmd, input=keys, text=True, capture_output=True, env=env, timeout=8)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertIn("BHTTP V2 NATIVO (BTUN)", run.stdout)
        return run

    def test_btun_has_separate_entry_from_legacy_bhttp(self):
        out = self.run_menu("update/menu", "6\n0\n18\n0\n0\n").stdout
        legacy = out.split("INSTALAR BHTTP PROXY", 1)[1].split("GERENCIADOR", 1)[0]
        self.assertNotIn("NATIVO (BTUN)", legacy.split("TURBOPROXY-VPN", 1)[1].split("Volver al Menú Anterior", 1)[0])
        self.assertIn("[18] . BHTTP V2 NATIVO", out)
        self.assertIn("VOLTAR PARA PROTOCOLOS", out)

    @unittest.skipUnless(shutil.which("script"), "util-linux script is required")
    def test_terminal_clears_and_keeps_action_result_until_enter(self):
        out = self.run_menu("update/menu", "18\n3\n\n0\n0\n", terminal=True).stdout
        before_action, after_action = out.split("BTUN não instalado por este menu.", 1)
        self.assertIn("\x1b[H\x1b[2J", before_action)
        self.assertIn("BHTTP V2 NATIVO (BTUN)", before_action)
        self.assertIn("┏", before_action)
        self.assertIn(" . ", before_action)
        self.assertIn("ALTERAR PORTAS", before_action)
        self.assertIn("DESINSTALAR BTUN", before_action)
        self.assertIn("\x1b[1mESCOLHA UMA OPÇÃO:", before_action)
        self.assertIn("ENTER PARA VOLTAR AO MENU BTUN", after_action)
        self.assertIn("\x1b[H\x1b[2J", after_action)

    def test_fresh_install_no_unit_warning_and_full_fingerprint(self):
        run = self.run_menu("update/menu", "18\n1\n\n2222\n\n9\n0\n0\n")
        self.assertNotIn("No such file or directory", run.stderr)
        self.assertNotIn("is-enabled", self.log.read_text())
        self.assertIn("SSH DE DESTINO: 127.0.0.1:2222", run.stdout)
        expected = "(ED25519)  SHA256:ABcd0123456789+/AbCdEfGhIjKlMnOpQrStUvWxYz9"
        self.assertEqual(run.stdout.count(expected), 2)

    def test_install_update_rollback_and_remove(self):
        self.run_menu("menu.sh", "18\n1\n\n\n\n0\n0\n")
        self.assertEqual(self.state.read_text(), "7080")
        self.assertIn("-listen 0.0.0.0:7080 -target 127.0.0.1:22", self.unit.read_text())
        self.assertIn("DynamicUser=yes", self.unit.read_text())
        self.assertTrue(self.enabled.exists())
        self.assertTrue(os.access(self.bin, os.X_OK))
        self.run_menu("menu.sh", "18\n1\n\n\n\n0\n0\n")
        self.assertEqual(self.state.read_text(), "7080")
        output = self.run_menu("update/menu", "18\n1\n7443\n22\n\n0\n0\n", BROKEN="7443")
        self.assertIn("Restaurando", output.stderr)
        self.assertEqual(self.state.read_text(), "7080")
        self.assertIn("0.0.0.0:7080", self.unit.read_text())
        self.run_menu("update/menu", "18\n8\nn\n0\n0\n")
        self.assertTrue(self.unit.exists())
        self.run_menu("update/menu", "18\n8\ns\n0\n0\n")
        self.assertFalse(any(x.exists() for x in (self.bin, self.unit, self.state, self.enabled)))
        for action in self.log.read_text().splitlines():
            self.assertTrue(action == "daemon-reload" or action.endswith("btun-bhttp2.service"), action)

    def test_change_ports_without_zip_and_keep_stopped_state(self):
        self.run_menu("menu.sh", "18\n1\n\n\n\n0\n0\n")
        self.archive.unlink()
        before = self.bin.stat()
        run = self.run_menu("update/menu", "18\n2\n7081\n2222\n0\n0\n")
        self.assertIn("[02] . ALTERAR PORTAS", run.stdout)
        self.assertIn("7081/TCP", run.stdout)
        self.assertIn("127.0.0.1:2222", run.stdout)
        self.assertEqual(self.state.read_text(), "7081")
        self.assertEqual(before.st_ino, self.bin.stat().st_ino)
        self.assertEqual(before.st_mtime_ns, self.bin.stat().st_mtime_ns)
        failed = self.run_menu("update/menu", "18\n2\n7082\n\n0\n0\n", BROKEN="7082")
        self.assertIn("Restaurando", failed.stderr)
        self.assertEqual(self.state.read_text(), "7081")
        stopped = self.run_menu("update/menu", "18\n7\n2\n7083\n\n0\n0\n")
        self.assertIn("continua parado", stopped.stderr)
        self.assertIn("PARADO", stopped.stdout)
        self.assertIn("0.0.0.0:7083", self.unit.read_text())
        self.assertFalse(self.state.exists())
        self.assertTrue(self.enabled.exists())
        self.run_menu("update/menu", "18\n5\n0\n0\n")
        self.assertEqual(self.state.read_text(), "7083")

    def test_change_ports_rejects_modified_binary(self):
        self.run_menu("menu.sh", "18\n1\n\n\n\n0\n0\n")
        self.bin.write_bytes(b"invalid")
        run = self.run_menu("update/menu", "18\n2\n7081\n\n0\n0\n")
        self.assertIn("Binário instalado ausente ou inválido", run.stderr)
        self.assertEqual(self.state.read_text(), "7080")

    def test_rejects_occupied_port_without_changes(self):
        run = self.run_menu("menu.sh", "18\n1\n\n\n0\n0\n", OCCUPIED="7080")
        self.assertIn("7080 ocupada", run.stderr)
        self.assertFalse(self.unit.exists())
        self.assertFalse(self.log.exists())

    def test_rejects_non_ssh_backend(self):
        run = self.run_menu("update/menu", "18\n1\n\n\n0\n0\n", SSH_UNAVAILABLE="1")
        self.assertIn("Sem resposta SSH", run.stderr)
        self.assertFalse(self.unit.exists())
        self.assertFalse(self.log.exists())

    def test_installs_by_default_from_download_without_local_archive(self):
        self.archive.unlink()
        run = self.run_menu("update/menu", "18\n1\n\n\n\n0\n0\n")
        self.assertIn("Baixando BTUN", run.stderr)
        self.assertEqual(self.state.read_text(), "7080")
        self.assertTrue(os.access(self.bin, os.X_OK))

    def test_failed_download_preserves_running_install(self):
        self.run_menu("menu.sh", "18\n1\n\n\n\n0\n0\n")
        self.archive.unlink()
        previous_unit = self.unit.read_bytes()
        actions_before = len(self.log.read_text().splitlines())
        run = self.run_menu("update/menu", "18\n1\n7090\n\n\n0\n0\n", DOWNLOAD_FAIL="yes")
        self.assertIn("Não foi possível baixar o ZIP", run.stderr)
        self.assertEqual(self.unit.read_bytes(), previous_unit)
        self.assertEqual(self.state.read_text(), "7080")
        self.assertFalse(any(x.startswith("restart") for x in self.log.read_text().splitlines()[actions_before:]))

    def test_rejects_unverified_download(self):
        self.archive.unlink()
        self.download.write_bytes(b"corrupted")
        run = self.run_menu("update/menu", "18\n1\n\n\n\n0\n0\n")
        self.assertIn("ZIP ou binário não confere", run.stderr)
        self.assertFalse(self.unit.exists())
        self.assertFalse(self.bin.exists())

    def test_rejects_unverified_package(self):
        self.archive.write_bytes(b"corrupted")
        run = self.run_menu("update/menu", f"18\n1\n\n\n{self.archive}\n0\n0\n")
        self.assertIn("ZIP ou binário não confere", run.stderr)
        self.assertFalse(self.unit.exists())
        self.assertFalse(self.log.exists())


if __name__ == "__main__":
    unittest.main()
