# Phase 2: Security Gate Policy and Traceability Matrix

## Scope

This document covers Exercise 3, Section 2.3, and items 3 and 4 of the Phase 2 Report: the security gate policy table and the traceability matrix. It also describes the updated threat model. Items 1 and 2 are in [secret-scan.md](../secret-scan/secret-scan.md) and [sast-sca.md](../sast-sca/sast-sca.md).

The policy describes the workflow as it is on `main` (`.github/workflows/ci.yml`, commit `deb4729fb`). We did not change the workflow for this section. The reference execution is [run 51361691234](https://github.com/henriquePonte/LES-DevSecOps/actions/runs/51361691234) (CI Pipeline #27, 23 December 2026), the latest run on `main` and one that includes all Phase 1 and Phase 2 changes.

| Job | Result | Reason |
|---|---|---|
| `build` | Success | Image built and uploaded |
| `sast-scan` | Failure | Policy: 25 Semgrep findings of severity ERROR |
| `container-scan` | Failure | Policy: 9 CRITICAL vulnerabilities with a fix and 1 CRITICAL secret (our fake AWS key) |
| `sca-scan` | Failure | Scanner error: Dependency-Check could not process three test archives. Not a policy decision |
| `secret-scan` | Success | No new secret. The push was a merge commit, so Gitleaks had 0 commits to scan |

Source: [01-final-run.log](evidence/01-final-run.log).

![Run 51361691234: job results of the latest run on main](evidence/01-final-run.png)

## Security gate policy

"Blocks the build" means that the job ends with a non-zero exit code, so the workflow run fails.

| Security control | What blocks the build? | What only informs? | Who reviews exceptions? |
|---|---|---|---|
| **SAST** (Semgrep, `sast-scan`) | Any finding of severity ERROR | Nothing. WARNING and INFO findings are filtered out and not reported | A group member who did not write the change (security reviewer role) |
| **SCA** (Dependency-Check, `sca-scan`) | No vulnerability blocks. The job fails today only because of an archive-analysis error | All vulnerable dependencies, of any severity, in the `sca-report` artifact | The member who maintains the dependency, together with the security reviewer |
| **Container scanning** (Trivy, `container-scan`) | CRITICAL vulnerabilities with a fixed version, and CRITICAL secrets inside the image | Nothing. HIGH and lower, and vulnerabilities without a fix, are filtered out of the output | The member who maintains the `Dockerfile` and pipeline, together with the security reviewer |
| **Secret scanning** (Gitleaks, `secret-scan`) | Any secret detected in the commits of the pull request or push, unless it is listed in `.gitleaksignore` | Documented exceptions in `.gitleaksignore`, which appear in the log as skipped. The history is reviewed by hand through `workflow_dispatch` | The security reviewer, before the entry is added to `.gitleaksignore` |

### Changes from the starting table, and why

- **SAST: lower severities do not inform.** The starting table says that lower-severity findings inform. In our pipeline they do not, because `--severity ERROR` removes them before the SARIF file is written. When run #25 introduced the option, GitHub closed 65 alerts at the same moment (62 warnings and 3 notes), although the commit changed only `ci.yml` ([02-code-scanning-alerts.log](evidence/02-code-scanning-alerts.log)). These alerts were hidden, not fixed. We chose ERROR as the threshold because 90 findings of all severities, many of them intentional in Juice Shop, would make the gate too noisy. The cost is lost visibility.
- **SCA: informational only.** Dependency-Check reported 44 vulnerable dependencies and 135 vulnerabilities. Some are pinned on purpose for the challenges, and the report also includes development tools such as `vite`, so blocking on them would keep the build permanently red. The Trivy gate already blocks CRITICAL npm vulnerabilities with a fix in the image we build. The SCA report stays useful because it shows what Trivy hides, for example `marsdb` 0.6.11 (CRITICAL, no fix available).
- **Container: only findings we can act on.** A CRITICAL vulnerability with a fix can be solved by upgrading. Trivy also scans for secrets, so a secret in the image blocks the build too, which the starting table does not mention.
- **Secrets: detection blocks, not confirmation.** Gitleaks cannot tell a real secret from a fake one. A new detection therefore blocks first, and a person decides afterwards. This is the safer order, because a leaked secret must be revoked quickly.
- **Reviewers.** We are three students and have no separate security team. We replaced the teams with roles and one rule: nobody approves an exception for their own change.

### Exceptions

Every exception needs a reason, an owner and a review date, and is added through a pull request. The four existing entries in `.gitleaksignore` have a reason, an owner and the date they were added (6 December 2026), but still need a review date. There are no exceptions for the other controls: we chose Option A, so there is no `.trivyignore`.

Exceptions apply to one tool only. The fake AWS key is accepted in `.gitleaksignore`, but Semgrep and Trivy still report it and block the build.

### Limitation: a failed gate does not stop a merge

The `main` branch has no protection rules, so GitHub does not require the jobs to pass. PRs #9, #10 and #11 were merged with failed jobs and without an approving review ([03-merge-control.log](evidence/03-merge-control.log)). The gates fail the workflow, but following the policy still depends on the team. To enforce it, `main` would need required status checks and one required approval. That is only practical after the known findings are fixed or documented as exceptions, because the gates are red today and would block every pull request.

## Traceability matrix

Threats 1 to 9 come from the [Exercise 1 threat model](../../assignment-1/threat-modeling.md) and keep their numbers. Threat 10 was added in this exercise (see [Updated threat model](#updated-threat-model)).

We used these criteria:

- **Covered:** a gate detects the cause described in the threat and blocks the build.
- **Partly covered:** a control detects only some of the causes, or reports them without blocking.
- **Not covered:** no control detects the causes described in the threat.

Coverage measures detection in the pipeline. It does not mean that the vulnerability was fixed: all ten threats are still open in Juice Shop.

| # | Identified threat | Security control | Pipeline evidence | Coverage | Justification |
|---|---|---|---|---|---|
| 1 | Account impersonation (credential stuffing / brute force) | None | Run 51361691234: no finding for the described causes | **Not covered** | The causes are missing rate limiting on login and weak passwords. These are missing features, and no scanner reports them |
| 2 | Cross-site scripting (XSS) steals session token | SCA (informs) | [sca-report.html](../sast-sca/evidence/sca-report.html): `sanitize-html` 1.4.2, HIGH, including XSS advisories | **Partly covered** | The vulnerable library that cleans user feedback is reported but does not block. Semgrep did not flag the `bypassSecurityTrustHtml` calls behind the search XSS (`search-result.component.ts:113` and `:146`) |
| 3 | Interception or tampering of HTTP traffic (MITM) | None | Run 51361691234: no finding for the described causes | **Not covered** | TLS depends on how the application is deployed. The pipeline analyses code and the image, not a running deployment |
| 4 | SQL injection in login and product search | SAST gate (blocks) | Run 51361691234, `sast-scan`: `express-sequelize-injection` at `routes/login.ts:34` and `routes/search.ts:23` ([alerts](evidence/02-code-scanning-alerts.log)) | **Covered** | Semgrep detects both endpoints named in the threat, with severity ERROR, and fails the job |
| 5 | Privilege escalation to administrator | None for the described causes | Run 51361691234: no finding for the described causes | **Not covered** | The registration API accepts a `role` field, and the admin page is protected mainly in the client. These are logic errors that the scanners did not detect. The gates do block two other routes to admin access: SQL injection (#4) and the JWT verification bypass in `jsonwebtoken` (CVE-2015-9235) |
| 6 | Missing audit logging of security events | None | Run 51361691234: no finding for the described causes | **Not covered** | Scanners look for insecure code that exists. They do not report logging that is missing |
| 7 | Denial of service via resource exhaustion | Container gate (blocks) and SCA (informs) | Run 51361691234, `container-scan`: `tar` CVE-2026-59873. [sca-report.html](../sast-sca/evidence/sca-report.html): `body-parser` 1.20.6 and `multer` 2.4.0, HIGH | **Partly covered** | Known denial-of-service flaws in dependencies are detected. Missing request throttling, malicious uploads and container CPU and memory limits are not checked |
| 8 | Vulnerable or misconfigured container image | Container gate (blocks) and SCA (informs) | Run 51361691234, `container-scan`: 9 CRITICAL vulnerabilities and 1 secret ([log](evidence/01-final-run.log)) | **Partly covered** | Trivy blocks CRITICAL vulnerabilities with a fix in the image built from our `Dockerfile`. However, `docker-compose.yml` runs `bkimminich/juice-shop:latest`, which is not pinned and is never scanned. Container privileges are not checked either |
| 9 | Unauthorised access to customer data | None for the described causes | Run 51361691234: no finding for the described causes | **Not covered** | Access to other users' baskets (`routes/basket.ts:19`) is a logic error, and the unsalted MD5 password hash (`lib/insecurity.ts:41`) was not flagged by Semgrep. The closest finding, `remote-property-injection` at `routes/currentUser.ts:31`, concerns the fields returned to the logged-in user, not access to other users' data |
| 10 | Secrets committed to the repository (added in Exercise 3) | Secret scanning gate (blocks) and the Gitleaks pre-commit hook from Exercise 1 | [Run 51347450373](../secret-scan/secret-scan.md): 218 findings in the full history. Run 51361691234, `secret-scan`: passed | **Partly covered** | New secrets in a pull request or push block the build. Secrets already in the history are found only by a manual run. The JWT signing key is still hard-coded in `lib/insecurity.ts:21` |

**Result: 1 covered, 4 partly covered, 5 not covered.**

### Assessment

The pipeline works well for known patterns: injection in the code and published vulnerabilities in dependencies. It is weak for threats that depend on application logic or on the deployment. Of the three threats we ranked as most urgent in Exercise 1, only SQL injection (#4) is covered. Privilege escalation (#5) and unauthorised data access (#9) are not. They would need other controls, such as authorisation tests in CI, dynamic testing (DAST) and code review. A green pipeline would therefore not mean that the application is secure.

## Updated threat model

We updated the Threat Dragon model from Exercise 1 to record what the pipeline does for each threat. The original stays unchanged in the `assignment-1` folder. The new version is [JuiceShop_Threat_Model.json](evidence/JuiceShop_Threat_Model.json). It has two changes:

1. **Pipeline coverage.** The mitigation text of each threat now ends with its coverage from the matrix above.
2. **Threat 10, "Secrets committed to the repository".** The Exercise 1 model had no threat about leaked secrets, although we had already installed a secret-scanning control. Anyone who reads the JWT signing key in the repository can forge a token for any user. We classified the threat as Information disclosure (STRIDE), A04:2025 Cryptographic Failures (OWASP), severity High.

All threats keep the status Open, including SQL injection. A gate detects a problem, but the threat is mitigated only when the code is fixed.

We imported the file into Threat Dragon v2.6.2 to confirm that it opens correctly. The data flow diagram did not change.

![Updated model in Threat Dragon, with threat 10 on the Juice Shop Application](evidence/04-threat-dragon-model.png)

![Threat 10, added in Exercise 3](evidence/05-threat-10-secrets.png)

![Threat 4: covered by the SAST gate, but still open](evidence/06-threat-4-sql-injection.png)

## Evidence files

- [`01-final-run.log`](evidence/01-final-run.log): job results and the relevant scanner output of run 51361691234.
- [`02-code-scanning-alerts.log`](evidence/02-code-scanning-alerts.log): the 25 open alerts with their locations, and the 67 closed alerts by severity, closing time and rule.
- [`03-merge-control.log`](evidence/03-merge-control.log): branch protection status of `main`, and the pull requests merged with failed checks.
- [`JuiceShop_Threat_Model.json`](evidence/JuiceShop_Threat_Model.json): updated Threat Dragon model.
- `01-final-run.png`: the same run on GitHub. `04` to `06`: the updated model in Threat Dragon.
