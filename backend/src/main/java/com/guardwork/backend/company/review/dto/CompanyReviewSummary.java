package com.guardwork.backend.company.review.dto;

public record CompanyReviewSummary(
        long count,
        double overallAverage,
        double environmentAverage,
        double compensationAverage,
        double advancementAverage,
        double managementAverage) {

    public static CompanyReviewSummary empty() {
        return new CompanyReviewSummary(0, 0, 0, 0, 0, 0);
    }
}
