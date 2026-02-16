#
# test_word_reloc.asm - .word with labels generates relocations
#
.text
halt
foo: .word 0x1234
bar: .word foo
.word bar
.word .
