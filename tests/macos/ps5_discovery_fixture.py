#!/usr/bin/env python3
"""Answer Chiaki PS5 discovery from this Mac with a loopback-only standby reply."""

import argparse
import ipaddress
import socket
import time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", nargs="+", type=ipaddress.IPv4Address,
                        help="IPv4 addresses of this Mac allowed to send the test request")
    args = parser.parse_args()
    sources = {str(address) for address in args.source}
    protocol = b"device-discovery-protocol-version:00030010"
    reply = (b"HTTP/1.1 620 Server Standby\r\n" + protocol
             + b"\r\nhost-id:000000000001\r\nhost-type:PS5\r\nhost-name:Veyra Test\r\n\r\n")
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as listener, \
         socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sender:
        listener.bind(("", 9302))
        sender.bind(("127.0.0.1", 0))
        listener.settimeout(0.5)
        print("Discovery fixture listening", flush=True)
        deadline = time.monotonic() + 30
        while time.monotonic() < deadline:
            try:
                request, peer = listener.recvfrom(1024)
            except socket.timeout:
                continue
            if peer[0] in sources and request.startswith(b"SRCH * HTTP/1.1\n") and protocol in request:
                sender.sendto(reply, ("127.0.0.1", peer[1]))
                print("Answered one PS5 search over local loopback", flush=True)
                return 0
    parser.exit(1, "No PS5 discovery probe received\n")


if __name__ == "__main__":
    raise SystemExit(main())
