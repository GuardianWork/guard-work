# backend

Spring Boot 4 REST API for **guard-work**.

## Tech Stack

- Java 25, Spring Boot 4.1.1 (spring-boot-starter-webmvc)
- PostgreSQL 18, Flyway for migrations
- Maven

## Getting Started

For the opt-in local AI workflow, see [JD scanning](../docs/backend/jd-scanning.md).
Authenticated Candidate, Staff and Recruiter clients can request shared analysis with
`POST /api/jobs/{jobId}/revisions/{revisionId}/scans` (`expectedRevisionVersion` body)
and read it with `GET` on the same path plus `/latest?expectedRevisionVersion=...`.
Both accept optional `asOfDate` (YYYY-MM-DD, Vietnam today by default) in the
POST body or GET query. Reuse across roles requires matching Company, content,
date, profile, mode and legal snapshot. Both enforce current JD visibility.
Published job detail exposes the published `revisionId`/`revisionVersion`. See the linked
shared API contract for statuses, privacy and version errors.
For real-mode startup and the authenticated Candidate Copilot, see
[local legal chat](../docs/backend/legal-chat.md).
For local, Docker/private-network or hosted AI service configuration in `backend/.env`,
see [configure an AI service](../docs/backend/legal-chat.md#configure-a-local-or-hosted-ai-service).
From the repository root, `bash ai/run-local.sh` starts the real AI adapter and
ngrok together, verifies HTTPS readiness and updates ignored `backend/.env`.
Keep that terminal open; restart a running backend to load the settings. Existing
Neo4j startup may prompt for sudo. See [one-command startup](../docs/backend/legal-chat.md#one-command-real-adapter-and-ngrok)
for prerequisites and hosted-backend setup.
Check adapter readiness publicly in Swagger using `GET /api/ai/health`; no token is required.
It checks connectivity and matching AI configuration without calling a model;
see the [readiness response contract](../docs/backend/legal-chat.md#check-ai-readiness-through-backend-swagger).

```bash
# 1. copy environment config and adjust values
cp .env.example .env

# 2. start postgres
docker compose up -d

# 3. run the application
./mvnw spring-boot:run

# 4. in another terminal, view mock account credentials and seed completion
docker compose logs -f seed
```

The app boots on `http://localhost:8080`, migrations run automatically via Flyway (`src/main/resources/db/migration`).

### Public and Staff frontend proxies

The public Vite frontend runs at `http://localhost:5137` and Staff at
`http://localhost:5138`. Both proxy `/api` to `http://localhost:8080` while preserving
the prefix. Each proxy must overwrite `X-Guardian-Portal` with `public` or `staff`.
Both call `POST /api/auth/login` with `{ "usernameOrEmail": "...", "password": "..." }`.
Responses retain `{ status, message, data }`, including the JSON token pair. Send
`Authorization: Bearer <accessToken>` for protected calls. Frontend token storage
remains `sessionStorage`; this change introduces no cookie session.

Public login accepts Platform `USER`; Staff login accepts Platform `STAFF`.
`/api/staff/**` still checks the signed Platform role: invalid/missing/expired tokens
return 401, insufficient role or wrong access-token portal returns 403. A portal
header cannot grant a role. Refresh/logout also check the stored portal; a mismatch
returns 401 without consuming the session. Omitted headers retain Swagger and older
clients by using authenticated role/session context. Legacy access tokens without a
portal claim use their signed role. See the [portal contract](../docs/software-requirements/auth/portal-routing-contract.md).

Same-origin Vite proxy calls require no direct browser CORS. For direct cross-origin
calls, set `GUARDWORK_CORS_ALLOWED_ORIGINS=http://localhost:5137,http://localhost:5138`
(or the exact deployed frontend origins). The default allowlist is empty; wildcards
are rejected. Allowed headers are `Authorization`, `Content-Type`, `X-Guardian-Portal`
and `X-Request-ID`; no credentialed cookies are enabled. CORS is not proxy authentication.
Deployment gateways must remove client-provided portal values and overwrite them
from trusted routing; prevent public access that bypasses the gateway if portal
source attribution is required.

Migration `V2026.10.24.82__bind_refresh_tokens_to_portal.sql` backfills existing refresh
sessions by Platform role and constrains new sessions to `public`/`staff`. Run it
with this backend release and stop old refresh-token writers before migration.
Earlier migrations are unchanged. Local Platform fixtures now use `demo_staff` /
`staff@demo.guardwork.test`; previously seeded `demo_admin` identifiers remain usable
with the migrated `STAFF` role. Company administrator fixtures retain Company `ADMIN`.

### Local mock data and login

Run the commands in this section from `backend/`. Keep the backend running in one
terminal and run Docker log/status commands in another.

#### Seed files

| File | Responsibility |
| --- | --- |
| [`docker-compose.yml`](docker-compose.yml) | Starts PostgreSQL and the local `seed` service; supplies database credentials and read-only mounts. |
| [`docker/dev-seed/seed.sh`](docker/dev-seed/seed.sh) | Checks the enable flag, waits for Flyway migrations, runs the SQL, and prints the account table after successful seeding. |
| [`docker/dev-seed/seed.sql`](docker/dev-seed/seed.sql) | Inserts demo accounts, Candidate/employer profiles, a demo Company with memberships, GW-93 moderation scenarios, 3 search-filter postings, 100 example published postings, 100 verified bulk companies (6 visible postings each; one industry and at most two locations per company), eight curated Companies with 40 Vietnamese postings, demo CV rows and notification inbox fixtures in one transaction. |
| [`.env.example`](.env.example) | Documents local database settings and `GUARDWORK_DEV_SEED_ENABLED`. |

The [GW-125 reference CV renderer](docker/dev-seed/reference-cvs/README.md)
produces local Vietnamese PDF fixtures and a Candidate-to-CV manifest independently
of the development database seed.

Edit `seed.sql` to change fixture definitions; existing rows are preserved on reruns,
so editing an INSERT does not update previously seeded accounts or their passwords.
Keep development fixtures separate from Flyway schema migrations.

#### GW-125 Application read fixtures

The local seed creates two Applications for reference Candidate `C-01`
(Lý Minh Khôi), using the same source CV `CV-01` and its filename
`demo-candidate-01.pdf`. The seed prints the actual Job Posting and submitted
Revision IDs alongside each Application ID.

| Job Posting marker | Application ID | Initial status |
| --- | --- | --- |
| `GW125-JAVA-BACKEND-01` | `a1250000-0000-4000-8000-000000000101` | `SUBMITTED` |
| `GW125-JAVA-BACKEND-02` | `a1250000-0000-4000-8000-000000000102` | `UNDER_REVIEW` |

Sign in as `demo_gw125_candidate_01` to read
`GET /api/candidate/applications` and `GET /api/candidate/applications/{applicationId}`.
Sign in as `demo_owner` to read the Job Posting's Application list and detail at
`GET /api/companies/me/jobs/{jobId}/applications` and
`GET /api/companies/me/jobs/{jobId}/applications/{applicationId}`.
Use the [default demo password](#demo-credentials-and-login-request) on new accounts.
Both detail views expose Application Status History. The Company Owner moves
the second Application from `SUBMITTED` to `UNDER_REVIEW` in the seeded history.

These fixtures include shared-CV metadata and access grants with synthetic
storage keys. Use the [reference CV smoke check](docker/dev-seed/reference-cvs/README.md)
for PDF upload and download verification. The two dedicated Java Backend
postings open for 30 days on their first insertion. The first import requires
the demo Company to be verified and unbanned, and its Owner to be active and
email-verified.
Subsequent runs preserve those submissions and manual edits, including later
status changes and CV deletion. An identifier collision rolls back the seed
transaction and identifies the conflicting fixture in the seed log.

#### GW-125 Bulk Application workload

The opt-in [bulk seed](docker/dev-seed/bulk-applications/README.md) uses the local
seed's 40 catalogue Job Postings to generate 210 fictional Candidate CVs and
1,000 distinct Applications by default. It exercises empty, full, and multi-page
lists and mixed Application Statuses. The fixture manifest records exact counts,
CV checksums, and education distribution. Downloadable CVs use the Cloudinary
account configured for the backend. The fixture records live in the local
seed database. The [specialist supplement](docker/dev-seed/bulk-applications/README.md#add-specialist-applications-to-an-imported-batch)
adds 110 Candidates and Applications to an imported batch, bringing each of the
22 specialist Job Postings to six fixture Applications.

#### Curated Vietnamese Job Catalogue

The local seed adds 40 Job Postings across eight fictional verified Companies.
Six Companies each offer one Java backend, one software testing, and one
warehouse coordination role. The other 22 postings cover retail, manufacturing,
food production, agricultural wholesale, hospitality, and building management.
Each Job Posting has an approved Published Revision with applications open
for 30 days from its first insertion.

| Candidate search keyword | Company Owner username | Postings |
| --- | --- | ---: |
| `Luồng Bạc Mây` | `demo_owner_luong_bac_may` | 3 |
| `Nhịp Lam Vân` | `demo_owner_nhip_lam_van` | 3 |
| `Nếp Sáng Mộc` | `demo_owner_nep_sang_moc` | 6 |
| `Vân Kim Hòa` | `demo_owner_van_kim_hoa` | 6 |
| `Bếp Mùa Lành` | `demo_owner_bep_mua_lanh` | 6 |
| `Phù Sa Xanh` | `demo_owner_phu_sa_xanh` | 6 |
| `Đêm Hổ Phách` | `demo_owner_dem_ho_phach` | 5 |
| `Thềm Đá Lam` | `demo_owner_tham_da_lam` | 5 |

Search by Company name to find its postings. For example, Nếp Sáng Mộc shows
Company-wide benefits in its public introduction, and the Bếp Mùa Lành
warehouse Job Posting shows role-specific benefits in its description. For a
protected view, sign in to the public portal with the corresponding Owner
account using the [default demo password](#demo-credentials-and-login-request)
and open its Company or Job Posting views. The existing APIs are
`GET /api/companies/me` and `GET /api/companies/me/jobs`.

The [listing sources](docker/dev-seed/catalogue-sources.md) are retained in the
repository. The public Job Postings use original Vietnamese descriptions, fictional
employer information, and city-level locations. The local seed uses these fixtures
offline alongside the existing search and moderation scenarios.

Repeat the local seed with `docker compose up -d seed`. It adds missing fixtures
and preserves existing Company, account and Job Posting records, including
deadlines and manual edits. Existing six-posting databases gain six Companies
and 34 Job Postings on rerun. Duplicate or foreign Job Posting markers cause the
seed to roll back with an identifier collision.
For existing seed databases, the same command renames the two former
`demo_catalogue_` Owner accounts in place. Their email, password, and membership
stay the same.

#### Startup and completion

The development Compose file starts PostgreSQL and a one-shot `seed` service using the
same PostgreSQL image. On a fresh volume, start the backend so Flyway can create the
schema; `seed` waits for all committed migrations before inserting fixtures. Docker
alone does not run Flyway or start the API. With an already migrated database, seeding
can finish immediately. Wait for `Local mock data ready` in `docker compose logs -f seed`
before logging in. An SQL error causes the entire seed transaction to roll back and
the service to exit unsuccessfully; inspect its logs if the ready message is absent.
Seed and migration bind mounts are read-only with shared SELinux labels (`ro,z`)
so the service can read them on SELinux-enabled Docker hosts.

```bash
docker compose ps -a seed
docker compose logs --tail 50 seed
```

The expected completed state is `Exited (0)` with `Local mock data ready` in the log.
The seed container is a one-shot task and does not need to stay running.

#### Demo credentials and login request

All newly created mock accounts use **`GuardWork123!`**. Log in with either username
or email:

| Account | Username | Email | Platform role | Company role |
| --- | --- | --- | --- | --- |
| Candidate | `demo_candidate` | `candidate@demo.guardwork.test` | `USER` | None |
| Platform staff | `demo_staff` | `staff@demo.guardwork.test` | `STAFF` | None |
| Company owner | `demo_owner` | `owner@demo.guardwork.test` | `USER` | `OWNER` |
| Company administrator | `demo_company_admin` | `company-admin@demo.guardwork.test` | `USER` | `ADMIN` |
| Recruiter | `demo_recruiter` | `recruiter@demo.guardwork.test` | `USER` | `RECRUITER` |
| Email-unverified User | `demo_employer_unverified` | `employer-unverified@demo.guardwork.test` | `USER` | None |

```bash
curl http://localhost:8080/api/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"usernameOrEmail":"demo_owner","password":"GuardWork123!"}'
```

In Swagger UI (`http://localhost:8080/swagger-ui/index.html`) or Postman, send
`POST /api/auth/login` with `Content-Type: application/json` and this body:

```json
{
  "usernameOrEmail": "demo_owner",
  "password": "GuardWork123!"
}
```

The login field is `usernameOrEmail`; `username` and `email` are not substitutes for
that request field. A successful response is HTTP 200 with `data.accessToken` and
`data.refreshToken`. Use the access token as `Authorization: Bearer <accessToken>`
when calling `GET /api/auth/me` to inspect the platform role and active Company membership.

#### Seeded data and reruns

Fixtures include a private Candidate profile, one verified demo Company, three active
Company memberships, and employer profiles with synthetic email proof, plus one
email-unverified User. Current phones are canonical User contacts; fresh fixtures
do not fabricate phone proof.
These are direct local fixtures, so no OTP or email delivery is needed. They preserve
the platform/Company role separation in GW-SR-AUTH-01 and GW-SR-REC-02; available
operations still depend on implemented APIs. The certificate URL is a placeholder;
no legal dossier, real document, CV file, or verification delivery is created. Synthetic Job Postings and their histories are included for GW-93 testing. A bulk fixture set adds 100 verified companies (`GW-DEMO-BULK-001`…`GW-DEMO-BULK-100`, owned by `demo_bulk_owner_001`…`demo_bulk_owner_100`, all using `GuardWork123!`) with six published postings each for the GW-123 public company directory; each company anchors one industry (derived from its name theme, with matching roles, salary band, employment types and work arrangements) and at most two locations (its home city, plus a secondary city for every fourth company), which keeps the directory and per-company role pagination demo data realistic and deterministic. Every seeded company also publishes a recruiter-authored public profile in `companies.content` (GW-123, schemaVersion 1: industry, introduction, work address, working hours, company scale and expertise), filled only while unset so manual edits made through `PUT /api/companies/me/profile` survive reruns.

Each `docker compose up -d` reruns an exited seed service and inserts missing fixtures.
It preserves existing passwords, statuses, Company state, profiles, and membership history;
it does not reset changes made during manual testing. Previously changed credentials
must be used as changed. Identifier collisions fail rather than granting privileges
to a different account. `docker compose restart postgres` only restarts PostgreSQL;
run `docker compose up -d seed` to rerun the seeder separately.

```bash
# Rerun the seed service and inspect its result.
docker compose up -d seed
docker compose logs -f seed
```

This Compose environment is local development only: PostgreSQL binds to loopback and
mock passwords are public. Set `GUARDWORK_DEV_SEED_ENABLED=false` in `.env` to disable
future seeding (existing fixtures remain). The isolated test Compose file never seeds
these accounts. No schema migration, API contract, or application authorization rule
is changed. Do not delete an existing database volume to enable seeding.

`POSTGRES_DB`, `POSTGRES_USER`, and `POSTGRES_PASSWORD` configure both development
Compose and the backend. `POSTGRES_HOST` is the host used by the backend (default
`localhost`); `POSTGRES_LOCAL_PORT` selects the published host port and takes precedence
over the backend-only fallback `POSTGRES_PORT`. Database/user/password changes on an
existing volume require matching database administration; container environment values
alone do not change previously initialized PostgreSQL credentials.

#### Troubleshooting login

| Symptom | What to check |
| --- | --- |
| Seed keeps waiting for migrations | Start the backend and confirm Flyway completed. Backend and Compose must use the same database. Check database connectivity if the backend has finished migrating but the seed still waits. |
| Seed exits unsuccessfully | Read `docker compose logs seed`; SQL errors roll back all fixture inserts. Resolve the reported collision or constraint failure before rerunning. |
| Log says `Local mock data disabled` | Set `GUARDWORK_DEV_SEED_ENABLED=true` in `.env`, then run `docker compose up -d seed`. |
| HTTP 400 during login | Send JSON with the exact fields `usernameOrEmail` and `password` as shown above. |
| HTTP 401 during login | Check the account table and ready message in the seed log, the target API/database, and the password. Rerunning seed preserves a password changed earlier. |
| HTTP 403 on a protected API after login | Check the account's current platform and Company roles using `/api/auth/me`. Company Admin and Recruiter accounts have platform role `USER`. |
| Connection refused | Start the backend and confirm its HTTP port. Docker starts the database and seed task; it does not start the API. |

Do not remove the development database volume to troubleshoot a login failure.

For local application DEBUG logging, run
`SPRING_PROFILES_ACTIVE=local ./mvnw spring-boot:run`. Default environments use
INFO. Logs go to the console and correlate requests through `X-Request-ID`.
See the [backend logging standard](../docs/convention/backend-logging.md) for
configuration, privacy rules, and examples.

## Project Structure

Feature-based packages, each following the **MVC** model. A feature with many files gets
child folders (`model/`, `repository/`, ...); a small feature is kept flat in a single package.

src/main/java/com/guardwork/backend/
├── BackendApplication.java        # Spring Boot entry point
├── common/                        # Shared response wrappers (ApiResponse, PageResponse)
├── logging/                       # Request correlation, summaries, and safe diagnostics
├── user/                          # User entity + persistence (shared)
│   ├── model/
│   │   └── User.java
│   └── repository/
│       └── UserRepository.java        # Spring Data JPA repository interface
├── auth/                          # Auth feature (flat — few files)
├── company/                       # Company management & verification request
│   ├── model/
│   ├── repository/
│   ├── dto/
│   ├── service/
│   └── controller/
├── audit/                         # Append-only audit logging & immutability
│   ├── model/
│   ├── repository/
│   └── service/
└── staff/                         # Staff governance & verification queue/decisions
    ├── dto/
    ├── service/
    └── controller/
```

### Layer responsibilities (MVC)

| Layer        | Responsibility                                                     |
| ------------- | ------------------------------------------------------------------- |
| `model`       | Entity POJOs with JPA annotations (e.g. `User`)                    |
| `repository`  | Data access — Spring Data JPA repository interfaces                 |
| `service`     | Business logic and validation (e.g. `AuthService`)                  |
| `controller`  | Thin HTTP layer, maps DTOs ↔ service                                |
| `dto`         | Request/response objects (flat in the feature package)              |

### Conventions

- One feature = one top-level package (`user`, `auth`, ...).
- Business logic lives in `service`, never in `controller`.
- Services access persistence through repositories and models; services contain no direct SQL.
- Within an approved workflow, a service may compose the narrow shared authorization, audit and
  notification services. A feature service owns the business transaction; audit and notification
  intent join that transaction, while dispatch runs after commit. This exception supports the
  approved Company Membership composition and does not authorize general service-to-service
  dependencies or new shared architecture.
- DB access via Spring Data JPA.

## Shared registration and email verification

Shared registration creates an active unverified User and sends no mail. Users may
sign in and use Candidate capabilities immediately; they explicitly request and
confirm email proof before applicable new-User recruiting operations. See
[shared registration](../docs/backend/unified-registration.md) for endpoints,
capability fields, mail configuration, the consolidated account-email proof migration and coordinated rollout.
Account email verification uses a six-digit code entered as the string `emailSecret`, valid
for 10 minutes with at most five failed attempts and a 60-second resend cooldown.
Migration `V2026.10.30.85__account_email_verification_codes.sql` adds the persisted
attempt counter and invalidates outstanding account-verification links; request a new code
after deployment. Deploy the client code-entry form with this backend. Invitation links
and their delivery configuration are unchanged. Account code mail needs only
`ONBOARDING_EMAIL_FROM` and `ONBOARDING_EMAIL_CREDENTIAL`, without a frontend URL.
All Users follow the same recruiting email gate; stored verification flags are preserved. No phone proof
or account type is added to shared registration. Continue through
[complete Company setup](../docs/backend/company-setup.md) or
[verified-email invitation acceptance](../docs/backend/verified-email-invitations.md).
Separate employer signup, phone OTP, provisional saves and standalone evidence uploads
are [retired with HTTP 410](../docs/backend/employer-onboarding.md); retained records remain intact.
No frontend source is bundled in this checkout.

## API Docs

Swagger UI is exposed via [springdoc-openapi](https://springdoc.org/):

- Swagger UI: http://localhost:8080/swagger-ui/index.html
- OpenAPI spec: http://localhost:8080/v3/api-docs

Staff API `ResponseStatusException`s use the standard response envelope with the original HTTP
status and reason.

Company verification responses for Staff and Owner views expose `processingStatus` and
`reviewOutcome` alongside the existing `verificationStatus`. `PENDING` maps to processing
`PENDING` with a null outcome; `VERIFIED` and `REJECTED` map to processing `CHECKED` with the
corresponding outcome. Eligibility continues to use `verificationStatus`; `CHECKED` alone does
not mean approval. These are derived fields and require no schema migration.
See [complete Company setup](../docs/backend/company-setup.md) for atomic multipart dossiers,
private legal evidence, Staff review and rejected correction, and [retirement and decision delivery](../docs/backend/employer-onboarding.md)
for mail configuration, retained-data compatibility and recovery. The approved replacement is
recorded in [ADR 0008](../docs/architecture/decisions/0008-unified-registration-and-company-setup.md).

Company, Staff and known application-error advice use order `0`, ahead of the global
`InternalServerExceptionHandler` at `LOWEST_PRECEDENCE`. Spring selects the first applicable
advice with a matching handler; this ordering preserves existing status codes and response
envelopes before the catch-all maps unexpected exceptions to a generic HTTP 500.

See [private Job Posting drafts](../docs/backend/job-drafts.md) for the Company job APIs,
content bounds, eligibility, single migration, and notification compatibility.

See [Recruiter Application listing](../docs/backend/recruiter-application-listing.md)
for its access rules, query parameters, privacy boundary, and response contract.
Submitted-CV access and retention are documented in
[ADR 0012](../docs/architecture/decisions/0012-cv-access-grants-and-retention.md) and
[GW-SR-CV-02](../docs/software-requirements/can/candidate-cv-access-retention-spec.md).

### Candidate Public Company Discovery and Dossier (GW-123)

`GET /api/companies/public` returns a paginated directory of publicly listable companies
(`VERIFIED` and not banned), including companies with no publicly visible job posting. Entries
are ordered by visible role count (descending), then company name, then id, so idle companies
sort last. The approved scope for this API change is keyword-only search; `page` and `size` follow
the project pagination bounds (default `20`, maximum `20`).

`GET /api/companies/public/{companyId}` returns the company dossier for the general/info
tab (id, name, summary derived from all visible postings — an empty summary when the company
has none — and `profile`, the recruiter-authored public payload, omitted when the company has not
published one). `GET /api/companies/public/{companyId}/roles` returns the opening roles tab as a
paginated `PageResponse` (`page`/`size`, default `20`, maximum `20`) of visible roles, or an empty
page when there are none.

Recruiters publish or clear their company's public profile with `PUT /api/companies/me/profile`
(OWNER/ADMIN memberships with a recruiting-eligible account only; `40303 INSUFFICIENT_COMPANY_ROLE`
otherwise). The body is the payload from the `profile` object (no `schemaVersion` — the server
stamps it); omitted fields are cleared and `{}` clears the profile. The payload is stored in
`companies.content` (JSONB, schemaVersion 1) and is self-declared by the company — it is not
GuardianWork-verified. See the spec for field limits and the `workingHours` format.

All three endpoints reuse the job-search module for public visibility, keyword escaping,
diacritic-insensitive matching and posting projection. They send
`Cache-Control: no-store`. Unknown companies and companies that are not publicly listable
(unverified, rejected or banned) return `40400 COMPANY_NOT_FOUND`.

Public reads are anonymous and permitted before the protected Company management routes and
before the email-proof gate for authenticated users.

See [Candidate Company Review API](../docs/software-requirements/can/company-review-api-spec.md)
for the approved contract, response shapes and error catalogue.

## Database

- Schema managed via Flyway: `src/main/resources/db/migration` (`V{version}__{description}.sql`).
- GW-119 uses `V2026.11.14.119__local_jd_scans.sql`. Its migration was renumbered
  before merge to avoid colliding with the existing interview-stage migration
  (`2026.11.10.103`); the SQL is unchanged. Databases that already applied the old
  JD-scan version need a reviewed compatibility plan before upgrading. Do not run
  Flyway repair or reset a database containing retained data to bypass validation.
- Local Postgres via `docker-compose.yml`, connection settings in `application.properties`.
- Access-token lifetime is configurable with `GUARDWORK_JWT_ACCESS_EXPIRATION_MS` (milliseconds,
  default `900000`, or 15 minutes). Spring Boot imports an optional `.env` file from the backend
  working directory. Its values override the optional `../ai/.env.local` fallback;
  exported environment variables (including Render settings) override both files.

### Candidate CV access grants

A CV shared with a submitted application is authorized by a `candidate_cv_access_grants` row for
the receiving Company, never by the snapshot storage key. The grant is open-ended while the
Candidate keeps the library CV, bounds itself to `deleted_at + CANDIDATE_CV_ACCESS_GRANT_TTL`
(default `30d`) once the Candidate removes it from the library **while the Application is in an
active review stage**, and is revoked immediately on `REJECTED`, `WITHDRAWN`, `INACTIVE`, or when
the Candidate deletes the CV for a `HIRED` Application. An Application with no status change for
`APPLICATION_REVIEW_INACTIVITY_TTL` (default `30d`) becomes reversible `INACTIVE`; reactivation goes
through `UNDER_REVIEW` and starts a new grant epoch only while the library CV exists.
`CANDIDATE_CV_RETENTION_POLL_MS` (default `60000`) controls the library purge worker's batch delay
and `CANDIDATE_CV_RETENTION_WORKER_ENABLED` disables it; purge is append-only and idempotent, and
access is denied at read time regardless of worker timing. Inactivity uses
`APPLICATION_REVIEW_INACTIVITY_POLL_MS`, `APPLICATION_REVIEW_INACTIVITY_WORKER_ENABLED`, and
`APPLICATION_REVIEW_INACTIVITY_BATCH_SIZE` (default `100`). Rejection deletes only the
application-specific legacy copy through `APPLICATION_CV_PURGE_POLL_MS`/`_WORKER_ENABLED`/`_BATCH_SIZE`
and records `application_snapshots.cv_purged_at`; snapshot metadata is retained and shared library
objects are never deleted by that path. Tests disable the workers and call
`CandidateCvRetentionService.purgeDue`, `ApplicationInactivityService.expireDue`, and
`ApplicationCvPurgeService.purgeDue` directly.
`BACKEND_TEST_DATABASE_URL` points the integration suite at an isolated test database, which is
required when a shared test database has already applied migrations from another branch. The
[access-control matrix](../docs/backend/candidate-cv-access-control-matrix.md) (Vietnamese) lists
every principal, resource state, and endpoint outcome.

## Tooling

```bash
docker compose -f docker-compose.test.yml up -d --wait  # start test database once
./mvnw test            # run tests
./mvnw package         # build
```

After switching branches, use `./mvnw clean test` or `./mvnw clean package` so
removed test classes and migration resources cannot remain in `target/` and alter
verification. If an isolated test database already applied migrations from another
branch, use a separately named isolated test database via
`BACKEND_TEST_DATABASE_URL`; do not repair migration history or reset a shared
or development database to hide a build mismatch.

### Public job search

`GET /api/jobs/search` matches `keyword` against the published title, description,
location, and Company name without case or Vietnamese accent sensitivity. SQL wildcard
characters (`%` and `_`) are treated literally. Company-name matches use the same
visibility rules and pagination/count query as other keyword matches. Signed-in callers
still do not see postings from their current Company in search results.

### Job publication and expiry

Platform Staff members decide pending submitted revisions with
`PUT /api/staff/job-revisions/{revisionId}/decision`, providing the current job and
revision versions, `outcome` (`APPROVED` or `REJECTED`), and a trimmed 10–1,000
character rejection reason when rejecting. Company membership does not restrict
platform review, including review of the Staff member's own Company. Decisions
preserve submitted content and record both job and platform audit facts. Approval
rechecks Company verification, suspension, current responsibility and the proposed
deadline before publishing. Review recipients use the existing durable outbox and
inbox retry mechanism.

`GET /api/jobs/{jobId}` is public, including for signed-in users still completing
onboarding. It returns only approved content and Company ID/name. Drafts and
suspended Companies return 404. Availability becomes false at the approved deadline,
including when scheduled reconciliation has not yet run; expired approved details
remain readable. This endpoint does not accept Applications.

Public job detail also includes nullable `aiAnalysis`: the retained completed report
matching the exact published revision, with analysis date and outdated status.
Reads never start AI work; private draft analyses stay concealed. Search lists leave
this field null. See [candidate analysis integration](../docs/backend/jd-scanning.md#candidate-job-detail-integration)
for the response and client rendering contract. No migration is required.

Expiry reconciles under Company then job locks and records one `JOB_EXPIRED` fact.
The scheduled worker uses `jobs.expiry.poll-ms=60000` and
`jobs.expiry.batch-size=100` defaults (valid batch range 1–1000), committing each
job independently. Set `jobs.expiry.worker-enabled=false` to disable scheduling;
`JobExpiryService.expireDue()` is the bounded operational recovery entry point.
Tests disable scheduling and control the Clock explicitly. No schema migration or
new dependency accompanies moderation, public details, or expiry.


### Staff Job Posting hiding and history

UC-13/UC-14 add `PUT /api/staff/jobs/{jobId}/hide` and
`GET /api/staff/jobs/{jobId}/history` for active Platform Staff. A current job version
and a trimmed 1–1000 code-point reason are required to suspend a public posting.
The change and both audit records commit atomically; history is read-only and
paginated independently of revision history. Both the Company-enforcement
`staff_suspended` flag and the individual Staff
`SUSPENDED` status hide content on the public job endpoint. Company unban or ban
expiry preserves posting suspension. Suspended content is unavailable on
the public job endpoint; Company authoring/lifecycle actions cannot restore it.
Pending review decisions preserve suspension.

Migration `V2026.10.31.86__staff_job_suspension.sql` adds `SUSPENDED` to the status
constraint. Deploy compatible clients and stop older writers; rollback requires
reviewed treatment of suspended rows. Public job details send `Cache-Control:
no-store`; existing responses cached before rollout may require invalidation.
See [job workflow documentation](../docs/backend/job-drafts.md#staff-hiding-and-posting-event-history-gw-93)
and the [approved contract](../docs/software-requirements/adm/staff-job-management-contract.md).
GW-93 added no dependency, notification channel, public search or restoration workflow.

### Staff Job Posting restoration (GW-107)

UC-21 adds `PUT /api/staff/jobs/{jobId}/restore` for active Platform Staff. Supply
the current job version and a required resolution reason. Restoration requires a
`SUSPENDED` posting, approved published revision, future approved deadline,
verified unbanned Company, and no independent `staff_suspended` restriction.
It atomically changes the status to `PUBLISHED` and records job/platform audits.
During individual Staff suspension, Company job mutations including pending
withdrawal, assignment and owner-responsibility changes are blocked; authorized
job reads remain. GW-100 continues to hide Application lists during suspension.
See the [GW-107 contract](../docs/software-requirements/adm/staff-job-restoration-contract.md)
and [frontend handoff](../docs/backend/staff-job-management-frontend-integration.md).
No migration, dependency or new notification channel is needed.


### GW-93 development Job Postings

The existing local seed now creates nine Vietnamese demo jobs under `GW-DEMO-LOCAL-001`.
They use synthetic content/history, Owner Responsibility and an assignment to the
existing active `demo_recruiter` membership when eligible. No notification or mail
is sent. These are development fixtures, not evidence of real review/delivery.

| Fixture marker | Initial Job Posting state | Manual check |
| --- | --- | --- |
| `GW93-HIDE-READY` | `PUBLISHED` | Public content is readable; Staff can hide it with current version and reason. |
| `GW93-PUBLISHED-EDIT` | `PUBLISHED` | A second revision is pending; pending content must not replace public approved content. |
| `GW93-SUSPENDED` | `SUSPENDED` | Public GET returns 404; Staff history retains actor and reason. |
| `GW93-SUSPENDED-EDIT` | `SUSPENDED` | A second revision is pending; approving it must keep the posting hidden. |
| `GW93-PAUSED` | `PAUSED` | Public details remain readable with applications unavailable; hide returns conflict. |
| `GW93-CLOSED` | `CLOSED` | Public details remain readable; hide/resume are unavailable. |
| `GW93-EXPIRED` | `EXPIRED` | Past approved deadline, no applications, system expiry actor is null. |
| `GW93-DRAFT` | `DRAFT` | Private incomplete draft; absent from submitted-revision Staff queues. |
| `GW93-PENDING` | `DRAFT` | First revision is `PENDING_REVIEW`; Staff can inspect/decide it; no public content yet. |

Start the backend to apply committed Flyway migrations, then run:

```bash
docker compose up -d seed
docker compose logs --tail 80 seed
```

The output lists each fixture marker, actual job/revision IDs, current states and
version tokens. IDs are allocated by PostgreSQL; do not assume a fixed ID.
Use `demo_staff` / `GuardWork123!` in the Staff portal, or `demo_owner` and
`demo_recruiter` with the same initial password in the public portal. Existing
passwords are preserved, so use changed credentials when applicable.

For Staff navigation, request `GET /api/staff/job-revisions?status=ALL`; the default
queue shows only pending revisions. Use the printed `job_id` for public details and
posting history, and reload a Staff revision for its current `jobVersion` before
hiding. See the [frontend integration guide](../docs/backend/staff-job-management-frontend-integration.md).

Reruns identify jobs by the stable `developmentFixture` marker in their immutable
`JOB_CREATED` facts, create only missing fixtures, and preserve all existing
content, versions, reviews, assignments and manual hide/pause/close actions. They
never restore a removed Recruiter membership or reset Company/account restrictions.
Fresh public deadlines are 30 days from the initial seed run; reruns do not extend
them. The expired scenario starts one day in the past. If a demo Owner/Staff/Company
is no longer eligible, creating missing jobs fails atomically with a clear error
rather than overriding its state. Duplicate or foreign fixture markers fail as
identifier collisions. No schema migration or dependency is added.

### Notification inbox fixtures

The local seed also inserts twelve synthetic notifications covering every current event type
(`JOB_*`, `APPLICATION_*`, `RECRUITER_ACCEPTED`, `MEMBERSHIP_REMOVED`), so graders can
open the inbox without triggering real business flows. They reuse `GW93` jobs and create
three demo applications for the `demo_candidate` so `APPLICATION_*` rows satisfy the
`ck_application_inbox_context` check without mail or outbox delivery. Two additional
`APPLICATION_INACTIVE` rows point to the paused GW-112 fixture described below.

| Recipient | Fixture | Manual check |
| --- | --- | --- |
| `demo_recruiter` | `JOB_ASSIGNED` (read), `JOB_UNASSIGNED` (unread), `APPLICATION_INACTIVE` (unread), `MEMBERSHIP_REMOVED` (unread) | Last: title and receiver survive `GET /api/me/notifications`. |
| `demo_owner` | `JOB_NEEDS_REASSIGNMENT` (unread), `JOB_REVISION_APPROVED` (read), `JOB_REVISION_REJECTED` (unread), `APPLICATION_WITHDRAWN` (unread), `APPLICATION_INACTIVE` (unread), `RECRUITER_ACCEPTED` (read) | Mark one unread read via `PATCH`; rerun must not reset it. |
| `demo_candidate` | `APPLICATION_STATUS_CHANGED` (unread), `APPLICATION_REJECTED` (read) | Read one via `PATCH`; rerun preserves the read timestamp. |

Outbox rows are inserted already `delivered_at`-ed, so the dispatcher never re-sends them. Each
outbox fixture stores its context in `payload` (`companyId`, `companyName`, `jobId`,
`revisionId`, and `applicationId`/`jobTitle` for application rows); the dispatcher maps those keys
to the inbox columns. `title`/`body` mirror `NotificationTemplate` copy for manual browsing only;
the frozen snapshot never rewrites history. Reruns identify fixtures by fixed `event_id` UUIDs and
`ON CONFLICT DO NOTHING`, so they are idempotent and preserve existing reads.
Each fixture also carries its `audience`: `APPLICATION_STATUS_CHANGED`,
`APPLICATION_REJECTED`, `APPLICATION_INTERVIEWING`, and `APPLICATION_HIRED` are `CANDIDATE`;
`APPLICATION_WITHDRAWN` and `APPLICATION_INACTIVE` are `RECRUITER`. Browsing as
`demo_candidate` with `?audience=CANDIDATE` shows only the candidate items.

### CV access and inactivity fixtures (GW-112)

The seed adds two Candidate CV rows and four Applications on `PUBLISHED-JOB-002` through
`PUBLISHED-JOB-005`:

| Application | Status | Seeded access state |
| --- | --- | --- |
| `a04a0000-0000-4000-8000-000000000004` | `UNDER_REVIEW` | `SHARED` snapshot with a live grant; the Company can read the shared CV. |
| `a04a0000-0000-4000-8000-000000000005` | `INACTIVE` | Grant revoked; the Company can read the Application but not the CV. Owner and assigned Recruiter receive `APPLICATION_INACTIVE`. |
| `a04a0000-0000-4000-8000-000000000006` | `SHORTLISTED` | Candidate CV tombstoned; live grant expires after the bounded review window (about 29 days from first seeding). |
| `a04a0000-0000-4000-8000-000000000007` | `HIRED` | Candidate CV tombstoned; grant already revoked, so Company access ended immediately. |

The CV keys are synthetic and no Cloudinary object is created, matching the existing demo
fixtures. The rows exercise grant state, `canViewCv`, `reviewWindowEndsAt`, `inactivityDeadline`,
and Company-only inactivity notifications. Reruns preserve manual status changes, grant state,
read markers, and the review-window expiry. No schema migration or dependency is added.

### Own account control (GW-95)

See [account-control integration and rollout](../docs/backend/account-control.md) for
personal settings, verified-email password changes, temporary deactivation and pending
deletion requests with secure recovery. Migration `V2026.10.31.94__own_account_control.sql`
adds voluntary lifecycle independently of Staff bans and removes duplicate Candidate names.
Candidate clients must replace writable `fullName` with `firstName`/`lastName` in the same
rollout; account and profile now share identity. Stop old writers before migration.
No permanent erasure or Staff deletion processor is delivered.

Frontend implementers: use the [GW-95 integration guide](../docs/backend/account-control-frontend-integration.md)
for payloads, settings/recovery screens, lifecycle errors, token clearing and coordinated Candidate client migration.

### User reports and Staff inspection (GW-99)

Active public Users submit multipart reports through `POST /api/reports`. Staff
list/filter/detail and private evidence downloads use `/api/staff/reports`.
Inspection changes no processing status and applies no sanction. See the
[integration guide](../docs/backend/user-reports.md) and
[scoped contract](../docs/software-requirements/adm/user-report-intake-contract.md).

Apply additive migrations `V2026.11.01.99__user_report_intake.sql` and
`V2026.11.01.100__user_report_evidence.sql` before deployment. Reports, private
evidence and safe audit entries commit together. Evidence accepts up to three PDF,
PNG or JPEG files of at most 5 MiB each, with matching signatures/media types.
Only the exact report-intake servlet has a 16 MiB request allowance; default
Company multipart limits stay at 10 MiB per file and 11 MiB per request. No
dependency, external storage, report adjudication or notification channel is added.

### Personal Staff activity history (GW-104)

Staff can query their own committed account-management, job-review and Company
verification activity with `GET /api/staff/me/activities`. Filtering and fixed
20-record pagination run in PostgreSQL; responses allowlist historical facts.
See the [frontend implementation guide](../docs/backend/personal-staff-activity-history.md)
for Vietnamese UI labels, query rules, response examples and error handling.
No migration or dependency is added. Future job-review audits include before/after
review states; retained historical audit records are never rewritten.

### Application totals in employer job lists

`GET /api/companies/me/jobs` includes nullable `applicationCount` on each job.
It counts all submitted application records across current statuses (including withdrawn),
matching the unfiltered application-list total. A zero means no applications; null
means unavailable (suspended jobs). Non-list job responses leave the field null.
Counts are aggregated once for the authorized page and company, with no per-job
application requests. Existing Owner/Recruiter assignment visibility is preserved.
This additive display field requires no migration. Frontends may display a link
without a count while an older backend is deployed.

### Candidate access during Staff JD suspension (GW-130)

Candidate application summaries/details add `jobSuspended` while retaining application
summaries and eligible withdrawal during individual JD suspension. Submitted details/history,
CV metadata and Application CV downloads are concealed until restoration.
Public JD discovery/detail and new applications remain unavailable. Candidate applicants in
all statuses receive separate Candidate-audience suspension/restoration inbox notices linking
to their own applications. Company Application concealment and independent Company-ban/CV
restrictions remain. See [the Candidate integration guide](../docs/backend/candidate-job-suspension.md).

Apply `V2026.11.24.130__candidate_job_suspension_notifications.sql` through Flyway
before producing Candidate JD notices. It extends notification context constraints
without rewriting existing rows. Flyway runs at context startup; a DevTools restart
requires the SQL resource to have reached `target/classes` first. Saving source SQL
alone does not apply a migration.
