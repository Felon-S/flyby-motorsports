#!/usr/bin/env python3
"""Tiny TCP client for the in-game interaction server (Flyby modlar window QA).

Usage:
  python tests/modlar_window_client.py <port> screenshot <out.png>
  python tests/modlar_window_client.py <port> evalfile <code.gd>
  python tests/modlar_window_client.py <port> eval "<one-line GDScript>"
  python tests/modlar_window_client.py <port> <command> [json-params]

The eval body is indented inside a function by the server: write plain
statements, no leading indentation required except inside your own blocks.
"""
import base64
import json
import socket
import sys


def main() -> int:
    port = int(sys.argv[1])
    cmd = sys.argv[2]
    out_path = None
    if cmd == "screenshot":
        params = {}
        if len(sys.argv) > 3:
            out_path = sys.argv[3]
    elif cmd == "evalfile":
        with open(sys.argv[3], "r", encoding="utf-8") as fh:
            code = fh.read()
        cmd = "eval"
        params = {"code": code}
    elif cmd == "eval":
        params = {"code": sys.argv[3]}
    elif len(sys.argv) > 3:
        params = json.loads(sys.argv[3])
    else:
        params = {}

    payload = json.dumps({"id": 1, "command": cmd, "params": params}) + "\n"
    sock = socket.create_connection(("127.0.0.1", port), timeout=45)
    sock.settimeout(90)
    sock.sendall(payload.encode("utf-8"))
    buf = b""
    while b"\n" not in buf:
        chunk = sock.recv(1 << 20)
        if not chunk:
            break
        buf += chunk
    sock.close()
    line = buf.split(b"\n")[0].decode("utf-8", errors="replace")
    try:
        resp = json.loads(line)
    except Exception:
        print("RAW:", line[:2000])
        return 1
    if cmd == "screenshot" and resp.get("success"):
        if out_path:
            with open(out_path, "wb") as fh:
                fh.write(base64.b64decode(resp["data"]))
            print(json.dumps({"success": True, "saved": out_path, "width": resp.get("width"), "height": resp.get("height")}))
        else:
            print(json.dumps({"success": True, "width": resp.get("width"), "height": resp.get("height"), "bytes": len(resp.get("data", ""))}))
        return 0
    text = json.dumps(resp, ensure_ascii=False)
    print(text[:6000])
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
