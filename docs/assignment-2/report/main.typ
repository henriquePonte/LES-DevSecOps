#import "cover.typ": cover
#import "template.typ": *

#show: project

#cover(title: "Build, Scan and Enforce", authors: (
  (name: "Leonardo Flórido", email: "uc2025119455@student.uc.pt"),(name: "Henrique Ponte", email: "uc2024276582@student.uc.pt"),(name: "João Simões", email: "joao.s.simoes@student.uc.pt")),
  "Coimbra, December 2026")

#set heading(numbering: "1.")
#outline()

#outline(
  title: [List of Tables],
  target: figure.where(kind: table),
)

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
// Cite sources from references.bib with @key, e.g. @owasp-path-traversal.
// ============================================================

// Keep each screenshot together with its caption.
#show figure.where(kind: image): set block(breakable: false)

= Introduction

We built the pipeline in our copy of OWASP Juice Shop, #link("https://github.com/henriquePonte/LES-DevSecOps")[`henriquePonte/LES-DevSecOps`], whose default branch is `main`. Before Phase 1 we renamed Juice Shop's own workflow with `git mv .github/workflows/ci.yml .github/workflows/juice-shop-ci.yml` and committed it as "chore: Rename Juice Shop's original CI workflow" (commit `44f324d77`), so its history was kept. We then disabled it in the Actions tab: `gh workflow list` reports `CI/CD Pipeline` as `disabled_manually` (`phase-1-ci-foundation/evidence/04-run-view.log`, line 22).

Each phase was committed with the message the brief gives. @tab-runs lists the run of our workflow, `CI Pipeline`, that we use as evidence for each phase. A run's page is at `https://github.com/henriquePonte/LES-DevSecOps/actions/runs/` followed by its ID.

#figure(
  table(
    columns: (auto, auto, auto, auto, 1fr, auto),
    align: (center, left, left, left, left, left),
    table.header([*Phase*], [*Run ID*], [*Date*], [*Trigger and commit*], [*Jobs*], [*Result*]),
    [1], [48576070807], [10 December 2026], [push to `main`, `f92ce77`], [`build`], [Success],
    [2], [48968788242], [12 December 2026], [push to `main`, `a0aec31`], [`build`, `sast-scan`, `sca-scan`], [Failure],
    [3], [48973820057], [12 December 2026], [pull request \#5, `ed3c524`], [`build`, `sast-scan`, `sca-scan`, `container-scan`], [Failure],
  ),
  caption: [The three runs used as evidence in this report.],
) <tab-runs>

= Phase 1: the CI foundation

== Evidence of a completed run

Run #link("https://github.com/henriquePonte/LES-DevSecOps/actions/runs/48576070807")[48576070807] completed successfully. It was the first run of `CI Pipeline`, started on 10 December 2026 at 15:06:31 UTC by the push of commit `f92ce77` ("feat: Add initial CI workflow") to `main`. The run took 2 min 52 s. Its only job, `build` (job ID 149256798006), took 2 min 49 s, most of it spent building the Docker image. @fig-p1-run shows the run's summary page. The single annotation warns that the three actions target Node.js 20, which GitHub has deprecated, and are run on Node.js 24 instead. It does not affect the result.

#figure(
  image("../phase-1-ci-foundation/evidence/01-run-summary.png", width: 100%),
  caption: [Summary of run 48576070807: a push of `f92ce77` to `main`, status Success, and one job, `build`, which took 2 min 49 s.],
) <fig-p1-run>

== The sections of `ci.yml`

We used the workflow from the brief with one change: the push trigger names `main` instead of `master`, for the reason given in @sec-branch. This is the file the run used:

```yaml
name: CI Pipeline
on:
  push:
    branches: ["main"]
  pull_request:
  workflow_dispatch:
permissions:
  contents: read
jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout repository
        uses: actions/checkout@v4
      - name: Set up Docker Buildx
        uses: docker/setup-buildx-action@v3
      - name: Build the Docker image
        uses: docker/build-push-action@v5
        with:
          context: .
          push: false
          tags: juice-shop-image:latest
```

=== `name` and `on`

`name` is the label shown in the Actions tab and in the list of runs. It has no effect on how the workflow behaves, and it differs from the original `CI/CD Pipeline`, so the two are easy to tell apart.

`on` lists the events that start a run @gh-workflow-syntax. There are three:

/ `push`: A run starts when commits are pushed to a branch named in `branches`, here only `main`. A push to any other branch, such as a feature branch, does not start a run through this trigger. Run 48576070807 was started this way.
/ `pull_request`: A run starts when a pull request is opened or reopened, or when new commits are pushed to it. These are the event's default activity types @gh-events. There is no branch filter, so this applies to pull requests into any branch. GitHub runs the workflow on a merge commit of the pull request into its target branch (`refs/pull/<number>/merge`), so the run checks the code as it would be after the merge, before it reaches `main`. When a pull request comes from a fork, the `GITHUB_TOKEN` is read-only and repository secrets are not passed to the runner @gh-events, so outside code cannot misuse them. Our Phase 3 run, 48973820057, was started by this trigger from pull request \#5.
/ `workflow_dispatch`: Adds a "Run workflow" button to the Actions tab, so the pipeline can be started by hand without a new commit.

=== `permissions`

At the start of each job, GitHub creates an access token, the `GITHUB_TOKEN`, which steps use to call the GitHub API, for example to clone the repository @gh-token-concept. The `permissions` block sets what this token may do. Once any permission is listed, every permission that is not listed is set to `none` @gh-workflow-syntax. Our block therefore gives the token read access to the repository contents and nothing else. Without the block, the token would receive the default permissions of the repository or organisation, which can include write access.

This follows the principle of least privilege that GitHub recommends for the token @gh-token. The build only needs to read the code. If a step were compromised, for example by a malicious third-party action or by a build script changed in a pull request, it could not use the token to push code, create a release or edit issues. The `Set up job` step of our run lists the permissions the token received (`05-setup-job.log`, lines 23–26). `Metadata: read` is always granted.

```text
##[group]GITHUB_TOKEN Permissions
Contents: read
Metadata: read
##[endgroup]
```

=== `jobs`, `runs-on` and `steps`

`jobs` holds the units of work. In Phase 1 there is one, `build`. On a GitHub-hosted runner, each job runs in a fresh instance of the runner image named by `runs-on` @gh-workflow-syntax. A runner is the virtual machine that executes the job, and it is discarded when the job ends. `ubuntu-latest` is a label that GitHub moves to newer images over time. In our run it resolved to Ubuntu 26.04.1 LTS, image `ubuntu-26.04` (`05-setup-job.log`, lines 13–18).

The steps run in order on that runner. Each step either runs shell commands (`run`) or calls a published action (`uses`). Our three steps all call actions:

+ *Checkout repository* (`actions/checkout@v4`). The runner starts empty, so this step clones the repository at the commit that started the run. The log shows it fetching commit `f92ce77535c88ec208c4981913eb8b218b6f8538` with `--depth=1`, that is, without the earlier history, and checking out `main`.
+ *Set up Docker Buildx* (`docker/setup-buildx-action@v3`). This creates a Buildx builder. Buildx is Docker's build front end for BuildKit, and the next action needs it.
+ *Build the Docker image* (`docker/build-push-action@v5`). This builds the image from the repository's `Dockerfile`. `context: .` makes the repository root the build context, `push: false` keeps the image out of any registry, and `tags` names it `juice-shop-image:latest`.

@fig-p1-build shows the main lines of these steps. The `Dockerfile` has two stages: an `installer` stage based on `node:24`, which installs the dependencies and generates a software bill of materials (`npm run sbom`), and a final stage based on `gcr.io/distroless/nodejs24-debian13`, which only receives the finished application. The last stage completed (`#26 DONE`), so the image built. Buildx then warned that no output was specified, so the image stayed in the build cache and was lost with the runner. That is enough for Phase 1, which only has to show that the image builds. Phase 3 adds an output so that the image can be scanned.

#figure(
  image("../phase-1-ci-foundation/evidence/06-checkout-and-build.png", width: 100%),
  caption: [Checkout and build steps of run 48576070807. The highlighted lines show the shallow fetch of `f92ce77`, `push: false`, the final build stage completing and the warning that the image stays in the build cache.],
) <fig-p1-build>

== Why the trigger names `master`, and what would happen with `main` <sec-branch>

The brief names `master` because that is the default branch of the upstream Juice Shop repository, and a `branches` filter matches only the exact branch name @gh-workflow-syntax. If the trigger named `main` in a repository whose branch is `master`, no push would ever match the filter, so pushes would never start the pipeline. GitHub reports no error in that case. The workflow could still run for pull requests or by hand, but commits pushed to the main line of development would never be built, and CI would look configured while checking nothing on push.

Our copy uses `main` as its default branch, so we followed the brief's instruction to put the name of our own default branch in the filter. For us the risk is the reverse: with `master`, our pushes to `main` would be ignored. `gh repo view` shows the default branch of each repository (`04-run-view.log`, lines 25–28), and run 48576070807, started by a push to `main`, shows that our filter matches.

#block(breakable: false)[
```text
$ gh repo view henriquePonte/LES-DevSecOps --json defaultBranchRef
{"defaultBranchRef":{"name":"main"}}
$ gh repo view juice-shop/juice-shop --json defaultBranchRef
{"defaultBranchRef":{"name":"master"}}
```
]

= Phase 2: SAST and SCA

We added two jobs to `ci.yml` in commit `a0aec31` ("feat: Add SAST and SCA scanning jobs") and pushed it to `main` on 12 December 2026. The push started run #link("https://github.com/henriquePonte/LES-DevSecOps/actions/runs/48968788242")[48968788242], the fifth run of `CI Pipeline`. The two jobs are the ones the brief gives:

```yaml
  sast-scan:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout repository
        uses: actions/checkout@v4
      - name: Run Semgrep SAST scan
        run: |
          pip install semgrep
          semgrep scan --config auto
  sca-scan:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout repository
        uses: actions/checkout@v4
      - name: Run OWASP Dependency-Check
        uses: dependency-check/Dependency-Check_Action@main
        with:
          project: "juice-shop"
          path: "."
          format: "HTML"
          out: "reports"
          args: "--disableYarnAudit"
```

== What each job does

The run ended in Failure. `build` and `sast-scan` succeeded and `sca-scan` failed, as @fig-p2-run shows.

#figure(
  image("../phase-2-sast-sca/evidence/01-pipeline-results.png", width: 100%),
  caption: [Run 48968788242 (\#5) for commit `a0aec31`: `build` (2 min 22 s) and `sast-scan` (46 s) succeeded, `sca-scan` (28 s) failed, so the run's status is Failure.],
) <fig-p2-run>

`build` is unchanged from Phase 1: it checks out the code and builds the Docker image.

`sast-scan` performs static application security testing (SAST), which looks for insecure patterns in the application's own source code without running it. The job checks out the repository, installs Semgrep with `pip` (version 1.189.0 in this run) and runs `semgrep scan --config auto`, which fetches rules tailored to the project from the Semgrep Registry @semgrep-cli. @fig-p2-semgrep shows the result: 406 rules were run on 1,248 files and produced 83 findings, all of them marked as blocking. Semgrep skipped 163 files that match its ignore patterns and 2 files larger than 1 MB. The findings include possible SQL injection, hard-coded credentials, shell injection, weak infrastructure configuration and mutable references to GitHub Actions (@sec-pinning). A finding is a place that needs review, not a confirmed vulnerability. The job still succeeded because `semgrep scan` returns exit code 0 when it finds issues, unless the `--error` flag is given @semgrep-cli.

#figure(
  image("../phase-2-sast-sca/evidence/02-sast-results.png", width: 85%),
  caption: [Semgrep scan summary in the `sast-scan` log: 83 findings (83 blocking), 406 rules run and 1,248 files scanned.],
) <fig-p2-semgrep>

`sca-scan` performs software composition analysis (SCA), which examines the third-party components the application depends on rather than its own code. The job checks out the repository and runs OWASP Dependency-Check through its GitHub Action. Dependency-Check identifies each dependency and its version and compares them with public vulnerability databases such as the NVD, reporting known vulnerabilities by their CVE identifiers @owasp-dependency-check. A CVE (Common Vulnerabilities and Exposures) identifier is the public name given to one known vulnerability. The `with` inputs name the project, scan the whole repository (`path: "."`), ask for an HTML report in `reports/` and turn off the Yarn audit analyser (`--disableYarnAudit`). In our run, Dependency-Check warned that the `node_modules` folders behind `package-lock.json` and `frontend/package-lock.json` did not exist (@fig-p2-sca, lines 28–29), so its analysis of the npm dependencies was incomplete. The job failed because of errors while processing three ZIP archives, explained in @sec-archive. Dependency-Check still wrote its HTML report, but the workflow does not upload it, so the report was lost with the runner.

== How GitHub Actions finds what a `uses` clause refers to

For an action stored in a public repository, a `uses` clause has the form `{owner}/{repo}@{ref}`, where the ref is a branch, a tag or a commit SHA @gh-workflow-syntax. `actions/checkout@v4` therefore names the repository `checkout` of the GitHub account `actions`, at the ref `v4`. In the `Set up job` step, before any of our steps run, the runner looks up every action the job uses, resolves each ref to a commit and downloads the action's repository at that commit. The Phase 1 run shows this for its three actions (`run-48576070807-full.log`, lines 30–33, timestamps removed):

```text
Getting action download info
Download action repository 'actions/checkout@v4' (SHA:11d5960a326750d5838078e36cf38b85af677262)
Download action repository 'docker/setup-buildx-action@v3' (SHA:8d2750c68a42422c14e847fe6c8ac0403b4cbd6f)
Download action repository 'docker/build-push-action@v5' (SHA:ca052bb54ab0790a636c9b5f226502c73d547a25)
```

== Two `uses` clauses

`actions/checkout@v4` is the official checkout action, published by GitHub in the `actions/checkout` repository. The tag `v4` points to a release in its fourth major version. In our Phase 1 run it resolved to commit `11d5960`. The runner starts with an empty workspace, so this step clones our repository into it, authenticating with the `GITHUB_TOKEN`. Without inputs it fetches only the commit that started the run: in Phase 1 it fetched `f92ce77` with `--depth=1` and checked out `main` (`06-checkout-and-build.log`, lines 11–31).

`dependency-check/Dependency-Check_Action@main` is a third-party action published by the Dependency-Check project in the repository `dependency-check/Dependency-Check_Action`. Its ref is the branch `main`, so each run uses whatever commit is at the tip of that branch when the job starts. The `with` block passes the inputs described above. The action runs Dependency-Check on the checked-out code, which is why the paths in its log start with `/github/workspace/` (@fig-p2-sca).

== Why `@main` is weaker than a pinned version <sec-pinning>

A branch moves every time someone pushes to it. With `@main`, the code that runs on our runner can change between two runs while our workflow stays the same, and we cannot tell afterwards which version ran. If the action's repository were compromised, or a maintainer pushed a faulty change, our next run would execute it with access to our checked-out code and our `GITHUB_TOKEN`. A compromised action can read the repository's secrets and use the token to write to the repository @gh-secure-use. A version tag such as `v4` is better, because it normally changes only with a release, but a tag can also be moved or deleted by anyone who gains access to the action's repository @gh-secure-use. Pinning to a full commit SHA fixes the exact code that runs, and GitHub describes it as the safest choice for stability and security @gh-workflow-syntax.

Semgrep flagged this in our own workflow. Its rule `github-actions-mutable-action-tag` reported all six `uses` clauses in `ci.yml` as blocking findings and recommended pinning each one to a 40-character SHA (@fig-p2-mutable). The rule's message mentions the compromise of `trivy-action`, which we return to in @sec-p3-jobs. We kept the references from the brief so that our pipeline matches the requested configuration.

#figure(
  image("../phase-2-sast-sca/evidence/05-sast-mutable-actions.png", width: 72%),
  caption: [Semgrep's mutable-reference finding for `.github/workflows/ci.yml`: lines 17, 20, 23, 33 and 44 use tags, and line 47 uses the branch `main`.],
) <fig-p2-mutable>

== Why the archive error occurs <sec-archive>

Dependency-Check's Archive Analyzer unpacks the archives it finds so that it can examine the files inside them. Each entry in a ZIP file stores its own path. `arbitraryFileWrite.zip` contains a single entry named `../../ftp/legal.md`. When that name is joined to the extraction folder, each `..` climbs one level up, so the file would be written two levels above the folder Dependency-Check chose. Dependency-Check checks the resolved path before writing, refuses to extract the entry and reports the error we were asked about (@fig-p2-sca, line 23). The error comes from the tool protecting itself, not from a known vulnerability in a dependency.

The same happens with `videoExploit.zip`, whose entry `../../frontend/dist/frontend/assets/public/videos/owasp_promo.vtt` also points outside the folder (line 22). A third archive, `passwordProtected.zip`, fails for a different reason: Dependency-Check does not support encrypted ZIP entries (line 24).

#figure(
  image("../phase-2-sast-sca/evidence/03-sca-errors.png", width: 100%),
  caption: [Dependency-Check log in `sca-scan`. Lines 19–24 show the three archive errors, including the `../../ftp/legal.md` entry in `arbitraryFileWrite.zip`; lines 28–29 show the missing `node_modules` warnings.],
) <fig-p2-sca>

== Source of the threat

The source is `test/files/arbitraryFileWrite.zip`, a crafted test archive that Juice Shop ships on purpose, not code that someone added to our copy. The error names `/github/workspace/test/files/arbitraryFileWrite.zip`, which is that file in the runner's checkout of our repository. We listed its contents locally with `tar -tf`, which reads the archive's index without extracting anything. The 243-byte archive holds exactly one entry, `../../ftp/legal.md` (@fig-p2-tar).

#figure(
  image("../phase-2-sast-sca/evidence/04-path-traversal.png", width: 85%),
  caption: [`test/files/arbitraryFileWrite.zip` (243 bytes) listed with `tar -tf` without extracting it: its only entry is `../../ftp/legal.md`.],
) <fig-p2-tar>

The archive is a deliberate part of Juice Shop, added upstream in 2018 (commit `ef05063d2`, "Tests for node module challenge"). It solves the challenge "Arbitrary File Write", whose task is to overwrite the shop's Legal Information file, `/ftp/legal.md` (`data/static/challenges.yml`, lines 69–74). The API test "POST zip file with directory traversal payload" uploads it (`test/api/file-upload.test.ts`, lines 124–129). `videoExploit.zip` is used in the same way by an end-to-end test (`test/cypress/e2e/complain.spec.ts`, line 154).

== Why it is dangerous

Path traversal is an attack that uses "dot-dot-slash" (`../`) sequences in a file path to reach files and folders outside the one the application intended, which can expose source code, configuration and critical system files @owasp-path-traversal. MITRE classifies the underlying weakness as CWE-22, the improper limitation of a pathname to a restricted directory @cwe-22. When it happens during archive extraction it is known as Zip Slip: a crafted archive holds entry names such as `../../evil.sh`, and a program that extracts it without checking the paths writes files wherever the process is allowed to write. The attacker can then overwrite configuration files or executables, and an overwritten executable can lead to remote command execution @snyk-zip-slip.

Juice Shop contains an intentional example. Its upload handler (`routes/fileUpload.ts`, lines 28–34) extracts uploaded ZIP files into `uploads/complaints/` and only checks that the resolved path stays inside the application folder. An entry named `../../ftp/legal.md` passes that check and replaces the public legal notice. A tool in the pipeline that extracted the same archive without checking could, in the same way, overwrite files in the workspace, such as scripts that later steps run.

== Why the other jobs still finish

Jobs in a workflow run in parallel by default, and only `needs` makes one job depend on another. When a job fails, only the jobs that need it are skipped @gh-workflow-syntax. None of our three jobs has `needs`, and each runs on its own runner, so the failure of `sca-scan` neither stops nor affects `build` and `sast-scan`. Both finished successfully (@fig-p2-run). The run as a whole is still marked as Failure because one of its jobs failed.

= Phase 3: container image scanning

We changed `build` and added `container-scan` in commit `ed3c524` ("feat: Add container scanning job") on the branch `feature/container-scan`. Opening pull request \#5 into `main` started run #link("https://github.com/henriquePonte/LES-DevSecOps/actions/runs/48973820057")[48973820057] on 12 December 2026 at 12:23:55 UTC. GitHub names a pull request run after the pull request, so the run appears as "feat: Add container image scanning with Trivy" rather than under the commit message. These are the parts of `ci.yml` that changed:

```yaml
  build:
    runs-on: ubuntu-latest
    steps:        # checkout and Buildx steps unchanged
      - name: Build and export image
        uses: docker/build-push-action@v5
        with:
          context: .
          push: false
          tags: juice-shop-image:latest
          outputs: type=docker,dest=/tmp/juice-shop-image.tar
      - name: Upload artifact
        uses: actions/upload-artifact@v4
        with:
          name: juice-shop-image
          path: /tmp/juice-shop-image.tar
  container-scan:
    runs-on: ubuntu-latest
    needs: build
    steps:
      - name: Download artifact
        uses: actions/download-artifact@v4
        with:
          name: juice-shop-image
          path: /tmp
      - name: Scan image with Trivy (report only)
        uses: aquasecurity/trivy-action@v0.36.0
        with:
          input: /tmp/juice-shop-image.tar
          format: table
          severity: CRITICAL,HIGH
          exit-code: '0'
```

== The four jobs <sec-p3-jobs>

@tab-p3-jobs describes each job, and @fig-p3-run shows the run. `build`, `sast-scan` and `sca-scan` have no `needs`, so they started together at 12:23:57. `container-scan` has `needs: build`, so it waited and started at 12:26:29, two seconds after `build` finished. If `build` failed, `container-scan` would be skipped, because there would be no image to scan. `sast-scan` and `sca-scan` are unchanged. `sca-scan` failed again with the same archive errors as in Phase 2, and `sast-scan` reported 86 findings, three more than in Phase 2, because the three `uses` clauses added in this phase also reference tags.

#figure(
  table(
    columns: (auto, 1fr, auto, auto, auto),
    align: (left, left, left, left, right),
    table.header([*Job*], [*What it does*], [*Needs*], [*Result*], [*Time*]),
    [`build`], [Builds the image from the `Dockerfile`, exports it to a `.tar` file and uploads it as an artifact], [none], [Success], [2 min 30 s],
    [`sast-scan`], [Runs Semgrep on the source code (unchanged)], [none], [Success], [51 s],
    [`sca-scan`], [Runs OWASP Dependency-Check on the repository (unchanged)], [none], [Failure], [25 s],
    [`container-scan`], [Downloads the image and scans it with Trivy, reporting only], [`build`], [Success], [26 s],
  ),
  caption: [Jobs of run 48973820057.],
) <tab-p3-jobs>

#figure(
  image("../phase-3-container-scan/evidence/01-run-summary.png", width: 100%),
  caption: [Run 48973820057 (\#8), started by pull request \#5: the line from `build` to `container-scan` is the `needs` dependency. `sca-scan` failed, so the status is Failure; the run produced one artifact.],
) <fig-p3-run>

`container-scan` scans the image that would be deployed, not the source code. An image contains a base operating system, a language runtime, the application and its dependencies, so it can carry vulnerabilities that SAST and SCA do not see. Trivy, an open-source scanner from Aqua Security, lists the operating-system and language packages inside the image and matches their versions against vulnerability databases @trivy-docs. The job has no checkout step, because it needs the image and not the code. Its Trivy inputs read the image from a local `.tar` file instead of a registry (`input`), print a table in the log (`format`), keep only CRITICAL and HIGH findings (`severity`) and set the exit code explained in @sec-exit-code.

The brief asks for the current release tag of `aquasecurity/trivy-action`, and we used `v0.36.0`. The choice matters. On 19 March 2026 an attacker force-pushed 76 of the 77 version tags of this action to credential-stealing code @trivy-ghsa-2026, which is exactly the risk of mutable references described in @sec-pinning. `v0.36.0` was published on 22 April 2026, after the incident, as an immutable release whose tag cannot be moved @trivy-action-v0360. The `Set up job` step confirms that it resolved to that release's commit, and shows that `trivy-action` itself pins the actions it uses to full SHAs (`run-48973820057-container-scan.log`, lines 32–35, timestamps removed):

```text
Download action repository 'aquasecurity/trivy-action@v0.36.0' (SHA:ed142fd0673e97e23eac54620cfb913e5ce36c25)
[…]
Download action repository 'aquasecurity/setup-trivy@3fb12ec12f41e471780db15c232d5dd185dcb514' (SHA:3fb12ec12f41e471780db15c232d5dd185dcb514)
Download action repository 'actions/cache@27d5ce7f107fe9357f9df03efb73ab90386fccae' (SHA:27d5ce7f107fe9357f9df03efb73ab90386fccae)
```

== How the image gets from `build` to `container-scan`

Each job runs on a fresh runner @gh-workflow-syntax, so a file that `build` creates does not exist on the machine that runs `container-scan`. The image travels through GitHub's artifact storage. An artifact is a file or set of files that a job uploads to GitHub, which other jobs in the same workflow can then download @gh-artifacts. The transfer has five steps:

+ *Export.* `outputs: type=docker,dest=/tmp/juice-shop-image.tar` makes Buildx write the finished image to a `.tar` file. In Phase 1 the image stayed in the build cache and was lost with the runner.
+ *Upload.* `actions/upload-artifact@v4` stores the file as the artifact `juice-shop-image`.
+ *Order.* `needs: build` makes `container-scan` wait until `build` has finished successfully, so the artifact exists. It only sets the order and copies nothing.
+ *Download.* `actions/download-artifact@v4` requests the artifact by the same name and places the file in `/tmp` on the new runner.
+ *Scan.* Trivy reads `/tmp/juice-shop-image.tar` through its `input` option.

The logs of both jobs show the same artifact ID, size and SHA-256 digest, so the file Trivy scanned is exactly the file `build` uploaded (`03-export-and-upload.log`, lines 21–22, and `04-download-and-scan.log`, lines 5–7):

```text
# build
12:26:08 SHA256 digest of uploaded artifact zip is 5c852c39fd78a969ae572ed5a80eb20df99d5dfb33920bee205d773bf52e8a40
12:26:09 Artifact juice-shop-image has been successfully uploaded! Final size is 122249538 bytes. Artifact ID is 16616666947
# container-scan
12:26:33 - juice-shop-image (ID: 16616666947, Size: 122249538, Expected Digest: sha256:5c852c39[…])
12:26:34 SHA256 digest of downloaded artifact is 5c852c39fd78a969ae572ed5a80eb20df99d5dfb33920bee205d773bf52e8a40
12:26:34 Artifact download completed successfully.
```

The image is never pushed to a registry, so no registry credentials are needed and the token keeps only `contents: read` in this job too (`run-48973820057-container-scan.log`, lines 22–24).

== Trivy results

Trivy lists 10 CRITICAL and 51 HIGH vulnerabilities, 61 in total, all of them in npm packages. Its secret scanner, which is on by default, adds 4 findings: 1 CRITICAL and 3 HIGH. @tab-trivy gives the totals and @fig-p3-trivy shows the condensed output.

#figure(
  table(
    columns: (1fr, auto, auto, auto),
    align: (left, right, right, right),
    table.header([*Type of finding*], [*CRITICAL*], [*HIGH*], [*Total*]),
    [Vulnerabilities in Debian 13.8 packages (14 packages)], [0], [0], [0],
    [Vulnerabilities in npm packages (594 `package.json` files)], [10], [51], [61],
    [Secrets in files (separate check)], [1], [3], [4],
  ),
  caption: [Trivy findings for the Juice Shop image in run 48973820057, filtered to CRITICAL and HIGH.],
) <tab-trivy>

#figure(
  image("../phase-3-container-scan/evidence/05-trivy-results.png", width: 88%),
  caption: [Condensed Trivy output from `container-scan`: the Debian row with 0 findings, the npm packages with findings, the line `Total: 61 (HIGH: 51, CRITICAL: 10)`, the ten CRITICAL rows and the four secrets.],
) <fig-p3-trivy>

The operating system has no CRITICAL or HIGH findings. The final image is based on `gcr.io/distroless/nodejs24-debian13`, which holds only 14 Debian packages, while the larger `node:24` image is used only in the build stage and is not part of the result. A local scan without the severity filter lists 40 lower-severity Debian findings (26 MEDIUM, 12 LOW and 2 UNKNOWN). The risk is in the application's dependencies. One package, `tar` 6.2.1, installed as a dependency of `sqlite3`, accounts for 22 of the 61 findings. All but one of the findings have a fixed version. The exception is `marsdb` 0.6.11, with a CRITICAL command injection (`GHSA-5mrr-rgp6-x4gr`) marked "affected", which would have to be replaced rather than upgraded.

Three of the secrets are private keys that belong to Juice Shop: `lib/insecurity.ts`, its compiled copy `build/lib/insecurity.js` and `infrastructure/terraform/networking.tf`. The CRITICAL one is an AWS access key ID in `docs/assignment-1/evidence/secret-scanning/03-fake-secret-blocked.log`, the fake key from our Exercise 1 secret-scanning evidence. A finding means that a vulnerable version or a secret-like string is present in the image, not that it can be exploited in this application.

== What `exit-code: '0'` means <sec-exit-code>

Every command ends with an exit code, and GitHub Actions treats 0 as success and any other value as failure. Trivy's `exit-code` option sets the code Trivy returns when it finds vulnerabilities that match the severity filter. With `'0'`, Trivy prints its findings and still returns 0, so the step and the job succeed. That is why `container-scan` is green in spite of 61 vulnerabilities: a green job means the scan ran, not that the image is safe. A real execution error still fails the job. In a local test with a missing `.tar` file, Trivy returned 1 even with `--exit-code 0`.

With `'1'`, the same findings would fail the job, and the scan would become a security gate. We checked this locally with the same Trivy version (0.70.0), image and filters. The findings are identical and only the exit code changes (`06-exit-code-local.log`, lines 2–19):

```text
$ trivy image --input juice-shop-image.tar --severity CRITICAL,HIGH --exit-code 0
Total: 61 (HIGH: 51, CRITICAL: 10)
[…]
$ echo $?
0
$ trivy image --input juice-shop-image.tar --severity CRITICAL,HIGH --exit-code 1
Total: 61 (HIGH: 51, CRITICAL: 10)
[…]
$ echo $?
1
```

Reporting only is a sensible first step. With `'1'`, the 61 existing findings would block every change before the team had decided which ones to fix and which to accept.

== Final output of the workflow

The workflow ends with the status Failure, and the cause is `sca-scan`, not the Trivy findings. It produces the following:

+ *The run status, Failure.* One failed job is enough to mark the whole run as failed. Here it is `sca-scan`, because of the archive errors explained in @sec-archive. `build`, `sast-scan` and `container-scan` succeeded (@fig-p3-run).
+ *One artifact*, `juice-shop-image`, which holds the built image (122,249,538 bytes). It is kept for 90 days, until 12 March 2027.
+ *The Trivy report*, printed as a table in the `container-scan` log and not saved as a file: 61 vulnerabilities (10 CRITICAL, 51 HIGH) and 4 secrets (1 CRITICAL, 3 HIGH).
+ *The Semgrep report*, printed in the `sast-scan` log: 86 findings.
+ *The Dependency-Check errors*, in the `sca-scan` log. Its HTML report is not uploaded, so it is lost with the runner.

Nothing is pushed to a registry or deployed. The workflow builds the image and reports on it, but it does not yet block a change because of a vulnerability.


// Only entries cited in the text are listed.
#bibliography("references.bib", title: "References", style: "ieee")
