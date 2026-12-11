package com.guardwork.backend.company.review;

import com.guardwork.backend.common.ApiResponse;
import com.guardwork.backend.company.review.dto.CompanyReviewsResponse;
import jakarta.servlet.http.HttpServletResponse;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/companies/public/{companyId}/reviews")
@RequiredArgsConstructor
public class PublicCompanyReviewController {

    private final CompanyReviewService service;

    @GetMapping
    public ApiResponse<CompanyReviewsResponse> list(
            @PathVariable Long companyId,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size,
            HttpServletResponse response) {
        response.setHeader("Cache-Control", "no-store");
        return ApiResponse.ok(service.list(companyId, page, size));
    }
}
