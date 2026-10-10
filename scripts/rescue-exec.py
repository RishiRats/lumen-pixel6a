#!/usr/bin/env python3
"""Run shell commands in the Halium initrd rescue shell (telnet 192.168.2.15:23).

The rescue shell comes up over USB NCM when the initrd panics, or on purpose
with `lumen.shell` on the kernel cmdline (see scripts/make-initrd.sh). netcat
can't do this: busybox telnetd needs the telnet option handshake answered.

Usage: scripts/rescue-exec.py 'cmd1' ['cmd2' ...]      (prints combined output)
       scripts/rescue-exec.py --wait 120 'cmd'          (wait for the shell first)
"""
import socket
import sys
import time

HOST, PORT = "192.168.2.15", 23
IAC, DONT, DO, WONT, WILL, SB, SE = 255, 254, 253, 252, 251, 250, 240
MARK = "__LUMEN_DONE__"


def strip_telnet(sock, data):
    """Remove telnet commands from data, refusing every option offered."""
    out = bytearray()
    i = 0
    while i < len(data):
        b = data[i]
        if b != IAC:
            out.append(b)
            i += 1
            continue
        if i + 1 >= len(data):
            break
        cmd = data[i + 1]
        if cmd in (DO, DONT, WILL, WONT) and i + 2 < len(data):
            opt = data[i + 2]
            reply = WONT if cmd in (DO, DONT) else DONT
            sock.sendall(bytes([IAC, reply, opt]))
            i += 3
        elif cmd == SB:
            end = data.find(bytes([IAC, SE]), i)
            i = len(data) if end < 0 else end + 2
        else:
            i += 2
    return bytes(out)


def connect(wait):
    deadline = time.time() + wait
    while True:
        try:
            return socket.create_connection((HOST, PORT), timeout=5)
        except OSError:
            if time.time() > deadline:
                raise
            time.sleep(2)


def run(cmds, wait=0, timeout=60):
    sock = connect(wait)
    sock.settimeout(1)
    time.sleep(1)
    try:
        strip_telnet(sock, sock.recv(65536))  # banner / prompt
    except socket.timeout:
        pass
    # Build the marker from two pieces so the shell's echo of this command
    # line doesn't contain it; only the real `echo` output does.
    half = len(MARK) // 2
    script = "; ".join(cmds) + f"; echo {MARK[:half]}''{MARK[half:]}\n"
    sock.sendall(script.encode())
    buf = b""
    deadline = time.time() + timeout
    while b"\n" + MARK.encode() not in buf:
        if time.time() > deadline:
            break
        try:
            chunk = sock.recv(65536)
        except socket.timeout:
            continue
        if not chunk:
            break
        buf += strip_telnet(sock, chunk)
    sock.close()
    text = buf.decode(errors="replace").replace("\r", "")
    # drop the echoed command line, keep output up to the marker
    lines = text.split("\n")
    # skip the echoed command line(s), keep output up to the marker
    out, started = [], False
    for l in lines:
        if MARK in l and "echo" not in l:
            break
        if started:
            out.append(l)
        elif "echo" in l and MARK[: len(MARK) // 2] in l:
            started = True
    return "\n".join(out).strip()


if __name__ == "__main__":
    args = sys.argv[1:]
    wait = 0
    if args[:1] == ["--wait"]:
        wait = int(args[1])
        args = args[2:]
    if not args:
        sys.exit(__doc__)
    print(run(args, wait=wait))
