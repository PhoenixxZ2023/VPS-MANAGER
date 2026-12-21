"""Optional functional test with locally built upstream DNSTT binaries."""
from contextlib import ExitStack
import os
from pathlib import Path
import socket
import socketserver
import subprocess
from tempfile import TemporaryDirectory
import threading
import time
import unittest

DNSTT_BIN = os.environ.get("DNSTT_TEST_BIN")


class Echo(socketserver.BaseRequestHandler):
    def handle(self):
        while True:
            data = self.request.recv(4096)
            if not data:
                return
            self.request.sendall(data)


def stop(proc):
    if proc.poll() is None:
        proc.terminate()
        try:
            proc.wait(timeout=3)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait(timeout=3)


def free_port(kind):
    with socket.socket(socket.AF_INET, kind) as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


@unittest.skipUnless(DNSTT_BIN, "Set DNSTT_TEST_BIN to the local build directory")
class SlowDNSLoopback(unittest.TestCase):
    def test_udp_client_to_local_tcp(self):
        binaries = Path(DNSTT_BIN)
        address = lambda port: f"127.0.0.1:{port}"
        with ExitStack() as cleanup:
            work = Path(cleanup.enter_context(TemporaryDirectory()))
            private, public = work / "server.key", work / "server.pub"
            server, client = (str(binaries / ("dnstt-" + name)) for name in ("server", "client"))
            subprocess.run([server, "-gen-key", "-privkey-file", private,
                            "-pubkey-file", public], check=True, timeout=5)
            echo = cleanup.enter_context(socketserver.ThreadingTCPServer(("127.0.0.1", 0), Echo))
            echo.daemon_threads = True
            thread = threading.Thread(target=echo.serve_forever, daemon=True)
            thread.start()
            cleanup.callback(echo.shutdown)
            udp_port, tcp_port = free_port(socket.SOCK_DGRAM), free_port(socket.SOCK_STREAM)
            domain = "dns.example.test"
            logs = [cleanup.enter_context((work / name).open("w+")) for name in ("server.log", "client.log")]
            args = [
                [server, "-udp", address(udp_port), "-privkey-file", private,
                 "-mtu", "1232", domain, address(echo.server_address[1])],
                [client, "-udp", address(udp_port), "-pubkey", public.read_text().strip(),
                 domain, address(tcp_port)],
            ]
            for command, log in zip(args, logs):
                proc = subprocess.Popen(command, stdout=log, stderr=log)
                cleanup.callback(stop, proc)
            end = time.monotonic() + 5
            while True:
                try:
                    sock = socket.create_connection(("127.0.0.1", tcp_port), 1)
                    break
                except ConnectionRefusedError:
                    if time.monotonic() >= end:
                        raise
                    time.sleep(0.05)
            data = bytes(range(256)) * 64
            with sock:
                sock.settimeout(15)
                sock.sendall(data)
                reply = bytearray()
                while len(reply) < len(data):
                    received = sock.recv(4096)
                    if not received:
                        break
                    reply.extend(received)
                self.assertEqual(reply, data)


if __name__ == "__main__":
    unittest.main()
