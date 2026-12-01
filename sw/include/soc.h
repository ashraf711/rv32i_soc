/* =====================================================================
 * soc.h -- register map and helpers for C firmware (spec v1.1)
 * ===================================================================== */
#ifndef SOC_H
#define SOC_H
#include <stdint.h>

#define REG32(a) (*(volatile uint32_t *)(a))

/* Accelerator (Table 5) */
#define ACC_BASE     0x40000000u
#define ACC_CTRL     REG32(ACC_BASE + 0x00)
#define ACC_STATUS   REG32(ACC_BASE + 0x04)
#define ACC_A        REG32(ACC_BASE + 0x08)
#define ACC_B        REG32(ACC_BASE + 0x0C)
#define ACC_C(i)     REG32(ACC_BASE + 0x10 + 4u * (i))   /* i = 2*row + col */
#define ACC_ID       REG32(ACC_BASE + 0x20)
#define ACC_ID_VALUE 0xACC00202u
#define ACC_A_BYTE(n) (*(volatile uint8_t *)(ACC_BASE + 0x08 + (n)))
#define ACC_ST_BUSY  (1u << 0)
#define ACC_ST_DONE  (1u << 1)
#define ACC_ST_ERR   (1u << 2)

/* Simulation test device (sec. 8) */
#define TEST_BASE    0x40001000u
#define TEST_STATUS  REG32(TEST_BASE + 0x00)
#define TEST_CYCLE   REG32(TEST_BASE + 0x04)
#define TEST_CONSOLE REG32(TEST_BASE + 0x08)
#define TEST_VALUE   REG32(TEST_BASE + 0x0C)

static inline void putc_(char c) { TEST_CONSOLE = (uint32_t)(uint8_t)c; }
static inline void puts_(const char *s) { while (*s) putc_(*s++); }
static inline void put_value(uint32_t v) { TEST_VALUE = v; }

#endif
