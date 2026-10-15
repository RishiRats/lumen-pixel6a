#!/usr/bin/env python3
"""Run commands in the Lumen initrd's rescue shell over telnet.

busybox telnetd negotiates with IAC option bytes, which raw `nc` neither answers
nor strips: the session comes back as binary garbage and commands appear to be
ignored. That is why the earlier sessions concluded telnet was broken and called
scripts/rescue-exec.py buggy. This answers IAC DO/WILL with WONT/DONT, strips
the negotiation, then runs each argument as a command.

    scripts/lumen-telnet.py 'uname -r' 'wc -l < /proc/modules'
    scripts/lumen-telnet.py --host 192.168.2.15 'sh /lumen-diag'

The rescue shell is 192.168.2.15:23 (initrd). The booted system is instead
ssh droidian@10.15.19.82.
"""
import argparse
import socket
import sys
import time

IAC, DONT, DO, WONT, WILL = 255, 254, 253, 252, 251


def run(host, port, commands, settle, timeout):
    sock = socket.create_connection((host, port), timeout)
    sock.settimeout(settle)
    seen = bytearray()

    def pump():
        try:
            while True:
                chunk = sock.recv(8192)
                if not chunk:
                    return
                i = 0
                while i < len(chunk):
                    if chunk[i] == IAC and i + 2 < len(chunk):
                        cmd, opt = chunk[i + 1], chunk[i + 2]
                        if cmd in (WILL, WONT):
                            sock.sendall(bytes([IAC, DONT, opt]))
                        elif cmd in (DO, DONT):
                            sock.sendall(bytes([IAC, WONT, opt]))
                        i += 3
                    else:
                        seen.append(chunk[i])
                        i += 1
        except socket.timeout:
            pass

    pump()
    for command in commands:
        sock.sendall(command.encode() + b"\n")
        time.sleep(settle / 3)
        pump()
    sock.close()
    return seen.decode("utf-8", "replace")


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("commands", nargs="+", help="commands to run, one per argument")
    ap.add_argument("--host", default="192.168.2.15")
    ap.add_argument("--port", type=int, default=23)
    ap.add_argument("--settle", type=float, default=2.5,
                    help="seconds to wait for output after each command")
    ap.add_argument("--timeout", type=float, default=8.0, help="connect timeout")
    args = ap.parse_args()
    try:
        sys.stdout.write(run(args.host, args.port, args.commands, args.settle, args.timeout))
    except OSError as exc:
        sys.exit(f"error: {args.host}:{args.port}: {exc}")


if __name__ == "__main__":
    main()
