package com.guardwork.backend.company.review;

import com.guardwork.backend.application.repository.JobApplicationRepository;
import com.guardwork.backend.candidate.CandidateProfile;
import com.guardwork.backend.candidate.CandidateProfileService;
import com.guardwork.backend.common.PageResponse;
import com.guardwork.backend.common.exception.AppException;
import com.guardwork.backend.common.exception.ErrorCode;
import com.guardwork.backend.company.model.Company;
import com.guardwork.backend.company.model.VerificationStatus;
import com.guardwork.backend.company.repository.CompanyRepository;
import com.guardwork.backend.company.review.dto.CompanyReviewResponse;
import com.guardwork.backend.company.review.dto.CompanyReviewSummary;
import com.guardwork.backend.company.review.dto.CompanyReviewsResponse;
import com.guardwork.backend.company.review.dto.UpsertCompanyReviewRequest;
import java.time.Clock;
import java.time.Instant;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
@RequiredArgsConstructor
public class CompanyReviewService {

    private static final int MAX_PAGE_SIZE = 20;

    private final CompanyReviewRepository reviews;
    private final CompanyRepository companies;
    private final CandidateProfileService profileService;
    private final JobApplicationRepository applications;
    private final Clock clock;

    @Transactional(readOnly = true)
    public CompanyReviewsResponse list(Long companyId, int page, int size) {
        requireVisibleCompany(companyId);
        Page<CompanyReview> rows = reviews.findByCompanyIdOrderByCreatedAtDescIdDesc(
                companyId,
                PageRequest.of(
                        Math.max(page, 0),
                        Math.min(Math.max(size, 1), MAX_PAGE_SIZE)));

        Set<UUID> hired = hiredCandidates(companyId, rows.getContent());
        List<CompanyReviewResponse> content = rows.getContent().stream()
                .map(row -> toResponse(row, hired.contains(row.getCandidateId())))
                .toList();
        return new CompanyReviewsResponse(summary(companyId), PageResponse.of(rows, content));
    }

    @Transactional(readOnly = true)
    public CompanyReviewResponse own(Long userId, Long companyId) {
        requireVisibleCompany(companyId);
        UUID candidateId = candidateId(userId);
        boolean hired =
                !applications.findHiredCandidateIds(companyId, List.of(candidateId)).isEmpty();
        return reviews.findByCandidateIdAndCompanyId(candidateId, companyId)
                .map(row -> toResponse(row, hired))
                .orElse(null);
    }

    @Transactional
    public CompanyReviewResponse upsert(
            Long userId, Long companyId, UpsertCompanyReviewRequest request) {
        requireVisibleCompany(companyId);
        UUID candidateId = candidateId(userId);
        Instant now = Instant.now(clock);
        CompanyReview review = reviews.findByCandidateIdAndCompanyId(candidateId, companyId)
                .orElseGet(() -> {
                    CompanyReview created = new CompanyReview();
                    created.setCandidateId(candidateId);
                    created.setCompanyId(companyId);
                    created.setCreatedAt(now);
                    return created;
                });
        review.setEnvironmentRating(request.environmentRating());
        review.setCompensationRating(request.compensationRating());
        review.setAdvancementRating(request.advancementRating());
        review.setManagementRating(request.managementRating());
        String comment = request.comment() == null ? "" : request.comment().trim();
        review.setComment(comment.isEmpty() ? null : comment);
        review.setUpdatedAt(now);
        CompanyReview saved = reviews.save(review);
        boolean hired =
                !applications.findHiredCandidateIds(companyId, List.of(candidateId)).isEmpty();
        return toResponse(saved, hired);
    }

    private void requireVisibleCompany(Long companyId) {
        Company company = companies.findById(companyId)
                .orElseThrow(() -> new AppException(ErrorCode.RESOURCE_NOT_FOUND));
        if (company.isBanned() || company.getVerificationStatus() != VerificationStatus.VERIFIED) {
            throw new AppException(ErrorCode.RESOURCE_NOT_FOUND);
        }
    }

    private UUID candidateId(Long userId) {
        CandidateProfile profile = profileService.getOrCreateProfile(userId);
        return profile.getId();
    }

    /**
     * The badge is computed from hired applications, never stored on the review, so it stays
     * truthful if the hiring record changes and needs no backfill.
     */
    private Set<UUID> hiredCandidates(Long companyId, List<CompanyReview> content) {
        List<UUID> candidateIds =
                content.stream().map(CompanyReview::getCandidateId).distinct().toList();
        if (candidateIds.isEmpty()) return Set.of();
        return new HashSet<>(applications.findHiredCandidateIds(companyId, candidateIds));
    }

    private CompanyReviewSummary summary(Long companyId) {
        List<CompanyReview> all = reviews.findByCompanyId(companyId);
        if (all.isEmpty()) return CompanyReviewSummary.empty();
        double environment = all.stream().mapToInt(CompanyReview::getEnvironmentRating).average().orElse(0);
        double compensation = all.stream().mapToInt(CompanyReview::getCompensationRating).average().orElse(0);
        double advancement = all.stream().mapToInt(CompanyReview::getAdvancementRating).average().orElse(0);
        double management = all.stream().mapToInt(CompanyReview::getManagementRating).average().orElse(0);
        double overall = all.stream().mapToDouble(CompanyReview::overallRating).average().orElse(0);
        return new CompanyReviewSummary(
                all.size(),
                round1(overall),
                round1(environment),
                round1(compensation),
                round1(advancement),
                round1(management));
    }

    private double round1(double value) {
        return Math.round(value * 10.0) / 10.0;
    }

    private CompanyReviewResponse toResponse(
            CompanyReview review, boolean verifiedEmployment) {
        return new CompanyReviewResponse(
                review.getId(),
                review.getCompanyId(),
                verifiedEmployment,
                review.getEnvironmentRating(),
                review.getCompensationRating(),
                review.getAdvancementRating(),
                review.getManagementRating(),
                round1(review.overallRating()),
                review.getComment(),
                review.getCreatedAt(),
                review.getUpdatedAt());
    }
}
