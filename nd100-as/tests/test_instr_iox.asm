# FLAGS: -u
# Test I/O and interrupt instructions
.text
iox 0100
irw 0120 dd
irr 0130 da
tra pans
trr sts
mcl opr
