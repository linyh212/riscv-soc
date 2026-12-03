.section .text.init
.global _start
_start:
    csrw mie, zero
    csrw mip, zero
    li sp, 0x000FFFF0
    call boot_main
    lw t1, 0(zero)
    li t2, 0x0500006f
    nop
    nop
    beq t1, t2, 1f
    li t0, 0x00000000
    jr t0
1:
    li t0, 0x80000000
    jr t0
