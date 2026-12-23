# Phase 1 — SAST and SCA

## Scope

This report covers Sections 1.1 (SAST) and 1.2 (SCA) of Exercise 3. It does not cover container scanning or the other team members' responsibilities.

## SAST — Semgrep

The `sast-scan` job now grants `contents: read`, `security-events: write` and `actions: read`. Semgrep writes its results to `semgrep.sarif`, and `github/codeql-action/upload-sarif@v3` attempts to publish that file to GitHub Security even when the scan step fails.

The command ends with `|| true` as specified for this phase. This keeps a non-zero exit status from Semgrep from failing the scan step, so SAST findings are informational rather than an enforcing gate. It does not suppress failures from earlier commands in the step, such as a failed Semgrep installation.

## SCA — OWASP Dependency-Check

The existing Dependency-Check configuration is unchanged. An `actions/upload-artifact@v4` step now attempts to upload `reports/dependency-check-report.html` as `sca-report` after the scan, including when the scanner fails. If the report does not exist, `if-no-files-found: warn` records a warning rather than failing the upload step. This does not change the result of the Dependency-Check step itself.

## Execution results and evidence

The Phase 1 workflow configuration has not yet been executed on this branch. No scan findings, SCA report, run ID or screenshots are recorded here. Add results and evidence only after an actual workflow run.
