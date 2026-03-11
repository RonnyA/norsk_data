# FLAGS: -u
# Test * as PC-relative displacement (alias for .)
.text
lda *+2
sta i *+3
halt
halt
halt
jmp *-1
jmp *+0
