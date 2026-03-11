# FLAGS: -u
# Test EA-class memory reference instructions and addressing modes
.text
stz 0
sta 1
lda -1
lda ,b 2
lda i 3
lda i ,b 4
lda ,x 5
std ,b 010
ldd ,b 012
jmp 0
