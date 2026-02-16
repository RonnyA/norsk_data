#
# test_set_comm.asm - Symbol directives
#
.set CONST, 42
.globl main
.text
main: .word CONST
.comm buffer, 10
.lcomm scratch, 5
