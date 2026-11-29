"""
Tugas 10 - Aplikasi sederhana untuk simulasi Load Balancing.
Mengembalikan ID instance-nya sendiri supaya distribusi beban bisa diamati.
"""

import os
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

INSTANCE_ID = os.environ.get("INSTANCE_ID", "app1")


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        time.sleep(0.05)

        body = f"Ditangani oleh instance: {INSTANCE_ID}\n".encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, format, *args):
        print(f"[{INSTANCE_ID}] {self.address_string()} - {format % args}", flush=True)


if __name__ == "__main__":
    port = int(os.environ.get("PORT", 8000))
    server = ThreadingHTTPServer(("0.0.0.0", port), Handler)
    print(f"Instance {INSTANCE_ID} berjalan di port {port}", flush=True)
    server.serve_forever()