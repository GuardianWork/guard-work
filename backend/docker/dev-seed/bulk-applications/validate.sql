CREATE TEMP TABLE bulk_candidates ON COMMIT DROP AS
SELECT c->>'candidateKey' AS candidate_key, (c->>'candidateId')::uuid AS candidate_id,
       c->>'username' AS username, c->>'email' AS email, c->>'fullName' AS full_name,
       c->>'phone' AS phone, c->'skills' AS skills, (c->'cv'->>'id')::uuid AS cv_id,
       c->'cv'->>'fileName' AS file_name, (c->'cv'->>'size')::bigint AS file_size,
       c->'cv'->>'storageKey' AS storage_key
FROM bulk_input, jsonb_array_elements(value->'candidates') c;
ALTER TABLE bulk_candidates ADD PRIMARY KEY (candidate_key);
ALTER TABLE bulk_candidates ADD UNIQUE (candidate_id), ADD UNIQUE (cv_id),
    ADD UNIQUE (username), ADD UNIQUE (email), ADD UNIQUE (storage_key);

CREATE TEMP TABLE bulk_applications ON COMMIT DROP AS
SELECT (a->>'id')::uuid AS id, a->>'candidateKey' AS candidate_key, a->>'marker' AS marker,
       (a->>'jobId')::bigint AS job_id, (a->>'companyId')::bigint AS company_id,
       (a->>'revisionId')::bigint AS revision_id, (a->>'ownerId')::bigint AS owner_id,
       (a->>'reviewed')::boolean AS reviewed,
       (bulk_input.value->>'referenceTime')::timestamptz AS applied_at
FROM bulk_input, jsonb_array_elements(value->'applications') a;
ALTER TABLE bulk_applications ADD PRIMARY KEY (id);
ALTER TABLE bulk_applications ADD UNIQUE (candidate_key, job_id);
ALTER TABLE bulk_applications ADD FOREIGN KEY (candidate_key) REFERENCES bulk_candidates;

CREATE TEMP TABLE bulk_existing ON COMMIT DROP AS
SELECT count(p.id) AS candidate_count FROM bulk_candidates f
LEFT JOIN candidate_profiles p ON p.id = f.candidate_id;

DO $$
DECLARE
    conflict text;
    existing_count bigint;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM companies WHERE tax_code = 'GW-DEMO-LOCAL-001')
       OR (SELECT count(*) FROM bulk_candidates) <> (SELECT (value->>'candidateCount')::integer FROM bulk_input)
       OR (SELECT count(*) FROM bulk_applications) <> (SELECT (value->>'applicationCount')::integer FROM bulk_input) THEN
        RAISE EXCEPTION 'GW-125 requires a seeded development database and a complete manifest.';
    END IF;

    SELECT candidate_count INTO existing_count FROM bulk_existing;
    IF existing_count > 0 THEN
        SELECT f.candidate_key INTO conflict FROM bulk_candidates f
        LEFT JOIN candidate_profiles p ON p.id = f.candidate_id
        LEFT JOIN users u ON u.id = p.user_id
        LEFT JOIN candidate_cvs cv ON cv.id = f.cv_id AND cv.candidate_id = p.id AND cv.public_id = f.storage_key
        WHERE u.id IS NULL OR cv.id IS NULL LIMIT 1;
        IF FOUND THEN
            RAISE EXCEPTION 'GW-125 batch is incomplete or has a Candidate/CV identity collision (%).', conflict;
        END IF;
        SELECT f.id INTO conflict FROM bulk_applications f
        JOIN bulk_candidates b ON b.candidate_key = f.candidate_key
        JOIN candidate_profiles p ON p.id = b.candidate_id
        LEFT JOIN applications a ON a.id = f.id AND a.candidate_id = b.candidate_id
            AND a.job_id = f.job_id AND a.company_id = f.company_id
            AND a.submitted_revision_id = f.revision_id AND a.applied_at = f.applied_at
        LEFT JOIN application_snapshots s ON s.application_id = a.id AND s.source_cv_id = b.cv_id
            AND s.cv_storage_key = b.storage_key AND s.cv_storage_mode = 'SHARED'
        WHERE s.application_id IS NULL OR NOT EXISTS (
            SELECT 1 FROM application_status_history h
            WHERE h.application_id = f.id AND h.from_status IS NULL AND h.to_status = 'SUBMITTED'
              AND h.actor_user_id = p.user_id AND h.occurred_at = f.applied_at)
        LIMIT 1;
        IF FOUND THEN
            RAISE EXCEPTION 'GW-125 batch is incomplete or has an Application identity collision (%).', conflict;
        END IF;
        RETURN;
    END IF;

    SELECT b.candidate_key INTO conflict FROM bulk_candidates b
    WHERE EXISTS (SELECT 1 FROM users u WHERE u.username = b.username OR lower(u.email) = b.email)
       OR EXISTS (SELECT 1 FROM candidate_cvs cv WHERE cv.id = b.cv_id OR cv.public_id = b.storage_key)
    LIMIT 1;
    IF FOUND THEN
        RAISE EXCEPTION 'GW-125 account or CV identifier collision (%).', conflict;
    END IF;

    SELECT f.marker INTO conflict FROM bulk_applications f
    LEFT JOIN bulk_open_jobs j ON j.marker = f.marker AND j.job_id = f.job_id
        AND j.revision_id = f.revision_id AND j.company_id = f.company_id AND j.owner_id = f.owner_id
    WHERE j.job_id IS NULL OR EXISTS (SELECT 1 FROM applications a WHERE a.id = f.id)
    LIMIT 1;
    IF FOUND THEN
        RAISE EXCEPTION 'GW-125 Job Posting is no longer eligible or Application identity collided (%).', conflict;
    END IF;
END
$$;
