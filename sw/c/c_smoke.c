/* =====================================================================
 * c_smoke.c -- compiler-generated code on the core (no accelerator).
 * Exercises what hand-written assembly tests miss: function calls with
 * stack frames, recursion, a switch compiled to a jump table and a CRC
 * lookup table (both in .rodata, i.e. DMEM, per the linker script),
 * function pointers, struct
 * copies (memcpy), byte/halfword arrays, signed/unsigned division by
 * shifts, and .data/.bss initialisation.
 * Self-checking; also runs on the Python ISS for trace comparison.
 * ===================================================================== */
#include <stdint.h>
#include "soc.h"

static volatile int32_t sink;
static uint32_t bss_counter;            /* must start at 0 (crt0 clears .bss) */
static int16_t data_table[6] = {-3, 1000, -32768, 32767, 0, 7};   /* .data */
static volatile int runtime_seed = 3;   /* defeats constant folding */
/* constant table: must live in .rodata (DMEM) and be read with loads */
static const uint32_t crc_lut[16] = {
  0x00000000u, 0x1db71064u, 0x3b6e20c8u, 0x26d930acu, 0x76dc4190u, 0x6b6b51f4u,
  0x4db26158u, 0x5005713cu, 0xedb88320u, 0xf00f9344u, 0xd6d6a3e8u, 0xcb61b38cu,
  0x9b64c2b0u, 0x86d3d2d4u, 0xa00ae278u, 0xbdbdf21cu};

/* nibble-wise CRC-32 (reflected, poly 0xEDB88320) using the table */
__attribute__((noinline)) static uint32_t crc32_nibble(const uint8_t *p, int n)
{
    uint32_t c = 0xFFFFFFFFu;
    for (int i = 0; i < n; i++) {
        c = crc_lut[(c ^ p[i]) & 0xF] ^ (c >> 4);
        c = crc_lut[(c ^ (p[i] >> 4)) & 0xF] ^ (c >> 4);
    }
    return ~c;
}

static uint32_t fib(uint32_t n) { return n < 2 ? n : fib(n - 1) + fib(n - 2); }

__attribute__((noinline)) static int classify(int x)
{
    switch (x) {                         /* dense switch -> jump table in .rodata */
    case 0: return 11;
    case 1: return 23;
    case 2: return 37;
    case 3: return 41;
    case 4: return 59;
    case 5: return 67;
    case 6: return 73;
    case 7: return 89;
    default: return -1;
    }
}

static int32_t op_add(int32_t a, int32_t b) { return a + b; }
static int32_t op_sub(int32_t a, int32_t b) { return a - b; }
static int32_t op_xor(int32_t a, int32_t b) { return a ^ b; }

typedef struct { int32_t a; int8_t b; uint16_t c; int32_t d[3]; } rec_t;

static void bubble(uint8_t *v, int n)
{
    for (int i = 0; i < n - 1; i++)
        for (int j = 0; j < n - 1 - i; j++)
            if (v[j] > v[j + 1]) { uint8_t t = v[j]; v[j] = v[j + 1]; v[j + 1] = t; }
}

int main(void)
{
    if (bss_counter != 0) return 1;
    if (fib(15) != 610) return 2;

    int sum = 0;
    int base = runtime_seed - 4;         /* = -1 at run time */
    for (int i = base; i < base + 10; i++) sum += classify(i);
    if (sum != 11 + 23 + 37 + 41 + 59 + 67 + 73 + 89 - 2) return 3;

    int32_t (*ops[3])(int32_t, int32_t) = {op_add, op_sub, op_xor};
    int32_t acc = 100;
    for (int i = 0; i < 9; i++) acc = ops[i % 3](acc, i);
    /* hand trace: 100+0=100, 100-1=99, 99^2=97, 97+3=100, 100-4=96, 96^5=101,
                   101+6=107, 107-7=100, 100^8=108 */
    if (acc != 108) return 4;

    rec_t r1 = {-5, -7, 0xBEEF, {1, -2, 3}}, r2;
    r2 = r1;                             /* struct copy */
    sink = r2.a;
    if (r2.a != -5 || r2.b != -7 || r2.c != 0xBEEF || r2.d[1] != -2) return 5;

    uint8_t v[8] = {200, 3, 77, 0, 255, 128, 9, 9};
    bubble(v, 8);
    const uint8_t sorted[8] = {0, 3, 9, 9, 77, 128, 200, 255};
    for (int i = 0; i < 8; i++) if (v[i] != sorted[i]) return 6;

    int32_t s = 0;
    for (int i = 0; i < 6; i++) s += data_table[i];
    if (s != -3 + 1000 - 32768 + 32767 + 0 + 7) return 7;
    data_table[2] = 5;                   /* .data is writable */
    if (data_table[2] != 5) return 8;

    int32_t neg = -1001;
    if ((neg >> 3) != -126) return 9;    /* arithmetic shift: floor(-1001/8) */
    if (((uint32_t)neg >> 28) != 0xF) return 10;

    /* CRC-32 of "123456789" is the standard check value 0xCBF43926 */
    const uint8_t msg[9] = {'1', '2', '3', '4', '5', '6', '7', '8', '9'};
    if (crc32_nibble(msg, 9) != 0xCBF43926u) return 12;

    bss_counter += 3;
    if (bss_counter != 3) return 11;
    return 0;
}
