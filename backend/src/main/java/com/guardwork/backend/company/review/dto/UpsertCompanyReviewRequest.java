package com.guardwork.backend.company.review.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Size;

public record UpsertCompanyReviewRequest(
        @Min(1) @Max(5) int environmentRating,
        @Min(1) @Max(5) int compensationRating,
        @Min(1) @Max(5) int advancementRating,
        @Min(1) @Max(5) int managementRating,
        @Size(max = 2000) String comment) {}
