"""Encaminhamento DTunnel nos frontends públicos do VPS-MANAGER."""
import argparse
import fcntl
import os
from pathlib import Path
import re
import shutil
import socket
import subprocess
import tempfile

BEGIN = "# VPS-MANAGER DTUNNEL BEGIN"
END = "# VPS-MANAGER DTUNNEL END"


def block(lines):
    return BEGIN + "\n" + "\n".join(lines) + "\n" + END + "\n"


def render(config, dt_port):
    config = re.sub(r"(?m)^" + BEGIN + r"\n[\s\S]*?^" + END + r"\n", "", config)
    if dt_port is None:
        return config
    front = re.search(r"(?ms)^frontend multi_front\s*\n(.*?)(?=^(?:frontend|backend|listen|defaults|global)\s|\Z)", config)
    if not front or not re.search(rf"(?m)^    bind \*:{dt_port}(?:\s|$)", front[1]):
        raise ValueError("Porta ausente no frontend multi_front do VPS-MANAGER.")
    inspect = front[1].find("    tcp-request content accept")
    route = front[1].find("    use_backend")
    if min(inspect, route) < 0:
        raise ValueError("Frontend sem inspeção TCP ou sem rotas.")
    checks, rules, backends = [], [], []
    checks += [
        f"    acl dt_port dst_port {dt_port}",
        "    acl dt_mode req.payload(0,1) -m bin 00 01 02 03 04",
        "    acl dt_probe req.payload(0,1) -m bin 00",
        "    acl dt_seq0 req.payload(17,8) -m bin 0000000000000000",
        "    acl dt_sid req.payload(1,16),in_table(dtunnel_sessions) -m bool",
        "    tcp-request content reject if dt_port dt_mode !{ req.payload(0,29) -m found }",
        "    tcp-request content track-sc0 req.payload(1,16) table dtunnel_sessions if dt_port dt_probe dt_seq0",
        "    tcp-request content track-sc0 req.payload(1,16) table dtunnel_sessions if dt_port dt_mode dt_sid",
    ]
    rules.append("    use_backend dtunnel_local if dt_port dt_mode dt_sid")
    backends += ["backend dtunnel_sessions", "    stick-table type binary len 16 size 64k expire 10m peers dtunnel_sync",
                 "peers dtunnel_sync", f"    peer {socket.gethostname()} /run/haproxy/dtunnel-peers.sock",
                 "backend dtunnel_local", "    mode tcp", "    server dtunnel 127.0.0.1:18884"]
    start = front.start(1)
    return (config[:start+inspect] + block(checks) + config[start+inspect:start+route] +
            block(rules) + config[start+route:]).rstrip() + "\n" + block(backends)


def change(path, port, live):
    original = path.read_bytes()
    config = original.decode()
    updated = render(config, port).encode()
    if updated == original:
        return
    with tempfile.TemporaryDirectory(dir=path.parent) as folder:
        temp = Path(folder) / "haproxy.cfg"
        shutil.copy2(path, temp)
        temp.write_bytes(updated)
        if live:
            subprocess.run(["haproxy", "-c", "-f", str(temp)], check=True)
        os.replace(temp, path)
        if live:
            try:
                subprocess.run(["systemctl", "reload", "haproxy"], check=True)
            except subprocess.CalledProcessError:
                shutil.copy2(path, temp)
                temp.write_bytes(original)
                os.replace(temp, path)
                subprocess.run(["systemctl", "reload", "haproxy"], check=True)
                raise


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("config", type=Path)
    parser.add_argument("port", choices=("80", "8080", "remove"))
    parser.add_argument("--live", action="store_true")
    args = parser.parse_args()
    with open(str(args.config) + ".route-lock", "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        change(args.config, None if args.port == "remove" else int(args.port), args.live)
