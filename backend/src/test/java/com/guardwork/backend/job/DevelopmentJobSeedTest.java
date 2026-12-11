package com.guardwork.backend.job;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.Connection;
import java.util.UUID;
import javax.sql.DataSource;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.SingleConnectionDataSource;
import org.springframework.test.context.ActiveProfiles;

/** Exercises the actual development seed in a disposable schema of the existing test database. */
@SpringBootTest(properties = "company.membership.notifications.worker-enabled=false")
@ActiveProfiles("test")
class DevelopmentJobSeedTest {
  @Autowired DataSource dataSource;

  @Test void createsUsableJobsAndRerunsPreserveManualChangesAndRevokedAssignments() throws Exception {
    inSeedSchema((connection, database) -> {
      seed(connection);
      long jobCount = database.queryForObject("SELECT count(*) FROM job_postings", Long.class);
      long revisionCount = database.queryForObject("SELECT count(*) FROM job_posting_revisions", Long.class);
      assertThat(jobCount).isEqualTo(754);
      assertThat(revisionCount).isEqualTo(756);
      assertThat(database.queryForList("SELECT status FROM job_postings", String.class))
          .contains("PUBLISHED", "SUSPENDED", "PAUSED", "CLOSED", "EXPIRED", "DRAFT");
      assertThat(database.queryForObject("SELECT count(*) FROM job_posting_revisions WHERE state='PENDING_REVIEW'", Long.class)).isEqualTo(3);
      assertThat(database.queryForObject("SELECT count(*) FROM job_postings j JOIN job_posting_revisions r ON r.id=j.published_revision_id "
          + "WHERE r.state='APPROVED' AND (r.content->>'deadline')::timestamptz=j.approved_deadline", Long.class)).isEqualTo(752);
      assertThat(database.queryForObject("SELECT count(*) FROM job_assignments WHERE ended_at IS NULL", Long.class)).isEqualTo(9);
      assertThat(database.queryForObject("SELECT count(*) FROM audit_logs WHERE action='JOB_SUSPENDED'", Long.class)).isEqualTo(2);
      assertThat(database.queryForObject("SELECT count(*) FROM job_audit_events WHERE event_type='JOB_EXPIRED' AND actor_user_id IS NULL", Long.class)).isEqualTo(1);
      assertThat(database.queryForObject("SELECT bool_and(approved_deadline>now()) FROM job_postings WHERE status='PUBLISHED'", Boolean.class)).isTrue();
      // Dev-seed fixtures own twelve outbox intents (delivered inline); inbox copy mirrors them.
      assertThat(database.queryForObject("SELECT count(*) FROM notification_outbox", Long.class)).isEqualTo(12);
      assertThat(database.queryForObject("SELECT count(*) FROM candidate_cv_access_grants", Long.class)).isEqualTo(6);
      assertThat(database.queryForObject("SELECT count(*) FROM candidate_cv_access_grants WHERE revoked_at IS NULL", Long.class)).isEqualTo(4);
      assertThat(database.queryForObject("SELECT count(*) FROM applications WHERE status='INACTIVE'", Long.class)).isEqualTo(1);
      assertThat(database.queryForObject("SELECT count(*) FROM applications WHERE status='HIRED'", Long.class)).isEqualTo(1);
      assertThat(database.queryForObject("SELECT count(*) FROM application_snapshots WHERE cv_storage_mode='SHARED'", Long.class)).isEqualTo(6);
      assertThat(database.queryForObject("SELECT count(*) FROM notification_inbox WHERE event_type='APPLICATION_INACTIVE'", Long.class)).isEqualTo(2);
      assertThat(database.queryForObject("SELECT status FROM applications WHERE id='a04a0000-0000-4000-8000-000000000005'", String.class)).isEqualTo("INACTIVE");
      assertThat(database.queryForObject("SELECT status FROM applications WHERE id='a04a0000-0000-4000-8000-000000000007'", String.class)).isEqualTo("HIRED");
      assertThat(database.queryForObject("SELECT revoked_reason FROM candidate_cv_access_grants WHERE application_id='a04a0000-0000-4000-8000-000000000005'", String.class)).isEqualTo("APPLICATION_INACTIVE");
      assertThat(database.queryForObject("SELECT revoked_reason FROM candidate_cv_access_grants WHERE application_id='a04a0000-0000-4000-8000-000000000007'", String.class)).isEqualTo("CANDIDATE_CV_DELETED");
      String reviewWindowExpiry = database.queryForObject(
          "SELECT expires_at::text FROM candidate_cv_access_grants "
              + "WHERE application_id='a04a0000-0000-4000-8000-000000000006'", String.class);
      assertThat(reviewWindowExpiry).isNotNull();
      // Bulk company fixtures: 100 verified companies with six visible postings each,
      // one industry per company and at most two locations.
      assertThat(database.queryForObject("SELECT count(*) FROM companies WHERE tax_code LIKE 'GW-DEMO-BULK-%'", Long.class)).isEqualTo(100);
      assertThat(database.queryForObject(
          "SELECT count(*) FROM job_audit_events WHERE facts ->> 'developmentFixture' LIKE 'BULK-COMPANY-%'", Long.class)).isEqualTo(600);
      assertThat(database.queryForObject(
          "SELECT count(*) FROM (SELECT j.company_id FROM job_postings j "
          + "JOIN job_posting_revisions r ON r.id = j.published_revision_id "
          + "JOIN job_audit_events e ON e.job_id = j.id "
          + "WHERE e.facts ->> 'developmentFixture' LIKE 'BULK-COMPANY-%' "
          + "GROUP BY j.company_id "
          + "HAVING count(DISTINCT r.content ->> 'industry') <> 1 OR count(DISTINCT r.content ->> 'location') > 2) bad",
          Long.class)).isZero();

      long ready = database.queryForObject("SELECT job_id FROM job_audit_events WHERE facts->>'developmentFixture'='GW93-HIDE-READY'", Long.class);
      database.update("UPDATE job_postings SET status='PAUSED',version=version+1 WHERE id=?", ready);
      database.update("UPDATE users SET password='preserve-manual-password' WHERE username='demo_candidate'");
      database.update("UPDATE job_assignments SET ended_at=now(),ended_by_user_id=assigned_by_user_id,end_reason='UNASSIGNED'");
      database.update("UPDATE company_memberships SET status='REMOVED',ended_at=now(),ended_by_user_id=user_id WHERE role='RECRUITER'");
      database.update("UPDATE companies SET is_banned=true WHERE tax_code='GW-DEMO-LOCAL-001'");
      long eventCount = database.queryForObject("SELECT count(*) FROM job_audit_events", Long.class);
      long version = database.queryForObject("SELECT version FROM job_postings WHERE id=?", Long.class, ready);
      seed(connection);
      assertThat(database.queryForObject("SELECT count(*) FROM job_postings", Long.class)).isEqualTo(jobCount);
      assertThat(database.queryForObject("SELECT count(*) FROM job_posting_revisions", Long.class)).isEqualTo(revisionCount);
      assertThat(database.queryForObject("SELECT count(*) FROM job_audit_events", Long.class)).isEqualTo(eventCount);
      assertThat(database.queryForObject("SELECT count(*) FROM audit_logs WHERE action='JOB_SUSPENDED'", Long.class)).isEqualTo(2);
      assertThat(database.queryForObject("SELECT status FROM job_postings WHERE id=?", String.class, ready)).isEqualTo("PAUSED");
      assertThat(database.queryForObject("SELECT version FROM job_postings WHERE id=?", Long.class, ready)).isEqualTo(version);
      assertThat(database.queryForObject("SELECT password FROM users WHERE username='demo_candidate'", String.class)).isEqualTo("preserve-manual-password");
      assertThat(database.queryForObject("SELECT count(*) FROM job_assignments WHERE ended_at IS NULL", Long.class)).isZero();
      assertThat(database.queryForObject("SELECT count(*) FROM company_memberships WHERE role='RECRUITER' AND status='ACTIVE'", Long.class)).isZero();
      assertThat(database.queryForObject("SELECT is_banned FROM companies WHERE tax_code='GW-DEMO-LOCAL-001'", Boolean.class)).isTrue();
      assertThat(database.queryForObject("SELECT count(*) FROM candidate_cv_access_grants", Long.class)).isEqualTo(6);
      assertThat(database.queryForObject("SELECT count(*) FROM notification_inbox WHERE event_type='APPLICATION_INACTIVE'", Long.class)).isEqualTo(2);
      assertThat(database.queryForObject(
          "SELECT expires_at::text FROM candidate_cv_access_grants "
              + "WHERE application_id='a04a0000-0000-4000-8000-000000000006'", String.class))
          .isEqualTo(reviewWindowExpiry);
    });
  }

  @Test void createsTheCatalogueAlongsideExistingFixturesAndPreservesItOnReruns() throws Exception {
    inSeedSchema((connection, database) -> {
      seed(connection);
      String catalogueJobs = """
          SELECT j.id, j.company_id, e.facts->>'developmentFixture' AS fixture,
                 r.id AS revision_id, j.approved_deadline
          FROM job_postings j
          JOIN job_posting_revisions r ON r.id=j.published_revision_id AND r.job_id=j.id
          JOIN job_audit_events e ON e.job_id=j.id AND e.event_type='JOB_CREATED'
          WHERE e.facts->>'developmentFixture' LIKE 'CATALOGUE-%'
          """;
      var seededJobs = database.queryForList(catalogueJobs + " ORDER BY fixture");
      assertThat(seededJobs).hasSize(40);
      assertThat(seededJobs).extracting(row -> row.get("fixture")).contains(
          "CATALOGUE-LUONG-BAC-MAY-JAVA", "CATALOGUE-LUONG-BAC-MAY-QA", "CATALOGUE-LUONG-BAC-MAY-WAREHOUSE",
          "CATALOGUE-NHIP-LAM-VAN-JAVA", "CATALOGUE-NHIP-LAM-VAN-QA", "CATALOGUE-NHIP-LAM-VAN-WAREHOUSE");
      String catalogueCompanies = """
          SELECT c.id AS company_id, u.id AS owner_id, u.username, u.email, m.id AS membership_id
          FROM companies c
          JOIN users u ON u.id=c.owner_user_id
          JOIN company_memberships m ON m.company_id=c.id AND m.user_id=u.id
          WHERE c.tax_code LIKE 'GW-DEMO-CATALOGUE-%'
            AND c.verification_status='VERIFIED' AND NOT c.is_banned
            AND u.status='ACTIVE' AND u.email_verified
            AND m.status='ACTIVE' AND m.role='OWNER'
          ORDER BY c.id
          """;
      var seededCompanies = database.queryForList(catalogueCompanies);
      assertThat(seededCompanies).hasSize(8).extracting(row -> row.get("owner_id")).doesNotHaveDuplicates();
      assertThat(seededCompanies).extracting(row -> row.get("username")).containsExactlyInAnyOrder(
          "demo_owner_luong_bac_may", "demo_owner_nhip_lam_van", "demo_owner_nep_sang_moc",
          "demo_owner_van_kim_hoa", "demo_owner_bep_mua_lanh", "demo_owner_phu_sa_xanh",
          "demo_owner_dem_ho_phach", "demo_owner_tham_da_lam");
      assertThat(database.queryForList("""
          SELECT count(*) FROM job_postings j
          JOIN companies c ON c.id=j.company_id
          JOIN job_posting_revisions r ON r.id=j.published_revision_id AND r.job_id=j.id
          WHERE c.tax_code LIKE 'GW-DEMO-CATALOGUE-%'
            AND j.status='PUBLISHED' AND j.approved_deadline>now()
            AND r.state='APPROVED' AND (r.content->>'deadline')::timestamptz=j.approved_deadline
          GROUP BY c.id
          """, Long.class)).containsExactlyInAnyOrder(3L, 3L, 6L, 6L, 6L, 6L, 5L, 5L);
      for (String family : new String[] {"JAVA", "QA", "WAREHOUSE"}) {
        assertThat(database.queryForMap("""
            SELECT count(*) AS postings, count(DISTINCT j.company_id) AS companies
            FROM job_postings j
            JOIN job_audit_events e ON e.job_id=j.id AND e.event_type='JOB_CREATED'
            WHERE e.facts->>'developmentFixture' LIKE 'CATALOGUE-%-' || ?
            """, family)).containsEntry("postings", 6L).containsEntry("companies", 6L);
      }
      assertThat(database.queryForMap("""
          SELECT count(*) FILTER (WHERE facts->>'developmentFixture' LIKE 'PUBLISHED-JOB-%') AS search,
                 count(*) FILTER (WHERE facts->>'developmentFixture' LIKE 'GW93-%') AS moderation
          FROM job_audit_events WHERE event_type='JOB_CREATED'
          """)).containsEntry("search", 100L).containsEntry("moderation", 9L);

      var companyId = seededJobs.getFirst().get("company_id");
      database.update("UPDATE companies SET name='Catalogue demo with a manual edit' WHERE id=?", companyId);
      assertThat(database.update("""
          UPDATE users
          SET username=replace(username, 'demo_owner_', 'demo_catalogue_'), password='preserve-owner-password'
          WHERE username IN ('demo_owner_luong_bac_may', 'demo_owner_nhip_lam_van')
          """)).isEqualTo(2);
      seed(connection);
      assertThat(database.queryForList(catalogueJobs + " ORDER BY fixture")).isEqualTo(seededJobs);
      assertThat(database.queryForList(catalogueCompanies)).isEqualTo(seededCompanies);
      assertThat(database.queryForList("""
          SELECT password FROM users WHERE username IN ('demo_owner_luong_bac_may', 'demo_owner_nhip_lam_van')
          """, String.class)).containsExactly("preserve-owner-password", "preserve-owner-password");
      assertThat(database.queryForObject("""
          SELECT count(*) FROM users WHERE username IN ('demo_catalogue_luong_bac_may', 'demo_catalogue_nhip_lam_van')
          """, Long.class)).isZero();
      assertThat(database.queryForObject("SELECT name FROM companies WHERE id=?", String.class, companyId))
          .isEqualTo("Catalogue demo with a manual edit");
      assertThat(database.queryForObject("SELECT count(*) FROM companies WHERE tax_code LIKE 'GW-DEMO-CATALOGUE-%'",
          Long.class)).isEqualTo(8);
    });
  }

  @Test void duplicateFixtureMarkersFailWithoutDuplicatingOrResettingData() throws Exception {
    inSeedSchema((connection, database) -> {
      seed(connection);
      long jobCount = database.queryForObject("SELECT count(*) FROM job_postings", Long.class);
      database.update("INSERT INTO job_audit_events(company_id,job_id,revision_id,actor_user_id,event_type,created_at,facts) "
          + "SELECT company_id,job_id,revision_id,actor_user_id,event_type,created_at,facts FROM job_audit_events "
          + "WHERE facts->>'developmentFixture'='GW93-HIDE-READY'");
      long count = database.queryForObject("SELECT count(*) FROM job_audit_events", Long.class);
      assertThatThrownBy(() -> seed(connection)).isInstanceOf(java.sql.SQLException.class)
          .hasMessageContaining("Mock job identifier collision");
      try (var statement = connection.createStatement()) { statement.execute("ROLLBACK"); }
      assertThat(database.queryForObject("SELECT count(*) FROM job_postings", Long.class)).isEqualTo(jobCount);
      assertThat(database.queryForObject("SELECT count(*) FROM job_audit_events", Long.class)).isEqualTo(count);
    });
  }

  @Test void importsTwoApplicationsWithOneSourceCvAndPreservesTheirHistoryOnRerun() throws Exception {
    inSeedSchema((connection, database) -> {
      seed(connection);
      String applications = """
          SELECT a.id, a.job_id, a.submitted_revision_id, a.applied_at, a.version, a.status,
                 e.facts->>'developmentFixture' AS posting_marker,
                 s.source_cv_id, s.full_name, s.job_title, s.company_name, s.cv_file_name
          FROM applications a
          JOIN application_snapshots s ON s.application_id=a.id
          JOIN job_audit_events e ON e.job_id=a.job_id AND e.event_type='JOB_CREATED'
          JOIN candidate_profiles p ON p.id=a.candidate_id
          JOIN users u ON u.id=p.user_id
          WHERE u.username='demo_gw125_candidate_01'
          ORDER BY a.id
          """;
      var imported = database.queryForList(applications);
      assertThat(imported).hasSize(2);
      assertThat(imported).extracting(row -> row.get("job_id")).doesNotHaveDuplicates();
      assertThat(imported).extracting(row -> row.get("posting_marker"))
          .containsExactly("GW125-JAVA-BACKEND-01", "GW125-JAVA-BACKEND-02");
      assertThat(imported).extracting(row -> row.get("status")).containsExactly("SUBMITTED", "UNDER_REVIEW");
      assertThat(imported).extracting(row -> row.get("source_cv_id"))
          .containsOnly(UUID.fromString("a1250000-0000-4000-8000-000000000002"));
      assertThat(imported).extracting(row -> row.get("full_name")).containsOnly("Lý Minh Khôi");
      assertThat(imported).extracting(row -> row.get("cv_file_name")).containsOnly("demo-candidate-01.pdf");
      assertThat(database.queryForObject("""
          SELECT count(*)
          FROM applications a
          JOIN candidate_profiles p ON p.id=a.candidate_id
          JOIN users u ON u.id=p.user_id
          JOIN companies c ON c.id=a.company_id
          JOIN job_postings j ON j.id=a.job_id AND j.company_id=c.id
          JOIN job_posting_revisions r ON r.id=a.submitted_revision_id AND r.job_id=j.id
          JOIN application_snapshots s ON s.application_id=a.id
          JOIN candidate_cvs cv ON cv.id=s.source_cv_id AND cv.candidate_id=p.id
          JOIN candidate_cv_access_grants g ON g.application_id=a.id AND g.cv_id=cv.id
          JOIN application_status_history initial ON initial.application_id=a.id AND initial.from_status IS NULL
          CROSS JOIN LATERAL (
              SELECT * FROM application_status_history h WHERE h.application_id=a.id
              ORDER BY h.occurred_at DESC, h.id DESC LIMIT 1
          ) latest
          WHERE u.username='demo_gw125_candidate_01'
            AND r.state='APPROVED' AND r.id=j.published_revision_id
            AND a.applied_at >= greatest(j.created_at,r.decided_at)
            AND a.applied_at < j.approved_deadline
            AND s.captured_at=a.applied_at AND s.cv_storage_mode='SHARED'
            AND s.job_title=r.content->>'title' AND s.company_name=c.name
            AND s.cv_storage_key=cv.public_id AND g.storage_key=cv.public_id
            AND g.candidate_id=p.id AND g.company_id=c.id AND g.granted_at=a.applied_at
            AND initial.to_status='SUBMITTED' AND initial.occurred_at=a.applied_at AND initial.actor_user_id=u.id
            AND latest.to_status=a.status AND latest.occurred_at=a.status_changed_at
            AND (a.status='SUBMITTED' OR (latest.from_status='SUBMITTED'
                 AND latest.actor_user_id=c.owner_user_id AND latest.occurred_at > a.applied_at))
          """, Long.class)).isEqualTo(2);

      var reviewed = imported.getLast().get("id");
      database.update("""
          WITH updated AS (
              UPDATE applications SET status='SHORTLISTED', version=version+1,
                  updated_at=clock_timestamp(), status_changed_at=clock_timestamp()
              WHERE id=? RETURNING id, company_id, status_changed_at
          )
          INSERT INTO application_status_history (application_id,from_status,to_status,actor_user_id,occurred_at)
          SELECT u.id, 'UNDER_REVIEW', 'SHORTLISTED', c.owner_user_id, u.status_changed_at
          FROM updated u JOIN companies c ON c.id=u.company_id
          """, reviewed);
      database.update("UPDATE users SET first_name='Khang' WHERE username='demo_gw125_candidate_01'");
      var reviewedJob = imported.getLast().get("job_id");
      database.update("UPDATE job_postings SET status='PAUSED', version=version+1 WHERE id=?", reviewedJob);
      var manuallyUpdated = database.queryForList(applications);
      long historyCount = database.queryForObject("SELECT count(*) FROM application_status_history", Long.class);
      long applicationCount = database.queryForObject("SELECT count(*) FROM applications", Long.class);
      seed(connection);
      assertThat(database.queryForList(applications)).isEqualTo(manuallyUpdated);
      assertThat(database.queryForObject("SELECT count(*) FROM applications", Long.class)).isEqualTo(applicationCount);
      assertThat(database.queryForObject("SELECT count(*) FROM application_status_history", Long.class)).isEqualTo(historyCount);
      assertThat(database.queryForObject("SELECT first_name FROM users WHERE username='demo_gw125_candidate_01'",
          String.class)).isEqualTo("Khang");
      assertThat(database.queryForObject("SELECT status FROM job_postings WHERE id=?", String.class, reviewedJob))
          .isEqualTo("PAUSED");
    });
  }

  @Test void rejectsAnOccupiedGw125AccountWithoutAffectingExistingData() throws Exception {
    inSeedSchema((connection, database) -> {
      database.update("""
          INSERT INTO users (username,email,first_name,last_name,password,role,status)
          VALUES ('demo_gw125_candidate_01','candidate01@demo.guardwork.test','Another','User',
                  'preserve-existing-password','USER','ACTIVE')
          """);
      assertThatThrownBy(() -> seed(connection)).isInstanceOf(java.sql.SQLException.class)
          .hasMessageContaining("GW-125 account identifier collision (demo_gw125_candidate_01)");
      try (var statement = connection.createStatement()) { statement.execute("ROLLBACK"); }
      assertThat(database.queryForList("SELECT password FROM users", String.class))
          .containsExactly("preserve-existing-password");
      assertThat(database.queryForObject("SELECT count(*) FROM job_postings", Long.class)).isZero();
      assertThat(database.queryForObject("SELECT count(*) FROM candidate_cvs", Long.class)).isZero();
      assertThat(database.queryForObject("SELECT count(*) FROM applications", Long.class)).isZero();
    });
  }

  private void seed(Connection connection) throws Exception {
    try (var statement = connection.createStatement()) {
      statement.execute(Files.readString(Path.of("docker/dev-seed/seed.sql")));
    }
  }

  private void inSeedSchema(SeedCheck check) throws Exception {
    String schema = "dev_job_seed_" + UUID.randomUUID().toString().replace("-", "");
    try {
      Flyway.configure().dataSource(dataSource).schemas(schema).defaultSchema(schema).load().migrate();
      try (var connection = dataSource.getConnection()) {
        String originalSchema = connection.getSchema();
        try {
          connection.setSchema(schema);
          check.run(connection, new JdbcTemplate(new SingleConnectionDataSource(connection, true)));
        } finally {
          try (var statement = connection.createStatement()) { statement.execute("ROLLBACK"); }
          connection.setSchema(originalSchema);
        }
      }
    } finally {
      new JdbcTemplate(dataSource).execute("DROP SCHEMA IF EXISTS " + schema + " CASCADE");
    }
  }

  @FunctionalInterface
  private interface SeedCheck {
    void run(Connection connection, JdbcTemplate database) throws Exception;
  }
}
