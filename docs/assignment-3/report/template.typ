#let project(body) = {
  // Set the document's basic properties.
  set page(paper: "a4", margin:(top: 2.5cm, bottom: 2.5cm, left: 3cm, right: 3cm), numbering: "1")
  set text(font: "Times New Roman", lang: "en", region: "GB", size: 12pt)

  // Só assim é que fica com indentação em todos os paragrafos
  let par-indent = (amount: 2em, all: true)
  
  // Main body.
  set par(
    justify: true,
    first-line-indent: par-indent
  )
  
  // Remove dots from outlines
  // set outline(fill: none)

  set heading(numbering: none)
  
  show heading: it => {
    if it.level == 1 {
      pagebreak()
      block(below: 3em)
    }
    it
  }



  show heading: set block(above: 2.5em, below: 1em)
  

  show link: set text(fill: blue.darken(30%))
  show link: underline.with(evade: false)

  show figure.where(kind: "attachment"): it => {
    heading(outlined: false, numbering: none, level: 2) 
    [#it.caption]
    it.body
  }

  show heading.where(level: 1): it => { text(size:24pt, it) }
  show heading.where(level: 2): it => { text(size:18pt, it) }
  show heading.where(level: 3): it => { text(size:14pt, it) }

  body
}

#let attachment = figure.with(kind: "attachment", numbering: "1", supplement: [Anexo]
)