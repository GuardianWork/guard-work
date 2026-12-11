# GW-125 — Reproducible Candidate CVs and Application fixtures

| Field | Value |
| --- | --- |
| Specification ID | GW-SR-DEV-SEED-CV-APPLICATIONS |
| Project / issue | GuardWork / GW-125 |
| Module | Local development fixtures |
| Version | 0.1.0 |
| Status | Draft |
| Owner | GuardWork thesis team |
| Named human approver | Pending |
| Last updated | 2026-11-24 |

## Problem Statement

GuardWork needs enough Applications to demonstrate and verify Job Posting and Company lists, status filters, and pagination. The existing local seed creates many Job Postings but only a few companion Applications for notifications. It stores demo CV metadata and placeholder storage identifiers. The team needs Candidate-owned Vietnamese CVs they can inspect, reproduce, and reuse across eligible Job Postings. Bulk fixtures must preserve the Application Snapshot, submission timing, and Application Status History so that a realistic-looking demo also respects GuardWork's business rules.

## Solution

Create a repeatable local workflow that uses all 40 catalogue Job Postings to generate approximately 200 fictional Candidates. Render a Vietnamese PDF for each Candidate's source CV with the shared Typst template. Generate exactly 1,000 distinct Applications and let an authorized Company Owner download each submitted CV through the existing development app. Keep the dedicated PDF-backed API smoke cases for focused verification.

## User Stories

1. As a thesis team member, I want to review seven structured CV profiles so that I can correct the content before approving the reference PDFs.
2. As a thesis team member, I want candidate names in natural Vietnamese with diacritics so that demo data is readable.
3. As a thesis team member, I want the origin of Candidate and experience organization names recorded so that I can explain how they were selected.
4. As a reviewer, I want work experience and academic projects shown as separate sections so that I can tell where each skill was exercised.
5. As a reviewer, I want each career scenario grounded in a Job Posting so that I can assess the relevance of its tasks and skills.
6. As a reviewer, I want varied experience levels across Java Backend, warehouse coordination, and software testing so that the demo covers distinct Candidate profiles.
7. As a reviewer, I want normal names and a consistent “CV mẫu · GuardWork” footer so that each CV is easily read and identified as sample data.
8. As a maintainer, I want one structured profile per Candidate so that edits flow into the corresponding Typst PDF and mapping.
9. As a maintainer, I want Candidate identifiers and CV filenames to be stable so that I can reproduce and inspect a fixture across runs.
10. As a maintainer, I want to configure Candidate and Application counts, a generation seed, and a reference time so that I can create a small review set or a larger dataset.
11. As a maintainer, I want CV generation and Application generation to be separate steps so that multiple Applications can reuse a Candidate's CV.
12. As a maintainer, I want eligible Candidate–Job Posting pairs counted before loading so that an infeasible target fails with a clear explanation.
13. As a maintainer, I want a rerun to preserve existing fixture identities and manual changes so that I can continue a local demo without resetting unrelated work.
14. As a Candidate, I want my seeded Application to reflect the Job Posting Revision available when I applied so that later revisions leave my Application Snapshot intact.
15. As a Candidate, I want the same source CV to support Applications to several Job Postings so that the fixture exercises the real ownership model.
16. As a tester, I want the submitted CV to follow the existing shared-CV access rules so that a Company Owner can verify what the Candidate submitted.
17. As a Company Owner, I want selected Job Postings with empty, partial, full, and multi-page Application lists so that I can demonstrate pagination boundaries.
18. As a Recruiter, I want mixed Application statuses and useful per-status counts so that I can demonstrate status filters for Job Postings assigned to me.
19. As a tester, I want Applications with coherent history and current status so that status details can be checked against an expected result.
20. As a tester, I want authorized and unauthorized CV reads covered so that test storage does not obscure GuardWork's access rules.
21. As a tester, I want PDF-backed smoke cases clearly identified so that I can choose the correct fixtures for upload, submission, and download checks.
22. As a developer, I want the generator and its output restricted to local development or isolated testing so that I can demonstrate the feature without using real Candidate data.

## Implementation Decisions

- Use the seven approved Candidate CVs as the reference set for the PDF template and output mapping. Use the [revised reference profiles](../../../backend/docker/dev-seed/reference-cvs/profiles-v2.json) as the bulk content benchmark. Give each Candidate role-relevant skills, dated education with a school and program, and dated work, projects, or practical training with concrete examples of what the Candidate did and the tools or methods they used. Keep the examples consistent with the Candidate's experience.
- Store a structured profile per Candidate, with display name, contact placeholder, target role, skills, dated education, dated work experience or projects, and stable CV key and filename. Retain the scenario reference separately from the Candidate's actual Applications.
- Use official school sources to verify the institution name, program, and qualification level. Candidate attendance and career history are fictional. Among schools that fit a Candidate's education scenario, prefer the least represented eligible schools and use the generation seed to break ties. Apply no prestige weights or preferred-school list. Preserve plausible choices when a program or qualification has few suitable providers.
- Use the pinned Faker.js Vietnamese locale as a source of name components. Finalize names offline and store the reviewed results. Generate experience organization names from the Vietnamese company naming pattern with role-appropriate sector descriptors. Keep names consistent across profile, PDF, and Application Snapshot. Validate distinct display names within the generated batch for this demo and use stable keys as identities. Use dedicated sample contact values.
- Start with one Vietnamese CV PDF template in Typst, aiming for one page per CV. Lead with projects for early-career applicants and with work experience when it is the stronger evidence. Produce a Candidate-to-CV mapping so the PDF can be associated with the correct account independently of the display name.
- Make the bulk generator deterministic for a given reference time, seed, generator version, and scenario inputs. Expand reviewed role and experience patterns into coherent profiles, keeping dated evidence consistent with what the Candidate could have submitted. Use one source CV per Candidate for the initial workload.
- Use each of the 40 catalogue Job Postings as a source of work and skill requirements for at least one Candidate profile. Distribute Candidates unevenly so role groups with more eligible Job Postings can supply more Applications. A Job Posting can inform a CV and still have an empty Application list.
- Compare normalized work experience, projects, and skills across the entire batch to reject duplicate career content. Ignore identity, contact values, and filenames in this comparison. For Candidates generated from the same Job Posting, require meaningful differences in at least two of those three sections. Fail before import if the generator cannot produce enough distinct profiles.
- Target approximately 200 Candidates and exactly 1,000 distinct Candidate–Job Posting pairs for the initial bulk run. Five Applications per Candidate is a planning average. Allocate per-job counts by test need and available eligible pairs. Include representative empty results and count boundaries around the existing default page size of 20. Treat these counts as test inputs.
- Put catalogue selection in GW-125 #05. Prefer catalogue Job Postings and use existing fixture inputs as fallbacks when eligible. Match the Candidate's role and any explicit seniority requirement. Check the available pairs before uploading PDFs or importing the batch. If capacity is insufficient, report the eligible pair count and indicate which role groups lack eligible pairs.
- Generate Applications only against an approved published Revision available to the Candidate at the submission time. Reject duplicate pairs, ineligible same-Company membership, mismatched Company or Revision, and invalid dates. Copy submitted Candidate, Job Posting and CV context into an immutable Application Snapshot. Derive status and history from permitted dated transitions and authorized actors. Preserve the current semantics for terminal outcomes and authorized processing after expiry or closure.
- Store generated PDFs in the project's existing Cloudinary account using protected access and fixture-specific asset identifiers. Use the same Cloudinary configuration for the importer and the local backend. Each Application shares its Candidate's source CV with the receiving Company through an access grant. Keep the bulk workload and the focused API smoke cases identifiable separately.
- Prefer the existing local seed entry point for persisted fixtures. Wait for Flyway, resolve stable fixture keys before inserting dependents, validate the available workload before applying it, and keep database writes atomic on failure. Coordinate reruns through stable identity and clear collision handling. Preserve existing data and manual actions. Local fixture configuration stays separate from Flyway migrations and production execution.
- Reuse existing backend APIs, storage contracts, roles, and database constraints. The proposed workflow consumes approved Job Publishing and Application behavior without changing those contracts.

## Testing Decisions

- Use the existing local seed entry point against PostgreSQL as the primary bulk seam. Check observable output, imported counts, references, history, and rerun behavior. Existing development-seed and Application migration tests provide prior art.
- Build the same small input twice and compare logical keys, profile content and output mappings. Verify all reference PDFs open, display Vietnamese diacritics, and agree with their Candidate profiles. Assess legibility on the seven reviewed reference CVs.
- Review one bulk CV per source Job Posting for relevance, legibility, and level of detail against the revised reference CVs. Automatically verify every generated PDF opens and matches its Candidate profile. Verify the coverage and career-content diversity rules across the batch.
- Check that every education entry uses a verified school and program at the stated level. Report counts by school, program, and qualification level. Check for avoidable concentration and identify scenarios with limited eligible schools.
- Verify the bulk workload reaches 1,000 unique eligible pairs. Check for missing Application Snapshots, missing initial history, invalid time windows, wrong Companies or Revisions, and final status/history disagreement. Run the seed twice and verify stable counts and identities. Exercise an infeasible target or collision and confirm the failure leaves persisted rows consistent.
- Reuse existing Application HTTP integration tests or their seam for list and filter checks, stable ordering across pages, empty results, and cross-Company or unassigned Recruiter isolation. Verify a full page and the first record on the following page, with no omitted or duplicated Applications.
- Verify that a Company Owner can download a generated bulk CV from an authorized Application in the development app. Keep the focused Candidate CV and Application HTTP smoke cases for PDF upload, submission, download, and access control. Verify the shared-CV behavior after source deletion. Scope provider-dependent checks to fixture assets and keep the database local.

## Out of Scope

- Market-representative application volume, conversion rates, or hiring forecasts.
- Production seeding, real Candidate CVs, or redistribution of personal documents.
- A 1,000-upload storage load test, provider capacity benchmarks, and a new CV parser or ranking feature.
- Changes to Job Posting behavior, submission rules, authorization, CV storage architecture, database schema, or production API contracts.
- Replacing existing moderation, search, or notification fixture scenarios.

## Further Notes

- Related product documents include [Candidate CV Upload](../can/candidate-cv-upload-spec.md), [Application Submission](../can/application-submission-spec.md), [Application Lifecycle Completion](../rec/application-lifecycle-completion-spec.md), [Recruiter Application Listing](../../backend/recruiter-application-listing.md), and [Separate Job Posting Revisions](../../architecture/decisions/0002-separate-job-posting-revisions.md).
- On 2026-11-24 the requester confirmed the bulk scope recorded above, including coverage of all 40 source Job Postings, downloadable PDFs, diversity checks, and moving catalogue selection into GW-125 #05. Implementation is on hold until the requester asks to start.
- PDF generation and seed import should report what they created so a reviewer can verify the run without reading generator internals.
