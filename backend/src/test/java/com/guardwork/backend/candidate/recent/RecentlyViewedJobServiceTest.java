package com.guardwork.backend.candidate.recent;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.guardwork.backend.candidate.CandidateProfile;
import com.guardwork.backend.candidate.CandidateProfileService;
import com.guardwork.backend.common.exception.AppException;
import com.guardwork.backend.common.exception.ErrorCode;
import com.guardwork.backend.job.search.JobSearchService;
import com.guardwork.backend.job.service.JobPublicationService;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

@ExtendWith(MockitoExtension.class)
class RecentlyViewedJobServiceTest {

    @Mock private RecentlyViewedJobRepository views;
    @Mock private CandidateProfileService profiles;
    @Mock private JobSearchService jobSearch;

    private final Clock clock = Clock.fixed(Instant.parse("2026-12-06T00:00:00Z"), ZoneOffset.UTC);
    private RecentlyViewedJobService service;
    private CandidateProfile profile;

    @BeforeEach
    void setUp() {
        service = new RecentlyViewedJobService(views, profiles, jobSearch, clock);
        profile = new CandidateProfile();
        profile.setId(UUID.randomUUID());
        when(profiles.getOrCreateProfile(1L)).thenReturn(profile);
    }

    @Test
    void recordUpsertsTheViewAtomically() {
        when(jobSearch.isPublicJob(42L)).thenReturn(true);
        when(views.findByCandidateIdOrderByViewedAtDescIdDesc(profile.getId()))
                .thenReturn(List.of());
        when(jobSearch.publicDetailsForIds(List.of(42L))).thenReturn(Map.of());

        service.record(1L, 42L);

        verify(views).upsert(profile.getId(), 42L, Instant.parse("2026-12-06T00:00:00Z"));
        verify(views, never()).save(any(RecentlyViewedJob.class));
    }

    @Test
    void recordTrimsTheHistoryToFiftyNewestRows() {
        when(jobSearch.isPublicJob(42L)).thenReturn(true);
        List<RecentlyViewedJob> rows = new ArrayList<>();
        for (int index = 0; index < 51; index++) {
            RecentlyViewedJob row = new RecentlyViewedJob();
            row.setJobId((long) index);
            row.setCandidateId(profile.getId());
            row.setViewedAt(Instant.parse("2026-12-01T00:00:00Z").minusSeconds(index));
            rows.add(row);
        }
        when(views.findByCandidateIdOrderByViewedAtDescIdDesc(profile.getId())).thenReturn(rows);
        when(jobSearch.publicDetailsForIds(List.of(42L))).thenReturn(Map.of());

        service.record(1L, 42L);

        verify(views).deleteAll(rows.subList(50, 51));
    }

    @Test
    void recordRejectsPostingsOutsideThePublicCatalogue() {
        when(jobSearch.isPublicJob(9L)).thenReturn(false);

        AppException error = assertThrows(AppException.class, () -> service.record(1L, 9L));

        assertEquals(ErrorCode.JOB_NOT_FOUND, error.getErrorCode());
        verify(views, never()).upsert(any(), any(), any());
    }

    @Test
    void clearAndCountAreScopedToTheCandidate() {
        when(views.countByCandidateId(profile.getId())).thenReturn(12L);

        assertEquals(12L, service.count(1L));
        service.clear(1L);

        verify(views).deleteByCandidateId(profile.getId());
    }
}
