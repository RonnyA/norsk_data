# FLAGS: -u
# Test delay/literal pool mechanism (jmp i [.word ...])
.text
foo:
jmp i [.word foo]
jpl i [.word bar]
bar:
halt
