/* =====================================================================
 * crt0.S -- C runtime start-up for the RV32I SoC (spec v1.1 sec. 9)
 *   sp = 0x0001_1000, zero .bss, call main(),
 *   TEST_STATUS = (ret == 0) ? 1 : (0x8000_0000 | ret), then ECALL.
 * No gp setup: programs are linked with --no-relax, so gp is unused.
 * ===================================================================== */
    .section .text.init, "ax"
    .globl _start
_start:
    li      sp, 0x00011000
    la      t0, __bss_start
    la      t1, __bss_end
1:  bgeu    t0, t1, 2f
    sw      zero, 0(t0)
    addi    t0, t0, 4
    j       1b
2:  call    main
    li      t0, 0x40001000          /* TEST_STATUS */
    li      t1, 1
    beqz    a0, 3f
    li      t1, 0x80000000
    or      t1, t1, a0
3:  sw      t1, 0(t0)
    ecall
4:  j       4b                      /* not reached: ECALL halts the core */
