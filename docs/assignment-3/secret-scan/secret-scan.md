# Phase 2: Secret Scanning in CI (Gitleaks)

## Scope and workflow runs

This report covers Exercise 3, Section 2.1, and the first item of the Phase 2 Report: evidence of the Gitleaks execution and its findings. It also separates intentional test data from secrets that would be a real risk in a production project. We added the `secret-scan` job in commit `afe4ed2d4` (*feat: Add server-side secret scanning with Gitleaks*) and opened PR #10, which is stacked on PR #9 (Phase 1).

On 23 December 2026 the same commit ran twice. Each run scanned a different set of commits:

| Run | Event | `secret-scan` | Commits scanned | Findings |
|---|---|---|---:|---:|
| [51347453017](https://github.com/henriquePonte/LES-DevSecOps/actions/runs/51347453017) | `pull_request` | Success (14 s) | 1 | 0 |
| [51347450373](https://github.com/henriquePonte/LES-DevSecOps/actions/runs/51347450373) | `workflow_dispatch` | Failure (18 s) | 21,443 | 218 |

![Job secret-scan in both runs](evidence/01-runs-summary.png)

Both runs ended in failure overall, because `container-scan` failed at the Trivy gate and `sca-scan` failed with the Dependency-Check archive errors. Neither of these is related to this section; both are explained in [container-scan.md](../container-scan/container-scan.md).

## Configuration

```yaml
  secret-scan:
    runs-on: ubuntu-latest
    permissions:
      contents: read
    steps:
      - uses: actions/checkout@v4
        with:
          fetch-depth: 0

      - name: Run Gitleaks
        uses: gitleaks/gitleaks-action@v2
        env:
          GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
```

The job follows the brief exactly. `fetch-depth: 0` clones the full Git history instead of only the latest commit. The job has read-only access to the repository contents. The action uses `GITHUB_TOKEN` to list the commits of a pull request through the GitHub API. The action needs no `GITLEAKS_LICENSE`, because the repository belongs to an individual user and not to an organisation (`[henriquePonte] is an individual user. No license key is required.`).

The action is the CI counterpart of the pre-commit hook from [Exercise 1](../../assignment-1/secret-scanning.md). That hook runs on the developer's machine and can be skipped with `git commit --no-verify`. The CI job runs on GitHub's runners for every pull request, so a developer cannot skip it locally.

**Gitleaks version.** `gitleaks-action@v2` (release v2.3.9) installs Gitleaks 8.24.3 by default, while our pre-commit hook pins 8.28.0. The default rules ship inside the binary, and they changed between the two versions. For example, the AWS rule in 8.28.0 accepts only the characters real key IDs use, and 8.28.0 adds rules for Anthropic, Notion and other services. We scanned the full history locally with both versions and got the same 218 findings, with identical fingerprints ([05-local-checks.log](evidence/05-local-checks.log)). The mismatch has no effect in this repository today, but it could make a commit pass in one place and fail in the other.

## Which commits Gitleaks scans

The event that starts the workflow decides the scope, not `fetch-depth`. We read the action's source at `v2` (`src/index.js` and `src/gitleaks.js`):

- **`pull_request`**: only the commits of the pull request, with `--log-opts=--no-merges --first-parent <first>^..<last>`. In run 51347453017 this was one commit, with no findings, so the job passed.
- **`push`**: only the commits in the push.
- **`workflow_dispatch` and `schedule`**: no `--log-opts`, so the whole history of every fetched branch and tag. In run 51347450373 this was 21,443 commits, with 218 findings, so the job failed.

![Pull request run: one commit scanned, no leaks](evidence/02-pr-scan.png)

The full clone is still needed: without it the runner would not have the pull request's commits to scan. It does not, however, make a pull request run look at older commits. This is a sensible default for a gate, because a pull request is blamed only for what it adds. The cost is that a secret that is already in the history is found only by a manual or scheduled run. Our workflow has no `schedule` trigger, so today the history is scanned only when someone starts the workflow by hand.

## Findings of the full-history scan

The scan found **218 findings in 64 files and 88 commits**. By rule: `generic-api-key` 158, `jwt` 53, `private-key` 6 and `aws-access-token` 1. Gitleaks runs with `--redact`, so every value appears as `REDACTED` in the log and in the `gitleaks-results.sarif` artifact. The CI findings matched a local scan with the same version finding by finding.

The four fingerprints in `.gitleaksignore`, which we added in Exercise 1 for the fake key in our evidence logs, were applied in CI as well (`skipping finding: global fingerprint`). The documented exceptions therefore work the same way locally and on the server.

![Full-history run: ignored fingerprints, one finding, totals](evidence/03-full-history-scan.png)

We classified every finding by the file it is in:

| | Category | Findings | What it is | Risk in a real project |
|---|---|---:|---|---|
| A | Test code and fixtures | 189 | JWTs and keys in `test/`, `cypress/` and frontend `*.spec.ts` files | Low: test values that are not valid anywhere |
| B | Seed data | 11 | Passwords and TOTP secrets of the fake user accounts in `data/static/users.yml` and its older versions | High if they belonged to real users |
| C | Keys and passwords in application and infrastructure code | 12 | RSA private key for signing JWTs (`lib/insecurity.js`), RSA private key in `terraform/networking.tf` (marked `vuln-line` for a coding challenge), credentials checked in `routes/login.*`, and the secret that signed cookies, sessions and JWTs in `server.js` (2014) | Critical: a leaked signing key lets anyone forge a valid token for any user |
| D | False positives | 4 | Passkey provider identifiers (AAGUIDs) and a public token contract address (`BeeTokenAddress`) | None: they are not secrets |
| E | Third-party service token | 1 | A Code Climate `repo_token` in `.travis.yml` (2014) | High: must be revoked; deleting the file does not remove it from the history |
| F | Our fake AWS key | 1 | The example key from the Exercise 1 statement, `docs/assignment-1/exercise-01_plan_and_protect.md:191` | None: test data |

![The 218 findings classified by origin](evidence/04-findings-by-category.png)

Categories A to D are what the brief warns about. Juice Shop is deliberately insecure, so its tests, seed data and challenge code contain secrets on purpose. They are still useful as a catalogue of the secret types that matter in a real project. The keys in category C are the most serious: a JWT signing key or an infrastructure private key in the repository gives full control to anyone who reads it.

Category E is the only finding that is a credential for an external service. The file was deleted long ago, but the token remains in the public history. In a real project it would have to be revoked at the provider. Rewriting the history would not help, because copies of the repository already exist.

Category F is ours. A teammate committed the exercise statement on 5 December 2026 (`622aee137`), the day before the pre-commit hook and `.gitleaksignore` were added (6 December, `0521cf2f3` and `25cef0051`). Exercise 1 had already identified this case as a limit of the local hook ([`10-already-committed-secret.log`](../../assignment-1/evidence/secret-scanning/10-already-committed-secret.log)). The CI history scan is the control that catches it. The key is fake, so the right response is a documented entry in `.gitleaksignore`, with a reason, an owner and a date.

## Assessment and limitations

- **The job detects secrets; it does not prevent them.** By the time the job runs, the commit is already on GitHub, and the repository is public. A secret found in CI has to be rotated, not only removed. The local hook remains the only control that acts before the secret leaves the machine. GitHub's push protection would add a server-side check at push time.
- **A full-history run is always red.** With 218 historical findings, mostly intentional, any `workflow_dispatch` run fails, so a failure carries no new information. To be usable, the history needs a baseline: reviewed entries in `.gitleaksignore`, or an allowlist for test paths in a `.gitleaks.toml`. Pull request runs avoid the problem because they scan only new commits. This points to the policy for Section 2.3: a new secret in a pull request blocks the build, and historical findings are reviewed and documented.
- **A finding points to the commit that introduced the secret.** The RSA key is reported in `lib/insecurity.js` (2017), a file that no longer exists. The same key is still in `lib/insecurity.ts:21`, because renaming a file does not add the line again. A path that is missing from `HEAD` therefore does not prove that the secret is gone, and triage has to check the current tree.
- **The CI and the hook use different versions** (8.24.3 and 8.28.0), as explained above.
- **Supply chain.** `gitleaks/gitleaks-action@v2` is a movable tag, not an immutable release. The action runs with `GITHUB_TOKEN`. Both runs warned that the action targets Node.js 20 and was forced to run on Node.js 24. After the `trivy-action` incident described in Phase 1, pinning the action to a commit SHA or moving to the immutable `v3.0.0` release would reduce the risk.

## Evidence files

- [`01-runs-summary.log`](evidence/01-runs-summary.log): result, duration, commits scanned and findings of `secret-scan` in both runs.
- [`02-pr-scan.log`](evidence/02-pr-scan.log): the pull request run (event type, Gitleaks command with `--log-opts`, no leaks).
- [`03-full-history-scan.log`](evidence/03-full-history-scan.log): the `workflow_dispatch` run (ignored fingerprints, one finding, totals).
- [`04-findings-by-category.log`](evidence/04-findings-by-category.log): the 218 findings of the SARIF artifact, classified by file.
- [`05-local-checks.log`](evidence/05-local-checks.log): local check, not part of the pipeline, comparing Gitleaks 8.24.3 and 8.28.0 and comparing the CI findings with a local scan.
- [`run-51347453017-secret-scan.log`](evidence/run-51347453017-secret-scan.log), [`run-51347450373-secret-scan.log`](evidence/run-51347450373-secret-scan.log): complete logs of both `secret-scan` jobs.

We removed the authors' e-mail addresses from the committed logs and did not commit the SARIF artifact, because it lists the name, e-mail and commit message of every author. The artifact is available from run 51347450373. Images 01 to 04 were made from the text files.
