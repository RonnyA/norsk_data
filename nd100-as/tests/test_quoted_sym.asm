# FLAGS: -u
# A symbol name in double quotes.  This is how a name is written that
# starts with a digit, like the names of ND's runtime library (5INIT).
# The name goes into the object file without the quotes.
.text
.globl "5ENTR"
"5ENTR":
	jpl i ptr
	jpl i [.word "5LEAV"]
	saa "9K"
	lda "5ENTR"
	jmp "7END"
ptr:	.word "5INIT"
	.word "5ENTR"
	.word "5INIT" + 2
	.word 5, 05, 0x5
.set "9K", 7
.comm "7BUF", 4
"lda":	.word "lda"
plain:	.word plain
	.word "plain"
"7END":
	.ascii "5INIT"
.data
"3DAT":	.word "3DAT"
