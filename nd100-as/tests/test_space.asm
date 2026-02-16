#
# test_space.asm - .space directive
#
.data
.word 0xAAAA
.space 3
.word 0xBBBB
.space 2, 0xFFFF
.word 0xCCCC
