#!/usr/bin/env python3
"""Check bounded local negotiation with synthetic endpoints and no runtime credentials."""
import argparse
from contextlib import ExitStack
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import subprocess
import tempfile
from threading import Thread

ROOT = Path(__file__).resolve().parents[1]
TOKEN = "23" * 32


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def do_POST(self):
        server = self.server
        server.paths.append(self.path)
        if self.headers.get("Authorization") != "Bearer " + TOKEN:
            self.send_error(403)
            return
        payload = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        code, result = 200, {}
        if server.case == "auth":
            code = 403
        elif server.case == "redirect":
            self.send_response(307)
            self.send_header("Location", "/unexpected")
            self.end_headers()
            return
        elif server.case == "modern":
            assert self.path == "/world/v1" and payload["op"] == "snapshot"
            result = {"Data": {"version": 1, "host": "modern", "reset": True, "capabilities": ["future.only"],
                               "changes": [
                                   {"key": "future:x", "stamp": "future", "value": {"type": "future"}},
                                   {"key": "familiar:known", "stamp": "known",
                                    "value": {"type": "familiar", "id": "known", "name": "Known", "future": {"x": 1}}},
                               ], "removed": [], "future": 31}}
        elif self.path == "/world/v1":
            result = {"Data": {"version": 91}}
        else:
            assert self.path == "/local" and payload == {"Action": "status"}
            server.polls += 1
            if server.polls == 2:
                result = {"Data": {"Host": {"ID": "bad"}, "Residents": 8}}
            else:
                first = server.polls == 1
                result = {"Data": {"Host": {"ID": "first" if first else "second"}, "Version": "91.9",
                                   "Residents": [{"ID": "early" if first else "later", "Unknown": [1, 2]}],
                                   "Ignored": {"anything": None}}}
        self.send_response(code)
        raw = json.dumps(result).encode()
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as work, ExitStack() as stack:
        paths, servers = [], {}
        for case in ("auth", "redirect", "fallback", "modern"):
            server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
            server.case, server.paths, server.polls = case, [], 0
            stack.enter_context(server)
            Thread(target=server.serve_forever, daemon=True).start()
            stack.callback(server.shutdown)
            path = Path(work) / f"{case}.json"
            path.write_text(json.dumps({"URL": f"http://127.0.0.1:{server.server_port}", "Token": TOKEN}), encoding="utf-8")
            paths.append(str(path))
            servers[case] = server
        result = subprocess.run([args.godot, "--headless", "--path", str(ROOT), "--script",
                                 "res://tests/protocol.gd", "--", *paths],
                                capture_output=True, text=True, timeout=30)
        assert TOKEN not in (result.stdout + result.stderr), "credential appeared in the viewer logs"
        print(result.stdout + result.stderr, end="")
        assert result.returncode == 0 and "SCRIPT ERROR" not in result.stderr, {case: server.paths for case, server in servers.items()}
        for case in ("auth", "redirect", "modern"):
            assert servers[case].paths and set(servers[case].paths) == {"/world/v1"}, (case, servers[case].paths)
        assert servers["fallback"].paths[:2] == ["/world/v1", "/local"]


if __name__ == "__main__":
    main()
