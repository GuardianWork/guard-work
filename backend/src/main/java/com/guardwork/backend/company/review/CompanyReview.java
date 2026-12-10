package com.guardwork.backend.company.review;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.PreUpdate;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.Setter;

@Getter
@Setter
@NoArgsConstructor
@Entity
@Table(name = "company_reviews")
public class CompanyReview {

    @Id
    @GeneratedValue(strategy = GenerationType.IDENTITY)
    private Long id;

    @Column(name = "company_id", nullable = false)
    private Long companyId;

    @Column(name = "candidate_id", nullable = false)
    private UUID candidateId;

    @Column(name = "environment_rating", nullable = false)
    private int environmentRating;

    @Column(name = "compensation_rating", nullable = false)
    private int compensationRating;

    @Column(name = "advancement_rating", nullable = false)
    private int advancementRating;

    @Column(name = "management_rating", nullable = false)
    private int managementRating;

    @Column(name = "comment")
    private String comment;

    @Column(name = "created_at", nullable = false)
    private Instant createdAt = Instant.now();

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt = Instant.now();

    public double overallRating() {
        return (environmentRating + compensationRating + advancementRating + managementRating) / 4.0;
    }

    @PreUpdate
    public void onUpdate() {
        updatedAt = Instant.now();
    }
}
