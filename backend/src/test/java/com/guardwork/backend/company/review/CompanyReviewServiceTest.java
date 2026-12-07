package com.guardwork.backend.company.review;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.when;

import com.guardwork.backend.application.repository.JobApplicationRepository;
import com.guardwork.backend.candidate.CandidateProfile;
import com.guardwork.backend.candidate.CandidateProfileService;
import com.guardwork.backend.common.exception.AppException;
import com.guardwork.backend.company.model.Company;
import com.guardwork.backend.company.model.VerificationStatus;
import com.guardwork.backend.company.repository.CompanyRepository;
import com.guardwork.backend.company.review.dto.CompanyReviewResponse;
import com.guardwork.backend.company.review.dto.CompanyReviewsResponse;
import com.guardwork.backend.company.review.dto.UpsertCompanyReviewRequest;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;

@ExtendWith(MockitoExtension.class)
class CompanyReviewServiceTest {

    @Mock private CompanyReviewRepository reviews;
    @Mock private CompanyRepository companies;
    @Mock private CandidateProfileService profileService;
    @Mock private JobApplicationRepository applications;

    private final Clock clock = Clock.fixed(Instant.parse("2026-12-06T00:00:00Z"), ZoneOffset.UTC);
    private CompanyReviewService service;
    private Company company;
    private CandidateProfile profile;

    @BeforeEach
    void setUp() {
        service =
                new CompanyReviewService(
                        reviews, companies, profileService, applications, clock);
        company = new Company();
        company.setId(203L);
        company.setName("Beta");
        company.setVerificationStatus(VerificationStatus.VERIFIED);
        when(companies.findById(203L)).thenReturn(Optional.of(company));

        profile = new CandidateProfile();
        profile.setId(UUID.randomUUID());
        profile.setUserId(1L);
    }

    @Test
    void listComputesTheSummaryAndMasksReviewerNames() {
        CompanyReview review = review(4, 5, 3, 4, "Good team");
        when(reviews.findByCompanyIdOrderByCreatedAtDescIdDesc(any(), any()))
                .thenReturn(
                        new PageImpl<>(
                                List.of(review), PageRequest.of(0, 10), 1));
        when(reviews.findByCompanyId(203L)).thenReturn(List.of(review));

        CompanyReviewsResponse response = service.list(203L, 0, 10);

        assertEquals(1, response.summary().count());
        assertEquals(4.0, response.summary().overallAverage());
        assertEquals(4.0, response.summary().environmentAverage());
        assertFalse(response.reviews().content().getFirst().verifiedEmployment());
    }

    @Test
    void listMarksReviewsFromHiredCandidatesAsVerified() {
        CompanyReview review = review(4, 5, 3, 4, "Good team");
        when(reviews.findByCompanyIdOrderByCreatedAtDescIdDesc(any(), any()))
                .thenReturn(new PageImpl<>(List.of(review), PageRequest.of(0, 10), 1));
        when(reviews.findByCompanyId(203L)).thenReturn(List.of(review));
        when(applications.findHiredCandidateIds(203L, List.of(profile.getId())))
                .thenReturn(List.of(profile.getId()));

        CompanyReviewsResponse response = service.list(203L, 0, 10);

        assertTrue(response.reviews().content().getFirst().verifiedEmployment());
    }

    @Test
    void ownReviewCarriesTheHiredBadge() {
        when(profileService.getOrCreateProfile(1L)).thenReturn(profile);
        CompanyReview existing = review(5, 5, 5, 5, "Great");
        when(reviews.findByCandidateIdAndCompanyId(profile.getId(), 203L))
                .thenReturn(Optional.of(existing));
        when(applications.findHiredCandidateIds(203L, List.of(profile.getId())))
                .thenReturn(List.of(profile.getId()));

        CompanyReviewResponse response = service.own(1L, 203L);

        assertTrue(response.verifiedEmployment());
    }

    @Test
    void anEmptyCompanyReturnsAZeroSummary() {
        when(reviews.findByCompanyIdOrderByCreatedAtDescIdDesc(any(), any()))
                .thenReturn(new PageImpl<>(List.of(), PageRequest.of(0, 10), 0));
        when(reviews.findByCompanyId(203L)).thenReturn(List.of());

        CompanyReviewsResponse response = service.list(203L, 0, 10);

        assertEquals(0, response.summary().count());
        assertEquals(0, response.reviews().content().size());
    }

    @Test
    void upsertCreatesTheCandidatesFirstReviewAndTrimsTheComment() {
        when(profileService.getOrCreateProfile(1L)).thenReturn(profile);
        when(reviews.findByCandidateIdAndCompanyId(profile.getId(), 203L))
                .thenReturn(Optional.empty());
        when(reviews.save(any(CompanyReview.class)))
                .thenAnswer(invocation -> invocation.getArgument(0));

        CompanyReviewResponse response =
                service.upsert(
                        1L,
                        203L,
                        new UpsertCompanyReviewRequest(4, 5, 3, 4, "  Good team  "));

        assertEquals("Good team", response.comment());
        assertEquals(4.0, response.overallRating());
        assertEquals(Instant.parse("2026-12-06T00:00:00Z"), response.createdAt());
    }

    @Test
    void upsertUpdatesTheExistingReviewWithoutCreatingASecondRow() {
        when(profileService.getOrCreateProfile(1L)).thenReturn(profile);
        CompanyReview existing = review(1, 1, 1, 1, "Old");
        existing.setCandidateId(profile.getId());
        when(reviews.findByCandidateIdAndCompanyId(profile.getId(), 203L))
                .thenReturn(Optional.of(existing));
        when(reviews.save(existing)).thenReturn(existing);

        CompanyReviewResponse response =
                service.upsert(
                        1L,
                        203L,
                        new UpsertCompanyReviewRequest(5, 5, 5, 5, "Better now"));

        assertEquals(5.0, response.overallRating());
        assertEquals("Better now", response.comment());
        assertEquals(Instant.parse("2026-12-06T00:00:00Z"), response.updatedAt());
    }

    @Test
    void ownReviewIsNullWhenTheCandidateHasNotWrittenOne() {
        when(profileService.getOrCreateProfile(1L)).thenReturn(profile);
        when(reviews.findByCandidateIdAndCompanyId(profile.getId(), 203L))
                .thenReturn(Optional.empty());

        assertNull(service.own(1L, 203L));
    }

    @Test
    void writesAreRejectedForCompaniesOutsideThePublicCatalogue() {
        company.setVerificationStatus(VerificationStatus.PENDING);

        assertThrows(
                AppException.class,
                () ->
                        service.upsert(
                                1L,
                                203L,
                                new UpsertCompanyReviewRequest(5, 5, 5, 5, null)));
    }

    @Test
    void aBannedCompanyIsNotVisible() {
        company.setBanned(true);

        assertThrows(AppException.class, () -> service.list(203L, 0, 10));
    }

    private CompanyReview review(int environment, int compensation, int advancement, int management, String comment) {
        CompanyReview review = new CompanyReview();
        review.setCompanyId(203L);
        review.setCandidateId(profile.getId());
        review.setEnvironmentRating(environment);
        review.setCompensationRating(compensation);
        review.setAdvancementRating(advancement);
        review.setManagementRating(management);
        review.setComment(comment);
        review.setCreatedAt(Instant.parse("2026-11-01T00:00:00Z"));
        review.setUpdatedAt(Instant.parse("2026-11-01T00:00:00Z"));
        return review;
    }
}
