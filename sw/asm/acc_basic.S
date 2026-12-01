/* acc_basic.S -- CPU-visible accelerator behaviour at instruction level.
 * Because the core is single-cycle, instruction n+1 executes exactly one
 * cycle after instruction n, so the documented 2-cycle latency is directly
 * observable:
 *   sw START   (edge t)       -> next lw STATUS sees BUSY=1, DONE=0
 *   a write in cycle t+1 sees BUSY; a status read in cycle t+1 shows
 *   BUSY, any read from cycle t+2 on shows DONE
 * Also: ID register, byte writes (sb) into A, ERR on write while BUSY,
 * ERR sticky through DONE and cleared by the next START, RAZ offsets,
 * sub-word loads (lb/lhu) from MMIO. */
#include "test_macros.S"
#define ACC 0x40000000
    .section .text.init, "ax"
    .globl _start
_start:
    li   s0, ACC

    /* ID and RAZ */
    lw   t0, 0x20(s0)            ; CHECK t0, 0xacc00202, 1
    lw   t0, 0x24(s0)            ; CHECK t0, 0, 2
    lw   t0, 0x00(s0)            ; CHECK t0, 0, 3            /* CTRL reads 0 */
    lhu  t0, 0x22(s0)            ; CHECK t0, 0xacc0, 4       /* sub-word MMIO load */
    lb   t0, 0x21(s0)            ; CHECK t0, 0x02, 5

    /* A = [[1,2],[3,4]], B = [[5,6],[7,8]]  ->  C = [[19,22],[43,50]] */
    li   t0, 0x04030201
    sw   t0, 0x08(s0)
    li   t0, 0x08070605
    sw   t0, 0x0c(s0)
    li   t1, 1
    sw   t1, 0x00(s0)            /* START */
    lw   t2, 0x04(s0)            ; CHECK t2, 0x1, 10         /* BUSY, one cycle after START */
    lw   t2, 0x04(s0)            ; CHECK t2, 0x2, 11         /* DONE by the next status read (>= t+2) */
    lw   t0, 0x10(s0)            ; CHECK t0, 19, 12
    lw   t0, 0x14(s0)            ; CHECK t0, 22, 13
    lw   t0, 0x18(s0)            ; CHECK t0, 43, 14
    lw   t0, 0x1c(s0)            ; CHECK t0, 50, 15

    /* byte writes: set A00 = -128, A11 = -128, others 0; B = all -128 */
    sw   zero, 0x08(s0)
    li   t0, -128
    sb   t0, 0x08(s0)            /* A00 */
    sb   t0, 0x0b(s0)            /* A11 */
    lw   t1, 0x08(s0)            ; CHECK t1, 0x80000080, 20
    li   t0, 0x80808080
    sw   t0, 0x0c(s0)
    li   t1, 1
    sw   t1, 0x00(s0)
    /* write A while BUSY: ignored, ERR set */
    sw   zero, 0x08(s0)
    lw   t2, 0x04(s0)            ; CHECK t2, 0x5, 21         /* cycle t+1: BUSY | ERR */
    lw   t1, 0x08(s0)            ; CHECK t1, 0x80000080, 22  /* write was ignored */
    lw   t0, 0x10(s0)            ; CHECK t0, 16384, 23       /* (-128)(-128) + 0 */
    lw   t0, 0x14(s0)            ; CHECK t0, 16384, 24
    lw   t0, 0x18(s0)            ; CHECK t0, 16384, 25
    lw   t0, 0x1c(s0)            ; CHECK t0, 16384, 26
    lw   t2, 0x04(s0)            ; CHECK t2, 0x6, 27         /* ERR is sticky */

    /* new START clears ERR; maximum positive result 2*(-128)^2 = 32768 */
    li   t0, 0x80808080
    sw   t0, 0x08(s0)
    li   t1, 1
    sw   t1, 0x00(s0)
poll:
    lw   t2, 0x04(s0)
    andi t3, t2, 2
    beqz t3, poll
    CHECK t2, 0x2, 30                                        /* DONE, ERR cleared */
    lw   t0, 0x10(s0)            ; CHECK t0, 32768, 31
    lw   t0, 0x1c(s0)            ; CHECK t0, 32768, 32

    /* START while BUSY -> ERR, the running product is unaffected */
    li   t0, 0x7f7f7f7f
    sw   t0, 0x08(s0)            /* A = all 127, B still all -128 */
    sw   t1, 0x00(s0)            /* START */
    sw   t1, 0x00(s0)            /* START again while BUSY */
    lw   t2, 0x04(s0)            ; CHECK t2, 0x5, 40         /* cycle t+1: BUSY | ERR */
    lw   t0, 0x10(s0)            ; CHECK t0, -32512, 41      /* most negative result */

    TEST_PASS
    TEST_FAIL_HANDLER
