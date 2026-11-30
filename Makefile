# =====================================================================
# RV32I SoC -- simulation and lint
#
#   make sim  TB=tb_alu                 # VCS (default simulator)
#   make sim  TB=tb_alu SIM=iverilog    # Icarus Verilog pre-check
#   make sim  TB=tb_alu SEED=42 WAVES=1 # other seed, dump VCD
#   make regress [SIM=...] [SEED=...]   # all unit tests -> reports/sim/summary.txt
#   make lint                           # Verilator -Wall on all RTL
#   make clean
# =====================================================================

SIM   ?= vcs
TB    ?= tb_alu
SEED  ?= 1
WAVES ?= 0

PKG := rtl/rv32i_pkg.sv

# RTL needed by each testbench (package is always first)
RTL_tb_alu            := rtl/rv32i_alu.sv
RTL_tb_imm_gen        := rtl/rv32i_imm_gen.sv
RTL_tb_branch_cmp     := rtl/rv32i_branch_cmp.sv
RTL_tb_regfile        := rtl/rv32i_regfile.sv
RTL_tb_regfile_noreset:= rtl/rv32i_regfile.sv

# tb_regfile_noreset is tb_regfile compiled with RF_NO_RESET
TBSRC_tb_regfile_noreset := tb/tb_regfile.sv
TOP_tb_regfile_noreset   := tb_regfile
DEFS_tb_regfile_noreset  := RF_NO_RESET

UNIT_TESTS := tb_alu tb_imm_gen tb_branch_cmp tb_regfile tb_regfile_noreset

TBSRC = $(or $(TBSRC_$(TB)),tb/$(TB).sv)
TOP   = $(or $(TOP_$(TB)),$(TB))
DEFS  = $(DEFS_$(TB)) $(if $(filter 1,$(WAVES)),DUMP_VCD)
SRCS  = $(PKG) $(RTL_$(TB)) $(TBSRC)

BUILD := build/$(SIM)/$(TB)
LOG   := reports/sim/$(TB).$(SIM).log

ALL_RTL := $(PKG) $(filter-out $(PKG),$(wildcard rtl/*.sv))

.PHONY: sim regress lint clean

sim:
	@mkdir -p $(BUILD) reports/sim
ifeq ($(SIM),vcs)
	vcs -full64 -sverilog -timescale=1ns/1ps +incdir+tb \
	    $(addprefix +define+,$(DEFS)) -debug_access+all \
	    -top $(TOP) -Mdir=$(BUILD)/csrc -o $(BUILD)/simv \
	    -l $(BUILD)/compile.log $(SRCS)
	cd $(BUILD) && ./simv +seed=$(SEED) -l $(CURDIR)/$(LOG)
else ifeq ($(SIM),iverilog)
	iverilog -g2012 -Wall -Wno-timescale -I tb $(addprefix -D,$(DEFS)) \
	    -s $(TOP) -o $(BUILD)/sim.vvp $(SRCS) 2>&1 | tee $(BUILD)/compile.log
	cd $(BUILD) && vvp -n sim.vvp +seed=$(SEED) | tee $(CURDIR)/$(LOG)
else
	$(error Unknown SIM=$(SIM); use vcs or iverilog)
endif

regress:
	@SIM=$(SIM) SEED=$(SEED) scripts/regress.sh $(UNIT_TESTS)

lint:
	@for f in $(filter-out $(PKG),$(ALL_RTL)); do \
	  m=$$(basename $$f .sv); \
	  verilator --lint-only -Wall $(PKG) $$f --top-module $$m \
	    && echo "lint clean: $$m" || exit 1; \
	done

clean:
	rm -rf build reports/sim/*.log *.vcd ucli.key
