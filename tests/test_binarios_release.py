"""Binários próprios baixam da release binarios-v1 com fallback raw."""
import hashlib
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
REL = "https://github.com/PhoenixxZ2023/VPS-MANAGER/releases/download/binarios-v1"

INSTALLERS = {
    "core/btun-bhttp2.sh": "Servidor-BHTTP-v2-BTUN-Linux.zip",
    "core/btun-stack/install.sh": "btun-stack-$arch-$name",
    "core/hcr-turbo.sh": "HCR-TURBO-0.1.0-lab-Linux.zip",
    "core/hcr-turbo/install.sh": "hcr-server-linux-$arch",
    "core/menu_protocolos.sh": "masterdns-$arch",
    "core/fast-dns/setup.sh": "fast-dns-slowdns",
    "core/menu_hcr.sh": "hcr-server-v2",
    "core/menu_lxproto_checkuser.sh": "lxproto-session1.zip",
    "core/hcr.sh": "hcr-server",
    "core/turboproxy/install.sh": "turboproxy-linux-$arch",
    "core/Slowdns.sh": "new-slow-slowdns",
    "core/hcr-gamer/install.sh": "hcr-gamer-server",
    "vendor/new-slow/install-new-vps.sh": "new-slow-slowdns",
}


def test_installers_use_release_with_raw_fallback():
    for path, asset in INSTALLERS.items():
        text = (ROOT / path).read_text()
        assert REL in text, path
        assert asset in text, path
        assert ("raw.githubusercontent.com/PhoenixxZ2023/VPS-MANAGER/main" in text
                or "raw.githubusercontent.com/decodezsniff-art/" in text), path


def test_manifest_hashes_match_edited_modules():
    for manifest in ("menu.sh", "update/menu"):
        text = (ROOT / manifest).read_text()
        for name in (
            "menu_protocolos.sh", "btun-stack/install.sh", "hcr-turbo/install.sh",
            "btun-bhttp2.sh", "menu_hcr.sh", "menu_lxproto_checkuser.sh",
            "fast-dns/setup.sh", "hcr.sh", "Slowdns.sh",
            "hcr-gamer/install.sh",
        ):
            m = re.search(rf"^([0-9a-f]{{64}}) {re.escape(name)}$", text, re.M)
            assert m, (manifest, name)
            digest = hashlib.sha256((ROOT / "core" / name).read_bytes()).hexdigest()
            assert m.group(1) == digest, (manifest, name)


def test_docs_list_assets():
    doc = (ROOT / "docs/binarios-release.md").read_text()
    for asset in ("btun-stack-amd64-core", "masterdns-arm64", "fast-dns-slowdns",
                  "lxproto-session1.zip", "hcr-server-v2"):
        assert asset in doc
