#
# test_data_reloc.asm - .word with labels in .data generates relocations
#
.data
foo:
	.word 042
bar:
	.word foo
