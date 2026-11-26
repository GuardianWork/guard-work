# GW-125 Bulk Application fixtures

Run these commands from `backend/`. Start the backend and finish the
[normal local seed](../../../README.md#local-mock-data-and-login) first. The
bulk workflow uses its existing Jobs, Companies and Owners. It skips closed,
expired, suspended, and otherwise ineligible Job Postings. Keep a fresh
isolated development database for the default pagination scenario so existing
Applications do not change the expected counts.

## Prepare the batch

Use Python 3.10+, `psql`, Typst 0.15.1, and Poppler's `pdfinfo` and `pdftotext`.
The script reads the backend's `.env` for local PostgreSQL settings in
`KEY=value` form. It uses `POSTGRES_LOCAL_PORT` before `POSTGRES_PORT` and
defaults to `127.0.0.1:5432`, database `backend_db`, and user `backend_user`.
Exported variables take precedence over the same keys in `.env`. Explicit
libpq settings such as `PGHOST` and `PGPASSWORD` override the mapped
`POSTGRES_*` values. Only direct loopback database connections are accepted.

```sh
python3 docker/dev-seed/bulk-applications/bulk.py prepare ../output/pdf/gw-125-bulk
```

Preparation checks pair capacity before rendering. The default produces 210
Candidates, one single-page PDF per Candidate, and 1,000 Application pairs. It
fills eligible catalogue pairs first, reserving an empty list on the Nhịp Lam Vân
QA internship, a 20-record list on Luồng Bạc Mây Java, and a multi-page list on
Luồng Bạc Mây warehouse coordination. The earlier Java seed postings are
eligible fallbacks for their explicit Junior and Middle levels.

`manifest.json` records the generation version, reference time, seed, stable
fixture IDs, posting counts, each school/program/level count, and the number
of eligible schools for each education group. Schools are balanced within
each education group, using the seed to break ties. Every program in
[`education.tsv`](education.tsv) links to an official source. Candidate
attendance and career history are fictional. The table also records verified
first-intake years where needed. Education dates approximate the academic terms.
The CVs use separate project examples and work variations, and show an earlier
role before promotion for lead profiles. The standard 210-CV batch assigns a
different project to each profile within its reference posting. The project
pools are maintained independently of work variations. Each specialist role
can use its scenario project or one of three additional projects.
Projects can appear in profiles for more than one posting. The reviewed offline
[`names.txt`](names.txt) combines selected [given names](https://github.com/faker-js/faker/blob/v10.6.0/src/locales/vi/person/first_name.ts)
and [surnames](https://github.com/faker-js/faker/blob/v10.6.0/src/locales/vi/person/last_name.ts)
from Faker.js v10.6.0. No Faker dependency or network call is needed at runtime.

Use `--candidates`, `--applications` and `--seed` for a smaller fixture run.
The minimum Candidate count is 40 so every catalogue scenario has a CV. For
example, use 40 Candidates and 20 Applications to review a smaller workload.
Use `--applications 0` to prepare PDFs for content review with no planned
Applications. An output directory must be new. Changes to the content tables
produce a new batch identity, so keep the original manifest for reruns of
previously imported fixtures.
At 1,000 Applications the default pagination constraints apply. An infeasible
target reports eligible counts by role and any unsatisfied page scenarios.
Keep the output directory for reruns. To regenerate into a second directory
with the same IDs, profiles, PDFs and pairs, pass the original `referenceTime`
as `--at` together with the original options while eligible postings and
scenario inputs are identical. Preparing with a fresh reference time
creates a new batch.

### Add specialist Applications to an imported batch

Use the manifest from the original 210-Candidate, 1,000-Application run. The
supplement adds five new Candidates and five Applications to each of the 22
specialist postings. Together the manifests cover 320 Candidates and 1,110
Applications, with six Candidates per specialist posting. The original batch
must already exist in the local database, and the 22 postings must still be
open and eligible when the supplement is prepared and imported.

```sh
python3 docker/dev-seed/bulk-applications/bulk.py prepare \
  ../output/pdf/gw-125-specialist-supplement \
  --supplement ../output/pdf/gw-125-applications/manifest.json
python3 docker/dev-seed/bulk-applications/bulk.py import \
  ../output/pdf/gw-125-specialist-supplement
```

Replace the base manifest path if your original batch lives elsewhere. Keep
both manifests. The supplement reuses the original reference time and seed and
has a single identity per base batch. The importer preserves the existing
Applications and their statuses. Each specialist posting gets six different
CV projects across the two batches. Use the original batch directory with
`verify.py` for the pagination smoke test on the core postings.

## Upload and import

Set `CLOUDINARY_CLOUD_NAME`, `CLOUDINARY_API_KEY`, and
`CLOUDINARY_API_SECRET` in the backend's `.env` or export them. The existing
project account can also host the fixture PDFs. The account must allow protected
PDF downloads through Cloudinary's signed API. Point the importer at a local
seeded database.

```sh
python3 docker/dev-seed/bulk-applications/bulk.py import ../output/pdf/gw-125-bulk
python3 docker/dev-seed/bulk-applications/verify.py ../output/pdf/gw-125-bulk --download
```

The importer verifies SQL eligibility before uploading, checks each PDF against
the manifest, and requires restricted Cloudinary metadata. It checks the first
asset through the signed PDF endpoint before uploading the rest. The database
transaction rechecks the plan and inserts accounts, Candidate profiles, one CV
per Candidate, Application Snapshots, shared-CV grants, and Status History.
A rerun with the same manifest preserves existing records and manual changes.
If an upload or the final database transaction fails, rerun with the same
manifest after resolving the error. Uploaded assets use content-derived keys
and disable overwrites so a retry can reuse them.

The verifier signs in as the seeded Owners and a generated Candidate. It checks
the Application lists, ordering, counts, status filters, history, and
cross-Company access. With `--download` it compares the Owner's downloaded PDF
to the original SHA-256. Users can exercise the same flow in the local app by
signing in as `demo_owner_luong_bac_may` with `GuardWork123!` and opening an
Application on the Java Job Posting.

For PostgreSQL and HTTP list tests without a provider account, use
`import --metadata-only` on a disposable database named `gw125_bulk_*`. Run the
verifier without `--download`. Those databases are reserved for synthetic
storage keys. The [reference CV smoke check](../reference-cvs/README.md#verify-a-submitted-reference-cv-gw-125-ticket-03)
remains a separate PDF-backed test of API upload, submission, CV deletion, and
download authorization.

Run the planner and storage contract checks with
`python3 -m unittest discover -s docker/dev-seed/bulk-applications`.
