# FLAGS: -u
#
# test_globl_unreferenced.asm - Unreferenced .globl should not emit UNDF|EXT
#
# PDP-11 as only emits undefined externals for symbols that are actually
# referenced in code. A bare .globl with no reference should emit as
# type 0x0000 (local undefined) which the linker ignores.
#
# _used is referenced in .word, so it must be UNDF|EXT (0x0020).
# _unused is only declared .globl, never referenced -- type 0x0000.
#
.text
.globl _main
_main:
	.word _used

.globl _used
.globl _unused
