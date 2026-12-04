# FLAGS: -u
# .entry with a quoted name, a symbol in the data segment and the
# directive after the definition.  Data follows text, so a_entry must
# be 2 (text words) + 1 = 3.
.text
	lda 1
	exit
.data
	.word 7
"5MAIN":
	.word 8
.entry "5MAIN"
