package com.guardwork.backend.company.review;

import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;

public interface CompanyReviewRepository extends JpaRepository<CompanyReview, Long> {

    Page<CompanyReview> findByCompanyIdOrderByCreatedAtDescIdDesc(Long companyId, Pageable pageable);

    List<CompanyReview> findByCompanyId(Long companyId);

    Optional<CompanyReview> findByCandidateIdAndCompanyId(UUID candidateId, Long companyId);
}
