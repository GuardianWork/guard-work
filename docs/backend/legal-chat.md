# Local legal chat

POST `/api/candidates/me/legal-chat` accepts `{"question":"...","asOfDate":"2018-06-01"}` in the existing
`{status,message,data}` envelope. It requires an authenticated public-portal USER;
Staff, revoked and deactivated sessions cannot call it. Questions are independent,
trimmed and limited to 2000 Unicode code points. No account/profile fields or chat
history go to the provider. Chat is not persisted; browser threads clear on reload.

`data` includes `schemaVersion="1"`, `mode="crawler"`, `profile`, `legalSnapshot`,
`asOfDate` (Vietnam date), `model`, `status=ANSWERED|INSUFFICIENT_CONTEXT`, `answer`,
`citations`, `warnings`, and `usage.available`. Citations contain `nodeId`, `label`,
`documentNumber`, exact `quote`, `quoteGrounded=true`, `effectiveStatus` and
`applicability=UNVERIFIED`. The selected retrieval service validates quotations against complete
retrieved articles. This does not prove answer entailment or present applicability.
Render all source/model text as text.

## Timeline service (GW-156)

Omit `asOfDate` to use today in `Asia/Ho_Chi_Minh`. Supply an ISO calendar date
(`YYYY-MM-DD`) to select the 1994, 2012 or 2019 Labor Code by the original
document interval, including the start and excluding the end. Invalid dates return 400.
The chat and JD routes share this optional configuration. From the sibling
`GuardianWork/crawler` checkout on `enhance-timeline`, configure its provider
locally and start the private service with the appropriate export.

```bash
CHATBOT_HOST=127.0.0.1 LABOR_NODES=../data/graph_new/nodes.jsonl .venv/bin/python -m graph.qa_server
```

In GuardWork, set `GUARDWORK_AI_TIMELINE_URL=http://127.0.0.1:8000` and
`GUARDWORK_AI_TIMELINE_MODEL` to the crawler's deployed generation model in
`ai/.env.local`. Change the profile and snapshot to identify this deployment
and match them in Spring. Start `bash ai/run-local.sh adapter` and the backend.
The adapter check verifies configuration only for this mode. Use synthetic
queries to verify the crawler. Keep its unauthenticated port private.
The shared key stays between Spring and the adapter. Only the question or JD
and the resolved date go to `POST /api/chat` or `POST /api/jd/analyze`.
A failure or mismatched date never triggers a retry for a different day.

Schema 1 adds nullable `document` and optional `historicalReferences`. A document
has `id`, `title`, `number`, `validFrom`, nullable `validTo`, nullable `effectiveStatus`
and `applicability=UNVERIFIED`. Each reference contains `index` (0 for chat),
`document`, `nodeId`, `label`, `quote` and `purpose=HISTORICAL_ONLY`. Fallback
can involve additional generation calls. Render history separately, even when
`INSUFFICIENT_CONTEXT` has no citations. Before coverage, the document is null.

## Local Neo4j retrieval

With the timeline URL unset, retrieval uses a bounded in-process snapshot of complete Labor Code articles from
Neo4j and BM25 with adjacent Vietnamese syllable pairs. This avoids the global
fulltext index's cross-corpus cutoff/ranking problem without embedding API calls.
The startup index includes original and amended article text. For each question
the sibling crawler's `graph.validity.timeline` and `resolve` select text for
the requested date within the single active Labor Code. Deploy a crawler revision with these functions and
imported Work, Expression and INCLUDES data. Restart the adapter and update
the matching corpus/profile configuration after source or ranking changes.

### Dated citations (GW-152)

Schema 1 citations can include `sourceUrl` (only the exact HTTPS VBPL document
URL for the cited document), `htmlId` (the selected source's UUID, nullable),
`versionId` (stable article ID with optional `@YYYY-MM-DD` suffix),
`versionValidFrom` (inclusive), `versionValidTo` (exclusive or null for an
open end) and `availability`. The owning `asOfDate` must fall in the recorded
interval. Missing fields remain valid for older reports. Only `AVAILABLE` text
can support a quotation. Missing, ambiguous, repealed or reconstructed evidence
produces warnings. Chat abstains with no citations if no usable sources remain.
Source links and version metadata come from retrieved evidence after grounding.
No historical date input is accepted.

Suggested questions also use real requests. The frontend shows pending/recoverable
errors, keeps failed questions for explicit retry, suppresses duplicate submissions
and aborts abandoned requests on unmount. Responses stay with their original browser
thread when switching. Include full context in each question. No sample fallback.

Errors: 400 invalid input; 401 session; 403 Staff; 429 adapter busy; 503 disabled/stub
configuration, invalid response or provider unavailable. At most two adapter
operations run concurrently. Cancellation does not guarantee cancellation of an
already-started provider call; wrapper retries can incur additional cost. Ordinary
marketplace operations do not depend on chat availability.

## Start and verify

### One command: real adapter and ngrok

From the repository root:

```bash
bash ai/run-local.sh
```

The default command (also `service` or `ngrok`) starts the existing local Neo4j
system service if its configured local Bolt port is unavailable, then starts the real
adapter and an ngrok HTTPS tunnel. Starting Neo4j may ask for your sudo password.
It waits for matching local and public `/health` responses before printing
`AI service READY`. No paid model request is made. The sibling crawler virtualenv,
provider credentials, imported legal corpus/index and authenticated ngrok installation
must already exist; the script does not install dependencies or import data.

Settings are read as data, with precedence: process environment, `backend/.env`,
`ai/.env.ngrok.local`, `ai/.env.local`, then the sibling `crawler/.env` fallback.
Keep `NGROK_AUTHTOKEN` in ignored `ai/.env.ngrok.local` or use ngrok's existing login
configuration. Optional `NGROK_URL=https://your-domain.ngrok-free.app` selects a
reserved endpoint. Otherwise an existing ngrok URL in `GUARDWORK_AI_ADAPTER_URL`
is reused; without either, ngrok chooses the endpoint. The local agent API must use
its default loopback port 4040. Ports 8011 and 4040 must be free; existing processes
are never killed or reused. Request inspection is disabled to avoid capturing JDs,
chat content and shared-key headers in the local inspector. See the
[ngrok CLI](https://ngrok.com/docs/gateway/agent/cli) and
[local agent API](https://ngrok.com/docs/gateway/agent/api).

After readiness, the script updates only the six `GUARDWORK_AI_*` connection/identity
settings in ignored `backend/.env`, preserving unrelated configuration. This includes
the matching caller key, which is never printed. Restart a running local backend
to load changes. For Render, copy the printed URL and matching AI settings into its
Environment configuration and redeploy; the script does not modify remote hosting.

Keep the terminal open. Ctrl+C stops only the adapter and tunnel started by this
invocation. A failed child also stops its sibling and exits with an error; startup
logs are kept in the printed private temporary directory. Neo4j is left running as
a shared service. Do not share logs or local environment files.

The existing explicit `adapter`, `backend` and `check` commands below retain their
previous behavior; only the no-argument default now starts adapter plus ngrok.

### Separate processes and model verification

For a separately hosted adapter, use the environment setup below instead of
starting a second local adapter. Local startup remains supported.

1. Start the existing development PostgreSQL and Neo4j services. On this machine,
   Neo4j uses `sudo systemctl start neo4j`. Preserve existing data.
2. Verify working provider credentials/model in the crawler environment, imported
   active Labor Code and ONLINE `legal_chunk_text` index. A catalogue entry/key being
   present does not prove the account can invoke a model. Retired/denied models need
   an explicit local configuration change.
3. Copy `ai/.env.example` to ignored `ai/.env.local`; set the actual corpus identifier.
   Optionally select `LLM_BACKEND=gemini` or `nvidia`. Change the analysis profile after
   a provider/model change to prevent reusing earlier results.
4. From the repository root run `bash ai/run-local.sh check`. It checks dependencies,
   key presence, Neo4j and corpus/index without making a model call.
5. Stop old adapter/backend instances, then in separate terminals run
   `bash ai/run-local.sh adapter` and `bash ai/run-local.sh backend`. Both load the same
   local settings and explicitly select real mode. Ports are never killed automatically.
   A normal backend start from `backend/` also imports `../ai/.env.local`, so configured
   real mode survives restarting with `./mvnw spring-boot:run`. Explicit process
   environment variables still take precedence over the local file.
   GET `http://127.0.0.1:8011/health` should report `mode=crawler` and matching profile
   and snapshot. This is a startup/config check, not ongoing provider availability.
6. Run `python3 -m ai.smoke --require-real --chat --wait-seconds 720`. It creates one
   synthetic private draft, verifies real JD completion/reuse and requires a real
   grounded chat answer. It never submits/publishes. The old default smoke still
   intentionally supports stub tests; `--require-real` prevents confusing those with
   model verification.
7. Test `/can/copilot` as a Candidate: POST, response, source quotation and recoverable
   outage. Test `/rec/jobs` as an owner: synthetic draft, queued → completed, real mode,
   citations and repeat reuse. A no-evidence abstention alone does not prove a model
   call; use a question whose source exists in the imported corpus.

Credentials, local settings and screenshots remain untracked. No dependency or
database migration is required.

## Configure a local or hosted AI service

The backend reads the service connection from `backend/.env` when started from
`backend/`. That file overrides the optional shared `ai/.env.local` defaults.
Process environment variables, including Render's Environment settings, override
both files. Restart/redeploy the backend after changing connection settings.

```dotenv
GUARDWORK_AI_ENABLED=true
GUARDWORK_AI_MODE=crawler
GUARDWORK_AI_ADAPTER_URL=https://ai.example.com
GUARDWORK_AI_SHARED_KEY=<same-strong-secret-as-the-ai-service>
GUARDWORK_AI_PROFILE=<matching-analysis-profile>
GUARDWORK_AI_LEGAL_SNAPSHOT=<matching-imported-corpus-id>
```

`GUARDWORK_AI_ADAPTER_URL` is a base URL. Examples include
`http://127.0.0.1:8011`, `http://ai-service:8011` on a trusted private network,
`https://ai.example.com` and `https://ai.example.com/guardwork` behind a path-based
gateway. Use HTTPS for public services, including ngrok. The backend validates
normal TLS certificates and never follows redirects. Embedded URL credentials,
query strings, fragments, invalid ports and non-HTTP(S) URLs are rejected.
Only operator configuration selects the destination; browser/model arguments cannot.

HTTP outside literal loopback is rejected by default. To use a trusted private
HTTP service such as `http://ai-service:8011`, explicitly set
`GUARDWORK_AI_ALLOW_INSECURE_HTTP=true`. This opt-in applies to both AI clients
and must remain false for public services. It does not disable HTTPS certificate
verification. No DNS/public-network classification is inferred from a hostname.

The backend calls the following routes and receives their HTTP responses directly:

| Operation | Route appended to the base URL | Authentication |
|---|---|---|
| Readiness | `GET /health` | No shared key sent |
| Legal chat | `POST /chat` | `X-GuardWork-AI-Key` |
| JD analysis | `POST /analyze` | `X-GuardWork-AI-Key` |

The AI service must implement GuardWork's existing request/response schemas,
including matching profile, mode and corpus identity. An arbitrary Gemini/OpenAI
provider URL or a service returning a different JSON shape cannot replace this
adapter directly. Provider selection stays behind the adapter. No callback,
webhook, new database table or browser access to the AI service is required.

For Render, import the same settings into the backend service's Environment page;
an ignored local `.env` file is not deployed by Git. Store the shared secret there,
and keep provider and Neo4j credentials on the AI service. The backend caller needs
only its adapter URL/key and matching analysis identity. A changed ngrok hostname
requires updating the URL and redeploying. The local AI process and tunnel must
remain running while Render calls them.

After startup, check `GET /api/ai/health` through backend Swagger. READY verifies
reachability and identity, not a model call or provider availability. Application
authorization and response validation remain unchanged.

## Check AI readiness through backend Swagger

In `/swagger-ui/index.html`, expand **AI service → GET /api/ai/health** and use
**Try it out**. This GET endpoint is public; no login, role or access token is
required. Other Staff and Candidate endpoints retain their existing access rules.

The endpoint sends only a GET to the adapter's `/health`, with a two-second HTTP
timeout, and returns the existing envelope with `Cache-Control: no-store`:

```json
{
  "status": 200,
  "message": "Success",
  "data": {
    "status": "READY",
    "mode": "crawler",
    "profile": "jd-local-v1",
    "legalSnapshot": "your-imported-corpus-id"
  }
}
```

The identity fields reflect configured backend values. HTTP 503 retains this data
shape and uses message `50322 AI_SERVICE_NOT_READY`. `data.status` explains the
failure: `DISABLED` (backend scanning disabled; no probe), `UNAVAILABLE` (connection,
timeout, non-200 or invalid response), or `CONFIGURATION_MISMATCH` (adapter mode,
profile or corpus differs). Start the adapter with `bash ai/run-local.sh adapter`
and ensure both processes load matching settings before retrying.

A matching stub is `READY` with `mode=stub`. Readiness does not make a paid model
call or verify current provider availability, corpus freshness or legal accuracy.
Use the real smoke workflow above for model verification.

## Local verification — 2026-11-14

Real Playwright MCP checks passed through the public frontend proxy with Gemini,
the imported Neo4j corpus and a synthetic private draft. A custom question without
an article number returned ANSWERED and an exact grounded Article 17 quotation.
The JD button produced QUEUED → RUNNING → COMPLETED, two findings and grounded
Article 17 quotations for both; the final run took about four seconds. Earlier
workflow checks also covered report reuse, reload persistence, snapshot highlights,
and explicit retry after a busy response. Source applicability remains UNVERIFIED.
No job was submitted or published.

Checks: full backend suite (551 tests), focused chat/scan suites after the local
configuration change (14 tests), frontend services (126 tests), frontend async UI
regressions (3 tests), and Python adapter/retrieval regressions (16 tests including
two read-only tests against the real Neo4j corpus). Backend packaging, frontend build,
TypeScript, focused lint and diff checks passed. Provider results are fixture-level
verification, not a comprehensive legal-answer quality evaluation or load test.
