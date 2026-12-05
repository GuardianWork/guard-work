#!/bin/sh
set -eu

if [ "${GUARDWORK_DEV_SEED_ENABLED:-true}" != "true" ]; then
    echo 'Local mock data disabled.'
    exit 0
fi

# Wait for every committed migration, including migrations added in the future.
# Never create schema objects or modify Flyway history from this service.
versions=""
expected=0
for migration in /migrations/V*__*.sql; do
    version=${migration##*/V}
    version=${version%%__*}
    versions="${versions}${versions:+,}'${version}'"
    expected=$((expected + 1))
done

echo 'Waiting for backend Flyway migrations. Start the backend with ./mvnw spring-boot:run.'
until [ "$(psql -XAtq -v ON_ERROR_STOP=1 -c "SELECT count(*) FROM flyway_schema_history WHERE success AND version IN ($versions)" 2>/dev/null || true)" = "$expected" ]; do
    sleep 2
done

psql -X -v ON_ERROR_STOP=1 -f /seed/seed.sql
echo 'Local mock data ready. Login: POST http://localhost:8080/api/auth/login'
echo 'Default password for NEW mock accounts: GuardWork123! (existing passwords and data are preserved).'
psql -X -P pager=off -c "
    SELECT u.username, u.email, u.role AS platform_role, m.role AS company_role, u.status
    FROM users u
    LEFT JOIN company_memberships m ON m.user_id = u.id AND m.status = 'ACTIVE'
    LEFT JOIN companies c ON c.id = m.company_id
    WHERE u.username IN ('demo_candidate', 'demo_staff', 'demo_owner', 'demo_company_admin', 'demo_recruiter')
       OR (m.role = 'OWNER' AND c.tax_code LIKE 'GW-DEMO-CATALOGUE-%')
    ORDER BY u.username"

echo 'GW-125 Application fixtures (current status):'
psql -X -P pager=off -c "
    SELECT u.username AS candidate, a.id AS application_id, a.job_id,
           a.submitted_revision_id, a.status, s.source_cv_id
    FROM applications a
    JOIN application_snapshots s ON s.application_id = a.id
    JOIN candidate_profiles p ON p.id = a.candidate_id
    JOIN users u ON u.id = p.user_id
    WHERE a.id IN ('a1250000-0000-4000-8000-000000000101', 'a1250000-0000-4000-8000-000000000102')
    ORDER BY a.id"

echo 'GW-93 mock job revisions (one row per revision; current state is preserved on reruns):'
psql -X -P pager=off -c "SELECT e.facts->>'developmentFixture' AS fixture, j.id AS job_id, j.status, j.version AS job_version, r.id AS revision_id, r.state AS revision_state, r.version AS revision_version, r.content->>'title' AS title FROM job_audit_events e JOIN job_postings j ON j.id=e.job_id JOIN job_posting_revisions r ON r.job_id=j.id WHERE e.event_type='JOB_CREATED' AND e.facts->>'developmentFixture' LIKE 'GW93-%' ORDER BY j.id, r.revision_number"

echo 'Seeded notification inbox (fixed event_ids; manual reads and rows are preserved on reruns):'
psql -X -P pager=off -c "SELECT u.username AS recipient, n.event_type, n.category, n.read_at IS NOT NULL AS is_read, n.job_id, n.application_id, left(n.title, 60) AS title FROM notification_inbox n JOIN users u ON u.id = n.recipient_user_id WHERE n.source_event_id >= 'a04b0000-0000-4000-8000-000000000101'::uuid AND n.source_event_id <= 'a0540000-0000-4000-8000-000000001001'::uuid ORDER BY u.username, n.created_at"

echo 'Recruiter-authored public company profiles (companies.content, GW-123):'
psql -X -P pager=off -c "SELECT count(*) AS companies, count(*) FILTER (WHERE content <> '{}'::jsonb) AS with_public_profile FROM companies"
