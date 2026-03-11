#!/bin/bash
#
# Test runner for nd100-as assembler
#
# Usage:
#   ./run_tests.sh              Run all tests, compare against expected output
#   ./run_tests.sh --update     Regenerate all expected output files
#   ./run_tests.sh test_foo.asm Run a single test
#

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ASSEMBLER="${SCRIPT_DIR}/../nd100-as"
ND100_DUMP="/home/ronny/repos/nd100-tools/nd100-dump/nd100-dump"
EXPECTED_DIR="${SCRIPT_DIR}/expected"
TMPDIR_BASE="/tmp/nd100-as-tests.$$"
UPDATE_MODE=0
SINGLE_TEST=""

# Parse arguments
for arg in "$@"; do
    case "$arg" in
        --update)
            UPDATE_MODE=1
            ;;
        *.asm)
            SINGLE_TEST="$arg"
            ;;
        *)
            echo "Unknown argument: $arg"
            echo "Usage: $0 [--update] [test_file.asm]"
            exit 1
            ;;
    esac
done

# Verify tools exist
if [ ! -x "$ASSEMBLER" ]; then
    echo "ERROR: Assembler not found at $ASSEMBLER"
    echo "Run 'make' in the parent directory first."
    exit 1
fi

if [ ! -x "$ND100_DUMP" ]; then
    echo "ERROR: nd100-dump not found at $ND100_DUMP"
    exit 1
fi

# Create temp directory and clean up on exit
mkdir -p "$TMPDIR_BASE"
trap "rm -rf '$TMPDIR_BASE'" EXIT

# Counters
PASSED=0
FAILED=0
ERRORS=0
TOTAL=0

# Collect test files
if [ -n "$SINGLE_TEST" ]; then
    TESTS=("$SINGLE_TEST")
else
    TESTS=("${SCRIPT_DIR}"/test_*.asm)
fi

echo "=== ND-100 Assembler Test Suite ==="
echo ""

for TEST_FILE in "${TESTS[@]}"; do
    TEST_NAME="$(basename "$TEST_FILE" .asm)"
    EXPECTED_FILE="${EXPECTED_DIR}/${TEST_NAME}.expected"
    OUT_FILE="${TMPDIR_BASE}/${TEST_NAME}.out"
    ACTUAL_FILE="${TMPDIR_BASE}/${TEST_NAME}.actual"
    TOTAL=$((TOTAL + 1))

    # Check for assembler flags pragma: # FLAGS: -u -x ...
    EXTRA_FLAGS=""
    FLAGS_LINE=$(grep '^# FLAGS:' "$TEST_FILE" 2>/dev/null | head -1)
    if [ -n "$FLAGS_LINE" ]; then
        EXTRA_FLAGS="${FLAGS_LINE#\# FLAGS:}"
    fi

    # Assemble
    if ! "$ASSEMBLER" $EXTRA_FLAGS -o "$OUT_FILE" "$TEST_FILE" 2>"${TMPDIR_BASE}/${TEST_NAME}.stderr"; then
        ERRORS=$((ERRORS + 1))
        echo "ERROR  $TEST_NAME  (assembly failed)"
        cat "${TMPDIR_BASE}/${TEST_NAME}.stderr" | sed 's/^/       /'
        continue
    fi

    # Dump (strip the "File:" line which contains temp paths)
    if ! "$ND100_DUMP" -a "$OUT_FILE" 2>&1 | grep -v "^File:" > "$ACTUAL_FILE"; then
        ERRORS=$((ERRORS + 1))
        echo "ERROR  $TEST_NAME  (nd100-dump failed)"
        cat "$ACTUAL_FILE" | sed 's/^/       /'
        continue
    fi

    if [ "$UPDATE_MODE" -eq 1 ]; then
        # Update mode: save actual output as expected
        cp "$ACTUAL_FILE" "$EXPECTED_FILE"
        echo "UPDATED  $TEST_NAME"
        PASSED=$((PASSED + 1))
    else
        # Compare mode
        if [ ! -f "$EXPECTED_FILE" ]; then
            FAILED=$((FAILED + 1))
            echo "FAIL   $TEST_NAME  (no expected file; run with --update)"
            continue
        fi

        if diff -u "$EXPECTED_FILE" "$ACTUAL_FILE" > "${TMPDIR_BASE}/${TEST_NAME}.diff" 2>&1; then
            PASSED=$((PASSED + 1))
            echo "PASS   $TEST_NAME"
        else
            FAILED=$((FAILED + 1))
            echo "FAIL   $TEST_NAME"
            cat "${TMPDIR_BASE}/${TEST_NAME}.diff" | sed 's/^/       /'
        fi
    fi
done

echo ""
echo "=== Results: $PASSED passed, $FAILED failed, $ERRORS errors, $TOTAL total ==="

if [ "$FAILED" -gt 0 ] || [ "$ERRORS" -gt 0 ]; then
    exit 1
fi
exit 0
