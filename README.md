# ledger-ci-231018188

Graded OS lab assignment: an automated payment-ledger CI pipeline on GitHub.

## My configuration values

| Value | Formula | Mine |
| --- | --- | --- |
| Student ID (Maintainer ID) | my university ID | `231018188` |
| Last digit `d` | last digit of the ID | `8` |
| `high_value_limit` | `500 + (d * 50)` | `500 + (8 * 50) = 900` |
| Repository name | `ledger-ci-<STUDENT_ID>` | `ledger-ci-231018188` |
| Visibility | must be public for rulesets | Public |

`scripts/generate_ledger.sh` hardcodes `maintainer_id="231018188"` and
`high_value_limit=900`, and `tests/expected_output.txt` was built with the same
two values.

## Files in this repo

```
ledger-ci-231018188/
├── .gitignore
├── .github/workflows/ci.yml          # job: ledger-ci-gate (3 stages)
├── batches/batch1.csv                # 5 production rows
├── batches/batch2.csv                # 5 production rows (+ TX2006 after PR #2)
├── scripts/generate_ledger.sh        # report generator, takes $1 (default: batches)
├── scripts/check_ledger.sh           # 5-phase quality gate
└── tests/
    ├── sample_batches/sample.csv     # 5-row fixture
    └── expected_output.txt           # exact expected report for ID 231018188 / limit 900
```

---

# Step 1 — Create the repo, push the dummy CI, then protect main

## 1A. Create the empty public repo on GitHub

1. github.com -> **New repository**.
2. Name: `ledger-ci-231018188`.
3. Visibility: **Public**. Do **not** add a README, .gitignore or licence (keep it empty).
4. **Create repository**.

## 1B. Initialise locally and push the dummy CI to main

The dummy workflow exists only so GitHub has seen a check called
`ledger-ci-gate` at least once; a ruleset cannot require a check that never ran.

```bash
mkdir -p ~/ledger-ci-231018188/.github/workflows
cd ~/ledger-ci-231018188

git init -b main

cat << 'EOF' > .gitignore
REPORT.md
.~lock.*
*.tmp
EOF

cat << 'EOF' > .github/workflows/ci.yml
name: Payment Ledger CI

on:
  push:
    branches:
      - main
  pull_request:
    branches:
      - main

jobs:
  ledger-ci-gate:
    runs-on: ubuntu-latest

    steps:
      - name: Checkout repository
        uses: actions/checkout@v7

      - name: Register CI gate
        run: echo "CI gate registered!"
EOF

git add .
git commit -m "Bootstrap repository and register ledger-ci-gate"
git remote add origin https://github.com/<YOUR_GITHUB_USERNAME>/ledger-ci-231018188.git
git push -u origin main
```

Then: repo -> **Actions** tab -> wait ~15 seconds -> **Payment Ledger CI** is green.

## 1C. Create the "Protect Main" ruleset

1. **Settings** -> **Rulesets** -> **New ruleset** -> **New branch ruleset**.
2. Ruleset name: `Protect Main`. Enforcement status: **Active**.
3. **Target branches** -> **Add target** -> **Include default branch**.
4. **Branch rules** -> check **Require a pull request before merging**, keep
   **Required approvals = 0** (so you can merge your own PR).
5. Check **Require status checks to pass**, check **Require branches to be up to
   date before merging**, then **+ Add checks** -> search `ledger-ci-gate` -> select it.
6. **Create**.

From now on main rejects direct pushes and the merge button stays disabled until
`ledger-ci-gate` passes.

---

# Step 2 — Branch 1: `feature/build-pipeline` (PR #1, green)

```bash
git checkout -b feature/build-pipeline
mkdir -p batches scripts tests/sample_batches
```

Copy these files into the repo at exactly these paths:

| File | Where it goes |
| --- | --- |
| `batch1.csv` | `batches/batch1.csv` |
| `batch2.csv` | `batches/batch2.csv` |
| `sample.csv` | `tests/sample_batches/sample.csv` |
| `expected_output.txt` | `tests/expected_output.txt` |
| `generate_ledger.sh` | `scripts/generate_ledger.sh` |
| `check_ledger.sh` | `scripts/check_ledger.sh` |
| `ci.yml` | `.github/workflows/ci.yml` (replaces the dummy one) |

`expected_output.txt` must stay byte-for-byte as given: it is the diff target in
Phase 5, so a missing blank line or a different category order fails the gate.

## 2A. Make the scripts executable and test them locally

```bash
chmod +x scripts/generate_ledger.sh scripts/check_ledger.sh

diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt && echo "DIFF PASSED!"
./scripts/generate_ledger.sh batches
./scripts/check_ledger.sh
echo "Exit code: $?"
```

Expected: `DIFF PASSED!`, the report for the two production batches, then every
phase `[PASS]` and `RESULT: ALL CHECKS PASSED!` with exit code `0`.

## 2B. Commit, push, open PR #1, merge

```bash
git add .
git commit -m "Implement ledger report generator, CI quality gate, and workflow"
git push -u origin feature/build-pipeline
```

1. On GitHub open **PR #1**: `feature/build-pipeline` -> `main`.
2. Wait for `ledger-ci-gate` to turn green.
3. **Details** on the run: the Payment Ledger Audit Report must be rendered in the
   **Job Summary**, and `payment-ledger-report` must be listed under **Artifacts**.
4. **Merge pull request**.

---

# Step 3 — Branch 2: `feature/test-ci-gate` (PR #2, red -> green)

## 3A. Push the broken commit (this is the red proof)

```bash
git checkout main
git pull origin main
git checkout -b feature/test-ci-gate
```

Two deliberate bugs:

1. Add a fake leaked credential line inside `scripts/generate_ledger.sh`, on its
   own line right under the shebang:

   ```bash
   CARD_NUMBER=4111-2222-3333-4444
   ```

2. Append one corrupted row to `batches/batch2.csv`:

   ```bash
   echo "TX9999,travel,INVALID_STATUS,NOT_A_NUM" >> batches/batch2.csv
   ```

```bash
git add batches/batch2.csv scripts/generate_ledger.sh
git commit -m "Test CI gate with intentional secret leak and bad CSV row"
git push -u origin feature/test-ci-gate
```

1. Open **PR #2**: `feature/test-ci-gate` -> `main`.
2. Wait ~15 seconds: `ledger-ci-gate` fails red, and **Merge pull request** is
   blocked by the Protect Main ruleset.
3. **Details** -> the log shows `[FAIL]` lines from Phase 3 (secret found) and
   Phase 4 (bad status, non-numeric amount), ending in `RESULT: 3 CHECK(S) FAILED!`.

## 3B. Push the fix (this is the green proof)

```bash
git checkout main -- batches/batch2.csv scripts/generate_ledger.sh
echo "TX2006,software,APPROVED,990" >> batches/batch2.csv
git add batches/batch2.csv scripts/generate_ledger.sh
git commit -m "Fix secret leak, remove bad row, and add valid TX2006"
git push
```

1. Back on PR #2, `ledger-ci-gate` re-runs by itself and turns green.
2. **Merge pull request** is now unlocked.
3. **Merge pull request**.

---

# Step 4 — Submit

Submit the repo URL: `https://github.com/<YOUR_GITHUB_USERNAME>/ledger-ci-231018188`

Checklist:

- [ ] Repo is public and named `ledger-ci-231018188`.
- [ ] `Protect Main` ruleset is active, requires PRs and the `ledger-ci-gate` check.
- [ ] `scripts/generate_ledger.sh`, `scripts/check_ledger.sh`, `.github/workflows/ci.yml` are complete and working.
- [ ] The report shows `Maintainer ID: 231018188` and `High-Value Transactions (>900)`.
- [ ] PR #1 is merged green.
- [ ] PR #2 shows the red failing commit, then the green fix commit, and is merged.
- [ ] The latest run on main shows the report in the Job Summary and has the `payment-ledger-report` artifact.

---

# Appendix — what to say if asked to explain a line

`scripts/generate_ledger.sh`

- `target_dir="${1:-batches}"` — first argument, or `batches` when none is given.
- `[[ ! -d ... ]]` / `[[ ! -e "${csv_files[0]}" ]]` — guard clauses; errors go to
  stderr with `>&2` and `exit 1` so CI stops instead of printing an empty report.
- `declare -A cat_tx=()` — associative arrays keyed by category, so one pass over
  the rows is enough.
- `${cat_tx["$category"]:-0}` — read a counter that may not exist yet, defaulting
  to 0.
- `while IFS=, read -r tx_id category status amount; do ... done < "$filepath"` —
  splits each line on commas; the redirect (`<`) keeps the loop in the same shell
  so counters survive.
- `(( amount > high_value_limit ))` — integer comparison against 900.
- `for category in "${!cat_tx[@]}" ... | sort` — the loop prints, the pipe sorts,
  so the order is always alphabetical and the diff is stable.

`scripts/check_ledger.sh`

- `failures=0` is global; `fail()` prints `[FAIL]` and increments it.
- Phase 1: `[[ -d ]]` / `[[ -f ]]` for the required layout.
- Phase 2: `head -n 1` for the shebang, `[[ -x ]]` for the executable bit,
  `bash -n` parses without running.
- Phase 3: `grep -rnE --exclude="check_ledger.sh"` so the gate does not match its
  own pattern strings; empty output means clean.
- Phase 4: `read -r ... extra` makes a fifth column visible, so "exactly 4
  columns" is checkable; `=~ ^(APPROVED|DECLINED|FLAGGED)$` and `^[0-9]+$` are
  regex validations.
- Phase 5: `diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt`
  compares the generated report with the expected one; exit status 0 means match.
- Last block: `RESULT: ALL CHECKS PASSED!` / `RESULT: $failures CHECK(S) FAILED!`
  and `exit 1`, which is what turns the GitHub job red.

`.github/workflows/ci.yml`

- `on: push/pull_request to main` — runs on the PR and again after merge.
- `jobs.ledger-ci-gate` — the exact job name the ruleset requires.
- Stage 1 runs the gate; a non-zero exit fails the job and skips the later stages.
- Stage 2 writes `REPORT.md`, prints it, and appends it to `$GITHUB_STEP_SUMMARY`,
  which is what renders the Markdown on the run page.
- Stage 3 uploads `REPORT.md` as the `payment-ledger-report` artifact.
