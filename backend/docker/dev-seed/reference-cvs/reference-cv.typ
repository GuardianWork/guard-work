#let candidate = json(bytes(sys.inputs.at("candidate")))
#set document(title: candidate.fullName)
#set page(
  paper: "a4",
  margin: (x: 23mm, top: 22mm, bottom: 24mm),
  footer: align(center, text(9pt, fill: rgb("#425466"))[CV mẫu · GuardWork]),
)
#set text(font: "Libertinus Serif", lang: "vi", size: 12pt, fill: rgb("#202C35"))
#set par(leading: 0.65em)
#set list(indent: 0.75em, spacing: 0.4em)
#show heading.where(level: 1): set text(size: 14pt, fill: rgb("#205A57"))

#let month-label(month) = if month == none {
  "Hiện tại"
} else {
  month.slice(5) + "/" + month.slice(0, 4)
}
#let dated-entry(item, title, subtitle: none) = block(above: 0.75em)[
  #strong(title)
  #if subtitle != none [ · #subtitle]
  #linebreak()
  #text(size: 10pt, fill: rgb("#425466"))[
    #month-label(item.startMonth) - #month-label(item.endMonth)
  ]
  #for highlight in item.at("highlights", default: ()) {
    list.item(highlight)
  }
]

#text(29pt, weight: "bold", fill: rgb("#18383A"), candidate.fullName)
#v(0.15em)
#text(15pt, candidate.targetRole)
#linebreak()
#text(11pt, fill: rgb("#425466"), candidate.email)

#v(0.6em)
#line(length: 100%, stroke: 0.7pt + rgb("#B7CBC9"))

= Tóm tắt
#candidate.summary

= Kỹ năng
#candidate.skills.join(" · ")

#let experience = if candidate.experience.len() > 0 [
  = Kinh nghiệm làm việc
  #for item in candidate.experience {
    dated-entry(item, item.role, subtitle: item.organization)
  }
]

#let projects = if candidate.projects.len() > 0 [
  = Dự án
  #for item in candidate.projects {
    dated-entry(item, item.name)
  }
]

#if candidate.at("projectsFirst", default: false) [
  #projects
  #experience
] else [
  #experience
  #projects
]

#if candidate.education.len() > 0 [
  = Học vấn
  #for item in candidate.education {
    dated-entry(item, item.program, subtitle: item.at("institution", default: none))
  }
]
