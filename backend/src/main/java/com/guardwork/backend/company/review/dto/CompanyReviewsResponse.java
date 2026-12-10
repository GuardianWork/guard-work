package com.guardwork.backend.company.review.dto;

import com.guardwork.backend.common.PageResponse;

public record CompanyReviewsResponse(
        CompanyReviewSummary summary, PageResponse<CompanyReviewResponse> reviews) {}
