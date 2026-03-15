# FLAGS: -u
#
# test_literal_distance.asm - Literal pool ordering and distance
#
# Regression test for the pool ordering bug: when multiple [.word]
# literals accumulate between dump points, the oldest literal must
# be placed closest to its reference (lowest address in the pool).
#
# This test creates a literal, then 100+ instructions without a jmp
# fence, interspersed with more [.word] literals. The force-flush
# must emit the oldest literal first so its displacement stays
# within the 127-word EA limit.
#
.text
.globl _main
_main:
	# First literal -- oldest, must end up closest in pool
	lda [.word 012345]

	# 50 instructions of filler (no jmp, no literals)
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da

	# Second literal -- newer, should end up after the first in pool
	lda [.word 054321]

	# 60 more instructions to push past the 110-word threshold
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da
	rinc da

	# After this instruction the force-flush triggers.
	# The pool has 2 literals; oldest (012345) must be first.
	jmp i [.word _exit]
