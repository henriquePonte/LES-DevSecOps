# Phase 1: Container Security (Trivy Security Gate)

## Scope and workflow run

This report covers Exercise 3, Section 1.3. It answers Report questions 1 and 6, and the container part of question 4. We changed the Trivy step of the `container-scan` job in commit `401e71b0c` (*feat: Implement security gates*) and opened PR #9 from `feature/security-gates-container`. The PR triggered [GitHub Actions run 51340498308](https://github.com/henriquePonte/LES-DevSecOps/actions/runs/51340498308) (CI Pipeline #18) on 23 December 2026. It is the first run that contains all three Phase 1 changes (Sections 1.1–1.3).

| Job | Started (UTC) | Duration | Result |
|---|---|---:|---|
| `build` | 13:11:14 | 2 m 34 s | Success |
| `sast-scan` | 13:11:15 | 1 m 07 s | Success |
| `sca-scan` | 13:11:14 | 32 s | Failure |
| `container-scan` | 13:13:55 | 17 s | Failure |

![Run 51340498308: job results and the failed gate step](evidence/01-run-summary.png)

## Configuration

```yaml
      - name: Scan image with Trivy (security gate)
        uses: aquasecurity/trivy-action@v0.36.0
        with:
          input: /tmp/juice-shop-image.tar
          format: table
          severity: CRITICAL
          ignore-unfixed: true
          exit-code: '1'
```

In Exercise 2 the step reported CRITICAL and HIGH findings with `exit-code: '0'`, so it never failed. Now only CRITICAL findings count, vulnerabilities without a fixed version are dropped, and any finding left after these two filters makes Trivy exit with code 1. A non-zero exit code fails the step, and with it the job.

We did not change `build`. It already writes the image to `/tmp/juice-shop-image.tar` (`outputs: type=docker,dest=/tmp/juice-shop-image.tar`) and uploads it as the `juice-shop-image` artifact (ID 17665432764, 127,190,954 bytes). `container-scan` downloaded the artifact with the same ID and size. `download-artifact` checked its SHA-256 digest (`61955c37…adf0e395`) before Trivy read the file.

**Action version.** The brief pins `aquasecurity/trivy-action@0.28.0`, but that tag no longer exists. The GitHub API returns 404 for it ([05-trivy-action-tags.log](evidence/05-trivy-action-tags.log)), so a workflow that used it would fail before the scan started. After the March 2026 compromise of the action's tags ([GHSA-69fq-xp46-6x23](https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23), described in Exercise 2), Aqua removed the unprefixed tags. We kept `v0.36.0`, the version already used in Exercise 2. It is an immutable release published on 22 April 2026, after the incident. It still resolves to commit `ed142fd0673e97e23eac54620cfb913e5ce36c25` and installs Trivy 0.70.0.

![Artifact download and the inputs of the gate step](evidence/02-gate-step.png)

## 1. Trivy findings and the gate result

**The gate blocked the pipeline.** The step *Scan image with Trivy (security gate)* ended at 13:14:10 UTC with `Process completed with exit code 1`, and `container-scan` failed. Two kinds of finding passed the filters:

- 9 CRITICAL vulnerabilities, all in npm packages, all with status `fixed`.
- 1 CRITICAL secret, an AWS access key ID.

The Debian 13.8 base image (14 OS packages) had no finding that passed the filters.

| Package | Installed | Vulnerability | Fixed in | Problem | Comes from |
|---|---|---|---|---|---|
| `crypto-js` | 3.3.0 | CVE-2023-46233 | 4.2.0 | PBKDF2 1,000 times weaker than specified | `pdfkit` |
| `crypto-js` | 3.3.0 | CVE-2026-71851 | 4.0.0 | Insufficient entropy when generating secrets | `pdfkit` |
| `handlebars` | 4.7.9 | CVE-2026-106445 | 4.7.10 | JavaScript injection (own-property check bypass) | `hbs` |
| `handlebars` | 4.7.9 | CVE-2026-106446 | 4.7.10 | JavaScript injection (AST type confusion) | `hbs` |
| `jsonwebtoken` | 0.4.0 | CVE-2015-9235 | 4.2.2 | Token verification bypass | direct dependency, pinned |
| `jsonwebtoken` | 0.1.0 | CVE-2015-9235 | 4.2.2 | Token verification bypass | `express-jwt` 0.1.3, pinned |
| `lodash` | 2.4.2 | CVE-2019-10744 | 4.17.12 | Prototype pollution in `defaultsDeep` | `sanitize-html` 1.4.2, pinned |
| `proxy-addr` | 2.0.7 | CVE-2026-90711 | 2.0.8 | IP spoofing via IPv4-mapped IPv6 addresses | `express` |
| `tar` | 6.2.1 | CVE-2026-59873 | 7.5.19 | Denial of service via a crafted gzip bomb | `sqlite3` |

The "Comes from" column is taken from `package-lock.json` and the paths in the Trivy summary. The pins are in `package.json` (lines 109, 122 and 135).

![Trivy gate output: 9 CRITICAL vulnerabilities, 1 CRITICAL secret, exit code 1](evidence/03-trivy-gate-results.png)

The result is what the configuration asks for. Trivy first applies the severity filter and drops findings without a fix. It then returns the `exit-code` value because something is left. The vulnerabilities and the secret count in the same way, so either of them alone would have blocked the build.

**Assessment.** Some of these findings are deliberate. Juice Shop pins `jsonwebtoken` 0.4.0 and `express-jwt` 0.1.3, which bring CVE-2015-9235. Two challenges in the *Vulnerable Components* category depend on these versions. *Forged Signed JWT* uses the RS/HS algorithm confusion that CVE-2015-9235 describes (`routes/verify.ts:91`). *Unsigned JWT* uses `alg: none` (`routes/verify.ts:88`). In a real project these would be the first upgrades. The other packages (`crypto-js`, `handlebars`, `proxy-addr` and `tar`) are transitive dependencies with published fixes. Fixing them means upgrading the parent package or overriding the version. For example, `hbs` pins `handlebars` to exactly 4.7.9.

The secret is in `docs/assignment-1/evidence/secret-scanning/03-fake-secret-blocked.log`, line 2. It is the fake key we used to test Gitleaks in Exercise 1, and Trivy masks its value in the log. It reaches the image because the `Dockerfile` copies the whole repository and `.dockerignore` does not exclude `docs/`, as we noted in Exercise 2. The key is not a live credential, but the detection is correct, because the image ships a file it should not contain. The right fix is to add `docs/` to `.dockerignore`, not to create an exception. Until that is done, this finding keeps the gate red even if every vulnerability is fixed.

The gate is narrow by design. HIGH findings never block: our local scan (Section 6) counts 52 HIGH vulnerabilities with a fix in this image, and none of them stopped the build.

## 6. What `ignore-unfixed: true` changes

With `ignore-unfixed: true`, Trivy reports only vulnerabilities whose status is `fixed`, which means a fixed version exists. Findings with any other status (for example `affected` or `fix_deferred`) are dropped before the exit code is decided. The option has no effect on secrets.

We measured the effect locally with the same Trivy version (0.70.0, official container image) on the image artifact of run 51340498308. Every local scan used the same vulnerability database (updated 23 December 2026, 07:13:21 UTC). With the pipeline's options, the local run reproduced the CI result exactly: 9 vulnerabilities, 1 secret, exit code 1. Without `--ignore-unfixed`, one more CRITICAL vulnerability appeared: `marsdb` 0.6.11, GHSA-5mrr-rgp6-x4gr (command injection), status `affected`, no fixed version. The exit code was 1 in both runs, so in this run the option did not change whether the gate failed. The AWS key was reported in both runs.

![Local check: the same scan with and without --ignore-unfixed](evidence/04-ignore-unfixed-local.png)

The option keeps the gate actionable, because developers can only be blocked by problems they can fix by upgrading. It introduces the following security limitations:

1. **A known CRITICAL vulnerability disappears from the output.** The pipeline log never mentions `marsdb`. According to the GitHub advisory, all versions are affected (`>= 0.0.0`), and the advisory recommends switching to another package. The vulnerability is reachable in Juice Shop. `routes/showProductReviews.ts:36` and `routes/trackOrder.ts:18` build `$where` queries from request parameters, which is the code path the advisory describes. The *NoSQL DoS* and *NoSQL Exfiltration* challenges are solved through these two routes. "No fix available" does not mean "no risk": the remaining options are to replace the package or to add compensating controls, and the gate prompts nobody to choose. Unlike a `.trivyignore` entry (Phase 2, Option B), this silent exception has no reason, owner or review date.
2. **Most of the OS layer is out of scope.** Across all severities the image has 161 vulnerabilities, and 45 of them have no fix. These 45 include all 42 Debian findings, among them a HIGH buffer overflow in `libc6` (CVE-2026-146838). None of the Debian findings is CRITICAL today. If one were, the gate would ignore it until Debian released a fix.
3. **The gate cannot see the period before a fix exists.** A vulnerability starts to count only when a fixed version is published. Between disclosure and fix, which is often when exploitation is most likely, the build stays green. When the fix appears, the next run fails without any change to our code.

These limits are acceptable for a blocking gate only if unfixed findings remain visible somewhere else. For example, a second, non-blocking Trivy scan without `ignore-unfixed` could feed a report or the Security tab, and any accepted risk could be recorded as a documented exception.

## 4. Workflow outcome (container part)

Run 51340498308 ended in **Failure**, for two unrelated reasons:

- **`container-scan` failed because of the security policy.** This is the intended effect of the gate (Section 1). The job started at 13:13:55, seven seconds after `build` finished, because of `needs: build`.
- **`sca-scan` failed because of a scanner error.** Dependency-Check rejected the test archives `arbitraryFileWrite.zip`, `passwordProtected.zip` and `videoExploit.zip` (path traversal entries and an encrypted entry). These are the same errors documented in [sast-sca.md](../sast-sca/sast-sca.md). The job has no gate configured, and the `sca-report` artifact was still uploaded.
- **`build` and `sast-scan` succeeded.** Semgrep ran 406 rules on 1,263 files, reported 88 findings and uploaded the SARIF file. It did not block, because of `|| true`.

A red pipeline therefore mixes a policy decision (`container-scan`) with a tool failure (`sca-scan`). The run status alone does not distinguish them, so the job logs have to be read to know which failure needs a fix to the code and which needs a fix to the scanner.

## Evidence files

- [`01-run-summary.log`](evidence/01-run-summary.log): job and step results from `gh run view`.
- [`02-gate-step.log`](evidence/02-gate-step.log): artifact download and the inputs of the gate step.
- [`03-trivy-gate-results.log`](evidence/03-trivy-gate-results.log): the findings that blocked the build and the exit code.
- [`04-ignore-unfixed-local.log`](evidence/04-ignore-unfixed-local.log): local check, not part of the pipeline, with and without `--ignore-unfixed` (Trivy 0.70.0, `aquasec/trivy@sha256:be1190afcb28…`).
- [`05-trivy-action-tags.log`](evidence/05-trivy-action-tags.log): the GitHub API check of the `trivy-action` tags.
- [`run-51340498308-container-scan.log`](evidence/run-51340498308-container-scan.log): complete log of the `container-scan` job.

Images 01 to 04 were made from these text files, because GitHub shows workflow logs only to signed-in users.
