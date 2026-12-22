"""Loopback-only JD adapter. Run `python3 -m ai.jd_adapter --help` from the repo root."""
from __future__ import annotations

import argparse
from datetime import date, datetime
from zoneinfo import ZoneInfo
import hmac
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
from threading import BoundedSemaphore

MAX_BODY = 524288


class InvalidAnalysis(ValueError):
    """The input/provider contract is incomplete or inconsistent."""


def analysis_date(payload):
    if "asOfDate" not in payload:
        return datetime.now(ZoneInfo("Asia/Ho_Chi_Minh")).date()
    value = payload["asOfDate"]
    try:
        parsed = date.fromisoformat(value)
    except (ValueError, TypeError) as failure:
        raise InvalidAnalysis("Invalid analysis date") from failure
    if parsed.isoformat() != value:
        raise InvalidAnalysis("Invalid analysis date")
    return parsed


def analyze(request: dict, *, mode: str, profile: str, snapshot: str, backend=None) -> dict:
    if not isinstance(request, dict) or any(request.get(key) != value for key, value in (
        ("mode", mode), ("profile", profile), ("legalSnapshot", snapshot)
    )):
        raise InvalidAnalysis("Configuration mismatch")
    text = request.get("analysisText")
    if not isinstance(text, str) or not text.strip() or len(text.encode("utf-8")) > 262144:
        raise InvalidAnalysis("Invalid analysis text")
    as_of = analysis_date(request)
    base = {"schemaVersion": "1", "mode": mode, "profile": profile,
            "legalSnapshot": snapshot, "asOfDate": as_of.isoformat(),
            "usage": {"available": False}}
    if mode == "stub":
        return {**base, "outcome": "NEEDS_REVIEW", "findings": [], "warnings": [
            "Chế độ thử nghiệm: chưa gọi AI hoặc kiểm tra căn cứ pháp luật."
        ]}
    if mode != "crawler" or backend is None:
        raise InvalidAnalysis("Real analysis backend is required")
    return {**base, **backend.analyze(text, as_of)}


def make_handler(*, mode: str, profile: str, snapshot: str, key: str, backend=None):
    capacity = BoundedSemaphore(2)
    class Handler(BaseHTTPRequestHandler):
        # Request paths and exception messages are not operational logs.
        def log_message(self, *args):
            pass

        def send_json(self, status, payload):
            body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
            if len(body) > MAX_BODY:
                status, body = 422, b'{"error":"INVALID_ANALYSIS"}'
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            if self.path != "/health":
                self.send_json(404, {"error": "NOT_FOUND"})
                return
            self.send_json(200, {"status": "ready", "mode": mode, "profile": profile,
                                 "legalSnapshot": snapshot})

        def do_POST(self):
            if self.path not in {"/analyze", "/chat"}:
                self.send_json(404, {"error": "NOT_FOUND"})
                return
            supplied = self.headers.get("X-GuardWork-AI-Key", "")
            if not hmac.compare_digest(supplied.encode(), key.encode()):
                self.send_json(401, {"error": "UNAUTHORIZED"})
                return
            if not capacity.acquire(blocking=False):
                self.send_json(429, {"error": "ANALYSIS_BUSY"})
                return
            try:
                self.connection.settimeout(15)
                length = int(self.headers.get("Content-Length", "0"))
                if length <= 0 or length > MAX_BODY or self.headers.get("Transfer-Encoding"):
                    self.send_json(413, {"error": "INVALID_BODY_SIZE"})
                    return
                raw = self.rfile.read(length)
                if len(raw) != length:
                    raise InvalidAnalysis("Incomplete body")
                payload = json.loads(raw)
                if self.path == "/chat":
                    if mode != "crawler" or backend is None:
                        self.send_json(503, {"error": "REAL_AI_REQUIRED"})
                        return
                    if not isinstance(payload, dict) or any(payload.get(field) != value for field, value in (
                        ("mode", mode), ("profile", profile), ("legalSnapshot", snapshot))):
                        raise InvalidAnalysis("Configuration mismatch")
                    question = payload.get("question")
                    if not isinstance(question, str) or not 1 <= len(question.strip()) <= 2000:
                        raise InvalidAnalysis("Invalid question")
                    as_of = analysis_date(payload)
                    report = {"schemaVersion": "1", "mode": mode, "profile": profile,
                        "legalSnapshot": snapshot, "asOfDate": as_of.isoformat(),
                        **backend.chat(question.strip(), as_of)}
                else:
                    report = analyze(payload, mode=mode, profile=profile, snapshot=snapshot, backend=backend)
                self.send_json(200, report)
            except (InvalidAnalysis, ValueError, TypeError, KeyError):
                self.send_json(422, {"error": "INVALID_ANALYSIS"})
            except Exception:
                self.send_json(503, {"error": "ANALYSIS_UNAVAILABLE"})
            finally:
                capacity.release()

    return Handler


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=("stub", "crawler"), default="stub")
    parser.add_argument("--port", type=int, default=8011)
    parser.add_argument("--profile", default="jd-local-v1")
    parser.add_argument("--snapshot", default="stub-v1")
    parser.add_argument("--crawler", type=Path, default=Path(__file__).resolve().parents[2] / "crawler")
    parser.add_argument("--check", action="store_true", help="Validate real dependencies without starting HTTP or calling AI")
    args = parser.parse_args()
    key = os.environ.get("GUARDWORK_AI_SHARED_KEY", "local-development-only")
    if len(key) < 16:
        parser.error("GUARDWORK_AI_SHARED_KEY must contain at least 16 characters")
    backend = None
    if args.mode == "crawler":
        if args.snapshot == "stub-v1":
            parser.error("Crawler mode requires an explicit --snapshot identifier")
        from ai.crawler_backend import create_backend
        try:
            backend = create_backend(args.crawler)
        except Exception as failure:
            parser.exit(1, f"Cannot initialize real analysis ({type(failure).__name__}). "
                        "Check timeline URL/model or local crawler dependencies, key and corpus.\n")
    if args.check:
        print(json.dumps({"status": "ready", "mode": args.mode, "profile": args.profile,
                          "legalSnapshot": args.snapshot, "model": getattr(backend, "model", None)}))
        if backend is not None:
            backend.close()
        return
    server = ThreadingHTTPServer(("127.0.0.1", args.port), make_handler(
        mode=args.mode, profile=args.profile, snapshot=args.snapshot, key=key, backend=backend))
    print(f"JD adapter: http://127.0.0.1:{args.port}; mode={args.mode}; profile={args.profile}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
        if backend is not None:
            backend.close()


if __name__ == "__main__":
    main()
