/* link.ld -- linker script (spec Table 2, sec. 9).
 * IMEM is fetch-only, so all loaded data (.rodata, .data, .bss, stack) lives in DMEM. */
OUTPUT_ARCH("riscv")
ENTRY(_start)

MEMORY
{
  IMEM (rx)  : ORIGIN = 0x00000000, LENGTH = 4K
  DMEM (rw)  : ORIGIN = 0x00010000, LENGTH = 4K
}

__stack_top = ORIGIN(DMEM) + LENGTH(DMEM);   /* 0x00011000 */

SECTIONS
{
  .text : {
    KEEP(*(.text.init))
    *(.text .text.*)
  } > IMEM

  .rodata : ALIGN(4) {
    *(.rodata .rodata.* .srodata .srodata.*)
  } > DMEM

  .data : ALIGN(4) {
    *(.data .data.* .sdata .sdata.*)
  } > DMEM

  .bss (NOLOAD) : ALIGN(4) {
    __bss_start = .;
    *(.bss .bss.* .sbss .sbss.* COMMON)
    . = ALIGN(4);
    __bss_end = .;
  } > DMEM

  /* Keep at least 1 KiB for the stack */
  ASSERT(__bss_end <= __stack_top - 1024, "DMEM overflow: data + 1 KiB stack exceed 4 KiB")

  /DISCARD/ : { *(.comment) *(.riscv.attributes) *(.note*) *(.eh_frame*) }
}
