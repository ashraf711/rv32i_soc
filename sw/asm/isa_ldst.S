/* isa_ldst.S -- byte/halfword/word loads and stores in every legal lane,
 * sign/zero extension, byte-enable isolation of neighbouring bytes,
 * negative offsets, and loads into x0. */
#include "test_macros.S"
    .section .text.init, "ax"
    .globl _start
_start:
    li   s0, 0x00010100          /* scratch area in DMEM */

    /* ---------- word store / load ---------- */
    li   t0, 0x80ff017f
    sw   t0, 0(s0)
    lw   t1, 0(s0)               ; CHECK t1, 0x80ff017f, 1

    /* ---------- byte loads, all lanes (memory bytes: 7f 01 ff 80) ---------- */
    lb   t1, 0(s0)               ; CHECK t1, 0x0000007f, 2
    lb   t1, 1(s0)               ; CHECK t1, 0x00000001, 3
    lb   t1, 2(s0)               ; CHECK t1, 0xffffffff, 4
    lb   t1, 3(s0)               ; CHECK t1, 0xffffff80, 5
    lbu  t1, 2(s0)               ; CHECK t1, 0x000000ff, 6
    lbu  t1, 3(s0)               ; CHECK t1, 0x00000080, 7

    /* ---------- halfword loads (halves: 0x017f, 0x80ff) ---------- */
    lh   t1, 0(s0)               ; CHECK t1, 0x0000017f, 8
    lh   t1, 2(s0)               ; CHECK t1, 0xffff80ff, 9
    lhu  t1, 2(s0)               ; CHECK t1, 0x000080ff, 10

    /* ---------- byte stores only touch their lane ---------- */
    li   t0, 0x11223344
    sw   t0, 4(s0)
    li   t2, 0xaabbccdd          /* only the low byte 0xdd is stored */
    sb   t2, 4(s0)
    lw   t1, 4(s0)               ; CHECK t1, 0x112233dd, 11
    sb   t2, 5(s0)
    lw   t1, 4(s0)               ; CHECK t1, 0x1122dddd, 12
    sb   t2, 6(s0)
    sb   t2, 7(s0)
    lw   t1, 4(s0)               ; CHECK t1, 0xdddddddd, 13

    /* ---------- halfword stores ---------- */
    sw   t0, 8(s0)
    sh   t2, 8(s0)               /* low half 0xccdd */
    lw   t1, 8(s0)               ; CHECK t1, 0x1122ccdd, 14
    sh   t2, 10(s0)
    lw   t1, 8(s0)               ; CHECK t1, 0xccddccdd, 15

    /* ---------- neighbouring words untouched ---------- */
    lw   t1, 0(s0)               ; CHECK t1, 0x80ff017f, 16

    /* ---------- negative offsets ---------- */
    addi s1, s0, 16
    sw   t0, -4(s1)              /* address s0 + 12 */
    lw   t1, 12(s0)              ; CHECK t1, 0x11223344, 17
    lh   t1, -2(s1)              ; CHECK t1, 0x00001122, 18
    lb   t1, -1(s1)              ; CHECK t1, 0x00000011, 19

    /* ---------- load into x0: access happens, x0 stays 0 ---------- */
    lw   zero, 0(s0)             ; CHECK zero, 0, 20

    /* ---------- last and first word of DMEM ---------- */
    li   s2, 0x00010ffc
    li   t0, 0xdeadbeef
    sw   t0, 0(s2)
    lw   t1, 0(s2)               ; CHECK t1, 0xdeadbeef, 21
    li   s3, 0x00010000
    sw   t0, 0(s3)
    lhu  t1, 2(s3)               ; CHECK t1, 0x0000dead, 22

    /* ---------- store then load back-to-back with dependent address ---------- */
    li   t0, 0x00010200
    sw   t0, 0(t0)               /* store its own address */
    lw   t1, 0(t0)
    lw   t2, 0(t1)               /* pointer chase */
    CHECK t2, 0x00010200, 23

    TEST_PASS
    TEST_FAIL_HANDLER
