/* f_illegal_csr.S -- fault injection: CSR instruction (Zicsr excluded): csrrw x0, mscratch, x0.
 * Expected: halt with cause 2; TEST_STATUS never written; the faulting instruction must not commit. */
    .section .text.init, "ax"
    .globl _start
_start:
    li   a0, 0x5a5a5a5a          /* committed before the fault */
    li   t2, 0x00010000
    sw   a0, 0(t2)
    .word 0x34001073
    /* never reached */
    li   a0, 0xdeadbeef
    li   t0, 0x40001000
    sw   a0, 0(t0)
    ecall
