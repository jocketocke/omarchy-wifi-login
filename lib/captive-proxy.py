#!/usr/bin/env python3
"""SOCKS5 proxy that resolves DNS via an upstream DNS server.

Usage: captive-proxy.py --interface wlan0 --dns 8.8.8.8 --port 1666

Listens on localhost:PORT as a SOCKS5 proxy. All DNS queries are forwarded
to the upstream DNS server via raw UDP (port 53), bypassing systemd-resolved.
Outbound TCP connections are bound to the specified network interface.
"""

import argparse
import asyncio
import os
import signal
import socket
import struct
import sys


def build_dns_query(domain):
    txid = b"\xab\xcd"
    flags = b"\x01\x00"
    header = txid + flags + b"\x00\x01\x00\x00\x00\x00\x00\x00"
    qname = b""
    for label in domain.split("."):
        qname += bytes([len(label)]) + label.encode()
    qname += b"\x00"
    return header + qname + struct.pack("!HH", 1, 1)


def parse_dns_response(data):
    if len(data) < 12:
        return None
    ancount = struct.unpack("!H", data[6:8])[0]
    if ancount == 0:
        return None
    offset = 12
    while data[offset] != 0:
        offset += data[offset] + 1
    offset += 5
    for _ in range(ancount):
        if offset >= len(data):
            return None
        if data[offset] & 0xC0 == 0xC0:
            offset += 2
        else:
            while offset < len(data) and data[offset] != 0:
                offset += data[offset] + 1
            offset += 1
        if offset + 10 > len(data):
            return None
        rtype = struct.unpack("!H", data[offset : offset + 2])[0]
        rdlength = struct.unpack("!H", data[offset + 8 : offset + 10])[0]
        offset += 10
        if rtype == 1 and rdlength == 4 and offset + 4 <= len(data):
            return socket.inet_ntoa(data[offset : offset + 4])
        offset += rdlength
    return None


class DNSResolver:
    def __init__(self, upstream_dns):
        self.upstream = upstream_dns

    async def resolve(self, domain, timeout=5.0):
        query = build_dns_query(domain)
        try:
            loop = asyncio.get_event_loop()
            received = asyncio.Event()
            result = [None]

            class _Proto(asyncio.DatagramProtocol):
                def datagram_received(self, data, addr):
                    if not received.is_set():
                        result[0] = data
                        received.set()

                def error_received(self, exc):
                    received.set()

            transport, _ = await loop.create_datagram_endpoint(
                _Proto, remote_addr=(self.upstream, 53)
            )
            transport.sendto(query)
            try:
                await asyncio.wait_for(received.wait(), timeout=timeout)
                if result[0] is None:
                    return None
                return parse_dns_response(result[0])
            finally:
                transport.close()
        except (asyncio.TimeoutError, OSError) as e:
            print(f"DNS resolve failed for {domain}: {e}", file=sys.stderr)
            return None


async def socks5_handshake(reader, writer, resolver):
    data = await asyncio.wait_for(reader.readexactly(2), timeout=10)
    version, nmethods = struct.unpack("!BB", data)
    if version != 5:
        raise ValueError(f"not SOCKS5: version={version}")
    await reader.readexactly(nmethods)
    writer.write(struct.pack("!BB", 5, 0x00))
    await writer.drain()

    data = await asyncio.wait_for(reader.readexactly(4), timeout=10)
    version, cmd, _, atyp = struct.unpack("!BBBB", data)

    if cmd != 0x01:
        await send_reply(writer, 0x07)
        raise ValueError(f"unsupported command: {cmd}")

    if atyp == 0x01:
        addr = socket.inet_ntoa(await reader.readexactly(4))
    elif atyp == 0x03:
        length = (await reader.readexactly(1))[0]
        domain = (await reader.readexactly(length)).decode()
        addr = await resolver.resolve(domain)
        if addr is None:
            await send_reply(writer, 0x04)
            raise ValueError(f"DNS resolution failed: {domain}")
    elif atyp == 0x04:
        addr = socket.inet_ntop(socket.AF_INET6, await reader.readexactly(16))
    else:
        await send_reply(writer, 0x08)
        raise ValueError(f"unsupported address type: {atyp}")

    port = struct.unpack("!H", await reader.readexactly(2))[0]
    return addr, port


async def send_reply(writer, rep, bind_addr="0.0.0.0", bind_port=0):
    writer.write(
        struct.pack(
            "!BBBBIH",
            5,
            rep,
            0,
            1,
            struct.unpack("!I", socket.inet_aton(bind_addr))[0],
            bind_port,
        )
    )
    await writer.drain()


async def connect_target(addr, port, interface):
    loop = asyncio.get_event_loop()
    sock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        sock.setsockopt(socket.SOL_SOCKET, 25, f"{interface}\0".encode())
    except OSError:
        pass
    sock.setblocking(False)
    try:
        await asyncio.wait_for(loop.sock_connect(sock, (addr, port)), timeout=10)
    except (OSError, asyncio.TimeoutError) as e:
        print(f"Connect to {addr}:{port} failed: {e}", file=sys.stderr)
        sock.close()
        return None
    return sock


async def relay(reader, writer, sock):
    loop = asyncio.get_event_loop()

    async def pipe_from_browser():
        try:
            while True:
                data = await reader.read(65536)
                if not data:
                    break
                await loop.sock_sendall(sock, data)
        except (ConnectionError, asyncio.CancelledError, OSError):
            pass

    async def pipe_to_browser():
        try:
            while True:
                data = await loop.sock_recv(sock, 65536)
                if not data:
                    break
                writer.write(data)
                await writer.drain()
        except (ConnectionError, asyncio.CancelledError, OSError):
            pass

    t1 = asyncio.create_task(pipe_from_browser())
    t2 = asyncio.create_task(pipe_to_browser())
    done, pending = await asyncio.wait([t1, t2], return_when=asyncio.FIRST_COMPLETED)
    for t in pending:
        t.cancel()
    for t in done:
        try:
            t.result()
        except Exception:
            pass


async def handle_client(reader, writer, resolver, interface):
    remote = writer.get_extra_info("peername")
    try:
        addr, port = await socks5_handshake(reader, writer, resolver)
    except Exception as e:
        print(f"Handshake failed from {remote}: {e}", file=sys.stderr)
        writer.close()
        return
    sock = await connect_target(addr, port, interface)
    if sock is None:
        await send_reply(writer, 0x05)
        writer.close()
        return
    await send_reply(writer, 0x00)
    try:
        await relay(reader, writer, sock)
    finally:
        sock.close()
        writer.close()


async def main(args):
    resolver = DNSResolver(args.dns)
    server = await asyncio.start_server(
        lambda r, w: handle_client(r, w, resolver, args.interface),
        "127.0.0.1",
        args.port,
    )

    pid_file = "/tmp/captive-portal-proxy.pid"
    with open(pid_file, "w") as f:
        f.write(str(os.getpid()))

    def cleanup(*_):
        try:
            os.unlink(pid_file)
        except OSError:
            pass
        server.close()
        sys.exit(0)

    signal.signal(signal.SIGTERM, cleanup)
    signal.signal(signal.SIGINT, cleanup)

    print(f"SOCKS5 proxy listening on 127.0.0.1:{args.port} (DNS via {args.dns})", file=sys.stderr)

    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Captive portal SOCKS5 proxy")
    parser.add_argument("--interface", required=True)
    parser.add_argument("--dns", required=True)
    parser.add_argument("--port", type=int, default=1666)
    asyncio.run(main(parser.parse_args()))
