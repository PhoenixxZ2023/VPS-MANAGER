import subprocess
import unittest
import pathlib

class AutoCheckUser(unittest.TestCase):
    def run_bash(self, script):
        base = pathlib.Path(__file__).resolve().parents[1]
        result=subprocess.run(['bash','-c','source core/menu_lxproto_checkuser.sh; source core/menu_lumex_checkuser.sh; '+script],cwd=base,text=True,capture_output=True,timeout=8)
        self.assertEqual(result.returncode,0,result.stderr)
        return result.stdout

    def test_no_prompt(self):
        result=self.run_bash("""
        for f in vmt_init vmt_submenu_open vmt_submenu_title vmt_submenu_info vmt_group vmt_prompt vmt_after_box_input vmt_normalize_choice vps_ssh_pause vps_ssh_form_start; do eval "$f() { :; }";done
        vps_lxproto_status(){ :; }
        vps_ssh_ask(){ echo PATH_PROMPT;return 1; }
        vps_lxproto_auto(){ echo AUTO; }
        vps_lxproto_menu <<<$'1\\n0'
        """)
        self.assertEqual(result.strip(),'AUTO')

    def test_integrity(self):
        self.run_bash("""
        tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
        curl(){ cp core/checkuser-auto/lxproto-session1.zip "$tmp"; }
        expected=$(sed -n "s/.*local expected='\\([0-9a-f]*\\)'.*/\\1/p" core/menu_lxproto_checkuser.sh)
        vps_cu_fetch url "$tmp" "$expected" || exit 1
        curl(){ echo wrong >"$tmp"; }
        ! vps_cu_fetch url "$tmp" "$expected"
        """)

    def test_activation(self):
        self.run_bash("""
        systemctl(){ echo "$*"; }
        curl(){ echo 401; }
        vps_lxproto_activate || exit 1
        curl(){ echo 500; }
        sleep(){ :; }
        ! vps_lxproto_activate
        """)
