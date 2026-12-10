# Tutorial 10 – DevSecOps Pipeline

**Software Engineering Laboratory (LES2026) · Exercise 2**

## Exercise 2 – Build, Scan and Enforce

### Introduction

You will build a complete CI workflow for Juice Shop in GitHub Actions: build the image, add SAST, SCA and container scanning, turn scans into **security gates (in the next exercise)**, and finally tune them and connect them to your threat model.

### Objectives and learning outcomes of Exercise 2

- Write a multi-job workflow that builds a Docker image, runs jobs in parallel and orders them with `needs`.
- Integrate SAST (Semgrep), SCA (OWASP Dependency-Check), container scanning (Trivy) and secret scanning (Gitleaks) as pipeline jobs.

### Requirements

The repository from Exercise 1 on GitHub (your own copy, with your Phase 4 workflow). If you want a clean slate, move the old workflow out of `.github/workflows/` but keep the repository and its history.

Juice Shop already ships its own pipeline in `.github/workflows/ci.yml` (named `CI/CD Pipeline`), the same file name you create in Phase 1. Before you start, rename it with

```bash
git mv .github/workflows/ci.yml .github/workflows/juice-shop-ci.yml
```

and commit,

```bash
git status
git commit -m "chore: Rename Juice Shop's original CI workflow"
git push
```

So its history is kept and your new file does not overwrite it. Then disable it in the Actions tab (select `CI/CD Pipeline`, then `Disable workflow`): it is not part of this exercise, and some of its jobs, such as `e2e-test`, need secrets your copy does not have and would fail on every push.

## Phase 1 – The CI foundation: building the container

**Continuous integration (CI)** means that every change pushed to the repository is built and checked automatically, so problems are found minutes after they are introduced rather than at release time. A pipeline that reliably builds the application is the foundation that every later security check attaches to: a scan can only run on code and images that the pipeline has produced.

**GitHub Actions** is the CI/CD platform built into GitHub. It runs automated tasks, such as building, testing, scanning and deploying, in response to events in a repository, like a push or a new pull request. The tasks run on virtual machines that GitHub provides, so no build server has to be set up, and they can reuse thousands of ready-made steps (actions) published by GitHub and the community. It is free for public repositories, which makes it a common choice for open-source projects such as Juice Shop.

**GitHub Actions workflows** are YAML files in `.github/workflows/`. The `on` section lists the events that start a run (here a push, a pull request, or a manual start). A workflow contains one or more **jobs**; each job runs on a fresh virtual machine (a **runner**, here `ubuntu-latest`) and is made of **steps**. A step either runs shell commands (`run`) or reuses a published action (`uses`). Jobs run in parallel unless `needs` orders them, and the `permissions` block limits what the workflow's automatic `GITHUB_TOKEN` may do.

**To learn more:** start with the [Quickstart for GitHub Actions](https://docs.github.com/en/actions/get-started/quickstart) (a first workflow in a few minutes), then read [Understanding GitHub Actions](https://docs.github.com/en/actions/get-started/understand-github-actions) for the core concepts. Keep the [Workflow syntax reference](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax) at hand while writing ci.yml: it documents every key used in this exercise.

With Juice Shop's original pipeline renamed (see Requirements), create a new `.github/workflows/ci.yml`:

```yaml
name: CI Pipeline
on:
  push:
    branches: ["master"]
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

Juice Shop's default branch is `master`, not `main`, so the push trigger filters on `master`. With `main`, pushes would never start the pipeline. If your copy uses a different default branch, put its name here.

Commit with the message `feat: Add initial CI workflow`, push, and follow the run in the Actions tab.

```bash
git add .github/workflows/ci.yml
git commit -m "feat: Add initial CI workflow"
git push
```

**Report:** evidence of a completed run (include the run URL or ID) and a simple explanation of each section of `ci.yml`, including the new `permissions` block and the `pull_request` trigger. Why does the push trigger name `master`, and what would happen with `main`?

## Phase 2 – Integrating SAST and SCA scanning

**SAST (static application security testing)** analyses the application's own source code without running it, looking for insecure patterns such as SQL injection, cross-site scripting or hard-coded credentials. Semgrep matches rules against the structure of the code; `--config auto` selects rules from the Semgrep registry for the languages it detects. SAST runs early and points to the exact line, but it produces false positives and cannot see problems that only appear at runtime or in configuration.

**SCA (software composition analysis)** looks at the third-party components the application depends on, here its npm packages, rather than at its own code. OWASP Dependency-Check identifies each dependency and its version and compares it against public vulnerability databases such as the NVD, reporting known vulnerabilities (CVEs). Most of a modern application's code comes from dependencies, so a single outdated package can expose the whole application.

Add two jobs that run in parallel with `build`. Semgrep is now run through its command line (the old `returntocorp/semgrep-action` is archived):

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

Push (`feat: Add SAST and SCA scanning jobs`) and read the run.

**Report:**

- Describe what each job does. How does GitHub Actions know where to find what a `uses` clause refers to? Explain two `uses` clauses. Why is `dependency-check/Dependency-Check_Action@main` a weaker choice than a pinned version?
- **Investigate the error** *"Archive contains a file (../../ftp/legal.md) that would be extracted outside of the target directory"*: why does it occur, what is the source of the threat (show evidence that you found it), why is it dangerous (see OWASP Path Traversal), and why do the other jobs still finish?

## Phase 3 – Container image security scanning

**Container image security scanning** checks the image that will actually be deployed, not just the source code. An image contains a base operating system, a language runtime, the application and its dependencies, so it can carry vulnerabilities that SAST and SCA never see, for example in an outdated system library inherited from the base image. Scanning the built image in the pipeline catches these before the image is published or run.

**Trivy** is an open-source scanner from Aqua Security. For an image, it lists the operating-system packages and language packages inside it and matches their versions against vulnerability databases, reporting each finding with a severity from LOW to CRITICAL. It can also scan file systems, repositories and infrastructure-as-code files for misconfigurations and secrets. Its `exit-code` option decides whether findings fail the job: that is what later turns a report-only scan into a security gate.

Change `build` to export the image as an artifact, and add `container-scan`, which depends on `build`. In this phase the scan **reports only**:

```yaml
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: docker/setup-buildx-action@v3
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
        uses: aquasecurity/trivy-action@<tag>
        with:
          input: /tmp/juice-shop-image.tar
          format: table
          severity: CRITICAL,HIGH
          exit-code: '0'
```

`<tag>` = the current release tag of `aquasecurity/trivy-action` (check its releases page; the project README shows tags such as `v0.36.0`). Keep `sast-scan` and `sca-scan` as before. Commit with `feat: Add container scanning job`.

**Report:** describe each job; how does the image get from `build` to `container-scan`? What is the final output of the workflow? Explain and justify with evidence from your logs, including how many CRITICAL and HIGH findings Trivy lists and what `exit-code: '0'` means.

## Report format

One **PDF** per assignment. It must answer every question marked **Report**. Quality counts, not quantity: a concise, evidenced answer beats a long one, and page count will not influence your grade.
