"""Deterministic fictional CV content backed by the reviewed catalogue scenarios."""

from collections import Counter, defaultdict
from copy import copy
from itertools import combinations
from pathlib import Path
from unicodedata import normalize
from uuid import NAMESPACE_URL, uuid5

HERE = Path(__file__).resolve().parent
LEVELS = {"intern": 0, "junior": 1, "experienced": 2, "lead": 3}
EXTRA_PROFILES = [
    "WAREHOUSE",
    "JAVA",
    "WAREHOUSE",
    "JAVA",
    "WAREHOUSE",
    "JAVA",
    "WAREHOUSE",
    "JAVA",
    "WAREHOUSE",
    "WAREHOUSE",
    "JAVA",
    "WAREHOUSE",
    "QA",
    "JAVA",
    "WAREHOUSE",
]
CORE_ROLES = frozenset(EXTRA_PROFILES)
SPECIALIST_ADDITIONS = 5
SECTORS = {
    "software": "Phần mềm",
    "logistics": "Kho vận",
    "business": "Thương mại",
    "mechanical": "Cơ khí",
    "electrical": "Cơ điện",
    "food": "Thực phẩm",
    "design": "Thiết kế",
    "hospitality": "Dịch vụ",
    "culinary": "Ẩm thực",
    "construction": "Xây dựng",
}


def lines(name):
    return [
        line
        for line in (HERE / name).read_text(encoding="utf-8").splitlines()
        if line and not line.startswith("#")
    ]


def table(name, columns):
    return [
        dict(zip(columns.split(), line.split("|"), strict=True)) for line in lines(name)
    ]


def scenarios():
    result = table(
        "scenarios.tsv", "company role tier education context summary work project skills"
    )
    for scenario in result:
        scenario["marker"] = f"CATALOGUE-{scenario['company']}-{scenario['role']}"
    return result


def uid(batch, key):
    return str(uuid5(NAMESPACE_URL, f"guardwork.test/gw125/{batch}/{key}"))


def month(year, number, offset=0):
    year, index = divmod(year * 12 + number - 1 + offset, 12)
    return f"{year:04d}-{index + 1:02d}"


def shift_month(date, offset):
    year, number = map(int, date.split("-"))
    return month(year, number, offset)


def career_dates(school, level, reference, random):
    year = reference.year - (reference.month <= 6)
    duration = int(school["months"])
    study_years = (duration + 11) // 12
    tenure_bonus = random.randrange(3) if level >= 2 else 0
    graduation_year = year - {0: -1, 1: 0, 2: 3, 3: 6}[level] - tenure_bonus
    if school["first_intake"]:
        graduation_year = max(graduation_year, int(school["first_intake"]) + study_years)
    education_start = month(graduation_year - study_years, 9)
    graduation = min(month(graduation_year, 6), shift_month(education_start, duration))
    current = month(reference.year, reference.month)
    if level == 0:
        work_start = shift_month(current, -random.randint(3, 4))
        work_end = shift_month(current, -random.randint(1, 2))
        project_start = shift_month(work_start, -random.randint(2, 4))
        project_end = shift_month(work_start, -1)
        return education_start, None, work_start, work_end, project_start, project_end

    project_end = shift_month(graduation, -random.randint(1, 3))
    project_start = shift_month(project_end, -random.randint(2, 4))
    if level == 1:
        work_start = shift_month(graduation, -random.randint(3, 5))
        work_end = graduation
    else:
        work_start = shift_month(graduation, random.randint(1, 4))
        work_end = (
            shift_month(current, -random.randint(1, 5)) if random.randrange(3) else None
        )
    if work_start > (work_end or current):
        raise ValueError(f"insufficient time for experience after {school['program']}")
    return education_start, graduation, work_start, work_end, project_start, project_end


def profile_slots(sources, count):
    occurrences = Counter(source["marker"] for source in sources)
    slots = list(sources)
    for index in range(count - len(slots)):
        role = EXTRA_PROFILES[index % len(EXTRA_PROFILES)]
        group = [
            source
            for source in sources
            if source["role"] == role and source["tier"] != "intern"
        ]
        source = min(group, key=lambda item: occurrences[item["marker"]])
        occurrences[source["marker"]] += 1
        slots.append(source)
    return slots


def generate(sources, count, reference, random, batch, *, previous=()):
    names = lines("names.txt")
    previous_by_marker = {
        candidate["referenceJobKey"]: candidate
        for candidate in previous
        if candidate["role"] not in CORE_ROLES
    }
    if previous:
        used_names = {candidate["fullName"] for candidate in previous}
        names = [name for name in names if name not in used_names]
    if not len(sources) <= count <= len(names):
        raise ValueError(
            f"Candidate count must be between {len(sources)} and {len(names)}"
        )
    random.shuffle(names)
    schools = table(
        "education.tsv", "group institution program level months first_intake url"
    )
    school_counts = Counter()
    variants = table("variants.tsv", "role focus skill work")
    projects = table("projects.tsv", "role name example_one example_two")
    if previous:
        additions = table(
            "specialist-variants.tsv", "role skill work name example_one example_two"
        )
        variants.extend(additions)
        projects.extend(additions)
    lead_evidence = {
        item["role"]: item
        for item in table("lead-evidence.tsv", "role earlier_role example")
    }
    specialist_evidence = {
        item["role"]: item
        for item in table("specialist-evidence.tsv", "role work_one work_two project")
    }
    options = {}
    project_options = defaultdict(list)
    for project in projects:
        project_options[project["role"]].append(project)
    for source in sources:
        role = source["role"]
        if evidence := specialist_evidence.get(role):
            project_options[role].append(
                {
                    "name": source["context"].capitalize(),
                    "example_one": source["project"],
                    "example_two": evidence["project"],
                }
            )
    project_random = copy(random)
    for role_projects in project_options.values():
        project_random.shuffle(role_projects)
    role_posting_counts = Counter(
        source["role"] for source in sources if source["tier"] != "intern"
    )
    project_offsets = Counter()
    project_indices = {}
    for source in sources:
        role = source["role"]
        role_variants = [variant for variant in variants if variant["role"] == role]
        if previous:
            evidence = specialist_evidence[role]
            existing_work = (
                {"work": evidence["work_one"], "skill": ""},
                {"work": evidence["work_two"], "skill": ""},
            )
            choices = [
                pair
                for pair in combinations([*role_variants, *existing_work], 2)
                if any(item["skill"] for item in pair)
            ]
            used_project = previous_by_marker[source["marker"]]["projects"][0]["name"]
            role_projects = project_options[role]
            role_projects[:] = [
                project for project in role_projects if project["name"] != used_project
            ]
            if min(len(choices), len(role_projects)) < SPECIALIST_ADDITIONS:
                raise ValueError(f"expected enough unused career examples for {role}")
        else:
            choices = list(combinations(role_variants, 2)) or [()]
        random.shuffle(choices)
        options[source["marker"]] = iter(choices)
        if source["tier"] != "intern":
            pool_size = len(project_options.get(role, ()))
            if not pool_size:
                raise ValueError(f"expected project options for {role}")
            # Spread starting projects across the pool so postings see different options.
            project_indices[source["marker"]] = (
                project_offsets[role] * pool_size // role_posting_counts[role]
            )
            project_offsets[role] += 1

    candidates = []
    slots = sources * SPECIALIST_ADDITIONS if previous else profile_slots(sources, count)
    for index, source in enumerate(slots, 1):
        marker = source["marker"]
        variation = next(options[marker], None)
        if variation is None:
            raise ValueError(f"insufficient career variations for {marker}")
        eligible = [
            school for school in schools if school["group"] == source["education"]
        ]
        school = min(
            random.sample(eligible, len(eligible)),
            key=lambda item: school_counts[item["group"], item["institution"]],
        )
        school_counts[school["group"], school["institution"]] += 1

        name = names[index - 1]
        index += len(previous)
        key = f"C-{index:03d}"
        level = LEVELS[source["tier"]]
        (
            education_start,
            education_end,
            work_start,
            work_end,
            project_start,
            project_end,
        ) = career_dates(school, level, reference, random)

        skills = source["skills"].split(",") + [
            item["skill"] for item in variation if item["skill"]
        ]
        if source["role"] == "JAVA":
            skills += ["Java", "Spring Boot", "JUnit"]
        if source["role"] == "QA" and level > 0:
            skills += ["Kiểm thử API", "Kiểm thử web", "Postman"]
        sector = SECTORS[source["education"]]
        role_title = source["title"].split(" — ")[0]
        work_title = (
            "Thực tập sinh"
            if level == 0
            else "Thực hành nghề"
            if level == 1
            else role_title
        )
        summary = source["summary"]
        work_highlights = [source["work"]]
        project_name = source["context"].capitalize()
        project_highlights = [source["project"]]
        if variation:
            work_highlights.extend(item["work"] for item in variation)
            if level == 0:
                project_highlights.append(
                    "Chuẩn bị bộ dữ liệu thử và lưu ảnh màn hình cùng các bước "
                    "thao tác để người hướng dẫn chạy lại ca kiểm thử."
                )
            elif not previous:
                summary += (
                    f" Công việc bao gồm {variation[0]['focus']} "
                    f"và {variation[1]['focus']}."
                )
        else:
            evidence = specialist_evidence[source["role"]]
            work_highlights.extend((evidence["work_one"], evidence["work_two"]))
        if marker in project_indices:
            role_projects = project_options[source["role"]]
            role_project = role_projects[project_indices[marker] % len(role_projects)]
            project_indices[marker] += 1
            project_name = role_project["name"]
            project_highlights = [
                role_project["example_one"], role_project["example_two"]
            ]
        organization = (
            f"Công ty TNHH {sector} {name.split()[0]} "
            f"{['Lam', 'An', 'Minh'][index % 3]}"
        )
        experience = [
            {
                "organization": organization,
                "role": work_title,
                "startMonth": work_start,
                "endMonth": work_end,
                "highlights": work_highlights,
            }
        ]
        if level == 3:
            earlier = lead_evidence[source["role"]]
            promotion = shift_month(work_start, random.randint(21, 31))
            if promotion > (work_end or month(reference.year, reference.month)):
                raise ValueError(f"insufficient time for promotion to {role_title}")
            experience[0]["startMonth"] = promotion
            earlier_example = (
                work_highlights.pop(1)
                if variation and not previous
                else earlier["example"]
            )
            experience.append(
                {
                    "organization": organization,
                    "role": earlier["earlier_role"],
                    "startMonth": work_start,
                    "endMonth": shift_month(promotion, -1),
                    "highlights": [earlier_example],
                }
            )
        if source["role"] == "QA" and any(
            "Playwright" in line for line in work_highlights + project_highlights
        ):
            skills.append("Playwright")
        candidates.append(
            {
                "candidateKey": key,
                "candidateId": uid(batch, key),
                "username": f"demo_gw125_{batch}_{index:03d}",
                "email": f"gw125-{batch}-{index:03d}@demo.guardwork.test",
                "phone": f"09001{index:05d}",
                "fullName": name,
                "targetRole": role_title,
                "referenceJobKey": marker,
                "role": source["role"],
                "level": level,
                "projectsFirst": level < 2,
                "summary": summary,
                "skills": list(dict.fromkeys(skills)),
                "experience": experience,
                "projects": [
                    {
                        "name": project_name,
                        "startMonth": project_start,
                        "endMonth": project_end,
                        "highlights": project_highlights,
                    }
                ],
                "education": [
                    {
                        "institution": school["institution"],
                        "program": f"{school['level']} · {school['program']}",
                        "level": school["level"],
                        "officialSource": school["url"],
                        "startMonth": education_start,
                        "endMonth": education_end,
                    }
                ],
                "cv": {
                    "key": f"CV-{index:03d}",
                    "id": uid(batch, f"CV-{index:03d}"),
                    "fileName": f"gw125-bulk-{index:03d}.pdf",
                },
            }
        )
    validate_distinct([*previous_by_marker.values(), *candidates])
    return candidates, [
        {
            "group": school["group"],
            "institution": school["institution"],
            "program": school["program"],
            "level": school["level"],
            "count": school_counts[school["group"], school["institution"]],
            "eligibleSchools": len(
                {
                    other["institution"]
                    for other in schools
                    if other["group"] == school["group"]
                }
            ),
        }
        for school in schools
    ]


def normalized(items):
    return tuple(
        sorted(normalize("NFC", " ".join(item.casefold().split())) for item in items)
    )


def validate_distinct(candidates):
    seen = set()
    by_source = defaultdict(list)
    for candidate in candidates:
        # Compare substantive evidence independently of names, employers and dates.
        signature = (
            normalized(
                line for work in candidate["experience"] for line in work["highlights"]
            ),
            normalized(
                line
                for project in candidate["projects"]
                for line in project["highlights"]
            ),
            normalized(candidate["skills"]),
        )
        marker = candidate["referenceJobKey"]
        if signature in seen or any(
            sum(left != right for left, right in zip(signature, previous)) < 2
            for previous in by_source[marker]
        ):
            raise ValueError(f"insufficient distinct career content for {marker}")
        seen.add(signature)
        by_source[marker].append(signature)
