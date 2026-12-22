"""Translate the private crawler timeline API into GuardWork v1 reports."""
from datetime import date
from http.client import HTTPConnection, HTTPSConnection
import json
import re
from urllib.parse import urlsplit

from ai.jd_adapter import InvalidAnalysis, MAX_BODY


def require(condition):
    if not condition:
        raise InvalidAnalysis("Invalid timeline response")


def day(value):
    parsed = date.fromisoformat(value)
    require(parsed.isoformat() == value)
    return parsed


def text(value):
    require(isinstance(value, str) and value.strip())
    return value


def document(raw, as_of, historical=False):
    require(isinstance(raw, dict) and re.fullmatch(r"doc:[0-9]+", raw["id"]))
    start = day(raw["validFrom"])
    end = day(raw["validTo"]) if raw["validTo"] is not None else None
    if historical:
        require(end is not None and start < end <= as_of)
    else:
        require(start <= as_of and (end is None or as_of < end))
    require(raw["applicability"] == "UNVERIFIED")
    require(raw["effectiveStatus"] is None or isinstance(raw["effectiveStatus"], str))
    return dict(id=raw["id"], title=text(raw["title"]), number=text(raw["number"]),
                validFrom=raw["validFrom"], validTo=raw["validTo"],
                effectiveStatus=raw["effectiveStatus"], applicability="UNVERIFIED")


def article(node, doc):
    require(doc and re.fullmatch(doc["id"] + r":art:[0-9]+[a-zđ]?", node))
    return node


def citation(item, doc, chat=False):
    require(doc and item["doc_num"] == doc["number"] and item["applicability"] == "UNVERIFIED")
    # dated_api emits cited_in_answer only after matching the quote against the selected hit.
    require(item["cited_in_answer" if chat else "quote_grounded"] is True)
    return dict(nodeId=article(item["id" if chat else "node_id"], doc),
                label=text(item["dieu" if chat else "label"]), documentNumber=doc["number"],
                effectiveStatus=item.get("eff_status") or "", quote=text(item["quote"]),
                quoteGrounded=True, applicability="UNVERIFIED")


def references(items, doc, as_of, count):
    require(isinstance(items, list))
    result = []
    for item in items:
        index = item["index"]
        require(type(index) is int and 0 <= index < count and item["purpose"] == "HISTORICAL_ONLY")
        old = document(item["document"], as_of, historical=True)
        require(doc and old["id"] != doc["id"])
        result.append(dict(index=index, document=old, nodeId=article(item["nodeId"], old),
                           label=text(item["label"]), quote=text(item["quote"]), purpose="HISTORICAL_ONLY"))
    return result


class TimelineBackend:
    def __init__(self, url, model):
        self.url = urlsplit(url)
        if (self.url.scheme not in ("http", "https") or not self.url.hostname or self.url.username
                or self.url.path not in ("", "/") or self.url.query or self.url.fragment):
            raise ValueError("Expected private timeline service origin")
        self.model = text(model)

    def close(self):
        pass  # Connections are per request.

    def _post(self, path, payload, as_of):
        connection = HTTPSConnection if self.url.scheme == "https" else HTTPConnection
        client = connection(self.url.hostname, self.url.port, timeout=640)
        try:
            body = json.dumps(dict(payload, asOfDate=as_of.isoformat()), ensure_ascii=False).encode()
            client.request("POST", path, body, {"Content-Type": "application/json"})
            response = client.getresponse()
            if response.status == 400:
                raise InvalidAnalysis("Crawler rejected input")
            if response.status != 200:
                raise OSError("Timeline unavailable")
            data = response.read(MAX_BODY + 1)
        finally:
            client.close()
        require(len(data) <= MAX_BODY)
        raw = json.loads(data)
        require(isinstance(raw, dict) and raw["asOfDate"] == as_of.isoformat())
        doc = None if raw["document"] is None else document(raw["document"], as_of)
        require(isinstance(raw["warnings"], list) and all(isinstance(w, str) for w in raw["warnings"]))
        return raw, dict(document=doc, warnings=raw["warnings"], model=self.model, usage={"available": False})

    def chat(self, question, as_of):
        raw, report = self._post("/api/chat", {"question": question}, as_of)
        status, doc = raw["status"], report["document"]
        require(raw["mode"] == "timeline" and status in ("ANSWERED", "INSUFFICIENT_CONTEXT"))
        require(isinstance(raw["articles"], list))
        citations = [citation(item, doc, chat=True) for item in raw["articles"]] if status == "ANSWERED" else []
        require(status != "ANSWERED" or citations)
        return dict(report, answer=text(raw["answer"]), status=status, citations=citations,
                    historicalReferences=references(raw.get("historicalReferences", []), doc, as_of, 1))

    def analyze(self, source, as_of):
        raw, report = self._post("/api/jd/analyze", {"jd": source}, as_of)
        status, doc = raw["status"], report["document"]
        require(raw.get("as_of_date", raw["asOfDate"]) == raw["asOfDate"])
        require(status in ("NEEDS_REVIEW", "OUT_OF_SCOPE") and isinstance(raw["findings"], list))
        require(status != "OUT_OF_SCOPE" or not raw["findings"])
        if status == "NEEDS_REVIEW" and not raw["findings"]:
            meta = raw["meta"]
            if meta.get("reason") == "NO_UNIQUE_DOCUMENT" and doc is None:
                report["meta"] = {"reason": "NO_UNIQUE_DOCUMENT"}
            else:
                require(type(meta.get("candidates")) is int and meta["candidates"] == 0)
                report["meta"] = {"candidates": 0}
        findings = []
        offset = len(source) - len(source.lstrip())
        for item in raw["findings"]:
            locus = item["locus"]
            start, end = locus["start"], locus["end"]
            require(type(start) is int and type(end) is int and 0 <= start < end <= len(source.strip()))
            require(source[offset + start:offset + end] == locus["span_text"])
            require(item["verdict"] == "NEEDS_REVIEW" and item["severity"] in ("high", "medium", "low"))
            explanation = item.get("rationale", {}).get("conflict") or item["audit"]["downgrade_reason"]
            findings.append(dict(start=start + offset, end=end + offset, spanText=locus["span_text"],
                                 riskType=text(item["risk_type"]), severity=item["severity"],
                                 verdict=item["verdict"], explanation=text(explanation),
                                 citations=[citation(c, doc) for c in item["citations"]]))
        return dict(report, outcome=status, findings=findings,
                    historicalReferences=references(raw.get("historicalReferences", []), doc, as_of, len(findings)))
