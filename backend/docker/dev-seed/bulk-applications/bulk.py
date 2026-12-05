"""Plan, render and import local GuardWork bulk Application fixtures."""

import argparse
import hashlib
import json
import os
import random
import re
import subprocess
from collections import Counter
from datetime import datetime, timezone
from pathlib import Path
from tempfile import TemporaryDirectory
from unicodedata import normalize

from profiles import (
    CORE_ROLES,
    HERE,
    LEVELS,
    SPECIALIST_ADDITIONS,
    generate,
    scenarios,
    uid,
)

VERSION = 1
BOUNDARIES = {
    "CATALOGUE-NHIP-LAM-VAN-QA": 0,
    "CATALOGUE-LUONG-BAC-MAY-JAVA": 20,
}
MULTI_PAGE_MARKER = "CATALOGUE-LUONG-BAC-MAY-WAREHOUSE"
FALLBACKS = {"GW125-JAVA-BACKEND-01": 1, "GW125-JAVA-BACKEND-02": 2}
BASE_CANDIDATES = 210
BASE_APPLICATIONS = 1000
BACKEND_SETTINGS = {
    "POSTGRES_HOST",
    "POSTGRES_LOCAL_PORT",
    "POSTGRES_PORT",
    "POSTGRES_DB",
    "POSTGRES_USER",
    "POSTGRES_PASSWORD",
    "CLOUDINARY_CLOUD_NAME",
    "CLOUDINARY_API_KEY",
    "CLOUDINARY_API_SECRET",
    "GUARDWORK_DEV_SEED_ENABLED",
}


def json_text(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True)


def configure_environment(env_file, environment):
    if env_file.is_file():
        settings = {}
        for line in env_file.read_text(encoding="utf-8").splitlines():
            key, separator, value = line.partition("=")
            key = key.strip()
            if separator and key in BACKEND_SETTINGS:
                settings[key] = value.strip()
        for key, value in settings.items():
            environment.setdefault(key, value)

    database_settings = {
        "PGHOST": environment.get("POSTGRES_HOST") or "127.0.0.1",
        "PGPORT": environment.get("POSTGRES_LOCAL_PORT")
        or environment.get("POSTGRES_PORT")
        or "5432",
        "PGDATABASE": environment.get("POSTGRES_DB") or "backend_db",
        "PGUSER": environment.get("POSTGRES_USER") or "backend_user",
    }
    if environment.get("POSTGRES_PASSWORD"):
        database_settings["PGPASSWORD"] = environment["POSTGRES_PASSWORD"]
    for key, value in database_settings.items():
        environment.setdefault(key, value)

    if environment.get("GUARDWORK_DEV_SEED_ENABLED", "true") != "true":
        raise ValueError("local development seeding is disabled")
    if (
        environment["PGHOST"] not in ("127.0.0.1", "localhost", "::1")
        or environment.get("PGHOSTADDR")
        or environment.get("PGSERVICE")
        or not environment["PGDATABASE"]
        or not environment["PGUSER"]
    ):
        raise ValueError("use a direct, loopback PostgreSQL connection for the development seed")


def psql(statement, **variables):
    command = ["psql", "-XAtq", "--set", "ON_ERROR_STOP=1"]
    for key, value in variables.items():
        command.extend(("--set", f"{key}={value}"))
    return subprocess.run(
        command, input=statement, text=True, check=True, stdout=subprocess.PIPE
    ).stdout.strip()


def eligible(candidate, posting):
    return candidate["role"] == posting["role"] and (
        candidate["level"] == posting["minimum"]
        if posting.get("exact") or posting["minimum"] == 0
        else candidate["level"] >= posting["minimum"]
    )


def select_pairs(candidates, postings, count, boundaries, seed):
    randomizer = random.Random(seed)
    pools = {}
    capacity = Counter({candidate["role"]: 0 for candidate in candidates})
    for posting in postings:
        marker = posting["marker"]
        matching = sorted(
            candidate["candidateKey"]
            for candidate in candidates
            if eligible(candidate, posting)
        )
        randomizer.shuffle(matching)
        pools[marker] = matching
        capacity[posting["role"]] += min(
            len(matching), boundaries.get(marker, len(matching))
        )

    total = sum(capacity.values())
    missing = {
        marker: limit
        for marker, limit in boundaries.items()
        if marker not in pools or limit > len(pools[marker])
    }
    if total < count or sum(boundaries.values()) > count or missing:
        raise ValueError(
            f"requested {count} Applications, eligible count {total} by role {dict(capacity)}"
            f"; unsatisfied page scenarios: {missing}"
        )

    pairs = [
        (key, marker)
        for marker, limit in boundaries.items()
        for key in pools.get(marker, [])[:limit]
    ]
    for catalogue in (True, False):
        # Start with one Application on each non-reserved posting before filling larger lists.
        remaining = [
            iter([(key, posting["marker"]) for key in pools[posting["marker"]]])
            for posting in postings
            if posting["catalogue"] == catalogue and posting["marker"] not in boundaries
        ]
        while remaining and len(pairs) < count:
            active = []
            for pool in remaining:
                pair = next(pool, None)
                if pair is not None:
                    pairs.append(pair)
                    active.append(pool)
                if len(pairs) == count:
                    break
            remaining = active
    return pairs


def read_jobs(reference):
    query = (HERE / "open-jobs.sql").read_text()
    return json.loads(
        psql(
            "SELECT coalesce(json_agg(j ORDER BY marker), '[]') FROM (\n"
            + query
            + "\n) j;",
            at=reference,
        )
    )


def supplement_base(path, sources):
    base = json.loads(path.read_text(encoding="utf-8"))
    expected = {
        source["marker"] for source in sources if source["role"] not in CORE_ROLES
    }
    counts = Counter(
        app["marker"] for app in base["applications"] if app["marker"] in expected
    )
    references = Counter(
        candidate["referenceJobKey"]
        for candidate in base["candidates"]
        if candidate["role"] not in CORE_ROLES
    )
    if (
        base["version"] != VERSION
        or len(base["candidates"]) != BASE_CANDIDATES
        or len(base["applications"]) != BASE_APPLICATIONS
        or counts != dict.fromkeys(expected, 1)
        or references != counts
    ):
        raise ValueError("use the original 210-Candidate, 1,000-Application manifest")
    if not database_import(base, persist=False):
        raise ValueError("import the original batch before preparing its supplement")
    return base


def plan(args):
    sources = scenarios()
    if len({source["marker"] for source in sources}) != 40:
        raise ValueError("expected 40 distinct catalogue scenarios")
    base = supplement_base(args.supplement, sources) if args.supplement else None
    reference = (base["referenceTime"] if base else args.at) or psql(
        "SELECT statement_timestamp();"
    )
    parsed = datetime.fromisoformat(
        reference[:-1] + "+00:00" if reference.endswith("Z") else reference
    )
    if parsed.tzinfo is None:
        raise ValueError("--at must include a timezone offset")
    parsed = parsed.astimezone(timezone.utc)
    if parsed > datetime.now(timezone.utc):
        raise ValueError("--at must be at or before the current time")
    reference = parsed.isoformat()
    query = """
        SELECT json_object_agg(facts->>'developmentFixture', r.content->>'title')
        FROM job_audit_events e JOIN job_posting_revisions r ON r.id = e.revision_id
        WHERE e.event_type='JOB_CREATED' AND e.facts->>'developmentFixture' LIKE 'CATALOGUE-%';
    """
    titles = json.loads(psql(query) or "{}")
    if set(titles) != {source["marker"] for source in sources}:
        raise ValueError(
            "catalogue fixtures do not match the 40 CV scenarios; run the local seed"
        )
    source_by_marker = {}
    for source in sources:
        source["title"] = titles[source["marker"]]
        source_by_marker[source["marker"]] = source

    if base:
        sources = [source for source in sources if source["role"] not in CORE_ROLES]
        candidate_count = application_count = len(sources) * SPECIALIST_ADDITIONS
        seed = base["seed"]
    else:
        candidate_count = (
            args.candidates if args.candidates is not None else BASE_CANDIDATES
        )
        application_count = (
            args.applications if args.applications is not None else BASE_APPLICATIONS
        )
        seed = args.seed if args.seed is not None else 125
    inputs = {
        "version": VERSION,
        "referenceTime": reference,
        "seed": seed,
        "candidateCount": candidate_count,
        "applicationCount": application_count,
    }
    if base:
        # A supplement has one identity per original batch, including across retries.
        inputs["supplementOf"] = base["batch"]
        batch = uid(base["batch"], "specialist-supplement").replace("-", "")[:16]
    else:
        digest = hashlib.sha256(json_text([inputs, titles]).encode())
        for name in (
            "scenarios.tsv",
            "education.tsv",
            "variants.tsv",
            "projects.tsv",
            "lead-evidence.tsv",
            "specialist-evidence.tsv",
            "names.txt",
        ):
            digest.update((HERE / name).read_bytes())
        batch = digest.hexdigest()[:16]
    candidates, education = generate(
        sources,
        candidate_count,
        parsed,
        random.Random(seed),
        batch,
        previous=base["candidates"] if base else (),
    )
    jobs = []
    source_markers = {source["marker"] for source in sources}
    for job in read_jobs(reference):
        marker = job["marker"]
        if base and marker not in source_markers:
            continue
        if source := source_by_marker.get(marker):
            jobs.append(
                {
                    **job,
                    "role": source["role"],
                    "minimum": LEVELS[source["tier"]],
                    "catalogue": True,
                }
            )
        elif marker in FALLBACKS and job["title"].endswith(
            "Kỹ sư phần mềm Backend Java"
        ):
            jobs.append(
                {
                    **job,
                    "role": "JAVA",
                    "minimum": FALLBACKS[marker],
                    "catalogue": False,
                    "exact": True,
                }
            )
    if len(jobs) != len({job["marker"] for job in jobs}):
        raise ValueError("duplicate eligible Job Posting markers")

    if application_count < 0:
        raise ValueError("Application count must be non-negative")
    if base:
        if any(job["job_id"] != base["postingIds"][job["marker"]] for job in jobs):
            raise ValueError("supplement must target the original Job Postings")
        boundaries = dict.fromkeys(sorted(source_markers), SPECIALIST_ADDITIONS)
    else:
        boundaries = BOUNDARIES if application_count == BASE_APPLICATIONS else {}
    pairs = select_pairs(candidates, jobs, application_count, boundaries, seed)
    by_marker = {job["marker"]: job for job in jobs}
    applications = [
        {
            "id": uid(batch, f"{candidate}/{marker}"),
            "candidateKey": candidate,
            "marker": marker,
            "jobId": by_marker[marker]["job_id"],
            "revisionId": by_marker[marker]["revision_id"],
            "companyId": by_marker[marker]["company_id"],
            "ownerId": by_marker[marker]["owner_id"],
            "reviewed": index % 3 == 0,
        }
        for index, (candidate, marker) in enumerate(pairs)
    ]
    counts = Counter(marker for _, marker in pairs)
    if not base and boundaries and counts[MULTI_PAGE_MARKER] <= 20:
        raise ValueError(
            f"{MULTI_PAGE_MARKER} needs 21 Applications to exercise pagination; "
            f"planned {counts[MULTI_PAGE_MARKER]}"
        )
    return {
        **inputs,
        "batch": batch,
        "candidates": candidates,
        "applications": applications,
        "educationCounts": education,
        "postingIds": {job["marker"]: job["job_id"] for job in jobs},
        "postingCounts": (
            dict(sorted(counts.items()))
            if base
            else {marker: counts[marker] for marker in sorted(set(titles) | FALLBACKS.keys())}
        ),
    }


def normalized_text(text):
    return normalize("NFC", " ".join(text.split()))


def check_pdf(path, candidate):
    info = subprocess.check_output(["pdfinfo", str(path)], text=True)
    extracted = normalized_text(
        subprocess.check_output(["pdftotext", str(path), "-"], text=True)
    )
    expected = [
        candidate["fullName"],
        candidate["email"],
        "CV mẫu · GuardWork",
        *candidate["skills"],
    ]
    for section in ("experience", "projects", "education"):
        for entry in candidate[section]:
            expected.extend(entry.get("highlights", []))
            expected.extend(
                entry[field]
                for field in ("name", "organization", "institution", "program")
                if field in entry
            )
    if not re.search(r"^Pages:\s+1$", info, re.MULTILINE) or any(
        normalized_text(item) not in extracted for item in expected
    ):
        raise ValueError(
            f"PDF content or page count is incorrect for {candidate['candidateKey']}"
        )


def storage_key(candidate_id, sha256):
    return f"candidates/{candidate_id}/cvs/gw125-bulk-{sha256[:32]}"


def render(args):
    workload = plan(args)
    destination = args.directory.absolute()
    if destination.exists() or destination.is_symlink():
        raise ValueError(f"output directory already exists: {destination}")
    destination.parent.mkdir(parents=True, exist_ok=True)
    template = HERE.parent / "reference-cvs" / "reference-cv.typ"
    with TemporaryDirectory(dir=destination.parent, prefix=".bulk-cv-") as temp:
        batch = Path(temp) / "batch"
        batch.mkdir()
        pdfs = batch / "pdf"
        pdfs.mkdir()
        for candidate in workload["candidates"]:
            cv = candidate["cv"]
            path = pdfs / cv["fileName"]
            subprocess.run(
                [
                    "typst",
                    "compile",
                    "--ignore-system-fonts",
                    "--creation-timestamp",
                    "0",
                    "--input",
                    "candidate=" + json_text(candidate),
                    str(template),
                    str(path),
                ],
                check=True,
            )
            check_pdf(path, candidate)
            sha = hashlib.sha256(path.read_bytes()).hexdigest()
            cv.update(
                size=path.stat().st_size,
                sha256=sha,
                storageKey=storage_key(candidate["candidateId"], sha),
            )
        manifest_path = batch / "manifest.json"
        manifest_path.write_text(
            json.dumps(workload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
        )
        batch.rename(destination)
    print(
        f"Planned {len(workload['applications'])} Applications and verified "
        f"{len(workload['candidates'])} PDFs in {destination}"
    )
    print(json.dumps(workload["postingCounts"], indent=2, ensure_ascii=False))
    print(json.dumps(workload["educationCounts"], indent=2, ensure_ascii=False))


def database_import(workload, persist):
    payload = json_text(workload)
    delimiter = "$gw125_bulk$"
    if delimiter in payload:
        raise ValueError("unexpected SQL delimiter in workload")
    query = (HERE / "open-jobs.sql").read_text()
    script = f"""
        BEGIN;
        SET LOCAL lock_timeout = '10s';
        SELECT pg_advisory_xact_lock(7190261019);
        SET LOCAL TIME ZONE 'UTC';
        -- Keep fixture validation and writes atomic against edits and concurrent seeding.
        LOCK TABLE users, companies, company_memberships, job_postings, job_posting_revisions,
            job_audit_events, candidate_profiles, candidate_cvs, applications
            IN SHARE ROW EXCLUSIVE MODE;
        CREATE TEMP TABLE bulk_input ON COMMIT DROP AS SELECT {delimiter}{payload}{delimiter}::jsonb AS value;
        CREATE TEMP TABLE bulk_open_jobs ON COMMIT DROP AS {query};
        ALTER TABLE bulk_open_jobs ADD PRIMARY KEY (marker);
    """
    script += (HERE / "validate.sql").read_text()
    if persist:
        script += (HERE / "insert.sql").read_text()
    result = psql(
        script + "\nSELECT candidate_count FROM bulk_existing;\nCOMMIT;",
        at=workload["referenceTime"],
    )
    return int(result.splitlines()[-1]) > 0


def verified_files(directory, workload):
    files = []
    for candidate in workload["candidates"]:
        cv = candidate["cv"]
        filename = cv["fileName"]
        if not re.fullmatch(r"gw125-bulk-[0-9]{3}\.pdf", filename):
            raise ValueError(f"invalid bulk filename: {filename}")
        path = directory / "pdf" / filename
        pdf = path.read_bytes()
        if (
            not pdf.startswith(b"%PDF-")
            or len(pdf) != cv["size"]
            or hashlib.sha256(pdf).hexdigest() != cv["sha256"]
        ):
            raise ValueError(f"PDF bytes do not match the manifest: {filename}")
        expected_key = storage_key(candidate["candidateId"], cv["sha256"])
        if cv["storageKey"] != expected_key:
            raise ValueError(f"invalid CV storage key: {filename}")
        files.append((cv, pdf))
    return files


def load(args):
    workload = json.loads(
        (args.directory / "manifest.json").read_text(encoding="utf-8")
    )
    if workload["version"] != VERSION:
        raise ValueError("unsupported bulk manifest version")
    metadata_database = (
        re.fullmatch(r"gw125_bulk_[a-z0-9_]+", psql("SELECT current_database();"))
        is not None
    )
    if args.metadata_only != metadata_database:
        raise ValueError(
            "gw125_bulk_* databases are reserved for --metadata-only; "
            "use a separate seeded development database for real uploads"
        )
    if database_import(workload, persist=False):
        print(
            f"GW-125 batch {workload['batch']} already imported. Preserved existing records."
        )
        return

    files = verified_files(args.directory, workload)
    if not args.metadata_only:
        from storage import upload_all

        upload_all(files)
    already_present = database_import(workload, persist=True)
    if already_present:
        print(f"GW-125 batch {workload['batch']} was already imported.")
    else:
        print(
            f"Imported GW-125 batch {workload['batch']}: {len(files)} Candidates and "
            f"{len(workload['applications'])} Applications."
        )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    prepare = commands.add_parser(
        "prepare", help="check capacity and render verified PDFs and a manifest"
    )
    prepare.add_argument("directory", type=Path)
    prepare.add_argument("--candidates", type=int)
    prepare.add_argument("--applications", type=int)
    prepare.add_argument("--seed", type=int)
    prepare.add_argument(
        "--supplement",
        type=Path,
        metavar="BASE_MANIFEST",
        help="add five new Candidates per specialist posting in an imported base batch",
    )
    prepare.add_argument(
        "--at", help="reference timestamp with offset; defaults to the database clock"
    )
    persist = commands.add_parser(
        "import", help="upload the PDFs and atomically insert the prepared batch"
    )
    persist.add_argument("directory", type=Path)
    persist.add_argument(
        "--metadata-only",
        action="store_true",
        help="use synthetic CV keys in an isolated test DB",
    )
    args = parser.parse_args()
    if args.command == "prepare" and args.supplement and any(
        value is not None for value in (args.candidates, args.applications, args.seed, args.at)
    ):
        prepare.error("--supplement uses the original manifest's seed and reference time")
    try:
        configure_environment(HERE.parents[2] / ".env", os.environ)
        (render if args.command == "prepare" else load)(args)
    except (
        KeyError,
        ValueError,
        OSError,
        RuntimeError,
        subprocess.CalledProcessError,
    ) as error:
        parser.exit(1, f"GW-125 bulk seed failed: {error}\n")


if __name__ == "__main__":
    main()
