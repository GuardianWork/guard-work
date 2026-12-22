import json
import unittest
from datetime import date
from http.server import HTTPServer
from threading import Thread
from urllib.request import Request, urlopen
from urllib.error import HTTPError

from ai.legal_chat import LegalChatAnalyzer
from ai.jd_adapter import make_handler
from ai.article_search import ArticleSearch


class LegalChatTest(unittest.TestCase):
    def test_scoped_ranking_prefers_distinctive_words_over_common_question_wording(self):
        article = {"node_id": "article:17", "text": "Giữ bản chính giấy tờ tùy thân của người lao động."}
        common = [{"node_id": f"article:{index}", "text": "Công ty quy định thời gian làm việc cho người lao động. " * 10}
                  for index in range(20, 30)]
        search = ArticleSearch([article, *common])
        self.assertEqual("article:17", search.search(
            "Công ty giữ bản chính CCCD của tôi trong thời gian làm việc. Tôi nên kiểm tra quy định nào?")[0]["node_id"])
        self.assertEqual([], search.search("?!"))

    def analyze(self, result, provisions=None):
        return LegalChatAnalyzer(generate=lambda *_: json.dumps(result), retrieve=lambda _: (
            provisions if provisions is not None else [{
                "node_id": "doc:139264:art:25", "label": "Điều 25", "doc_num": "45/2019/QH14",
                "text": "Không quá 60 ngày. Chỉ được thử việc một lần.", "eff_status": "Hết hiệu lực một phần",
            }])).chat("Thử việc?", date(2026, 11, 14))

    def test_answer_citations_are_grounded_and_temporal_uncertainty_is_visible(self):
        report = self.analyze({"status": "ANSWERED", "answer": "Theo Điều 25: không quá 60 ngày.",
            "citations": [{"nodeId": "doc:139264:art:25", "quote": "Không quá 60 ngày."}]})
        self.assertEqual("ANSWERED", report["status"])
        self.assertTrue(report["citations"][0]["quoteGrounded"])
        self.assertEqual("UNVERIFIED", report["citations"][0]["applicability"])
        self.assertTrue(report["warnings"])

    def test_chat_uses_only_trusted_metadata_outside_the_prompt(self):
        metadata = {"sourceUrl": "https://vbpl.vn/van-ban/chi-tiet/139264",
                    "htmlId": "de39de50-315d-11f1-88bf-c3003d76fa60",
                    "versionId": "doc:139264:art:17", "versionValidFrom": "2021-01-01",
                    "versionValidTo": "2026-01-01", "availability": "AVAILABLE"}
        source = {"node_id": "doc:139264:art:17", "label": "Điều 17", "text": "Giữ bản chính",
                  "doc_num": "45/2019/QH14", "eff_status": "", "metadata": metadata}

        def generate(_, prompt):
            self.assertNotIn("sourceUrl", prompt)
            return json.dumps({"status": "ANSWERED", "answer": "Điều 17", "citations": [
                {"nodeId": source["node_id"], "quote": source["text"], "versionId": "fake",
                 "sourceUrl": "https://example.org"}]})

        report = LegalChatAnalyzer(generate=generate, retrieve=lambda _: [source]).chat(
            "Điều 17", date(2025, 12, 31))
        self.assertEqual(metadata, {key: report["citations"][0][key] for key in metadata})

    def test_unknown_sources_fabricated_quotes_and_unattributed_answers_fail(self):
        for citations in ([], [{"nodeId": "unknown", "quote": "Không quá 60 ngày."}],
                          [{"nodeId": "doc:139264:art:25", "quote": "A fabricated legal quotation"}]):
            with self.subTest(citations=citations), self.assertRaises(ValueError):
                self.analyze({"status": "ANSWERED", "answer": "A model answer", "citations": citations})

    def test_missing_evidence_abstains_without_calling_provider(self):
        report = LegalChatAnalyzer(generate=lambda *_: self.fail("Provider must not be called"),
            retrieve=lambda _: []).chat("Ngoài phạm vi?", date(2026, 11, 14))
        self.assertEqual("INSUFFICIENT_CONTEXT", report["status"])
        self.assertEqual([], report["citations"])

    def test_model_abstention_cannot_carry_an_unvalidated_answer(self):
        report = self.analyze({"status": "INSUFFICIENT_CONTEXT", "answer": "Invented legal advice", "citations": []})
        self.assertNotIn("Invented", report["answer"])
        with self.assertRaises(ValueError):
            self.analyze({"status": "ANSWERED", "answer": "", "citations": []})

    def test_chat_http_requires_auth_real_mode_and_matching_identity(self):
        class Backend:
            def chat(self, question, as_of):
                return {"status": "INSUFFICIENT_CONTEXT", "answer": "Insufficient evidence",
                        "citations": [], "warnings": [], "model": "test-provider"}
        key = "test-key-not-a-secret"
        payload = {"mode": "crawler", "profile": "test-v1", "legalSnapshot": "labor-test",
                   "asOfDate": "2026-11-14", "question": "Thử việc?"}
        for mode in ("stub", "crawler"):
            with HTTPServer(("127.0.0.1", 0), make_handler(mode=mode, profile="test-v1",
                    snapshot="labor-test", key=key, backend=Backend())) as server:
                thread = Thread(target=server.serve_forever, daemon=True)
                thread.start()
                try:
                    base = f"http://127.0.0.1:{server.server_port}"
                    with urlopen(base + "/health", timeout=3) as response:
                        self.assertEqual(mode, json.load(response)["mode"])
                    def call(body, supplied_key=key):
                        return urlopen(Request(base + "/chat", data=json.dumps(body).encode(),
                            headers={"Content-Type": "application/json", "X-GuardWork-AI-Key": supplied_key}), timeout=3)
                    with self.assertRaises(HTTPError) as failure:
                        call(payload, "wrong")
                    self.assertEqual(401, failure.exception.code)
                    failure.exception.close()
                    if mode == "stub":
                        with self.assertRaises(HTTPError) as failure:
                            call(payload)
                        self.assertEqual(503, failure.exception.code)
                        failure.exception.close()
                    else:
                        with call(payload) as response:
                            report = json.load(response)
                            self.assertEqual("crawler", report["mode"])
                            self.assertEqual("labor-test", report["legalSnapshot"])
                        for invalid in ({**payload, "legalSnapshot": "wrong"}, {**payload, "question": " "}):
                            with self.assertRaises(HTTPError) as failure:
                                call(invalid)
                            self.assertEqual(422, failure.exception.code)
                            failure.exception.close()
                finally:
                    server.shutdown()
                    thread.join(timeout=3)


class DatedRetrievalTest(unittest.TestCase):
    def test_same_process_selects_only_the_requested_version_and_its_own_anchor(self):
        from unittest.mock import MagicMock
        from ai.crawler_backend import CrawlerBackend

        backend = CrawlerBackend.__new__(CrawlerBackend)
        backend.document_id = "doc:139264"
        backend.driver = MagicMock()
        backend.database = "test"
        backend.model = "test"
        backend.ground = MagicMock()
        backend.ground._art_num.return_value = "17"
        backend.validity = MagicMock()
        article = "doc:139264:art:17"
        changed = article + "@2026-01-01"
        backend.sources = {
            key: {"id": key, "label": "Điều 17", "text": text, "doc_num": "45/2019/QH14",
                  "eff": "", "source_url": "https://vbpl.vn/van-ban/chi-tiet/139264", "html_id": anchor}
            for key, text, anchor in [(article, "Original", "de39de50-315d-11f1-88bf-c3003d76fa60"),
                                      (changed, "Amended", None)]}
        backend.article_search = ArticleSearch([{"node_id": article, "text": row["text"]}
                                                for row in backend.sources.values()])

        def resolve(rows, day, **markers):
            if markers.get("point") == "a":
                return dict(version_id=changed, text="Part", status="AVAILABLE",
                            applicability="UNVERIFIED", valid_from="2026-01-01", valid_to=None)
            if markers.get("clause") == "8a":
                return {"status": "RECONSTRUCTED"}
            old = day < "2026-01-01"
            return dict(version_id=article if old else changed, text="Original" if old else "Amended",
                        status="AVAILABLE", applicability="UNVERIFIED",
                        valid_from="2021-01-01" if old else "2026-01-01",
                        valid_to="2026-01-01" if old else None)

        backend.validity.resolve.side_effect = resolve

        def generate(_, prompt, **options):
            evidence = json.loads(prompt)["evidence"]
            self.assertEqual(1, len(evidence))
            return json.dumps({"status": "ANSWERED", "answer": "Answer",
                               "citations": [{"nodeId": article, "quote": evidence[0]["text"]}]})

        backend.generate = generate
        before = backend.chat("Điều 17 Original", date(2025, 12, 31))["citations"][0]
        after = backend.chat("Amended", date(2026, 1, 1))["citations"][0]
        self.assertEqual(("Original", article, "2026-01-01"),
                         (before["quote"], before["versionId"], before["versionValidTo"]))
        self.assertTrue(before["htmlId"])
        self.assertEqual(("Amended", changed, None), (after["quote"], after["versionId"], after["htmlId"]))
        self.assertEqual(2, backend.validity.timeline.call_count)
        point = backend.chat("điểm a khoản 1 Điều 17", date(2026, 1, 1))
        self.assertEqual("Amended", point["citations"][0]["quote"])
        missing = backend.chat("khoản 8a Điều 17", date(2026, 1, 1))
        self.assertEqual("INSUFFICIENT_CONTEXT", missing["status"])
        self.assertEqual([], missing["citations"])


if __name__ == "__main__":
    unittest.main()
