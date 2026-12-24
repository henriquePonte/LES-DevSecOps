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

The job used Semgrep 1.190.0. It scanned 1,263 tracked files, ran 406 rules and reported 88 findings. The log also lists 1,074 available code rules; the scan summary confirms 406 rules were run. The scan step succeeded.

![Semgrep scan summary showing 1,263 targets, 406 rules run and 88 findings](evidence/02-sast-results.png)

Semgrep findings are static-analysis alerts that need triage. They indicate code patterns that may be risky; they do not, by themselves, confirm that a vulnerability is exploitable in this application. This run did not use `--error`, so findings alone would normally not make Semgrep return a non-zero exit code. The workflow job succeeded, and `|| true` would have masked any non-zero exit from Semgrep, including operational errors; however, the run #13 log reports that scanning completed successfully, and no operational Semgrep error was observed.

### Implications of `|| true`

Without `--error`, Semgrep normally exits successfully when findings are present, so `|| true` is not needed just to keep findings informational. It does make the shell command return success for any non-zero status from Semgrep, however, including operational errors such as an invalid configuration or an internal scan failure. The findings and a failed scan can therefore both appear as a successful step, and a green step alone does not prove that scanning completed correctly. In this run, the Semgrep log explicitly reports that scanning completed successfully and lists 88 findings.

The SARIF upload is a separate step. `if: always()` causes it to be attempted after the scan step, but does not guarantee success if the SARIF file is missing or invalid. In this run, the step validated `semgrep.sarif`, uploaded the code-scanning results and completed successfully. The action log also warned that CodeQL Action v3 is scheduled for deprecation in December 2026. The workflow retained `github/codeql-action/upload-sarif@v3` because that is the version specified by the exercise; the action version was not changed as part of this work.

![Successful SARIF validation and upload to GitHub Code Scanning](evidence/03-sarif-upload.png)

### GitHub Code Scanning alerts

The Code Scanning screenshot shows 88 open alerts and 0 closed alerts for `main`, matching the number of Semgrep findings reported in the run. The visible alerts are attributed to Semgrep OSS. Examples of rule types shown in the captured list include:

- String concatenation in a security-sensitive JavaScript context (`code-string-concat`), with an example at `routes/userProfile.ts`.
- Sequelize injection (`express-sequelize-injection`), with examples at `routes/search.ts` and `routes/login.ts`.
- Express remote-property injection (`remote-property-injection`), with an example at `routes/currentUser.ts`.
- Detected JWT token patterns (`detected-jwt-token`), including entries under frontend test files.
- Detected AWS access-key-ID patterns (`detected-aws-access-key-id-value`), including entries in documentation files.

The visible UI badges include `Error`, and some entries also show `Test` or `Documentation`. These are the labels displayed for the listed alerts; they do not establish that the values are live credentials or that each flagged code pattern is exploitable. The screenshot captures only part of the list, so the remaining alerts have not been individually classified or triaged.

![GitHub Code Scanning list showing 88 open Semgrep alerts and representative rule types](evidence/04-code-scanning-alerts.png)

## 1.2 SCA — OWASP Dependency-Check

The existing Dependency-Check configuration was retained. The job added an `actions/upload-artifact@v4` step for `reports/dependency-check-report.html`, named the artifact `sca-report`, and set `if: always()` and `if-no-files-found: warn`.

Dependency-Check 13.1.0 scanned 57 dependencies and reported 44 vulnerable dependencies, 135 vulnerabilities and 0 suppressed findings. Of the 44 vulnerable dependencies, the report lists the highest severity per dependency as CRITICAL for 8, HIGH for 20, MEDIUM for 13, MODERATE for 2 and LOW for 1. Examples listed as CRITICAL include `jsonwebtoken` 0.4.0 (4 vulnerability records), `marsdb` 0.6.11 (1) and `vite` 8.3.0 (7).

#### Critical dependencies and their potential impact

The table lists the eight dependencies whose highest severity is CRITICAL. The impact comes from the advisories in [sca-report.html](evidence/sca-report.html). The last column is our own reading of the repository, not a test of the exploit.

| Dependency | Main advisory | Potential impact | Relevance in Juice Shop |
|---|---|---|---|
| `jsonwebtoken` 0.4.0 | CVE-2015-9235 | An attacker can bypass token verification and forge a login token for any user | High. Direct dependency, pinned on purpose for the JWT challenges |
| `marsdb` 0.6.11 | GHSA-5mrr-rgp6-x4gr | Code execution on the server through `$where` queries. No fix is available | High. `routes/showProductReviews.ts` and `routes/trackOrder.ts` build `$where` queries from request parameters |
| `handlebars` 4.7.9 | CVE-2026-106445, CVE-2026-106446 | Code execution on the server if an attacker controls a template | Lower. Used through `hbs` for the data erasure pages, with template files stored in the repository |
| `lodash` 2.4.2 | CVE-2019-10744 | Prototype pollution: an attacker can add or change properties on all objects and alter how the application behaves | Not confirmed. Used only inside `sanitize-html` 1.4.2 |
| `crypto-js` 3.3.0 | CVE-2023-46233, CVE-2026-71851 | Weak key derivation and predictable random values make encrypted data easier to break | Lower. Used only through `pdfkit`, which creates the order PDF |
| `proxy-addr` 2.0.7 | CVE-2026-90711 | An attacker can spoof the client IP address | Lower. It needs a trusted subnet written as an IPv4-mapped IPv6 address, which `server.ts` does not configure |
| `cross-spawn` 7.0.6 | GHSA-ghv9-86vm-4v8m | Command injection when running batch files on Windows | None in the container, which runs Linux. Development dependency |
| `vite` 8.3.0 | CVE-2026-140097 | Code execution if the development server is exposed to the network | None in the container. Used only to build and test the frontend |

The HIGH findings follow the same pattern. `sanitize-html` 1.4.2 allows cross-site scripting, `express-jwt` 0.1.3 allows an authorisation bypass, and `body-parser`, `multer`, `engine.io` and `ws` have denial-of-service flaws. The most urgent upgrades in a real project would be `jsonwebtoken`, `express-jwt` and `sanitize-html`, and `marsdb` would have to be replaced.

These are findings from matching dependency versions to vulnerability data, not confirmation that all 135 are exploitable in Juice Shop. Applicability depends on how the affected component is used and whether the vulnerable code path can be reached.

Dependency-Check failed after reporting three archive-analysis errors:

- Two ZIP entries were rejected because their paths would escape the extraction directory: `../../frontend/dist/frontend/assets/public/videos/owasp_promo.vtt` and `../../ftp/legal.md`.
- An encrypted ZIP entry could not be processed.

The path-traversal messages describe Dependency-Check refusing unsafe archive entries; they are not proof that a third-party dependency is vulnerable. Despite the scanner failure, the HTML report was written and the `sca-report` artifact upload succeeded. The artifact is listed on the run page and was downloaded for analysis as [sca-report.html](evidence/sca-report.html).

![Archive-analysis exception reported in the generated Dependency-Check report](evidence/05-sca-errors.png)

![Artifacts available from run 13](evidence/07-pipeline-artifacts.png)

![Dependency-Check report scan summary](evidence/08-sca-report.png)

![Successful upload of the sca-report artifact after the Dependency-Check step failed](evidence/06-sca-artifact-upload.png)

The run log warned that the `node_modules` directories were absent beside both the root `package-lock.json` and `frontend/package-lock.json`, limiting analysis that relies on installed packages. It also says the Sonatype OSS Index Analyzer was disabled because credentials were not configured, and that some NPM Audit CVSS vector formats were unsupported. Dependency-Check describes its analysis as best effort, so false positives and false negatives remain possible.

## Evidence and remaining limitations

The evidence directory contains captures for all eight requested items: the pipeline result, Semgrep summary, SARIF upload, Code Scanning alerts, Dependency-Check archive error, SCA artifact upload, pipeline artifacts and Dependency-Check report summary. The captures support the run outcomes and counts described above; the report HTML is also retained as `evidence/sca-report.html`.

The Code Scanning capture is a partial view of the alert list, not an exhaustive review of all 88 findings. Dependency-Check limitations remain: both root and frontend `node_modules` directories were absent, the Sonatype OSS Index Analyzer was disabled because credentials were not configured, and some NPM Audit CVSS vector formats were unsupported. Results therefore require triage and may include false positives or miss issues.

## Phase 2 — Option A: Enforcing SAST Security Gate

### Configuration change

In Phase 1, Semgrep ran in informational mode:

```bash
semgrep scan --config auto --sarif \
  --output semgrep.sarif || true
```

For Option A, the command was changed to enforce ERROR-severity findings:

```bash
semgrep scan --config auto --severity ERROR \
  --error --sarif --output semgrep.sarif
```

The `|| true` fallback was removed. The job permissions remained `contents: read`, `security-events: write` and `actions: read`. The SARIF upload step also remained unchanged, including `if: always()` and `github/codeql-action/upload-sarif@v3`, so it could run after a failing scan.

### Comparison with the Phase 1 baselines

| Run | Context | Semgrep findings | Rules run | Files analyzed | SAST result and SARIF |
|---|---|---:|---:|---:|---|
| [#18](https://github.com/henriquePonte/LES-DevSecOps/actions/runs/51340498308) | Integrated Phase 1 baseline; informational SAST | 88 | 406 | 1,263 | SAST success; SARIF upload success |
| [#24](https://github.com/henriquePonte/LES-DevSecOps/actions/runs/51351166323) | Last run before Option A; informational SAST | 90 | 406 | 1,278 | SAST succeeded; SARIF upload succeeded |
| [#25](https://github.com/henriquePonte/LES-DevSecOps/actions/runs/51353481586) | Option A, commit `791b7c07d642d9fb0b68417326a71a001ff71107` | 25 (all 25 blocking) | 119 | 1,278 | SAST failed with exit code 1; SARIF upload succeeded |

These counts are not a like-for-like trend. Run #25 used `--severity ERROR`, which restricted the rules and results considered by the gate; the 25 findings are not evidence that the other findings from #24 were fixed. The scan log identifies Semgrep 1.190.0 and says the scan completed successfully.

![Run 25 pipeline job results](evidence/09-option-a-pipeline-results.png)

![Semgrep scan summary showing 25 blocking findings, 119 rules and 1,278 files](evidence/10-option-a-sast-results.png)

![Semgrep command exit code 1](evidence/11-option-a-exit-code.png)

The Semgrep command returned exit code 1 because the scan found 25 blocking ERROR findings. The log reports `Scan completed successfully`; this was a policy-gate failure, not an operational failure of Semgrep. Without `|| true`, an operational non-zero exit from Semgrep would also fail the job, so a failed job must be interpreted using the scanner log rather than assumed to be a finding-driven gate.

### SARIF publication and Code Scanning alerts

The upload step ran despite the failed scan, validated `semgrep.sarif`, and logged `Successfully uploaded results`. This confirms that the `if: always()` publication step worked for this run.

![SARIF upload completed successfully after the SAST scan failed](evidence/12-option-a-sarif-upload.png)

At the time of capture, GitHub Code Scanning filtered to open alerts on `main` showed 25 open and 67 closed alerts. The 25 open alerts were attributed to Semgrep OSS, marked `Error`, and matched the run's 25 findings. The 67 closed alerts are the repository's current closed-alert count; that count alone does not establish that the associated code was corrected. Individual alert histories and code changes would need to be reviewed before claiming remediation.

![GitHub Code Scanning alert list for main](evidence/13-option-a-code-scanning.png)

The 25 open alerts were distributed across eight rules:

| Rule ID | Count | Observed context |
|---|---:|---|
| `yaml.github-actions.security.run-shell-injection.run-shell-injection` | 7 | GitHub Actions workflow `run` commands |
| `javascript.sequelize.security.audit.sequelize-injection-express.express-sequelize-injection` | 6 | Application routes and challenge codefix files |
| `generic.secrets.security.detected-aws-access-key-id-value.detected-aws-access-key-id-value` | 5 | Documentation and secret-scanning evidence |
| `generic.secrets.security.detected-jwt-token.detected-jwt-token` | 3 | Frontend test files |
| `javascript.lang.security.audit.code-string-concat.code-string-concat` | 1 | User profile route |
| `javascript.express.security.audit.remote-property-injection.remote-property-injection` | 1 | Current-user route |
| `generic.secrets.security.detected-generic-secret.detected-generic-secret` | 1 | Static user data |
| `yaml.github-actions.security.gha-curl-pipe-shell.gha-curl-pipe-shell` | 1 | GitHub Actions workflow |
| **Total** | **25** | **8 rules** |

These are static-analysis findings, not individually confirmed exploitable vulnerabilities or proof that detected strings are active credentials. The alert list labels some results as `Test` or `Documentation`; those contexts, along with Juice Shop's intentionally vulnerable training code and challenge fixtures, require triage rather than automatic remediation.

### Other job outcomes in run #25

| Job | Result | Duration | Relevant evidence |
|---|---|---:|---|
| `build` | Success | 2m 27s | The image was built and uploaded. |
| `sast-scan` | Failed by design | 35s | Semgrep returned exit code 1 for 25 blocking ERROR findings; SARIF still uploaded. |
| `sca-scan` | Failed during Dependency-Check archive analysis | 36s | The log reported ZIP path-traversal entries and an encrypted ZIP entry. The HTML report was generated and the `sca-report` artifact uploaded. |
| `secret-scan` | Success | 10s | Gitleaks passed. |
| `container-scan` | Failed at the Trivy security gate | 21s | Trivy reported 9 CRITICAL Node.js dependency vulnerabilities and 1 CRITICAL AWS access-key-ID pattern in a repository evidence log. |

The SCA failure is distinct from the intentional SAST and Trivy gate failures. Dependency-Check logged archive-analysis errors, including entries that would extract outside the target directory and an encrypted ZIP entry it could not process. Its report artifact was nevertheless uploaded. The job also warned that `node_modules` was absent at the repository root and in `frontend/`; this limits installed-package analysis. These scanner/input-analysis errors should not be described as security-gate findings.

### Security-gate trade-offs and limitations

Enforcing the gate can prevent a change with ERROR findings from passing the workflow, make high-severity alerts visible in CI, and preserve SARIF results for investigation even when the scan fails. It also makes CI status meaningful as a release control only when findings are actively triaged and the rule set is understood.

The gate has trade-offs:

- `--severity ERROR` excludes rules and findings assigned lower severities. A green SAST job therefore does not prove that the code has no security issues.
- Semgrep severity is a rule classification, not a determination that each finding is exploitable. False positives and intentional training examples can block builds and require review.
- Findings in tests, documentation, challenge codefixes and workflow files can create noise or identify intentionally retained examples; they still need a context-aware decision.
- In this run, Semgrep scanned tracked files and reported 4 files skipped for exceeding 1 MB and 163 files matching `.semgrepignore` patterns. The scan did not cover those skipped files.
- Removing `|| true` exposes both policy failures and operational Semgrep failures as a non-zero job result. Logs must be checked to distinguish them; run #25 explicitly completed the scan and failed because of findings.
- The Phase 1 run #13 configuration could have hidden operational Semgrep errors because it used `|| true`; however, no operational Semgrep error was observed in that execution. Informational mode should rely on the scanner's normal finding behavior rather than using `|| true` as an unconditional success fallback.
