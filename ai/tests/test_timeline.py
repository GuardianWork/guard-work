"""HTTP contract fixtures and optional cross-repository tests without provider calls."""
from datetime import date, datetime
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import sys
from threading import Thread
import unittest
from unittest.mock import patch
from urllib.error import HTTPError
from urllib.request import Request, urlopen
from zoneinfo import ZoneInfo

from ai.crawler_backend import create_backend
from ai.jd_adapter import make_handler

BOUNDARIES = {
    "1994-12-31": None, "1995-01-01": "doc:10427", "1998-06-01": "doc:10427",
    "2013-04-30": "doc:10427", "2013-05-01": "doc:27615", "2018-06-01": "doc:27615",
    "2020-12-31": "doc:27615", "2021-01-01": "doc:139264", "2023-06-01": "doc:139264",
}
OLD = dict(id="doc:10427", title="Bộ luật Lao động 1994", number="Không số",
           validFrom="1995-01-01", validTo="2013-05-01", effectiveStatus=None, applicability="UNVERIFIED")
CURRENT = dict(OLD, id="doc:139264", title="Bộ luật Lao động 2019", number="45/2019/QH14",
               validFrom="2021-01-01", validTo=None)
HISTORY = dict(index=0, document=OLD, purpose="HISTORICAL_ONLY", nodeId="doc:10427:art:163",
               label="Điều 163", quote="Hội đồng hoà giải lao động cơ sở")
JD = "  📋 Tuyển dụng"


class Fixture(BaseHTTPRequestHandler):
    def do_POST(self):
        payload = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        self.server.received = (self.path, payload)
        self.send_response(self.server.status)
        self.end_headers()
        self.wfile.write(json.dumps({"asOfDate": payload["asOfDate"], "warnings": [], "document": CURRENT,
                                     **self.server.reply}).encode())

    def log_message(self, *args):
        pass


class TimelineTest(unittest.TestCase):
    def server(self, handler):
        server = HTTPServer(("127.0.0.1", 0), handler)
        self.addCleanup(server.server_close)
        Thread(target=server.serve_forever, args=(0.01,), daemon=True).start()
        self.addCleanup(server.shutdown)
        return server

    def setUp(self):
        self.crawler = self.server(Fixture)
        self.crawler.status = 200
        self.crawler.reply = dict(mode="timeline", status="INSUFFICIENT_CONTEXT", answer="Thiếu căn cứ",
                                  articles=[], historicalReferences=[HISTORY])
        with patch.dict(os.environ, GUARDWORK_AI_TIMELINE_URL=f"http://127.0.0.1:{self.crawler.server_port}",
                        GUARDWORK_AI_TIMELINE_MODEL="test-model"):
            backend = create_backend(None)
        self.adapter = self.server(make_handler(mode="crawler", profile="p", snapshot="s", key="test", backend=backend))

    def call(self, day="2023-06-01", chat=True):
        payload = dict(mode="crawler", profile="p", legalSnapshot="s")
        if day is not None:
            payload["asOfDate"] = day
        payload["question" if chat else "analysisText"] = "Thử việc?" if chat else JD
        path = "chat" if chat else "analyze"
        request = Request(f"http://127.0.0.1:{self.adapter.server_port}/{path}", json.dumps(payload).encode(),
                          {"X-GuardWork-AI-Key": "test"})
        try:
            with urlopen(request, timeout=5) as response:
                return json.load(response)
        except HTTPError as failure:
            failure.close()
            raise

    def test_history_and_unicode_offsets(self):
        chat = self.call()
        self.assertEqual(("/api/chat", {"question": "Thử việc?", "asOfDate": "2023-06-01"}), self.crawler.received)
        self.assertEqual(["crawler", "test-model", [], [HISTORY]],
                         [chat[k] for k in ("mode", "model", "citations", "historicalReferences")])
        finding = dict(locus=dict(start=2, end=12, span_text="Tuyển dụng"), verdict="NEEDS_REVIEW",
                       severity="low", risk_type="Review", audit={"downgrade_reason": "Review"}, citations=[])
        self.crawler.reply = dict(status="NEEDS_REVIEW", findings=[finding], historicalReferences=[HISTORY])
        report = self.call(chat=False)
        self.assertEqual(("/api/jd/analyze", {"jd": JD, "asOfDate": "2023-06-01"}), self.crawler.received)
        self.assertEqual([HISTORY], report["historicalReferences"])
        result = report["findings"][0]
        self.assertEqual("Tuyển dụng", JD[result["start"]:result["end"]])
        self.assertEqual([], result["citations"])
        finding["locus"]["start"] = -1
        with self.assertRaises(HTTPError):
            self.call(chat=False)

    def test_bad_dates_history_and_errors_never_trigger_a_current_day_retry(self):
        self.assertEqual(datetime.now(ZoneInfo("Asia/Ho_Chi_Minh")).date().isoformat(), self.call(None)["asOfDate"])
        for invalid in ("20230201", "2023-02-29"):
            with self.assertRaises(HTTPError):
                self.call(invalid)
        for change in (dict(index=1), dict(quote=" "), dict(nodeId="doc:139264:art:1"),
                       dict(document=dict(OLD, validTo="2024-01-01")), dict(purpose="CURRENT")):
            self.crawler.reply["historicalReferences"] = [dict(HISTORY, **change)]
            with self.assertRaises(HTTPError):
                self.call()
        for status, expected in ((400, 422), (503, 503)):
            self.crawler.status = status
            with self.assertRaises(HTTPError) as error:
                self.call("2018-06-01")
            self.assertEqual(expected, error.exception.code)
            self.assertEqual("2018-06-01", self.crawler.received[1]["asOfDate"])

    def test_primary_jd_quotes_must_belong_to_the_selected_document(self):
        citation = dict(node_id="doc:139264:art:26", label="Điều 26", doc_num=CURRENT["number"],
                        eff_status="", quote="Tiền lương", quote_grounded=True, applicability="UNVERIFIED")
        finding = dict(locus=dict(start=2, end=12, span_text="Tuyển dụng"), verdict="NEEDS_REVIEW",
                       severity="low", risk_type="Review", rationale={"conflict": "Review"}, citations=[citation])
        self.crawler.reply = dict(status="NEEDS_REVIEW", findings=[finding])
        report = self.call(chat=False)
        self.assertEqual("doc:139264:art:26", report["findings"][0]["citations"][0]["nodeId"])
        citation["node_id"] = HISTORY["nodeId"]
        with self.assertRaises(HTTPError):
            self.call(chat=False)
        self.crawler.reply["asOfDate"] = "2022-01-01"
        self.crawler.reply["findings"] = []
        self.crawler.reply["meta"] = {"candidates": 0}
        with self.assertRaises(HTTPError):
            self.call(chat=False)

    def test_empty_review_requires_reason(self):
        for meta in ({}, {"candidates": False}, {"candidates": 1}):
            self.crawler.reply = dict(status="NEEDS_REVIEW", findings=[], meta=meta)
            with self.assertRaises(HTTPError):
                self.call(chat=False)
        self.crawler.reply["meta"] = {"candidates": 0}
        self.assertEqual("NEEDS_REVIEW", self.call(chat=False)["outcome"])

    @unittest.skipUnless(os.getenv("GUARDWORK_TEST_LABOR_NODES"), "Requires crawler and Labor Code export")
    def test_real_crawler_selects_the_document_on_both_routes(self):
        sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "crawler"))
        self.addCleanup(sys.path.pop, 0)
        from graph import qa_server
        corpus = qa_server.LaborCorpus(Path(os.environ["GUARDWORK_TEST_LABOR_NODES"]))
        server = self.server(qa_server.ChatbotHTTPHandler)
        server.corpus = corpus
        from ai.timeline import TimelineBackend
        backend = TimelineBackend(f"http://127.0.0.1:{server.server_port}", "fixture")

        def generate(system, user, **kwargs):
            if user.startswith("JD TEXT:"):
                return '{"risks":[]}'
            source = json.loads(user)["sources"][0]
            return json.dumps(dict(id=source["id"], quote=source["text"][:50], answer="Test"))

        with patch.object(qa_server, "_generate", generate):
            for day, expected in BOUNDARIES.items():
                when = date.fromisoformat(day)
                chat = backend.chat("Lương thử việc", when)
                jd = backend.analyze(JD, when)
                for result in (chat, jd):
                    self.assertEqual(expected, (result["document"] or {}).get("id"))
                self.assertEqual("NEEDS_REVIEW", jd["outcome"])
                self.assertEqual({"candidates": 0} if expected else {"reason": "NO_UNIQUE_DOCUMENT"}, jd["meta"])
                self.assertEqual(bool(expected), bool(chat["citations"]))

        def historical(system, user, **kwargs):
            prompt = json.loads(user)
            matches = []
            for item in prompt.get("items", []):
                for source in item["sources"]:
                    if source["id"] == HISTORY["nodeId"]:
                        matches.append(dict(index=item["index"], id=source["id"], quote=source["text"][:80]))
            return json.dumps({"matches": matches})

        with patch.object(qa_server, "_generate", historical):
            chat = backend.chat("Hội đồng hoà giải lao động cơ sở được thành lập trong doanh nghiệp "
                                "sử dụng từ bao nhiêu người lao động?", date(2023, 6, 1))
            self.assertEqual("INSUFFICIENT_CONTEXT", chat["status"])
            self.assertEqual([], chat["citations"])
            self.assertEqual(HISTORY["nodeId"], chat["historicalReferences"][0]["nodeId"])
