# FLAGS: -u
# Guard: shift forms without SHR.  Left counts, and right counts written
# as a negative number, on both sides of the sign of the six-bit count.
# These words must stay as they are.
.text
sht 0
sht 1
sht 31
shd 31
sha 31
sad 31
sht rot 31
shd zin 31
sha lin 31
sad rot 16
sha -1
sha -31
sht -31
shd rot -31
sad zin -31
sad lin -1
sha zin 0
sha 037
sha 0x1f
