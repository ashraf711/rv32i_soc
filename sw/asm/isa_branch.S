/* isa_branch.S -- all six branches, taken and not taken, signed vs unsigned
 * disagreement, backward loop, and a NOT-taken branch whose target is
 * misaligned (must not fault). */
#include "test_macros.S"

/* BR_T: branch must be taken; BR_N: must fall through */
.macro BR_T op, r1, r2, id
    li   gp, \id
    \op  \r1, \r2, 1f
    j    test_fail
1:
.endm
.macro BR_N op, r1, r2, id
    li   gp, \id
    \op  \r1, \r2, test_fail
.endm

    .section .text.init, "ax"
    .globl _start
_start:
    li   s0, 0x80000000      /* INT_MIN   */
    li   s1, 0x7fffffff      /* INT_MAX   */
    li   s2, -1
    li   s3, 1
    li   s4, 1

    BR_T beq,  s3, s4, 1
    BR_N beq,  s3, s2, 2
    BR_T bne,  s3, s2, 3
    BR_N bne,  s3, s4, 4
    BR_T blt,  s0, s1, 5     /* INT_MIN < INT_MAX signed */
    BR_N blt,  s1, s0, 6
    BR_T blt,  s2, s3, 7     /* -1 < 1 signed */
    BR_N blt,  s3, s4, 8     /* equal */
    BR_T bge,  s1, s0, 9
    BR_T bge,  s3, s4, 10    /* equal -> taken */
    BR_N bge,  s2, s3, 11
    BR_T bltu, s3, s2, 12    /* 1 < 0xffffffff unsigned */
    BR_N bltu, s2, s3, 13
    BR_N bltu, s3, s4, 14
    BR_T bgeu, s2, s3, 15
    BR_T bgeu, s0, s1, 16    /* 0x80000000 >= 0x7fffffff unsigned */
    BR_N bgeu, zero, s3, 17
    BR_T bgeu, zero, zero, 18

    /* backward branch loop: sum 1..10 = 55 */
    li   t0, 0
    li   t1, 10
loop:
    add  t0, t0, t1
    addi t1, t1, -1
    bnez t1, loop
    CHECK t0, 55, 20

    /* not-taken branch with a misaligned target (offset +6): no fault.
       Encoding: beq x0, s3, +6  (x0 != 1, never taken)
       imm=6 -> imm[4:1]=0011, imm[11]=0, imm[10:5]=0, imm[12]=0
       = 0x01300363 */
    li   gp, 21
    .insn 4, 0x01300363
    CHECK zero, 0, 22

    TEST_PASS
    TEST_FAIL_HANDLER
