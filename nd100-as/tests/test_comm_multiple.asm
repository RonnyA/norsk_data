#
# test_comm_multiple.asm - Multiple .comm symbols
#
# Each .comm symbol should be independent with its own size.
# None should contribute to BSS.
#
.text
.globl _main
_main:
	.word 0

.comm _buf1, 10
.comm _buf2, 20
.comm _buf3, 5
.lcomm _scratch, 4
