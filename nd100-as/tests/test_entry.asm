# FLAGS: -u
# .entry: the start address of the program.  The symbol is defined
# after the directive.  a_entry in the header must be 3, and the symbol
# table must hold an entry of type 0x2a (N_MAIN) named main, value 3.
.text
	.word 0
	.word 0
	.entry main
	.globl main
	.word 0
main:	lda 1
	exit
