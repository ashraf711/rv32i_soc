/* =====================================================================
 * test_macros.S -- self-checking helpers for assembly tests.
 *
 * Register conventions inside tests: t6 = scratch for expected values,
 * gp = id of the current check (reported on failure). Tests must not
 * use gp or t6 for their own data.
 *
 *   CHECK  reg, expected, id   fail with id if reg != expected
 *   TEST_PASS                  TEST_STATUS = 1, ECALL
 *   fail handler               TEST_STATUS = 0xBAD00000 | id, ECALL
 * ===================================================================== */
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
