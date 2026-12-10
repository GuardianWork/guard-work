package com.guardwork.backend.candidate.saved.dto;

import com.guardwork.backend.job.service.JobPublicationService;
import java.time.Instant;

public record SavedJobResponse(
        Long jobId,
        Instant savedAt,
        boolean available,
        JobPublicationService.PublicDetail job) {}
