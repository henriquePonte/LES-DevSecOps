# Tutorial 10 – DevSecOps Pipeline

**Software Engineering Laboratory (LES2026) · Exercise 3**

## Exercise 3 – Security Gates

### Objectives and learning outcomes

By completing this exercise, students will be able to:

- Implement and configure security gates in a CI/CD pipeline.
- Distinguish between informational security scans and enforcing security gates.
- Define policies that determine which security findings block a build and which are reported for further investigation.
- Understand how security gates contribute to the prevention of security threats throughout the software development lifecycle.
- Establish traceability between identified threats, security controls and pipeline evidence.
- Evaluate the effectiveness and limitations of automated security controls.

## Phase 1 – Capstone: Implementing Security Gates

The previous exercises introduced automated security scanning. In this phase, you will evolve the existing DevSecOps pipeline by turning passive security scans into policy-driven security gates.

Update the three existing scan jobs: SAST, SCA and container scanning.

### 1.1. SAST – Static Application Security Testing

Update the `sast-scan` job to run Semgrep and upload the results to the GitHub Security tab.

```yaml
sast-scan:
  runs-on: ubuntu-latest
  permissions:
    contents: read
    security-events: write
    actions: read
  steps:
    - uses: actions/checkout@v4

    - name: Run Semgrep SAST scan
      run: |
        pip install semgrep
        semgrep scan --config auto --sarif \
          --output semgrep.sarif || true

    - name: Upload SARIF to Security tab
      if: always()
      uses: github/codeql-action/upload-sarif@v3
      with:
        sarif_file: semgrep.sarif
```

For this initial configuration, Semgrep findings are reported but do not intentionally block the pipeline.

### 1.2. SCA – Software Composition Analysis

Configure OWASP Dependency-Check to identify known vulnerabilities in third-party dependencies.

Update the `sca-scan` job:

```yaml
sca-scan:
  runs-on: ubuntu-latest
  steps:
    - uses: actions/checkout@v4

    - name: Run OWASP Dependency-Check
      uses: dependency-check/Dependency-Check_Action@main
      with:
        project: "juice-shop"
        path: "."
        format: "HTML"
        out: "reports"
        args: "--disableYarnAudit"

    - name: Upload SCA report
      if: always()
      uses: actions/upload-artifact@v4
      with:
        name: sca-report
        path: reports/dependency-check-report.html
        if-no-files-found: warn
```

The SCA scan generates a report containing identified vulnerable dependencies. In this initial configuration, the report is informational rather than an explicitly configured security gate.

### 1.3. Container security – Trivy

In the existing `container-scan` job, replace the previous Trivy scanning step with the following enforcing security gate:

```yaml
- name: Scan image with Trivy (security gate)
  uses: aquasecurity/trivy-action@0.28.0
  with:
    input: /tmp/juice-shop-image.tar
    format: table
    severity: CRITICAL
    ignore-unfixed: true
    exit-code: '1'
```

This configuration makes the pipeline fail when Trivy identifies CRITICAL vulnerabilities with available fixes.

**Important:** Ensure that the container image archive is generated at `/tmp/juice-shop-image.tar` by the preceding build step.

### 1.4. Commit and execute

Commit your changes using the following commit message:

```text
feat: Implement security gates
```

Push the changes to GitHub and execute the workflow.

### Report – Phase 1

For each security scan, describe its output and provide your own assessment.

Address the following points:

1. **Container security:** Analyse the Trivy output. Which vulnerabilities were identified? Did the security gate block the pipeline? Explain the result.
2. **SAST:** Examine the alerts available under GitHub → Security → Code scanning. What types of issues were identified?
3. **SCA:** Analyse the `sca-report` artifact. Which dependencies contain known vulnerabilities? What is their potential impact?
4. What is the final outcome of the GitHub Actions workflow? Explain which jobs passed or failed and why.
5. Why does the Semgrep command end with `|| true`? What are the implications of using it?
6. What does `ignore-unfixed: true` change in the Trivy configuration? What security limitations does this introduce?

## Phase 2 – Tune the Gates and Close the Loop

In this phase, you will strengthen the existing security controls and introduce secret scanning into the CI/CD pipeline.

### 2.1. Secret scanning in CI (required)

In Exercise 1, you implemented a local secret-scanning control. However, local controls can potentially be bypassed using Git options such as `--no-verify`.

In this phase, introduce server-side secret scanning to ensure that secrets are also checked in the GitHub Actions workflow.

Add the following job:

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

The full Git history is retrieved to allow Gitleaks to inspect previous commits.

**Important:** OWASP Juice Shop deliberately contains fake secrets and credentials. Therefore, findings are expected. Examine the results and distinguish between intentional test data and the types of secrets that would represent genuine risks in a real project.

### 2.2. Tune one additional security gate (choose ONE option)

Select one of the following alternatives.

#### Option A – Make SAST an enforcing security gate

Modify the Semgrep command to:

```bash
semgrep scan --config auto --severity ERROR \
  --error --sarif --output semgrep.sarif
```

Remove `|| true`.

This configuration makes Semgrep return a non-zero exit status when findings matching the configured ERROR severity are detected.

Execute the workflow again and compare the results with Phase 1.

Discuss:

- Which findings now cause the pipeline to fail?
- Does the pipeline still upload the SARIF report?
- What are the advantages and disadvantages of blocking the build based on SAST findings?

#### Option B – Introduce a documented security exception

Create a `.trivyignore` file in the repository root.

Add one CVE identifier corresponding to a vulnerability identified in your previous Trivy report, together with a comment documenting:

- The reason for the exception.
- The person or team responsible for accepting the risk.
- The date on which the exception must be reviewed.

Example:

```text
# Accepted exception
# Reason: No suitable upgrade currently available.
# Owner: Development Team
# Review date: 2027-01-15
CVE-YYYY-NNNNN
```

Reference the exception file in the Trivy step by adding:

```yaml
args: "--ignorefile .trivyignore"
```

Execute the workflow again and analyse the effect of the exception. Is the documented vulnerability still reported?

### 2.3. Define the security gate policy

Create a security gate policy table covering the four security controls:

| Security control | What blocks the build? | What only informs? | Who reviews exceptions? |
| --- | --- | --- | --- |
| **SAST** | Defined severity threshold | Lower-severity findings | Security team |
| **SCA** | Policy-defined vulnerable dependencies | Other dependency findings | Security team / development team |
| **Container scanning** | CRITICAL vulnerabilities with available fixes | Other vulnerabilities | Security team / DevOps team |
| **Secret scanning** | Confirmed secret exposure | Documented false positives | Security team |

The table above is a starting point. Adapt it to reflect your actual implementation and justify your decisions.

### Report – Phase 2

Include:

1. Evidence of the Gitleaks execution and its findings.
2. Evidence of the selected gate-tuning option (A or B).
3. An updated security gate policy table.
4. A traceability matrix connecting your Exercise 1 threats to the implemented security controls.

Your traceability matrix must include:

| Identified threat (Exercise 1) | Security control | Pipeline evidence | Coverage |
| --- | --- | --- | --- |
| **Threat description** | Implemented control | Workflow run / report | Covered / Partly covered / Not covered |

Provide a short justification for each coverage classification.

## Report format

One **PDF** per assignment. It must answer every question marked **Report**. Quality counts, not quantity: a concise, evidenced answer beats a long one, and page count will not influence your grade.
