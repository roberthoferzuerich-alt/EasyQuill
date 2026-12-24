#!/usr/bin/env python3
"""
EasyQuill Raspberry Pi /tmp Heimnetz-Sync Server
------------------------------------------------
Speichert EasyQuill-JSON-Exporte temporär in /tmp/easyquill_sync.json,
damit PC (WebApp) und Android-Tablet Beiträge per 1-Klick im eigenen WLAN
austauschen können – ganz ohne Cloud.

Start auf dem Raspberry Pi:
    python3 easyquill_pi_sync.py --port 8765
    # Optional mit PIN/Token:
    python3 easyquill_pi_sync.py --port 8765 --token 1234
    # Optional mit HTTPS (empfohlen für GitHub-Pages WebApp):
    python3 easyquill_pi_sync.py --port 8765 --cert cert.pem --key key.pem
"""

import argparse
import json
import os
import ssl
import tempfile
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

DEFAULT_SYNC_FILE = "/tmp/easyquill_sync.json"
MAX_PAYLOAD_BYTES = 50 * 1024 * 1024  # 50 MB


class EasyQuillSyncHandler(BaseHTTPRequestHandler):
    sync_file: str = DEFAULT_SYNC_FILE
    auth_token: str = ""

    def _send_cors_headers(self) -> None:
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header(
            "Access-Control-Allow-Headers",
            "Content-Type, X-EasyQuill-Token",
        )
        self.send_header("Access-Control-Allow-Private-Network", "true")

    def _send_json(self, status: int, payload: dict) -> None:
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self._send_cors_headers()
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _check_auth(self) -> bool:
        if not self.auth_token:
            return True
        provided = (self.headers.get("X-EasyQuill-Token") or "").strip()
        if provided != self.auth_token:
            self._send_json(
                401,
                {"ok": False, "error": "Ungültiger oder fehlender Sync-Token."},
            )
            return False
        return True

    def do_OPTIONS(self) -> None:
        self.send_response(204)
        self._send_cors_headers()
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_GET(self) -> None:
        path = self.path.split("?", 1)[0].rstrip("/")
        if path in ("", "/health"):
            exists = os.path.exists(self.sync_file)
            size = os.path.getsize(self.sync_file) if exists else 0
            self._send_json(
                200,
                {
                    "ok": True,
                    "service": "easyquill-pi-sync",
                    "file": self.sync_file,
                    "hasData": exists and size > 0,
                    "sizeBytes": size,
                },
            )
            return

        if path == "/sync":
            if not self._check_auth():
                return
            if not os.path.exists(self.sync_file):
                self._send_json(
                    404,
                    {
                        "ok": False,
                        "error": "Noch keine Sync-Datei in /tmp vorhanden.",
                    },
                )
                return
            try:
                with open(self.sync_file, "rb") as f:
                    data = f.read()
                self.send_response(200)
                self._send_cors_headers()
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)
            except OSError as exc:
                self._send_json(500, {"ok": False, "error": str(exc)})
            return

        self._send_json(404, {"ok": False, "error": "Unbekannter Pfad."})

    def do_POST(self) -> None:
        path = self.path.split("?", 1)[0].rstrip("/")
        if path != "/sync":
            self._send_json(404, {"ok": False, "error": "Unbekannter Pfad."})
            return

        if not self._check_auth():
            return

        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            self._send_json(400, {"ok": False, "error": "Ungültige Content-Length."})
            return

        if length <= 0 or length > MAX_PAYLOAD_BYTES:
            self._send_json(
                413 if length > MAX_PAYLOAD_BYTES else 400,
                {"ok": False, "error": "Ungültige Dateigröße (max. 50 MB)."},
            )
            return

        raw = self.rfile.read(length)
        try:
            parsed = json.loads(raw.decode("utf-8"))
        except Exception:
            self._send_json(400, {"ok": False, "error": "Ungültiges JSON-Format."})
            return

        # Atomar nach /tmp/easyquill_sync.json schreiben
        target_dir = os.path.dirname(self.sync_file) or "/tmp"
        os.makedirs(target_dir, exist_ok=True)
        fd, tmp_path = tempfile.mkstemp(prefix="easyquill_", suffix=".tmp", dir=target_dir)
        try:
            with os.fdopen(fd, "wb") as f:
                f.write(raw)
            os.replace(tmp_path, self.sync_file)
        except Exception as exc:
            if os.path.exists(tmp_path):
                os.remove(tmp_path)
            self._send_json(500, {"ok": False, "error": str(exc)})
            return

        note_count = (
            len(parsed["notes"])
            if isinstance(parsed, dict) and isinstance(parsed.get("notes"), list)
            else 1
        )
        self._send_json(
            200,
            {
                "ok": True,
                "savedTo": self.sync_file,
                "count": note_count,
                "sizeBytes": len(raw),
                "updatedAt": datetime.now(timezone.utc).isoformat(),
            },
        )


def main() -> None:
    parser = argparse.ArgumentParser(
        description="EasyQuill Raspberry Pi /tmp Sync-Server"
    )
    parser.add_argument("--host", default="0.0.0.0", help="Bind-Adresse (Standard: 0.0.0.0)")
    parser.add_argument("--port", type=int, default=8765, help="Port (Standard: 8765)")
    parser.add_argument("--file", default=DEFAULT_SYNC_FILE, help="Zielpfad (Standard: /tmp/easyquill_sync.json)")
    parser.add_argument("--token", default="", help="Optionaler PIN/Token für X-EasyQuill-Token")
    parser.add_argument("--cert", default="", help="Pfad zu TLS-Zertifikat (.pem) für HTTPS")
    parser.add_argument("--key", default="", help="Pfad zu TLS-Schlüssel (.pem) für HTTPS")
    args = parser.parse_args()

    EasyQuillSyncHandler.sync_file = args.file
    EasyQuillSyncHandler.auth_token = args.token.strip()

    server = ThreadingHTTPServer((args.host, args.port), EasyQuillSyncHandler)
    scheme = "http"
    if args.cert and args.key:
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        ctx.load_cert_chain(certfile=args.cert, keyfile=args.key)
        server.socket = ctx.wrap_socket(server.socket, server_side=True)
        scheme = "https"

    print(f"EasyQuill Pi-Sync läuft auf {scheme}://{args.host}:{args.port}")
    print(f"Speicherdatei: {args.file}")
    if EasyQuillSyncHandler.auth_token:
        print("Token-Schutz: AKTIV")
    server.serve_forever()


if __name__ == "__main__":
    main()
