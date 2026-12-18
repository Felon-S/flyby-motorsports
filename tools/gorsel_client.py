#!/usr/bin/env python3
"""Direct TCP client for the Flyby in-game interaction server (gorsel worktree).

The shared godot-bridge plugin tracks one 'most recent' game instance across
all concurrent agents, so visual-agent probes talk straight to our own port
(default 9101) with the same newline-delimited JSON protocol.

Usage:
  python tools/gorsel_client.py eval-file path/to/code.gd
  python tools/gorsel_client.py eval "return 1+1"
  python tools/gorsel_client.py perf
  python tools/gorsel_client.py quit
"""
import base64
import json
import socket
import sys
import time

PORT = 9101


def send(command, params=None, port=PORT, timeout=40.0, raw=False):
    payload = json.dumps({"id": 1, "command": command, "params": params or {}}) + "\n"
    deadline = time.time() + timeout
    last_err = None
    while time.time() < deadline:
        try:
            s = socket.create_connection(("127.0.0.1", port), timeout=min(5.0, timeout))
            break
        except OSError as e:  # instance may still be booting
            last_err = e
            time.sleep(0.4)
    else:
        raise RuntimeError(f"cannot connect to 127.0.0.1:{port}: {last_err}")
    try:
        s.settimeout(timeout)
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
        if raw:
            return line
        return json.loads(line)
    finally:
        s.close()


def ev(code, timeout=40.0, port=PORT):
    return send("eval", {"code": code}, port=port, timeout=timeout)


def shot(path, port=PORT):
    """Save a viewport screenshot via the game's own RenderingServer."""
    code = (
        "await RenderingServer.frame_post_draw\n"
        "var img = get_viewport().get_texture().get_image()\n"
        f"var err = img.save_png({json.dumps(path)})\n"
        "return {\"err\": err, \"w\": img.get_width(), \"h\": img.get_height()}"
    )
    return ev(code, timeout=30.0, port=port)


def perf(port=PORT):
    return send("get_performance", {}, port=port, timeout=15.0)


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    cmd = sys.argv[1]
    if cmd == "eval-file":
        code = open(sys.argv[2], encoding="utf-8").read()
        print(json.dumps(ev(code), ensure_ascii=False, indent=1))
    elif cmd == "eval":
        print(json.dumps(ev(sys.argv[2]), ensure_ascii=False, indent=1))
    elif cmd == "perf":
        print(json.dumps(perf(int(sys.argv[2]) if len(sys.argv) > 2 else PORT), ensure_ascii=False, indent=1))
    elif cmd == "quit":
        try:
            print(ev("get_tree().quit()\nreturn \"bye\"", timeout=5.0))
        except Exception as e:
            print("quit:", e)
    else:
        print(send(cmd, {}, timeout=15.0))
