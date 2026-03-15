#
# test_comm_globl.asm - .globl before .comm should still be common
#
# If .globl is declared before .comm for the same symbol,
# the result must still be N_UNDF|N_EXT with value=size.
# The .globl merely sets SYM_GLOBAL which .comm also sets.
#
.text
.globl _start
_start:
	.word 0

.globl _gbuf
.comm _gbuf, 20
