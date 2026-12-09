# Fictional Companies and Vietnamese Job Posting fixtures

| Field | Value |
| --- | --- |
| Specification ID | GW-SR-DEV-SEED-COMPANY-JOBS |
| Project | GuardWork |
| Module | Local development fixtures |
| Version | 0.1.0 |
| Status | Draft |
| Owner | GuardWork thesis team |
| Named human approver | Pending |
| Last updated | 2026-11-24 |

## Purpose

Give the thesis team a Vietnamese job catalogue for Candidate search and a role-matched pool of Job Postings for the GW-125 Application demo. The catalogue is intended for local development and isolated thesis demos.

## Requirements

| ID | Requirement |
| --- | --- |
| DEV-CJ-01 | Add eight fictional, verified Companies. Each has a distinct demo account with an active Company Owner membership. Use synthetic employer identities and contact details. Company-wide employee benefits are optional and belong in the existing public profile introduction (`companies.content.introduction`). |
| DEV-CJ-02 | Add 40 Job Postings with approved Published Revisions and application windows open at first insertion. Include at least six postings each for Java backend, software testing, and warehouse coordination, with each role family represented at two or more Companies. Use the remaining postings to cover other roles and sectors. |
| DEV-CJ-03 | Ground each JD in a real job listing. Write the responsibilities, qualifications, and any role-specific benefits in original Vietnamese for the fictional Company. Role-specific benefits are optional and belong in the existing Job Posting Revision description (`content.description`). Omit real employer branding, recruiter contacts, exact workplace addresses, and external application links. Record the source URL for each posting in repository fixture documentation and keep it out of Candidate-facing content. |
| DEV-CJ-04 | Load the reviewed catalogue offline through the existing local seed. Add the catalogue alongside the 100 templated search fixtures and nine existing GW-93 scenarios. Reruns preserve fixture identities, existing application deadlines, and manual edits. |
| DEV-CJ-05 | Implement catalogue preference in GW-125 #05. The bulk Application seed prefers eligible, role-matched postings from the catalogue and uses eligible existing fixture inputs when needed. An Application must reference the eligible Published Revision at its submission time. |

## Verification

- Run the existing local seed on a clean migrated database and verify eight Companies, eight distinct active Owners, and 40 additional Job Postings. Check the role counts and Company distribution, the approved Published Revisions, and valid application windows.
- Find representative new postings through Candidate search and check the displayed descriptions. Check optional benefits where provided in the public Company profile and JD. Use two demo Owners to verify access to their own Company and existing cross-Company restrictions. Verify each description against its recorded source and confirm employer details are fictional.
- Rerun the seed and compare fixture IDs, deadlines, and a manually edited fixture. Confirm the existing search and GW-93 scenarios are still available.
- Run the Application seed with eligible catalogue postings and with catalogue postings absent or ineligible. Verify preference, fallback, and Application eligibility in both cases.

## Scope boundaries

The catalogue reuses the existing Company Membership, Job Posting Revision, and Application contracts. Product behavior, schema, APIs, and authorization are outside the scope of this work. The existing [GW-125 specification](cv-and-application-seed-spec.md) owns the bulk Application workload and CV fixtures.

Design references are [Company-scoped membership](../../architecture/decisions/0001-company-scoped-membership.md), [separate Job Posting Revisions](../../architecture/decisions/0002-separate-job-posting-revisions.md), and the [Job Publishing and Assignment implementation contract](../rec/job-publishing-and-assignment-implementation-contract.md).
