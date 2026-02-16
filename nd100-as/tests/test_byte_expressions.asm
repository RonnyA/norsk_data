#
# test_byte_expressions.asm - .byte with arithmetic expressions
#
.data
.byte 1+1
.byte 0xFF & 0x0F
.byte 'A+1
.byte 256-1
