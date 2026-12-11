"""Verify a freshly imported default GW-125 batch against the running local API."""

import argparse
import hashlib
import json
from collections import defaultdict
from pathlib import Path
from urllib.error import HTTPError
from urllib.parse import urlsplit
from urllib.request import Request, urlopen

from bulk import BOUNDARIES, MULTI_PAGE_MARKER

LUONG_OWNER = "demo_owner_luong_bac_may"
NHIP_OWNER = "demo_owner_nhip_lam_van"


def request(base, route, token=None, body=None, expected_status=200):
    headers = {"X-Guardian-Portal": "public"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if body is not None:
        headers["Content-Type"] = "application/json"
        body = json.dumps(body).encode()
    try:
        with urlopen(Request(base + route, body, headers), timeout=20) as response:
            if response.status != expected_status:
                raise ValueError(
                    f"{route} returned HTTP {response.status}, expected {expected_status}"
                )
            if response.headers.get_content_type() == "application/pdf":
                return response.read()
            return json.load(response)["data"]
    except HTTPError as error:
        if error.code == expected_status:
            return None
        raise ValueError(
            f"{route} returned HTTP {error.code}, expected {expected_status}"
        ) from None


def login(base, username):
    return request(
        base,
        "/api/auth/login",
        body={"usernameOrEmail": username, "password": "GuardWork123!"},
    )["accessToken"]


def check_pages(base, route, token, expected, query=""):
    expected_ids = sorted((app["id"] for app in expected), reverse=True)
    found_ids = []
    for offset in range(0, len(expected_ids) + 20, 20):
        page = request(base, f"{route}?page={offset // 20}{query}", token)
        ids = [item["id"] for item in page["content"]]
        if (
            ids != expected_ids[offset : offset + 20]
            or page["totalElements"] != len(expected_ids)
            or page["pageSize"] != 20
        ):
            raise ValueError(
                f"unexpected ordering, count or page size for {route}, offset {offset}{query}"
            )
        found_ids.extend(ids)
    if found_ids != expected_ids:
        raise ValueError(f"Applications missing or duplicated for {route}{query}")


def verify(base, workload, download):
    candidates = {
        candidate["candidateKey"]: candidate for candidate in workload["candidates"]
    }
    groups = defaultdict(list)
    for application in workload["applications"]:
        groups[application["marker"]].append(application)
    owner = login(base, LUONG_OWNER)
    other_owner = login(base, NHIP_OWNER)
    empty = next(marker for marker, count in BOUNDARIES.items() if count == 0)
    full = next(marker for marker, count in BOUNDARIES.items() if count == 20)
    if (
        len(groups[empty])
        or len(groups[full]) != 20
        or len(groups[MULTI_PAGE_MARKER]) <= 20
    ):
        raise ValueError("batch does not contain the default pagination scenarios")

    for marker, token in (
        (empty, other_owner),
        (full, owner),
        (MULTI_PAGE_MARKER, owner),
    ):
        job_id = workload["postingIds"][marker]
        route = f"/api/companies/me/jobs/{job_id}/applications"
        applications = groups[marker]
        check_pages(base, route, token, applications)
        if applications:
            for status, reviewed in (("SUBMITTED", False), ("UNDER_REVIEW", True)):
                expected = [app for app in applications if app["reviewed"] == reviewed]
                check_pages(base, route, token, expected, f"&status={status}")

    sample = next(app for app in groups[full] if app["reviewed"])
    candidate = candidates[sample["candidateKey"]]
    route = f"/api/companies/me/jobs/{sample['jobId']}/applications"
    detail_route = f"{route}/{sample['id']}"
    detail = request(base, detail_route, owner)
    if [entry["toStatus"] for entry in detail["history"]] != [
        "SUBMITTED",
        "UNDER_REVIEW",
    ]:
        raise ValueError("unexpected Application Status History")
    request(base, route, other_owner, expected_status=404)
    request(base, detail_route, other_owner, expected_status=404)
    request(base, detail_route + "/cv", other_owner, expected_status=404)
    candidate_token = login(base, candidate["username"])
    candidate_applications = [
        app
        for app in workload["applications"]
        if app["candidateKey"] == candidate["candidateKey"]
    ]
    check_pages(
        base, "/api/candidate/applications", candidate_token, candidate_applications
    )
    if download:
        pdf = request(base, detail_route + "/cv", owner)
        if (
            not isinstance(pdf, bytes)
            or hashlib.sha256(pdf).hexdigest() != candidate["cv"]["sha256"]
        ):
            raise ValueError("Company Owner download differs from the generated PDF")
        print(f"Company Owner downloaded and verified {candidate['cv']['fileName']}.")
    print(
        f"Verified empty, 20-record and {len(groups[MULTI_PAGE_MARKER])}-record lists, "
        "status filters, Candidate list, Application history and Company isolation."
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--base-url", default="http://127.0.0.1:8080")
    parser.add_argument(
        "--download",
        action="store_true",
        help="compare the Owner's downloaded PDF to the manifest",
    )
    args = parser.parse_args()
    url = urlsplit(args.base_url)
    if (
        url.scheme not in ("https", "http")
        or url.hostname not in ("localhost", "127.0.0.1", "::1")
        or url.path.rstrip("/")
        or url.username
        or url.query
        or url.fragment
    ):
        parser.error("--base-url must be a local HTTP server")
    try:
        verify(
            args.base_url.rstrip("/"),
            json.loads((args.directory / "manifest.json").read_text()),
            args.download,
        )
    except (OSError, ValueError, KeyError) as error:
        parser.exit(1, f"GW-125 verification failed: {error}\n")


if __name__ == "__main__":
    main()
