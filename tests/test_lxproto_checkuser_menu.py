import hashlib
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class CheckUserLXProtoMenu(unittest.TestCase):
    def run_shell(self, script):
        return subprocess.run(["bash", "-c", script], cwd=ROOT, text=True, capture_output=True, check=True).stdout

    def test_module_pinned_and_reachable_from_menu(self):
        for name in ("menu_lxproto_checkuser.sh", "menu_lumex_checkuser.sh", "menu_ssh_admin.sh"):
            digest = hashlib.sha256((ROOT / "core" / name).read_bytes()).hexdigest()
            for entry in ("menu.sh", "update/menu"):
                self.assertIn(f"{digest} {name}", (ROOT / entry).read_text().splitlines())
        output = self.run_shell(r'''
            source core/menu_lumex_checkuser.sh
            for cmd in vmt_init vmt_submenu_open vmt_submenu_title vmt_submenu_info vmt_group vmt_prompt vmt_after_box_input vmt_normalize_choice; do
                eval "$cmd() { :; }"
            done
            vps_lxproto_menu() { echo "submenu LXPROTO"; }
            vps_lumex_checkuser_menu <<<'3'
        ''')
        self.assertEqual(output.strip(), "submenu LXPROTO")

    def test_missing_install_reports_unavailable_without_systemd(self):
        output = self.run_shell(r'''
            source core/menu_lxproto_checkuser.sh
            VPS_LXPROTO_UNIT=/nonexistent/test-absent-unit
            VPS_LXPROTO_DROPIN=/nonexistent/test-absent-dropin
            systemctl() { echo "wrong invocation"; return 1; }
            vps_lxproto_status
        ''')
        self.assertEqual(output.strip(), "NÃO INSTALADO")

    def invoke_systemd_transaction(self, expected_status):
        return self.run_shell(f"expected_status={expected_status}\n" + r'''
            source core/menu_lxproto_checkuser.sh
            tmp=$(mktemp -d) || exit 1
            trap 'rm -rf -- "$tmp"' EXIT
            VPS_LXPROTO_LIB="$tmp/lib"
            VPS_LXPROTO_STATE="$tmp/state"
            VPS_LXPROTO_UNIT="$tmp/units/api"
            VPS_LXPROTO_DROPIN="$tmp/units/core"
            src="$tmp/src"
            mkdir -p "$tmp/units" "$src/api" "$src/deploy" || exit 1
            touch "$src"/api/{checkuser,tokens}.py
            touch "$src"/deploy/{nginx-location.conf,nginx-checkuser-2053.conf,lumex-lxproto-checkuser.service,91-lumex-lxproto-checkuser.conf}
            install() {
                local -a args=()
                while (( $# )); do
                    case $1 in
                        -o|-g) shift 2 ;;
                        *) args+=("$1"); shift ;;
                    esac
                done
                command install "${args[@]}"
            }
            systemd-analyze() {
                [[ -f $VPS_LXPROTO_UNIT && -f $VPS_LXPROTO_DROPIN ]] || exit 41
                for file in checkuser.py tokens.py nginx-location.conf nginx-checkuser-2053.conf; do
                    [[ -f $VPS_LXPROTO_LIB/$file ]] || exit 42
                done
                echo 'verify reached with all assets'
                return "$expected_status"
            }
            systemctl() { echo "rollback reload: $*"; }
            vps_lxproto_commit_install /bin/false "$src" 900 "$tmp" dummy.service || echo 'operation rejected'
            if [[ $expected_status == 1 ]]; then
                test ! -e "$VPS_LXPROTO_UNIT" && test ! -e "$VPS_LXPROTO_DROPIN" &&
                    test ! -e "$VPS_LXPROTO_LIB" && test ! -e "$VPS_LXPROTO_STATE" || exit 43
                echo 'rolled back'
            else
                test -f "$VPS_LXPROTO_UNIT" && test -f "$VPS_LXPROTO_DROPIN" &&
                    test -d "$VPS_LXPROTO_LIB" && test -d "$VPS_LXPROTO_STATE" || exit 44
                echo 'retained'
            fi
        ''')
    def test_failed_systemd_verify_rolls_back_inside_or_list(self):
        self.assertEqual(self.invoke_systemd_transaction(1).splitlines(),
                         ["verify reached with all assets", "rollback reload: daemon-reload", "operation rejected", "rolled back"])

    def test_valid_install_retains_all_assets_inside_or_list(self):
        self.assertEqual(self.invoke_systemd_transaction(0).splitlines(),
                         ["verify reached with all assets", "rollback reload: daemon-reload", "retained"])

    def test_revocation_noop_without_registry_and_for_unrepresentable_account(self):
        output = self.run_shell(r'''
            source core/menu_lxproto_checkuser.sh
            VPS_LXPROTO_STATE=/nonexistent/test-absent-state
            vps_lxproto_token() { echo "wrong invocation"; return 1; }
            vps_lxproto_revoke_existing existing
            echo ok
        ''')
        self.assertEqual(output.strip(), "ok")

    def test_admin_refuses_removal_if_token_cannot_be_revoked(self):
        output = self.run_shell(r'''
            source core/menu_ssh_admin.sh
            vps_ssh_form_start() { :; }
            vps_ssh_target() { printf -v "$1" cliente01; }
            vps_ssh_ask() { printf -v "$1" s; }
            vps_ssh_notice() { echo "$2"; }
            vps_ssh_pause() { :; }
            vps_lxproto_revoke_existing() { return 1; }
            userdel() { echo "wrong invocation"; return 1; }
            vps_ssh_admin_action 2
        ''')
        self.assertIn("Nenhuma conta foi eliminada.", output)
        self.assertNotIn("wrong invocation", output)


if __name__ == "__main__":
    unittest.main()
