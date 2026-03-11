# FLAGS: -u
#
# test_extern_addend.asm - relocation with UNDEF external + constant addend
#
# Bug: [.word _ext+N] where _ext is undefined external must create
# a UNDEXT relocation referencing _ext with the addend N in the text word.
# Previously the assembler lost the symbol pointer, creating a wrong
# relocation referencing an unrelated symbol.
#
# Note: [.word X] inline literals are flushed by delay_reload() after
# JMP instructions. Each group needs a JMP to trigger the flush.
#
.text
.globl _foo
_foo:
	copy sl da
	jpl i [.word csav ]
	.word 076
	jmp L1
L1:
	lda i [.word _ext]
	jmp L2
L2:
	lda i [.word _ext+01]
	jmp L3
L3:
	lda i [.word _ext+02]
	jmp L4
L4:
	ldx [.word _ext+03]
	jmp L5
L5:
	lda i [.word _ext+05]
	jmp i [.word cret ]
.data
_localvar:
	.word 042
