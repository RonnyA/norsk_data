#
# test_data_segment.asm - .text vs .data segment placement
#
.text
halt
.word 0x1111

.data
.word 0x2222
.word 0x3333
