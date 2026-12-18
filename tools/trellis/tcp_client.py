import socket, json, sys
def call(port, command, params=None, timeout=60):
    s = socket.create_connection(("127.0.0.1", port), timeout=timeout)
    req = {"id": 1, "command": command, "params": params or {}}
    s.sendall((json.dumps(req) + "\n").encode("utf-8"))
    s.settimeout(timeout)
    buf = b""
    while True:
        chunk = s.recv(65536)
        if not chunk: break
        buf += chunk
        if b"\n" in buf:
            break
    s.close()
    return json.loads(buf.decode("utf-8", errors="replace").splitlines()[0])
if __name__ == "__main__":
    cmd = sys.argv[1]
    params = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
    print(json.dumps(call(9102, cmd, params), ensure_ascii=False)[:2000])
