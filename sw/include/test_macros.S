/* test_macros.S -- self-checking helpers for assembly tests.
 * CHECK reg, expected, id fails with id; TEST_PASS writes TEST_STATUS = 1 and runs ECALL.
 * Tests must not use gp (check id) or t6 (scratch) for their own data. */
#define TEST_STATUS_ADDR 0x40001000

.macro CHECK reg, val, id
    li      gp, \id
    li      t6, \val
    bne     \reg, t6, test_fail
.endm

.macro TEST_PASS
    li      t0, TEST_STATUS_ADDR
    li      t1, 1
    sw      t1, 0(t0)
    ecall
.endm

.macro TEST_FAIL_HANDLER
test_fail:
    li      t0, TEST_STATUS_ADDR
    li      t1, 0xBAD00000
    or      t1, t1, gp
    sw      t1, 0(t0)
    ecall
.endm
