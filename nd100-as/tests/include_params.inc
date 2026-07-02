# included by test_include.asm -- .set constants + expression eval
.set OVBASE_VPN, 44
.set OVSIZE, 12
.set OV_SHADOW0, 0174000 + OVBASE_VPN * 2
.set OV_SHADOW_END, OV_SHADOW0 + OVSIZE * 2
