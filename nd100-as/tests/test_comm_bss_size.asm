#
# test_comm_bss_size.asm - .comm must NOT contribute to BSS size
#
# Only .lcomm allocations should appear in the a_bss header field.
# .comm symbols are resolved by the linker, not the assembler.
#
.text
.globl _main
_main:
	.word 0

.lcomm _local1, 3
.comm _common1, 100
.lcomm _local2, 7
