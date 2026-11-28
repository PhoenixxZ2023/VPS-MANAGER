"""Entrada TCP compartilhada para BHTTP, HCR e transportes HTTP/1.1."""
import argparse
import asyncio
import hashlib
import logging
import os
import time
from collections import OrderedDict
from contextlib import suppress


async def identify(reader, cfg):
    first = await reader.readexactly(1)
    op = first[0]
    if op <= 6:
        header = first + await reader.readexactly(28)
        sid = header[1:17]
        size = int.from_bytes(header[-4:], "big")
        now = time.monotonic()
        sessions = cfg.sessions
        while sessions and next(iter(sessions.values())) <= now:
            sessions.popitem(last=False)
        if cfg.hcr and op in range(1, 7) and header[1] == 1 and sid not in sessions:
            header += await reader.readexactly(33)
            if int.from_bytes(header[58:62], "big") > 262144:
                raise ValueError("Tamanho HCR inválido")
            return cfg.hcr, header
        if op not in (0, 1, 3, 4) or size > 2 * 1024 * 1024:
            raise ValueError("Cabeçalho BHTTP inválido")
        if cfg.hcr and op == 0 and sid[0] == 1:
            if size < 10:
                raise ValueError("Probe BHTTP incompleto")
            prefix = await reader.readexactly(10)
            key = hashlib.sha256(sid + bytes(14)).digest()
            clear = bytes(x ^ y for x, y in zip(prefix, key))
            if clear[:5] != b"BHP1\x01":
                raise ValueError("Probe BHTTP inválido")
            header += prefix
            sessions[sid] = now + 600
        if sid in sessions:
            sessions[sid] = now + 600
            sessions.move_to_end(sid)
            if len(sessions) > 65536:
                sessions.popitem(last=False)
        return cfg.bhttp, header
    if first not in (b"G", b"P"):
        raise ValueError("Protocolo desconhecido")
    header = first + await reader.readuntil(b"\r\n\r\n")
    lines = header[:-4].decode("latin-1").split("\r\n")
    method, target, version = lines[0].split()
    path = target.partition("?")[0]
    if version != "HTTP/1.1":
        raise ValueError("Use HTTP/1.1")
    if method in ("GET", "POST"):
        for route, port in ((cfg.xhttp_path, cfg.xhttp), (cfg.ssh_path, cfg.ssh_xhttp)):
            if port and (path == route or path.startswith(route + "/")):
                return port, header
    if method != "GET" or path != cfg.path:
        raise ValueError("Rota WebSocket desconhecida")
    fields = {}
    for line in lines[1:]:
        key, value = line.split(":", 1)
        fields.setdefault(key.lower(), set()).update(v.strip().lower() for v in value.split(","))
    if "websocket" not in fields.get("upgrade", ()) or "upgrade" not in fields.get("connection", ()):
        raise ValueError("Upgrade WebSocket ausente")
    return cfg.websocket, header


async def relay(reader, writer):
    while True:
        data = await reader.read(65536)
        if not data:
            writer.write_eof()
            await writer.drain()
            return
        writer.write(data)
        await writer.drain()


async def handle(reader, writer, cfg):
    upstream = None
    tasks = []
    try:
        port, header = await asyncio.wait_for(identify(reader, cfg), 10)
        source, upstream = await asyncio.wait_for(asyncio.open_connection("127.0.0.1", port), 5)
        upstream.write(header)
        await upstream.drain()
        tasks = [asyncio.create_task(relay(reader, upstream)), asyncio.create_task(relay(source, writer))]
        await asyncio.gather(*tasks)
    except (OSError, ValueError, EOFError, asyncio.TimeoutError, asyncio.LimitOverrunError) as error:
        logging.debug("Conexão encerrada: %s", error)
    finally:
        for task in tasks:
            task.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)
        for stream in (writer, upstream):
            if stream is not None:
                stream.close()
                with suppress(OSError, asyncio.TimeoutError):
                    await asyncio.wait_for(stream.wait_closed(), 2)


async def main(cfg):
    server = await asyncio.start_server(lambda r, w: handle(r, w, cfg), "0.0.0.0", cfg.port, limit=16384)
    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for option in ("port", "bhttp", "websocket"):
        parser.add_argument("--" + option, type=int, required=True)
    parser.add_argument("--path", default="/ws")
    config = parser.parse_args()
    config.hcr = int(os.getenv("HCR", "0"))
    config.xhttp = int(os.getenv("XHTTP", "0"))
    config.ssh_xhttp = int(os.getenv("SSH_XHTTP", "0"))
    config.xhttp_path = os.getenv("XHTTP_PATH", "/xhttp").rstrip("/")
    config.ssh_path = os.getenv("SSH_XHTTP_PATH", "/ssh-xhttp").rstrip("/")
    config.sessions = OrderedDict()
    ports = [config.port, config.bhttp, config.websocket]
    ports.extend(p for p in (config.hcr, config.xhttp, config.ssh_xhttp) if p)
    if len(set(ports)) != len(ports) or min(ports) < 1 or max(ports) > 65535:
        parser.error("Escolha portas distintas entre 1 e 65535.")
    routes = [config.path]
    if config.xhttp:
        routes.append(config.xhttp_path)
    if config.ssh_xhttp:
        routes.append(config.ssh_path)
    if any(not r.startswith("/") for r in routes) or any(
        a == b or a.startswith(b.rstrip("/") + "/") or b.startswith(a.rstrip("/") + "/")
        for i, a in enumerate(routes) for b in routes[i+1:]
    ):
        parser.error("Escolha caminhos HTTP distintos e sem sobreposição.")
    asyncio.run(main(config))
