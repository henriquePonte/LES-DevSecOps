# AGENTS.md: LES Exercise 2 report

Instructions for any AI assistant working in this folder. Follow them unless the user says otherwise in the chat.

## Project

This is a group assignment for Software Engineering Laboratory (LES2026, University of Coimbra, master's level). The assignment is Exercise 2, "Build, Scan and Enforce". The group built a GitHub Actions pipeline for its copy of OWASP Juice Shop (`henriquePonte/LES-DevSecOps`). The pipeline builds the Docker image and runs Semgrep (SAST), OWASP Dependency-Check (SCA) and Trivy (container scanning). The deliverable is one PDF that answers every question marked **Report** in the brief. The brief says that quality counts and length does not. The authors are listed in `report/main.typ`.

| Path | Contents |
| --- | --- |
| `exercise-02_build_scan_and_enforce.md` | The brief. The `.pdf` is the same document, so read the `.md`. |
| `phase-1-ci-foundation/` | `README.md` and `evidence/` (run 48576070807) |
| `phase-2-sast-sca/` | `sast-sca.md` and `evidence/` (run 48968788242, screenshots only, no text logs) |
| `phase-3-container-scan/` | `container-scan.md` and `evidence/` (run 48973820057) |
| `report/` | Typst sources: `main.typ`, `template.typ`, `cover.typ`, `references.bib`, fonts, `figures/` |

**Sources, in order of authority:** the brief, then the phase write-ups, then the evidence files. When a write-up and the evidence disagree, trust the evidence and tell the user. For exact values, a `.log` is better than a screenshot. You may also check facts in the repository itself (`../../`, for example `.github/workflows/ci.yml` or `data/static/challenges.yml`). If you use a repository fact, give its path.

**These are outputs, not sources:** `exercise-02_build_scan_and_enforce.pdf` and `report/report.pdf`.

## Language

- Use British English throughout, with `-ise` spellings: analyse, behaviour, organisation, recognise, prioritise, minimise, colour, defence, licence (noun) and license (verb). "Program" means software. Keep product terms exactly as the product writes them: a GitHub Actions *artifact* (`upload-artifact`) stays "artifact".
- In the body text, write dates as 13 December 2026 and times as 12:23:55 UTC. The reference list follows the IEEE style's own date format. Write large numbers with a comma (1,248).
- `phase-2-sast-sca/sast-sca.md` is written in American English ("analyzing", "behavior", "recognized"). Convert anything you take from it.

## Voice

The report has three authors, and the write-ups already use "we", so write in the first person plural ("we configured…", "we observed…"). Use the past tense for what we did and the present tense for how a tool works. Write the way a capable master's student would: measured, precise and not promotional. Start each answer by answering the question, then give the evidence.

## Avoiding an AI tone

- Don't use these words or phrases: delve, crucial, robust, seamless, leverage, landscape, furthermore, moreover, in today's world, it is worth noting, notably, pivotal, comprehensive, showcase, underscore, plays a vital role, "not only … but also".
- Don't use em dashes (`—`, or `---` in Typst). Use a comma, a colon, brackets or a new sentence instead. En dashes are fine in ranges ("Phases 1–3").
- Don't open a sentence with a rhetorical question. Don't restate the brief's question before answering it.
- Don't end a paragraph with a sentence that sums it up, and don't open one with "Overall," or "In conclusion,". Don't announce what a section is about to say ("This section will…").
- Don't write tidy triplets ("fast, secure and reliable") unless all three items are true and needed.
- Write in prose. Use a list only for a real enumeration, such as steps, findings or the jobs of a workflow. Use a table when the data has columns.
- Vary sentence length. Be specific: name the tool, the version, the run ID, the commit, the file and the exact finding.
- Don't stack hedges ("may potentially"). State something once, at the strength the evidence supports.

## Simplicity

Clear and correct beats impressive. Use short sentences and plain words, with one idea per paragraph. Define a technical term the first time it appears, for example SAST, SCA, CVE, `GITHUB_TOKEN`, runner, artifact and Zip Slip. Leave out anything that doesn't help answer a **Report** question.

## Honesty

- State only what the evidence supports. Never invent results, numbers, CVEs, versions, timings or tool output.
- The write-ups and the evidence in this folder are the complete set of sources. No new logs will be added, so don't ask for them. Write with what is here.
- You may use a fact that appears only in a write-up, with no evidence file behind it. Don't point to a figure or log as proof of it, and list it among the open items when you finish.
- If something the brief asks for is missing, tell the user instead of filling the gap. General background from official documentation (GitHub Docs, OWASP) is fine. Cite it, and don't present it as something we observed.

## Typst workflow

- Keep the template's structure. The report content goes in `report/main.typ`, at the marked comment between the set-up rules and the `#bibliography(...)` call, which must stay last. Don't change `template.typ`, `cover.typ` or the `#cover(...)` arguments. The title, "Build, Scan and Enforce", has been settled.
- A level-1 heading (`=`) starts a new page, and headings are numbered by `main.typ`.
- **Compile from `report/` with `typst compile --root .. main.typ report.pdf`.** Without `--root ..`, the images in the phase folders fail with "path would escape the project root".
- Reference evidence where it already is, using paths relative to `report/`, for example `../phase-3-container-scan/evidence/05-trivy-results.png`. Don't copy evidence into `report/figures/`.
- Every figure and table needs a caption and a label, and the text must refer to it:

  ```typst
  #figure(
    image("../phase-3-container-scan/evidence/05-trivy-results.png", width: 100%),
    caption: [Trivy summary for run 48973820057: 10 CRITICAL and 51 HIGH vulnerabilities.],
  ) <fig-trivy-results>

  As @fig-trivy-results shows, all 61 findings are in npm packages.
  ```

  The template puts table captions above the table. Write tables as `#figure(table(...), caption: [...]) <tab-...>`.
- In Typst markup, `@` starts a reference, and `#`, `$`, `<`, `_` and `*` have their own meanings. Put identifiers in backticks: `` `actions/checkout@v4` ``, `` `exit-code: '0'` ``, `` `ci.yml` ``. Write URLs as `#link("https://…")[text]`.
- Put YAML and log excerpts in fenced raw blocks (```` ```yaml ```` or ```` ```text ````). Keep a log excerpt to about ten lines and mark any cut with `[…]`. Don't show a screenshot and the same lines as text.
- Cite external sources from `report/references.bib` with `@key`, for example `@owasp-path-traversal` or `@gh-workflow-syntax`. The style is IEEE, and only cited entries appear under "References". To add a source, first open its URL and confirm the title, then add an `@online` entry with `urldate` set to the day you checked it. Don't cite a source for something it doesn't say. Run IDs, commits and other details of our own work are evidence, not references: give them in the text.
- After every change, compile and fix all errors and warnings. Before you say the work is done, open the PDF and check the pages that changed: images must not overflow, captions must be in the right place and references must resolve.

## Working style

- Read before you write. Ask when something is unclear, instead of guessing.
- Keep changes focused on the task. Don't reformat or rewrite parts nobody asked you to touch.
- Don't commit, push or delete files unless the user asks.
- When you finish, list anything that is missing, uncertain or unsupported by evidence.
