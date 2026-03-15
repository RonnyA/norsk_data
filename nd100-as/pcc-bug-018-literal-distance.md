# nd100-as Bug: "symbol distance too far" for delayed literal in large function

## Summary

The assembler rejects a valid `lda [.word 0644]` instruction with
"symbol distance too far" when assembling PCC output for ps.c
(5093 lines of assembly, 1040 `[.word]` literals, 222 literal fences).

The literal pool for the `[.word 0644]` at line 3066 is being placed
too far from the instruction that references it. The previous literal
fence is only 7 lines before (line 3059), so the delayed literal should
have been flushed recently.

## Error

```
error: /tmp/ps.s, line 3066: symbol distance too far
```

## Failing instruction (line 3066)

```asm
	lda [.word 0644]		# opltype
```

Context (lines 3063-3069):
```asm
	jpl i [.word _perrexit]
	jmp i [.word L1061 ]
L1057:
	lda [.word 0644]		# opltype    <-- ERROR
	lda ,b -2		# opltype oreg
	rclr dx
	copy sa dt
```

## Analysis

The `[.word N]` addressing mode creates a literal word in the delayed
literal pool.  The assembler places the literal at the next dump point
(after a non-skip-preceded `jmp`).  The literal's PC-relative offset
from the referencing instruction must fit in the 8-bit signed
displacement field (-128 to +127 words).

In this case, the literal fence at line 3059 (`jmp i [.word L1061]`)
should have flushed the pool.  But `jmp i [.word ...]` is itself an
indirect jump that creates its OWN literal (`L1061`).  The pool flush
triggered by this jump emits the `L1061` literal and any other pending
literals.  However, the `lda [.word 0644]` at line 3066 creates a NEW
literal AFTER the flush, and the next flush point is 137 lines away
(line 3203).

The issue may be that the literal created by `lda [.word 0644]` is
not being placed at a nearby dump point.  With 5093 lines of assembly,
the function is extremely large and the literal pool distance
calculation may overflow or miscalculate.

## File details

- **Source**: `/home/ronny/repos/bsd211_481/usr/src/bin/ps.c` (948 lines of C)
- **Assembly**: 5093 lines, 1040 `[.word]` literals, 222 literal fences
- **Functions**: The entire file compiles to one large block (many functions)
- **Longest gap between fences**: 315 lines (lines 3632-3947)
- **Gap at failure point**: 7 lines before, 137 lines after

## How to reproduce

```bash
cd ~/repos/nd100-pcc
CPP=cc/cpp/nd100-nd-bsd-cpp
CC=cc/ccom/nd100-nd-bsd-ccom
CC2=cc/ccom/nd100-nd-bsd-cc2
INC="-I $HOME/repos/bsd211_481/usr/src/sys/nd100/kinclude \
     -I $HOME/repos/bsd211_481/usr/include \
     -I $HOME/repos/nd100-tools/nd100-libc/include"

$CPP $INC ~/repos/bsd211_481/usr/src/bin/ps.c > /tmp/ps.i 2>/dev/null
$CC -xuchar /tmp/ps.i | $CC2 | sed '/^\s*\.file/d' > /tmp/ps.s
~/repos/norsk_data/nd100-as/nd100-as -u -o /tmp/ps.o /tmp/ps.s
# error: /tmp/ps.s, line 3066: symbol distance too far
```

## Possible fixes (assembler side)

1. **Auto-split large literal pools**: When the distance from a pending
   literal to the current PC exceeds ~100 words, insert an automatic
   dump point (jmp over the literals).

2. **Retry with closer placement**: If a literal can't reach from its
   reference instruction, move it to a closer dump point or create a
   new one.

3. **Increase displacement range**: Use indirect addressing for distant
   literals (2-word instruction instead of 1-word).

## Not a PCC bug

PCC already inserts literal fences (Zq) after every indirect load/store
and branch.  The 222 fences in the ps.c output show PCC is doing its
part.  The assembler needs to handle the case where a literal created
between two fences still can't reach its reference.
