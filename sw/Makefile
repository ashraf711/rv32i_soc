# =====================================================================
# sw/Makefile -- build test programs into ../tests/<name>/{imem,dmem}.hex
#
#   make            build every assembly test (asm/*.S) and C program (c/*.c)
#   make NAME       build one program, e.g. make isa_alu
#   make clean
#
# Requires a RISC-V GNU toolchain with rv32i/ilp32 multilib (libgcc):
#   CROSS=riscv64-unknown-elf-   (default; riscv32-unknown-elf- also works)
# Pre-built images are committed under ../tests, so the toolchain is only
# needed when programs are changed.
# =====================================================================
CROSS   ?= riscv64-unknown-elf-
CC      := $(CROSS)gcc
OBJDUMP := $(CROSS)objdump
PYTHON  ?= python3

ARCH    := -march=rv32i -mabi=ilp32
COMMON  := $(ARCH) -mno-relax -fno-pic -nostdlib -nostartfiles -ffreestanding -Iinclude
CFLAGS  := $(COMMON) -O2 -fno-builtin -Wall -Wextra -Werror -std=c11
ASFLAGS := $(COMMON)
LDFLAGS := -T common/link.ld -Wl,--no-relax -Wl,-Map,$$@.map
LIBS    := -lgcc

OUT     := ../tests
ASM     := $(basename $(notdir $(wildcard asm/*.S)))
CPROG   := $(basename $(notdir $(wildcard c/*.c)))

.PHONY: all clean $(ASM) $(CPROG)
all: $(ASM) $(CPROG)

# ---- assembly tests: self-contained, provide their own _start ----
$(ASM): %: $(OUT)/%/imem.hex
$(OUT)/%/imem.hex: asm/%.S include/test_macros.S common/link.ld
	@mkdir -p $(OUT)/$*
	$(CC) $(ASFLAGS) -T common/link.ld -Wl,--no-relax -o $(OUT)/$*/prog.elf $< $(LIBS)
	$(call finish,$*)

# ---- C programs: crt0 + minimal libc + program ----
$(CPROG): %: $(OUT)/%/imem.hex
c/fw_acc.c: include/acc_vectors.h
include/acc_vectors.h: ../model/acc_model.py
	$(PYTHON) ../model/acc_model.py --header $@ -n 24
$(OUT)/%/imem.hex: c/%.c common/crt0.S common/libc_min.c common/link.ld include/soc.h
	@mkdir -p $(OUT)/$*
	$(CC) $(CFLAGS) -T common/link.ld -Wl,--no-relax -o $(OUT)/$*/prog.elf \
	    common/crt0.S common/libc_min.c $< $(LIBS)
	$(call finish,$*)

# ---- ELF -> hex, disassembly, byte-order check against objdump ----
define finish
	$(OBJDUMP) -d -M no-aliases,numeric $(OUT)/$(1)/prog.elf > $(OUT)/$(1)/prog.dis
	$(PYTHON) ../scripts/elf2hex.py $(OUT)/$(1)/prog.elf $(OUT)/$(1)
	@first_dis=$$(awk '/^ +0:/{print $$2; exit}' $(OUT)/$(1)/prog.dis); \
	 first_hex=$$(head -1 $(OUT)/$(1)/imem.hex); \
	 if [ "$$first_dis" != "$$first_hex" ]; then \
	   echo "BYTE-ORDER CHECK FAILED for $(1): objdump=$$first_dis hex=$$first_hex"; exit 1; \
	 else echo "byte order OK ($(1): word0 = $$first_hex)"; fi
endef

clean:
	rm -rf $(addprefix $(OUT)/,$(ASM) $(CPROG))
