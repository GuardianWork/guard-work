package com.guardwork.backend.candidate.recent;

import com.guardwork.backend.candidate.CandidateProfile;
import com.guardwork.backend.candidate.CandidateProfileService;
import com.guardwork.backend.candidate.recent.dto.RecentlyViewedJobResponse;
import com.guardwork.backend.common.PageResponse;
import com.guardwork.backend.common.exception.AppException;
import com.guardwork.backend.common.exception.ErrorCode;
import com.guardwork.backend.job.search.JobSearchService;
import com.guardwork.backend.job.service.JobPublicationService;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import lombok.RequiredArgsConstructor;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
@RequiredArgsConstructor
public class RecentlyViewedJobService {

    static final int MAX_ENTRIES = 50;
    private static final int MAX_PAGE_SIZE = 20;

    private final RecentlyViewedJobRepository views;
    private final CandidateProfileService profiles;
    private final JobSearchService jobSearch;
    private final Clock clock;

    @Transactional(readOnly = true)
    public PageResponse<RecentlyViewedJobResponse> list(Long userId, int page, int size) {
        UUID candidateId = candidateId(userId);
        int boundedSize = Math.min(Math.max(size, 1), MAX_PAGE_SIZE);
        Page<RecentlyViewedJob> rows = views.findByCandidateIdOrderByViewedAtDescIdDesc(
                candidateId,
                PageRequest.of(Math.max(page, 0), boundedSize));
        Map<Long, JobPublicationService.PublicDetail> details =
                jobSearch.publicDetailsForIds(rows.getContent().stream()
                        .map(RecentlyViewedJob::getJobId)
                        .toList());
        List<RecentlyViewedJobResponse> content = rows.getContent().stream()
                .map(row -> toResponse(row, details.get(row.getJobId())))
                .toList();
        return PageResponse.of(rows, content);
    }

    @Transactional
    public RecentlyViewedJobResponse record(Long userId, Long jobId) {
        UUID candidateId = candidateId(userId);
        if (!jobSearch.isPublicJob(jobId)) {
            throw new AppException(ErrorCode.JOB_NOT_FOUND);
        }
        Instant now = Instant.now(clock);
        views.upsert(candidateId, jobId, now);
        trim(candidateId);
        JobPublicationService.PublicDetail detail =
                jobSearch.publicDetailsForIds(List.of(jobId)).get(jobId);
        return new RecentlyViewedJobResponse(jobId, now, detail != null, detail);
    }

    @Transactional(readOnly = true)
    public long count(Long userId) {
        return views.countByCandidateId(candidateId(userId));
    }

    @Transactional
    public void clear(Long userId) {
        views.deleteByCandidateId(candidateId(userId));
    }

    private void trim(UUID candidateId) {
        List<RecentlyViewedJob> all =
                views.findByCandidateIdOrderByViewedAtDescIdDesc(candidateId);
        if (all.size() > MAX_ENTRIES) {
            views.deleteAll(all.subList(MAX_ENTRIES, all.size()));
        }
    }

    private UUID candidateId(Long userId) {
        CandidateProfile profile = profiles.getOrCreateProfile(userId);
        return profile.getId();
    }

    private RecentlyViewedJobResponse toResponse(
            RecentlyViewedJob row, JobPublicationService.PublicDetail detail) {
        return new RecentlyViewedJobResponse(row.getJobId(), row.getViewedAt(), detail != null, detail);
    }
}
