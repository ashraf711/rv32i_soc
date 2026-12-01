/* isa_misc.S -- x0 hardwiring, FENCE variants as no-ops, HINT encodings,
 * every register x1..x31 writable and independent. */
#include "test_macros.S"
    .section .text.init, "ax"
    .globl _start
_start:
    /* writes to x0 are discarded */
    addi zero, zero, 5
    lui  zero, 0xfffff
    li   t0, 0x12345678
    add  zero, t0, t0
    CHECK zero, 0, 1
    jal  zero, 1f                   /* link to x0 */
1:  CHECK zero, 0, 2

    /* FENCE variants and a FENCE with nonzero reserved fields: no-ops */
    fence
    fence rw, rw
    fence.tso
    .insn 4, 0x8330000f             /* FENCE.TSO encoding */
    .insn 4, 0x0ff5048f             /* FENCE with rd = x9, rs1 = x10 (reserved, ignored) */
    li   s1, 77
    CHECK s1, 77, 3
    /* x9 must not have been written by the FENCE */
    li   s1, 0
    .insn 4, 0x0ff0048f             /* fence, rd = x9 */
    CHECK s1, 0, 4

    /* write a unique value to every register except gp(x3), t6(x31) */
    li x1, 0x01; li x2, 0x02; li x4, 0x04; li x5, 0x05; li x6, 0x06
    li x7, 0x07; li x8, 0x08; li x9, 0x09; li x10, 0x0a; li x11, 0x0b
    li x12, 0x0c; li x13, 0x0d; li x14, 0x0e; li x15, 0x0f; li x16, 0x10
    li x17, 0x11; li x18, 0x12; li x19, 0x13; li x20, 0x14; li x21, 0x15
    li x22, 0x16; li x23, 0x17; li x24, 0x18; li x25, 0x19; li x26, 0x1a
    li x27, 0x1b; li x28, 0x1c; li x29, 0x1d; li x30, 0x1e
    CHECK x1, 0x01, 10;  CHECK x2, 0x02, 11;  CHECK x4, 0x04, 12
    CHECK x5, 0x05, 13;  CHECK x6, 0x06, 14;  CHECK x7, 0x07, 15
    CHECK x8, 0x08, 16;  CHECK x9, 0x09, 17;  CHECK x10, 0x0a, 18
    CHECK x11, 0x0b, 19; CHECK x12, 0x0c, 20; CHECK x13, 0x0d, 21
    CHECK x14, 0x0e, 22; CHECK x15, 0x0f, 23; CHECK x16, 0x10, 24
    CHECK x17, 0x11, 25; CHECK x18, 0x12, 26; CHECK x19, 0x13, 27
    CHECK x20, 0x14, 28; CHECK x21, 0x15, 29; CHECK x22, 0x16, 30
    CHECK x23, 0x17, 31; CHECK x24, 0x18, 32; CHECK x25, 0x19, 33
    CHECK x26, 0x1a, 34; CHECK x27, 0x1b, 35; CHECK x28, 0x1c, 36
    CHECK x29, 0x1d, 37; CHECK x30, 0x1e, 38

    /* source and destination the same register */
    li   a0, 7
    add  a0, a0, a0
    CHECK a0, 14, 40
    slli a0, a0, 2
    CHECK a0, 56, 41

    TEST_PASS
    TEST_FAIL_HANDLER
