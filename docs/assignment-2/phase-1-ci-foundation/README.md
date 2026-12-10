# Phase 1 – The CI foundation: building the container

This document gathers everything needed to answer the Phase 1 **Report** question of Exercise 2:

> Evidence of a completed run (include the run URL or ID) and a simple explanation of each section of `ci.yml`, including the new `permissions` block and the `pull_request` trigger. Why does the push trigger name `master`, and what would happen with `main`?

## 1. What was done

1. Juice Shop's own pipeline was renamed with `git mv .github/workflows/ci.yml .github/workflows/juice-shop-ci.yml` (commit `44f324d77`, *chore: Rename Juice Shop's original CI workflow*), so that its history was kept and our new file would not overwrite it.
2. That workflow (`CI/CD Pipeline`) was then disabled in the Actions tab. `gh workflow list` confirms it is `disabled_manually` (see [`04-run-view.log`](evidence/04-run-view.log)).
3. A new `.github/workflows/ci.yml` was created and pushed in commit `f92ce7753` (*feat: Add initial CI workflow*).
4. The push started the workflow automatically and the run finished successfully.

One change was made to the file given in the statement: the push trigger names `main` instead of `master`, because `main` is the default branch of our repository (explained in Section 4).

## 2. Evidence of a completed run

| Item | Value |
| --- | --- |
| Workflow | `CI Pipeline` (`.github/workflows/ci.yml`) |
| Run ID | **48576070807** (run #1 of this workflow) |
| Run URL | <https://github.com/henriquePonte/LES-DevSecOps/actions/runs/48576070807> |
| Job | `build`, job ID 149256798006 |
| Trigger | `push` to `main` |
| Commit | `f92ce77535c88ec208c4981913eb8b218b6f8538` (`feat: Add initial CI workflow`) |
| Started | 10 December 2026, 15:06:31 UTC |
| Result | **Success** |
| Duration | 2 m 52 s in total (the `build` job took 2 m 49 s, most of it in the Docker build) |
| Runner | GitHub-hosted, `ubuntu-latest`, which resolved to Ubuntu 26.04.1 LTS |

The run summary shows the push to `main`, the commit, the `Success` status and the single `build` job:

![Run 48576070807: summary page with status Success](evidence/01-run-summary.png)

All steps of the `build` job finished successfully. The three steps we wrote in `ci.yml` appear between the steps that GitHub adds itself (`Set up job`, the `Post ...` clean-up steps and `Complete job`):

![Steps of the build job](evidence/02-build-job-steps.png)

GitHub also keeps the exact workflow file that was used for the run, pinned to commit `f92ce77`:

![Workflow file used by the run](evidence/03-workflow-file.png)

The same result can be seen from the terminal with the GitHub CLI. The output also shows that the original Juice Shop pipeline is disabled and which default branch each repository uses:

![gh CLI output for the run, the workflow list and the default branches](evidence/04-run-view.png)

Text versions of the evidence:

- [`04-run-view.log`](evidence/04-run-view.log): `gh run view`, `gh run list`, `gh workflow list` and the default branches.
- [`05-setup-job.log`](evidence/05-setup-job.log): the `Set up job` step, including the token permissions.
- [`06-checkout-and-build.log`](evidence/06-checkout-and-build.log): the main lines of the checkout and build steps.
- [`run-48576070807-full.log`](evidence/run-48576070807-full.log): the complete log of the run (`gh run view 48576070807 --log`). The web page only shows logs to signed-in users, so the log images below were made from this file. A personal email address that appeared in the build provenance metadata was replaced with `<redacted>`.

### Warnings seen in the run (not errors)

- **Node.js 20 deprecation annotation.** `actions/checkout@v4`, `docker/setup-buildx-action@v3` and `docker/build-push-action@v5` are built for Node.js 20, which GitHub has deprecated, so the runner forces them to run on Node.js 24. The run is not affected. Newer major versions of these actions would remove the warning.
- **"No output specified with docker-container driver".** Because of `push: false` and no `load` or `outputs` option, the image is built but only stays in the Buildx cache. It is not pushed to a registry and not loaded into the local Docker daemon. This is fine for Phase 1, whose only goal is to prove that the image builds, but it is the reason why Phase 3 adds `outputs: type=docker,dest=/tmp/juice-shop-image.tar` so that the image can be passed to the Trivy scan.

## 3. Explanation of each section of `ci.yml`

The file used in the run:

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

### 3.1 `name`

`name: CI Pipeline` is the name shown in the Actions tab and in the run list. It is only a label and does not change how the workflow behaves. It differs from the original `CI/CD Pipeline`, so the two workflows are easy to tell apart.

### 3.2 `on` (triggers)

`on` lists the events that start a run. There are three:

- **`push` with `branches: ["main"]`.** A run starts whenever commits are pushed to `main`. The `branches` filter means that pushes to any other branch (for example a feature branch) do **not** start a run through this trigger. Our run 48576070807 was started by this trigger (`Triggered via push`, branch `main`).
- **`pull_request`.** A run starts when a pull request is opened, reopened or receives new commits (the default activity types `opened`, `synchronize` and `reopened`). Since no `branches` filter is given, this works for pull requests into any branch. The run does not test the branch on its own: GitHub builds a temporary merge commit (`refs/pull/<number>/merge`) of the pull request into the target branch, so we see whether the code would still build *after* the merge. This is what makes CI useful as a check *before* code reaches `main`, and later in the exercise it is where the security gates will block bad changes. For pull requests that come from a fork, GitHub gives the run a read-only token and does not pass repository secrets, so code from outside cannot abuse the pipeline.
- **`workflow_dispatch`.** Adds a *Run workflow* button in the Actions tab (and allows `gh workflow run`), so the pipeline can be started by hand, for example to run it again without making a new commit.

### 3.3 `permissions` (new block)

```yaml
permissions:
  contents: read
```

Each run receives an automatic `GITHUB_TOKEN`, which steps use to talk to the GitHub API (for example `actions/checkout` uses it to clone the repository). The `permissions` block sets what this token is allowed to do. Here it may only **read** the repository contents. Every scope that is not listed (issues, pull requests, packages, actions, and so on) gets **no access** at all.

Without this block, the token would get the repository's default permissions, which, depending on the repository or organisation settings, can include **write** access to the code, packages and other resources. This block applies the **principle of least privilege**: the build only needs to read the code, so that is all it gets. If a step were compromised (for example a malicious third-party action, or a build script changed by an attacker in a pull request), it could not use the token to push code, create releases or change issues.

The run log proves that the restriction was applied. In the `Set up job` step, GitHub lists the token permissions as only `Contents: read` and `Metadata: read` (metadata read access is always granted):

![GITHUB_TOKEN permissions in the Set up job step](evidence/05-setup-job-token-permissions.png)

### 3.4 `jobs` and `build`

`jobs` contains the units of work of the workflow. In Phase 1 there is only one job, `build`. Each job runs on a fresh virtual machine that is thrown away at the end. When there is more than one job they run in parallel unless `needs` sets an order (this will be used in Phase 3).

`runs-on: ubuntu-latest` chooses a GitHub-hosted Linux runner. `ubuntu-latest` is a moving label. In our run it pointed to Ubuntu 26.04.1 LTS (image `ubuntu-26.04`, see the screenshot above). Docker is already installed on this image, which the build needs.

### 3.5 `steps`

The steps run in order on the same runner. Each one has a `name` (shown in the logs) and either runs shell commands (`run`) or reuses a published action (`uses`). All three of ours use actions, written as `owner/repository@version`:

1. **Checkout repository (`actions/checkout@v4`).** The runner starts empty, so this step clones the repository at the commit that started the run. The log shows it fetching exactly commit `f92ce77...` with `fetch-depth: 1` (only the latest commit, which is faster) and checking out `main`. It uses the `GITHUB_TOKEN`, which only needs read access for this.
2. **Set up Docker Buildx (`docker/setup-buildx-action@v3`).** Creates a Docker Buildx builder (BuildKit). Buildx is the modern Docker build engine. It supports caching, multi-stage builds in parallel and exporting the result in different formats, and it is required by the next action.
3. **Build the Docker image (`docker/build-push-action@v5`).** Builds the image from the repository's `Dockerfile`. Its inputs under `with` are:
   - `context: .`: the build context is the root of the repository, where the `Dockerfile` is.
   - `push: false`: the image is **not** pushed to any registry. In this phase we only want to know that the image builds. Pushing would also need registry credentials and a token with more permissions.
   - `tags: juice-shop-image:latest`: the name and tag given to the image.

The log shows the Juice Shop `Dockerfile` being built in two stages: an `installer` stage based on `node:24`, which installs the dependencies and generates an SBOM (`npm run sbom`), and a final stage based on `gcr.io/distroless/nodejs24-debian13`, which only copies in the finished application. The last stage completes (`#26 DONE`), so the image built correctly:

![Main lines of the checkout and build steps](evidence/06-checkout-and-build.png)

## 4. Why `master` in the statement, and what happens with `main`

A push filter only matches the **exact** branch name. GitHub does not treat `main` and `master` as the same thing.

- **Juice Shop upstream.** The official repository's default branch is `master` (`gh repo view juice-shop/juice-shop` returns `"name":"master"`). That is why the statement uses `branches: ["master"]`. If the trigger said `main` there, a push to `master` would never match the filter, so **pushes would never start the pipeline**. There would be no error message either: the workflow would simply never run on push, and it could only be started by a pull request or by hand. This is risky because it looks like CI is configured when in practice nothing is being checked.
- **Our repository.** Our copy (`henriquePonte/LES-DevSecOps`) uses `main` as its default branch (`gh repo view` returns `"name":"main"`), so we followed the note in the statement ("if your copy uses a different default branch, put its name here") and used `branches: ["main"]`. With `master` in our file the problem would be the opposite one: pushes to `main` would be ignored. Run 48576070807, triggered by a push to `main`, shows that our filter is correct.

The other two triggers do not depend on this: `pull_request` has no branch filter, and `workflow_dispatch` is manual. However, the push to the default branch is the most important event, because it checks the code that is actually merged.

## 5. Short summary for the report

- **Evidence:** run **48576070807** (<https://github.com/henriquePonte/LES-DevSecOps/actions/runs/48576070807>), started by the push of commit `f92ce77` to `main`, finished with **Success** in 2 m 52 s. Screenshots 01–06.
- **`name`:** label of the workflow in the Actions tab.
- **`on`:** `push` to `main` (only that branch), `pull_request` (any pull request, tested as a merge commit before merging, read-only for forks), `workflow_dispatch` (manual start).
- **`permissions`:** `contents: read` limits the automatic `GITHUB_TOKEN` to reading the code (least privilege). Every other scope gets no access. The log confirms `Contents: read` and `Metadata: read` only.
- **`jobs` / `build` / `runs-on`:** one job on a fresh `ubuntu-latest` VM (Ubuntu 26.04 in our run).
- **`steps`:** checkout the code → set up Buildx → build the image from the `Dockerfile` with `push: false` and tag `juice-shop-image:latest`.
- **`master` vs `main`:** the filter matches the exact branch name. Upstream Juice Shop uses `master`, so `main` would mean pushes never trigger the pipeline (silently). Our copy uses `main`, so we wrote `main`.
- **Observations:** a Node.js 20 deprecation warning for the three actions, and a Buildx warning that the image only stays in the build cache (fixed in Phase 3 by exporting it as a `.tar`).
