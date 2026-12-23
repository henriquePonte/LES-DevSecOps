# Phase 1 — SAST and SCA

## Scope and workflow run

This report covers only Exercise 3, Sections 1.1 (SAST) and 1.2 (SCA). It records the initial validation of these assigned sections in [GitHub Actions run 51319509591](https://github.com/henriquePonte/LES-DevSecOps/actions/runs/51319509591), completed on 23 December 2026. This is not evidence of an integrated Phase 1 execution covering all team members' controls.

| Job | Result |
|---|---|
| `build` | Success |
| `sast-scan` | Success |
| `sca-scan` | Failure |
| `container-scan` | Success |

The overall workflow failed because `sca-scan` failed during archive analysis. The independent build, SAST and container-scan jobs succeeded.

![Run 13 summary showing all four job outcomes](evidence/01-pipeline-results.png)

## 1.1 SAST — Semgrep

The `sast-scan` job granted `contents: read`, `security-events: write` and `actions: read`. It installed Semgrep and ran:

```bash
semgrep scan --config auto --sarif \
  --output semgrep.sarif || true
```

The job used Semgrep 1.190.0. It scanned 1,263 tracked files, ran 406 rules and reported 88 findings. The scan step succeeded. The SARIF upload step, using `github/codeql-action/upload-sarif@v3` with `if: always()`, also succeeded; the log records that the SARIF was validated, uploaded and processed by GitHub.

Semgrep findings are static-analysis alerts that need triage. They indicate code patterns that may be risky; they do not, by themselves, confirm that a vulnerability is exploitable in this application. Semgrep labelled 88 findings as blocking in its output, but the workflow job remained successful because of `|| true`.

### Implications of `|| true`

Without `--error`, Semgrep normally exits successfully when findings are present, so `|| true` is not needed just to keep findings informational. It does make the shell command return success for any non-zero status from Semgrep, however, including operational errors such as an invalid configuration or an internal scan failure. The findings and a failed scan can therefore both appear as a successful step, and a green step alone does not prove that scanning completed correctly. In this run, the Semgrep log explicitly reports that scanning completed successfully and lists 88 findings.

The SARIF upload is a separate step. `if: always()` causes it to be attempted after the scan step, but does not guarantee success if the SARIF file is missing or invalid. In this run, GitHub successfully processed the uploaded SARIF. The action log also warned that CodeQL Action v3 is scheduled for deprecation in December 2026. The workflow retained `github/codeql-action/upload-sarif@v3` because that is the version specified by the exercise; the action version was not changed as part of this work.

## 1.2 SCA — OWASP Dependency-Check

The existing Dependency-Check configuration was retained. The job added an `actions/upload-artifact@v4` step for `reports/dependency-check-report.html`, named the artifact `sca-report`, and set `if: always()` and `if-no-files-found: warn`.

Dependency-Check 13.1.0 scanned 57 dependencies and reported 44 vulnerable dependencies, 135 vulnerabilities and 0 suppressed findings. Of the 44 vulnerable dependencies, the report lists the highest severity per dependency as CRITICAL for 8, HIGH for 20, MEDIUM for 13, MODERATE for 2 and LOW for 1. Examples listed as CRITICAL include `jsonwebtoken` 0.4.0 (4 vulnerability records), `marsdb` 0.6.11 (1) and `vite` 8.3.0 (7).

These are findings from matching dependency versions to vulnerability data, not confirmation that all 135 are exploitable in Juice Shop. Applicability depends on how the affected component is used and whether the vulnerable code path can be reached.

Dependency-Check failed after reporting three archive-analysis errors:

- Two ZIP entries were rejected because their paths would escape the extraction directory: `../../frontend/dist/frontend/assets/public/videos/owasp_promo.vtt` and `../../ftp/legal.md`.
- An encrypted ZIP entry could not be processed.

The path-traversal messages describe Dependency-Check refusing unsafe archive entries; they are not proof that a third-party dependency is vulnerable. Despite the scanner failure, the HTML report was written and the `sca-report` artifact upload succeeded. The artifact is listed on the run page and was downloaded for analysis as [sca-report.html](evidence/sca-report.html).

![Archive-analysis exception reported in the generated Dependency-Check report](evidence/05-sca-errors.png)

![Artifacts available from run 13](evidence/07-pipeline-artifacts.png)

![Dependency-Check report scan summary](evidence/08-sca-report.png)

The run log warned that the `node_modules` directories were absent beside both the root `package-lock.json` and `frontend/package-lock.json`, limiting analysis that relies on installed packages. It also says the Sonatype OSS Index Analyzer was disabled because credentials were not configured, and that some NPM Audit CVSS vector formats were unsupported. Dependency-Check describes its analysis as best effort, so false positives and false negatives remain possible.

## Evidence limitations

The evidence directory contains real captures for the run summary, one Dependency-Check archive exception, the artifact list and the report summary. Screenshots of the detailed Semgrep results, SARIF upload step, GitHub code-scanning alerts and SCA artifact-upload step were not available from the browser session, which was not authenticated. No replacement or simulated screenshots have been included. Although the SARIF upload succeeded, review of the alert types and individual alerts in GitHub Security remains pending. Semgrep and artifact-upload outcomes above are stated from the actual workflow logs and run artifact listing.
