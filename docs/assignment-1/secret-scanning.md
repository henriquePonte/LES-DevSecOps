# Phase 3 – Pre-commit Secret Scanning with Gitleaks

A client-side control was added to stop secrets (API keys, passwords, tokens) from reaching the repository. Every commit is checked on the developer's machine before it is created. This is the *shift left* principle: the earlier a leaked secret is caught, the cheaper it is to fix. Once a key has been pushed, it has to be treated as compromised and rotated. The control uses the pre-commit framework with the official Gitleaks hook. It addresses the worked-example threat from the lecture, *T1 · Secret committed to the repository* (STRIDE: information disclosure).

All commands were run on the branch `feature/secret-scanning`. Each test links to the raw terminal log. The figures are renderings of those captured logs.

## Installing pre-commit

| Tool | Version | Installed with |
| --- | --- | --- |
| pre-commit | 4.7.0 | `brew install pre-commit` |
| Gitleaks (used by the hook) | v8.28.0 | Built automatically by pre-commit from the pinned `rev` |

The machine runs macOS, so Homebrew was used instead of `apt`. The exercise's alternative, `pip install pre-commit`, is refused on Homebrew's Python. Its interpreter is marked as externally managed (PEP 668): the `EXTERNALLY-MANAGED` file in its standard library tells pip to "try brew install xyz" instead.

A Gitleaks binary (8.30.1) was already installed with Homebrew, but the hook does not use it. pre-commit cloned the Gitleaks repository at the pinned tag and compiled its own copy in an isolated environment under `~/.cache/pre-commit`. That checkout is at commit `4fb43823ef3d`, which is exactly the commit that the tag `v8.28.0` points to on GitHub (checked with `git ls-remote`).

## Configuration

`.pre-commit-config.yaml` in the repository root uses the official hook, exactly as given in the exercise:

```yaml
repos:
  - repo: https://github.com/gitleaks/gitleaks
    rev: v8.28.0
    hooks:
      - id: gitleaks
```

| Key | Meaning |
| --- | --- |
| `repos` | Top-level list of the repositories that provide hooks. Each entry is one source of hooks. More can be added later (linters, formatters). |
| `repo` | Git URL of the repository that hosts the hook. pre-commit clones it and reads its `.pre-commit-hooks.yaml`, where the hooks are defined. Here it is the official Gitleaks repository. |
| `rev` | The Git tag (or commit) of that repository to use: `v8.28.0`. It fixes both the hook definition and the Gitleaks code that is built. |
| `hooks` | List of the hooks from that repository that are enabled. A repository can offer several hooks; only the ones listed here run. |
| `id` | Name of the hook inside `.pre-commit-hooks.yaml`. `gitleaks` is the variant that builds Gitleaks from source with Go (`language: golang`). The repository also offers `gitleaks-docker` and `gitleaks-system`. |

In v8.28.0, the `gitleaks` hook is defined as:

```yaml
- id: gitleaks
  name: Detect hardcoded secrets
  entry: gitleaks git --pre-commit --redact --staged --verbose
  language: golang
  pass_filenames: false
```

| Option | Effect |
| --- | --- |
| `git --pre-commit --staged` | Scans only the changes staged for the commit being made, not the whole repository or its history. |
| `--redact` | Replaces the secret with `REDACTED` in the output, so the hook does not copy the secret into terminal or CI logs. |
| `--verbose` | Prints every finding (rule, file, line, fingerprint). |
| `pass_filenames: false` | Gitleaks reads the staged diff itself instead of receiving a list of files from pre-commit. |

### Why `rev` is pinned

- **Reproducible results.** Everyone on the team, and later the CI pipeline, runs the same Gitleaks version with the same default rules, so a commit gets the same verdict on every machine. This machine shows it: Gitleaks 8.30.1 is installed locally, but the hook still runs v8.28.0, because the version comes from the configuration and not from what is installed. Without a pin, an upstream rule change would silently change what gets blocked.
- **Supply chain.** The hook is third-party code that runs on the developer's machine, with the developer's permissions, on every commit. With a pin, a new release, including a compromised one, is never pulled in automatically (OWASP A03 Software Supply Chain Failures; threat #8 in our threat model). Upgrades are deliberate: `pre-commit autoupdate` produces a diff that can be reviewed.
- **Caching.** pre-commit builds the environment once per `repo` and `rev` and then reuses it ("Once installed this environment will be reused"). This only works if `rev` names a fixed version.

A tag can still be moved by the repository owner. Pinning the commit SHA is stronger: `pre-commit autoupdate --freeze` writes `rev: 4fb43823ef3d152d239e92d7d5cb04783b548062  # frozen: v8.28.0`. The tag was kept here to follow the exercise.

## Installing the hook

```
$ pre-commit install
pre-commit installed at .git/hooks/pre-commit
```

`pre-commit install` writes a small script to `.git/hooks/pre-commit`. Git runs it before every `git commit`, and the script runs the hooks listed in `.pre-commit-config.yaml`. If any hook fails, the commit is aborted. The `.git/hooks` folder is not versioned, so this step has to be repeated in every clone (see [Bypasses](#discussion-bypasses-and-server-side-control)).

## Testing the hook

| # | Staged content | Command | Hook result | Rule | Evidence |
| --- | --- | --- | --- | --- | --- |
| 1 | `.pre-commit-config.yaml` | `git commit` | Passed, commit `0521cf2f3` created | – | [`02-commit-config.log`](evidence/secret-scanning/02-commit-config.log) |
| 2 | `test-secret.txt` with the fake AWS key from the exercise | `git commit` | **Failed, commit blocked** | `aws-access-token` | [`03-fake-secret-blocked.log`](evidence/secret-scanning/03-fake-secret-blocked.log) |
| 3 | `test-secret.txt` with the AWS documentation key `AKIAIOSFODNN7EXAMPLE` | `pre-commit run gitleaks` | Passed (not detected) | `aws-access-token` allowlist | [`04-documentation-key-ignored.log`](evidence/secret-scanning/04-documentation-key-ignored.log) |

### Test 1 – Committing the configuration

The configuration was staged and committed with `git commit -m "feat: Testing gitleaks functionalities"`. On this first run, pre-commit cloned the Gitleaks repository and built the hook environment (the `[INFO]` lines). The staged file contains no secrets, so the hook **passed** and the commit was created.

![Test 1: the hook passes and the configuration is committed](evidence/secret-scanning/02-commit-config.png)

### Test 2 – Fake secret

`test-secret.txt` was created with a made-up credential in the AWS format given in the exercise, staged, and committed with `git commit -m "test: fake secret"`. The hook **failed** with exit code 1, so Git aborted the commit and `HEAD` stayed at `0521cf2f3`.

![Test 2: the hook blocks the commit containing the fake AWS key](evidence/secret-scanning/03-fake-secret-blocked.png)

| Field | Value | Meaning |
| --- | --- | --- |
| RuleID | `aws-access-token` | The rule that fired |
| Entropy | 3.98 | Above the rule's minimum entropy of 3, so the value is not treated as a placeholder |
| File / Line | `test-secret.txt`, line 1 | Where the secret is |
| Fingerprint | `test-secret.txt:aws-access-token:1` | Unique ID of the finding, used to ignore it if it is a false positive |
| Secret | `REDACTED` | Hidden because the hook runs with `--redact` |

In the default configuration, the `aws-access-token` rule matches an access key ID prefix (`AKIA`, `ASIA`, `ABIA`, `ACCA` or `A3T` plus one character) followed by exactly 16 characters from `A–Z` and `2–7`. It only reports the match if its Shannon entropy is at least 3. The fake key is `AKIA` followed by 16 upper-case letters, so it matches.

### Test 3 – Documentation keys are ignored

The exercise warns that Gitleaks may ignore well-known documentation keys. To record this behaviour, the file was changed to the example key from the AWS documentation, `AKIAIOSFODNN7EXAMPLE`, and the hook was run on the staged file with `pre-commit run gitleaks`. This runs the same hook without creating a commit, so the test could not leave a commit with a key behind. The hook **passed**.

![Test 3: the AWS documentation key is not reported](evidence/secret-scanning/04-documentation-key-ignored.png)

The key has the right format, but the `aws-access-token` rule has an allowlist with the regular expression `.+EXAMPLE$`, which discards any match that ends in `EXAMPLE`. This avoids false positives from documentation and tutorials, which very often contain this exact key. The value from the exercise does not end in `EXAMPLE`, so it was detected without any change.

### Clean-up

```
$ git rm --cached test-secret.txt
$ rm test-secret.txt
$ git log --all --oneline -- test-secret.txt
(no output)
```

The test file was removed from the index and deleted. `git log --all -- test-secret.txt` returns nothing, which confirms that the fake secret never entered the history of any branch. The configuration had already been committed in Test 1 (commit `0521cf2f3`) because the hook passed, so there was nothing left to commit ([`06-cleanup.log`](evidence/secret-scanning/06-cleanup.log)).

## Discussion: bypasses and server-side control

The hook is a client-side control: it runs on the developer's machine, and the developer has full control over it. The ways it can be bypassed or missed were tested in a throwaway clone of this branch, so that no commit containing the fake key was created on the real branch.

| # | Bypass or gap | What happens | Evidence |
| --- | --- | --- | --- |
| 1 | Fresh clone where `pre-commit install` was never run | `.git/hooks/pre-commit` does not exist, so nothing runs. The commit with the fake key is created (`3c52f3d7a`) even though `.pre-commit-config.yaml` is in the repository. | [`07-bypass-fresh-clone.log`](evidence/secret-scanning/07-bypass-fresh-clone.log) |
| 2 | `git commit --no-verify` | The normal commit is blocked, but the same commit with `--no-verify` is created (`4867bf62e`). Git skips the pre-commit hook completely. | [`08-bypass-no-verify.log`](evidence/secret-scanning/08-bypass-no-verify.log) |
| 3 | `SKIP=gitleaks git commit` | pre-commit itself lets hooks be skipped by ID. The hook is reported as `Skipped` and the commit is created (`44a6719d8`). | [`09-bypass-skip-env.log`](evidence/secret-scanning/09-bypass-skip-env.log) |
| 4 | Secrets already in the repository | The hook only scans `git diff --staged` (debug output in [`05-hook-scope-debug.log`](evidence/secret-scanning/05-hook-scope-debug.log)). The exercise statement committed in Phase 2 (`622aee137`, before the hook existed) contains the same fake key on line 191. Gitleaks finds it when it scans the file, but the hook never will. | [`10-already-committed-secret.log`](evidence/secret-scanning/10-already-committed-secret.log) |
| 5 | Secrets that no rule recognises | Detection is based on patterns. A value that ends in `EXAMPLE` is ignored (Test 3), and custom or low-entropy secrets, such as a plain database password, may not match any rule. | Test 3 |

![Bypass 1: in a fresh clone the hook is not installed, so the commit is created](evidence/secret-scanning/07-bypass-fresh-clone.png)

![Bypass 2: git commit --no-verify creates the commit that the hook had just blocked](evidence/secret-scanning/08-bypass-no-verify.png)

![Bypass 3: SKIP=gitleaks skips the hook](evidence/secret-scanning/09-bypass-skip-env.png)

![Gap 4: the fake key committed in Phase 2 was never scanned by the hook](evidence/secret-scanning/10-already-committed-secret.png)

The first two matter most. Each is a single command, and `--no-verify` is the obvious reaction of a developer in a hurry whose commit has just been blocked. The `.git/hooks` folder is never pushed or cloned, so the control only exists on machines where someone remembered to install it. Commits made anywhere else, for example in the GitHub web editor, never pass through it either. The hook is a useful safety net against honest mistakes, but it cannot enforce anything.

### Second control on the server side

The second control has to run where the developer cannot skip it: on GitHub. We would add a **Gitleaks job in GitHub Actions** that runs on every push and pull request, checks out the repository with `fetch-depth: 0` and scans the **whole history**, not only the latest change. Together with a **branch protection rule** on `main` that requires this job to pass, no change containing a secret can be merged. This closes the first four gaps in the table: the job does not depend on a local installation (1), cannot be skipped with `--no-verify` or `SKIP` (2, 3), and the full-history scan also finds secrets committed before the control existed (4). Gap 5 remains, because the CI job uses the same rules as the hook.

```yaml
# Sketch only: to be implemented and tested in Assignment 3 (Phase 5a)
name: secret-scan
on: [push, pull_request]
permissions:
  contents: read
jobs:
  gitleaks:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
        with:
          fetch-depth: 0
      - uses: gitleaks/gitleaks-action@v2
        env:
          GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
```

A CI job only sees a secret *after* it has been pushed, so it detects the leak rather than preventing it. Where it is available, GitHub's **secret scanning with push protection** can also reject a push that contains a known secret format before the server accepts it. Either way, a real secret that reaches the remote must be treated as compromised and revoked or rotated. Deleting it from the history does not remove the copies that were already cloned.

## Exception for this report

The first attempt to commit this report was itself blocked by the hook. It reported four `aws-access-token` findings, all in evidence logs that print the fake key with `cat` or `echo` (logs 03, 07, 08 and 09; see [`11-report-commit-blocked.log`](evidence/secret-scanning/11-report-commit-blocked.log)). The report and the images produced no findings. These four findings are false positives: they are test data, not real credentials.

Skipping the hook with `--no-verify` would defeat the purpose of this phase. Instead, the findings were recorded as exceptions in `.gitleaksignore`, the Gitleaks ignore file. Each entry is the fingerprint of one finding (`file:rule:line`), and the group is preceded by a comment with the reason, the owner and the date:

```
# Fake AWS key from the exercise statement, printed by cat/echo in the Phase 3 evidence logs.
# Test data, not a real credential. Owner: João Afonso Simões. Date: 2026-12-06.
docs/assignment-1/evidence/secret-scanning/03-fake-secret-blocked.log:aws-access-token:2
docs/assignment-1/evidence/secret-scanning/07-bypass-fresh-clone.log:aws-access-token:10
docs/assignment-1/evidence/secret-scanning/08-bypass-no-verify.log:aws-access-token:3
docs/assignment-1/evidence/secret-scanning/09-bypass-skip-env.log:aws-access-token:1
```

A fingerprint only covers that rule on that exact line of that file, so an exception cannot hide a different secret elsewhere. Fingerprints without a commit ID are global, so the same entries will also apply to the full-history CI scan in Phase 5a. The finding in the exercise statement (gap 4) was left out on purpose: it will be classified together with the rest of the history in Phase 5a. With the exceptions in place, the hook passed ([`12-report-exception-passed.log`](evidence/secret-scanning/12-report-exception-passed.log)) and the report was committed normally.

## Files

- **Hook configuration:** [`.pre-commit-config.yaml`](../../.pre-commit-config.yaml)
- **Reviewed exceptions:** [`.gitleaksignore`](../../.gitleaksignore)
- **Evidence (terminal logs and their renderings):** [`evidence/secret-scanning/`](evidence/secret-scanning/)

Juice Shop's `.gitignore` ignores every `*.log` file, so a rule `!docs/**/evidence/**/*.log` was added to keep the evidence logs in the repository.
