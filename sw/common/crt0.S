/* crt0.S -- C start-up (spec sec. 9): set sp, clear .bss, call main, write TEST_STATUS, ECALL.
 * No gp setup: programs are linked with --no-relax. */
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
