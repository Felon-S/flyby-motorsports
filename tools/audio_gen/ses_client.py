#!/usr/bin/env python3
"""Flyby Motorsports ses worktree (wt-ses) icin dogrudan TCP istemcisi (varsayilan port 9105).

Paylasilan godot_command bazen baska ajanin örneğine yonelebildigi icin kendi
penceremize 127.0.0.1:9105 uzerinden newline-JSON protokoluyle baglanir.
Kullanim:
  python tools/audio_gen/ses_client.py state
  python tools/audio_gen/ses_client.py eval "return AudioDirector.get_debug_state()"
  python tools/audio_gen/ses_client.py ping
  python tools/audio_gen/ses_client.py quit
"""
from __future__ import annotations

import json
import os
import socket
import sys
import time

PORT = int(os.environ.get("SES_PORT", "9105"))


def send(command: str, params=None, port: int = PORT, timeout: float = 30.0, retries: float = 0.0):
    deadline = time.time() + retries
    last_err = None
    while True:
        try:
            s = socket.create_connection(("127.0.0.1", port), timeout=min(5.0, timeout))
            break
        except OSError as e:
            last_err = e
            if time.time() >= deadline:
                raise RuntimeError(f"cannot connect to 127.0.0.1:{port}: {last_err}")
            time.sleep(0.4)
    try:
        s.settimeout(timeout)
        payload = json.dumps({"id": 1, "command": command, "params": params or {}}) + "\n"
        s.sendall(payload.encode("utf-8"))
        buf = b""
        while True:
            chunk = s.recv(65536)
            if not chunk:
                break
            buf += chunk
            if b"\n" in buf:
                break
        line = buf.split(b"\n", 1)[0].decode("utf-8", "replace")
        return json.loads(line)
    finally:
        s.close()


def ev(code: str, timeout: float = 40.0, port: int = PORT, retries: float = 0.0):
    return send("eval", {"code": code}, port=port, timeout=timeout, retries=retries)


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print(__doc__)
        return 1
    cmd = argv[1]
    if cmd == "state":
        r = ev("return AudioDirector.get_debug_state()", retries=10.0)
        print(json.dumps(r, ensure_ascii=False, indent=1))
    elif cmd == "eval":
        r = ev(argv[2], timeout=45.0, retries=10.0)
        print(json.dumps(r, ensure_ascii=False, indent=1))
    elif cmd == "ping":
        print(json.dumps(send("ping", {}, timeout=8.0, retries=10.0), ensure_ascii=False))
    elif cmd == "quit":
        try:
            print(json.dumps(ev("get_tree().quit()\nreturn 'bye'", timeout=8.0), ensure_ascii=False))
        except Exception as e:
            print("quit:", e)
    else:
        print(json.dumps(send(cmd, json.loads(argv[2]) if len(argv) > 2 else {}, retries=5.0), ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
