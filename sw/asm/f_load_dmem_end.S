/* f_load_dmem_end.S -- fault injection: LW from 0x00011000 (first word past DMEM).
 * Expected: halt with cause 5; TEST_STATUS never written.
 * The instructions before the fault must commit; the faulting one must
 * not (checked by trace comparison against the ISS). */
    .section .text.init, "ax"
    .globl _start
_start:
    li   a0, 0x5a5a5a5a          /* committed before the fault */
    li   t2, 0x00010000
    sw   a0, 0(t2)
    li t0, 0x00011000
    lw a1, 0(t0)
    /* never reached */
    li   a0, 0xdeadbeef
    li   t0, 0x40001000
    sw   a0, 0(t0)
    ecall
