-- The caller runs this only after the same transaction has validated the full manifest.
INSERT INTO users (username, email, first_name, last_name, password, role, status, email_verified,
    created_at, updated_at)
SELECT username, email, split_part(full_name, ' ', 1), substr(full_name, strpos(full_name, ' ') + 1),
       '$2a$10$.Sw9NzCJH98UmXsd3ep4punGVyL7FwuBWXWykQDXbDi7wTSj3SK/S', 'USER', 'ACTIVE', true,
       (value->>'referenceTime')::timestamptz, (value->>'referenceTime')::timestamptz
FROM bulk_candidates CROSS JOIN bulk_input
WHERE (SELECT candidate_count FROM bulk_existing) = 0;

INSERT INTO candidate_profiles (id, user_id, skills, is_public, created_at, updated_at)
SELECT f.candidate_id, u.id, f.skills, false,
       (value->>'referenceTime')::timestamptz, (value->>'referenceTime')::timestamptz
FROM bulk_candidates f JOIN users u USING (username) CROSS JOIN bulk_input
WHERE (SELECT candidate_count FROM bulk_existing) = 0;

INSERT INTO candidate_cvs (id, candidate_id, file_name, file_size, content_type, public_id,
    is_default, created_at, updated_at)
SELECT cv_id, candidate_id, file_name, file_size, 'application/pdf', storage_key, true,
       (value->>'referenceTime')::timestamptz, (value->>'referenceTime')::timestamptz
FROM bulk_candidates CROSS JOIN bulk_input
WHERE (SELECT candidate_count FROM bulk_existing) = 0;

CREATE TEMP TABLE bulk_new ON COMMIT DROP AS
SELECT f.*, b.candidate_id, b.cv_id, b.storage_key, b.file_name, b.file_size, b.full_name, b.email,
       b.phone, u.id AS candidate_user_id, j.title, j.company_name, j.job_location, j.work_mode, j.deadline
FROM bulk_applications f JOIN bulk_candidates b USING (candidate_key) JOIN users u USING (username)
JOIN bulk_open_jobs j ON j.marker = f.marker
WHERE (SELECT candidate_count FROM bulk_existing) = 0;

INSERT INTO applications (id, candidate_id, job_id, company_id, submitted_revision_id,
    status, version, applied_at, updated_at, status_changed_at)
SELECT id, candidate_id, job_id, company_id, revision_id,
       CASE WHEN reviewed THEN 'UNDER_REVIEW' ELSE 'SUBMITTED' END,
       CASE WHEN reviewed THEN 1 ELSE 0 END, applied_at, applied_at, applied_at
FROM bulk_new;

INSERT INTO application_snapshots (application_id, full_name, email, phone_number, job_title,
    company_name, job_location, work_mode, job_deadline, source_cv_id, cv_storage_key,
    cv_storage_mode, cv_file_name, cv_content_type, cv_file_size, captured_at)
SELECT id, full_name, email, phone, title, company_name, job_location, work_mode, deadline,
       cv_id, storage_key, 'SHARED', file_name, 'application/pdf', file_size, applied_at
FROM bulk_new;

INSERT INTO candidate_cv_access_grants (id, application_id, epoch, cv_id, candidate_id, company_id,
    storage_key, resource_type, file_name, content_type, file_size, granted_at)
SELECT gen_random_uuid(), id, 1, cv_id, candidate_id, company_id, storage_key, 'image',
       file_name, 'application/pdf', file_size, applied_at FROM bulk_new;

-- An explicit insert order keeps SUBMITTED first even when timestamps tie.
INSERT INTO application_status_history (application_id, from_status, to_status, actor_user_id, occurred_at)
SELECT id, NULL, 'SUBMITTED', candidate_user_id, applied_at FROM bulk_new;
INSERT INTO application_status_history (application_id, from_status, to_status, actor_user_id, occurred_at)
SELECT id, 'SUBMITTED', 'UNDER_REVIEW', owner_id, applied_at FROM bulk_new WHERE reviewed;
