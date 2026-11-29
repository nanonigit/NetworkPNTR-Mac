#!/usr/bin/env python3
"""Serve the shared synthetic log burst to the pinned browser on loopback only."""

from __future__ import annotations

import json
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse


FIXTURE_PATH = Path(__file__).resolve().parents[1] / "Fixtures" / "log-live-burst.json"
ALLOWED_ORIGIN = "http://127.0.0.1:8792"
FIXTURE = json.loads(FIXTURE_PATH.read_text(encoding="utf-8"))
OBSERVATIONS: list[dict[str, object]] = []
OBSERVATIONS_LOCK = threading.Lock()


def make_record(sequence: int) -> dict[str, object]:
    levels = FIXTURE["levels"]
    level_index = (sequence - FIXTURE["firstSequence"]) % len(levels)
    return {
        "seq": sequence,
        "ts": FIXTURE["timestamp"],
        "level": levels[level_index],
        "tag": FIXTURE["tag"],
        "text": f"{FIXTURE['textPrefix']}{sequence}",
    }


class FixtureHandler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def end_headers(self) -> None:
        origin = self.headers.get("Origin")
        if origin == ALLOWED_ORIGIN:
            self.send_header("Access-Control-Allow-Origin", ALLOWED_ORIGIN)
            self.send_header("Vary", "Origin")
        super().end_headers()

    def do_GET(self) -> None:
        path = urlparse(self.path).path
        if path == "/__fixture__/health":
            self.send_json(200, {"status": "ready", "syntheticOnly": True})
            return
        if path == "/__fixture__/observations":
            with OBSERVATIONS_LOCK:
                observations = list(OBSERVATIONS)
            self.send_json(200, observations)
            return
        if path == "/api/auth/status":
            self.send_json(200, {"initialized": True})
            return
        if path == "/api/health":
            self.send_json(200, {"ok": True, "service": "fixture", "version": "test"})
            return
        if path == "/api/intercept/pending":
            self.send_json(200, {"pending": []})
            return
        if path == "/api/update/check":
            self.send_json(
                200,
                {
                    "current": "test",
                    "mode": "binary",
                    "os": "darwin",
                    "arch": "arm64",
                    "repo": "fixture",
                    "has_backup": False,
                    "has_update": False,
                    "comparable": False,
                },
            )
            return
        if path != "/api/logs/stream":
            self.send_json(404, {"error": "not found"})
            return
        if self.headers.get("Origin") != ALLOWED_ORIGIN:
            self.send_json(403, {"error": "origin not allowed"})
            return

        raw_cursor = self.headers.get("Last-Event-ID", "0")
        try:
            cursor = int(raw_cursor or "0")
        except ValueError:
            self.send_json(400, {"error": "invalid event cursor"})
            return
        if cursor == 0:
            first, last = FIXTURE["firstSequence"], FIXTURE["snapshotLastSequence"]
        elif cursor == FIXTURE["snapshotLastSequence"]:
            first, last = cursor + 1, FIXTURE["recoveredLastSequence"]
        elif cursor == FIXTURE["recoveredLastSequence"]:
            first = last = FIXTURE["liveSequence"]
        elif cursor >= FIXTURE["liveSequence"]:
            self.send_response(204)
            self.end_headers()
            return
        else:
            self.send_json(409, {"error": "unexpected event cursor"})
            return

        with OBSERVATIONS_LOCK:
            OBSERVATIONS.append({"lastEventId": cursor, "first": first, "last": last})

        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream; charset=utf-8")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Connection", "close")
        self.end_headers()
        self.close_connection = True
        self.wfile.write(b"retry: 250\n\n")
        for sequence in range(first, last + 1):
            record = json.dumps(make_record(sequence), separators=(",", ":"))
            frame = f"id: {sequence}\ndata: {record}\n\n".encode("utf-8")
            self.wfile.write(frame)
        self.wfile.flush()

    def send_json(self, status: int, value: object) -> None:
        payload = json.dumps(value, separators=(",", ":")).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(payload)))
        self.send_header("Connection", "close")
        self.end_headers()
        self.wfile.write(payload)
        self.close_connection = True

    def log_message(self, format_string: str, *args: object) -> None:
        message = format_string % args
        message = message.replace(self.path, urlparse(self.path).path)
        print(message, flush=True)


if __name__ == "__main__":
    server = ThreadingHTTPServer(("127.0.0.1", 8791), FixtureHandler)
    print("Synthetic log fixture listening on http://127.0.0.1:8791", flush=True)
    server.serve_forever()
