package com.guardwork.backend.company.review.dto;

import java.time.Instant;

public record CompanyReviewResponse(
        Long id,
        Long companyId,
        boolean verifiedEmployment,
        int environmentRating,
        int compensationRating,
        int advancementRating,
        int managementRating,
        double overallRating,
        String comment,
        Instant createdAt,
        Instant updatedAt) {}
