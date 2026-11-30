#!/bin/bash
# nd100-as -am writes "file:line -> address" for each instruction, and
# error messages name "file, line N". Both count lines of the assembly
# file. A .file directive names the high-level source for the stabs
# and must not restart that count: it did (lineno = 0 in directives.c),
# so every line after it was too early by the line of the .file.

TESTDIR="$(cd "$(dirname "$0")" && pwd)"
ASSEMBLER="${ASSEMBLER:-$TESTDIR/../../nd100-as}"
WORK="$(mktemp -d /tmp/nd100-as-map-lines.XXXXXX)"
trap "rm -rf \"$WORK\"" EXIT
SRC="$TESTDIR/map_lines.asm"
PASS=0
FAIL=0

check() {   # check NAME EXPECTED GOT
	if [ "$2" = "$3" ]; then
		echo "PASS: $1"; PASS=$((PASS + 1))
	else
		echo "FAIL: $1"; echo "  Expected: $2"; echo "  Got:      $3"; FAIL=$((FAIL + 1))
	fi
}

# The jump to an undefined symbol on line 10 is an error; the map is
# written all the same.
ERR=$(cd "$WORK" && "$ASSEMBLER" -am -o t.o "$SRC" 2>&1 </dev/null)
MAP=$(sed "s|^$SRC:||" "$WORK/t.map")
check "map: saa 1 is line 7" "7 -> 000000" "$(echo "$MAP" | sed -n 1p)"
check "map: saa 2 is line 9" "9 -> 000001" "$(echo "$MAP" | sed -n 2p)"
check "map: jmp is line 10" "10 -> 000002" "$(echo "$MAP" | sed -n 3p)"
check "error message names line 10" yes "$(echo "$ERR" | grep -q "map_lines.asm, line 10:" && echo yes)"

echo "Passed: $PASS  Failed: $FAIL"
[ "$FAIL" -eq 0 ]
