/* fw_acc.c -- accelerator regression and speedup measurement.
 * Runs every vector in include/acc_vectors.h on the accelerator and in software, then times
 * one 2x2 product both ways (CYCLE register) and logs the counts through TEST_VALUE.
 * main() returns 0 on success, else the failing check id. */
#include <stdint.h>
#include "soc.h"
#include "acc_vectors.h"

/* ---------------- software baseline ---------------- */
/* Signed 32-bit multiply by shift-and-add (the operation RV32I lacks). */
static int32_t mul_sw(int32_t a, int32_t b)
{
    uint32_t ua = (a < 0) ? (uint32_t)(-a) : (uint32_t)a;
    uint32_t ub = (b < 0) ? (uint32_t)(-b) : (uint32_t)b;
    uint32_t p = 0;
    while (ub) {
        if (ub & 1u) p += ua;
        ua <<= 1;
        ub >>= 1;
    }
    return ((a < 0) != (b < 0)) ? -(int32_t)p : (int32_t)p;
}

static void matmul_sw(const int8_t a[4], const int8_t b[4], int32_t c[4])
{
    for (int i = 0; i < 2; i++)
        for (int j = 0; j < 2; j++)
            c[2 * i + j] = mul_sw(a[2 * i], b[j]) + mul_sw(a[2 * i + 1], b[2 + j]);
}

/* ---------------- accelerator driver ---------------- */
static uint32_t pack4(const int8_t m[4])
{
    return (uint32_t)(uint8_t)m[0] | (uint32_t)(uint8_t)m[1] << 8 |
           (uint32_t)(uint8_t)m[2] << 16 | (uint32_t)(uint8_t)m[3] << 24;
}

/* Returns the final STATUS value (DONE expected, ERR not). */
static uint32_t matmul_acc(const int8_t a[4], const int8_t b[4], int32_t c[4])
{
    uint32_t st;
    ACC_A = pack4(a);
    ACC_B = pack4(b);
    ACC_CTRL = 1u;
    do { st = ACC_STATUS; } while (!(st & ACC_ST_DONE));
    for (int k = 0; k < 4; k++) c[k] = (int32_t)ACC_C(k);
    return st;
}

int main(void)
{
    int32_t c_sw[4], c_hw[4];

    puts_("fw_acc: start\n");
    if (ACC_ID != ACC_ID_VALUE) return 1;

    /* ---- functional regression ---- */
    for (int v = 0; v < ACC_N_VECTORS; v++) {
        const acc_vec_t *t = &acc_vectors[v];
        uint32_t st = matmul_acc(t->a, t->b, c_hw);
        if (st != ACC_ST_DONE) return 0x100 + v;          /* BUSY/ERR must be clear */
        matmul_sw(t->a, t->b, c_sw);
        for (int k = 0; k < 4; k++) {
            if (c_hw[k] != t->c[k]) return 0x200 + v;
            if (c_sw[k] != t->c[k]) return 0x300 + v;
        }
    }
    puts_("fw_acc: all vectors match the Python golden model\n");

    /* ---- timing: one 2x2 product, software vs accelerator ---- */
    const acc_vec_t *t = &acc_vectors[2];                  /* all -128: worst case for shift-add */
    uint32_t t0 = TEST_CYCLE;
    matmul_sw(t->a, t->b, c_sw);
    uint32_t t1 = TEST_CYCLE;
    matmul_acc(t->a, t->b, c_hw);
    uint32_t t2 = TEST_CYCLE;
    for (int k = 0; k < 4; k++)
        if (c_sw[k] != c_hw[k]) return 0x400;

    const acc_vec_t *r = &acc_vectors[ACC_N_VECTORS - 1];  /* a random vector */
    uint32_t t3 = TEST_CYCLE;
    matmul_sw(r->a, r->b, c_sw);
    uint32_t t4 = TEST_CYCLE;
    matmul_acc(r->a, r->b, c_hw);
    uint32_t t5 = TEST_CYCLE;

    puts_("fw_acc: cycles sw(-128 case), acc(-128 case), sw(random), acc(random):\n");
    put_value(t1 - t0);
    put_value(t2 - t1);
    put_value(t4 - t3);
    put_value(t5 - t4);
    puts_("fw_acc: done\n");
    return 0;
}
