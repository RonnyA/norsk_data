# Verify .include pulls in a sibling file's .set constants and that
# expressions over them evaluate at assembly time.
.include "include_params.inc"
.text
_incmain:
	lda [.word OV_SHADOW0 ]
	.word OVBASE_VPN
	.word OVSIZE
	.word OV_SHADOW0
	.word OV_SHADOW_END
	jmp _incmain
