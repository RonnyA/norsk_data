# nd100-as: Assembler Fixes

## Summary

Three issues have been fixed:

1. **.comm symbol type** (reported by BSD kernel team) -- now emits N_UNDF|N_EXT
2. **Unreferenced .globl** (reported by BSD kernel team) -- no longer emits UNDF|EXT
3. **Literal pool distance overflow** (pcc-bug-018) -- pool ordering fixed, unblocks ps(1)

---

## Fix 1: .comm emits N_UNDF|N_EXT (common/tentative)

**Before:** `.comm _buf, 10` allocated BSS and emitted `_buf` as type
`N_BSS (0x04)` -- a local BSS symbol. The linker never saw it as a common
definition, so duplicate `.comm` symbols across object files were not merged.

**After:** `.comm _buf, 10` emits `_buf` as type `N_UNDF|N_EXT (0x20)` with
value = 10 (the requested size). This is the standard Unix common symbol
convention. The linker sees type=UNDF|EXT with value>0 and performs common
symbol merging: it allocates BSS for the largest instance across all object
files.

Key behavioral changes:

- `.comm` symbols no longer contribute to the object file's `a_bss` header
  field. The linker handles allocation.
- `.comm` symbols are always external (SYM_GLOBAL set automatically).
  A preceding `.globl` is harmless but redundant.
- `.lcomm` is unchanged -- still allocates local BSS, type `N_BSS (0x04)`.

### Files changed

- `directives.c` -- split `.comm` and `.lcomm` into separate code paths
- `as.h` -- added `SYM_COMM` flag

---

## Fix 2: Unreferenced .globl no longer emits UNDF|EXT

**Before:** `.globl _foo` with `_foo` never defined or referenced in any
instruction emitted `_foo` as `N_UNDF|N_EXT (0x20)`. This caused the linker
to require `_foo` to be resolved, producing spurious "unresolved symbol" errors.

**After:** Unreferenced `.globl`-only symbols emit as `N_UNDF (0x00)` -- a
local undefined symbol that the linker ignores. Symbols that are actually
referenced in expressions (e.g., `.word _foo`, `jmp _foo`) still correctly
emit as `N_UNDF|N_EXT (0x20)`.

The assembler now tracks whether a symbol is referenced in an expression
(`SYM_USED` flag). The decision logic for undefined symbols is:

| Symbol state               | Emitted type     | Linker behavior       |
|----------------------------|------------------|-----------------------|
| `.comm _x, N`             | UNDF\|EXT, val=N | Common merging        |
| `.globl _x` + referenced  | UNDF\|EXT, val=0 | Must resolve          |
| `.globl _x` + unreferenced| UNDF, val=0      | Ignored               |

### Files changed

- `as.h` -- added `SYM_USED` flag, widened flag field from 3 to 5 bits
- `expr.c` -- sets `SYM_USED` when symbol appears in expression
- `aout16.c` -- only emits `N_EXT` for undefined symbols with `SYM_USED`
  or `SYM_COMM`

---

## Fix 3: Literal pool ordering (pcc-bug-018)

**Bug:** Assembling ps.c (5093 lines, 1040 `[.word]` literals) failed with
"symbol distance too far" at line 3066. The distance-aware force-flush at
110 words triggered correctly, but the pool entries were emitted in the
**wrong order** -- newest literal first, oldest last.

Since `pback()` prepends to the input stream, iterating the pool list
head-to-tail caused the tail (newest entry) to be read first and placed at
the lowest address. The head (oldest entry, with the farthest reference)
ended up at the highest address, giving it a displacement of approximately
`110 + pool_size`. With ~20 pending literals, that was 130 words -- beyond
the 127-word EA displacement limit.

**Fix:** Reverse the pool linked list before iterating in both
`delay_reload()` and `delay_force_flush()`. After reversal, the oldest
literal (with the farthest reference) is pushed last by `pback()` and
therefore read first -- placed at the lowest address with the shortest
displacement (~111 words, well within 127).

```
Before (wrong):  jmp skip ; LA19(newest) ; ... ; LA0(oldest) ; skip:
                                                   ^-- displacement ~130

After (correct): jmp skip ; LA0(oldest) ; ... ; LA19(newest) ; skip:
                             ^-- displacement ~111
```

### Files changed

- `delay.c` -- added `wp_reverse()`, applied in both `delay_reload()` and
  `delay_force_flush()`

### Verified

- ps.c (5093 lines, 1040 literals, 222 fences) now assembles cleanly
- All 36 regression tests pass

---

## Fix 4: MIN before jmp dumps literal pool where the skip lands

**Bug:** The delayed literal-pool flush dumps pending `[.word]` pool
entries inline right after a `jmp` (treating the `jmp` as an
unreachable barrier), suppressed only when the preceding instruction is
a skip. `SKP` and `BSKP` were recognized as skips, but **`MIN` was
not**. `MIN` (memory increment, skip next on zero) skips the following
`jmp`, so the CPU lands on the inline pool words and executes literal
DATA as an instruction. Latent -- harmless until a pool value happens
to decode as a control-flow op (a wild jump). Surfaced as a bogus
overlay/MMU page-fault loop in the ND-100 BSD kernel (`pte_clear`) only
after a link-address change shifted the pool value.

**Fix:** Flag `MIN` (opcode 0040000, class `A_EA`) as a skip in
`p1_instr()`, mirroring the existing `jmp` detection. The pool is then
deferred to a safe flush point (`delay_force_flush()`'s explicit
jmp-over, or end-of-input) instead of being dumped where the skip
lands. Removes the need for hand-written literal fences after
`min ; jmp` loops. Full analysis: `LITERAL-POOL-SKIP-BUG.md`.

The ND-100's three skip-generating instructions -- SKP, BSKP, MIN --
are now all handled.

### Files changed

- `nd100.c` -- flag MIN as a skip in the `A_EA` case of `p1_instr()`

### Verified

- `tests/test_min_skip_pool.asm`: word after `jmp` in a `min ; jmp`
  loop is real code, pool literal emitted at end of text
- No regression in the existing suite (the 3 pre-existing failures --
  `test_extern_addend`, `test_instr_delay`, `test_literal_distance` --
  fail identically with and without this change)

---

## Fix 5: forced pool flush inserted directly after a skip

**Bug:** The distance-aware flush in `p1_instr()` (`delay_force_flush()`,
fired when the oldest pending `[.word]` literal is 110 words back)
checked only `this_was_skip` ("the previous instruction was a skip").
When the instruction that reached the 110-word distance was itself a
`SKP`, `BSKP` or `MIN`, the flush inserted `jmp LA_skip ; <pool> ;
LA_skip:` directly after it. The inserted `jmp` became the skipped
instruction: a taken skip landed on the first pool word and executed
it as an instruction, and the instruction meant to be skipped ran on
both paths. Depends on layout (only when a skip falls exactly on the
threshold).

**Fix:** Also require `!this_is_skip`. The flush then happens after the
skipped instruction, 2 words later, still inside the 127-word range.

### Files changed

- `nd100.c` -- `!this_is_skip` added to the forced-flush condition

### Verified

- `tests/test_skip_forced_flush.asm`: SKP, BSKP and MIN each at the
  110-word threshold; the word after each skip is the source
  instruction, the pool jmp comes after the skipped instruction. The
  old binary fails this test.
- 36 of 39 pass; the 3 pre-existing failures (`test_extern_addend`,
  `test_instr_delay`, `test_literal_distance`) give byte-identical
  objects with the old and new binary
- PCC suite (nd100-pcc `tests/nd100/run_tests.sh --level=run`):
  859/859

---

## Regression tests

| Test file                    | What it validates                                |
|------------------------------|--------------------------------------------------|
| `test_skip_forced_flush.asm` | Forced pool flush never lands between a skip and the skipped insn |
| `test_min_skip_pool.asm`     | MIN before jmp does not dump pool where skip lands |
| `test_comm_common.asm`       | .comm -> UNDF\|EXT; .lcomm -> BSS unchanged     |
| `test_comm_globl.asm`        | .globl before .comm still produces common symbol |
| `test_comm_bss_size.asm`     | .comm does NOT contribute to a_bss header        |
| `test_comm_multiple.asm`     | Multiple .comm symbols with independent sizes    |
| `test_globl_unreferenced.asm`| Unreferenced .globl emits type 0, not UNDF\|EXT |
| `test_literal_distance.asm`  | Pool ordering: oldest literal placed first       |
| `test_set_comm.asm`          | Updated expected output for new .comm behavior   |

---

## Migration guide for BSD kernel Makefiles

Remove these hacks:

```diff
-# Fix .comm symbols: change N_BSS to N_UNDF|N_EXT
-FIXCOMM = awk '...'
-STRIP_PROC_COMM = sed '...'
-STRIP_UPSTREAM_COMM = sed '...'
```

The build pipeline simplifies to:

    cpp -> ccom -> as -> ld

No post-processing of object files is needed.
