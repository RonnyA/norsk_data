# FLAGS: -u
# Shift right written with SHR.  SHR is 000200 and the count is taken
# off it (ND-100 Reference Manual ND-06.014.02, pages 147-149 and 240),
# so bit 6 of the word is set and bits 5-0 hold the negative count.
# The expected word is in the comment, in octal.
.text
sad shr 16		// 154760  SAD SHR 20, the word of PLANC-100
sha shr 3		// 154575  manual page 149
shd zin shr 2		// 156376  manual page 149, example 4
sht shr 1		// 154177
shd shr 1		// 154377
sha shr 1		// 154577
sad shr 1		// 154777
sht shr 31		// 154141
shd shr 31		// 154341
sha shr 31		// 154541
sad shr 31		// 154741
sha shr 15		// 154561
sha shr 17		// 154557
sht rot shr 4		// 155174
sha rot shr 31		// 155541
sht zin shr 7		// 156171
sha zin shr 8		// 156570
sad zin shr 10		// 156766
sad zin shr 1		// 156777
sht lin shr 1		// 157177
sad lin shr 1		// 157777
sha shr 0		// 154400  no shift, no bit 6
sha shr 020		// 154560  an octal count
