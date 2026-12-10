package com.guardwork.backend.company.review;

import com.guardwork.backend.common.ApiResponse;
import com.guardwork.backend.common.utils.SecurityUtils;
import com.guardwork.backend.company.review.dto.CompanyReviewResponse;
import com.guardwork.backend.company.review.dto.UpsertCompanyReviewRequest;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/candidate/companies/{companyId}/review")
@RequiredArgsConstructor
public class CandidateCompanyReviewController {

    private final CompanyReviewService service;

    @GetMapping
    public ApiResponse<CompanyReviewResponse> own(@PathVariable Long companyId) {
        return ApiResponse.ok(service.own(SecurityUtils.getCurrentUserId(), companyId));
    }

    @PutMapping
    public ApiResponse<CompanyReviewResponse> upsert(
            @PathVariable Long companyId,
            @Valid @RequestBody UpsertCompanyReviewRequest request) {
        return ApiResponse.ok(
                service.upsert(SecurityUtils.getCurrentUserId(), companyId, request));
    }
}
