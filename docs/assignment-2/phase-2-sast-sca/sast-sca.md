# Phase 2 — SAST and SCA

## 1. Overview

This phase extends the CI pipeline introduced in Phase 1 by integrating two security scanning jobs: Static Application Security Testing (SAST), using Semgrep, and Software Composition Analysis (SCA), using OWASP Dependency-Check.

Both jobs were added to `.github/workflows/ci.yml` and execute independently of the Docker build. The workflow retains read-only repository permissions and supports push, pull request, and manual execution events.

**Workflow execution:** https://github.com/henriquePonte/LES-DevSecOps/actions/runs/48968788242

**Execution details:**
- Date: 12 December 2026
- Branch: `main`
- Commit: `a0aec311cf48200b6e194e02ccc7d9bdb657a1ca`
- Trigger: Push
- Overall conclusion: Failure

The Docker build and SAST jobs completed successfully. The SCA job failed because of errors encountered while analyzing ZIP archives.

![Pipeline execution results](evidence/01-pipeline-results.png)

## 2. Static Application Security Testing — Semgrep

SAST examines source code and configuration files without executing the application. It can identify suspicious coding patterns, insecure configurations, and potential vulnerabilities before deployment.

The `sast-scan` job checks out the repository, installs Semgrep using pip, and executes:

```bash
semgrep scan --config auto
```

The `--config auto` option automatically selects relevant community rules based on the languages and technologies detected in the repository.

### 2.1 Results

Semgrep version 1.189.0 was installed during the workflow execution.

| Metric | Result |
|---|---:|
| Files scanned | 1,248 |
| Available code rules reported | 1,074 |
| Rules executed | 406 |
| Findings | 83 |
| Findings marked as blocking | 83 |
| Parsed lines | Approximately 99.9% |

The scan also reported 163 files excluded by ignore patterns and two files skipped because of their size.

The findings included possible SQL injection, hardcoded credentials, insecure GitHub Actions references, shell injection risks, and infrastructure configuration weaknesses.

![Semgrep scan summary](evidence/02-sast-results.png)

### 2.2 Interpretation and limitations

A Semgrep finding indicates a possible security problem requiring review. It does not necessarily confirm that an exploitable vulnerability exists.

For example, the scan identified fake credentials stored in evidence files from Exercise 1. Such findings demonstrate that the scanner detects secret-like patterns, but their context must be considered.

Static analysis can also produce false positives and false negatives. It cannot fully determine runtime behavior, application-specific business logic, or the exploitability of every reported issue.

Although Semgrep classified all 83 findings as blocking, the GitHub Actions job completed successfully. The command used in this exercise reports findings without enforcing a failing exit status solely because findings are present. Security gates are outside the scope of this phase.

## 3. Software Composition Analysis — OWASP Dependency-Check

SCA examines third-party dependencies to identify components potentially affected by publicly known vulnerabilities, including CVEs.

The `sca-scan` job uses the following GitHub Action:

```yaml
- name: Run OWASP Dependency-Check
  uses: dependency-check/Dependency-Check_Action@main
  with:
    project: "juice-shop"
    path: "."
    format: "HTML"
    out: "reports"
    args: "--disableYarnAudit"
```

The action scans the repository and configures HTML report generation under `reports/`.

### 3.1 Results

The SCA job failed while processing several ZIP archives within the Juice Shop repository.

The logs identified the following problematic files:

| Archive | Reported problem |
|---|---|
| `arbitraryFileWrite.zip` | Path Traversal during archive analysis |
| `videoExploit.zip` | Path Traversal during archive analysis |
| `passwordProtected.zip` | Unsupported encrypted ZIP entry |

The analysis also reported that the `node_modules` directories were absent while examining the root and frontend `package-lock.json` files. This limits the completeness of some dependency analysis.

Dependency-Check reached its analysis-completion stage and reported writing an HTML report, but the job ultimately failed due to the archive-processing errors. The workflow did not upload the HTML report as a downloadable artifact.

![Dependency-Check errors](evidence/03-sca-errors.png)

## 4. Path Traversal Investigation

The relevant error was:

```text
Archive contains a file (../../ftp/legal.md) that would be extracted outside of the target directory.
```

The archive responsible is:

```text
test/files/arbitraryFileWrite.zip
```

To investigate the problem without extracting the archive, its contents were listed locally:

```powershell
tar -tf test/files/arbitraryFileWrite.zip
```

The command returned:

```text
../../ftp/legal.md
```

The `../` path components indicate an attempt to navigate outside the intended extraction directory. If an archive extraction mechanism fails to validate entry paths, a malicious archive may write or overwrite files outside its authorized destination.

This is a form of Path Traversal, commonly called **Zip Slip** when it occurs during archive extraction, and is associated with CWE-22.

Dependency-Check recognized the unsafe archive entry and refused to extract it. The error concerns the security of archive processing rather than proving that a third-party dependency contains a known CVE.

The failure of `sca-scan` did not prevent the independent `build` and `sast-scan` jobs from completing.

![ZIP archive inspection](evidence/04-path-traversal.png)

## 5. GitHub Actions References and Supply Chain Security

GitHub Actions uses `uses:` to reference reusable actions hosted in repositories. For example, `actions/checkout@v4` retrieves the checkout action using a version tag, whereas `dependency-check/Dependency-Check_Action@main` references the current state of the action's `main` branch.

Using `@main` introduces a supply chain risk because the referenced branch can change between workflow executions. A compromised or malicious update could execute code in the CI runner without any corresponding modification to the consuming workflow.

Version tags provide greater versioning clarity but may also be mutable. Pinning an action to a full commit SHA offers stronger protection because it identifies a specific revision.

Semgrep explicitly identified these mutable references within `.github/workflows/ci.yml` and recommended using full commit SHAs.

The exercise's specified references were retained to reproduce the requested configuration.

![Mutable GitHub Actions references detected by Semgrep](evidence/05-sast-mutable-actions.png)

## 6. Pipeline Execution and Conclusions

| Job | Tool | Result |
|---|---|---|
| `build` | Docker Buildx | Success |
| `sast-scan` | Semgrep | Success |
| `sca-scan` | OWASP Dependency-Check | Failure |

The jobs execute independently because no `needs:` dependency was defined between them. Consequently, a failure in SCA does not automatically stop the other jobs.

The SAST scan produced 83 findings across 1,248 files. These findings require contextual assessment rather than being treated as 83 confirmed exploitable vulnerabilities.

The SCA execution demonstrated both dependency-scanning limitations and a concrete archive Path Traversal detection. The suspicious ZIP entry was independently verified without extracting the archive.

Overall, this phase successfully integrated SAST and SCA into the CI workflow, reproduced and investigated the expected archive-analysis failure, and highlighted the importance of securing third-party GitHub Actions references. The implementation and findings provide a basis for future security-gate enforcement.