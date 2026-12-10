package com.guardwork.backend.candidate.saved;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.guardwork.backend.candidate.CandidateProfile;
import com.guardwork.backend.candidate.CandidateProfileService;
import com.guardwork.backend.candidate.saved.dto.SavedJobResponse;
import com.guardwork.backend.common.exception.AppException;
import com.guardwork.backend.common.exception.ErrorCode;
import com.guardwork.backend.job.search.JobSearchService;
import com.guardwork.backend.job.service.JobPublicationService;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.data.domain.PageImpl;
import org.springframework.data.domain.PageRequest;

@ExtendWith(MockitoExtension.class)
class SavedJobServiceTest {

    @Mock private SavedJobRepository savedJobs;
    @Mock private CandidateProfileService profiles;
    @Mock private JobSearchService jobSearch;

    private final Clock clock = Clock.fixed(Instant.parse("2026-12-06T00:00:00Z"), ZoneOffset.UTC);
    private SavedJobService service;
    private CandidateProfile profile;

    @BeforeEach
    void setUp() {
        service = new SavedJobService(savedJobs, profiles, jobSearch, clock);
        profile = new CandidateProfile();
        profile.setId(UUID.randomUUID());
        when(profiles.getOrCreateProfile(1L)).thenReturn(profile);
    }

    @Test
    void listMarksRemovedPostingsUnavailableWithoutInventingAJob() {
        SavedJob row = new SavedJob();
        row.setJobId(42L);
        row.setCandidateId(profile.getId());
        row.setSavedAt(Instant.parse("2026-12-01T00:00:00Z"));
        when(savedJobs.findByCandidateIdOrderBySavedAtDescIdDesc(eq(profile.getId()), any()))
                .thenReturn(new PageImpl<>(List.of(row), PageRequest.of(0, 10), 1));
        when(jobSearch.publicDetailsForIds(List.of(42L))).thenReturn(Map.of());

        SavedJobResponse response = service.list(1L, 0, 10).content().getFirst();

        assertEquals(42L, response.jobId());
        assertFalse(response.available());
        assertEquals(null, response.job());
    }

    @Test
    void saveRejectsPostingsOutsideThePublicCatalogue() {
        when(jobSearch.isPublicJob(42L)).thenReturn(false);

        AppException error =
                assertThrows(AppException.class, () -> service.save(1L, 42L));

        assertEquals(ErrorCode.JOB_NOT_FOUND, error.getErrorCode());
        verify(savedJobs, never()).insertIfAbsent(any(), any(), any());
    }

    @Test
    void saveIsIdempotentAndReturnsTheLivePosting() {
        when(jobSearch.isPublicJob(42L)).thenReturn(true);
        SavedJob existing = new SavedJob();
        existing.setJobId(42L);
        existing.setCandidateId(profile.getId());
        existing.setSavedAt(Instant.parse("2026-12-01T00:00:00Z"));
        when(savedJobs.findByCandidateIdAndJobId(profile.getId(), 42L))
                .thenReturn(Optional.of(existing));
        JobPublicationService.PublicDetail detail = detail(42L);
        when(jobSearch.publicDetailsForIds(List.of(42L))).thenReturn(Map.of(42L, detail));

        SavedJobResponse response = service.save(1L, 42L);

        assertTrue(response.available());
        assertEquals(detail, response.job());
        verify(savedJobs).insertIfAbsent(profile.getId(), 42L, Instant.parse("2026-12-06T00:00:00Z"));
        verify(savedJobs, never()).save(any());
    }

    @Test
    void saveStampsNewRowsWithTheServiceClock() {
        when(jobSearch.isPublicJob(42L)).thenReturn(true);
        SavedJob created = new SavedJob();
        created.setJobId(42L);
        created.setCandidateId(profile.getId());
        created.setSavedAt(Instant.parse("2026-12-06T00:00:00Z"));
        when(savedJobs.findByCandidateIdAndJobId(profile.getId(), 42L))
                .thenReturn(Optional.of(created));
        when(jobSearch.publicDetailsForIds(List.of(42L))).thenReturn(Map.of(42L, detail(42L)));

        SavedJobResponse response = service.save(1L, 42L);

        assertEquals(Instant.parse("2026-12-06T00:00:00Z"), response.savedAt());
        verify(savedJobs).insertIfAbsent(profile.getId(), 42L, Instant.parse("2026-12-06T00:00:00Z"));
    }

    @Test
    void countAndSavedFlagAreScopedToTheCandidate() {
        when(savedJobs.countByCandidateId(profile.getId())).thenReturn(3L);
        when(savedJobs.existsByCandidateIdAndJobId(profile.getId(), 42L)).thenReturn(true);

        assertEquals(3L, service.count(1L));
        assertTrue(service.isSaved(1L, 42L));
    }

    @Test
    void removeDeletesByCandidateAndJob() {
        service.remove(1L, 42L);
        verify(savedJobs).deleteByCandidateIdAndJobId(profile.getId(), 42L);
    }

    private JobPublicationService.PublicDetail detail(Long id) {
        return new JobPublicationService.PublicDetail(
                id,
                new JobPublicationService.CompanyIdentity(101L, "Alpha"),
                Map.of("title", "Frontend Engineer"),
                "PUBLISHED",
                null,
                true,
                null,
                null,
                1L,
                1L);
    }
}
