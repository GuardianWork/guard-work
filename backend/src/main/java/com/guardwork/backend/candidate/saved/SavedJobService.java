package com.guardwork.backend.candidate.saved;

import com.guardwork.backend.candidate.CandidateProfile;
import com.guardwork.backend.candidate.CandidateProfileService;
import com.guardwork.backend.candidate.saved.dto.SavedJobResponse;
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
public class SavedJobService {

    private static final int MAX_PAGE_SIZE = 20;

    private final SavedJobRepository savedJobs;
    private final CandidateProfileService profiles;
    private final JobSearchService jobSearch;
    private final Clock clock;

    @Transactional(readOnly = true)
    public PageResponse<SavedJobResponse> list(Long userId, int page, int size) {
        UUID candidateId = candidateId(userId);
        int boundedSize = Math.min(Math.max(size, 1), MAX_PAGE_SIZE);
        int boundedPage = Math.max(page, 0);
        Page<SavedJob> rows = savedJobs.findByCandidateIdOrderBySavedAtDescIdDesc(
                candidateId,
                PageRequest.of(boundedPage, boundedSize));
        Map<Long, JobPublicationService.PublicDetail> details =
                jobSearch.publicDetailsForIds(rows.getContent().stream().map(SavedJob::getJobId).toList());
        List<SavedJobResponse> content = rows.getContent().stream()
                .map(row -> toResponse(row, details.get(row.getJobId())))
                .toList();
        return PageResponse.of(rows, content);
    }

    @Transactional
    public SavedJobResponse save(Long userId, Long jobId) {
        UUID candidateId = candidateId(userId);
        if (!jobSearch.isPublicJob(jobId)) {
            throw new AppException(ErrorCode.JOB_NOT_FOUND);
        }
        SavedJob row = savedJobs.findByCandidateIdAndJobId(candidateId, jobId)
                .orElseGet(() -> {
                    SavedJob created = new SavedJob();
                    created.setCandidateId(candidateId);
                    created.setJobId(jobId);
                    created.setSavedAt(Instant.now(clock));
                    return savedJobs.save(created);
                });
        return toResponse(row, jobSearch.publicDetailsForIds(List.of(jobId)).get(jobId));
    }

    @Transactional
    public void remove(Long userId, Long jobId) {
        savedJobs.deleteByCandidateIdAndJobId(candidateId(userId), jobId);
    }

    @Transactional(readOnly = true)
    public long count(Long userId) {
        return savedJobs.countByCandidateId(candidateId(userId));
    }

    @Transactional(readOnly = true)
    public boolean isSaved(Long userId, Long jobId) {
        return savedJobs.existsByCandidateIdAndJobId(candidateId(userId), jobId);
    }

    private UUID candidateId(Long userId) {
        CandidateProfile profile = profiles.getOrCreateProfile(userId);
        return profile.getId();
    }

    private SavedJobResponse toResponse(
            SavedJob row, JobPublicationService.PublicDetail detail) {
        return new SavedJobResponse(row.getJobId(), row.getSavedAt(), detail != null, detail);
    }
}
