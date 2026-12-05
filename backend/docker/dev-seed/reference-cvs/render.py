"""Render the local GuardWork reference CV set with Typst."""

import argparse
import json
import re
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory
from typing import Any
from unicodedata import normalize

HERE = Path(__file__).resolve().parent
PDF_FILE_NAME = re.compile(r"[a-z0-9]+(?:[-_][a-z0-9]+)*\.pdf")


def build_mapping(candidates: list[dict[str, Any]]) -> list[dict[str, str]]:
    if len(candidates) != 7:
        raise ValueError("the reference set must contain seven Candidate profiles")

    mapping = []
    for candidate in candidates:
        entry = {
            "candidateKey": candidate["candidateKey"],
            "cvKey": candidate["cv"]["key"],
            "fileName": candidate["cv"]["fileName"],
        }
        if any(
            not isinstance(value, str) or not value.strip() for value in entry.values()
        ):
            raise ValueError(
                "Candidate keys, CV keys and filenames must be non-empty strings"
            )
        if not PDF_FILE_NAME.fullmatch(entry["fileName"]):
            raise ValueError(f"invalid PDF filename: {entry['fileName']!r}")
        mapping.append(entry)

    for key in ("candidateKey", "cvKey", "fileName"):
        if len({entry[key] for entry in mapping}) != len(mapping):
            raise ValueError(f"duplicate {key} in the reference set")
    if len(
        {normalize("NFC", candidate["fullName"]).casefold() for candidate in candidates}
    ) != len(candidates):
        raise ValueError("duplicate Candidate display name in the reference set")
    return mapping


def render(profiles: Path, destination: Path, draft: bool) -> None:
    dataset = json.loads(profiles.read_text(encoding="utf-8"))
    status = dataset["reviewStatus"]
    if status == "DRAFT" and not draft:
        raise ValueError("profiles await human review; pass --draft to render previews")
    if status not in ("DRAFT", "APPROVED"):
        raise ValueError("reviewStatus must be DRAFT or APPROVED")

    candidates = sorted(
        dataset["candidates"], key=lambda candidate: candidate["candidateKey"]
    )
    mapping = build_mapping(candidates)
    if destination.exists() or destination.is_symlink():
        raise ValueError(f"output directory must not exist: {destination}")

    destination.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=destination.parent, prefix=".cv-render-") as temporary:
        batch = Path(temporary) / "batch"
        batch.mkdir()
        for candidate, entry in zip(candidates, mapping, strict=True):
            subprocess.run(
                [
                    "typst",
                    "compile",
                    "--ignore-system-fonts",
                    "--creation-timestamp",
                    "0",
                    "--input",
                    "candidate=" + json.dumps(candidate, ensure_ascii=False),
                    str(HERE / "reference-cv.typ"),
                    str(batch / entry["fileName"]),
                ],
                check=True,
            )
        manifest = {
            "dataset": dataset["dataset"],
            "reviewStatus": status,
            "cvs": mapping,
        }
        (batch / "manifest.json").write_text(
            json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
            newline="\n",
        )
        # Publish the whole batch only after Typst has rendered every Candidate.
        batch.rename(destination)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "output_dir", type=Path, help="new directory for the PDFs and manifest"
    )
    parser.add_argument("--profiles", type=Path, default=HERE / "profiles-v2.json")
    parser.add_argument(
        "--draft", action="store_true", help="allow rendering unreviewed profiles"
    )
    args = parser.parse_args()
    try:
        render(args.profiles, args.output_dir.absolute(), args.draft)
    except (
        KeyError,
        TypeError,
        ValueError,
        OSError,
        subprocess.CalledProcessError,
    ) as error:
        parser.exit(1, f"CV render failed: {error}\n")


if __name__ == "__main__":
    main()
