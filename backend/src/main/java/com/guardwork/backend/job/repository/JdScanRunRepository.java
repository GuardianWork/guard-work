package com.guardwork.backend.job.repository;

import com.guardwork.backend.job.model.JdScanRun;
import java.time.*;
import java.util.Optional;
import org.springframework.data.jpa.repository.*;
import org.springframework.data.repository.query.Param;

public interface JdScanRunRepository extends JpaRepository<JdScanRun, Long> {
  // The caller holds the Company lock, shared by every scan creation route.
  @Query(value = "SELECT * FROM jd_scan_runs WHERE company_id=:companyId AND input_hash=:inputHash "
      + "AND as_of_date=:day AND profile=:profile AND legal_snapshot=:snapshot AND mode=:mode", nativeQuery = true)
  Optional<JdScanRun> reusableForContent(@Param("companyId") Long companyId,
      @Param("inputHash") String inputHash, @Param("day") LocalDate day,
      @Param("profile") String profile, @Param("snapshot") String snapshot, @Param("mode") String mode);

  @Query(value = "SELECT r.* FROM jd_scan_runs r WHERE r.company_id=:companyId "
      + "AND r.input_hash=:inputHash AND r.status='COMPLETED' "
      + "AND r.as_of_date <= :day AND r.as_of_date = CAST(timezone('Asia/Ho_Chi_Minh',r.created_at) AS date) "
      + "AND EXISTS (SELECT 1 FROM jd_revision_scans s WHERE s.scan_run_id=r.id "
      + "AND s.company_id=:companyId AND s.job_id=:jobId AND s.revision_id=:revisionId) "
      + "ORDER BY r.as_of_date DESC,r.finished_at DESC,r.id DESC LIMIT 1", nativeQuery = true)
  Optional<JdScanRun> latestCompletedForRevision(@Param("companyId") Long companyId,
      @Param("jobId") Long jobId, @Param("revisionId") Long revisionId,
      @Param("inputHash") String inputHash, @Param("day") LocalDate day);

  // Retain historical snapshots without sending retired content to the scan adapter.
  @Query(value = "SELECT * FROM jd_scan_runs WHERE NOT jsonb_exists(input_content, 'screeningQuestions') "
      + "AND ((status='QUEUED' AND available_at<=:now) OR (status='RUNNING' AND lease_until<=:now)) "
      + "ORDER BY available_at,id LIMIT 1 FOR UPDATE SKIP LOCKED", nativeQuery = true)
  Optional<JdScanRun> claimable(@Param("now") Instant now);

  @Query(value = "SELECT * FROM jd_scan_runs WHERE id=:id FOR UPDATE", nativeQuery = true)
  Optional<JdScanRun> lock(@Param("id") Long id);
}
