-- Fixture markers identify the reviewed role/seniority mapping. If a replacement
-- Revision materially changes the JD, it needs a new mapping before it can qualify.
SELECT e.facts->>'developmentFixture' AS marker, j.id AS job_id, j.company_id,
       r.id AS revision_id, owner.user_id AS owner_id, r.content->>'title' AS title,
       c.name AS company_name, r.content->>'location' AS job_location,
       r.content->>'workArrangement' AS work_mode, j.approved_deadline AS deadline
FROM job_audit_events e
JOIN job_postings j ON j.id = e.job_id
JOIN companies c ON c.id = j.company_id
JOIN job_posting_revisions original ON original.id = e.revision_id AND original.job_id = j.id
JOIN job_posting_revisions r ON r.id = j.published_revision_id AND r.job_id = j.id
JOIN LATERAL (
    SELECT m.user_id
    FROM company_memberships m
    JOIN users u ON u.id = m.user_id
    WHERE m.company_id = c.id AND m.user_id = c.owner_user_id AND m.role = 'OWNER'
      AND m.status = 'ACTIVE' AND m.joined_at <= :'at'::timestamptz
      AND u.role = 'USER' AND u.status = 'ACTIVE' AND u.self_service_state = 'ACTIVE' AND u.email_verified
) owner ON true
WHERE e.event_type = 'JOB_CREATED'
  AND (e.facts->>'developmentFixture' LIKE 'CATALOGUE-%' AND c.tax_code LIKE 'GW-DEMO-CATALOGUE-%'
       OR e.facts->>'developmentFixture' LIKE 'GW125-JAVA-BACKEND-%' AND c.tax_code = 'GW-DEMO-LOCAL-001')
  AND e.company_id = c.id AND e.actor_user_id = j.creator_user_id AND c.owner_user_id = j.creator_user_id
  AND j.status = 'PUBLISHED' AND NOT j.staff_suspended
  AND c.verification_status = 'VERIFIED' AND NOT c.is_banned
  AND r.state = 'APPROVED'
  AND r.content->>'title' = original.content->>'title'
  AND r.content->>'description' = original.content->>'description'
  AND j.created_at <= :'at'::timestamptz AND r.decided_at <= :'at'::timestamptz
  AND j.approved_deadline > greatest(:'at'::timestamptz, statement_timestamp())
