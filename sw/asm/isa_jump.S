/* isa_jump.S -- JAL / JALR link values, rd = rs1 for JALR, bit-0 clearing,
 * negative offsets, link to x0 (plain jump), call/return. */
#include "test_macros.S"
    .section .text.init, "ax"
    .globl _start
_start:
    /* JAL: link = address of jal + 4 */
j1: jal  ra, t_j1
    j    test_fail
t_j1:
    lui  t0, %hi(j1 + 4)
    addi t0, t0, %lo(j1 + 4)
    li   gp, 1
    bne  ra, t0, test_fail

    /* JALR with odd target: bit 0 cleared, link written */
    lui  t1, %hi(t_j2)
    addi t1, t1, %lo(t_j2)
    addi t1, t1, 1                 /* odd address */
j2: jalr s0, 0(t1)
    j    test_fail
t_j2:
    lui  t0, %hi(j2 + 4)
    addi t0, t0, %lo(j2 + 4)
    li   gp, 2
    bne  s0, t0, test_fail

    /* JALR with rd == rs1: target uses the OLD rs1 value */
    lui  s1, %hi(t_j3 - 8)
    addi s1, s1, %lo(t_j3 - 8)
j3: jalr s1, 8(s1)
    j    test_fail
t_j3:
    lui  t0, %hi(j3 + 4)
    addi t0, t0, %lo(j3 + 4)
    li   gp, 3
    bne  s1, t0, test_fail

    /* JALR negative offset */
    lui  t1, %hi(t_j4 + 16)
    addi t1, t1, %lo(t_j4 + 16)
    jalr zero, -16(t1)             /* rd = x0: no link */
    j    test_fail
t_j4:
    CHECK zero, 0, 4

    /* backward JAL */
    j    fwd
back:
    li   s2, 0x1234
    j    after
fwd:
    j    back
after:
    CHECK s2, 0x1234, 5

    /* call / return through a function */
    li   a0, 20
    call add22
    CHECK a0, 42, 6
    li   a0, -50
    call add22
    CHECK a0, -28, 7

    TEST_PASS
    TEST_FAIL_HANDLER

add22:
    addi a0, a0, 22
    ret
