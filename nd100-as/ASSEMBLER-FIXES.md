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

## Fix 6: `SHR n` gives the word ND's own tools write

**Before:** `sad shr 16` gave 154660. The count was written as a six-bit
negative number and nothing else.

**After:** `sad shr 16` gives 154760, the word found in programs built
with ND's assemblers and compilers.

**Why:** the ND-100 Reference Manual (ND-06.014.02) gives SHR the value
000200 in its mnemonic tables (page 240: "SHR 000200 Shift right; gives
negative shift counter"; page 247). ND's assemblers take the count off
that value: `SAD SHR 20` (octal) is 154600 + (000200 - 000020) = 154760.
Bits 5-0 hold the count as a negative number, and bit 6 comes out set.
The CPU does not look at bit 6 (page 147: "Note that bit 6 in the
instruction is ignored"), so the old word and the new word shift the
same. Only the bit pattern differs, which matters when an object file
must be the same as one from ND's tools.

**What changed in the table:** `shr` was 0000000 in `nd100-instr.awk`,
now 0000200. `shftarg()` in `nd100.c` takes the count off that value
and keeps the bits below it.

**What did not change:** a left shift (`sha 3`), and a right shift
written as a negative number (`sha -3`, still 154475). `shr 0` is still
a zero count with no bit 6. The count limit is still 31 both ways (the
manual allows 32 right shifts; that was not touched).

| Source           | Before | After  |
|------------------|--------|--------|
| `sad shr 16`     | 154660 | 154760 |
| `sha shr 3`      | 154475 | 154575 |
| `shd zin shr 2`  | 156276 | 156376 |
| `sht shr 1`      | 154077 | 154177 |
| `sha rot shr 31` | 155441 | 155541 |
| `sad lin shr 1`  | 157677 | 157777 |
| `sha -3`         | 154475 | 154475 |
| `sha shr 0`      | 154400 | 154400 |

### Files changed

- `nd100-instr.awk` -- `shr` is 0000200 (`instr.h` is made from it)
- `nd100.c` -- `shftarg()` uses the table value of SHR

---

## Fix 7: `CM2` had the value of `CM1 ADC`

**Before:** `copy cm2 sa da` gave 147355.

**After:** `copy cm2 sa da` gives 146755.

**Why:** CM2 is "CM1 AD1", two's complement (manual page 154; mnemonic
table page 246: CM2 000600). CM1 is bit 7 (000200), AD1 is bit 8
(000400), ADC is bit 9 (001000) (page 152). The table had 0001200,
which is CM1 + ADC: "complement and add the old carry".

Every other register operation mnemonic in the table was checked
against the manual and is right.

### Files changed

- `nd100-instr.awk` -- `cm2` is 0000600 (`instr.h` is made from it)

---

## Fix 8: a symbol name in double quotes

A name that the scanner cannot take as it stands can be written in
double quotes. The names of ND's runtime library start with a digit
(`5INIT`, `5ENTR`, `5LEAV`); written bare, `5INIT` is read as the number
5 followed by a name, and that has not changed.

```
	.globl	"5ENTR"
"5ENTR":
	jpl i	ptr
	exit
ptr:	.word	"5INIT"
```

- A quoted name works as a label (`"5ENTR":`), in an expression
  (`.word "5INIT"`, `jmp "7END"`, `"5INIT" + 2`) and where a directive
  takes a name (`.globl`, `.local`, `.comm`, `.lcomm`, `.set`,
  `.entry`).
- The name goes into the object file without the quotes. `"main"` and
  `main` are the same symbol.
- A quoted name is always a symbol, so `"lda"` is a symbol called lda.
- A backslash in a quoted name and an empty name are errors.
- Where the assembler asks for a string (`.ascii`, `.asciz`, `.stabs`,
  `.file`, `.include`), a quoted text is still a string.

This is the form GNU as uses for names that are not plain identifiers.

### Files changed

- `aslex.l` -- a quoted name followed by `:` is a label
- `expr.c` -- a quoted name in an expression is a symbol
- `directives.c` -- `readsym()` takes a quoted name
- `symbol.c`, `as.h` -- `symquoted()`

---

## Fix 9: `.entry name`, the start address of the program

```
	.globl	main
	.entry	main
main:	lda	1
	exit
```

`.entry` says which symbol is the start address. The symbol must get
its value in the same file, before or after the directive. One `.entry`
for each file. It does not make the symbol global.

Where it lands in the object file:

1. **Header word `a_entry`** (the sixth word of the header, bytes 10-11
   of the file, low byte first): the address of the symbol, counted in
   words the same way as every symbol value in the file (text starts at
   0, data follows text). Before, this word was always 0.
2. **One symbol table entry of type `N_MAIN` (2AH)** with the name of
   the symbol and the same address as its value. `N_MAIN` is "name of
   main routine" in the stabs format. It stands where the `.entry` line
   stood among the symbols.

Why two places: the header word cannot tell "the program starts at
address 0" from "no start address was given", and it has no name. ND's
object format (BRF) has a "main entry" group that holds the name, so a
converter needs the name. A reader that needs either one looks for the
`N_MAIN` entry.

Without `.entry` the object file is the same as before: `a_entry` is 0
and there is no `N_MAIN` entry.

`nd100-ld` passes over the `N_MAIN` entry like other stabs entries and
still takes its start address from `-e symbol` (default `start`).
`nd100-dump` prints the type as `?0a|EXT`, as it has no name for it.

### Files changed

- `directives.c`, `as.h` -- the `.entry` directive
- `aout16.c` -- `aoutsetup()` writes `a_entry` and the `N_MAIN` entry

---

## Found while checking the table against the manual, NOT fixed

Every value in `nd100-instr.awk` was compared with the mnemonic table of
the ND-100 Reference Manual (ND-06.014.02, pages 246-247). Besides `shr`
and `cm2`, one more value is not the manual's:

- **`banc` was 0177200 in the table; the manual says BANC is 177000**
  (page 240 and page 246; BAND is 177200), so `banc` gave the same word
  as `band`. Fixed later: the real MAC assembler writes `BANC 5` as
  177005 and `BAND 5` as 177205 (run under SINTRAN on nd100x,
  2026-12-11), so the table now has 0177000. Test:
  `tests/test_instr_bop.asm`.

Also seen: the shift count is limited to 31 both ways, and the manual
(page 147) allows 32 right shifts. Not changed.

---

## Regression tests

| Test file                    | What it validates                                |
|------------------------------|--------------------------------------------------|
| `test_instr_shr.asm`         | `SHR n` on SHT, SHD, SHA, SAD with ROT, ZIN, LIN: bit 6 set, count in bits 5-0 |
| `test_instr_cm2.asm`         | CM2 is CM1 AD1 (000600)                          |
| `test_guard_shift.asm`       | Shifts without SHR are unchanged (expected file made with the assembler from before fix 6) |
| `test_guard_rop.asm`         | Register operations without CM2 are unchanged (expected file made with the assembler from before fix 7) |
| `test_quoted_sym.asm`        | Quoted names as label, in expressions and in directives; strings and numbers unchanged |
| `test_entry.asm`             | `.entry` before the definition: `a_entry` and the `N_MAIN` entry |
| `test_entry_data.asm`        | `.entry` with a quoted name in the data segment  |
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

---

## Fix 10: a text, data or bss relocation carries no symbol number

**Before:** `relwrd()` in `nd100.c` asked `rv & REL_UNDEXT`. The segment
is a 3-bit field (bits 1-3, `RELMSK` 016), not a set of flags, and
REL_UNDEXT (014) shares a bit with REL_TEXT (004), REL_DATA (006) and
REL_BSS (010). So every text, data and bss relocation that had a symbol
also got that symbol's number in bits 4-15. Since local labels are
stripped (commit 2c136e8) their number is -1, and the word became
0177765 for a text relocation of an 8-bit address to a label `LA0`.

**After:** `(rv & RELMSK) == REL_UNDEXT`. Only an undefined external
carries a symbol number, as the comment above `relwrd()` says; a text
relocation of an 8-bit address is 0000005.

**Tests:** the expected files of test_extern_addend, test_include,
test_instr_delay, test_literal_distance, test_min_skip_pool,
test_skip_forced_flush and test_word_reloc were written before the local
labels were stripped and with the extra number; they are regenerated.
46 of 46 pass.
