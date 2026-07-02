# FLAGS: -u
#
# test_min_skip_pool.asm - MIN before jmp must not dump the literal pool inline
#
# Regression test for the MIN-skip literal-pool bug (see
# docs/LITERAL-POOL-SKIP-BUG.md).
#
# MIN (0040000) increments a memory word and SKIPS the next
# instruction when the result reaches zero.  A pending [.word]
# literal pool must NOT be flushed inline right after a "jmp" that
# is preceded by MIN: on the skip, the CPU would land on the pool
# and execute .word DATA as an instruction.
#
# The assembler flags MIN as a skip (like SKP/BSKP), so the pool is
# deferred to a safe point.  This test asserts that the word
# immediately after "jmp Lloop" is the real instruction that follows
# it in source (saa 0), not the pool literal for _helper.
#
.text
.globl _t
_t:
	# Pending pool literal -- must not land after the jmp below.
	jpl i [.word _helper ]
	saa -128
	sta Lcnt
Lloop:
	stztx 0
	rinc dx
	min Lcnt
	jmp Lloop
	# This word MUST be real code, not the _helper pool literal.
	saa 0
	exit
Lcnt:	.word 0
