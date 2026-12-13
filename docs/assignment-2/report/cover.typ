#let cover(title: "", authors: (""), string_date) = {
  let render_authors = grid(columns: authors.len(),
                            column-gutter: 15pt,
                            ..authors.map(it => [
                              #text(size:12pt, weight: "bold", it.name) \
                              #text(size: 11pt, it.email)
                            ])
                           )                 
  {
    set page(paper: "a4", margin: (x: 0cm,y: 0cm))
    {
      set place(center)
      place(dy: 120pt, image("figures/universidade_de_coimbra.png", height: 16%))
      place(dy: 300pt, {
        text(size: 24pt, weight: "bold", [Software Engineering Laboratory \ ])
        text(size: 10pt, [Version 1.0])
      })
      place(dy: 520pt, text(size: 20pt, weight: "bold", title))
      place(dy: 590pt, render_authors)
      place(dy: 640pt, text(size: 12pt, string_date))
    }
  }
}