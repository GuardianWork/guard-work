# Reference Candidate CVs (GW-125)

This local tool renders seven fictional Vietnamese Candidate profiles using a single
[Typst template](reference-cv.typ). Work experience, projects, and education have
separate sections. Each CV displays “CV mẫu · GuardWork.” The renderer writes files
locally and does not create Candidate accounts, CV records, or Applications.

## Preview and review

Use Python 3.10+ and Typst 0.15.1. The renderer uses Typst's embedded Libertinus Serif
font so installed system fonts cannot change the output. No Python packages are required.

Run the renderer from the repository root and choose a new destination.

```sh
python3 backend/docker/dev-seed/reference-cvs/render.py output/cv/gw-125-preview --draft
```

Review the career content and role coverage in [profiles-v2.json](profiles-v2.json).
Keep Candidate keys, CV keys, and filenames stable when editing profile content.
The source records scenario references and the provenance of synthetic names.

| Scenario key | Sample Job Posting | Tasks and requirements used for the profiles |
| --- | --- | --- |
| J-01 | Kỹ sư Backend Java [Demo] | Develop Spring Boot APIs, write tests, and optimize PostgreSQL queries. The posting asks for two years of Java and SQL experience. |
| J-02 | Điều phối kho [Demo] | Coordinate inbound and outbound schedules, reconcile inventory, and hand off shifts. One year of experience with warehouse management software is preferred. |
| J-03 | Thực tập sinh kiểm thử phần mềm [Demo] | Write test cases, run regression tests, and document defects. The internship requires availability for 20 hours per week. |

A human reviewer must approve all seven profiles before the dataset's
`reviewStatus` is set to `APPROVED`. Render the approved batch without `--draft`
and keep generated PDFs and manifests out of Git.

### Approved reference profiles

The approved default [second revision](profiles-v2.json) adds institution names
and more detail about coursework, work experience, and projects. It preserves
the Candidate keys, CV keys, and filenames from the [original source](profiles.json).

Education uses official names and programs as references. The Candidates, their
attendance, and their career histories are fictional.

- HCMUS computer science and information technology programs.
  [HCMUS admissions](https://tuyensinh.hcmus.edu.vn/nhom-nganh-may-tinh-va-cong-nghe-thong-tin/)
- UIT software engineering and information systems bachelor programs.
  [Software Engineering](https://student.uit.edu.vn/content/cu-nhan-nganh-ky-thuat-phan-mem-ap-dung-tu-khoa-17-2022),
  [Information Systems](https://portal.uit.edu.vn/chuong-trinh-dao-tao/cu-nhan-nganh-he-thong-thong-tin-khoa-15-2020)
- College-level Logistics at the College of Foreign Economic Relations and intermediate-level Logistics at Ho Chi Minh City College of Economics.
  [COFER curriculum](https://cofer.edu.vn/media/Documents/02-khung-ctdt-k25-logistics_15102021032726207_y5vwfaa4.b3q.pdf),
  [HCE curriculum](https://www.kthcm.edu.vn/wp-content/uploads/2023/10/Logistics-trung-cap-cdr_0001_0001.pdf)

The output includes seven PDFs and `manifest.json`. For each CV, the manifest
records `candidateKey`, `cvKey`, and `fileName`, sorted by Candidate key. Resolve
`fileName` relative to the manifest directory. Consumers should check the manifest's
`reviewStatus` before using a batch as approved reference material. The keys are
fixture identifiers for later workflows.

Pass `--profiles path/to/profiles.json` to render a different revision of the set.
With the same input and Typst version, a second render into a new directory
produces the same filenames, manifest, and PDF content. The destination is
published after every CV compiles successfully.

## Check a render

Install Poppler's `pdfinfo` and `pdftotext` and run:

```sh
python3 backend/docker/dev-seed/reference-cvs/test_render.py
```

## Verify a submitted reference CV (GW-125 ticket 03)

From the repository root, render the approved PDFs into a new directory, then run
the HTTP test against the disposable PostgreSQL service.

```sh
python3 backend/docker/dev-seed/reference-cvs/render.py output/cv/gw-125-approved-v2
cd backend
docker compose -f docker-compose.test.yml up -d --wait
./mvnw -Dtest=JobApplicationHttpTest#gw125ReferencePdfSurvivesSourceCvDeletionAndRequiresApplicationAccess \
  -Dguardwork.test.reference-cv-batch=../output/cv/gw-125-approved-v2 test
```

The test uses `C-01` / `CV-01` from the approved manifest. It requests an upload
target, sends the PDF bytes to the in-memory storage adapter used by the HTTP
tests, then registers the CV and submits an Application through the existing APIs.
The Company Owner receives the exact PDF before and after the Candidate deletes
the library CV. An unassigned Recruiter in the same Company receives HTTP 404.
The test runs when the Maven property is set. It requires no Cloudinary account
or credentials and makes no calls to the provider.
