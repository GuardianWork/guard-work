package com.guardwork.backend.candidate.saved;

import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

public interface SavedJobRepository extends JpaRepository<SavedJob, Long> {

    Page<SavedJob> findByCandidateIdOrderBySavedAtDescIdDesc(UUID candidateId, Pageable pageable);

    Optional<SavedJob> findByCandidateIdAndJobId(UUID candidateId, Long jobId);

    boolean existsByCandidateIdAndJobId(UUID candidateId, Long jobId);

    long countByCandidateId(UUID candidateId);

    void deleteByCandidateIdAndJobId(UUID candidateId, Long jobId);
}
