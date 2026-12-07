package com.guardwork.backend.report.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** Staff triage decision. OPEN is server-owned and cannot be set by a request. */
public record UpdateReportStatusRequest(
        @NotBlank(message = "Status is required")
        @Pattern(
                regexp = "IN_REVIEW|RESOLVED|REJECTED",
                message = "Status must be IN_REVIEW, RESOLVED or REJECTED")
        String status,

        @Size(max = 2000, message = "Processing outcome must be at most {max} characters")
        String processingOutcome) {}
