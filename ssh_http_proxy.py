#!/usr/bin/env python3
"""MISTAH NEYMAR HTTP Custom SSH relay. Only forwards to local sshd."""
import argparse
import asyncio
import logging
from collections import Counter

RESPONSE = (b"HTTP/1.1 101 Switching Protocols\r\n"
            b"Upgrade: websocket\r\nConnection: Upgrade\r\n\r\n")
BAD_GATEWAY = b"HTTP/1.1 502 Bad Gateway\r\nConnection: close\r\nContent-Length: 0\r\n\r\n"
METHODS = (b"GET ", b"CONNECT ", b"POST ", b"HEAD ", b"PUT ", b"OPTIONS ")
MAX_HEADER = 16384
MAX_TOTAL = 2048
TIMEOUT = 8
MAX_ALL = 1024
MAX_PER_IP = 40

class Relay:
    def __init__(self, host, port):
        self.host, self.port = host, port
        self.active = 0
        self.per_ip = Counter()

    async def handle(self, reader, writer):
        peer = writer.get_extra_info("peername")
        ip = str(peer[0]) if peer else "unknown"
        backend = None
        counted = False
        try:
            if self.active >= MAX_ALL or self.per_ip[ip] >= MAX_PER_IP:
                return
            self.active += 1
            self.per_ip[ip] += 1
            counted = True
            try:
                data = await asyncio.wait_for(reader.read(4096), TIMEOUT)
            except asyncio.TimeoutError:
                return
            if not data:
                return
            is_http = data.startswith(METHODS)
            remainder = b""
            if is_http:
                while b"\r\n\r\n" not in data:
                    if len(data) >= MAX_HEADER:
                        return
                    try:
                        more = await asyncio.wait_for(reader.read(4096), TIMEOUT)
                    except asyncio.TimeoutError:
                        return
                    if not more:
                        return
                    data += more
                header, remainder = data.split(b"\r\n\r\n", 1)
                if len(header) + 4 > MAX_HEADER:
                    return
            try:
                backend_reader, backend = await asyncio.wait_for(
                    asyncio.open_connection(self.host, self.port), 5)
            except (OSError, asyncio.TimeoutError):
                if is_http:
                    writer.write(BAD_GATEWAY)
                    await writer.drain()
                return
            if is_http:
                writer.write(RESPONSE)
                await writer.drain()
                if remainder:
                    backend.write(remainder)
                    await backend.drain()
            else:
                backend.write(data)
                await backend.drain()
            async def pump(src, dst):
                while True:
                    chunk = await src.read(65536)
                    if not chunk:
                        return
                    dst.write(chunk)
                    await dst.drain()
            tasks = [asyncio.create_task(pump(reader, backend)),
                     asyncio.create_task(pump(backend_reader, writer))]
            done, pending = await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
            for task in done:
                task.result()
            for task in pending:
                task.cancel()
            await asyncio.gather(*pending, return_exceptions=True)
        except (ConnectionError, asyncio.CancelledError):
            pass
        except Exception:
            logging.exception("relay failure from %s", ip)
        finally:
            if counted:
                self.active -= 1
                self.per_ip[ip] -= 1
                if not self.per_ip[ip]:
                    del self.per_ip[ip]
            for stream in (backend, writer):
                if stream is not None and not stream.is_closing():
                    stream.close()
            for stream in (backend, writer):
                if stream is not None:
                    try:
                        await stream.wait_closed()
                    except OSError:
                        pass

async def main():
    p = argparse.ArgumentParser()
    p.add_argument("--port", type=int, default=80)
    p.add_argument("--ssh-port", type=int, required=True)
    a = p.parse_args()
    relay = Relay("127.0.0.1", a.ssh_port)
    server = await asyncio.start_server(relay.handle, "0.0.0.0", a.port, limit=MAX_HEADER + 1)
    async with server:
        await server.serve_forever()

if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO)
    asyncio.run(main())
