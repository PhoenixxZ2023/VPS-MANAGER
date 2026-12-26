"""Tests for the menu themes, dispatch, and read-only tunnel display."""
import hashlib
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
THEME = ROOT / "core/menu_theme.sh"
PORTS = ROOT / "core/menu_protocolos.sh"


class ManagerThemes(unittest.TestCase):
    def run_shell(self, code, keys="", args=()):
        run = subprocess.run(["bash", "-c", code, "_", *map(str, args)], cwd=ROOT,
                             text=True, input=keys, capture_output=True, timeout=12,
                             env={**os.environ, "TERM": "dumb", "NO_COLOR": "1"})
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        return run.stdout

    def test_install_and_update_pin_the_same_modules(self):
        for entry in ("menu.sh", "update/menu"):
            text = (ROOT / entry).read_text()
            self.assertIn("9) vmt_theme_menu || : ;;", text)
            for f in (THEME, PORTS):
                self.assertIn(f"{hashlib.sha256(f.read_bytes()).hexdigest()} {f.name}",
                              text.splitlines())

    def test_theme_choices_persist_invalid_file_falls_back(self):
        with tempfile.TemporaryDirectory() as d:
            fixture = Path(d) / "module"
            fixture.write_text(THEME.read_text().replace("/etc/vps-manager", d))
            code = r'''
source "$1"
vmt_init; printf 'theme=%s\n' "$VMT_THEME"
vmt_theme_menu || exit
vmt_init; printf 'theme=%s\n' "$VMT_THEME"
'''
            out = self.run_shell(code, "2\n", (fixture,))
            self.assertIn("theme=ciano", out)
            self.assertIn("theme=grade", out)
            self.assertIn("theme=classico", self.run_shell(code, "3\n", (fixture,)))
            self.assertIn("theme=ciano", self.run_shell(code, "1\n", (fixture,)))
            (Path(d) / "manager-theme").write_text("invalid\n")
            self.assertEqual(self.run_shell(code, "0\n", (fixture,)).count("theme=ciano"), 2)
            self.assertEqual((Path(d) / "manager-theme").read_text(), "invalid\n")

    def test_grid_falls_back_and_no_colour_is_plain(self):
        out = self.run_shell(r'''
source core/menu_theme.sh
vmt_init
VMT_THEME=grade VMT_COLS=36
vmt_group 'TESTE' 1 BHTTP 2 HCR
VMT_COLS=90
vmt_group 'TESTE' 1 BHTTP 2 HCR
VMT_THEME=classico
vmt_group 'TESTE' 1 BHTTP 2 HCR
''')
        self.assertIn("[1] BHTTP\n [2] HCR", out)
        self.assertRegex(out, r"\[1\] BHTTP +│ \[2\] HCR")
        self.assertIn("1. BHTTP", out)
        self.assertNotIn("\x1b", out)

    def test_ports_belong_to_active_units_and_loopback_is_marked(self):
        out = self.run_shell(r'''
source core/menu_theme.sh
timeout(){ shift; "$@"; }
systemctl(){
    cat <<'UNITS'
MainPID=18
Id=hcr-turbo.service
Names=hcr-turbo.service
ActiveState=active

Id=hcr-server.service
ActiveState=inactive
MainPID=0

Id=bhttp.service
ActiveState=active
MainPID=24

Id=xray.service
ActiveState=active
MainPID=48
UNITS
}
ss(){
    cat <<'SOCKETS'
tcp LISTEN 0 128 [::1]:8080 [::]:* users:(("hcr",pid=18,fd=3))
tcp LISTEN 0 128 0.0.0.0:8888 0.0.0.0:* users:(("other",pid=180,fd=3))
tcp LISTEN 0 128 0.0.0.0:80 0.0.0.0:* users:(("bhttp",pid=24,fd=3))
udp UNCONN 0 0 0.0.0.0:7301 0.0.0.0:* users:(("bhttp",pid=24,fd=5),("other",pid=40,fd=7))
SOCKETS
}
vmt_init
vmt_snapshot
vmt_service 'FORJADO' hcr-turbo.service
vmt_service 'HCR 2.0' hcr-server.service
vmt_service 'BHTTP' bhttp.service
vmt_service 'XRAY' xray.service
vmt_service 'GAMER' hcr-gamer.service
''')
        self.assertRegex(out, r"FORJADO +ON +8080\*")
        self.assertRegex(out, r"HCR 2\.0 +OFF +—")
        self.assertRegex(out, r"BHTTP +ON +80,7301")
        self.assertRegex(out, r"XRAY +ON +\?")
        self.assertRegex(out, r"GAMER +\? +—")
        self.assertNotIn("8888", out)

    def test_ciano_layout_fits_mobile_and_preserves_shortcuts(self):
        code = r"""
source core/menu_theme.sh
cols=$1
vmt_init() { VMT_THEME=ciano VMT_COLS=$cols VMT_A= VMT_B= VMT_D= VMT_OK= VMT_WARN= VMT_RESET= VMT_TEXT= VMT_LINE=; }
vmt_snapshot() {
    declare -gA VMT_STATE=([ssh.service]=active [bhttp.service]=active [hcr-server.service]=inactive [hcr-turbo.service]=active)
    declare -gA VMT_PID=([ssh.service]=11 [bhttp.service]=12 [hcr-turbo.service]=13)
    declare -gA VMT_BIND=([11]=22 [12]=80 [13]="4430 8443 12443* 17080")
}
vps_ssh_online_summary() { :; }
CPU_PER=12 RAM_PER=38 DISK_PER=24% CONECTADOS=3 USERS_CREADOS=20
OS="Ubuntu 22.04.5 LTS" M_CREATED=CRIADOS IP=192.0.2.10 SUBDOMINIO=vpn.example.org
vmt_main_view
vmt_prompt main
"""
        for width in (32, 36, 40, 48, 62, 70, 100):
            with self.subTest(width=width):
                out = self.run_shell(code, args=(width,))
                lines = out.splitlines()
                frame_width = max(31, min(width - 8, 62))
                self.assertTrue(lines[0].startswith("┏") and lines[0].endswith("┓"))
                self.assertTrue(lines[-1].startswith("┗") and lines[-1].endswith("┛"))
                self.assertTrue(all(len(row) == frame_width for row in lines), out)
                self.assertTrue(all(row.startswith(("┃", "┣")) and row.endswith(("┃", "┫"))
                                    for row in lines[1:-1]), out)
                self.assertIn("VISÃO GERAL", out)
                self.assertIn("CPU 12%", out)
                self.assertIn("RAM 38%", out)
                self.assertIn("DISCO 24%", out)
                self.assertIn("USUÁRIOS ONLINE: 3", out)
                for text in ("SSH ATIVO", "BHTTP", "STATUS DAS CONEXÕES", "HCR FORJADO"):
                    self.assertNotIn(text, out)
                self.assertEqual(re.findall(r"^┃ +\[([0-9]{2})\] \. ", out, re.M),
                                 ["01", "02", "03", "04", "05", "06", "07", "08", "09", "10", "11", "99", "00"])
                self.assertLess(out.index("VPS ›"), out.index("┗"))

    def test_bot_shortcut_is_visible_in_all_themes(self):
        code = r"""
source core/menu_theme.sh
vps_ssh_online_summary() { :; }
theme=$1 cols=$2
vmt_init() { VMT_THEME=$theme VMT_COLS=$cols; }
SYS_LANG=pt
vmt_main_view
"""
        for theme in ("ciano", "grade", "classico"):
            for width in (32, 80):
                with self.subTest(theme=theme, width=width):
                    out = self.run_shell(code, args=(theme, width))
                    self.assertRegex(out, r"\[11\] \. BOT OFICIAL DO TELE")

    def test_main_bot_shortcut_dispatches_to_the_existing_manager(self):
        for entry in ("menu.sh", "update/menu"):
            source = (ROOT / entry).read_text()
            case = source[source.rindex("case $opcion in"):].split("\nesac", 1)[0] + "\nesac"
            handler = re.search(r"^menu_bot\(\) \{.*?; \}", source, re.M | re.S).group()
            out = self.run_shell(
                'bash() { printf "%s\\n" "$@"; }; '
                'declare -A VMT_PROGRAMS=([xray/botvpsmanager.sh]=official.sh '
                '[xray/botvpsmanager.py]=official.py [xray/provision]=provision '
                '[xray/xray_accounts.py]=accounts.py [menu_theme.sh]=theme.sh); IFS= read -r opcion\n'
                + handler + "\n" + case, keys="11\n")
            self.assertEqual(out.splitlines(), ["official.sh", "official.py", "provision", "accounts.py", "theme.sh"])

    def test_only_new_uninstall_option_dispatches(self):
        for entry in ("menu.sh", "update/menu"):
            source = (ROOT / entry).read_text()
            case = source[source.rindex("case $opcion in"):].split("\nesac", 1)[0] + "\nesac"
            shell = "uninstall_script() { echo UNINSTALL; }; sleep() { :; }; read -r opcion\n" + case
            self.assertEqual(self.run_shell(shell, "99\n").strip(), "UNINSTALL")
            self.assertNotIn("UNINSTALL", self.run_shell(shell, "88\n"))

    def test_main_colors_brackets_and_digits_separately(self):
        shell = r"""
source core/menu_theme.sh
vps_ssh_online_summary() { :; }
theme=$1 cols=$2 mode=$3
vmt_init() {
    VMT_THEME=$theme VMT_COLS=$cols
    if [[ $mode == color ]]; then
        VMT_WARN=$'\e[1;31m' VMT_RESET=$'\e[0m'
        VMT_B=$'\e[1m' VMT_TEXT=$'\e[38;5;255m'
    fi
}
SYS_LANG=pt M_OPT99='DESINSTALAR SCRIPT' M_OPT0='SAIR'
vmt_main_view
"""
        for theme, width in (("ciano", 48), ("ciano", 30), ("grade", 90), ("classico", 48)):
            with self.subTest(theme=theme, width=width):
                out = self.run_shell(shell, args=(theme, width, "color"))
                for i in (*range(12), 99):
                    color = "\x1b[1;93m"
                    marker = (f"{color}[99]" if i == 99 else
                              f"{color}[\x1b[1;31m{i:02d}{color}]")
                    label_style = "\x1b[1;31m" if i == 99 else "\x1b[1m"
                    self.assertIn(f"{marker}\x1b[0m . {label_style}", out)
                self.assertIn("\x1b[1;31mDESINSTALAR SCRIPT", out)
                plain = self.run_shell(shell, args=(theme, width, "plain"))
                self.assertIn("[99] . DESINSTALAR SCRIPT", plain)
                self.assertNotIn("\x1b", plain)

    def test_main_never_queries_connection_status(self):
        out = self.run_shell(r"""
source core/menu_theme.sh
vmt_init() { VMT_THEME=$theme VMT_COLS=$cols; }
vmt_snapshot() { echo UNEXPECTED_PROBE; }
vps_ssh_online_summary() { :; }
for theme in ciano grade classico; do
    for cols in 28 48 72 100; do vmt_main_view; done
done
""")
        self.assertNotIn("UNEXPECTED_PROBE", out)
        self.assertNotIn("STATUS DAS CONEXÕES", out)
        self.assertNotIn("BHTTP", out)

    def test_protocol_shortcuts_balance_13_per_column(self):
        code = r"""
source core/menu_protocolos.sh
VMT_THEME=$2 VMT_COLS=$1
vmt_protocol_choices
"""
        for theme in ("ciano", "grade", "classico"):
            for width in (32, 48, 70, 90):
                with self.subTest(width=width, theme=theme):
                    out = self.run_shell(code, args=(width, theme))
                    rows = [re.findall(r"\[([0-9]{2})\] [.] ", line)
                            for line in out.splitlines()]
                    rows = [list(map(int, row)) for row in rows if row]
                    if width >= 70:
                        expected = [[i, i + 13] for i in range(1, 13)] + [[13, 0]]
                    else:
                        expected = [[i] for i in range(1, 26)] + [[0]]
                    self.assertEqual(rows, expected, out)
                    self.assertTrue(all(len(line) < width for line in out.splitlines()), out)

    def test_complete_ciano_protocol_menu_stays_inside_frame(self):
        code = r"""
source core/menu_protocolos.sh
clear() { :; }
COLUMNS=$1
vmt_snapshot() {
    declare -gA VMT_STATE=([ssh.service]=active [bhttp.service]=active
        [hcr-turbo.service]=inactive [badvpn-7300.service]=active [xray.service]=active)
    declare -gA VMT_PID=([ssh.service]=11 [bhttp.service]=12 [badvpn-7300.service]=13)
    declare -gA VMT_BIND=([11]=22 [12]=80 [13]='7100* 7200* 7300*')
}
menu_instaladores
"""
        for width in (32, 48, 64, 70, 100):
            with self.subTest(width=width):
                out = self.run_shell(code, "00\n", (width,))
                lines = out.splitlines()
                self.assertTrue(lines[0].startswith("┏"))
                self.assertTrue(lines[-1].startswith("┗"))
                self.assertTrue(all(len(line) == min(width-1, 72) for line in lines), out)
                self.assertTrue(all(line.startswith(("┃", "┣")) and line.endswith(("┃", "┫"))
                                    for line in lines[1:-1]), out)
                self.assertRegex(out, r"BHTTP {1,18}● ON +80")
                self.assertIn("7100*,7200*,7300*", out)
                self.assertIn("? porta não confirmada", out)
                self.assertIn("[01] . CORE MANAGER", out)
                self.assertIn("XRAY2026", out)
                self.assertNotIn("…", out)
                self.assertLess(out.index("VPS ›"), out.index("┗"))
                if width >= 70:
                    pairs = [line for line in lines if len(re.findall(r"\[[0-9]{2}\]", line)) == 2]
                    self.assertEqual(len(pairs), 13)
                    self.assertTrue(all("│" not in line for line in pairs), out)
                    self.assertEqual(len({line.rfind("[") for line in pairs}), 1, out)
                    self.assertRegex(pairs[-2], r"\[12\].* {3,}\[25\]")
                    self.assertRegex(pairs[-1], r"\[13\].* {3,}\[00\]")

    def test_protocol_menu_only_shows_running_services(self):
        out = self.run_shell(r"""
source core/menu_theme.sh
VMT_THEME=ciano VMT_COLS=62 VMT_SCREEN=protocolos
declare -A VMT_STATE=([ssh.service]=active [hcr.service]=active [hcr-server.service]=inactive
                      [badvpn-7300.service]=active [xray.service]=active)
declare -A VMT_PID=([ssh.service]=10 [hcr.service]=11 [badvpn-7300.service]=13 [xray.service]=14)
declare -A VMT_BIND=([10]=22 [11]='8080*' [13]='7300*' [14]=443)
vmt_connections
""")
        self.assertRegex(out, r"SSH +● ON +22")
        self.assertRegex(out, r"HCR 1[.]0 +● ON +8080[*]")
        self.assertRegex(out, r"XRAY +● ON +443")
        self.assertNotIn("HCR 2.0", out)
        self.assertNotIn("OFF", out)
        self.assertNotIn("HCR FORJADO", out)
        self.assertIn("* só local", out)
        self.assertNotIn("? porta", out)
        self.assertRegex(out, r"BADVPN +● ON +7300[*]")

    def test_protocol_status_appears_only_while_active(self):
        out = self.run_shell(r"""
source core/menu_theme.sh
VMT_THEME=ciano VMT_COLS=70 VMT_SCREEN=protocolos
declare -A VMT_STATE=([hcr-turbo.service]=inactive) VMT_PID=() VMT_BIND=()
vmt_connections
echo ACTIVATED
VMT_STATE[hcr-turbo.service]=active
vmt_connections
echo STOPPED
VMT_STATE[hcr-turbo.service]=inactive
vmt_connections
""")
        before, transition = out.split("ACTIVATED\n")
        active, stopped = transition.split("STOPPED\n")
        for screen in (before, stopped):
            self.assertIn("Nenhuma conexão ativa.", screen)
            self.assertNotIn("HCR FORJADO", screen)
        self.assertRegex(active, r"HCR FORJADO +● ON +[?]")
        self.assertIn("? porta não confirmada", active)

    def test_protocol_shortcuts_open_handlers_after_fresh_screen(self):
        out = self.run_shell(r'''
source core/menu_protocolos.sh
vmt_protocol_clear(){ echo NEW-SCREEN; }
vmt_snapshot(){ declare -gA VMT_STATE=() VMT_PID=() VMT_BIND=(); }
declare -A VMT_PROGRAMS=([fast-dns/setup.sh]=fixture)
vmt_run_program(){ printf 'CHILD-%s\n' "$1"; }
for fn in menu_hcr menu_bhttp hcr_turbo_lab_menu hcr_gamer_menu btun_stack_menu instalar_badvpn menu_dropbear menu_wsproxy btun_bhttp2_menu vmt_masterdns_lumex vmt_router_lumex; do
    eval "$fn() { echo CHILD-$fn; }"
done
menu_instaladores
''', "01\n03\n05\n06\n08\n14\n15\n16\n17\n18\n19\n20\n21\n22\n23\n24\n25\n00\n")
        children = [line for line in out.splitlines() if line.startswith("CHILD-")]
        self.assertEqual(len(children), 17)
        for child in children:
            self.assertIn("NEW-SCREEN\n" + child, out)
        self.assertEqual(out.count("OPÇÕES DE PROTOCOLOS"), 18)

    def test_direct_installers_show_confirmation_and_can_return_without_download(self):
        out = self.run_shell(r'''
source core/menu_protocolos.sh
vmt_protocol_clear(){ echo NEW-SCREEN; }
vmt_snapshot(){ declare -gA VMT_STATE=() VMT_PID=() VMT_BIND=(); }
wget(){ echo UNEXPECTED-DOWNLOAD; return 1; }
curl(){ echo UNEXPECTED-DOWNLOAD; return 1; }
menu_instaladores
''', "02\n00\n04\n00\n07\n00\n09\n00\n10\n00\n11\n00\n12\n00\n13\n00\n00\n")
        self.assertNotIn("UNEXPECTED-DOWNLOAD", out)
        self.assertEqual(out.count("[01] . EXECUTAR INSTALADOR"), 8)

    def test_protocol_legacy_screen_keeps_label_and_main_number_colours(self):
        out = self.run_shell(r'''
source core/menu_theme.sh
VMT_PROTOCOL_SCREEN=1
vmt_init(){ VMT_COLS=28 VMT_THEME=classico VMT_A=c VMT_B=b VMT_WARN=r VMT_RESET=x VMT_TEXT=t VMT_D= VMT_LINE=; }
vmt_draw_legacy <<'SCREEN'
1. ABRIR
0. VOLTAR
SCREEN
''')
        self.assertIn("\x1b[1;93m[r01\x1b[1;93m]x . ", out)
        self.assertIn("VOLTAR", out)


    def test_legacy_frame_wraps_wide_lines_and_has_narrow_fallback(self):
        code = r"""
source core/menu_theme.sh
COLUMNS=$1 vmt_draw_legacy <<'SCREEN'
╔════════════════════════════════╗
 STATUS
╠════════════════════════════════╣
 1. 📱 Uma descrição comprida com dados que não podem sumir
 0. Voltar
╚════════════════════════════════╝
SCREEN
"""
        wide = self.run_shell(code, args=(32,))
        self.assertTrue(wide.startswith("┏") and wide.rstrip().endswith("┛"))
        self.assertIn("[01] . 📱", wide)
        self.assertIn("sumir", wide)
        self.assertNotIn("…", wide)
        for row in wide.splitlines():
            width = subprocess.check_output(["wc", "-L"], input=row, text=True)
            self.assertEqual(int(width), 31)
        narrow = self.run_shell(code, args=(28,))
        self.assertNotIn("┏", narrow)
        self.assertIn("sumir", narrow)

    def test_both_entry_points_open_the_submenus_and_keep_theme(self):
        for rel in ("menu.sh", "update/menu"):
            with self.subTest(entry=rel), tempfile.TemporaryDirectory() as d:
                root = Path(d)
                config = root / "manager"
                source = root / "source"
                mock = root / "bin"
                mock.mkdir()
                for name, code in {"clear": "exit 0", "curl": "echo 192.0.2.10",
                                   "systemctl": 'test "$1" = show', "ss": "exit 0"}.items():
                    exe = mock / name
                    exe.write_text("#!/bin/sh\n" + code + "\n")
                    exe.chmod(0o755)
                entry = (ROOT / rel).read_text().replace("/etc/vps-manager", str(config))
                for digest, name in re.findall(r"^([a-f0-9]{64}) ([A-Za-z0-9/_.-]+)$", entry, re.M):
                    data = (ROOT / "core" / name).read_bytes()
                    self.assertEqual(hashlib.sha256(data).hexdigest(), digest, name)
                    if name == "menu_theme.sh":
                        data = data.replace(b"/etc/vps-manager", str(config).encode())
                        entry = entry.replace(digest, hashlib.sha256(data).hexdigest())
                    dest = source / "core" / name
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    dest.write_bytes(data)
                panel = root / "menussh"
                panel.write_text(entry)
                prepare = subprocess.run(["bash", panel, "--preparar-modulos", source],
                                         text=True, capture_output=True, timeout=8)
                self.assertEqual(prepare.returncode, 0, prepare.stderr)
                (config / "core/turbo-multiproxy").mkdir(parents=True)
                env = {**os.environ, "PATH": f"{mock}:{os.environ['PATH']}",
                       "NO_COLOR": "1", "COLUMNS": "70", "TERM": "dumb"}
                def run(keys):
                    result = subprocess.run(["bash", panel], text=True, input=keys,
                                            env=env, capture_output=True, timeout=12)
                    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                    return result.stdout
                nested = run(
                    "01\n00\n02\n03\n02\n00\n01\n00\n00\n"
                    "06\n02\n00\n03\n00\n04\n00\n00\n"
                    "01\n00\n08\n00\n14\n00\n15\n00\n16\n00\n"
                    "17\n00\n19\n00\n20\n00\n21\n00\n00\n"
                    "05\n00\n08\n06\n00\n00\n09\n00\n00\n"
                )
                for label in ("GESTÃO DE USUÁRIOS SSH", "CADASTRO E VALIDADE",
                              "INSTALAR HCR NATIVO", "HCR v2.0 - GESTIÓN", "GESTOR DE HCR PLAIN",
                              "INSTALAR BHTTP PROXY", "BHTTP v2.0 - GESTIÓN",
                              "BHTTP DTUNNEL (SSH)", "TURBOPROXY-VPN", "CORE MANAGER",
                              "TURBO MULTIPROXY |", "MOTOR UNIFICADO HAPROXY",
                              "PAINEL WEB SSH", "FIREWALL", "TEMAS MANAGER"):
                    self.assertRegex(nested, r"(?m)^┃[^\n]*" + re.escape(label), nested)
                for option in ("[01] . CRIAR USUÁRIO SSH", "[00] . VOLTAR AO MENU PRINCIPAL",
                               "[07] . ALTERAR PORTA LOCAL", "[08] . DESINSTALAR BTUN COMPLETO"):
                    self.assertIn(option, nested)
                self.assertNotIn("Opção inválida", nested)
                self.assertEqual(nested.count("┏"), nested.count("┗"))
                out = run("1\n0\n2\n0\n9\n2\n0\n")
                self.assertNotIn("╔", out)
                self.assertRegex(out, r"VPS +CIANO")
                self.assertIn("GESTÃO DE USUÁRIOS SSH", out)
                self.assertIn("CONEXÕES E PROTOCOLOS", out)
                self.assertIn("VPS-MANAGER  /  GRADE", out)
                self.assertEqual((config / "manager-theme").read_text(), "grade\n")
                self.assertIn("VPS-MANAGER  /  GRADE", run("0\n"))
                self.assertIn("VPS-MANAGER  /  CONSOLE CLÁSSICO", run("9\n3\n0\n"))


if __name__ == "__main__":
    unittest.main()
