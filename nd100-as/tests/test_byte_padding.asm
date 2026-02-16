#
# test_byte_padding.asm - Odd byte followed by instruction must auto-pad
#
.text
.byte 0x41
halt
