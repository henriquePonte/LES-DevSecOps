#import "cover.typ": cover
#import "template.typ": *

#show: project

#cover(title: "Security Gates", authors: (
  (name: "Leonardo Flórido", email: "uc2025119455@student.uc.pt"),(name: "Henrique Ponte", email: "uc2024276582@student.uc.pt"),(name: "João Simões", email: "joao.s.simoes@student.uc.pt")),
  "Coimbra, December 2026")

#set heading(numbering: "1.")
#outline()

// Ensure the block is breakable across pages
#show figure: set block(breakable: true)

// Keep each table row together when a table spans multiple pages.
#set table.cell(breakable: false)

// Table captions above the table, smaller text inside tables.
#show figure.where(kind: table): set figure.caption(position: top)
#show table: set text(size: 9.5pt)
#show table: set par(justify: false)
#set table(inset: 5pt)

#show raw.where(block: true): it => block(
  fill: rgb("#f5f5f5"), // Light grey color
  inset: 8pt,          // Internal padding
  radius: 4pt,         // Rounded corners
  width: 100%,         // Stretch to full width
  stroke: 1pt + rgb("#e0e0e0"), // Optional light border
  it
)

// ============================================================
// Report content goes here, above the bibliography.
// ============================================================

// Keep each screenshot together with its caption.
#show figure.where(kind: image): set block(breakable: false)

= Introduction

In this exercise we turned the security scans of our Juice Shop pipeline into security gates, which are checks that fail the workflow when a finding breaks a defined policy. The pipeline is in #link("https://github.com/henriquePonte/LES-DevSecOps")[`henriquePonte/LES-DevSecOps`], in `.github/workflows/ci.yml`. @tab-runs lists the runs we use as evidence, all from 23 December 2026.

#let run(id) = link("https://github.com/henriquePonte/LES-DevSecOps/actions/runs/" + id)[#id]

#figure(
  table(
    columns: (auto, auto, 1fr, auto),
    align: left,
    table.header([*Run*], [*ID*], [*What it shows*], [*Result*]),
    [\#13], [#run("51319509591")], [First SAST and SCA results, source of the SCA report], [Failure],
    [\#18], [#run("51340498308")], [First run with all Phase 1 changes, commit `401e71b`], [Failure],
    [\#20], [#run("51347450373")], [Gitleaks on the full Git history, started by hand], [Failure],
    [\#21], [#run("51347453017")], [Gitleaks on a pull request], [Failure],
    [\#24], [#run("51351166323")], [Last run before the SAST gate], [Failure],
    [\#25], [#run("51353481586")], [First run with the SAST gate (Option A), commit `791b7c0`], [Failure],
    [\#27], [#run("51361691234")], [All Phase 1 and Phase 2 changes on `main`], [Failure],
  ),
  caption: [Workflow runs used as evidence.],
) <tab-runs>

We made one change to the configuration in the brief. The tag `0.28.0` of `trivy-action` no longer exists, because the project removed its old tags after they were compromised in March 2026 @trivy-ghsa-2026. We used `v0.36.0`, an immutable release published after the incident.

= Phase 1: implementing the gates

== Container security <sec-container>

The Trivy gate blocked the pipeline. In run \#18 it found 9 CRITICAL vulnerabilities, all in npm packages and all with a fixed version, and 1 CRITICAL secret (@fig-trivy). With `exit-code: '1'`, any finding that passes the filters makes Trivy return 1, so the `container-scan` job failed. The Debian base image had no findings that passed the filters.

#figure(
  image("../container-scan/evidence/03-trivy-gate-results.png", width: 82%),
  caption: [Trivy gate in run \#18: 9 CRITICAL vulnerabilities, 1 CRITICAL secret and exit code 1.],
) <fig-trivy>

The most serious finding is CVE-2015-9235 in `jsonwebtoken`, which lets an attacker bypass token verification. Juice Shop pins this old version on purpose, because two challenges depend on it. `crypto-js`, `handlebars`, `proxy-addr` and `tar` are dependencies of other packages and could be upgraded.

The secret is the fake AWS key from our Exercise 1 evidence. It is not a live credential, but the detection is correct: the `Dockerfile` copies the whole repository, so our `docs/` folder ends up in the image. The right fix is to add `docs/` to `.dockerignore`.

== SAST

Semgrep reported 88 findings, and GitHub shows the same 88 alerts under Code scanning (@fig-alerts). The main types are:

- *SQL injection*, for example in `routes/login.ts:34` and `routes/search.ts:23`.
- *Other code injection*, such as user input passed to `eval` in `routes/userProfile.ts:65`.
- *Secrets in the code*: JWTs in test files, AWS key patterns in our documentation and hard-coded keys in `lib/insecurity.ts`.
- *Workflow and infrastructure problems*: shell injection in GitHub Actions, actions referenced by mutable tags, and weak Terraform settings.

#figure(
  image("../sast-sca/evidence/04-code-scanning-alerts.png", width: 100%),
  caption: [GitHub Code scanning after run \#13: 88 open Semgrep alerts.],
) <fig-alerts>

An alert marks a risky pattern, not a confirmed vulnerability. The two SQL injections above are real and part of Juice Shop's challenges, while the AWS keys in our documentation are test data.

== SCA

Dependency-Check, which compares dependencies with databases of known vulnerabilities @owasp-dependency-check, reported 44 vulnerable dependencies and 135 vulnerabilities. By highest severity, 8 dependencies are CRITICAL, 20 HIGH, 15 MEDIUM or MODERATE and 1 LOW. @tab-sca lists the CRITICAL ones. The last column is our reading of the code. We did not test any exploit.

#figure(
  table(
    columns: (auto, 1fr, 1fr),
    align: left,
    table.header([*Dependency*], [*Potential impact*], [*Relevance in Juice Shop*]),
    [`jsonwebtoken` 0.4.0], [Forged login tokens for any user], [High: direct dependency, pinned for the JWT challenges],
    [`marsdb` 0.6.11], [Code execution on the server, no fix available], [High: two routes build `$where` queries from request parameters],
    [`handlebars` 4.7.9], [Code execution if an attacker controls a template], [Lower: the templates are files in the repository],
    [`lodash` 2.4.2], [Prototype pollution, which changes how the application behaves], [Not confirmed: used only inside `sanitize-html`],
    [`crypto-js` 3.3.0], [Encrypted data is easier to break], [Lower: used only through `pdfkit`],
    [`proxy-addr` 2.0.7], [Spoofed client IP address], [Lower: needs a configuration we do not use],
    [`cross-spawn` 7.0.6], [Command injection on Windows], [None in our Linux container],
    [`vite` 8.3.0], [Code execution through an exposed development server], [None in the container: used only to build and test the frontend],
  ),
  caption: [CRITICAL dependencies in the `sca-report` artifact of run \#13.],
) <tab-sca>

The most relevant HIGH findings are cross-site scripting in `sanitize-html` 1.4.2 and denial of service in `body-parser` and `multer`. The analysis was limited because the `node_modules` folders were not installed on the runner, so the report can contain errors in both directions.

== Final outcome of the workflow

The workflow ended in Failure (@fig-run18), for two unrelated reasons:

- `container-scan` failed because of our policy, which is the intended effect of the gate.
- `sca-scan` failed because of a scanner error. Dependency-Check could not process three test archives that Juice Shop ships on purpose. Two contain path traversal entries and one is encrypted. The report was still uploaded.

`build` succeeded. `sast-scan` also succeeded, because in Phase 1 it only informed. The run status does not show which failure is a policy decision and which is a tool error, so the logs have to be read.

#figure(
  image("../container-scan/evidence/01-run-summary.png", width: 68%),
  caption: [Job results of run \#18.],
) <fig-run18>

== Why the Semgrep command ends with `|| true`

`|| true` makes the step succeed whatever Semgrep returns, so SAST can never block the build. Without the `--error` option, findings alone do not change Semgrep's exit code @semgrep-cli, so what `|| true` mainly hides is real errors, such as an invalid configuration or a crash. A green job therefore does not prove that the scan worked. In our runs the log confirms that the scan completed.

== What `ignore-unfixed: true` changes

Trivy reports only vulnerabilities that have a fixed version @trivy-filtering. This keeps the gate actionable, because developers are blocked only by problems they can solve with an upgrade. It does not apply to secrets.

The limitation is that some known risks disappear from the output. We scanned the same image locally without the option, and one more CRITICAL vulnerability appeared: a command injection in `marsdb` 0.6.11. It affects all versions and has no fix @marsdb-ghsa, so the gate would never mention it. The option also hides all 42 Debian findings in the image, none of them CRITICAL. No fix does not mean no risk, so unfixed findings need to be visible somewhere else.

= Phase 2: tuning the gates

== Secret scanning in CI

We added the `secret-scan` job from the brief. The event that starts the workflow decides which commits Gitleaks scans, as @tab-gitleaks shows. @fig-gitleaks shows the log of the full-history scan.

#figure(
  table(
    columns: (auto, 1fr, auto, auto, auto),
    align: (left, left, right, right, left),
    table.header([*Run*], [*Scope*], [*Commits*], [*Findings*], [*Job result*]),
    [\#21], [Only the commits of the pull request], [1], [0], [Success],
    [\#20], [Full history, started by hand], [21,443], [218], [Failure],
  ),
  caption: [The two Gitleaks runs of commit `afe4ed2`.],
) <tab-gitleaks>

#figure(
  image("../secret-scan/evidence/03-full-history-scan.png", width: 88%),
  caption: [Full-history scan in run \#20: the four documented exceptions are skipped and 218 leaks are found.],
) <fig-gitleaks>

We classified the 218 findings by file (@tab-secrets). Most are intentional test data.

#figure(
  table(
    columns: (1fr, auto, 1.3fr),
    align: (left, right, left),
    table.header([*Type*], [*Findings*], [*Risk in a real project*]),
    [Test code], [189], [Low: the values are not valid anywhere],
    [Seed data of fake users], [11], [High if the users were real],
    [Keys and passwords in application and infrastructure code], [12], [Critical: a leaked JWT signing key lets anyone forge a token for any user],
    [False positives], [4], [None: public identifiers, not secrets],
    [Code Climate token in an old `.travis.yml`], [1], [High: it belongs to an external service and must be revoked],
    [Our fake AWS key from Exercise 1], [1], [None: test data],
  ),
  caption: [Classification of the 218 Gitleaks findings.],
) <tab-secrets>

Unlike the local hook from Exercise 1, this job cannot be skipped with `--no-verify`. However, it runs after the push. A real secret found in CI is already exposed and must be revoked, not only deleted.

== Option A: SAST as an enforcing gate

We removed `|| true` and added `--severity ERROR --error`. @tab-sast compares the results with the last informational run.

#figure(
  table(
    columns: (1fr, auto, auto),
    align: (left, right, right),
    table.header([], [*Run \#24 (informs)*], [*Run \#25 (blocks)*]),
    [Findings], [90], [25],
    [Rules run], [406], [119],
    [`sast-scan` result], [Success], [Failure, exit code 1],
    [SARIF upload], [Success], [Success],
  ),
  caption: [Semgrep before and after Option A.],
) <tab-sast>

*Findings that block.* The pipeline now fails because of the 25 findings with severity ERROR: 7 shell injections in GitHub Actions workflows, 6 SQL injections, 5 AWS key patterns, 3 JWTs in test files, and 4 single findings of other rules. The other 65 were filtered out, not fixed.

*SARIF report.* It is still uploaded, because the upload step has `if: always()` and runs even when the scan step fails (@fig-optiona).

#figure(
  stack(
    spacing: 6pt,
    image("../sast-sca/evidence/11-option-a-exit-code.png", width: 80%),
    image("../sast-sca/evidence/12-option-a-sarif-upload.png", width: 80%),
  ),
  caption: [Run \#25: Semgrep ends with exit code 1 (top) and the SARIF file is still uploaded (bottom).],
) <fig-optiona>

*Advantages and disadvantages.* The gate stops serious patterns early, and an error in Semgrep can no longer pass unnoticed. On the other hand, false positives and intentional examples also block the build, and a red pipeline that nobody triages is soon ignored. Findings below ERROR are no longer reported at all.

== Security gate policy

@tab-policy is adapted to what our pipeline does today. "Blocks" means that the job fails, and with it the workflow run.

#figure(
  table(
    columns: (auto, 1.2fr, 1.2fr, 1fr),
    align: left,
    table.header([*Control*], [*What blocks the build?*], [*What only informs?*], [*Who reviews exceptions?*]),
    [*SAST* \ Semgrep], [Any finding of severity ERROR], [Nothing: lower severities are filtered out], [Security reviewer],
    [*SCA* \ Dependency-Check], [No vulnerability. The job fails today only because of the archive error], [All vulnerable dependencies, in `sca-report`], [Dependency maintainer and security reviewer],
    [*Container* \ Trivy], [CRITICAL vulnerabilities with a fix, and CRITICAL secrets in the image], [Nothing: other findings are filtered out], [Pipeline maintainer and security reviewer],
    [*Secrets* \ Gitleaks], [Any new secret that is not in `.gitleaksignore`], [Documented exceptions, and the full history when scanned by hand], [Security reviewer],
  ),
  caption: [Security gate policy.],
) <tab-policy>

We justify the main decisions as follows:

- *SAST blocks only on ERROR.* Blocking on all 90 findings, many of them intentional, would make the gate too noisy. The cost is that lower severities are no longer visible.
- *SCA only informs.* Several vulnerable versions are pinned on purpose, and Trivy already blocks CRITICAL npm vulnerabilities with a fix in the image. The SCA report still shows what Trivy hides, such as `marsdb`.
- *Any new secret blocks.* Gitleaks cannot tell a real secret from a fake one, so the build stops first and a person decides afterwards.
- *Reviewers are roles.* We are three students without a security team. The security reviewer is a group member who did not write the change, so nobody approves an exception for their own work. Each exception needs a reason, an owner and a review date.

The policy has one important weakness: a failed gate does not stop a merge. `main` has no branch protection, and pull requests \#9 to \#12 were merged with failed jobs and without an approving review. Required status checks and a required approval @gh-protected-branches would enforce the policy, once the known findings are fixed or documented as exceptions.

== Traceability matrix

@tab-matrix connects the nine threats from Exercise 1 to our controls. We added threat 10, because our first model had no threat about leaked secrets. A threat is *covered* when a gate detects its cause and blocks the build, *partly covered* when only some causes are detected or they are only reported, and *not covered* when nothing detects them. The pipeline evidence comes from run \#27 (@fig-run27), unless another source is given.

#figure(
  image("../security-policy/evidence/01-final-run.png", width: 100%),
  caption: [Run \#27 on `main`, with all Phase 1 and Phase 2 changes. The SAST and container gates failed because of the policy, and `sca-scan` because of the archive error.],
) <fig-run27>

#[
#show table: set text(size: 8.5pt)
#figure(
  table(
    columns: (1.15fr, 0.85fr, 1.25fr, auto, 1.6fr),
    align: left,
    table.header([*Identified threat*], [*Security control*], [*Pipeline evidence*], [*Coverage*], [*Justification*]),
    [1. Account impersonation (brute force)], [None], [No finding], [Not covered], [Rate limiting and password rules are missing features, which scanners do not report],
    [2. Cross-site scripting (XSS)], [SCA (informs)], [`sca-report`: `sanitize-html` 1.4.2, HIGH], [Partly covered], [The library is reported but does not block. Semgrep misses the unsafe HTML in the search page],
    [3. Interception of HTTP traffic], [None], [No finding], [Not covered], [TLS depends on the deployment, which the pipeline does not analyse],
    [4. SQL injection in login and search], [SAST gate], [`sast-scan`: `routes/login.ts:34`, `routes/search.ts:23`], [Covered], [Semgrep detects both endpoints and blocks the build],
    [5. Privilege escalation to administrator], [None], [No finding for the described causes], [Not covered], [Accepting a `role` field at registration is a logic error],
    [6. Missing audit logging], [None], [No finding], [Not covered], [Scanners do not report logging that is missing],
    [7. Denial of service], [Container gate, SCA (informs)], [`container-scan`: `tar`, CVE-2026-59873. `sca-report`: `body-parser`, `multer`], [Partly covered], [Vulnerable packages are detected. Request limits and malicious uploads are not checked],
    [8. Vulnerable or misconfigured container image], [Container gate, SCA (informs)], [`container-scan`: 9 CRITICAL vulnerabilities and 1 secret], [Partly covered], [The image we build is scanned. The `latest` image in `docker-compose.yml` is not],
    [9. Unauthorised access to customer data], [None], [No finding for the described causes], [Not covered], [Access to other users' baskets is a logic error, and Semgrep did not flag the MD5 password hash],
    [10. Secrets in the repository (new)], [Secret gate, pre-commit hook], [Run \#20: 218 findings in the history], [Partly covered], [New secrets block the build. Old ones, such as the JWT signing key, are found only by a manual scan],
  ),
  caption: [Traceability matrix: 1 threat covered, 4 partly covered and 5 not covered.],
) <tab-matrix>
]

We recorded this coverage in the Threat Dragon model, which we deliver as `JuiceShop_Threat_Model.json` (@fig-dragon). All ten threats stay open, because a gate detects a problem but does not fix the code.

#figure(
  image("../security-policy/evidence/04-threat-dragon-model.png", width: 88%),
  caption: [Updated model in Threat Dragon, with threat 10 on the Juice Shop Application.],
) <fig-dragon>

The gates work well for known patterns, such as injection in the code and published vulnerabilities in dependencies. They do not detect logic errors or deployment problems. Of the three threats we ranked as most urgent in Exercise 1 (4, 5 and 9), only SQL injection is covered. The other two need authorisation tests, dynamic testing and code review, so a green pipeline would not prove that the application is secure.

// Only entries cited in the text are listed.
#bibliography("references.bib", title: "References", style: "ieee")
