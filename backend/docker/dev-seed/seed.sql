-- Public development fixtures. Never run against a shared or production database.
BEGIN;
SELECT pg_advisory_xact_lock(7190261019);

CREATE TEMP TABLE demo_accounts (
    username TEXT, email TEXT, first_name TEXT, last_name TEXT,
    platform_role TEXT, company_role TEXT, phone TEXT, email_verified BOOLEAN
) ON COMMIT DROP;
INSERT INTO demo_accounts VALUES
    ('demo_candidate', 'candidate@demo.guardwork.test', 'An', 'Nguyễn Văn', 'USER', NULL, '+84900000001', true),
    ('demo_staff', 'staff@demo.guardwork.test', 'Bình', 'Trần Thanh', 'STAFF', NULL, '+84900000002', true),
    ('demo_owner', 'owner@demo.guardwork.test', 'Chi', 'Lê Minh', 'USER', 'OWNER', '+84900000003', true),
    ('demo_company_admin', 'company-admin@demo.guardwork.test', 'Dũng', 'Phạm Anh', 'USER', 'ADMIN', '+84900000004', true),
    ('demo_recruiter', 'recruiter@demo.guardwork.test', 'Hà', 'Võ Thu', 'USER', 'RECRUITER', '+84900000005', true),
    ('demo_employer_unverified', 'employer-unverified@demo.guardwork.test', 'An', 'Nguyễn Minh', 'USER', NULL, '+84900000006', false),
    ('demo_owner_luong_bac_may', 'owner-luong-bac-may@demo.guardwork.test', 'Vy', 'Hồ Ngọc', 'USER', NULL, NULL, true),
    ('demo_owner_nhip_lam_van', 'owner-nhip-lam-van@demo.guardwork.test', 'Đạt', 'Võ Minh', 'USER', NULL, NULL, true),
    ('demo_owner_nep_sang_moc', 'owner-nep-sang-moc@demo.guardwork.test', 'Thư', 'Đỗ Mai', 'USER', NULL, NULL, true),
    ('demo_owner_van_kim_hoa', 'owner-van-kim-hoa@demo.guardwork.test', 'Lộc', 'Bùi Gia', 'USER', NULL, NULL, true),
    ('demo_owner_bep_mua_lanh', 'owner-bep-mua-lanh@demo.guardwork.test', 'Tâm', 'Phan Ngọc', 'USER', NULL, NULL, true),
    ('demo_owner_phu_sa_xanh', 'owner-phu-sa-xanh@demo.guardwork.test', 'Hân', 'Trần Mỹ', 'USER', NULL, NULL, true),
    ('demo_owner_dem_ho_phach', 'owner-dem-ho-phach@demo.guardwork.test', 'Nguyên', 'Nguyễn Minh', 'USER', NULL, NULL, true),
    ('demo_owner_tham_da_lam', 'owner-tham-da-lam@demo.guardwork.test', 'Trang', 'Lê Khánh', 'USER', NULL, NULL, true);

-- Rename only the original fixture owners in place so their memberships and jobs retain their user IDs.
UPDATE users u
SET username = d.username
FROM (VALUES
    ('demo_catalogue_luong_bac_may', 'demo_owner_luong_bac_may', 'GW-DEMO-CATALOGUE-LUONG-BAC-MAY'),
    ('demo_catalogue_nhip_lam_van', 'demo_owner_nhip_lam_van', 'GW-DEMO-CATALOGUE-NHIP-LAM-VAN')
) AS legacy(old_username, new_username, tax_code)
JOIN demo_accounts d ON d.username = legacy.new_username
JOIN companies c ON c.tax_code = legacy.tax_code
WHERE u.username = legacy.old_username AND u.email = d.email AND u.role = d.platform_role
    AND c.owner_user_id = u.id
    AND NOT EXISTS (SELECT 1 FROM users existing WHERE existing.username = d.username);

-- Refuse identifier collisions rather than attach fixture privileges to another user.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM users u JOIN demo_accounts d ON u.username = d.username OR u.email = d.email
        WHERE u.username <> d.username OR u.email <> d.email OR u.role <> d.platform_role
    ) THEN
        RAISE EXCEPTION 'Mock account identifier collision; no data was seeded.';
    END IF;
END;
$$;

-- BCrypt cost 10 for the public local-only password GuardWork123!.
INSERT INTO users (username, email, first_name, last_name, password, role, status, email_verified, phone_number)
SELECT username, email, first_name, last_name,
    '$2a$10$.Sw9NzCJH98UmXsd3ep4punGVyL7FwuBWXWykQDXbDi7wTSj3SK/S',
    platform_role, 'ACTIVE', email_verified, phone
FROM demo_accounts
ON CONFLICT (username) DO NOTHING;

INSERT INTO candidate_profiles (user_id, phone_number, skills, experience, education, is_public)
SELECT id, '0900000001', '["Java", "Spring Boot", "PostgreSQL"]'::jsonb,
    '[{"company":"GuardWork Demo","role":"Thực tập sinh phát triển phần mềm","startDate":"2025-01","endDate":null,"description":"Sinh viên thực tập phát triển phần mềm."}]'::jsonb,
    '[{"institution":"Đại học GuardWork","degree":"Cử nhân Công nghệ thông tin","startYear":"2021","endYear":"2025","description":"Sinh viên ngành Công nghệ thông tin."}]'::jsonb,
    false
FROM users WHERE username = 'demo_candidate'
ON CONFLICT (user_id) DO NOTHING;

INSERT INTO companies (name, tax_code, registration_certificate_url, email, verification_status,
    verified_by, verified_at, owner_user_id)
SELECT 'Công ty TNHH GuardWork Demo', 'GW-DEMO-LOCAL-001',
    'https://example.invalid/guardwork-demo-certificate.pdf', 'company@demo.guardwork.test',
    'VERIFIED', (SELECT id FROM users WHERE username = 'demo_staff'), now(), id
FROM users WHERE username = 'demo_owner'
ON CONFLICT (tax_code) DO NOTHING;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM companies c JOIN users u ON u.id = c.owner_user_id
        WHERE c.tax_code = 'GW-DEMO-LOCAL-001' AND u.username = 'demo_owner'
          AND c.email = 'company@demo.guardwork.test'
    ) THEN
        RAISE EXCEPTION 'Mock company identifier collision; no data was seeded.';
    END IF;
END;
$$;

-- Recruiter-authored public profile (GW-123): fill only when unset so manual edits survive reruns.
UPDATE companies
SET content = jsonb_build_object(
    'schemaVersion', 1,
    'industry', 'Công nghệ thông tin',
    'introduction', E'Công ty TNHH GuardWork Demo xây dựng nền tảng kết nối người lao động và doanh nghiệp, với các tin tuyển dụng được kiểm duyệt và hồ sơ phản hồi minh bạch.\n\nChúng tôi ưu tiên môi trường làm việc tôn trọng pháp luật lao động Việt Nam và quyền riêng tư của ứng viên.\n\nĐây là dữ liệu minh họa cho môi trường phát triển, không phải hồ sơ doanh nghiệp thực tế.',
    'workAddress', 'Tòa nhà GuardWork, tầng 9, Quận 3, Thành phố Hồ Chí Minh, Việt Nam',
    'workingHours', 'Thứ 2 - Thứ 6, 08:30 - 17:30',
    'companyScale', jsonb_build_object('employeeRange', '51-200'),
    'expertise', jsonb_build_array('Nền tảng tuyển dụng', 'Pháp luật lao động', 'Xác minh doanh nghiệp')
)
WHERE tax_code = 'GW-DEMO-LOCAL-001' AND content = '{}'::jsonb;

-- Owner and membership are inserted in one transaction for deferred consistency checks.
INSERT INTO company_memberships (company_id, user_id, role, status, joined_at)
SELECT c.id, u.id, d.company_role, 'ACTIVE', now()
FROM demo_accounts d JOIN users u ON u.username = d.username
CROSS JOIN companies c
WHERE d.company_role IS NOT NULL AND c.tax_code = 'GW-DEMO-LOCAL-001'
  AND NOT EXISTS (SELECT 1 FROM company_memberships m WHERE m.user_id = u.id);

INSERT INTO employer_profiles (user_id, applicant, full_name, gender, email_verified_at, email_verified_email,
    company_name, work_address)
SELECT u.id, true, d.last_name || ' ' || d.first_name, 'UNDISCLOSED',
    CASE WHEN d.email_verified THEN now() END,
    CASE WHEN d.email_verified THEN lower(btrim(u.email)) END,
    CASE WHEN d.email_verified THEN 'Công ty TNHH GuardWork Demo' ELSE 'Công ty kiểm thử chưa xác thực' END, 'Thành phố Hồ Chí Minh, Việt Nam'
FROM demo_accounts d JOIN users u ON u.username = d.username
WHERE d.company_role IS NOT NULL OR d.username = 'demo_employer_unverified'
ON CONFLICT (user_id) DO NOTHING;

-- Stable markers live in append-only job creation facts so reruns preserve manual changes.
-- These are synthetic development histories, not evidence of real moderation or delivery.
DO $$
DECLARE
    fixture RECORD;
    company_id_value BIGINT;
    owner_id_value BIGINT;
    staff_id_value BIGINT;
    job_id_value BIGINT;
    revision_id_value BIGINT;
    replacement_id_value BIGINT;
    membership RECORD;
    content_value JSONB;
    deadline_value TIMESTAMPTZ;
    origin_time TIMESTAMPTZ := now() - interval '2 days';
    current_version BIGINT;
    marker_count INTEGER;
    final_event TEXT;
    reason_value TEXT;
BEGIN
    SELECT c.id, c.owner_user_id INTO STRICT company_id_value, owner_id_value
    FROM companies c WHERE c.tax_code = 'GW-DEMO-LOCAL-001';
    SELECT id INTO STRICT staff_id_value FROM users WHERE username = 'demo_staff';

    FOR fixture IN SELECT * FROM (VALUES
        ('GW93-HIDE-READY', 'PUBLISHED', false, 'Bảo vệ tòa nhà — sẵn sàng kiểm tra ẩn tin'),
        ('GW93-PUBLISHED-EDIT', 'PUBLISHED', true, 'Bảo vệ trung tâm thương mại — có bản sửa chờ duyệt'),
        ('GW93-SUSPENDED', 'SUSPENDED', false, 'Bảo vệ kho hàng — tin đã bị ẩn'),
        ('GW93-SUSPENDED-EDIT', 'SUSPENDED', true, 'Bảo vệ ca đêm — đã ẩn và có bản sửa chờ duyệt'),
        ('GW93-PAUSED', 'PAUSED', false, 'Bảo vệ trường học — tạm dừng tuyển dụng'),
        ('GW93-CLOSED', 'CLOSED', false, 'Bảo vệ văn phòng — đã đóng tuyển dụng'),
        ('GW93-EXPIRED', 'EXPIRED', false, 'Bảo vệ sự kiện — đã hết hạn'),
        ('GW93-DRAFT', 'DRAFT', false, 'Bảo vệ khách sạn — bản nháp'),
        ('GW93-PENDING', 'PENDING_REVIEW', false, 'Bảo vệ khu dân cư — chờ duyệt lần đầu')
    ) AS scenarios(fixture_key, target_status, pending_edit, title)
    LOOP
        SELECT count(*), min(e.job_id) INTO marker_count, job_id_value
        FROM job_audit_events e WHERE e.event_type = 'JOB_CREATED'
          AND e.facts ->> 'developmentFixture' = fixture.fixture_key;
        IF marker_count > 1 OR (marker_count = 1 AND NOT EXISTS (
            SELECT 1 FROM job_postings j WHERE j.id = job_id_value
              AND j.company_id = company_id_value AND j.creator_user_id = owner_id_value
        )) THEN
            RAISE EXCEPTION 'Mock job identifier collision; no data was seeded.';
        END IF;
        IF marker_count = 1 THEN CONTINUE; END IF;

        -- Never reset an existing ban, verification decision or account/membership change.
        IF NOT EXISTS (SELECT 1 FROM companies c WHERE c.id = company_id_value
              AND c.verification_status = 'VERIFIED' AND NOT c.is_banned)
          OR NOT EXISTS (SELECT 1 FROM users u WHERE u.id = owner_id_value
              AND u.status = 'ACTIVE' AND u.email_verified)
          OR NOT EXISTS (SELECT 1 FROM users u WHERE u.id = staff_id_value
              AND u.status = 'ACTIVE' AND u.role = 'STAFF')
          OR NOT EXISTS (SELECT 1 FROM company_memberships m WHERE m.company_id = company_id_value
              AND m.user_id = owner_id_value AND m.role = 'OWNER' AND m.status = 'ACTIVE') THEN
            RAISE EXCEPTION 'New mock jobs require eligible demo Owner, Staff and verified Company; existing state was preserved.';
        END IF;

        deadline_value := CASE WHEN fixture.target_status = 'EXPIRED'
            THEN now() - interval '1 day' ELSE now() + interval '30 days' END;
        content_value := jsonb_build_object(
            'title', fixture.title,
            'description', E'Mô tả công việc\nKiểm soát người ra vào, tuần tra và ghi nhận sự việc tại địa điểm làm việc.\n\nYêu cầu\nCó tinh thần trách nhiệm, giao tiếp lịch sự và sẵn sàng làm việc theo ca.\n\nQuyền lợi\nĐược hướng dẫn nghiệp vụ, cấp đồng phục và làm việc trong môi trường chuyên nghiệp.\n\nDữ liệu minh họa GuardWork, không phải tin tuyển dụng thực tế.',
            'employmentType', 'FULL_TIME', 'workArrangement', 'ONSITE',
            'location', 'Thành phố Hồ Chí Minh, Việt Nam',
            'deadline', to_char(deadline_value AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
            'headcount', 3,
            'compensation', jsonb_build_object('disclosed', true, 'minimum', 8000000,
                'maximum', 12000000, 'currency', 'VND', 'payPeriod', 'MONTH')
        );
        IF fixture.target_status = 'DRAFT' THEN
            content_value := jsonb_build_object('title', fixture.title, 'description', 'Bản nháp chưa hoàn thiện để thử luồng Company.');
        END IF;
        INSERT INTO job_postings(company_id, creator_user_id, status, owner_responsible, created_at, updated_at)
        VALUES (company_id_value, owner_id_value, 'DRAFT', true, origin_time, origin_time)
        RETURNING id INTO job_id_value;
        INSERT INTO job_posting_revisions(job_id, revision_number, content, state, creator_user_id, created_at)
        VALUES (job_id_value, 1, content_value, 'DRAFT', owner_id_value, origin_time)
        RETURNING id INTO revision_id_value;
        INSERT INTO job_audit_events(company_id, job_id, revision_id, actor_user_id, event_type, created_at, facts)
        VALUES (company_id_value, job_id_value, revision_id_value, owner_id_value, 'JOB_CREATED', origin_time,
            jsonb_build_object('ownerResponsible', true, 'developmentFixture', fixture.fixture_key));
        current_version := 0;

        IF fixture.target_status <> 'DRAFT' THEN
            UPDATE job_posting_revisions SET state = 'PENDING_REVIEW', submitter_user_id = owner_id_value,
                submitted_at = origin_time + interval '1 hour', version = 1 WHERE id = revision_id_value;
            current_version := 1;
            UPDATE job_postings SET version = current_version, updated_at = origin_time + interval '1 hour' WHERE id = job_id_value;
            INSERT INTO job_audit_events(company_id, job_id, revision_id, actor_user_id, event_type, created_at, facts)
            VALUES (company_id_value, job_id_value, revision_id_value, owner_id_value, 'JOB_REVISION_SUBMITTED',
                origin_time + interval '1 hour', jsonb_build_object('jobVersion', current_version, 'revisionVersion', 1));
        END IF;

        IF fixture.target_status NOT IN ('DRAFT', 'PENDING_REVIEW') THEN
            UPDATE job_posting_revisions SET state = 'APPROVED', reviewer_user_id = staff_id_value,
                decided_at = origin_time + interval '2 hours', version = 2 WHERE id = revision_id_value;
            current_version := 2;
            UPDATE job_postings SET status = 'PUBLISHED', published_revision_id = revision_id_value,
                approved_deadline = deadline_value, version = current_version, updated_at = origin_time + interval '2 hours'
            WHERE id = job_id_value;
            INSERT INTO job_audit_events(company_id, job_id, revision_id, actor_user_id, event_type, created_at, facts)
            VALUES (company_id_value, job_id_value, revision_id_value, staff_id_value, 'JOB_REVISION_APPROVED',
                origin_time + interval '2 hours', jsonb_build_object('jobVersion', current_version, 'revisionVersion', 2));
            INSERT INTO audit_logs(admin_id, action, target_type, target_id, new_payload, ip_address, user_agent, created_at)
            VALUES (staff_id_value, 'JOB_REVISION_APPROVED', 'JOB_REVISION', revision_id_value::text,
                '{"outcome":"APPROVED"}', '127.0.0.1', 'GuardWork local development seed', origin_time + interval '2 hours');
        END IF;

        IF fixture.pending_edit THEN
            INSERT INTO job_posting_revisions(job_id, revision_number, source_revision_id, content, state, creator_user_id, created_at)
            VALUES (job_id_value, 2, revision_id_value,
                content_value || jsonb_build_object('description', content_value ->> 'description' || E'\n\nBản chỉnh sửa đang chờ duyệt: bổ sung lịch làm việc linh hoạt.'),
                'DRAFT', owner_id_value, origin_time + interval '3 hours') RETURNING id INTO replacement_id_value;
            current_version := current_version + 1;
            INSERT INTO job_audit_events(company_id, job_id, revision_id, actor_user_id, event_type, created_at, facts)
            VALUES (company_id_value, job_id_value, replacement_id_value, owner_id_value, 'JOB_DRAFT_DERIVED',
                origin_time + interval '3 hours', jsonb_build_object('sourceRevisionId', revision_id_value, 'jobVersion', current_version));
            UPDATE job_posting_revisions SET state = 'PENDING_REVIEW', submitter_user_id = owner_id_value,
                submitted_at = origin_time + interval '4 hours', version = 1 WHERE id = replacement_id_value;
            current_version := current_version + 1;
            UPDATE job_postings SET version = current_version, updated_at = origin_time + interval '4 hours' WHERE id = job_id_value;
            INSERT INTO job_audit_events(company_id, job_id, revision_id, actor_user_id, event_type, created_at, facts)
            VALUES (company_id_value, job_id_value, replacement_id_value, owner_id_value, 'JOB_REVISION_SUBMITTED',
                origin_time + interval '4 hours', jsonb_build_object('jobVersion', current_version, 'revisionVersion', 1));
        END IF;

        IF fixture.target_status IN ('SUSPENDED', 'PAUSED', 'CLOSED', 'EXPIRED') THEN
            current_version := current_version + 1;
            reason_value := CASE WHEN fixture.target_status = 'SUSPENDED'
                THEN 'Dữ liệu minh họa: nội dung chưa đáp ứng quy định đăng tin.' ELSE NULL END;
            final_event := 'JOB_' || fixture.target_status;
            UPDATE job_postings SET status = fixture.target_status, version = current_version,
                updated_at = CASE WHEN fixture.target_status = 'EXPIRED' THEN deadline_value ELSE origin_time + interval '5 hours' END,
                closed_at = CASE WHEN fixture.target_status = 'CLOSED' THEN origin_time + interval '5 hours' END,
                expired_at = CASE WHEN fixture.target_status = 'EXPIRED' THEN deadline_value END
            WHERE id = job_id_value;
            INSERT INTO job_audit_events(company_id, job_id, revision_id, actor_user_id, event_type, created_at, facts)
            VALUES (company_id_value, job_id_value, revision_id_value,
                CASE WHEN fixture.target_status = 'EXPIRED' THEN NULL
                     WHEN fixture.target_status = 'SUSPENDED' THEN staff_id_value ELSE owner_id_value END,
                final_event, CASE WHEN fixture.target_status = 'EXPIRED' THEN deadline_value ELSE origin_time + interval '5 hours' END,
                jsonb_strip_nulls(jsonb_build_object('previousStatus', 'PUBLISHED', 'status', fixture.target_status,
                    'reason', reason_value, 'jobVersion', current_version)));
            IF fixture.target_status = 'SUSPENDED' THEN
                INSERT INTO audit_logs(admin_id, action, target_type, target_id, old_payload, new_payload, reason, ip_address, user_agent, created_at)
                VALUES (staff_id_value, final_event, 'JOB', job_id_value::text, '{"status":"PUBLISHED"}',
                    '{"status":"SUSPENDED"}', reason_value, '127.0.0.1', 'GuardWork local development seed', origin_time + interval '5 hours');
            END IF;
        END IF;

        -- Grant only an existing current Recruiter period; removed memberships stay removed.
        SELECT m.* INTO membership FROM company_memberships m JOIN users u ON u.id = m.user_id
        WHERE m.company_id = company_id_value AND m.role = 'RECRUITER' AND m.status = 'ACTIVE'
          AND u.username = 'demo_recruiter' AND u.status = 'ACTIVE' AND u.email_verified;
        IF FOUND THEN
            INSERT INTO job_assignments(job_id, company_id, membership_id, membership_joined_at, assigned_by_user_id, assigned_at)
            VALUES (job_id_value, company_id_value, membership.id, membership.joined_at, owner_id_value, now());
            current_version := current_version + 1;
            UPDATE job_postings SET version = current_version, updated_at = now() WHERE id = job_id_value;
            INSERT INTO job_audit_events(company_id, job_id, membership_id, actor_user_id, event_type, created_at, facts)
            VALUES (company_id_value, job_id_value, membership.id, owner_id_value, 'JOB_ASSIGNED', now(),
                jsonb_build_object('jobVersion', current_version));
        END IF;
    END LOOP;
END;
$$;

-- Seed demo CV library metadata for the candidate portal screens.
INSERT INTO candidate_cvs (id, candidate_id, file_name, file_size, content_type, public_id, is_default, created_at, updated_at)
SELECT gen_random_uuid(), cp.id, 'Nguyen_Van_An_CV.pdf', 204800, 'application/pdf',
    'candidates/' || cp.id || '/cvs/demo-default', true, now(), now()
FROM candidate_profiles cp JOIN users u ON u.id = cp.user_id
WHERE u.username = 'demo_candidate'
ON CONFLICT (public_id) DO NOTHING;

INSERT INTO candidate_cvs (id, candidate_id, file_name, file_size, content_type, public_id, is_default, created_at, updated_at)
SELECT gen_random_uuid(), cp.id, 'GuardianWork_Portfolio.docx', 128000,
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'candidates/' || cp.id || '/cvs/demo-portfolio', false, now(), now()
FROM candidate_profiles cp JOIN users u ON u.id = cp.user_id
WHERE u.username = 'demo_candidate'
ON CONFLICT (public_id) DO NOTHING;


-- Integrated optional companion seed for job-search filter verification.
DO $$
DECLARE
    company_id_value BIGINT;
    owner_id_value BIGINT;
    staff_id_value BIGINT;
    fixture_count INTEGER;
    job_id_value BIGINT;
    revision_id_value BIGINT;
    deadline_value TIMESTAMPTZ;
    content_value JSONB;
BEGIN
    SELECT c.id, c.owner_user_id INTO STRICT company_id_value, owner_id_value
    FROM companies c WHERE c.tax_code = 'GW-DEMO-LOCAL-001';
    SELECT id INTO STRICT staff_id_value FROM users WHERE username = 'demo_staff';

    IF NOT EXISTS (SELECT 1 FROM users WHERE id = owner_id_value AND status = 'ACTIVE' AND email_verified) THEN
        RAISE EXCEPTION 'Demo owner is not eligible for seeding search fixtures.';
    END IF;

    -- Fixture 1: remote Java backend role.
    SELECT count(*) INTO fixture_count
    FROM job_audit_events WHERE facts ->> 'developmentFixture' = 'SEARCH-FILTER-REMOTE-JAVA';
    IF fixture_count = 0 THEN
        deadline_value := now() + interval '45 days';
        content_value := jsonb_build_object(
            'title', 'Lap trinh vien Java backend',
            'description', E'Phat trien API Spring Boot, thiet ke PostgreSQL va tu dong hoa kiem thu.\n\nPhu hop ung vien co kinh nghiem Java, Spring Boot, PostgreSQL va giao tiep tieng Anh.',
            'employmentType', 'FULL_TIME', 'workArrangement', 'REMOTE',
            'location', 'Ha Noi, Viet Nam',
            'deadline', to_char(deadline_value AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
            'headcount', 2,
            'compensation', jsonb_build_object('disclosed', true, 'minimum', 15000000,
                'maximum', 25000000, 'currency', 'VND', 'payPeriod', 'MONTH')
        );
        INSERT INTO job_postings(company_id, creator_user_id, status, owner_responsible, created_at, updated_at)
        VALUES (company_id_value, owner_id_value, 'DRAFT', true, now(), now()) RETURNING id INTO job_id_value;
        INSERT INTO job_posting_revisions(job_id, revision_number, content, state, creator_user_id,
            submitter_user_id, submitted_at, reviewer_user_id, decided_at, version, created_at)
        VALUES (job_id_value, 1, content_value, 'APPROVED', owner_id_value, owner_id_value,
            now() - interval '1 hour', staff_id_value, now(), 2, now())
        RETURNING id INTO revision_id_value;
        UPDATE job_postings SET status = 'PUBLISHED', published_revision_id = revision_id_value,
            approved_deadline = deadline_value, version = 2, updated_at = now() WHERE id = job_id_value;
        INSERT INTO job_audit_events(company_id, job_id, revision_id, actor_user_id, event_type, created_at, facts)
        VALUES (company_id_value, job_id_value, revision_id_value, owner_id_value, 'JOB_CREATED', now(),
            jsonb_build_object('ownerResponsible', true, 'developmentFixture', 'SEARCH-FILTER-REMOTE-JAVA'));
    END IF;

    -- Fixture 2: hybrid part-time customer support role.
    SELECT count(*) INTO fixture_count
    FROM job_audit_events WHERE facts ->> 'developmentFixture' = 'SEARCH-FILTER-HYBRID-SUPPORT';
    IF fixture_count = 0 THEN
        deadline_value := now() + interval '10 days';
        content_value := jsonb_build_object(
            'title', 'Chuyen vien ho tro khach hang',
            'description', E'Ho tro khach hang qua chat va dien thoai, ghi nhan yeu cau va phoi hop xu ly.',
            'employmentType', 'PART_TIME', 'workArrangement', 'HYBRID',
            'location', 'Da Nang, Viet Nam',
            'deadline', to_char(deadline_value AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
            'headcount', 1,
            'compensation', jsonb_build_object('disclosed', true, 'minimum', 5000000,
                'maximum', 8000000, 'currency', 'VND', 'payPeriod', 'MONTH')
        );
        INSERT INTO job_postings(company_id, creator_user_id, status, owner_responsible, created_at, updated_at)
        VALUES (company_id_value, owner_id_value, 'DRAFT', true, now(), now()) RETURNING id INTO job_id_value;
        INSERT INTO job_posting_revisions(job_id, revision_number, content, state, creator_user_id,
            submitter_user_id, submitted_at, reviewer_user_id, decided_at, version, created_at)
        VALUES (job_id_value, 1, content_value, 'APPROVED', owner_id_value, owner_id_value,
            now() - interval '1 hour', staff_id_value, now(), 2, now())
        RETURNING id INTO revision_id_value;
        UPDATE job_postings SET status = 'PUBLISHED', published_revision_id = revision_id_value,
            approved_deadline = deadline_value, version = 2, updated_at = now() WHERE id = job_id_value;
        INSERT INTO job_audit_events(company_id, job_id, revision_id, actor_user_id, event_type, created_at, facts)
        VALUES (company_id_value, job_id_value, revision_id_value, owner_id_value, 'JOB_CREATED', now(),
            jsonb_build_object('ownerResponsible', true, 'developmentFixture', 'SEARCH-FILTER-HYBRID-SUPPORT'));
    END IF;

    -- Fixture 3: internship marketing role.
    SELECT count(*) INTO fixture_count
    FROM job_audit_events WHERE facts ->> 'developmentFixture' = 'SEARCH-FILTER-INTERNSHIP-MARKETING';
    IF fixture_count = 0 THEN
        deadline_value := now() + interval '60 days';
        content_value := jsonb_build_object(
            'title', 'Thuc tap sinh Marketing',
            'description', E'Ho tro quan ly fanpage, viet bai va phan tich hieu qua chien dich quang cao.',
            'employmentType', 'INTERNSHIP', 'workArrangement', 'ONSITE',
            'location', 'Thanh pho Ho Chi Minh, Viet Nam',
            'deadline', to_char(deadline_value AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
            'headcount', 5,
            'compensation', jsonb_build_object('disclosed', true, 'minimum', 2000000,
                'maximum', 4000000, 'currency', 'VND', 'payPeriod', 'MONTH')
        );
        INSERT INTO job_postings(company_id, creator_user_id, status, owner_responsible, created_at, updated_at)
        VALUES (company_id_value, owner_id_value, 'DRAFT', true, now(), now()) RETURNING id INTO job_id_value;
        INSERT INTO job_posting_revisions(job_id, revision_number, content, state, creator_user_id,
            submitter_user_id, submitted_at, reviewer_user_id, decided_at, version, created_at)
        VALUES (job_id_value, 1, content_value, 'APPROVED', owner_id_value, owner_id_value,
            now() - interval '1 hour', staff_id_value, now(), 2, now())
        RETURNING id INTO revision_id_value;
        UPDATE job_postings SET status = 'PUBLISHED', published_revision_id = revision_id_value,
            approved_deadline = deadline_value, version = 2, updated_at = now() WHERE id = job_id_value;
        INSERT INTO job_audit_events(company_id, job_id, revision_id, actor_user_id, event_type, created_at, facts)
        VALUES (company_id_value, job_id_value, revision_id_value, owner_id_value, 'JOB_CREATED', now(),
            jsonb_build_object('ownerResponsible', true, 'developmentFixture', 'SEARCH-FILTER-INTERNSHIP-MARKETING'));
    END IF;
END;
$$;

-- Bulk published job postings for search/filter and browsing verification.
DO $$
DECLARE
    company_id_value BIGINT;
    owner_id_value BIGINT;
    staff_id_value BIGINT;
    fixture_count INTEGER;
    job_id_value BIGINT;
    revision_id_value BIGINT;
    deadline_value TIMESTAMPTZ;
    content_value JSONB;
    roles TEXT[] := ARRAY[
        'Kỹ sư phần mềm Backend', 'Lập trình viên Frontend React', 'Kỹ sư dữ liệu',
        'Kỹ sư DevOps', 'Chuyên viên kiểm thử phần mềm QA', 'Thiết kế UI/UX',
        'Chuyên viên marketing số', 'Chuyên viên nội dung', 'Quản trị nhân sự',
        'Chuyên viên kế toán tổng hợp', 'Chuyên viên tài chính doanh nghiệp', 'Nhân viên bán hàng',
        'Chuyên viên chăm sóc khách hàng', 'Nhân viên kho vận', 'Điều phối logistics',
        'Kỹ sư điện công nghiệp', 'Nhân viên sản xuất', 'Giám sát sản xuất',
        'Đầu bếp', 'Nhân viên phục vụ nhà hàng', 'Giáo viên tiểu học',
        'Giáo viên tiếng Anh', 'Nhân viên y tá', 'Bác sĩ đa khoa', 'Dược sĩ',
        'Kỹ sư xây dựng', 'Kiến trúc sư', 'Nhân viên an ninh',
        'Chuyên viên mua hàng', 'Nhân viên hành chính văn phòng'
    ];
    industries TEXT[] := ARRAY[
        'Công nghệ thông tin', 'Công nghệ thông tin', 'Dữ liệu và phân tích',
        'Công nghệ thông tin', 'Công nghệ thông tin', 'Thiết kế và truyền thông',
        'Marketing', 'Truyền thông', 'Nhân sự',
        'Tài chính - Kế toán', 'Tài chính', 'Bán lẻ',
        'Dịch vụ khách hàng', 'Logistics', 'Logistics',
        'Sản xuất công nghiệp', 'Sản xuất', 'Sản xuất',
        'Dịch vụ ăn uống', 'Dịch vụ ăn uống', 'Giáo dục',
        'Giáo dục', 'Y tế', 'Y tế', 'Y tế',
        'Xây dựng', 'Thiết kế và xây dựng', 'An ninh',
        'Chuỗi cung ứng', 'Hành chính'
    ];
    locations TEXT[] := ARRAY[
        'Hà Nội, Việt Nam', 'Thành phố Hồ Chí Minh, Việt Nam', 'Đà Nẵng, Việt Nam',
        'Hải Phòng, Việt Nam', 'Cần Thơ, Việt Nam', 'Huế, Việt Nam',
        'Nha Trang, Việt Nam', 'Biên Hòa, Việt Nam', 'Bình Dương, Việt Nam',
        'Vũng Tàu, Việt Nam'
    ];
    employment_types TEXT[] := ARRAY['FULL_TIME', 'PART_TIME', 'CONTRACT', 'INTERNSHIP', 'TEMPORARY'];
    work_arrangements TEXT[] := ARRAY['ONSITE', 'HYBRID', 'REMOTE'];
    levels TEXT[] := ARRAY['Junior', 'Middle', 'Senior', 'Lead'];
    n INTEGER;
    role_index INTEGER;
    location_value TEXT;
    employment_type TEXT;
    work_arrangement TEXT;
    level TEXT;
    title TEXT;
    industry TEXT;
    min_salary BIGINT;
    max_salary BIGINT;
    headcount INTEGER;
    fixture_key TEXT;
BEGIN
    SELECT c.id, c.owner_user_id INTO STRICT company_id_value, owner_id_value
    FROM companies c WHERE c.tax_code = 'GW-DEMO-LOCAL-001';
    SELECT id INTO STRICT staff_id_value FROM users WHERE username = 'demo_staff';

    IF NOT EXISTS (SELECT 1 FROM users WHERE id = owner_id_value AND status = 'ACTIVE' AND email_verified) THEN
        RAISE EXCEPTION 'Demo owner is not eligible for seeding bulk published jobs.';
    END IF;

    -- Add two dedicated GW-125 postings so older databases can import Applications
    -- without reopening or extending deadlines on previously seeded postings.
    FOR n IN 1..102 LOOP
        fixture_key := CASE n
            WHEN 101 THEN 'GW125-JAVA-BACKEND-01'
            WHEN 102 THEN 'GW125-JAVA-BACKEND-02'
            ELSE 'PUBLISHED-JOB-' || lpad(n::text, 3, '0')
        END;
        SELECT count(*) INTO fixture_count
        FROM job_audit_events WHERE facts ->> 'developmentFixture' = fixture_key;
        IF fixture_count > 0 THEN
            CONTINUE;
        END IF;

        IF n <= 100 THEN
            role_index := ((n - 1) % array_length(roles, 1)) + 1;
            level := levels[((n - 1) / 30) + 1];
            title := level || ' ' || roles[role_index];
            deadline_value := now() + ((15 + (n % 75))::text || ' days')::interval;
        ELSE
            role_index := 1;
            level := levels[n - 100];
            title := level || ' ' || roles[role_index] || ' Java';
            deadline_value := now() + interval '30 days';
        END IF;
        industry := industries[role_index];
        location_value := locations[((n * 3 - 2) % array_length(locations, 1)) + 1];
        employment_type := employment_types[((n - 1) % array_length(employment_types, 1)) + 1];
        work_arrangement := work_arrangements[((n * 2 - 1) % array_length(work_arrangements, 1)) + 1];
        headcount := 1 + ((n - 1) % 6);
        min_salary := 5000000 + ((n - 1) % 20) * 1000000;
        max_salary := min_salary + 3000000 + ((n - 1) % 5) * 1000000;

        content_value := jsonb_build_object(
            'title', title,
            'description', 'Mô tả công việc cho vị trí ' || title || E'.\n\nTrách nhiệm chính:\n- Thực hiện nhiệm vụ chuyên môn theo phân công.\n- Phối hợp với các phòng ban liên quan.\n- Theo dõi KPI và báo cáo tiến độ.\n\nYêu cầu:\n- Có kiến thức và kỹ năng phù hợp với vị trí.\n- Giao tiếp tốt, chịu được áp lực công việc.\n\nQuyền lợi:\n- Lương cạnh tranh, thưởng theo hiệu suất.\n- Môi trường làm việc chuyên nghiệp.\n\nDữ liệu minh họa GuardWork, không phải tin tuyển dụng thực tế.',
            'industry', industry,
            'employmentType', employment_type,
            'workArrangement', work_arrangement,
            'location', location_value,
            'deadline', to_char(deadline_value AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
            'headcount', headcount,
            'compensation', jsonb_build_object('disclosed', true, 'minimum', min_salary,
                'maximum', max_salary, 'currency', 'VND', 'payPeriod', 'MONTH')
        );

        INSERT INTO job_postings(company_id, creator_user_id, status, owner_responsible, created_at, updated_at)
        VALUES (company_id_value, owner_id_value, 'DRAFT', true, now(), now()) RETURNING id INTO job_id_value;
        INSERT INTO job_posting_revisions(job_id, revision_number, content, state, creator_user_id,
            submitter_user_id, submitted_at, reviewer_user_id, decided_at, version, created_at)
        VALUES (job_id_value, 1, content_value, 'APPROVED', owner_id_value, owner_id_value,
            CASE WHEN n <= 100 THEN now() - interval '1 hour' ELSE now() END, staff_id_value, now(), 2, now())
        RETURNING id INTO revision_id_value;
        UPDATE job_postings SET status = 'PUBLISHED', published_revision_id = revision_id_value,
            approved_deadline = deadline_value, version = 2, updated_at = now() WHERE id = job_id_value;
        INSERT INTO job_audit_events(company_id, job_id, revision_id, actor_user_id, event_type, created_at, facts)
        VALUES (company_id_value, job_id_value, revision_id_value, owner_id_value, 'JOB_CREATED', now(),
            jsonb_build_object('ownerResponsible', true, 'developmentFixture', fixture_key));
    END LOOP;
END;
$$;

-- Bulk verified companies with opening published jobs for company directory depth.
-- Each company also publishes a recruiter-authored public profile (companies.content, GW-123,
-- schemaVersion 1) with industry/introduction/workAddress/workingHours/companyScale/expertise,
-- filled only when unset so manual edits survive reruns.
-- One industry per company (derived from its name theme) and at most two locations
-- (the home city, plus one secondary city for every fourth company). Role, salary band,
-- employment-type and work-arrangement pools all follow that industry.
-- Reruns top up only missing postings (per-fixture markers) while existing
-- Company/owner/membership state is preserved; collisions fail like the demo accounts.
DO $$
DECLARE
    staff_id_value BIGINT;
    company_index INTEGER;
    company_name_value TEXT;
    company_tax_code_value TEXT;
    owner_username_value TEXT;
    owner_email_value TEXT;
    owner_id_value BIGINT;
    company_id_value BIGINT;
    company_names TEXT[] := ARRAY[
        'Công ty TNHH Thinh Phat Digital', 'Công ty TNHH Saigon Horizon Technologies',
        'Công ty TNHH Viet Data Systems', 'Công ty TNHH Nam Duong Technologies',
        'Công ty TNHH Han River Software', 'Công ty TNHH Mekong Tech Solutions',
        'Công ty TNHH Pine Software', 'Công ty TNHH Delta Solutions',
        'Công ty TNHH Sunrise Technologies', 'Công ty TNHH Pioneer Digital',
        'Công ty TNHH Skyline Software', 'Công ty TNHH Harmony Technologies',
        'Công ty TNHH Lotus Systems', 'Công ty TNHH Bamboo Software',
        'Công ty TNHH Crystal Technologies', 'Công ty TNHH Emerald Data',
        'Công ty TNHH Ruby Software', 'Công ty TNHH Sapphire Technologies',
        'Công ty TNHH Topaz Systems', 'Công ty TNHH Amber Technologies',
        'Công ty TNHH Fox Software', 'Công ty TNHH Falcon Technologies',
        'Công ty TNHH Hawk Software', 'Công ty TNHH Eagle Systems',
        'Công ty TNHH River Software', 'Công ty TNHH Mountain Tech',
        'Công ty TNHH Island Systems', 'Công ty TNHH Desert Data',
        'Công ty TNHH Ocean Software', 'Công ty TNHH City Technologies',
        'Công ty TNHH Urban Systems', 'Công ty TNHH Rural Software',
        'Công ty TNHH Global Data', 'Công ty TNHH International Software',
        'Công ty TNHH National Technologies', 'Công ty TNHH Local Systems',
        'Công ty TNHH Metro Software', 'Công ty TNHH Green Technologies',
        'Công ty TNHH Saigon Commerce', 'Công ty TNHH Viet Commerce',
        'Công ty TNHH Viet Media', 'Công ty TNHH Viet Education',
        'Công ty TNHH Viet Healthcare', 'Công ty TNHH Viet Finance',
        'Công ty TNHH Viet Logistics', 'Công ty TNHH Viet Manufacturing',
        'Công ty TNHH Viet Retail', 'Công ty TNHH Viet Food',
        'Công ty TNHH Viet Culture', 'Công ty TNHH Viet Sport',
        'Công ty TNHH Ho Chi Minh Media', 'Công ty TNHH Hanoi Digital',
        'Công ty TNHH Da Nang Tech', 'Công ty TNHH Hai Phong Software',
        'Công ty TNHH Can Tho Systems', 'Công ty TNHH Hue Technologies',
        'Công ty TNHH Nha Trang Data', 'Công ty TNHH Bien Hoa Software',
        'Công ty TNHH Binh Duong Digital', 'Công ty TNHH Vung Tau Systems',
        'Công ty TNHH Thinh Phat Energy', 'Công ty TNHH Thinh Phat Foods',
        'Công ty TNHH Thinh Phat Education', 'Công ty TNHH Thinh Phat Healthcare',
        'Công ty TNHH Thinh Phat Finance', 'Công ty TNHH Thinh Phat Logistics',
        'Công ty TNHH Thinh Phat Manufacturing', 'Công ty TNHH Thinh Phat Retail',
        'Công ty TNHH Thinh Phat Media', 'Công ty TNHH Thinh Phat Culture',
        'Công ty TNHH Thinh Phat Sport', 'Công ty TNHH Saigon Energy',
        'Công ty TNHH Saigon Foods', 'Công ty TNHH Saigon Education',
        'Công ty TNHH Saigon Healthcare', 'Công ty TNHH Saigon Finance',
        'Công ty TNHH Saigon Logistics', 'Công ty TNHH Saigon Manufacturing',
        'Công ty TNHH Saigon Retail', 'Công ty TNHH Saigon Media',
        'Công ty TNHH Saigon Culture', 'Công ty TNHH Saigon Sport',
        'Công ty TNHH Hanoi Energy', 'Công ty TNHH Hanoi Foods',
        'Công ty TNHH Hanoi Education', 'Công ty TNHH Hanoi Healthcare',
        'Công ty TNHH Hanoi Finance', 'Công ty TNHH Hanoi Logistics',
        'Công ty TNHH Hanoi Manufacturing', 'Công ty TNHH Hanoi Retail',
        'Công ty TNHH Hanoi Media', 'Công ty TNHH Hanoi Culture',
        'Công ty TNHH Hanoi Sport', 'Công ty TNHH Da Nang Energy',
        'Công ty TNHH Da Nang Foods', 'Công ty TNHH Da Nang Education',
        'Công ty TNHH Da Nang Healthcare', 'Công ty TNHH Da Nang Finance',
        'Công ty TNHH Da Nang Logistics', 'Công ty TNHH Da Nang Manufacturing'
    ];
    job_index INTEGER;
    job_offset INTEGER;
    fixture_key TEXT;
    job_id_value BIGINT;
    revision_id_value BIGINT;
    deadline_value TIMESTAMPTZ;
    content_value JSONB;
    theme_value TEXT;
    assigned_industry TEXT;
    home_location TEXT;
    second_location TEXT;
    location_value TEXT;
    employment_type TEXT;
    employment_types TEXT[];
    work_arrangement TEXT;
    work_arrangements TEXT[];
    level TEXT;
    levels TEXT[] := ARRAY['Junior', 'Middle', 'Senior', 'Lead'];
    profile_value JSONB;
    role_pool TEXT[];
    role_value TEXT;
    salary_band INTEGER[];
    min_salary BIGINT;
    max_salary BIGINT;
    headcount INTEGER;
    job_total INTEGER := 6;
BEGIN
    SELECT id INTO STRICT staff_id_value FROM users WHERE username = 'demo_staff';
    IF NOT EXISTS (SELECT 1 FROM users u WHERE u.id = staff_id_value AND u.status = 'ACTIVE' AND u.role = 'STAFF') THEN
        RAISE EXCEPTION 'Demo staff is not eligible for seeding bulk company jobs.';
    END IF;

    FOR company_index IN 1..100 LOOP
        company_name_value := company_names[company_index];
        company_tax_code_value := 'GW-DEMO-BULK-' || lpad(company_index::text, 3, '0');
        owner_username_value := 'demo_bulk_owner_' || lpad(company_index::text, 3, '0');
        owner_email_value := 'bulk-owner-' || lpad(company_index::text, 3, '0') || '@demo.guardwork.test';

        -- Resolve the owner with the same curated collision policy as the demo accounts.
        SELECT id INTO owner_id_value FROM users WHERE username = owner_username_value;
        IF FOUND THEN
            IF EXISTS (SELECT 1 FROM users u WHERE u.id = owner_id_value
                    AND (lower(btrim(u.email)) <> owner_email_value OR u.role <> 'USER'
                         OR NOT u.email_verified OR u.status <> 'ACTIVE')) THEN
                RAISE EXCEPTION 'Mock bulk owner identifier collision for %; no data was seeded.', owner_username_value;
            END IF;
        ELSE
            IF EXISTS (SELECT 1 FROM users u WHERE lower(btrim(u.email)) = owner_email_value) THEN
                RAISE EXCEPTION 'Mock bulk owner identifier collision for %; no data was seeded.', owner_email_value;
            END IF;
            INSERT INTO users (username, email, first_name, last_name, password, role, status, email_verified, phone_number)
            VALUES (owner_username_value, owner_email_value, 'Lan', 'Phạm', '$2a$10$.Sw9NzCJH98UmXsd3ep4punGVyL7FwuBWXWykQDXbDi7wTSj3SK/S', 'USER', 'ACTIVE', true, NULL)
            RETURNING id INTO owner_id_value;
        END IF;

        -- Resolve or create the verified company. An existing company must belong to the
        -- resolved owner and stay verified and unbanned; its state is never reset.
        SELECT id INTO company_id_value FROM companies WHERE tax_code = company_tax_code_value;
        IF FOUND THEN
            IF NOT EXISTS (SELECT 1 FROM companies c WHERE c.id = company_id_value AND c.owner_user_id = owner_id_value) THEN
                RAISE EXCEPTION 'Mock bulk company identifier collision for %; no data was seeded.', company_tax_code_value;
            END IF;
            IF NOT EXISTS (SELECT 1 FROM companies c WHERE c.id = company_id_value
                    AND c.verification_status = 'VERIFIED' AND NOT c.is_banned) THEN
                RAISE EXCEPTION 'Existing bulk company % is not eligible for seeding; existing state was preserved.', company_tax_code_value;
            END IF;
        ELSE
            INSERT INTO companies (name, tax_code, registration_certificate_url, email, verification_status, verified_by, verified_at, owner_user_id)
            VALUES (company_name_value, company_tax_code_value,
                'https://example.invalid/guardwork-bulk-company-' || lpad(company_index::text, 3, '0') || '.pdf',
                owner_email_value, 'VERIFIED', staff_id_value, now(), owner_id_value)
            RETURNING id INTO company_id_value;
        END IF;

        INSERT INTO company_memberships (company_id, user_id, role, status, joined_at)
        SELECT company_id_value, owner_id_value, 'OWNER', 'ACTIVE', now()
        WHERE NOT EXISTS (SELECT 1 FROM company_memberships m
            WHERE m.company_id = company_id_value AND m.user_id = owner_id_value AND m.status = 'ACTIVE');

        -- Anchor one industry to the company from its name theme.
        theme_value := regexp_replace(company_name_value, '^.* ', '');
        assigned_industry := CASE theme_value
            WHEN 'Digital' THEN 'Công nghệ thông tin' WHEN 'Technologies' THEN 'Công nghệ thông tin'
            WHEN 'Software' THEN 'Công nghệ thông tin' WHEN 'Systems' THEN 'Công nghệ thông tin'
            WHEN 'Solutions' THEN 'Công nghệ thông tin' WHEN 'Tech' THEN 'Công nghệ thông tin'
            WHEN 'Data' THEN 'Dữ liệu và phân tích'
            WHEN 'Commerce' THEN 'Bán lẻ' WHEN 'Retail' THEN 'Bán lẻ'
            WHEN 'Media' THEN 'Truyền thông' WHEN 'Culture' THEN 'Truyền thông'
            WHEN 'Education' THEN 'Giáo dục'
            WHEN 'Finance' THEN 'Tài chính - Kế toán'
            WHEN 'Food' THEN 'Dịch vụ ăn uống' WHEN 'Foods' THEN 'Dịch vụ ăn uống'
            WHEN 'Healthcare' THEN 'Y tế'
            WHEN 'Logistics' THEN 'Logistics'
            WHEN 'Manufacturing' THEN 'Sản xuất'
            WHEN 'Sport' THEN 'Thể thao'
            WHEN 'Energy' THEN 'Năng lượng'
            ELSE NULL END;
        IF assigned_industry IS NULL THEN
            RAISE EXCEPTION 'No industry mapping for bulk company theme %; no data was seeded.', theme_value;
        END IF;

        -- Home city from the name; every fourth company also hires in a second city.
        home_location := CASE
            WHEN company_name_value ILIKE '%Saigon%' OR company_name_value ILIKE '%Ho Chi Minh%'
                THEN 'Thành phố Hồ Chí Minh, Việt Nam'
            WHEN company_name_value ILIKE '%Hanoi%' THEN 'Hà Nội, Việt Nam'
            WHEN company_name_value ILIKE '%Da Nang%' OR company_name_value ILIKE '%Han River%' THEN 'Đà Nẵng, Việt Nam'
            WHEN company_name_value ILIKE '%Mekong%' OR company_name_value ILIKE '%Can Tho%' THEN 'Cần Thơ, Việt Nam'
            WHEN company_name_value ILIKE '%Hai Phong%' THEN 'Hải Phòng, Việt Nam'
            WHEN company_name_value ILIKE '%Hue%' THEN 'Huế, Việt Nam'
            WHEN company_name_value ILIKE '%Nha Trang%' THEN 'Nha Trang, Việt Nam'
            WHEN company_name_value ILIKE '%Bien Hoa%' THEN 'Biên Hòa, Việt Nam'
            WHEN company_name_value ILIKE '%Binh Duong%' THEN 'Bình Dương, Việt Nam'
            WHEN company_name_value ILIKE '%Vung Tau%' THEN 'Vũng Tàu, Việt Nam'
            ELSE CASE WHEN company_index % 2 = 0 THEN 'Thành phố Hồ Chí Minh, Việt Nam' ELSE 'Hà Nội, Việt Nam' END
        END;
        second_location := NULL;
        IF company_index % 4 = 0 THEN
            second_location := CASE WHEN home_location LIKE 'Hà Nội%'
                THEN 'Thành phố Hồ Chí Minh, Việt Nam' ELSE 'Hà Nội, Việt Nam' END;
        END IF;

        -- Role, salary band, employment-type and arrangement pools follow the industry.
        role_pool := CASE assigned_industry
            WHEN 'Công nghệ thông tin' THEN ARRAY['Kỹ sư phần mềm Backend', 'Lập trình viên Frontend React', 'Kỹ sư DevOps', 'Chuyên viên kiểm thử phần mềm QA', 'Thiết kế UI/UX', 'Kỹ sư dữ liệu']
            WHEN 'Dữ liệu và phân tích' THEN ARRAY['Kỹ sư dữ liệu', 'Chuyên viên phân tích dữ liệu', 'Kỹ sư phần mềm Backend']
            WHEN 'Bán lẻ' THEN ARRAY['Nhân viên bán hàng', 'Chuyên viên mua hàng', 'Nhân viên hành chính văn phòng']
            WHEN 'Truyền thông' THEN ARRAY['Chuyên viên nội dung', 'Chuyên viên marketing số', 'Thiết kế UI/UX']
            WHEN 'Giáo dục' THEN ARRAY['Giáo viên tiểu học', 'Giáo viên tiếng Anh']
            WHEN 'Tài chính - Kế toán' THEN ARRAY['Chuyên viên kế toán tổng hợp', 'Chuyên viên tài chính doanh nghiệp']
            WHEN 'Dịch vụ ăn uống' THEN ARRAY['Đầu bếp', 'Nhân viên phục vụ nhà hàng']
            WHEN 'Y tế' THEN ARRAY['Nhân viên y tá', 'Bác sĩ đa khoa', 'Dược sĩ']
            WHEN 'Logistics' THEN ARRAY['Nhân viên kho vận', 'Điều phối logistics', 'Chuyên viên mua hàng']
            WHEN 'Sản xuất' THEN ARRAY['Nhân viên sản xuất', 'Giám sát sản xuất', 'Kỹ sư điện công nghiệp']
            WHEN 'Thể thao' THEN ARRAY['Huấn luyện viên thể thao', 'Nhân viên vận hành trung tâm thể thao']
            WHEN 'Năng lượng' THEN ARRAY['Kỹ sư điện công nghiệp', 'Kỹ sư cơ điện', 'Giám sát sản xuất']
        END;
        salary_band := CASE assigned_industry
            WHEN 'Công nghệ thông tin' THEN ARRAY[15000000, 40000000]
            WHEN 'Dữ liệu và phân tích' THEN ARRAY[18000000, 45000000]
            WHEN 'Bán lẻ' THEN ARRAY[6000000, 12000000]
            WHEN 'Truyền thông' THEN ARRAY[9000000, 18000000]
            WHEN 'Giáo dục' THEN ARRAY[8000000, 16000000]
            WHEN 'Tài chính - Kế toán' THEN ARRAY[10000000, 25000000]
            WHEN 'Dịch vụ ăn uống' THEN ARRAY[6000000, 13000000]
            WHEN 'Y tế' THEN ARRAY[12000000, 35000000]
            WHEN 'Logistics' THEN ARRAY[8000000, 17000000]
            WHEN 'Sản xuất' THEN ARRAY[7000000, 15000000]
            WHEN 'Thể thao' THEN ARRAY[7000000, 14000000]
            WHEN 'Năng lượng' THEN ARRAY[11000000, 26000000]
        END;
        employment_types := CASE assigned_industry
            WHEN 'Bán lẻ' THEN ARRAY['FULL_TIME', 'PART_TIME', 'PART_TIME', 'TEMPORARY', 'CONTRACT']
            WHEN 'Dịch vụ ăn uống' THEN ARRAY['PART_TIME', 'FULL_TIME', 'TEMPORARY', 'PART_TIME', 'CONTRACT']
            WHEN 'Thể thao' THEN ARRAY['PART_TIME', 'FULL_TIME', 'CONTRACT', 'PART_TIME', 'TEMPORARY']
            WHEN 'Giáo dục' THEN ARRAY['FULL_TIME', 'PART_TIME', 'CONTRACT', 'FULL_TIME', 'FULL_TIME']
            ELSE ARRAY['FULL_TIME', 'FULL_TIME', 'FULL_TIME', 'PART_TIME', 'CONTRACT']
        END;
        work_arrangements := CASE assigned_industry
            WHEN 'Công nghệ thông tin' THEN ARRAY['REMOTE', 'HYBRID', 'ONSITE', 'HYBRID', 'REMOTE']
            WHEN 'Dữ liệu và phân tích' THEN ARRAY['REMOTE', 'HYBRID', 'ONSITE', 'REMOTE', 'HYBRID']
            ELSE ARRAY['ONSITE', 'ONSITE', 'ONSITE', 'HYBRID', 'ONSITE']
        END;

        -- Recruiter-authored public profile (GW-123, schemaVersion 1): fill only when unset,
        -- so one-time manual edits survive reruns. Industry and location anchors reuse the
        -- same values that drive the postings, so hero meta and dossier stay consistent.
        profile_value := jsonb_build_object(
            'schemaVersion', 1,
            'industry', assigned_industry,
            'introduction',
                company_name_value || E' hoạt động trong lĩnh vực ' || assigned_industry
                || E'. Chúng tôi tập trung vào chất lượng sản phẩm, đội ngũ chuyên nghiệp và môi trường làm việc minh bạch.\n\n'
                || E'Tuyển dụng tại ' || home_location
                || E'. Đây là dữ liệu minh họa cho môi trường phát triển, không phải hồ sơ doanh nghiệp thực tế.',
            'workAddress',
                'Tầng ' || (3 + (company_index % 18))::text || ', Tòa nhà '
                || (ARRAY['An Phát', 'Vạn Xuân', 'Mekong', 'Bình Minh', 'Đại Phát', 'Hòa Bình'])[(company_index - 1) % 6 + 1]
                || ', ' || home_location,
            'workingHours', CASE assigned_industry
                WHEN 'Bán lẻ' THEN 'Thứ 2 - Chủ nhật, 08:00 - 17:00'
                WHEN 'Dịch vụ ăn uống' THEN 'Thứ 2 - Chủ nhật, 08:00 - 17:00'
                WHEN 'Thể thao' THEN 'Thứ 2 - Chủ nhật, 08:00 - 17:00'
                ELSE 'Thứ 2 - Thứ 6, 08:30 - 17:30' END,
            'companyScale', jsonb_build_object('employeeRange',
                (ARRAY['1-10', '11-50', '51-200', '201-500', '501-1000', '1000+'])[(company_index - 1) % 6 + 1]),
            'expertise', CASE assigned_industry
                WHEN 'Công nghệ thông tin' THEN jsonb_build_array('Phát triển phần mềm', 'Điện toán đám mây', 'DevOps', 'Kiểm thử phần mềm')
                WHEN 'Dữ liệu và phân tích' THEN jsonb_build_array('Phân tích dữ liệu', 'Kỹ thuật dữ liệu', 'Business intelligence')
                WHEN 'Bán lẻ' THEN jsonb_build_array('Vận hành bán lẻ', 'Mua hàng', 'Chăm sóc khách hàng')
                WHEN 'Truyền thông' THEN jsonb_build_array('Sản xuất nội dung', 'Tiếp thị số', 'Truyền thông thương hiệu')
                WHEN 'Giáo dục' THEN jsonb_build_array('Giảng dạy', 'Phát triển chương trình', 'Đào tạo ngoại ngữ')
                WHEN 'Tài chính - Kế toán' THEN jsonb_build_array('Kế toán tổng hợp', 'Tài chính doanh nghiệp', 'Kiểm toán')
                WHEN 'Dịch vụ ăn uống' THEN jsonb_build_array('Vận hành nhà hàng', 'Chế biến món ăn', 'Phục vụ khách hàng')
                WHEN 'Y tế' THEN jsonb_build_array('Khám chữa bệnh đa khoa', 'Điều dưỡng', 'Dược lâm sàng')
                WHEN 'Logistics' THEN jsonb_build_array('Vận hành kho vận', 'Điều phối vận tải', 'Quản lý chuỗi cung ứng')
                WHEN 'Sản xuất' THEN jsonb_build_array('Sản xuất công nghiệp', 'Quản lý chất lượng', 'Vận hành máy móc')
                WHEN 'Thể thao' THEN jsonb_build_array('Đào tạo thể thao', 'Vận hành trung tâm', 'Tổ chức giải đấu')
                WHEN 'Năng lượng' THEN jsonb_build_array('Kỹ thuật điện', 'Dự án năng lượng', 'Vận hành nhà máy')
            END
        );
        UPDATE companies
        SET content = profile_value
        WHERE id = company_id_value AND content = '{}'::jsonb;

        -- Top up missing postings per fixture marker; existing jobs are preserved.
        FOR job_index IN 1..job_total LOOP
            job_offset := (company_index - 1) * job_total + job_index;
            fixture_key := 'BULK-COMPANY-' || lpad(company_index::text, 3, '0') || '-JOB-' || lpad(job_index::text, 3, '0');
            IF EXISTS (SELECT 1 FROM job_audit_events e WHERE e.facts ->> 'developmentFixture' = fixture_key) THEN
                CONTINUE;
            END IF;

            location_value := CASE WHEN second_location IS NOT NULL AND job_index % 2 = 0 THEN second_location ELSE home_location END;
            level := levels[((job_offset - 1) / 30) % 4 + 1];
            role_value := role_pool[((company_index + job_index - 2) % array_length(role_pool, 1)) + 1];
            employment_type := employment_types[((job_offset - 1) % array_length(employment_types, 1)) + 1];
            work_arrangement := work_arrangements[((job_offset - 1) % array_length(work_arrangements, 1)) + 1];
            headcount := 1 + ((job_offset - 1) % 6);
            min_salary := salary_band[1]::BIGINT + ((job_offset - 1) % 4) * ((salary_band[2]::BIGINT - salary_band[1]::BIGINT) / 8);
            max_salary := min_salary + (salary_band[2]::BIGINT - salary_band[1]::BIGINT) / 2;
            deadline_value := now() + ((15 + ((job_offset - 1) % 75))::text || ' days')::interval;

            content_value := jsonb_build_object(
                'title', level || ' ' || role_value,
                'description', 'Mô tả công việc cho vị trí ' || level || ' ' || role_value || E'.\n\nTrách nhiệm chính:\n- Thực hiện nhiệm vụ chuyên môn theo phân công.\n- Phối hợp với các phòng ban liên quan.\n- Theo dõi KPI và báo cáo tiến độ.\n\nYêu cầu:\n- Có kiến thức và kỹ năng phù hợp với vị trí.\n- Giao tiếp tốt, chịu được áp lực công việc.\n\nQuyền lợi:\n- Lương cạnh tranh, thưởng theo hiệu suất.\n- Môi trường làm việc chuyên nghiệp.\n\nDữ liệu minh họa GuardWork, không phải tin tuyển dụng thực tế.',
                'industry', assigned_industry,
                'employmentType', employment_type,
                'workArrangement', work_arrangement,
                'location', location_value,
                'deadline', to_char(deadline_value AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
                'headcount', headcount,
                'compensation', jsonb_build_object('disclosed', true, 'minimum', min_salary, 'maximum', max_salary, 'currency', 'VND', 'payPeriod', 'MONTH')
            );

            INSERT INTO job_postings(company_id, creator_user_id, status, owner_responsible, created_at, updated_at)
            VALUES (company_id_value, owner_id_value, 'DRAFT', true, now(), now()) RETURNING id INTO job_id_value;
            INSERT INTO job_posting_revisions(job_id, revision_number, content, state, creator_user_id, submitter_user_id, submitted_at, reviewer_user_id, decided_at, version, created_at)
            VALUES (job_id_value, 1, content_value, 'APPROVED', owner_id_value, owner_id_value, now() - interval '1 hour', staff_id_value, now(), 2, now())
            RETURNING id INTO revision_id_value;
            UPDATE job_postings SET status = 'PUBLISHED', published_revision_id = revision_id_value, approved_deadline = deadline_value, version = 2, updated_at = now() WHERE id = job_id_value;
            INSERT INTO job_audit_events(company_id, job_id, revision_id, actor_user_id, event_type, created_at, facts)
            VALUES (company_id_value, job_id_value, revision_id_value, owner_id_value, 'JOB_CREATED', now(), jsonb_build_object('ownerResponsible', true, 'developmentFixture', fixture_key));
        END LOOP;
    END LOOP;
END;
$$;

-- Seeded notification inbox fixtures (synthetic histories, not evidence of real delivery).
-- Each fixture uses a fixed event_id so reruns preserve manual reads and never duplicate delivery.
DO $$
DECLARE
    company_id_value BIGINT;
    company_name_value TEXT;
    owner_id_value BIGINT;
    recruiter_id_value BIGINT;
    candidate_user_id_value BIGINT;
    candidate_id_value UUID;
    staff_id_value BIGINT;
    job_a_id BIGINT;
    job_b_id BIGINT;
    job_c_id BIGINT;
    rev_a_id BIGINT;
    rev_b_id BIGINT;
    rev_c_id BIGINT;
    app_a_id UUID := 'a04a0000-0000-4000-8000-000000000001';
    app_b_id UUID := 'a04a0000-0000-4000-8000-000000000002';
    app_c_id UUID := 'a04a0000-0000-4000-8000-000000000003';
    app_a_at TIMESTAMPTZ := now() - interval '3 days';
    app_b_at TIMESTAMPTZ := now() - interval '2 days 12 hours';
    app_c_at TIMESTAMPTZ := now() - interval '2 days';
    base_time TIMESTAMPTZ := now() - interval '2 days 6 hours';
BEGIN
    SELECT c.id, c.name, c.owner_user_id INTO STRICT company_id_value, company_name_value, owner_id_value
    FROM companies c WHERE c.tax_code = 'GW-DEMO-LOCAL-001';
    SELECT id INTO STRICT owner_id_value FROM users WHERE username = 'demo_owner';
    SELECT id INTO STRICT recruiter_id_value FROM users WHERE username = 'demo_recruiter';
    SELECT id INTO STRICT candidate_user_id_value FROM users WHERE username = 'demo_candidate';
    SELECT id INTO STRICT staff_id_value FROM users WHERE username = 'demo_staff';
    SELECT id INTO STRICT candidate_id_value FROM candidate_profiles WHERE user_id = candidate_user_id_value;
    SELECT e.job_id INTO STRICT job_a_id FROM job_audit_events e WHERE e.event_type = 'JOB_CREATED' AND e.facts ->> 'developmentFixture' = 'GW93-HIDE-READY';
    SELECT e.job_id INTO STRICT job_b_id FROM job_audit_events e WHERE e.event_type = 'JOB_CREATED' AND e.facts ->> 'developmentFixture' = 'GW93-PUBLISHED-EDIT';
    SELECT e.job_id INTO STRICT job_c_id FROM job_audit_events e WHERE e.event_type = 'JOB_CREATED' AND e.facts ->> 'developmentFixture' = 'PUBLISHED-JOB-001';
    SELECT published_revision_id INTO STRICT rev_a_id FROM job_postings WHERE id = job_a_id;
    SELECT published_revision_id INTO STRICT rev_b_id FROM job_postings WHERE id = job_b_id;
    SELECT published_revision_id INTO STRICT rev_c_id FROM job_postings WHERE id = job_c_id;
    IF rev_a_id IS NULL OR rev_b_id IS NULL OR rev_c_id IS NULL THEN
        RAISE EXCEPTION 'Seeded notification jobs require published revisions.';
    END IF;

    -- Companion demo applications so APPLICATION_* fixtures satisfy ck_application_inbox_context.
    INSERT INTO applications (id, candidate_id, job_id, company_id, submitted_revision_id, status, version, applied_at, updated_at)
    VALUES (app_a_id, candidate_id_value, job_a_id, company_id_value, rev_a_id, 'UNDER_REVIEW', 0, app_a_at, app_a_at)
    ON CONFLICT (candidate_id, job_id) DO NOTHING;
    INSERT INTO application_snapshots (
        application_id, full_name, email, phone_number, cover_letter, job_title, company_name,
        cv_storage_key, cv_storage_provider, cv_file_name, cv_content_type, cv_file_size,
        snapshot_schema_version, captured_at)
    VALUES (
        app_a_id, 'An Nguyen Van', 'candidate@demo.guardwork.test', '0900000001',
        'Mong duoc gia nhan vao cong ty GuardWork.', (SELECT content ->> 'title' FROM job_posting_revisions WHERE id = rev_a_id),
        company_name_value, 'candidates/demo/app_a/cv', 'CLOUDINARY', 'Nguyen_Van_An_CV.pdf',
        'application/pdf', 204800, 1, app_a_at)
    ON CONFLICT (application_id) DO NOTHING;
    INSERT INTO applications (id, candidate_id, job_id, company_id, submitted_revision_id, status, version, applied_at, updated_at)
    VALUES (app_b_id, candidate_id_value, job_b_id, company_id_value, rev_b_id, 'REJECTED', 0, app_b_at, app_b_at)
    ON CONFLICT (candidate_id, job_id) DO NOTHING;
    INSERT INTO application_snapshots (
        application_id, full_name, email, phone_number, cover_letter, job_title, company_name,
        cv_storage_key, cv_storage_provider, cv_file_name, cv_content_type, cv_file_size,
        snapshot_schema_version, captured_at)
    VALUES (
        app_b_id, 'An Nguyen Van', 'candidate@demo.guardwork.test', '0900000001',
        'Mong duoc gia nhan vao cong ty GuardWork.', (SELECT content ->> 'title' FROM job_posting_revisions WHERE id = rev_b_id),
        company_name_value, 'candidates/demo/app_b/cv', 'CLOUDINARY', 'Nguyen_Van_An_CV.pdf',
        'application/pdf', 204800, 1, app_b_at)
    ON CONFLICT (application_id) DO NOTHING;
    INSERT INTO applications (id, candidate_id, job_id, company_id, submitted_revision_id, status, version, applied_at, updated_at)
    VALUES (app_c_id, candidate_id_value, job_c_id, company_id_value, rev_c_id, 'WITHDRAWN', 0, app_c_at, app_c_at)
    ON CONFLICT (candidate_id, job_id) DO NOTHING;
    INSERT INTO application_snapshots (
        application_id, full_name, email, phone_number, cover_letter, job_title, company_name,
        cv_storage_key, cv_storage_provider, cv_file_name, cv_content_type, cv_file_size,
        snapshot_schema_version, captured_at)
    VALUES (
        app_c_id, 'An Nguyen Van', 'candidate@demo.guardwork.test', '0900000001',
        'Mong duoc gia nhan vao cong ty GuardWork.', (SELECT content ->> 'title' FROM job_posting_revisions WHERE id = rev_c_id),
        company_name_value, 'candidates/demo/app_c/cv', 'CLOUDINARY', 'Nguyen_Van_An_CV.pdf',
        'application/pdf', 204800, 1, app_c_at)
    ON CONFLICT (application_id) DO NOTHING;

    -- 1. JOB_ASSIGNED -> demo_recruiter (read)
    INSERT INTO notification_outbox(event_id, recipient_user_id, event_type, audience, payload, created_at, attempt_count, next_attempt_at, delivered_at, error_category)
    VALUES ('a04b0000-0000-4000-8000-000000000101', recruiter_id_value, 'JOB_ASSIGNED', 'RECRUITER', jsonb_strip_nulls(jsonb_build_object('companyId', company_id_value, 'companyName', company_name_value, 'jobId', job_a_id, 'revisionId', rev_a_id, 'actorUserId', owner_id_value, 'actorName', (SELECT first_name || ' ' || last_name FROM users WHERE id = owner_id_value))), base_time, 0, base_time, base_time + interval '5 seconds', NULL)
    ON CONFLICT (event_id) DO NOTHING;
    INSERT INTO notification_inbox(source_event_id, recipient_user_id, event_type, audience, company_id, company_name, job_id, revision_id, category, title, body, action_href, actor_user_id, actor_name, created_at, read_at)
    VALUES ('a04b0000-0000-4000-8000-000000000101', recruiter_id_value, 'JOB_ASSIGNED', 'RECRUITER', company_id_value, company_name_value, job_a_id, rev_a_id, 'job', 'Bạn được giao một tin tuyển dụng', 'Bạn được giao phụ trách tin tuyển dụng #' || job_a_id || ' tại ' || company_name_value || '.', '/jobs/' || job_a_id, owner_id_value, (SELECT first_name || ' ' || last_name FROM users WHERE id = owner_id_value), base_time, base_time + interval '1 hour')
    ON CONFLICT (source_event_id) DO NOTHING;

    -- 2. JOB_UNASSIGNED -> demo_recruiter (unread)
    INSERT INTO notification_outbox(event_id, recipient_user_id, event_type, audience, payload, created_at, attempt_count, next_attempt_at, delivered_at, error_category)
    VALUES ('a04c0000-0000-4000-8000-000000000201', recruiter_id_value, 'JOB_UNASSIGNED', 'RECRUITER', jsonb_strip_nulls(jsonb_build_object('companyId', company_id_value, 'companyName', company_name_value, 'jobId', job_b_id, 'revisionId', rev_b_id, 'actorUserId', owner_id_value, 'actorName', (SELECT first_name || ' ' || last_name FROM users WHERE id = owner_id_value))), base_time + interval '1 hour', 0, base_time + interval '1 hour', base_time + interval '1 hour 5 seconds', NULL)
    ON CONFLICT (event_id) DO NOTHING;
    INSERT INTO notification_inbox(source_event_id, recipient_user_id, event_type, audience, company_id, company_name, job_id, revision_id, category, title, body, action_href, actor_user_id, actor_name, created_at, read_at)
    VALUES ('a04c0000-0000-4000-8000-000000000201', recruiter_id_value, 'JOB_UNASSIGNED', 'RECRUITER', company_id_value, company_name_value, job_b_id, rev_b_id, 'job', 'Bạn không còn phụ trách tin tuyển dụng', 'Bạn không còn phụ trách tin tuyển dụng #' || job_b_id || ' tại ' || company_name_value || '.', NULL, owner_id_value, (SELECT first_name || ' ' || last_name FROM users WHERE id = owner_id_value), base_time + interval '1 hour', NULL)
    ON CONFLICT (source_event_id) DO NOTHING;

    -- 3. JOB_NEEDS_REASSIGNMENT -> demo_owner (unread)
    INSERT INTO notification_outbox(event_id, recipient_user_id, event_type, audience, payload, created_at, attempt_count, next_attempt_at, delivered_at, error_category)
    VALUES ('a04d0000-0000-4000-8000-000000000301', owner_id_value, 'JOB_NEEDS_REASSIGNMENT', 'RECRUITER', jsonb_strip_nulls(jsonb_build_object('companyId', company_id_value, 'companyName', company_name_value, 'jobId', job_c_id, 'revisionId', rev_c_id)), base_time + interval '2 hours', 0, base_time + interval '2 hours', base_time + interval '2 hours 5 seconds', NULL)
    ON CONFLICT (event_id) DO NOTHING;
    INSERT INTO notification_inbox(source_event_id, recipient_user_id, event_type, audience, company_id, company_name, job_id, revision_id, category, title, body, action_href, actor_user_id, actor_name, created_at, read_at)
    VALUES ('a04d0000-0000-4000-8000-000000000301', owner_id_value, 'JOB_NEEDS_REASSIGNMENT', 'RECRUITER', company_id_value, company_name_value, job_c_id, rev_c_id, 'job', 'Tin tuyển dụng cần chuyển người phụ trách', 'Tin tuyển dụng #' || job_c_id || ' tại ' || company_name_value || ' cần chuyển người phụ trách mới.', '/jobs/' || job_c_id, NULL, NULL, base_time + interval '2 hours', NULL)
    ON CONFLICT (source_event_id) DO NOTHING;

    -- 4. JOB_REVISION_APPROVED -> demo_owner (read, actor demo_staff)
    INSERT INTO notification_outbox(event_id, recipient_user_id, event_type, audience, payload, created_at, attempt_count, next_attempt_at, delivered_at, error_category)
    VALUES ('a04e0000-0000-4000-8000-000000000401', owner_id_value, 'JOB_REVISION_APPROVED', 'RECRUITER', jsonb_strip_nulls(jsonb_build_object('companyId', company_id_value, 'companyName', company_name_value, 'jobId', job_b_id, 'revisionId', rev_b_id, 'actorUserId', staff_id_value, 'actorName', (SELECT first_name || ' ' || last_name FROM users WHERE id = staff_id_value))), base_time + interval '3 hours', 0, base_time + interval '3 hours', base_time + interval '3 hours 5 seconds', NULL)
    ON CONFLICT (event_id) DO NOTHING;
    INSERT INTO notification_inbox(source_event_id, recipient_user_id, event_type, audience, company_id, company_name, job_id, revision_id, category, title, body, action_href, actor_user_id, actor_name, created_at, read_at)
    VALUES ('a04e0000-0000-4000-8000-000000000401', owner_id_value, 'JOB_REVISION_APPROVED', 'RECRUITER', company_id_value, company_name_value, job_b_id, rev_b_id, 'job', 'Tin tuyển dụng đã được duyệt', 'Tin tuyển dụng #' || job_b_id || ' tại ' || company_name_value || ' đã được phê duyệt và đăng công khai.', '/jobs/' || job_b_id, staff_id_value, (SELECT first_name || ' ' || last_name FROM users WHERE id = staff_id_value), base_time + interval '3 hours', base_time + interval '4 hours')
    ON CONFLICT (source_event_id) DO NOTHING;

    -- 5. JOB_REVISION_REJECTED -> demo_owner (unread, actor demo_staff)
    INSERT INTO notification_outbox(event_id, recipient_user_id, event_type, audience, payload, created_at, attempt_count, next_attempt_at, delivered_at, error_category)
    VALUES ('a04f0000-0000-4000-8000-000000000501', owner_id_value, 'JOB_REVISION_REJECTED', 'RECRUITER', jsonb_strip_nulls(jsonb_build_object('companyId', company_id_value, 'companyName', company_name_value, 'jobId', job_c_id, 'revisionId', rev_c_id, 'actorUserId', staff_id_value, 'actorName', (SELECT first_name || ' ' || last_name FROM users WHERE id = staff_id_value))), base_time + interval '4 hours', 0, base_time + interval '4 hours', base_time + interval '4 hours 5 seconds', NULL)
    ON CONFLICT (event_id) DO NOTHING;
    INSERT INTO notification_inbox(source_event_id, recipient_user_id, event_type, audience, company_id, company_name, job_id, revision_id, category, title, body, action_href, actor_user_id, actor_name, created_at, read_at)
    VALUES ('a04f0000-0000-4000-8000-000000000501', owner_id_value, 'JOB_REVISION_REJECTED', 'RECRUITER', company_id_value, company_name_value, job_c_id, rev_c_id, 'job', 'Tin tuyển dụng cần chỉnh sửa', 'Ban quản trị chưa thể phê duyệt tin tuyển dụng #' || job_c_id || ' tại ' || company_name_value || '. Vui lòng xem xét và chỉnh sửa.', '/jobs/' || job_c_id, staff_id_value, (SELECT first_name || ' ' || last_name FROM users WHERE id = staff_id_value), base_time + interval '4 hours', NULL)
    ON CONFLICT (source_event_id) DO NOTHING;

    -- 6. APPLICATION_STATUS_CHANGED -> demo_candidate (unread, actor demo_owner)
    INSERT INTO notification_outbox(event_id, recipient_user_id, event_type, audience, payload, created_at, attempt_count, next_attempt_at, delivered_at, error_category)
    VALUES ('a0500000-0000-4000-8000-000000000601', candidate_user_id_value, 'APPLICATION_STATUS_CHANGED', 'CANDIDATE', jsonb_strip_nulls(jsonb_build_object('companyId', company_id_value, 'companyName', company_name_value, 'jobId', job_a_id, 'jobTitle', (SELECT content ->> 'title' FROM job_posting_revisions WHERE id = rev_a_id), 'applicationId', app_a_id, 'actorUserId', owner_id_value, 'actorName', (SELECT first_name || ' ' || last_name FROM users WHERE id = owner_id_value))), base_time + interval '5 hours', 0, base_time + interval '5 hours', base_time + interval '5 hours 5 seconds', NULL)
    ON CONFLICT (event_id) DO NOTHING;
    INSERT INTO notification_inbox(source_event_id, recipient_user_id, event_type, audience, company_id, company_name, job_id, application_id, category, title, body, action_href, actor_user_id, actor_name, created_at, read_at)
    VALUES ('a0500000-0000-4000-8000-000000000601', candidate_user_id_value, 'APPLICATION_STATUS_CHANGED', 'CANDIDATE', company_id_value, company_name_value, job_a_id, app_a_id, 'application', 'Trạng thái hồ sơ đã thay đổi', company_name_value || ' vừa cập nhật trạng thái hồ sơ ứng tuyển của bạn cho vị trí ' || (SELECT content ->> 'title' FROM job_posting_revisions WHERE id = rev_a_id) || '.', '/applications/' || app_a_id, owner_id_value, (SELECT first_name || ' ' || last_name FROM users WHERE id = owner_id_value), base_time + interval '5 hours', NULL)
    ON CONFLICT (source_event_id) DO NOTHING;

    -- 7. APPLICATION_REJECTED -> demo_candidate (read, actor demo_owner, with feedback)
    INSERT INTO notification_outbox(event_id, recipient_user_id, event_type, audience, payload, created_at, attempt_count, next_attempt_at, delivered_at, error_category)
    VALUES ('a0510000-0000-4000-8000-000000000701', candidate_user_id_value, 'APPLICATION_REJECTED', 'CANDIDATE', jsonb_strip_nulls(jsonb_build_object('companyId', company_id_value, 'companyName', company_name_value, 'jobId', job_b_id, 'jobTitle', (SELECT content ->> 'title' FROM job_posting_revisions WHERE id = rev_b_id), 'applicationId', app_b_id, 'candidateFeedback', 'Kinh nghiệm chưa đáp ứng yêu cầu vị trí.', 'actorUserId', owner_id_value, 'actorName', (SELECT first_name || ' ' || last_name FROM users WHERE id = owner_id_value))), base_time + interval '6 hours', 0, base_time + interval '6 hours', base_time + interval '6 hours 5 seconds', NULL)
    ON CONFLICT (event_id) DO NOTHING;
    INSERT INTO notification_inbox(source_event_id, recipient_user_id, event_type, audience, company_id, company_name, job_id, application_id, candidate_feedback, category, title, body, action_href, actor_user_id, actor_name, created_at, read_at)
    VALUES ('a0510000-0000-4000-8000-000000000701', candidate_user_id_value, 'APPLICATION_REJECTED', 'CANDIDATE', company_id_value, company_name_value, job_b_id, app_b_id, 'Kinh nghiệm chưa đáp ứng yêu cầu vị trí.', 'application', 'Hồ sơ ứng tuyển đã bị từ chối', 'Hồ sơ ứng tuyển của bạn tại ' || company_name_value || ' đã bị từ chối. Kinh nghiệm chưa đáp ứng yêu cầu vị trí.', '/applications/' || app_b_id, owner_id_value, (SELECT first_name || ' ' || last_name FROM users WHERE id = owner_id_value), base_time + interval '6 hours', base_time + interval '7 hours')
    ON CONFLICT (source_event_id) DO NOTHING;

    -- 8. APPLICATION_WITHDRAWN -> demo_owner (unread)
    INSERT INTO notification_outbox(event_id, recipient_user_id, event_type, audience, payload, created_at, attempt_count, next_attempt_at, delivered_at, error_category)
    VALUES ('a0520000-0000-4000-8000-000000000801', owner_id_value, 'APPLICATION_WITHDRAWN', 'RECRUITER', jsonb_strip_nulls(jsonb_build_object('companyId', company_id_value, 'companyName', company_name_value, 'jobId', job_c_id, 'jobTitle', (SELECT content ->> 'title' FROM job_posting_revisions WHERE id = rev_c_id), 'applicationId', app_c_id, 'actorUserId', candidate_user_id_value, 'actorName', (SELECT first_name || ' ' || last_name FROM users WHERE id = candidate_user_id_value))), base_time + interval '7 hours', 0, base_time + interval '7 hours', base_time + interval '7 hours 5 seconds', NULL)
    ON CONFLICT (event_id) DO NOTHING;
    INSERT INTO notification_inbox(source_event_id, recipient_user_id, event_type, audience, company_id, company_name, job_id, application_id, category, title, body, action_href, actor_user_id, actor_name, created_at, read_at)
    VALUES ('a0520000-0000-4000-8000-000000000801', owner_id_value, 'APPLICATION_WITHDRAWN', 'RECRUITER', company_id_value, company_name_value, job_c_id, app_c_id, 'application', 'Hồ sơ ứng tuyển đã bị rút', 'Hồ sơ ứng tuyển tại ' || company_name_value || ' đã được rút.', '/applications/' || app_c_id, candidate_user_id_value, (SELECT first_name || ' ' || last_name FROM users WHERE id = candidate_user_id_value), base_time + interval '7 hours', NULL)
    ON CONFLICT (source_event_id) DO NOTHING;

    -- 9. RECRUITER_ACCEPTED -> demo_owner (read)
    INSERT INTO notification_outbox(event_id, recipient_user_id, event_type, audience, payload, created_at, attempt_count, next_attempt_at, delivered_at, error_category)
    VALUES ('a0530000-0000-4000-8000-000000000901', owner_id_value, 'RECRUITER_ACCEPTED', 'RECRUITER', jsonb_strip_nulls(jsonb_build_object('companyId', company_id_value, 'companyName', company_name_value, 'actorUserId', recruiter_id_value, 'actorName', (SELECT first_name || ' ' || last_name FROM users WHERE id = recruiter_id_value))), base_time + interval '8 hours', 0, base_time + interval '8 hours', base_time + interval '8 hours 5 seconds', NULL)
    ON CONFLICT (event_id) DO NOTHING;
    INSERT INTO notification_inbox(source_event_id, recipient_user_id, event_type, audience, company_id, company_name, category, title, body, action_href, actor_user_id, actor_name, created_at, read_at)
    VALUES ('a0530000-0000-4000-8000-000000000901', owner_id_value, 'RECRUITER_ACCEPTED', 'RECRUITER', company_id_value, company_name_value, 'company', 'Bạn đã được chấp nhận vào ' || company_name_value, 'Bạn đã chính thức trở thành thành viên của ' || company_name_value || '. Hãy hoàn thiện hồ sơ để ứng tuyển và nhận các thông báo liên quan.', '/companies/' || company_id_value, recruiter_id_value, (SELECT first_name || ' ' || last_name FROM users WHERE id = recruiter_id_value), base_time + interval '8 hours', base_time + interval '9 hours')
    ON CONFLICT (source_event_id) DO NOTHING;

    -- 10. MEMBERSHIP_REMOVED -> demo_recruiter (unread)
    INSERT INTO notification_outbox(event_id, recipient_user_id, event_type, audience, payload, created_at, attempt_count, next_attempt_at, delivered_at, error_category)
    VALUES ('a0540000-0000-4000-8000-000000001001', recruiter_id_value, 'MEMBERSHIP_REMOVED', 'RECRUITER', jsonb_strip_nulls(jsonb_build_object('companyId', company_id_value, 'companyName', company_name_value, 'actorUserId', owner_id_value, 'actorName', (SELECT first_name || ' ' || last_name FROM users WHERE id = owner_id_value))), base_time + interval '9 hours', 0, base_time + interval '9 hours', base_time + interval '9 hours 5 seconds', NULL)
    ON CONFLICT (event_id) DO NOTHING;
    INSERT INTO notification_inbox(source_event_id, recipient_user_id, event_type, audience, company_id, company_name, category, title, body, action_href, actor_user_id, actor_name, created_at, read_at)
    VALUES ('a0540000-0000-4000-8000-000000001001', recruiter_id_value, 'MEMBERSHIP_REMOVED', 'RECRUITER', company_id_value, company_name_value, 'company', 'Quyền truy cập đã bị thu hồi', 'Quyền truy cập của bạn vào ' || company_name_value || ' đã bị thu hồi. Liên hệ quản trị viên của công ty nếu bạn tin rằng điều này xảy ra nhầm lẫn.', NULL, owner_id_value, (SELECT first_name || ' ' || last_name FROM users WHERE id = owner_id_value), base_time + interval '9 hours', NULL)
    ON CONFLICT (source_event_id) DO NOTHING;
END;
$$;

-- GW-112: shared-CV access grants, a paused application, a post-deletion review
-- window, and a hired application whose library CV was deleted. These are
-- synthetic development fixtures; no Cloudinary object is created.
DO $$
DECLARE
    company_id_value BIGINT;
    company_name_value TEXT;
    owner_id_value BIGINT;
    recruiter_id_value BIGINT;
    candidate_user_id_value BIGINT;
    candidate_id_value UUID;
    shared_cv_id UUID;
    shared_cv_key TEXT;
    deleted_cv_id UUID;
    deleted_cv_key TEXT;
    job_live_id BIGINT;
    job_paused_id BIGINT;
    job_window_id BIGINT;
    job_hired_id BIGINT;
    rev_live_id BIGINT;
    rev_paused_id BIGINT;
    rev_window_id BIGINT;
    rev_hired_id BIGINT;
    app_live_id UUID := 'a04a0000-0000-4000-8000-000000000004';
    app_paused_id UUID := 'a04a0000-0000-4000-8000-000000000005';
    app_window_id UUID := 'a04a0000-0000-4000-8000-000000000006';
    app_hired_id UUID := 'a04a0000-0000-4000-8000-000000000007';
    fixture_time TIMESTAMPTZ := now();
    paused_notice_time TIMESTAMPTZ := now() - interval '31 days';
BEGIN
    SELECT c.id, c.name, c.owner_user_id
    INTO STRICT company_id_value, company_name_value, owner_id_value
    FROM companies c WHERE c.tax_code = 'GW-DEMO-LOCAL-001';
    SELECT id INTO STRICT recruiter_id_value FROM users WHERE username = 'demo_recruiter';
    SELECT id INTO STRICT candidate_user_id_value FROM users WHERE username = 'demo_candidate';
    SELECT id INTO STRICT candidate_id_value
    FROM candidate_profiles WHERE user_id = candidate_user_id_value;

    -- A live shared library CV and a tombstoned CV cover both sides of deletion.
    INSERT INTO candidate_cvs (id, candidate_id, file_name, file_size, content_type, public_id,
        is_default, created_at, updated_at)
    SELECT gen_random_uuid(), cp.id, 'GuardianWork_Shared_CV.pdf', 204800, 'application/pdf',
        'candidates/' || cp.id || '/cvs/demo-shared-live', false,
        fixture_time - interval '40 days', fixture_time - interval '40 days'
    FROM candidate_profiles cp WHERE cp.id = candidate_id_value
    ON CONFLICT (public_id) DO NOTHING;

    INSERT INTO candidate_cvs (id, candidate_id, file_name, file_size, content_type, public_id,
        is_default, created_at, updated_at, deleted_at)
    SELECT gen_random_uuid(), cp.id, 'GuardianWork_Review_Window.pdf', 180000, 'application/pdf',
        'candidates/' || cp.id || '/cvs/demo-review-window', false,
        fixture_time - interval '20 days', fixture_time - interval '1 day',
        fixture_time - interval '1 day'
    FROM candidate_profiles cp WHERE cp.id = candidate_id_value
    ON CONFLICT (public_id) DO NOTHING;

    SELECT id, public_id INTO STRICT shared_cv_id, shared_cv_key
    FROM candidate_cvs
    WHERE candidate_id = candidate_id_value
      AND public_id = 'candidates/' || candidate_id_value || '/cvs/demo-shared-live';
    SELECT id, public_id INTO STRICT deleted_cv_id, deleted_cv_key
    FROM candidate_cvs
    WHERE candidate_id = candidate_id_value
      AND public_id = 'candidates/' || candidate_id_value || '/cvs/demo-review-window';

    SELECT e.job_id INTO STRICT job_live_id
    FROM job_audit_events e
    WHERE e.event_type = 'JOB_CREATED' AND e.facts ->> 'developmentFixture' = 'PUBLISHED-JOB-002';
    SELECT e.job_id INTO STRICT job_paused_id
    FROM job_audit_events e
    WHERE e.event_type = 'JOB_CREATED' AND e.facts ->> 'developmentFixture' = 'PUBLISHED-JOB-003';
    SELECT e.job_id INTO STRICT job_window_id
    FROM job_audit_events e
    WHERE e.event_type = 'JOB_CREATED' AND e.facts ->> 'developmentFixture' = 'PUBLISHED-JOB-004';
    SELECT e.job_id INTO STRICT job_hired_id
    FROM job_audit_events e
    WHERE e.event_type = 'JOB_CREATED' AND e.facts ->> 'developmentFixture' = 'PUBLISHED-JOB-005';
    SELECT published_revision_id INTO STRICT rev_live_id FROM job_postings WHERE id = job_live_id;
    SELECT published_revision_id INTO STRICT rev_paused_id FROM job_postings WHERE id = job_paused_id;
    SELECT published_revision_id INTO STRICT rev_window_id FROM job_postings WHERE id = job_window_id;
    SELECT published_revision_id INTO STRICT rev_hired_id FROM job_postings WHERE id = job_hired_id;
    IF rev_live_id IS NULL OR rev_paused_id IS NULL OR rev_window_id IS NULL OR rev_hired_id IS NULL THEN
        RAISE EXCEPTION 'GW-112 seed requires published demo jobs.';
    END IF;

    INSERT INTO applications (id, candidate_id, job_id, company_id, submitted_revision_id,
        status, version, applied_at, updated_at, status_changed_at)
    VALUES (app_live_id, candidate_id_value, job_live_id, company_id_value, rev_live_id,
        'UNDER_REVIEW', 0, fixture_time - interval '5 days',
        fixture_time - interval '5 days', fixture_time - interval '5 days')
    ON CONFLICT (candidate_id, job_id) DO NOTHING;
    INSERT INTO applications (id, candidate_id, job_id, company_id, submitted_revision_id,
        status, version, applied_at, updated_at, status_changed_at)
    VALUES (app_paused_id, candidate_id_value, job_paused_id, company_id_value, rev_paused_id,
        'INACTIVE', 1, fixture_time - interval '40 days',
        paused_notice_time, paused_notice_time)
    ON CONFLICT (candidate_id, job_id) DO NOTHING;
    INSERT INTO applications (id, candidate_id, job_id, company_id, submitted_revision_id,
        status, version, applied_at, updated_at, status_changed_at)
    VALUES (app_window_id, candidate_id_value, job_window_id, company_id_value, rev_window_id,
        'SHORTLISTED', 1, fixture_time - interval '20 days',
        fixture_time - interval '10 days', fixture_time - interval '10 days')
    ON CONFLICT (candidate_id, job_id) DO NOTHING;
    INSERT INTO applications (id, candidate_id, job_id, company_id, submitted_revision_id,
        status, version, applied_at, updated_at, status_changed_at)
    VALUES (app_hired_id, candidate_id_value, job_hired_id, company_id_value, rev_hired_id,
        'HIRED', 2, fixture_time - interval '15 days',
        fixture_time - interval '2 days', fixture_time - interval '2 days')
    ON CONFLICT (candidate_id, job_id) DO NOTHING;

    INSERT INTO application_snapshots (
        application_id, full_name, email, phone_number, cover_letter, job_title, company_name,
        source_cv_id, cv_storage_key, cv_storage_provider, cv_storage_mode, cv_file_name,
        cv_content_type, cv_file_size, snapshot_schema_version, captured_at)
    SELECT app_live_id, 'An Nguyen Van', 'candidate@demo.guardwork.test', '0900000001',
        'Mong duoc gia nhan vao cong ty GuardWork.', r.content ->> 'title', company_name_value,
        shared_cv_id, shared_cv_key, 'CLOUDINARY', 'SHARED', 'GuardianWork_Shared_CV.pdf',
        'application/pdf', 204800, 1, fixture_time - interval '5 days'
    FROM job_posting_revisions r
    WHERE r.id = rev_live_id AND EXISTS (SELECT 1 FROM applications a WHERE a.id = app_live_id)
    ON CONFLICT (application_id) DO NOTHING;
    INSERT INTO application_snapshots (
        application_id, full_name, email, phone_number, cover_letter, job_title, company_name,
        source_cv_id, cv_storage_key, cv_storage_provider, cv_storage_mode, cv_file_name,
        cv_content_type, cv_file_size, snapshot_schema_version, captured_at)
    SELECT app_paused_id, 'An Nguyen Van', 'candidate@demo.guardwork.test', '0900000001',
        'Mong duoc gia nhan vao cong ty GuardWork.', r.content ->> 'title', company_name_value,
        shared_cv_id, shared_cv_key, 'CLOUDINARY', 'SHARED', 'GuardianWork_Shared_CV.pdf',
        'application/pdf', 204800, 1, fixture_time - interval '40 days'
    FROM job_posting_revisions r
    WHERE r.id = rev_paused_id AND EXISTS (SELECT 1 FROM applications a WHERE a.id = app_paused_id)
    ON CONFLICT (application_id) DO NOTHING;
    INSERT INTO application_snapshots (
        application_id, full_name, email, phone_number, cover_letter, job_title, company_name,
        source_cv_id, cv_storage_key, cv_storage_provider, cv_storage_mode, cv_file_name,
        cv_content_type, cv_file_size, snapshot_schema_version, captured_at)
    SELECT app_window_id, 'An Nguyen Van', 'candidate@demo.guardwork.test', '0900000001',
        'Mong duoc gia nhan vao cong ty GuardWork.', r.content ->> 'title', company_name_value,
        deleted_cv_id, deleted_cv_key, 'CLOUDINARY', 'SHARED', 'GuardianWork_Review_Window.pdf',
        'application/pdf', 180000, 1, fixture_time - interval '20 days'
    FROM job_posting_revisions r
    WHERE r.id = rev_window_id AND EXISTS (SELECT 1 FROM applications a WHERE a.id = app_window_id)
    ON CONFLICT (application_id) DO NOTHING;
    INSERT INTO application_snapshots (
        application_id, full_name, email, phone_number, cover_letter, job_title, company_name,
        source_cv_id, cv_storage_key, cv_storage_provider, cv_storage_mode, cv_file_name,
        cv_content_type, cv_file_size, snapshot_schema_version, captured_at)
    SELECT app_hired_id, 'An Nguyen Van', 'candidate@demo.guardwork.test', '0900000001',
        'Mong duoc gia nhan vao cong ty GuardWork.', r.content ->> 'title', company_name_value,
        deleted_cv_id, deleted_cv_key, 'CLOUDINARY', 'SHARED', 'GuardianWork_Review_Window.pdf',
        'application/pdf', 180000, 1, fixture_time - interval '15 days'
    FROM job_posting_revisions r
    WHERE r.id = rev_hired_id AND EXISTS (SELECT 1 FROM applications a WHERE a.id = app_hired_id)
    ON CONFLICT (application_id) DO NOTHING;

    INSERT INTO application_status_history (
        application_id, from_status, to_status, actor_user_id, occurred_at)
    SELECT v.application_id, v.from_status, v.to_status, v.actor_user_id, v.occurred_at
    FROM (VALUES
        (app_live_id, NULL::VARCHAR, 'SUBMITTED', candidate_user_id_value, fixture_time - interval '5 days'),
        (app_live_id, 'SUBMITTED', 'UNDER_REVIEW', owner_id_value, fixture_time - interval '4 days'),
        (app_paused_id, NULL::VARCHAR, 'SUBMITTED', candidate_user_id_value, fixture_time - interval '40 days'),
        (app_paused_id, 'SUBMITTED', 'UNDER_REVIEW', owner_id_value, fixture_time - interval '39 days'),
        (app_paused_id, 'UNDER_REVIEW', 'INACTIVE', NULL::BIGINT, paused_notice_time),
        (app_window_id, NULL::VARCHAR, 'SUBMITTED', candidate_user_id_value, fixture_time - interval '20 days'),
        (app_window_id, 'SUBMITTED', 'UNDER_REVIEW', owner_id_value, fixture_time - interval '15 days'),
        (app_window_id, 'UNDER_REVIEW', 'SHORTLISTED', owner_id_value, fixture_time - interval '10 days'),
        (app_hired_id, NULL::VARCHAR, 'SUBMITTED', candidate_user_id_value, fixture_time - interval '15 days'),
        (app_hired_id, 'SUBMITTED', 'UNDER_REVIEW', owner_id_value, fixture_time - interval '12 days'),
        (app_hired_id, 'UNDER_REVIEW', 'SHORTLISTED', owner_id_value, fixture_time - interval '5 days'),
        (app_hired_id, 'SHORTLISTED', 'HIRED', owner_id_value, fixture_time - interval '2 days')
    ) AS v(application_id, from_status, to_status, actor_user_id, occurred_at)
    WHERE EXISTS (SELECT 1 FROM applications a WHERE a.id = v.application_id)
      AND NOT EXISTS (
          SELECT 1 FROM application_status_history h
          WHERE h.application_id = v.application_id AND h.to_status = v.to_status
      );

    INSERT INTO candidate_cv_access_grants (
        id, application_id, epoch, cv_id, candidate_id, company_id, scope, storage_provider,
        storage_key, resource_type, file_name, content_type, file_size, granted_at,
        expires_at, revoked_at, revoked_reason)
    SELECT 'a0560000-0000-4000-8000-000000001201', app_live_id, 1, shared_cv_id,
        candidate_id_value, company_id_value, 'APPLICATION_REVIEW', 'CLOUDINARY', shared_cv_key,
        'image', 'GuardianWork_Shared_CV.pdf', 'application/pdf', 204800,
        fixture_time - interval '5 days', NULL, NULL, NULL
    WHERE EXISTS (SELECT 1 FROM applications a WHERE a.id = app_live_id)
    ON CONFLICT (application_id, epoch) DO NOTHING;
    INSERT INTO candidate_cv_access_grants (
        id, application_id, epoch, cv_id, candidate_id, company_id, scope, storage_provider,
        storage_key, resource_type, file_name, content_type, file_size, granted_at,
        expires_at, revoked_at, revoked_reason)
    SELECT 'a0560000-0000-4000-8000-000000001202', app_paused_id, 1, shared_cv_id,
        candidate_id_value, company_id_value, 'APPLICATION_REVIEW', 'CLOUDINARY', shared_cv_key,
        'image', 'GuardianWork_Shared_CV.pdf', 'application/pdf', 204800,
        fixture_time - interval '40 days', NULL, paused_notice_time, 'APPLICATION_INACTIVE'
    WHERE EXISTS (SELECT 1 FROM applications a WHERE a.id = app_paused_id)
    ON CONFLICT (application_id, epoch) DO NOTHING;
    INSERT INTO candidate_cv_access_grants (
        id, application_id, epoch, cv_id, candidate_id, company_id, scope, storage_provider,
        storage_key, resource_type, file_name, content_type, file_size, granted_at,
        expires_at, revoked_at, revoked_reason)
    SELECT 'a0560000-0000-4000-8000-000000001203', app_window_id, 1, deleted_cv_id,
        candidate_id_value, company_id_value, 'APPLICATION_REVIEW', 'CLOUDINARY', deleted_cv_key,
        'image', 'GuardianWork_Review_Window.pdf', 'application/pdf', 180000,
        fixture_time - interval '20 days', fixture_time + interval '29 days', NULL, NULL
    WHERE EXISTS (SELECT 1 FROM applications a WHERE a.id = app_window_id)
    ON CONFLICT (application_id, epoch) DO NOTHING;
    INSERT INTO candidate_cv_access_grants (
        id, application_id, epoch, cv_id, candidate_id, company_id, scope, storage_provider,
        storage_key, resource_type, file_name, content_type, file_size, granted_at,
        expires_at, revoked_at, revoked_reason)
    SELECT 'a0560000-0000-4000-8000-000000001204', app_hired_id, 1, deleted_cv_id,
        candidate_id_value, company_id_value, 'APPLICATION_REVIEW', 'CLOUDINARY', deleted_cv_key,
        'image', 'GuardianWork_Review_Window.pdf', 'application/pdf', 180000,
        fixture_time - interval '15 days', NULL, fixture_time - interval '2 days',
        'CANDIDATE_CV_DELETED'
    WHERE EXISTS (SELECT 1 FROM applications a WHERE a.id = app_hired_id)
    ON CONFLICT (application_id, epoch) DO NOTHING;

    -- Inactivity notifications are visible only to the Owner and currently assigned Recruiter.
    INSERT INTO notification_outbox (
        event_id, recipient_user_id, event_type, audience, payload, created_at,
        attempt_count, next_attempt_at, delivered_at, error_category)
    SELECT 'a0550000-0000-4000-8000-000000001101', owner_id_value, 'APPLICATION_INACTIVE',
        'RECRUITER',
        jsonb_strip_nulls(jsonb_build_object(
            'companyId', company_id_value, 'companyName', company_name_value,
            'jobId', a.job_id, 'jobTitle', r.content ->> 'title', 'applicationId', a.id)),
        paused_notice_time, 0, paused_notice_time,
        paused_notice_time + interval '5 seconds', NULL
    FROM applications a JOIN job_posting_revisions r ON r.id = a.submitted_revision_id
    WHERE a.id = app_paused_id
    ON CONFLICT (event_id) DO NOTHING;
    INSERT INTO notification_inbox (
        source_event_id, recipient_user_id, event_type, audience, company_id, company_name,
        job_id, application_id, category, title, body, action_href, created_at)
    SELECT 'a0550000-0000-4000-8000-000000001101', owner_id_value, 'APPLICATION_INACTIVE',
        'RECRUITER', company_id_value, company_name_value, a.job_id, a.id, 'application',
        'Hồ sơ ứng tuyển đã không hoạt động',
        'Hồ sơ ứng tuyển cho vị trí ' || (r.content ->> 'title') || ' tại ' || company_name_value
            || ' đã không hoạt động sau một thời gian không cập nhật trạng thái. Quyền truy cập CV đã bị thu hồi; mở lại hồ sơ để tiếp tục xem xét.',
        '/applications/' || a.id, paused_notice_time
    FROM applications a JOIN job_posting_revisions r ON r.id = a.submitted_revision_id
    WHERE a.id = app_paused_id
    ON CONFLICT (source_event_id) DO NOTHING;

    INSERT INTO notification_outbox (
        event_id, recipient_user_id, event_type, audience, payload, created_at,
        attempt_count, next_attempt_at, delivered_at, error_category)
    SELECT 'a0550000-0000-4000-8000-000000001102', recruiter_id_value, 'APPLICATION_INACTIVE',
        'RECRUITER',
        jsonb_strip_nulls(jsonb_build_object(
            'companyId', company_id_value, 'companyName', company_name_value,
            'jobId', a.job_id, 'jobTitle', r.content ->> 'title', 'applicationId', a.id)),
        paused_notice_time, 0, paused_notice_time,
        paused_notice_time + interval '5 seconds', NULL
    FROM applications a JOIN job_posting_revisions r ON r.id = a.submitted_revision_id
    WHERE a.id = app_paused_id
    ON CONFLICT (event_id) DO NOTHING;
    INSERT INTO notification_inbox (
        source_event_id, recipient_user_id, event_type, audience, company_id, company_name,
        job_id, application_id, category, title, body, action_href, created_at)
    SELECT 'a0550000-0000-4000-8000-000000001102', recruiter_id_value, 'APPLICATION_INACTIVE',
        'RECRUITER', company_id_value, company_name_value, a.job_id, a.id, 'application',
        'Hồ sơ ứng tuyển đã không hoạt động',
        'Hồ sơ ứng tuyển cho vị trí ' || (r.content ->> 'title') || ' tại ' || company_name_value
            || ' đã không hoạt động sau một thời gian không cập nhật trạng thái. Quyền truy cập CV đã bị thu hồi; mở lại hồ sơ để tiếp tục xem xét.',
        '/applications/' || a.id, paused_notice_time
    FROM applications a JOIN job_posting_revisions r ON r.id = a.submitted_revision_id
    WHERE a.id = app_paused_id
    ON CONFLICT (source_event_id) DO NOTHING;
END;
$$;

-- Curated Vietnamese Job Postings. Source listings are documented in catalogue-sources.md.
-- Company and job identifiers are separate from the templated search fixtures.
DO $$
DECLARE
    company_fixture RECORD;
    posting RECORD;
    staff_id_value BIGINT;
    owner_id_value BIGINT;
    company_id_value BIGINT;
    existing_owner_id BIGINT;
    job_id_value BIGINT;
    revision_id_value BIGINT;
    marker_count INTEGER;
    fixture_key TEXT;
    content_value JSONB;
    deadline_value TIMESTAMPTZ := now() + interval '30 days';
BEGIN
    SELECT id INTO STRICT staff_id_value FROM users WHERE username = 'demo_staff';
    FOR company_fixture IN SELECT * FROM (VALUES
        ('LUONG-BAC-MAY', 'demo_owner_luong_bac_may', 'Công ty TNHH Luồng Bạc Mây',
            'Thành phố Hồ Chí Minh, Việt Nam', 'Logistics',
            'Luồng Bạc Mây vận hành kho hoàn tất đơn hàng cho các cửa hàng trực tuyến. Đội kỹ thuật xây dựng công cụ kết nối đơn hàng với kho và theo dõi từng lần bàn giao.'),
        ('NHIP-LAM-VAN', 'demo_owner_nhip_lam_van', 'Công ty TNHH Kho vận Nhịp Lam Vân',
            'Đà Nẵng, Việt Nam', 'Logistics',
            'Nhịp Lam Vân điều phối kho trung chuyển và giao nhận cho các nhà phân phối miền Trung. Nhóm sản phẩm phát triển phần mềm quản lý lượt xe, kiện hàng và chứng từ.'),
        ('NEP-SANG-MOC', 'demo_owner_nep_sang_moc', 'Công ty TNHH Nếp Sáng Mộc',
            'Hà Nội, Việt Nam', 'Bán lẻ',
            'Nếp Sáng Mộc bán đồ gia dụng qua cửa hàng và kênh trực tuyến. Đội vận hành quản lý danh mục, chương trình giá và việc luân chuyển hàng giữa kho và các điểm bán.' || E'\n\nQuyền lợi\n' || 'Nhân viên được hỗ trợ bữa ăn trong ngày làm việc và có thể đăng ký các buổi học kiến thức sản phẩm.'),
        ('VAN-KIM-HOA', 'demo_owner_van_kim_hoa', 'Công ty TNHH Vân Kim Hòa',
            'Hải Phòng, Việt Nam', 'Sản xuất công nghiệp',
            'Vân Kim Hòa gia công chi tiết kim loại theo lô. Xưởng có nhóm lập kế hoạch, kho linh kiện và đội phần mềm theo dõi từng công đoạn.' || E'\n\nQuyền lợi\n' || 'Công ty phục vụ bữa ăn tại xưởng và tổ chức khám sức khỏe định kỳ cho nhân viên.'),
        ('BEP-MUA-LANH', 'demo_owner_bep_mua_lanh', 'Công ty TNHH Bếp Mùa Lành',
            'Thành phố Hồ Chí Minh, Việt Nam', 'Thực phẩm',
            'Bếp Mùa Lành chuẩn bị suất ăn theo đơn đặt trước cho văn phòng và trường học. Bếp trung tâm lập thực đơn theo tuần và ghi nhận nguyên liệu theo lô.'),
        ('PHU-SA-XANH', 'demo_owner_phu_sa_xanh', 'Công ty TNHH Phù Sa Xanh',
            'Cần Thơ, Việt Nam', 'Bán buôn nông sản',
            'Phù Sa Xanh thu mua và phân loại nông sản để giao cho cửa hàng và bếp ăn. Nhân viên tại điểm gom theo dõi mùa vụ, chất lượng và lịch giao theo tuyến.'),
        ('DEM-HO-PHACH', 'demo_owner_dem_ho_phach', 'Công ty TNHH Đêm Hổ Phách',
            'Huế, Việt Nam', 'Khách sạn',
            'Đêm Hổ Phách vận hành một khách sạn nhỏ phục vụ khách đi công tác và khách du lịch. Lễ tân, buồng phòng và nhà hàng phối hợp lịch đón khách mỗi ngày.' || E'\n\nQuyền lợi\n' || 'Nhân viên có bữa ăn giữa ca và được hỗ trợ giặt đồng phục.'),
        ('THAM-DA-LAM', 'demo_owner_tham_da_lam', 'Công ty TNHH Thềm Đá Lam',
            'Đà Nẵng, Việt Nam', 'Quản lý tòa nhà',
            'Thềm Đá Lam quản lý vận hành các tòa nhà văn phòng. Đội trực theo dõi yêu cầu của khách thuê, lịch bảo trì và chất lượng dịch vụ tại từng tòa.')
    ) AS fixtures(company_key, owner_username, company_name, location, industry, introduction)
    LOOP
        SELECT id INTO STRICT owner_id_value FROM users WHERE username = company_fixture.owner_username;
        SELECT id, owner_user_id INTO company_id_value, existing_owner_id
        FROM companies WHERE tax_code = 'GW-DEMO-CATALOGUE-' || company_fixture.company_key;

        IF NOT FOUND THEN
            INSERT INTO companies (name, tax_code, registration_certificate_url, email, verification_status,
                verified_by, verified_at, owner_user_id, content)
            VALUES (company_fixture.company_name, 'GW-DEMO-CATALOGUE-' || company_fixture.company_key,
                'https://example.invalid/guardwork-' || lower(company_fixture.company_key) || '.pdf',
                lower(company_fixture.company_key) || '@demo.guardwork.test',
                'VERIFIED', staff_id_value, now(), owner_id_value,
                jsonb_build_object('schemaVersion', 1, 'industry', company_fixture.industry,
                    'workAddress', company_fixture.location, 'introduction', company_fixture.introduction))
            RETURNING id INTO company_id_value;
            INSERT INTO company_memberships (company_id, user_id, role, status, joined_at)
            VALUES (company_id_value, owner_id_value, 'OWNER', 'ACTIVE', now());
        ELSIF existing_owner_id IS DISTINCT FROM owner_id_value THEN
            RAISE EXCEPTION 'Mock catalogue Company identifier collision for %; no data was seeded.',
                company_fixture.company_key;
        END IF;

        FOR posting IN SELECT * FROM (VALUES
            ('LUONG-BAC-MAY', 'JAVA', 'Lập trình viên Java backend — hệ thống đơn hàng',
                'Công nghệ thông tin', 'FULL_TIME', 'HYBRID', 2, 22000000, 32000000,
                E'Công việc\n' ||
                E'- Duy trì dịch vụ Java ghi nhận đơn hàng, nối API với hệ thống của đối tác và xử lý các lần đồng bộ bị lỗi.\n' ||
                E'- Đọc nhật ký vận hành và đo thời gian phản hồi để tìm phần xử lý chậm khi lượng đơn tăng.\n\n' ||
                E'Yêu cầu\n' ||
                E'- Có ít nhất hai năm lập trình Java và đã phát triển hoặc bảo trì ứng dụng dùng Spring.\n' ||
                E'- Đọc được tài liệu API và biết viết kiểm thử cho các thay đổi tích hợp.\n\n' ||
                E'Quyền lợi\n' ||
                E'- Được hỗ trợ học và thi chứng chỉ kỹ thuật phù hợp với công việc.\n' ||
                '- Có buổi đánh giá lương và trao đổi về hướng phát triển mỗi năm.'),
            ('LUONG-BAC-MAY', 'QA', 'Nhân viên kiểm thử phần mềm — cổng quản lý đơn hàng',
                'Công nghệ thông tin', 'FULL_TIME', 'HYBRID', 2, 13000000, 20000000,
                E'Công việc\n' ||
                E'- Chuyển yêu cầu về tạo, đổi và hủy đơn thành kịch bản kiểm thử trên web và API.\n' ||
                E'- Ghi rõ dữ liệu và các bước tái hiện lỗi, xác nhận bản sửa rồi chạy kiểm thử hồi quy trước khi phát hành.\n\n' ||
                E'Yêu cầu\n' ||
                E'- Đã kiểm thử thủ công ứng dụng web và biết gửi yêu cầu API bằng Postman hoặc công cụ tương đương.\n' ||
                E'- Biết trao đổi với nhóm phát triển khi tiêu chí nghiệm thu hoặc kết quả kiểm thử chưa rõ.\n\n' ||
                E'Quyền lợi\n' ||
                E'- Có khóa học nội bộ về thiết kế kịch bản và kiểm thử API.\n' ||
                '- Được tham gia từ lúc góp ý yêu cầu đến lúc kiểm tra bản phát hành, cùng nhóm sản phẩm và vận hành kho.'),
            ('LUONG-BAC-MAY', 'WAREHOUSE', 'Nhân viên điều phối kho — hoàn tất đơn hàng',
                'Logistics', 'FULL_TIME', 'ONSITE', 3, 11000000, 15000000,
                E'Công việc\n' ||
                E'- Chốt lịch nhập hàng và giờ lấy hàng hằng ngày với bộ phận cung ứng, đội kho và đơn vị vận chuyển.\n' ||
                E'- Đối chiếu mã hàng và số lượng giữa phiếu kho với dữ liệu trên hệ thống. Ghi nhận hàng lệch và theo dõi đến khi có kết quả xử lý.\n\n' ||
                E'Yêu cầu\n' ||
                E'- Đã làm công việc điều phối, kho hoặc kiểm kê hàng hóa.\n' ||
                E'- Dùng được Excel để tổng hợp số liệu và đọc được chứng từ nhập, xuất kho.\n\n' ||
                E'Quyền lợi\n' ||
                E'- Có phụ cấp ca và được cấp đồng phục làm việc tại kho.\n' ||
                '- Được hướng dẫn sử dụng phần mềm quản lý kho và thực hành đối soát trong các ca đầu.'),
            ('NHIP-LAM-VAN', 'JAVA', 'Trưởng nhóm Java backend — tích hợp kho vận',
                'Công nghệ thông tin', 'FULL_TIME', 'HYBRID', 1, 38000000, 52000000,
                E'Công việc\n' ||
                E'- Thiết kế dịch vụ Spring Boot và API REST để trao đổi trạng thái vận chuyển giữa kho, đối tác và ứng dụng nội bộ.\n' ||
                E'- Thống nhất cách xử lý khi một hệ thống ngừng phản hồi, rà soát thay đổi kiến trúc và hướng dẫn thành viên mới trong nhóm.\n\n' ||
                E'Yêu cầu\n' ||
                E'- Đã phụ trách thiết kế hoặc triển khai nhiều dịch vụ Java tích hợp qua API.\n' ||
                E'- Có kinh nghiệm rà soát mã và phân tích sự cố xuyên qua nhiều hệ thống.\n\n' ||
                E'Quyền lợi\n' ||
                '- Có ngân sách học về kiến trúc hệ thống và được xét điều chỉnh lương định kỳ.'),
            ('NHIP-LAM-VAN', 'QA', 'Thực tập sinh kiểm thử tự động — ứng dụng giao nhận',
                'Công nghệ thông tin', 'INTERNSHIP', 'ONSITE', 2, 5000000, 7000000,
                E'Công việc\n' ||
                E'- Cập nhật kịch bản Selenium cho các luồng đặt lịch xe và xác nhận bàn giao kiện trên trình duyệt.\n' ||
                E'- Chạy bộ kiểm thử, phân loại lỗi và ghi lại kết quả để nhóm có thể tái hiện.\n\n' ||
                E'Yêu cầu\n' ||
                E'- Đang học ngành công nghệ thông tin hoặc ngành gần, đọc được mã Java cơ bản và đã dùng Git.\n' ||
                E'- Ưu tiên ứng viên từng viết hoặc chạy kiểm thử tự động trên trình duyệt.\n\n' ||
                E'Quyền lợi\n' ||
                '- Có trợ cấp thực tập hằng tháng và hỗ trợ bữa trưa.'),
            ('NHIP-LAM-VAN', 'WAREHOUSE', 'Nhân viên điều phối kho — giao nhận tại bến',
                'Logistics', 'FULL_TIME', 'ONSITE', 2, 10000000, 14500000,
                E'Công việc\n' ||
                E'- Xếp lượt xe vào bến theo khung giờ nhận hàng và báo cho đội bốc xếp khi lịch thay đổi.\n' ||
                E'- Kiểm tra tình trạng kiện và số lượng lúc bàn giao, so với chứng từ và ghi nhận chênh lệch trước khi đóng ca.\n\n' ||
                E'Yêu cầu\n' ||
                E'- Có ít nhất một năm làm kho, kiểm soát giao nhận hoặc điều phối xe.\n' ||
                E'- Dùng được bảng tính để theo dõi lượt xe và trao đổi rõ với tài xế, bảo vệ và thủ kho.\n\n' ||
                E'Quyền lợi\n' ||
                E'- Được cấp đồng phục và trang bị bảo hộ khi làm việc tại bến.\n' ||
                '- Có buổi hướng dẫn về bàn giao giữa các ca và cách xử lý chênh lệch chứng từ.'),
            ('NEP-SANG-MOC', 'JAVA', 'Lập trình viên Java backend — giá bán và khuyến mãi',
                'Công nghệ thông tin', 'FULL_TIME', 'HYBRID', 2, 21000000, 31000000,
                E'Công việc\n' ||
                E'- Phát triển dịch vụ Spring Boot tính giá theo cửa hàng, kiểm tra điều kiện áp dụng phiếu ưu đãi và đồng bộ giá với quầy thu ngân. Theo dõi lỗi khi nhiều chương trình chạy cùng lúc.\n\n' ||
                E'Yêu cầu\n' ||
                '- Có ít nhất hai năm làm Java, viết được kiểm thử tích hợp và từng làm việc với API của hệ thống khác.'),
            ('NEP-SANG-MOC', 'QA', 'Nhân viên kiểm thử phần mềm — giỏ hàng và đổi trả',
                'Công nghệ thông tin', 'FULL_TIME', 'HYBRID', 2, 13000000, 19000000,
                E'Công việc\n' ||
                E'- Thử các luồng thêm hàng, áp dụng mã giảm giá và trả một phần đơn trên web. Lưu dữ liệu đơn và bước thực hiện để nhóm kỹ thuật tái hiện lỗi, rồi kiểm tra lại bản sửa trước khi phát hành.\n\n' ||
                E'Yêu cầu\n' ||
                '- Đã kiểm thử ứng dụng web, dùng được Postman để kiểm tra API và biết thiết kế ca kiểm thử cho giá trị biên.'),
            ('NEP-SANG-MOC', 'WAREHOUSE', 'Nhân viên điều phối kho — bổ sung hàng cửa hàng',
                'Logistics', 'FULL_TIME', 'ONSITE', 2, 11000000, 15000000,
                E'Công việc\n' ||
                E'- Xếp lịch nhận hàng và phát danh sách soạn hàng theo chuyến bổ sung cho từng điểm bán. Cập nhật các đợt giao thiếu lên hệ thống kho trước khi gửi báo cáo cuối ngày.\n\n' ||
                E'Yêu cầu\n' ||
                '- Đọc được thông báo giao hàng và phiếu xuất kho, biết lọc và đối chiếu số liệu trên Excel. Ưu tiên từng thao tác trên hệ thống quản lý kho.'),
            ('NEP-SANG-MOC', 'STORE-LEAD', 'Cửa hàng trưởng — đồ gia dụng',
                'Bán lẻ', 'FULL_TIME', 'ONSITE', 1, 13000000, 20000000,
                E'Công việc\n' ||
                E'- Chia ca theo lượng khách, xem doanh số theo nhóm hàng và cùng nhân viên chỉnh lại khu trưng bày sau mỗi chương trình giá. Báo các mặt hàng sắp hết cho nhóm bổ sung hàng.\n\n' ||
                E'Yêu cầu\n' ||
                '- Có kinh nghiệm phụ trách cửa hàng hoặc ca bán lẻ. Biết đọc báo cáo doanh số và kèm nhân viên mới tại quầy.'),
            ('NEP-SANG-MOC', 'CASHIER-LEAD', 'Tổ trưởng thu ngân — cửa hàng đồ gia dụng',
                'Bán lẻ', 'FULL_TIME', 'ONSITE', 1, 11000000, 16000000,
                E'Công việc\n' ||
                E'- Bố trí quầy trong giờ đông khách, hướng dẫn thao tác hủy giao dịch và theo dõi tiền giao ca. Kiểm tra cùng nhân viên khi số tiền trên hệ thống lệch với số thực nhận.\n\n' ||
                E'Yêu cầu\n' ||
                '- Đã làm thu ngân bán lẻ và từng hỗ trợ bàn giao ca. Giao tiếp bình tĩnh khi khách cần tra soát thanh toán.'),
            ('NEP-SANG-MOC', 'MERCHANDISING', 'Trưởng nhóm ngành hàng gia dụng',
                'Bán lẻ', 'FULL_TIME', 'ONSITE', 1, 12000000, 17000000,
                E'Công việc\n' ||
                E'- Theo dõi hàng bày trên kệ, đặt bổ sung trước cuối tuần và thay nhãn giá theo lịch ưu đãi. Phối hợp với quầy dịch vụ khi khách phản ánh về giá hoặc thông tin sản phẩm.\n\n' ||
                E'Yêu cầu\n' ||
                '- Có ít nhất một năm làm việc ở cửa hàng bán lẻ. Đọc được bảng tồn và biết kiểm tra thông tin nhãn trước khi đưa hàng lên kệ.'),
            ('VAN-KIM-HOA', 'JAVA', 'Kỹ sư Java backend — theo dõi lệnh sản xuất',
                'Công nghệ thông tin', 'FULL_TIME', 'HYBRID', 2, 25000000, 36000000,
                E'Công việc\n' ||
                E'- Viết API Java và Spring Boot để nhận kết quả từng công đoạn từ xưởng. Thiết kế dữ liệu PostgreSQL để tra lịch sử lệnh, xử lý sự kiện đến lại và kiểm tra độ trễ khi kết ca.\n\n' ||
                E'Yêu cầu\n' ||
                '- Có kinh nghiệm phát triển dịch vụ Java và thiết kế bảng quan hệ. Biết dùng hàng đợi sự kiện hoặc đã làm việc với Kafka.'),
            ('VAN-KIM-HOA', 'QA', 'Kỹ sư kiểm thử phần mềm — bảng theo dõi xưởng',
                'Công nghệ thông tin', 'FULL_TIME', 'ONSITE', 1, 18000000, 27000000,
                E'Công việc\n' ||
                E'- Kiểm thử cập nhật sản lượng, đổi ca và giao lại lệnh trên bảng theo dõi xưởng. Chuyển các ca lặp lại thành kịch bản tự động và lưu kết quả chạy cùng bản dựng.\n\n' ||
                E'Yêu cầu\n' ||
                E'- Đã viết bộ kiểm thử hồi quy cho ứng dụng web và biết đọc kết quả chạy trong pipeline. Dùng được một công cụ như Playwright hoặc Selenium.\n\n' ||
                E'Quyền lợi\n' ||
                '- Có máy quét và thiết bị thử riêng để dựng tình huống tại bàn kiểm thử.'),
            ('VAN-KIM-HOA', 'WAREHOUSE', 'Nhân viên điều phối kho — thành phẩm cơ khí',
                'Logistics', 'FULL_TIME', 'ONSITE', 2, 12000000, 17000000,
                E'Công việc\n' ||
                E'- Chốt lịch nhập thành phẩm từ xưởng và lịch giao theo lệnh xuất. Ghi vị trí pallet, đối chiếu số đếm thực tế với dữ liệu ERP và lập biên bản khi lệch mã lô.\n\n' ||
                E'Yêu cầu\n' ||
                '- Từng theo dõi kho thành phẩm hoặc linh kiện. Dùng được bảng tính và đã nhập chứng từ trên ERP hoặc phần mềm kho.'),
            ('VAN-KIM-HOA', 'PRODUCTION-ENGINEER', 'Kỹ sư sản xuất — gia công chi tiết kim loại',
                'Sản xuất công nghiệp', 'FULL_TIME', 'ONSITE', 2, 17000000, 25000000,
                E'Công việc\n' ||
                E'- Đo thời gian từng công đoạn, đề xuất chỉnh vị trí đồ gá và theo dõi lô chạy thử. Cùng tổ sản xuất phân tích nguyên nhân khi sai kích thước lặp lại trên nhiều lô.\n\n' ||
                E'Yêu cầu\n' ||
                '- Học cơ khí hoặc kỹ thuật sản xuất, đọc được bản vẽ và đã tham gia cải tiến công đoạn tại xưởng.'),
            ('VAN-KIM-HOA', 'PRODUCTION-LEAD', 'Tổ trưởng sản xuất — chuyền hoàn thiện',
                'Sản xuất công nghiệp', 'FULL_TIME', 'ONSITE', 1, 14000000, 21000000,
                E'Công việc\n' ||
                E'- Chia người theo công đoạn dựa trên kế hoạch trong ca, theo dõi sản lượng đạt và hàng cần làm lại. Ghi rõ việc còn dở và nguyên nhân chậm để ca sau tiếp tục.\n\n' ||
                E'Yêu cầu\n' ||
                '- Từng phụ trách một tổ sản xuất hoặc nhóm vận hành theo ca. Biết đọc kế hoạch, hướng dẫn thao tác và tổng hợp số liệu bàn giao.'),
            ('VAN-KIM-HOA', 'MAINTENANCE', 'Kỹ thuật viên bảo trì — thiết bị xưởng',
                'Sản xuất công nghiệp', 'FULL_TIME', 'ONSITE', 2, 12000000, 18000000,
                E'Công việc\n' ||
                E'- Thực hiện lịch vệ sinh và thay vật tư cho thiết bị xưởng, kiểm tra nguyên nhân khi máy dừng và ghi nhật ký từng lần sửa. Báo cho tổ trưởng trước khi đưa thiết bị trở lại ca.\n\n' ||
                E'Yêu cầu\n' ||
                E'- Có đào tạo nghề cơ khí hoặc điện công nghiệp. Đọc được hướng dẫn bảo trì và biết làm việc theo quy trình an toàn của xưởng.\n\n' ||
                E'Quyền lợi\n' ||
                '- Có bộ dụng cụ cá nhân và được hướng dẫn thực hành trên các dòng máy đang dùng.'),
            ('BEP-MUA-LANH', 'JAVA', 'Lập trình viên Java backend — kế hoạch suất ăn',
                'Công nghệ thông tin', 'FULL_TIME', 'HYBRID', 1, 20000000, 29000000,
                E'Công việc\n' ||
                E'- Bổ sung chức năng tổng hợp suất ăn theo cơ sở và khóa số lượng trước giờ chuẩn bị. Đọc yêu cầu nghiệp vụ, viết kiểm thử cho lượng đặt thay đổi và hỗ trợ triển khai dịch vụ Spring Boot.\n\n' ||
                E'Yêu cầu\n' ||
                '- Đã phát triển ứng dụng Java backend với Spring Boot. Biết đọc nhật ký triển khai và sử dụng Git để rà soát thay đổi.'),
            ('BEP-MUA-LANH', 'QA', 'Nhân viên kiểm thử phần mềm — thực đơn và đặt suất',
                'Công nghệ thông tin', 'FULL_TIME', 'HYBRID', 1, 14000000, 22000000,
                E'Công việc\n' ||
                E'- Kiểm thử việc đổi món, chốt số suất và hiển thị thành phần gây dị ứng giữa ứng dụng đặt suất và bảng tổng hợp tại bếp. Chạy hồi quy API khi sửa quy tắc chốt đơn.\n\n' ||
                E'Yêu cầu\n' ||
                '- Từng kiểm thử cả giao diện và API. Dùng được Postman và biết viết một số ca tự động bằng Java hoặc JavaScript.'),
            ('BEP-MUA-LANH', 'WAREHOUSE', 'Điều phối viên kho — nguyên liệu bếp trung tâm',
                'Logistics', 'FULL_TIME', 'ONSITE', 2, 11000000, 16000000,
                E'Công việc\n' ||
                E'- Chia khung nhận hàng theo kế hoạch nấu, phân công kiểm lô và hạn dùng, rồi xác nhận các đợt bàn giao nguyên liệu cho từng ca bếp. Tổng hợp hàng hỏng hoặc phải trả cuối ca.\n\n' ||
                E'Yêu cầu\n' ||
                E'- Đã điều phối ca tại kho hoặc bếp trung tâm. Biết đọc phiếu nhập xuất và đối soát chênh lệch theo lô.\n\n' ||
                E'Quyền lợi\n' ||
                '- Được cấp áo giữ ấm và găng phù hợp khi vào khu bảo quản lạnh.'),
            ('BEP-MUA-LANH', 'FOOD-QC', 'Nhân viên kiểm soát chất lượng — đóng gói suất ăn',
                'Thực phẩm', 'FULL_TIME', 'ONSITE', 2, 10000000, 15000000,
                E'Công việc\n' ||
                E'- Đo nhiệt độ, kiểm tra khối lượng mẫu và độ kín của hộp tại bàn đóng gói. Tách mẻ sai tiêu chí, ghi lại mã lô và thông báo cho người phụ trách trước khi xuất bếp.\n\n' ||
                E'Yêu cầu\n' ||
                '- Học công nghệ thực phẩm hoặc có kinh nghiệm kiểm tra chất lượng tại dây chuyền. Biết lấy mẫu và ghi phiếu kiểm tra theo ca.'),
            ('BEP-MUA-LANH', 'PACKAGING-DESIGN', 'Nhân viên thiết kế nhãn và bao bì thực phẩm',
                'Thực phẩm', 'FULL_TIME', 'HYBRID', 1, 12000000, 18000000,
                E'Công việc\n' ||
                E'- Dàn trang nhãn hộp cho từng nhóm suất ăn, chừa đủ chỗ cho thành phần và hướng dẫn bảo quản. So bản in thử với thiết kế đã duyệt trước khi đặt in theo lô.\n\n' ||
                E'Yêu cầu\n' ||
                '- Dùng được Illustrator hoặc phần mềm thiết kế tương đương. Có sản phẩm mẫu thể hiện cách chuẩn bị tệp in và bố trí thông tin trên nhãn.'),
            ('BEP-MUA-LANH', 'UTILITY-TECH', 'Kỹ thuật viên điện nước — bếp trung tâm',
                'Thực phẩm', 'CONTRACT', 'ONSITE', 1, 11000000, 16000000,
                E'Công việc\n' ||
                E'- Ghi chỉ số điện nước, kiểm tra tình trạng máy bơm và thiết bị làm lạnh theo lịch. Chuyển các lỗi cần dừng hệ thống cho người phụ trách và cập nhật sổ bàn giao ca.\n\n' ||
                E'Yêu cầu\n' ||
                '- Tốt nghiệp nghề điện, điện lạnh hoặc cơ điện. Chấp nhận ứng viên mới tốt nghiệp đã thực hành đọc sơ đồ và ghi biên bản kiểm tra.'),
            ('PHU-SA-XANH', 'JAVA', 'Kỹ sư Java backend — truy xuất lô nông sản',
                'Công nghệ thông tin', 'FULL_TIME', 'HYBRID', 2, 23000000, 34000000,
                E'Công việc\n' ||
                E'- Thiết kế API Spring Boot liên kết phiếu cân, mã lô và đơn giao. Phối hợp với đối tác cân điện tử để kiểm soát dữ liệu nhập lại và rà soát thay đổi tích hợp trong nhóm.\n\n' ||
                E'Yêu cầu\n' ||
                '- Có kinh nghiệm thiết kế REST API bằng Java và đã tích hợp ít nhất một hệ thống ngoài. Đọc được nhật ký để phân biệt lỗi dịch vụ với lỗi dữ liệu đầu vào.'),
            ('PHU-SA-XANH', 'QA', 'Thực tập sinh kiểm thử phần mềm — cổng truy xuất',
                'Công nghệ thông tin', 'INTERNSHIP', 'ONSITE', 2, 5000000, 7000000,
                E'Công việc\n' ||
                E'- Dùng Selenium kiểm tra tra cứu bằng mã lô và tải bảng kê lô hợp lệ. Ghi dữ liệu thử, kết quả mong đợi và các bước lặp lại khi phát hiện lỗi.\n\n' ||
                E'Yêu cầu\n' ||
                E'- Đang học ngành công nghệ thông tin hoặc tương đương, đọc được Java cơ bản và đã dùng Git cho bài tập hoặc dự án.\n\n' ||
                E'Quyền lợi\n' ||
                '- Có trợ cấp thực tập và một buổi góp ý kịch bản với người hướng dẫn mỗi tuần.'),
            ('PHU-SA-XANH', 'WAREHOUSE', 'Nhân viên điều phối kho — điểm gom nông sản',
                'Logistics', 'FULL_TIME', 'ONSITE', 2, 10000000, 15000000,
                E'Công việc\n' ||
                E'- Xếp lượt nhận theo tuyến thu mua, cập nhật nhập xuất theo lô và hạn bảo quản trên hệ thống kho. So lại phiếu cân với số lượng thực giao và chuyển lô có chênh lệch cho đội phân loại.\n\n' ||
                E'Yêu cầu\n' ||
                '- Đã ghi nhận hàng nhập xuất bằng WMS hoặc phần mềm tương đương. Biết đối chiếu bảng kê và liên hệ các nhóm kho khi chứng từ chưa khớp.'),
            ('PHU-SA-XANH', 'PROCUREMENT', 'Nhân viên thu mua — rau củ theo mùa',
                'Bán buôn nông sản', 'FULL_TIME', 'ONSITE', 2, 11000000, 17000000,
                E'Công việc\n' ||
                E'- Cập nhật giá tại các điểm gom, hỏi sản lượng có thể giao theo tuần và hẹn lại lịch khi thời tiết làm thay đổi vụ thu hoạch. Đối chiếu phiếu cân với thỏa thuận mua trước khi chuyển thanh toán.\n\n' ||
                E'Yêu cầu\n' ||
                '- Từng làm thu mua, thương mại hoặc công việc liên quan đến nông sản. Dùng được bảng tính và có thể trao đổi trực tiếp với nhà cung cấp.'),
            ('PHU-SA-XANH', 'FIELD-SALES', 'Nhân viên kinh doanh thị trường — nông sản bán buôn',
                'Bán buôn nông sản', 'FULL_TIME', 'ONSITE', 3, 10000000, 16000000,
                E'Công việc\n' ||
                E'- Ghé các cửa hàng thực phẩm theo tuyến để chào hàng theo mùa, giải thích quy cách đóng gói và ghi nhu cầu giao cố định. Theo dõi đơn đầu tiên để xử lý phản ánh về chất lượng và độ chín.\n\n' ||
                E'Yêu cầu\n' ||
                '- Đã tư vấn hoặc bán hàng trực tiếp. Biết ghi lại nhu cầu khách, lập lịch đi tuyến và trao đổi điều kiện giao nhận.'),
            ('PHU-SA-XANH', 'PRODUCE-QC', 'Nhân viên kiểm soát chất lượng — lô nông sản đầu vào',
                'Bán buôn nông sản', 'FULL_TIME', 'ONSITE', 2, 11000000, 16000000,
                E'Công việc\n' ||
                E'- Kiểm tra nguồn gốc trên phiếu giao, đo nhiệt độ hàng cần bảo quản lạnh và lấy mẫu theo từng lô. Ghi nhận lô dập hoặc không đạt quy cách để đội kho xử lý riêng.\n\n' ||
                E'Yêu cầu\n' ||
                '- Học nông học, công nghệ thực phẩm hoặc đã làm kiểm tra chất lượng hàng tươi. Biết lấy mẫu và ghi nhận mã lô rõ ràng.'),
            ('DEM-HO-PHACH', 'HOUSEKEEPING', 'Nhân viên buồng phòng khách sạn',
                'Khách sạn', 'FULL_TIME', 'ONSITE', 3, 8000000, 11000000,
                E'Công việc\n' ||
                E'- Dọn phòng theo danh sách bàn giao, thay đồ vải và kiểm tra vật dụng trước khi báo phòng sẵn sàng. Ghi lại thiết bị hỏng hoặc đồ khách để quên theo quy trình của khách sạn.\n\n' ||
                E'Yêu cầu\n' ||
                '- Có thể làm theo ca và kiểm tra kỹ từng hạng mục. Ưu tiên đã làm buồng phòng hoặc dịch vụ vệ sinh tại cơ sở lưu trú.'),
            ('DEM-HO-PHACH', 'BARTENDER', 'Nhân viên pha chế — quầy khách sạn',
                'Khách sạn', 'PART_TIME', 'ONSITE', 2, 5000000, 8000000,
                E'Công việc\n' ||
                E'- Chuẩn bị đồ uống theo phiếu gọi món, bổ sung nguyên liệu cho quầy và kiểm số chai trước khi giao ca. Báo món tạm hết cho nhân viên phục vụ để tránh nhận nhầm đơn.\n\n' ||
                E'Yêu cầu\n' ||
                '- Biết pha chế cơ bản, giữ quầy gọn sạch và trao đổi được với khách về thành phần đồ uống. Có thể làm ca tối.'),
            ('DEM-HO-PHACH', 'COOK', 'Bếp phó tổ món nóng — nhà hàng khách sạn',
                'Khách sạn', 'FULL_TIME', 'ONSITE', 1, 13000000, 19000000,
                E'Công việc\n' ||
                E'- Chuẩn bị món nóng cho bữa sáng, chia việc sơ chế trong tổ và kiểm tra món trước khi đưa ra quầy. Ghi nhiệt độ giữ nóng và bàn giao nguyên liệu còn dùng được sau ca.\n\n' ||
                E'Yêu cầu\n' ||
                '- Có kinh nghiệm bếp nóng, biết chia lượng theo số khách và áp dụng quy trình vệ sinh thực phẩm.'),
            ('DEM-HO-PHACH', 'GUEST-RELATIONS', 'Nhân viên quan hệ khách hàng — lưu trú',
                'Khách sạn', 'FULL_TIME', 'ONSITE', 2, 10000000, 15000000,
                E'Công việc\n' ||
                E'- Đón khách đến sớm, ghi yêu cầu đặc biệt và phối hợp với lễ tân, buồng phòng để xác nhận thời điểm nhận phòng. Theo dõi phản ánh của khách đến khi có kết quả để thông báo lại.\n\n' ||
                E'Yêu cầu\n' ||
                '- Đã làm lễ tân hoặc dịch vụ khách hàng. Giao tiếp được bằng tiếng Anh trong các tình huống lưu trú thường gặp.'),
            ('DEM-HO-PHACH', 'RESERVATIONS', 'Nhân viên đặt phòng — khách lẻ và đoàn',
                'Khách sạn', 'FULL_TIME', 'ONSITE', 1, 10000000, 15000000,
                E'Công việc\n' ||
                E'- Xử lý yêu cầu đặt và đổi ngày, kiểm số phòng còn trống theo hạng và gửi thông tin đoàn cho bộ phận lễ tân. So lại danh sách khách với xác nhận của đơn vị đặt trước ngày đến.\n\n' ||
                E'Yêu cầu\n' ||
                '- Từng xử lý đặt phòng hoặc tư vấn dịch vụ lưu trú. Dùng được bảng tính và chú ý điều kiện giá, đổi hoặc hủy.'),
            ('THAM-DA-LAM', 'BUILDING-MANAGER', 'Quản lý vận hành tòa nhà văn phòng',
                'Quản lý tòa nhà', 'FULL_TIME', 'ONSITE', 1, 23000000, 33000000,
                E'Công việc\n' ||
                E'- Lập kế hoạch vận hành theo tháng, làm việc với đơn vị vệ sinh và bảo trì, kiểm tra lịch xử lý phản ánh của khách thuê. Tổ chức phổ biến quy trình an toàn cho đội trực khi đổi ca hoặc đổi nhà thầu.\n\n' ||
                E'Yêu cầu\n' ||
                '- Có ít nhất ba năm phụ trách vận hành tòa nhà hoặc cơ sở tương đương. Biết theo dõi chất lượng dịch vụ và tổng hợp chi phí.'),
            ('THAM-DA-LAM', 'BUILDING-TECH', 'Kỹ thuật viên tòa nhà — ca vận hành',
                'Quản lý tòa nhà', 'FULL_TIME', 'ONSITE', 2, 11000000, 16000000,
                E'Công việc\n' ||
                E'- Đi kiểm tra thiết bị theo tuyến, ghi chỉ số và xử lý yêu cầu đơn giản về điện nước từ khách thuê. Bàn giao các sự cố cần chuyên môn cao cùng hiện trạng và thời điểm phát sinh.\n\n' ||
                E'Yêu cầu\n' ||
                E'- Có bằng nghề điện hoặc cơ điện. Đọc được sơ đồ cơ bản và có thể tham gia lịch trực luân phiên.\n\n' ||
                E'Quyền lợi\n' ||
                '- Có phụ cấp cho ca trực đêm và được cấp dụng cụ cá nhân theo công việc.'),
            ('THAM-DA-LAM', 'LOBBY-RECEPTION', 'Nhân viên lễ tân sảnh — tòa nhà văn phòng',
                'Quản lý tòa nhà', 'FULL_TIME', 'ONSITE', 2, 9000000, 13000000,
                E'Công việc\n' ||
                E'- Tiếp nhận khách đến làm việc, liên hệ đơn vị thuê xác nhận lịch và chuyển yêu cầu về thẻ ra vào cho đội phụ trách. Theo dõi phiếu dịch vụ còn chờ và cập nhật cho khách thuê.\n\n' ||
                E'Yêu cầu\n' ||
                '- Dùng được công cụ văn phòng, giao tiếp rõ ràng và có khả năng ghi chép yêu cầu theo ca. Ưu tiên từng làm lễ tân hoặc chăm sóc khách hàng.'),
            ('THAM-DA-LAM', 'CLEANING-LEAD', 'Giám sát vệ sinh — khu vực chung tòa nhà',
                'Quản lý tòa nhà', 'FULL_TIME', 'ONSITE', 1, 11000000, 16000000,
                E'Công việc\n' ||
                E'- Phân công tuyến vệ sinh cho các tầng, kiểm tra kết quả sau giờ cao điểm và hướng dẫn nhân viên xử lý khu vực có nhiều người qua lại. Ghi vật tư thiếu để kịp bổ sung cho ca sau.\n\n' ||
                E'Yêu cầu\n' ||
                '- Có ít nhất hai năm làm dịch vụ vệ sinh, đã hướng dẫn người mới hoặc thay ca trưởng. Biết kiểm tra chất lượng bằng danh mục công việc.'),
            ('THAM-DA-LAM', 'BUILDING-ENGINEER', 'Kỹ sư xây dựng — bảo trì công trình đang khai thác',
                'Quản lý tòa nhà', 'FULL_TIME', 'ONSITE', 1, 19000000, 28000000,
                E'Công việc\n' ||
                E'- Khảo sát hạng mục xuống cấp, lập kế hoạch sửa theo mức độ ảnh hưởng đến khách thuê và theo dõi nhà thầu. Đối chiếu khối lượng khi nghiệm thu và lưu lịch bảo hành.\n\n' ||
                E'Yêu cầu\n' ||
                '- Tốt nghiệp ngành xây dựng hoặc tương đương, đọc được bản vẽ và từng giám sát sửa chữa hoặc nghiệm thu công trình.')
        ) AS fixtures(company_key, role_key, title, industry, employment_type, work_arrangement,
            headcount, salary_min, salary_max, description)
        WHERE fixtures.company_key = company_fixture.company_key
        LOOP
            fixture_key := 'CATALOGUE-' || company_fixture.company_key || '-' || posting.role_key;
            SELECT count(*), min(e.job_id) INTO marker_count, job_id_value
            FROM job_audit_events e
            WHERE e.event_type = 'JOB_CREATED' AND e.facts ->> 'developmentFixture' = fixture_key;

            IF marker_count > 1 OR (marker_count = 1 AND NOT EXISTS (
                SELECT 1 FROM job_postings j WHERE j.id = job_id_value
                    AND j.company_id = company_id_value AND j.creator_user_id = owner_id_value
            )) THEN
                RAISE EXCEPTION 'Mock catalogue Job Posting identifier collision for %; no data was seeded.', fixture_key;
            END IF;
            IF marker_count = 1 THEN CONTINUE; END IF;

            -- Only create missing postings for eligible actors and Companies. Never restore
            -- an Owner membership or remove a restriction as part of a rerun.
            IF NOT EXISTS (SELECT 1 FROM companies c WHERE c.id = company_id_value
                    AND c.verification_status = 'VERIFIED' AND NOT c.is_banned)
              OR NOT EXISTS (SELECT 1 FROM users u WHERE u.id = owner_id_value
                    AND u.role = 'USER' AND u.status = 'ACTIVE' AND u.email_verified)
              OR NOT EXISTS (SELECT 1 FROM users u WHERE u.id = staff_id_value
                    AND u.role = 'STAFF' AND u.status = 'ACTIVE')
              OR NOT EXISTS (SELECT 1 FROM company_memberships m WHERE m.company_id = company_id_value
                    AND m.user_id = owner_id_value AND m.role = 'OWNER' AND m.status = 'ACTIVE') THEN
                RAISE EXCEPTION 'Mock catalogue Job Posting % needs an eligible Owner, Staff and Company; existing state was preserved.',
                    fixture_key;
            END IF;

            content_value := jsonb_build_object(
                'title', posting.title,
                'description', posting.description,
                'industry', posting.industry, 'employmentType', posting.employment_type,
                'workArrangement', posting.work_arrangement, 'location', company_fixture.location,
                'deadline', to_char(deadline_value AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
                'headcount', posting.headcount,
                'compensation', jsonb_build_object('disclosed', true, 'minimum', posting.salary_min,
                    'maximum', posting.salary_max, 'currency', 'VND', 'payPeriod', 'MONTH')
            );

            INSERT INTO job_postings(company_id, creator_user_id, status, owner_responsible, created_at, updated_at)
            VALUES (company_id_value, owner_id_value, 'DRAFT', true, now(), now())
            RETURNING id INTO job_id_value;
            INSERT INTO job_posting_revisions(job_id, revision_number, content, state, creator_user_id,
                submitter_user_id, submitted_at, reviewer_user_id, decided_at, version, created_at)
            VALUES (job_id_value, 1, content_value, 'APPROVED', owner_id_value, owner_id_value,
                now(), staff_id_value, now(), 2, now())
            RETURNING id INTO revision_id_value;
            UPDATE job_postings SET status = 'PUBLISHED', published_revision_id = revision_id_value,
                approved_deadline = deadline_value, version = 2, updated_at = now()
            WHERE id = job_id_value;
            INSERT INTO job_audit_events(company_id, job_id, revision_id, actor_user_id, event_type, created_at, facts)
            VALUES (company_id_value, job_id_value, revision_id_value, owner_id_value, 'JOB_CREATED', now(),
                jsonb_build_object('ownerResponsible', true, 'developmentFixture', fixture_key));
        END LOOP;
    END LOOP;
END;
$$;

-- GW-125 read fixtures for reference Candidate C-01 and source CV CV-01.
-- The storage key is synthetic. The file-backed smoke test registers its own PDF.
DO $$
DECLARE
    candidate_id_value CONSTANT UUID := 'a1250000-0000-4000-8000-000000000001';
    cv_id_value CONSTANT UUID := 'a1250000-0000-4000-8000-000000000002';
    candidate_username CONSTANT TEXT := 'demo_gw125_candidate_01';
    candidate_email CONSTANT TEXT := 'candidate01@demo.guardwork.test';
    candidate_phone CONSTANT TEXT := '0900000125';
    cv_key CONSTANT TEXT := 'candidates/' || candidate_id_value || '/cvs/dev-seed-gw125-cv-01';
    company companies%ROWTYPE;
    source_cv candidate_cvs%ROWTYPE;
    job job_postings%ROWTYPE;
    revision job_posting_revisions%ROWTYPE;
    fixture RECORD;
    existing_app applications%ROWTYPE;
    candidate_user_id BIGINT;
    marker_count INTEGER;
    marker_actor_id BIGINT;
    job_id_value BIGINT;
    applied_at_value TIMESTAMPTZ;
    status_changed_at_value TIMESTAMPTZ;
    review_actor_id BIGINT;
    already_seeded BOOLEAN;
BEGIN
    SELECT p.user_id INTO candidate_user_id FROM candidate_profiles p WHERE p.id = candidate_id_value;
    already_seeded := FOUND;

    IF already_seeded THEN
        IF NOT EXISTS (
            SELECT 1 FROM candidate_cvs cv
            WHERE cv.id = cv_id_value AND cv.candidate_id = candidate_id_value AND cv.public_id = cv_key
        ) THEN
            RAISE EXCEPTION 'GW-125 Candidate or CV identifier collision (C-01 / CV-01).';
        END IF;
    ELSE
        IF EXISTS (SELECT 1 FROM candidate_cvs WHERE id = cv_id_value OR public_id = cv_key) THEN
            RAISE EXCEPTION 'GW-125 CV identifier collision (CV-01).';
        END IF;
        BEGIN
            -- Same public demo password as the rest of the seed.
            INSERT INTO users (username, email, first_name, last_name, password, role, status, email_verified)
            VALUES (candidate_username, candidate_email, 'Lý', 'Minh Khôi',
                '$2a$10$.Sw9NzCJH98UmXsd3ep4punGVyL7FwuBWXWykQDXbDi7wTSj3SK/S', 'USER', 'ACTIVE', true)
            RETURNING id INTO candidate_user_id;
        EXCEPTION WHEN unique_violation THEN
            RAISE EXCEPTION 'GW-125 account identifier collision (%).', candidate_username;
        END;
        INSERT INTO candidate_profiles (id, user_id, skills, is_public)
        VALUES (candidate_id_value, candidate_user_id, '["Java","SQL","Spring Boot","PostgreSQL","JUnit"]', false);
        INSERT INTO candidate_cvs (id, candidate_id, file_name, file_size, content_type, public_id,
            is_default, created_at, updated_at)
        VALUES (cv_id_value, candidate_id_value, 'demo-candidate-01.pdf', 204800, 'application/pdf', cv_key,
            true, now(), now())
        RETURNING * INTO source_cv;
    END IF;

    SELECT * INTO STRICT company FROM companies WHERE tax_code = 'GW-DEMO-LOCAL-001' FOR UPDATE;
    FOR fixture IN
        SELECT * FROM (VALUES
            ('GW125-JAVA-BACKEND-01', 'a1250000-0000-4000-8000-000000000101'::UUID, false),
            ('GW125-JAVA-BACKEND-02', 'a1250000-0000-4000-8000-000000000102'::UUID, true)
        ) AS fixtures(marker, application_id, reviewed)
    LOOP
        SELECT count(*), max(e.job_id), max(e.actor_user_id)
        INTO marker_count, job_id_value, marker_actor_id
        FROM job_audit_events e WHERE e.event_type = 'JOB_CREATED'
          AND e.facts ->> 'developmentFixture' = fixture.marker;
        SELECT * INTO job FROM job_postings WHERE id = job_id_value AND company_id = company.id FOR UPDATE;
        IF marker_count <> 1 OR NOT FOUND
            OR job.creator_user_id IS DISTINCT FROM company.owner_user_id
            OR marker_actor_id IS DISTINCT FROM job.creator_user_id THEN
            RAISE EXCEPTION 'GW-125 Job Posting identifier collision or missing marker (%).', fixture.marker;
        END IF;

        SELECT * INTO existing_app FROM applications WHERE id = fixture.application_id;
        IF already_seeded THEN
            -- Current posting and Application states may have changed since import.
            IF NOT FOUND OR existing_app.candidate_id <> candidate_id_value
                OR existing_app.job_id <> job.id OR existing_app.company_id <> company.id
                OR NOT EXISTS (
                    SELECT 1 FROM application_snapshots s WHERE s.application_id = fixture.application_id
                      AND s.source_cv_id = cv_id_value AND s.cv_storage_key = cv_key
                )
                OR NOT EXISTS (
                    SELECT 1 FROM application_status_history h WHERE h.application_id = fixture.application_id
                      AND h.from_status IS NULL AND h.to_status = 'SUBMITTED'
                      AND h.actor_user_id = candidate_user_id AND h.occurred_at = existing_app.applied_at
                ) THEN
                RAISE EXCEPTION 'GW-125 Application identifier collision or incomplete fixture (%, %).',
                    fixture.application_id, fixture.marker;
            END IF;
            CONTINUE;
        END IF;
        IF FOUND OR EXISTS (SELECT 1 FROM applications a WHERE a.candidate_id = candidate_id_value AND a.job_id = job.id) THEN
            RAISE EXCEPTION 'GW-125 Application identifier collision (%, %).', fixture.application_id, fixture.marker;
        END IF;

        SELECT * INTO revision FROM job_posting_revisions
        WHERE id = job.published_revision_id AND job_id = job.id AND state = 'APPROVED';
        applied_at_value := clock_timestamp();
        IF NOT FOUND OR job.status <> 'PUBLISHED' OR job.staff_suspended
            OR company.verification_status <> 'VERIFIED' OR company.is_banned
            OR revision.decided_at IS NULL OR job.approved_deadline IS NULL
            OR applied_at_value < greatest(job.created_at, revision.decided_at)
            OR applied_at_value >= job.approved_deadline THEN
            RAISE EXCEPTION 'GW-125 Job Posting % is ineligible for a new Application.', fixture.marker;
        END IF;

        status_changed_at_value := applied_at_value;
        IF fixture.reviewed THEN
            SELECT u.id INTO review_actor_id
            FROM company_memberships m JOIN users u ON u.id = m.user_id
            WHERE m.company_id = company.id AND m.user_id = company.owner_user_id
              AND m.role = 'OWNER' AND m.status = 'ACTIVE' AND m.joined_at <= applied_at_value
              AND u.status = 'ACTIVE' AND u.self_service_state = 'ACTIVE' AND u.email_verified;
            IF NOT FOUND THEN
                RAISE EXCEPTION 'GW-125 Job Posting % needs an eligible Company Owner for review.', fixture.marker;
            END IF;
            status_changed_at_value := greatest(clock_timestamp(), applied_at_value + interval '1 microsecond');
        END IF;

        INSERT INTO applications (id, candidate_id, job_id, company_id, submitted_revision_id,
            status, version, applied_at, updated_at, status_changed_at)
        VALUES (fixture.application_id, candidate_id_value, job.id, company.id, revision.id,
            CASE WHEN fixture.reviewed THEN 'UNDER_REVIEW' ELSE 'SUBMITTED' END,
            CASE WHEN fixture.reviewed THEN 1 ELSE 0 END,
            applied_at_value, status_changed_at_value, status_changed_at_value);

        INSERT INTO application_snapshots (application_id, full_name, email, phone_number, job_title, company_name,
            source_cv_id, cv_storage_key, cv_storage_mode, cv_file_name, cv_content_type, cv_file_size, captured_at)
        VALUES (fixture.application_id, 'Lý Minh Khôi', candidate_email, candidate_phone,
            revision.content ->> 'title', company.name, source_cv.id, source_cv.public_id, 'SHARED',
            source_cv.file_name, source_cv.content_type, source_cv.file_size, applied_at_value);

        INSERT INTO candidate_cv_access_grants (id, application_id, epoch, cv_id, candidate_id, company_id,
            storage_key, resource_type, file_name, content_type, file_size, granted_at)
        VALUES (gen_random_uuid(), fixture.application_id, 1, source_cv.id, candidate_id_value, company.id,
            source_cv.public_id, 'image', source_cv.file_name, source_cv.content_type, source_cv.file_size, applied_at_value);

        INSERT INTO application_status_history (application_id, from_status, to_status, actor_user_id, occurred_at)
        VALUES (fixture.application_id, NULL, 'SUBMITTED', candidate_user_id, applied_at_value);
        IF fixture.reviewed THEN
            INSERT INTO application_status_history (application_id, from_status, to_status, actor_user_id, occurred_at)
            VALUES (fixture.application_id, 'SUBMITTED', 'UNDER_REVIEW', review_actor_id, status_changed_at_value);
        END IF;
    END LOOP;
END;
$$;

COMMIT;
