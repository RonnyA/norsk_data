# FLAGS: -u
# The BOP group BANC, BAND, BORC, BORA. Each word below is the one the
# real MAC assembler wrote for "BANC 5" and so on (nd-lang oracle, real
# MAC under SINTRAN on nd100x, 2026-12-11). BANC is 177000 and BAND is
# 177200, as the ND-100 Reference Manual ND-06.014.02 says (pages 240
# and 246). The table had banc at 177200, so banc gave the word of band.
.text
banc 0 da		// 177005
band 0 da		// 177205
borc 0 da		// 177405
bora 0 da		// 177605
