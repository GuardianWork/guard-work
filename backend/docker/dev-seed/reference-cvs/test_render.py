import json
import subprocess
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unicodedata import normalize

HERE = Path(__file__).resolve().parent


def render(destination: Path, *options: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(HERE / "render.py"), str(destination), *options],
        capture_output=True,
        check=False,
        text=True,
    )


def normalized(text: str) -> str:
    return " ".join(normalize("NFC", text).split())


class ReferenceCvRenderTest(unittest.TestCase):
    def test_draft_requires_explicit_preview(self) -> None:
        profiles = json.loads((HERE / "profiles.json").read_text(encoding="utf-8"))
        profiles["reviewStatus"] = "DRAFT"
        with TemporaryDirectory() as temporary:
            source = Path(temporary) / "unreviewed.json"
            source.write_text(json.dumps(profiles), encoding="utf-8")
            destination = Path(temporary) / "reference"
            result = render(destination, "--profiles", str(source))
            self.assertNotEqual(0, result.returncode)
            self.assertIn("--draft", result.stderr)
            self.assertFalse(destination.exists())
            preview = render(destination, "--profiles", str(source), "--draft")
            self.assertEqual(0, preview.returncode, preview.stderr)
            manifest = json.loads(
                (destination / "manifest.json").read_text(encoding="utf-8")
            )
            self.assertEqual("DRAFT", manifest["reviewStatus"])

    def test_original_batch_is_repeatable_and_matches_candidate_profiles(self) -> None:
        self.check_batch(HERE / "profiles.json", "APPROVED")

    def test_approved_revision_is_repeatable_and_includes_institutions(self) -> None:
        source = HERE / "profiles-v2.json"
        profiles = json.loads(source.read_text(encoding="utf-8"))
        for candidate in profiles["candidates"]:
            with self.subTest(candidate=candidate["candidateKey"]):
                self.assertTrue(candidate["education"])
                for item in candidate["education"]:
                    self.assertTrue(item["institution"].strip())
        self.check_batch(source, "APPROVED")

    def check_batch(self, source: Path, review_status: str, *options: str) -> None:
        profiles = json.loads(source.read_text(encoding="utf-8"))
        with TemporaryDirectory() as temporary:
            first = Path(temporary) / "first"
            second = Path(temporary) / "second"
            for destination in (first, second):
                result = render(destination, "--profiles", str(source), *options)
                self.assertEqual(0, result.returncode, result.stderr)

            expected_names = {"manifest.json"} | {
                f"demo-candidate-{index:02}.pdf" for index in range(1, 8)
            }
            self.assertEqual(expected_names, {path.name for path in first.iterdir()})
            self.assertEqual(expected_names, {path.name for path in second.iterdir()})

            manifest = json.loads((first / "manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(review_status, manifest["reviewStatus"])
            self.assertEqual(profiles["dataset"], manifest["dataset"])
            expected_mapping = [
                {
                    "candidateKey": f"C-{index:02}",
                    "cvKey": f"CV-{index:02}",
                    "fileName": f"demo-candidate-{index:02}.pdf",
                }
                for index in range(1, 8)
            ]
            self.assertEqual(expected_mapping, manifest["cvs"])

            for name in sorted(expected_names):
                self.assertEqual(
                    (first / name).read_bytes(), (second / name).read_bytes()
                )

            for candidate, entry in zip(
                profiles["candidates"], manifest["cvs"], strict=True
            ):
                with self.subTest(candidate=entry["candidateKey"]):
                    pdf = first / entry["fileName"]
                    info = subprocess.check_output(["pdfinfo", str(pdf)], text=True)
                    self.assertRegex(info, r"(?m)^Pages:\s+1$")
                    document = normalized(
                        subprocess.check_output(
                            ["pdftotext", "-enc", "UTF-8", str(pdf), "-"],
                            encoding="utf-8",
                        )
                    )
                    fields = [
                        "CV mẫu · GuardWork",
                        candidate["fullName"],
                        candidate["targetRole"],
                        candidate["email"],
                        candidate["summary"],
                        *candidate["skills"],
                    ]
                    for section in ("experience", "projects", "education"):
                        for item in candidate[section]:
                            for key in (
                                "organization", "role", "name", "program", "institution"
                            ):
                                if key in item:
                                    fields.append(item[key])
                            fields.extend(item.get("highlights", []))
                            for key in ("startMonth", "endMonth"):
                                month = item[key]
                                fields.append(
                                    f"{month[5:]}/{month[:4]}" if month else "Hiện tại"
                                )
                    for field in fields:
                        self.assertIn(normalized(field), document)


if __name__ == "__main__":
    unittest.main()
