package com.guardwork.backend.candidate.saved;

import java.time.Instant;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface SavedJobRepository extends JpaRepository<SavedJob, Long> {

    /** Atomic insert: a second save keeps the original saved_at instead of failing. */
    @Modifying
    @Query(
            value =
                    "INSERT INTO candidate_saved_jobs (candidate_id, job_id, saved_at) "
                            + "VALUES (:candidateId, :jobId, :savedAt) "
                            + "ON CONFLICT (candidate_id, job_id) DO NOTHING",
            nativeQuery = true)
    void insertIfAbsent(
            @Param("candidateId") UUID candidateId,
            @Param("jobId") Long jobId,
            @Param("savedAt") Instant savedAt);

    Page<SavedJob> findByCandidateIdOrderBySavedAtDescIdDesc(UUID candidateId, Pageable pageable);

    Optional<SavedJob> findByCandidateIdAndJobId(UUID candidateId, Long jobId);

    boolean existsByCandidateIdAndJobId(UUID candidateId, Long jobId);

    long countByCandidateId(UUID candidateId);

    void deleteByCandidateIdAndJobId(UUID candidateId, Long jobId);
}
