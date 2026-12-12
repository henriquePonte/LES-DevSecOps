# Phase 3 — Container Image Security Scanning

This document answers the Phase 3 **Report** question of Exercise 2:

> Describe each job; how does the image get from `build` to `container-scan`? What is the final output of the workflow? Explain and justify with evidence from your logs, including how many CRITICAL and HIGH findings Trivy lists and what `exit-code: '0'` means.

## 1. What was done

The pipeline from Phases 1 and 2 was extended in commit `ed3c52435` (*feat: Add container scanning job*):

- `build` now exports the image to a `.tar` file and uploads it as a workflow artifact.
- A new job, `container-scan`, downloads that artifact and scans it with Trivy. It only reports; it does not block.
- `sast-scan` and `sca-scan` were not changed.

| Item | Value |
|---|---|
| Run ID | **48973820057** (run #8 of `CI Pipeline`) |
| Run URL | <https://github.com/henriquePonte/LES-DevSecOps/actions/runs/48973820057> |
| Trigger | `pull_request` (PR #5, `feature/container-scan` into `main`) |
| Date | 12 December 2026, 12:23:55 UTC |
| Duration | 3 m 1 s |
| Overall conclusion | Failure, caused only by `sca-scan` (same ZIP archive errors as in Phase 2) |

![Run summary with the four jobs](evidence/01-run-summary.png)

## 2. The jobs

| Job | What it does | Depends on | Result | Time |
|---|---|---|---|---:|
| `build` | Builds the image from the `Dockerfile`, exports it as a `.tar` and uploads it as an artifact | – | Success | 2 m 30 s |
| `sast-scan` | Semgrep analyses our source code | – | Success | 51 s |
| `sca-scan` | OWASP Dependency-Check looks for vulnerable dependencies in the repository | – | Failure | 25 s |
| `container-scan` | Trivy scans the image produced by `build` | `build` | Success | 26 s |

`build`, `sast-scan` and `sca-scan` started together at 12:23:57. `container-scan` has `needs: build`, so it only started at 12:26:29, two seconds after `build` finished (12:26:27). If `build` failed, `container-scan` would be skipped, because there would be no image to scan. The failure of `sca-scan` does not affect it, because there is no `needs` between them.

```yaml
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

- `input`: scan a local `.tar` file instead of pulling an image from a registry.
- `format: table`: print a readable table in the log.
- `severity: CRITICAL,HIGH`: hide MEDIUM, LOW and UNKNOWN findings.
- `exit-code: '0'`: never fail because of findings (Section 5).

There is no checkout step: the job needs the image, not the source code.

![Steps of the container-scan job](evidence/02-container-scan-job.png)

**Choice of the Trivy version.** `v0.36.0` is the current release of `trivy-action`. The choice matters: on 19 March 2026 an attacker moved 76 of the 77 version tags of this action to credential-stealing code ([GHSA-69fq-xp46-6x23](https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23)). `v0.36.0` was published on 22 April 2026, after the incident, and GitHub marks it as an immutable release, so its tag cannot be moved. In our run it resolved to commit `ed142fd0673e97e23eac54620cfb913e5ce36c25`. This is a real example of the risk described in Phase 2 for mutable references.

## 3. How the image gets from `build` to `container-scan`

Each job runs on its own fresh virtual machine, so a file created in `build` does not exist in `container-scan`. The image is passed through GitHub's artifact storage:

1. **Export.** `outputs: type=docker,dest=/tmp/juice-shop-image.tar` makes Buildx write the image to a file. In Phase 1 the image stayed in the build cache and was lost at the end of the job.
2. **Upload.** `actions/upload-artifact@v4` stores the file under the name `juice-shop-image` (122,249,538 bytes, artifact ID 16616666947).
3. **Wait.** `needs: build` guarantees that the artifact exists before the next job starts. It only sets the order; it does not copy any files.
4. **Download.** `actions/download-artifact@v4` asks for the same name and places the file in `/tmp` of the new machine.
5. **Scan.** Trivy reads `/tmp/juice-shop-image.tar` through `input`.

![Export and upload in the build job](evidence/03-export-and-upload.png)

![Download and scan in the container-scan job](evidence/04-download-and-scan.png)

The SHA-256 digest is the same in both logs (`5c852c39…e8a40`), which proves that the scanned file is exactly the one that was built. The image is never pushed to a registry, so no credentials are needed and the token keeps `contents: read`.

## 4. Trivy results

| Type of finding | CRITICAL | HIGH | Total |
|---|---:|---:|---:|
| Debian 13.8 packages (14 packages) | 0 | 0 | 0 |
| npm packages (594 packages) | 10 | 51 | 61 |
| **Vulnerabilities** | **10** | **51** | **61** |
| Secrets found in files (separate check) | 1 | 3 | 4 |

![Trivy results](evidence/05-trivy-results.png)

**Trivy lists 10 CRITICAL and 51 HIGH vulnerabilities**, all in npm packages. It also reports 4 secrets, because Trivy also looks for secrets by default.

### 4.1 Vulnerabilities

- **The operating system has no CRITICAL or HIGH findings.** The final image uses a distroless base with only 14 Debian packages. The larger `node:24` image is only used in the `installer` stage and is not part of the result.
- **The risk is in the application's dependencies.** One package, `tar` 6.2.1 (installed by `sqlite3`), accounts for 22 of the 61 findings.
- **Some of them are intentional.** `package.json` fixes `jsonwebtoken` at 0.4.0 and `express-jwt` at 0.1.3. Both bring CVE-2015-9235 (CRITICAL), which lets an attacker bypass the verification of a token. Juice Shop has a challenge about this, *Unsigned JWT*, in the category *Vulnerable Components*. In a real application these two would be among the first to upgrade.
- **60 of the 61 have a fixed version.** The exception is `marsdb` 0.6.11 (command injection, CRITICAL), which would have to be replaced.

### 4.2 Secrets

- **Three HIGH private keys** belong to Juice Shop: `lib/insecurity.ts`, its compiled copy `build/lib/insecurity.js`, and `infrastructure/terraform/networking.tf`.
- **The CRITICAL AWS key is ours, and it is fake.** It is in `docs/assignment-1/evidence/secret-scanning/03-fake-secret-blocked.log`, our Gitleaks evidence from Exercise 1. It reached the image because the `Dockerfile` runs `COPY . /juice-shop` and `.dockerignore` does not exclude `docs/`. The key is harmless, but the finding shows that files unrelated to the application are being shipped. Adding `docs/` to `.dockerignore` would fix it; we left it unchanged because it is outside this phase.

### 4.3 Limitations

- A finding means that a vulnerable version is present, not that it can be exploited in this application.
- "0" for Debian only covers the selected severities. A local scan without the filter lists 40 lower ones (26 MEDIUM, 12 LOW, 2 UNKNOWN).
- The Node.js runtime itself is not in Trivy's package lists, so this scan says nothing about it.
- The vulnerability database is updated all the time, so the same image can give different numbers later.

## 5. What `exit-code: '0'` means

Every command ends with an exit code. GitHub Actions treats 0 as success and anything else as failure. The `exit-code` option sets the code Trivy returns **when it finds something**.

With `'0'`, Trivy prints its findings and still returns 0. That is why `container-scan` is green in spite of 61 vulnerabilities: **green means that the scan ran, not that the image is safe**. A real execution error would still fail the job: in a local test with a missing `.tar` file, Trivy returned 1 even with `--exit-code 0`.

With `'1'`, the same findings would fail the job, and the scan would become a security gate. We confirmed this locally with the same Trivy version (0.70.0) on an image built from the same sources. The findings are identical and only the exit code changes:

![Local comparison of exit-code 0 and 1](evidence/06-exit-code-local.png)

Starting with report only is sensible: with `'1'`, the 61 existing findings would block every change before the team had decided which ones to fix or accept.

## 6. Final output of the workflow

1. **One downloadable artifact**, `juice-shop-image`, with the built image. It is kept for 90 days (until 12 March 2027).
2. **The Trivy report**, printed in the `container-scan` log. It is not saved as a file.
3. **The Semgrep report**, printed in the `sast-scan` log: 86 findings, 3 more than in Phase 2. The 3 new ones are the `uses` clauses added in this phase, which reference tags instead of commit SHAs.
4. **The Dependency-Check errors** in the `sca-scan` log. Its HTML report is not uploaded, so it is lost with the runner.
5. **The status of the run: Failure.** One failed job is enough to mark the whole run as failed. Here it is `sca-scan`, because of the unsafe ZIP files explained in Phase 2, and not the Trivy findings.

Nothing is published or deployed: the workflow builds the image and reports on it, but does not yet block anything because of vulnerabilities.

## 7. Evidence files

- [`03-export-and-upload.log`](evidence/03-export-and-upload.log), [`04-download-and-scan.log`](evidence/04-download-and-scan.log): excerpts of the two jobs.
- [`05-trivy-results.log`](evidence/05-trivy-results.log): condensed results, with the 10 CRITICAL vulnerabilities.
- [`06-exit-code-local.log`](evidence/06-exit-code-local.log): the local check, run with the official Trivy container image.
- [`run-48973820057-container-scan.log`](evidence/run-48973820057-container-scan.log): complete log of the `container-scan` job, with all 61 vulnerabilities.

Images 03 to 06 were made from these text files, because the web page only shows logs to signed-in users.
