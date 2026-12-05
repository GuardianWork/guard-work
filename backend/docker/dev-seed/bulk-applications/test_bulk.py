import hashlib
import io
import json
import unittest
from argparse import Namespace
from collections import Counter
from datetime import datetime
from itertools import combinations
from pathlib import Path
from random import Random
from tempfile import TemporaryDirectory
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit

from bulk import configure_environment, plan, select_pairs
from profiles import CORE_ROLES, generate, scenarios, table
from storage import upload, upload_all, verify_signed_download


class BulkEnvironmentTest(unittest.TestCase):
    def test_reads_backend_credentials_and_respects_explicit_overrides(self):
        with TemporaryDirectory() as temporary:
            env_file = Path(temporary) / ".env"
            env_file.write_text(
                "POSTGRES_HOST=::1\n"
                "POSTGRES_LOCAL_PORT=55432\n"
                "POSTGRES_PORT=55433\n"
                "POSTGRES_DB=local_fixtures\n"
                "POSTGRES_USER=env_file_user\n"
                "POSTGRES_PASSWORD=local=password\n"
                "CLOUDINARY_CLOUD_NAME=fixture-account\n"
                "CLOUDINARY_API_KEY=file-key\n"
                "CLOUDINARY_API_SECRET=file-secret\n"
                "UNRELATED_KEY=ignored\n",
                encoding="utf-8",
            )
            environment = {
                "POSTGRES_USER": "exported_user",
                "PGDATABASE": "explicit_db",
                "CLOUDINARY_API_KEY": "exported-key",
            }
            configure_environment(env_file, environment)

        self.assertEqual(environment["PGHOST"], "::1")
        self.assertEqual(environment["PGPORT"], "55432")
        self.assertEqual(environment["PGDATABASE"], "explicit_db")
        self.assertEqual(environment["PGUSER"], "exported_user")
        self.assertEqual(environment["PGPASSWORD"], "local=password")
        self.assertEqual(environment["CLOUDINARY_CLOUD_NAME"], "fixture-account")
        self.assertEqual(environment["CLOUDINARY_API_KEY"], "exported-key")
        self.assertEqual(environment["CLOUDINARY_API_SECRET"], "file-secret")
        self.assertNotIn("UNRELATED_KEY", environment)

    def test_rejects_nonlocal_database_from_backend_env(self):
        with TemporaryDirectory() as temporary:
            env_file = Path(temporary) / ".env"
            env_file.write_text("POSTGRES_HOST=database.example.org\n", encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "loopback PostgreSQL"):
                configure_environment(env_file, {})


class BulkWorkloadTest(unittest.TestCase):
    def test_supplement_adds_five_distinct_applicants_per_specialist_posting(self):
        sources = scenarios()
        titles = {source["marker"]: source["role"] for source in sources}
        for source in sources:
            source["title"] = titles[source["marker"]]
        timestamp = "2026-11-24T04:11:45+00:00"
        previous, _ = generate(
            sources, 210, datetime.fromisoformat(timestamp), Random(125), "original"
        )
        jobs = [
            {
                "marker": source["marker"],
                "job_id": index,
                "revision_id": index + 40,
                "company_id": 1,
                "owner_id": 1,
            }
            for index, source in enumerate(sources, 1)
        ]
        base = {
            "batch": "original",
            "seed": 125,
            "referenceTime": timestamp,
            "candidates": previous,
            "postingIds": {job["marker"]: job["job_id"] for job in jobs},
        }
        args = Namespace(supplement=Path("original.json"))
        with (
            patch("bulk.supplement_base", return_value=base),
            patch("bulk.psql", return_value=json.dumps(titles)),
            patch("bulk.read_jobs", return_value=jobs) as read_jobs,
        ):
            workload = plan(args)
            self.assertEqual(workload, plan(args))
            read_jobs.return_value = jobs[:-1]
            with self.assertRaisesRegex(ValueError, "unsatisfied page scenarios"):
                plan(args)
        additions = workload["candidates"]
        applications = workload["applications"]
        self.assertEqual(len(additions), 110)
        self.assertEqual(len(applications), 110)
        self.assertEqual(Counter(workload["postingCounts"].values()), {5: 22})
        self.assertEqual(
            {candidate["candidateKey"]: candidate["referenceJobKey"] for candidate in additions},
            {application["candidateKey"]: application["marker"] for application in applications},
        )
        combined = previous + additions
        self.assertEqual(len({candidate["fullName"] for candidate in combined}), 320)
        projects = Counter(
            (candidate["referenceJobKey"], candidate["projects"][0]["name"])
            for candidate in combined if candidate["role"] not in CORE_ROLES
        )
        self.assertEqual(Counter(projects.values()), {1: 132})

    def test_catalogue_first_and_distinct_pairs(self):
        postings = [
            {
                "marker": "fallback",
                "role": "JAVA",
                "minimum": 2,
                "catalogue": False,
                "exact": True,
            },
            {"marker": "senior", "role": "JAVA", "minimum": 3, "catalogue": True},
            {"marker": "catalogue", "role": "JAVA", "minimum": 1, "catalogue": True},
            {
                "marker": "junior",
                "role": "JAVA",
                "minimum": 1,
                "catalogue": False,
                "exact": True,
            },
        ]
        candidates = [{"candidateKey": "one", "role": "JAVA", "level": 2}]
        self.assertEqual(
            select_pairs(candidates, postings, 2, {}, 125),
            [("one", "catalogue"), ("one", "fallback")],
        )
        with self.assertRaisesRegex(ValueError, r"eligible count 2.*JAVA"):
            select_pairs(candidates, postings, 3, {}, 125)

    def test_missing_empty_scenario_fails_preparation(self):
        with self.assertRaisesRegex(ValueError, r"unsatisfied page scenarios.*empty"):
            select_pairs([], [], 0, {"empty": 0}, 125)


class BulkCvContentTest(unittest.TestCase):
    def test_specialist_projects_include_scenario_and_role_variants(self):
        sources = scenarios()
        for source in sources:
            source["title"] = source["role"]
        projects = table("projects.tsv", "role name example_one example_two")
        specialist_roles = {
            row["role"]
            for row in table("specialist-evidence.tsv", "role work_one work_two project")
        }
        expected = {
            source["role"]: {source["context"].capitalize()}
            for source in sources
            if source["role"] in specialist_roles
        }
        for project in projects:
            if project["role"] in expected:
                expected[project["role"]].add(project["name"])
        self.assertEqual(set(expected), specialist_roles)
        self.assertTrue(all(len(names) == 4 for names in expected.values()))
        seen = {role: set() for role in specialist_roles}
        reference = datetime.fromisoformat("2026-11-24T04:11:45+00:00")
        for seed in range(32):
            candidates, _ = generate(sources, 40, reference, Random(seed), "test")
            for candidate in candidates:
                if candidate["role"] in seen:
                    project, = candidate["projects"]
                    self.assertEqual(len(project["highlights"]), 2)
                    seen[candidate["role"]].add(project["name"])
        self.assertEqual(seen, expected)

    def test_review_batch_matches_education_career_and_evidence(self):
        sources = scenarios()
        for source in sources:
            source["title"] = source["role"]
        reference = datetime.fromisoformat("2026-11-24T04:11:45+00:00")
        candidates, education = generate(sources, 210, reference, Random(125), "test")
        self.assertEqual(
            (candidates, education), generate(sources, 210, reference, Random(125), "test")
        )
        self.assertEqual(sum(item["count"] for item in education), 210)
        self.assertEqual(len({candidate["referenceJobKey"] for candidate in candidates}), 40)

        def evidence(candidate):
            return {
                line
                for section in ("experience", "projects")
                for entry in candidate[section]
                for line in entry["highlights"]
            }

        for candidate in candidates:
            with self.subTest(candidate=candidate["candidateKey"]):
                role = candidate["role"]
                work = candidate["experience"]
                school = candidate["education"][0]
                project = candidate["projects"][0]
                for entry in (*work, school, project):
                    end = entry["endMonth"] or "2026-11"
                    self.assertLessEqual(entry["startMonth"], end)
                    self.assertLessEqual(end, "2026-11")
                self.assertGreaterEqual(project["startMonth"], school["startMonth"])
                self.assertLessEqual(project["endMonth"], school["endMonth"] or "2026-11")
                if role == "PACKAGING-DESIGN":
                    self.assertEqual(candidate["cv"]["fileName"], "gw125-bulk-026.pdf")
                    self.assertGreaterEqual(school["startMonth"], "2018-09")
                if candidate["level"] == 3:
                    self.assertEqual(len(work), 2)
                    self.assertLess(work[1]["endMonth"], work[0]["startMonth"])
                    self.assertNotEqual(work[1]["role"], work[0]["role"])
                if role == "QA" and "Playwright" in candidate["skills"]:
                    self.assertTrue(any("Playwright" in line for line in evidence(candidate)))
                if candidate["referenceJobKey"] == "CATALOGUE-PHU-SA-XANH-WAREHOUSE":
                    self.assertIn("WMS", candidate["skills"])
                    self.assertTrue(any("WMS" in line for line in evidence(candidate)))

        for left, right in combinations(candidates, 2):
            if left["referenceJobKey"] == right["referenceJobKey"]:
                self.assertNotEqual(
                    left["projects"][0]["name"], right["projects"][0]["name"]
                )
                self.assertLessEqual(len(evidence(left) & evidence(right)), 3)


class CloudinaryContractTest(unittest.TestCase):
    endpoint = "https://api.cloudinary.com/v1_1/guardwork-test"
    pdf = b"%PDF-example"

    def setUp(self):
        self.cv = {
            "fileName": "demo.pdf",
            "storageKey": "candidates/mock/cvs/gw125-example",
            "size": len(self.pdf),
            "sha256": hashlib.sha256(self.pdf).hexdigest(),
        }
        self.metadata = {
            "public_id": self.cv["storageKey"],
            "resource_type": "image",
            "format": "pdf",
            "type": "upload",
            "bytes": self.cv["size"],
        }

    @patch.dict(
        "os.environ",
        {
            "CLOUDINARY_CLOUD_NAME": "guardwork-test",
            "CLOUDINARY_API_KEY": "test-key",
            "CLOUDINARY_API_SECRET": "test-secret",
        },
        clear=True,
    )
    @patch("storage.verify_signed_download")
    @patch("storage.upload")
    def test_bulk_upload_uses_backend_cloudinary_configuration(self, upload, download):
        with patch("sys.stdout", new=io.StringIO()):
            upload_all([(self.cv, self.pdf)])
        upload.assert_called_once_with(
            self.endpoint, "test-key", "test-secret", self.cv, self.pdf
        )
        download.assert_called_once_with(
            self.endpoint, "test-key", "test-secret", self.cv
        )

    @patch("storage.urlopen")
    def test_upload_requires_restricted_provider_metadata_after_lookup(self, urlopen):
        urlopen.side_effect = [
            io.BytesIO(json.dumps(self.metadata).encode()),
            io.BytesIO(
                json.dumps(
                    {**self.metadata, "access_control": [{"access_type": "token"}]}
                ).encode()
            ),
        ]
        upload(self.endpoint, "test-key", "test-secret", self.cv, self.pdf)
        upload_request, lookup = [call.args[0] for call in urlopen.call_args_list]
        self.assertEqual(upload_request.full_url, self.endpoint + "/image/upload")
        self.assertIn(b'[{"access_type":"token"}]', upload_request.data)
        self.assertIn(b"false", upload_request.data)
        self.assertIn("/resources/image/upload/", lookup.full_url)

    @patch("storage.urlopen")
    def test_upload_rejects_public_metadata(self, urlopen):
        urlopen.return_value = io.BytesIO(
            json.dumps({**self.metadata, "access_control": []}).encode()
        )
        with self.assertRaisesRegex(ValueError, "restricted PDF"):
            upload(self.endpoint, "test-key", "test-secret", self.cv, self.pdf)

    @patch("storage.urlopen")
    def test_signed_download_uses_existing_delivery_type_and_matches_bytes(
        self, urlopen
    ):
        urlopen.return_value = io.BytesIO(self.pdf)
        verify_signed_download(self.endpoint, "test-key", "test-secret", self.cv)
        address = urlsplit(urlopen.call_args.args[0])
        self.assertTrue(address.path.endswith("/image/download"))
        self.assertEqual(parse_qs(address.query)["type"], ["upload"])


if __name__ == "__main__":
    unittest.main()
