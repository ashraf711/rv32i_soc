/* isa_alu.S -- OP and OP-IMM instructions, including corner cases.
 * Every expected value is hand-computed (see comments). */
#include "test_macros.S"
    .section .text.init, "ax"
    .globl _start
_start:
    /* ---------- ADD / ADDI / SUB ---------- */
    li   a0, 0x7fffffff
    addi a1, a0, 1               ; CHECK a1, 0x80000000, 1   /* signed overflow wraps */
    li   a2, -1
    add  a3, a2, a2              ; CHECK a3, 0xfffffffe, 2
    addi a4, zero, -2048         ; CHECK a4, 0xfffff800, 3
    addi a4, a4, 2047            ; CHECK a4, 0xffffffff, 4
    sub  a5, zero, a0            ; CHECK a5, 0x80000001, 5
    li   s0, 0x80000000
    sub  a5, s0, a2              ; CHECK a5, 0x80000001, 6   /* INT_MIN - (-1) */
    sub  a5, a2, a2              ; CHECK a5, 0, 7

    /* ---------- SLT / SLTI / SLTU / SLTIU ---------- */
    slt  t0, s0, a0              ; CHECK t0, 1, 10           /* INT_MIN < INT_MAX */
    slt  t0, a0, s0              ; CHECK t0, 0, 11
    sltu t0, s0, a0              ; CHECK t0, 0, 12           /* 0x8000_0000 > 0x7fff_ffff unsigned */
    sltu t0, zero, a2            ; CHECK t0, 1, 13
    slti t0, a2, 0               ; CHECK t0, 1, 14           /* -1 < 0 */
    slti t0, zero, -1            ; CHECK t0, 0, 15
    sltiu t0, zero, 1            ; CHECK t0, 1, 16           /* seqz idiom */
    sltiu t0, a0, 1              ; CHECK t0, 0, 17
    sltiu t0, a0, -1             ; CHECK t0, 1, 18           /* imm sign-extended to 0xffffffff, unsigned compare */
    sltiu t0, a2, -1             ; CHECK t0, 0, 19           /* 0xffffffff < 0xffffffff false */
    slt  t0, a2, a2              ; CHECK t0, 0, 20

    /* ---------- logic ---------- */
    li   s1, 0xff00ff00
    li   s2, 0x0ff00ff0
    xor  t0, s1, s2              ; CHECK t0, 0xf0f0f0f0, 30
    or   t0, s1, s2              ; CHECK t0, 0xfff0fff0, 31
    and  t0, s1, s2              ; CHECK t0, 0x0f000f00, 32
    xori t0, s1, -1              ; CHECK t0, 0x00ff00ff, 33  /* not */
    ori  t0, zero, 0x7ff         ; CHECK t0, 0x000007ff, 34
    andi t0, s1, -256            ; CHECK t0, 0xff00ff00, 35  /* imm 0xffffff00 */
    andi t0, s1, 0x0ff           ; CHECK t0, 0, 36

    /* ---------- shifts: amount uses only [4:0] ---------- */
    li   s3, 1
    sll  t0, s3, a2              ; CHECK t0, 0x80000000, 40  /* rs2 = -1 -> 31 */
    li   s4, 33
    sll  t0, s3, s4              ; CHECK t0, 0x00000002, 41  /* 33 -> 1 */
    srl  t0, s0, a2              ; CHECK t0, 0x00000001, 42
    sra  t0, s0, a2              ; CHECK t0, 0xffffffff, 43
    sra  t0, a0, s4              ; CHECK t0, 0x3fffffff, 44
    slli t0, s3, 31              ; CHECK t0, 0x80000000, 45
    srli t0, s1, 4               ; CHECK t0, 0x0ff00ff0, 46
    srai t0, s1, 4               ; CHECK t0, 0xfff00ff0, 47
    srai t0, s1, 0               ; CHECK t0, 0xff00ff00, 48
    li   s5, 0x00000020
    srl  t0, s1, s5              ; CHECK t0, 0xff00ff00, 49  /* 32 -> 0 */

    /* ---------- LUI / AUIPC ---------- */
    lui  t0, 0xfffff             ; CHECK t0, 0xfffff000, 50
    lui  t0, 0                   ; CHECK t0, 0, 51
here:
    auipc t1, 0                  /* AUIPC uses its own address */
    lui   t4, %hi(here)
    addi  t4, t4, %lo(here)
    bne   t1, t4, auipc_bad
here2:
    auipc t1, 1                  /* pc + 0x1000 */
    lui   t4, %hi(here2 + 0x1000)
    addi  t4, t4, %lo(here2 + 0x1000)
    bne   t1, t4, auipc_bad
    j     done
auipc_bad:
    li   gp, 52
    j    test_fail
done:
    TEST_PASS
    TEST_FAIL_HANDLER
