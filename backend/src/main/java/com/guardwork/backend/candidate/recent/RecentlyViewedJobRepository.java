package com.guardwork.backend.candidate.recent;

import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface RecentlyViewedJobRepository extends JpaRepository<RecentlyViewedJob, Long> {

    /**
     * Atomic upsert: two tabs opening the same posting must not race the unique
     * (candidate_id, job_id) constraint.
     */
    @Modifying
    @Query(
            value =
                    "INSERT INTO candidate_recently_viewed_jobs (candidate_id, job_id, viewed_at) "
                            + "VALUES (:candidateId, :jobId, :viewedAt) "
                            + "ON CONFLICT (candidate_id, job_id) "
                            + "DO UPDATE SET viewed_at = EXCLUDED.viewed_at",
            nativeQuery = true)
    void upsert(
            @Param("candidateId") UUID candidateId,
            @Param("jobId") Long jobId,
            @Param("viewedAt") Instant viewedAt);

    Page<RecentlyViewedJob> findByCandidateIdOrderByViewedAtDescIdDesc(
            UUID candidateId, Pageable pageable);

    List<RecentlyViewedJob> findByCandidateIdOrderByViewedAtDescIdDesc(UUID candidateId);

    long countByCandidateId(UUID candidateId);

    void deleteByCandidateId(UUID candidateId);
}
