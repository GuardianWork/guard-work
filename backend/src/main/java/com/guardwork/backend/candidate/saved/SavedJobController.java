package com.guardwork.backend.candidate.saved;

import com.guardwork.backend.candidate.saved.dto.SavedJobResponse;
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
@RequestMapping("/api/candidate/saved-jobs")
@RequiredArgsConstructor
public class SavedJobController {

    private final SavedJobService savedJobs;

    @GetMapping
    public ApiResponse<PageResponse<SavedJobResponse>> list(
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "10") int size) {
        return ApiResponse.ok(savedJobs.list(SecurityUtils.getCurrentUserId(), page, size));
    }

    @GetMapping("/count")
    public ApiResponse<Long> count() {
        return ApiResponse.ok(savedJobs.count(SecurityUtils.getCurrentUserId()));
    }

    @GetMapping("/{jobId}/saved")
    public ApiResponse<Boolean> isSaved(@PathVariable Long jobId) {
        return ApiResponse.ok(savedJobs.isSaved(SecurityUtils.getCurrentUserId(), jobId));
    }

    @PostMapping("/{jobId}")
    public ApiResponse<SavedJobResponse> save(@PathVariable Long jobId) {
        return ApiResponse.ok(savedJobs.save(SecurityUtils.getCurrentUserId(), jobId));
    }

    @DeleteMapping("/{jobId}")
    public ApiResponse<Void> remove(@PathVariable Long jobId) {
        savedJobs.remove(SecurityUtils.getCurrentUserId(), jobId);
        return ApiResponse.ok(null);
    }
}
