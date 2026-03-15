#
# test_comm_common.asm - .comm emits N_UNDF|N_EXT with value=size
#
# .comm symbols are "common" / tentative definitions.
# The assembler must emit them as undefined external (type 0x0020)
# with value = requested size, so the linker can merge duplicates.
#
# .lcomm symbols are local BSS allocations and remain N_BSS (0x0004).
#
.text
.globl _main
_main:
	.word 0

.comm _cbuf, 10
.comm _cval, 1
.lcomm _lbuf, 5
