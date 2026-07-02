# nd100-as Bug: MIN before jmp dumps the literal pool where the skip lands

## Summary

The assembler's delayed literal-pool flush treats a `jmp` as a safe,
unreachable place to dump pending `[.word]` pool entries inline -- but
only when the instruction before the `jmp` is not a skip. It recognized
`SKP` and `BSKP` as skips, but **not `MIN`**. Because `MIN` (memory
increment, skip next instruction on zero result) skips the following
`jmp`, the CPU lands on the pool words that were dumped after the `jmp`
and **executes literal DATA as an instruction**.

This is latent: the pool word's bit pattern usually decodes as some
harmless op, so code appears to work. When the pattern happens to
decode as a control-flow instruction (e.g. `JMP I ,B 6`), it is a wild
jump -> runaway. In the ND-100 BSD kernel this manifested only after a
link-address change shifted the offending pool value, producing an
overlay-window page-fault loop that looked like an MMU/overlay bug for
a long time (kernel `pte_clear` in `mch_pte.s`).

## Root cause

`nd100.c:p1_instr()` tracks whether the current instruction skips the
next one, so the pool flush after a `jmp` can decide whether inline
dumping is safe:

```c
if (delay_waiting && this_is_jmp && this_was_skip == 0)
    delay_reload();            /* dump pool INLINE, no jmp-over */
```

`this_is_skip` was set for:

- `A_SKP`   -- the `SKP` register-compare skip
- `A_BSKP` (opcode 0175000) -- the `BSKP` bit skip

but `MIN` is class `A_EA` (a memory-reference instruction,
`OPC("min",A_EA,0040000)`) and was never flagged. The ND-100 has
exactly three skip-generating instructions -- **SKP, BSKP, MIN** --
so MIN was the missing case.

### The trap shape

```asm
Lloop:
	stztx 0
	rinc dx
	min Lcnt          # skips the jmp when Lcnt reaches 0
	jmp Lloop         # <- assembler thought: plain jmp, safe to dump pool here
	# ... pool words dumped inline by delay_reload() ...
	# on the MIN-skip, the CPU runs a [.word] value AS AN INSTRUCTION
```

## Fix

Flag `MIN` as a skip in the `A_EA` case, mirroring the existing `jmp`
detection in the same block (`nd100.c`):

```c
case A_EA:
	if (ir->opcode == 0124000)
		this_is_jmp = 1;
	if (ir->opcode == 0040000)   /* MIN skips the next instruction */
		this_is_skip = 1;
	w = eaopt();
	...
```

With MIN flagged, `this_was_skip` is set when the following `jmp` is
seen, so `delay_reload()` (inline dump) is suppressed. The pool is
instead deferred to a genuinely safe flush point -- the distance-based
`delay_force_flush()` (which emits an explicit `jmp` over the pool) or
end-of-input. The word after the `jmp` is now real code, and the
MIN-skip lands on it, not on data.

This removes the need for hand-written literal fences (a `jmp` over the
pool placed by the programmer) after every `min ; jmp` loop in
hand-written assembly. Any such loop is now safe by construction.

## Verification

Regression test `tests/test_min_skip_pool.asm`: a pending `[.word]`
literal followed by a `min ; jmp` loop. It asserts the word
immediately after `jmp Lloop` is the real following instruction
(`saa 0`), not the `_helper` pool literal. The pool literal is emitted
at the end of the text instead.

```
cd tests && ./run_tests.sh test_min_skip_pool.asm
```

## Files changed

- `nd100.c` -- flag MIN (0040000) as a skip in `p1_instr()` A_EA case.
- `tests/test_min_skip_pool.asm` -- regression test.
- `tests/expected/test_min_skip_pool.expected` -- expected dump.

## Related

- `pcc-bug-018-literal-distance.md` -- the sibling distance/ordering
  bug in the same delayed-literal machinery.
- `ASSEMBLER-FIXES.md` -- Fix 4 entry.
