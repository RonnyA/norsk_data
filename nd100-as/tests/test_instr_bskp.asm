# FLAGS: -u
# Test bit skip/set instructions
# Bit number is in bits 3-6, so value must be pre-shifted (N*8)
.text
bskp zro 050
bskp one 030
bset zro 070
bsta 010
blda 040
