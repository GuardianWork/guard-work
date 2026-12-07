package com.guardwork.backend.candidate.recent.dto;

import com.guardwork.backend.job.service.JobPublicationService;
import java.time.Instant;

public record RecentlyViewedJobResponse(
        Long jobId,
        Instant viewedAt,
        boolean available,
        JobPublicationService.PublicDetail job) {}
