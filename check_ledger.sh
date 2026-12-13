#!/usr/bin/env bash
# check_ledger.sh - the 5-phase CI quality gate for the payment ledger repo.
# Run it from the repository root: ./scripts/check_ledger.sh
# Every failed check adds 1 to the global failures counter; the script exits
# non-zero if anything failed, which is what makes the CI job go red.

failures=0

fail() {
  echo "[FAIL] $1"
  failures=$((failures + 1))
}

pass() {
  echo "[PASS] $1"
}

# --- Phase 1: the repository must have the expected layout -------------------
check_structure() {
  echo "== Phase 1: Repository structure =="
  local dir
  for dir in batches scripts tests/sample_batches; do
    if [[ -d "$dir" ]]; then
      pass "directory '$dir' exists"
    else
      fail "missing directory '$dir'"
    fi
  done

  if [[ -f tests/expected_output.txt ]]; then
    pass "file tests/expected_output.txt exists"
  else
    fail "missing file tests/expected_output.txt"
  fi
}

# --- Phase 2: every script has a shebang, is executable and parses -----------
check_scripts() {
  echo "== Phase 2: Script hygiene and syntax =="
  local script first_line
  for script in scripts/*.sh; do
    if [[ ! -e "$script" ]]; then
      fail "no shell scripts found in scripts/"
      break
    fi

    first_line="$(head -n 1 "$script")"
    if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
      pass "$script has a valid bash shebang"
    else
      fail "$script has a bad shebang: '$first_line'"
    fi

    if [[ -x "$script" ]]; then
      pass "$script is executable"
    else
      fail "$script is not executable (run: chmod +x $script)"
    fi

    if bash -n "$script"; then
      pass "$script passes bash -n"
    else
      fail "$script has a syntax error"
    fi
  done
}

# --- Phase 3: no leaked card numbers, CVVs or secret keys --------------------
check_secrets() {
  echo "== Phase 3: Secret scan =="
  local hits
  hits="$(grep -rnE --exclude="check_ledger.sh" 'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/ 2>/dev/null)"
  if [[ -z "$hits" ]]; then
    pass "no CARD_NUMBER=, CVV= or SECRET_KEY= found in batches/ or scripts/"
  else
    fail "secret-like strings found:"
    echo "$hits"
  fi
}

# --- Phase 4: every production batch row must match the CSV schema -----------
check_batches() {
  echo "== Phase 4: CSV schema validation =="
  local filepath line_no tx_id category status amount extra before
  for filepath in batches/*.csv; do
    if [[ ! -e "$filepath" ]]; then
      fail "no CSV files found in batches/"
      break
    fi

    if [[ ! -s "$filepath" ]]; then
      fail "$filepath is empty"
      continue
    fi

    before=$failures
    line_no=0
    while IFS=, read -r tx_id category status amount extra; do
      line_no=$((line_no + 1))
      [[ -z "$tx_id$category$status$amount$extra" ]] && continue

      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        fail "$filepath line $line_no: expected exactly 4 columns"
        continue
      fi

      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        fail "$filepath line $line_no: invalid status '$status'"
      fi

      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        fail "$filepath line $line_no: amount '$amount' is not a positive integer"
      fi
    done < "$filepath"

    if (( failures == before )); then
      pass "$filepath passed schema validation ($line_no rows)"
    fi
  done
}

# --- Phase 5: the generator output must match the expected fixture -----------
check_functional_test() {
  echo "== Phase 5: Automated functional test =="
  local diff_output
  diff_output="$(diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt)"
  if [[ $? -eq 0 ]]; then
    pass "generate_ledger.sh output matches tests/expected_output.txt"
  else
    fail "generate_ledger.sh output does not match tests/expected_output.txt:"
    echo "$diff_output"
  fi
}

# --- Run every phase, then report --------------------------------------------
check_structure
check_scripts
check_secrets
check_batches
check_functional_test

echo ""
if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
