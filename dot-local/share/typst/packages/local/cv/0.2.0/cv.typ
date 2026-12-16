// cv.typ — Reusable CV template with sidebar, header, and color-cycling sections
// Usage:
//   #import "@local/cv:0.2.0": cv, heading, entry, sidebar-entry
//   #show: cv.with(
//     first-name: "ada",
//     last-name: "example",
//     subtitle: "student på eksempel vgs",
//     street: "Eksempelveien 1",
//     zip: "0000",
//     city: "Eksempelby",
//     email: "ada@example.com",
//     phone: "+47 000 00 000",
//     photo: image("face.jpeg"),
//   )
//   #sidebar-entry[språk][norsk morsmål \ english flytende]
//   #sidebar-entry[interesser][dyr, snowboard, trening]
//
//   #heading("utdannelse")
//   #entry(start: 2024, title: "Studiespesialiserende", location: "Eksempel vgs")
//   #entry(start: 2021, title: "Eksempel AS", location: "Oslo")[
//     _Senior Firmware Design Engineer_
//     - CI/CD pipelines
//   ]
//
// Optional cv() arguments: country, links: (("https://…", "label"), …),
// accent-letters (number of leading letters in the accent colour).

// ── Color palette ──────────────────────────────────────
#let default-accent-colors = (
  rgb("#66D9EE"), // blue
  rgb("#FFC0CB"), // pink
  rgb("#FE9720"), // orange
  rgb("#A7E22E"), // green
  rgb("#9358FE"), // purple
  rgb("#36AF90"), // aquamarine
)

#let default-gray-dark  = rgb("#333333")
#let default-gray-mid   = rgb("#4D4D4D")
#let default-gray-light = rgb("#999999")
#let default-date-color = rgb("#A4A4A4")
#let default-header-bg  = rgb("#4D4D4D")

// ── State ──────────────────────────────────────────────
#let color-counter = counter("section-color")
#let accent-state = state("cv-accent-colors", default-accent-colors)
#let gray-dark-state = state("cv-gray-dark", default-gray-dark)
#let accent-letters-state = state("cv-accent-letters", 1)
#let heading-gap-state = state("cv-heading-gap", 1em)

// State to collect sidebar entries from the body
#let sidebar-state = state("cv-sidebar-sections", ())

// ── Sidebar entry (exported) ───────────────────────────
// Call in body to add a section to the sidebar.
// Renders nothing in the main flow; content appears in the sidebar.
#let sidebar-entry(title, body) = {
  sidebar-state.update(old => old + ((title: title, body: body),))
}

// ── Section heading (exported) ─────────────────────────
#let heading(title) = {
  color-counter.step()
  context v(heading-gap-state.get())
  context {
    let colors = accent-state.get()
    let gd = gray-dark-state.get()
    let idx = calc.rem(color-counter.get().first() - 1, colors.len())
    let col = colors.at(idx)
    let n = calc.min(accent-letters-state.get(), title.clusters().len())
    let head = title.clusters().slice(0, n).join()
    let tail = title.clusters().slice(n).join()
    text(
      size: 16pt,
      weight: "bold",
      fill: gd,
    )[#text(fill: col, head)#tail]
  }
  v(0.5em)
}

// ── Entry helper (exported) ────────────────────────────
#let entry(
  start: none,
  end: none,
  title: "",
  location: "",
  description: "",
  gray-light: default-gray-light,
  ..body,
) = {
  // Positional content is the entry body; it takes precedence over `description`.
  let description = if body.pos().len() > 0 { body.pos().first() } else { description }
  let date-display = if start == none { [] } else {
    let s = if type(start) == int { str(start) } else { start }
    if end != none {
      let e = if type(end) == int { str(end) } else { end }
      [#s\u{2013}#e]
    } else {
      [#s\u{2013}#hide[0000]]
    }
  }
  grid(
    columns: (auto, 1fr),
    column-gutter: 1.2em,
    text(size: 10pt, fill: gray-light, font: "IBM Plex Mono", date-display),
    {
      if title != "" or location != "" {
        [*#title* #h(1fr) #text(size: 9pt, fill: gray-light, location)]
      }
      if description != "" and description != none {
        if title != "" or location != "" { linebreak() }
        description
      }
      v(6pt)
    },
  )
}

// ── Localized labels ───────────────────────────────────
#let locale-labels(lang) = {
  if lang == "nb" or lang == "nn" or lang == "no" {
    (contact: "kontaktinfo", updated: "Sist oppdatert")
  } else if lang == "sv" {
    (contact: "kontaktinfo", updated: "Senast uppdaterad")
  } else if lang == "da" {
    (contact: "kontaktinfo", updated: "Sidst opdateret")
  } else if lang == "de" {
    (contact: "Kontaktinfo", updated: "Zuletzt aktualisiert")
  } else if lang == "fr" {
    (contact: "contact", updated: "Dernière mise à jour")
  } else {
    (contact: "contact info", updated: "Last updated")
  }
}

// ── Localized month names ──────────────────────────────
#let locale-months(lang) = {
  if lang == "nb" or lang == "nn" or lang == "no" {
    ("januar", "februar", "mars", "april", "mai", "juni",
     "juli", "august", "september", "oktober", "november", "desember")
  } else if lang == "sv" {
    ("januari", "februari", "mars", "april", "maj", "juni",
     "juli", "augusti", "september", "oktober", "november", "december")
  } else if lang == "da" {
    ("januar", "februar", "marts", "april", "maj", "juni",
     "juli", "august", "september", "oktober", "november", "december")
  } else if lang == "de" {
    ("Januar", "Februar", "März", "April", "Mai", "Juni",
     "Juli", "August", "September", "Oktober", "November", "Dezember")
  } else if lang == "fr" {
    ("janvier", "février", "mars", "avril", "mai", "juin",
     "juillet", "août", "septembre", "octobre", "novembre", "décembre")
  } else {
    ("January", "February", "March", "April", "May", "June",
     "July", "August", "September", "October", "November", "December")
  }
}

// ── Main show rule ─────────────────────────────────────
#let cv(
  // Identity
  first-name: none,
  last-name: none,
  subtitle: none,
  // Contact
  street: none,
  zip: none,
  city: none,
  country: none,
  email: none,
  phone: none,
  // Sidebar
  photo: none,                       // pass image(...) content
  links: (),                         // array of (url, label) pairs, shown under contact
  accent-letters: 1,                 // leading letters of each heading in the accent colour
  // Density
  text-size: 10pt,
  leading: 0.9em,
  sidebar-gap: 0.8cm,                // space above each sidebar section
  sidebar-text-size: 9pt,
  spacing: 1.2em,                    // space between paragraphs
  top-margin: 5cm,
  right-margin: 1.5cm,
  bottom-margin: 1.5cm,
  heading-gap: 1em,                  // space above each section heading
  // Style
  font: "IBM Plex Sans",
  heading-font: "IBM Plex Sans",
  accent-colors: default-accent-colors,
  gray-dark: default-gray-dark,
  gray-mid: default-gray-mid,
  gray-light: default-gray-light,
  date-color: default-date-color,
  header-bg: default-header-bg,
  last-updated: datetime.today(),    // datetime, string, or none to hide
  lang: "nb",
  // Sidebar layout
  sidebar-width: 3.6cm,
  sidebar-padding: 1.5cm,
  // Content
  body,
) = {
  accent-state.update(accent-colors)
  gray-dark-state.update(gray-dark)
  accent-letters-state.update(accent-letters)
  heading-gap-state.update(heading-gap)

  let labels = locale-labels(lang)

  // ── Page setup ───────────────────────────────────────
  let total-sidebar = sidebar-padding + sidebar-width + sidebar-padding
  set page(
    paper: "a4",
    margin: (left: total-sidebar, top: top-margin, right: right-margin, bottom: bottom-margin),
    // The header and the sidebar show on the first page only.
    background: context if here().page() == 1 {
      // ── Header (full width dark bar) ───────────────────
      let full-name-first = if first-name != none { first-name } else { "" }
      let full-name-last = if last-name != none { last-name } else { "" }

      place(
        top + left,
        block(
          width: 21cm,
          height: 4cm,
          fill: header-bg,
          align(center + horizon, {
            text(
              size: 40pt,
              fill: white,
              font: font,
              weight: "thin",
            )[#full-name-first]
            text(
              size: 40pt,
              fill: white,
              font: font,
              weight: "regular",
            )[ #full-name-last]
            if subtitle != none {
              linebreak()
              text(
                size: 14pt,
                fill: white,
                font: font,
                weight: "thin",
              )[#subtitle]
            }
          }),
        ),
      )

      // ── Last Updated ─────────────────────────────────────
      if last-updated != none {
        let date-str = if type(last-updated) == datetime {
          let months = locale-months(lang)
          let d = str(last-updated.day())
          let m = months.at(last-updated.month() - 1)
          let y = str(last-updated.year())
          if lang in ("nb", "nn", "no", "da", "de") { d + ". " + m + " " + y } else { d + " " + m + " " + y }
        } else {
          last-updated
        }
        place(
          top + right,
          dx: -1cm,
          dy: 0.2cm,
          text(
            size: 8pt,
            fill: date-color,
            font: font,
            weight: "thin",
          )[#labels.updated #date-str],
        )
      }
    },
    foreground: {
      // ── Sidebar (in foreground so state is available) ─────
      context if here().page() == 1 {
        let sections = sidebar-state.get()
        place(
          top + left,
          dx: sidebar-padding,
          dy: 4cm,
          block(width: sidebar-width, {
            set align(right)
            set text(size: sidebar-text-size, font: font, fill: gray-mid)

            v(1cm)

            // Photo
            if photo != none {
              block(
                clip: true,
                width: 100%,
                stroke: 0.5pt + gray-light,
                photo,
              )
            }

            // Contact info
            if street != none or email != none or phone != none {
              v(sidebar-gap)
              text(
                size: 12pt,
                fill: gray-dark,
                font: heading-font,
                weight: "bold",
              )[#labels.contact]
              linebreak()
              v(0.375 * sidebar-gap)
              if street != none {
                [#street]
                linebreak()
              }
              if zip != none and city != none {
                [#zip #city]
              }
              if country != none {
                linebreak()
                [#country]
              }
              v(0.5cm)
              if phone != none {
                link("tel:" + phone.replace(" ", ""))[#phone]
                linebreak()
              }
              if email != none {
                link("mailto:" + email)[#text(size: 8pt)[#email]]
              }
              if links.len() > 0 {
                v(0.375 * sidebar-gap)
                for (url, label) in links {
                  link(url, label)
                  linebreak()
                }
              }
            }

            // Extra sections from sidebar-entry() calls
            for section in sections {
              v(sidebar-gap)
              text(
                size: 12pt,
                fill: gray-dark,
                font: heading-font,
                weight: "bold",
              )[#section.title]
              linebreak()
              v(0.375 * sidebar-gap)
              section.body
            }
          }),
        )
      }
    },
  )

  set text(
    font: font,
    weight: "light",
    size: text-size,
    fill: gray-mid,
    lang: lang,
  )

  set par(leading: leading, spacing: spacing)

  show raw: set text(font: "IBM Plex Mono")

  // ── Body ─────────────────────────────────────────────
  body
}
