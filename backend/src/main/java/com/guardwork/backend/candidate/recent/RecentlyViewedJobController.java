package com.guardwork.backend.candidate.recent;

import com.guardwork.backend.candidate.recent.dto.RecentlyViewedJobResponse;
import com.guardwork.backend.common.ApiResponse;
import com.guardwork.backend.common.PageResponse;
import com.guardwork.backend.common.utils.SecurityUtils;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/candidate/recently-viewed")
@RequiredArgsConstructor
public class RecentlyViewedJobController {

    private final RecentlyViewedJobService views;

    @GetMapping
    public ApiResponse<PageResponse<RecentlyViewedJobResponse>> list(
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size) {
        return ApiResponse.ok(views.list(SecurityUtils.getCurrentUserId(), page, size));
    }

    @GetMapping("/count")
    public ApiResponse<Long> count() {
        return ApiResponse.ok(views.count(SecurityUtils.getCurrentUserId()));
    }

    @PostMapping("/{jobId}")
    public ApiResponse<RecentlyViewedJobResponse> record(@PathVariable Long jobId) {
        return ApiResponse.ok(views.record(SecurityUtils.getCurrentUserId(), jobId));
    }

    @DeleteMapping
    public ApiResponse<Void> clear() {
        views.clear(SecurityUtils.getCurrentUserId());
        return ApiResponse.ok(null);
    }
}
