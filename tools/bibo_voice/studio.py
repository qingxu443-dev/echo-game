"""Local browser Pitch-Contour Studio for ECHO Bibo Voice (stdlib only)."""

from __future__ import annotations

import argparse
import base64
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import re
import sys
import threading
from typing import Any
import webbrowser

if __package__ in (None, ""):
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from tools.bibo_voice.prosody import build_score, load_voice_catalog, save_voice_catalog
from tools.bibo_voice.synth import SAMPLE_RATE, pcm_to_wav_bytes, render_score

STUDIO_HTML = Path(__file__).resolve().parent / "studio.html"
VOICE_ID_RE = re.compile(r"^[a-z][a-z0-9_]{1,31}$")


def _read_json_body(handler: BaseHTTPRequestHandler) -> dict[str, Any]:
    length = int(handler.headers.get("Content-Length", "0"))
    raw = handler.rfile.read(length) if length > 0 else b"{}"
    return json.loads(raw.decode("utf-8"))


def _send_json(handler: BaseHTTPRequestHandler, payload: dict[str, Any], status: int = HTTPStatus.OK) -> None:
    body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    handler.send_response(status)
    handler.send_header("Content-Type", "application/json; charset=utf-8")
    handler.send_header("Content-Length", str(len(body)))
    handler.send_header("Cache-Control", "no-store")
    handler.end_headers()
    handler.wfile.write(body)


def _send_bytes(handler: BaseHTTPRequestHandler, data: bytes, content_type: str) -> None:
    handler.send_response(HTTPStatus.OK)
    handler.send_header("Content-Type", content_type)
    handler.send_header("Content-Length", str(len(data)))
    handler.send_header("Cache-Control", "no-store")
    handler.end_headers()
    handler.wfile.write(data)


class StudioHandler(BaseHTTPRequestHandler):
    def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
        return

    def do_GET(self) -> None:
        if self.path in ("/", "/index.html"):
            _send_bytes(self, STUDIO_HTML.read_bytes(), "text/html; charset=utf-8")
            return
        if self.path == "/api/catalog":
            _send_json(self, load_voice_catalog())
            return
        self.send_error(HTTPStatus.NOT_FOUND)

    def do_POST(self) -> None:
        try:
            data = _read_json_body(self)
        except Exception as exc:
            _send_json(self, {"error": f"Invalid JSON: {exc}"}, HTTPStatus.BAD_REQUEST)
            return

        if self.path == "/api/score":
            try:
                score = build_score(
                    text=str(data.get("text", "")),
                    voice_id=str(data.get("voice_id", "guide")),
                    mood_id=str(data.get("mood_id", "neutral")),
                    speed=float(data.get("speed", 1.0)),
                    seed=int(data.get("seed", 0)),
                    voice_overrides=data.get("voice_overrides") or None,
                    token_overrides=data.get("token_overrides") or None,
                )
                _send_json(self, {"score": score})
            except Exception as exc:
                _send_json(self, {"error": str(exc)}, HTTPStatus.BAD_REQUEST)
            return

        if self.path == "/api/render":
            try:
                score = build_score(
                    text=str(data.get("text", "")),
                    voice_id=str(data.get("voice_id", "guide")),
                    mood_id=str(data.get("mood_id", "neutral")),
                    speed=float(data.get("speed", 1.0)),
                    seed=int(data.get("seed", 0)),
                    voice_overrides=data.get("voice_overrides") or None,
                    token_overrides=data.get("token_overrides") or None,
                )
                pcm = render_score(score)
                wav_bytes = pcm_to_wav_bytes(pcm, SAMPLE_RATE)
                _send_json(self, {
                    "score": score,
                    "sample_rate": SAMPLE_RATE,
                    "duration_ms": round(len(pcm) / 2 / SAMPLE_RATE * 1000.0, 1),
                    "wav_base64": base64.b64encode(wav_bytes).decode("ascii"),
                })
            except Exception as exc:
                _send_json(self, {"error": str(exc)}, HTTPStatus.BAD_REQUEST)
            return

        if self.path == "/api/save-voice":
            try:
                voice_id = str(data.get("voice_id", "")).strip()
                profile = data.get("profile")
                if not VOICE_ID_RE.match(voice_id):
                    raise ValueError("voice_id must match ^[a-z][a-z0-9_]{1,31}$ (e.g. guide, tutor_cat)")
                if not isinstance(profile, dict):
                    raise ValueError("profile must be a JSON object")
                catalog = load_voice_catalog()
                base = dict(catalog["voices"].get(voice_id, catalog["voices"]["guide"]))
                allowed_keys = {
                    "name", "tag", "accent_color", "scale", "formant",
                    "max_dur", "hold", "chirp", "fall", "gain", "step", "gap",
                    "q1", "q2", "vibrato_depth", "vibrato_hz", "drive",
                }
                for k, v in profile.items():
                    if k in allowed_keys:
                        base[k] = v
                shift = float(profile.get("midi_shift", 0.0) or 0.0)
                if abs(shift) > 1e-6 and isinstance(base.get("scale"), list):
                    base["scale"] = [round(float(m) + shift, 1) for m in base["scale"]]
                catalog["voices"][voice_id] = base
                save_voice_catalog(catalog)
                _send_json(self, {"ok": True, "voice_id": voice_id, "catalog": catalog})
            except Exception as exc:
                _send_json(self, {"error": str(exc)}, HTTPStatus.BAD_REQUEST)
            return

        self.send_error(HTTPStatus.NOT_FOUND)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Launch the local ECHO Bibo Voice Pitch-Contour Studio.")
    parser.add_argument("--host", default="127.0.0.1", help="Bind address (default: 127.0.0.1).")
    parser.add_argument("--port", type=int, default=0, help="Port number (0 picks an open local port).")
    parser.add_argument("--no-open", action="store_true", help="Do not auto-open the web browser.")
    args = parser.parse_args(argv)

    server = ThreadingHTTPServer((args.host, args.port), StudioHandler)
    actual_port = server.server_address[1]
    url = f"http://{args.host}:{actual_port}/"
    print(f"ECHO Bibo Voice Studio running at {url}")
    print("Press Ctrl+C to stop.")
    if not args.no_open:
        threading.Timer(0.25, lambda: webbrowser.open(url)).start()
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStudio stopped.")
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
