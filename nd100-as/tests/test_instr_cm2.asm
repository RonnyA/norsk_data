# FLAGS: -u
# CM2 is CM1 AD1, two's complement: 000600 (ND-100 Reference Manual
# ND-06.014.02, page 154, and the mnemonic table on page 246).
# The expected word is in the comment, in octal.
.text
copy cm2 sa da		// 146755  manual page 156, example 2
copy cm1 ad1 sa da	// 146755  the same word, spelled out
copy cm2 sd dd		// 146711
copy cm2 sx dt		// 146776
radd cm2 st db		// 146663  the same as RSUB ST DB
rsub st db		// 146663
radd cm2 cld sa dx	// 146757
