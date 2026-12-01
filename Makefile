# =====================================================================
# RV32I SoC + 2x2 INT8 MAC accelerator -- top-level flow
#
# Simulation (SIM=vcs is the default; SIM=iverilog is a free pre-check)
#   make unit                      all module-level unit tests
#   make sim TB=tb_alu [SEED=n]    one unit test
#   make prog TEST=isa_alu         run one program on the SoC (tb_soc)
#   make programs                  all programs in tests/programs.txt
#                                  (+ commit-trace comparison against the ISS)
#   make random [NRAND=20 SEED=1]  random-program regression vs the ISS
#   make all_tests                 unit + programs + random
#   options: WAVES=1 (VCD dump), RF_RESET=0, PLUSARGS="..."
#
# Software / vectors (only needed if programs or models change)
#   make sw                        rebuild tests/*/{imem,dmem}.hex (needs RISC-V GCC)
#   make vectors                   regenerate decoder/accelerator vector files
#
# Lint / synthesis
#   make lint                      Verilator -Wall on every RTL module
#   make syn DESIGN=rv32i_core [CLK_NS=10]   Synopsys Design Compiler
#   make syn_all                   rv32i_core, acc_top, soc_top
#   make clean
# =====================================================================

SIM      ?= vcs
TB       ?= tb_alu
SEED     ?= 1
WAVES    ?= 0
RF_RESET ?= 1
NRAND    ?= 20
PYTHON   ?= python3
PLUSARGS ?=

# ---------------------------------------------------------------------
# Sources (dependency order)
# ---------------------------------------------------------------------
PKG      := rtl/rv32i_pkg.sv
CORE_RTL := rtl/rv32i_alu.sv rtl/rv32i_branch_cmp.sv rtl/rv32i_imm_gen.sv \
            rtl/rv32i_regfile.sv rtl/rv32i_decoder.sv rtl/rv32i_lsu.sv \
            rtl/rv32i_core.sv
ACC_RTL  := rtl/acc_mac_pe.sv rtl/acc_mac_array.sv rtl/acc_top.sv
SOC_RTL  := rtl/soc_addr_decoder.sv rtl/soc_top.sv
ALL_RTL  := $(PKG) $(CORE_RTL) $(ACC_RTL) $(SOC_RTL)
SIM_MODELS := tb/sim_imem.sv tb/sim_dmem.sv tb/sim_test_dev.sv

# Per-testbench RTL / TB sources / top / defines / plusargs
RTL_tb_alu             := rtl/rv32i_alu.sv
RTL_tb_imm_gen         := rtl/rv32i_imm_gen.sv
RTL_tb_branch_cmp      := rtl/rv32i_branch_cmp.sv
RTL_tb_regfile         := rtl/rv32i_regfile.sv
RTL_tb_regfile_noreset := rtl/rv32i_regfile.sv
RTL_tb_decoder         := rtl/rv32i_decoder.sv
RTL_tb_lsu             := rtl/rv32i_lsu.sv
RTL_tb_acc_pe          := rtl/acc_mac_pe.sv
RTL_tb_acc             := $(ACC_RTL)
RTL_tb_soc             := $(CORE_RTL) $(ACC_RTL) $(SOC_RTL)

TBSRC_tb_regfile_noreset := tb/tb_regfile.sv
TOP_tb_regfile_noreset   := tb_regfile
DEFS_tb_regfile_noreset  := RF_NO_RESET
TBSRC_tb_soc             := $(SIM_MODELS) tb/tb_soc.sv

PLUSARGS_tb_decoder := +vectors=$(CURDIR)/tests/vectors/decoder_vectors.hex
PLUSARGS_tb_acc     := +vectors=$(CURDIR)/tests/vectors/acc_vectors.hex

UNIT_TESTS := tb_alu tb_imm_gen tb_branch_cmp tb_regfile tb_regfile_noreset \
              tb_decoder tb_lsu tb_acc_pe tb_acc

TBSRC = $(or $(TBSRC_$(TB)),tb/$(TB).sv)
TOP   = $(or $(TOP_$(TB)),$(TB))
DEFS  = $(DEFS_$(TB)) $(if $(filter 1,$(WAVES)),DUMP_VCD) $(if $(filter tb_soc,$(TB)),RF_RESET_VAL=$(RF_RESET))
SRCS  = $(PKG) $(RTL_$(TB)) $(TBSRC)
BUILD = build/$(SIM)/$(TB)$(if $(filter 0,$(RF_RESET)),_rf0)
LOG   = reports/sim/$(TB).$(SIM).log

ifeq ($(SIM),vcs)
  COMPILE = vcs -full64 -sverilog -timescale=1ns/1ps +incdir+tb \
              $(addprefix +define+,$(DEFS)) \
              -debug_access+all -top $(TOP) -Mdir=$(BUILD)/csrc -o $(BUILD)/simv \
              -l $(BUILD)/compile.log $(SRCS)
  RUN     = cd $(BUILD) && ./simv
  RUNLOG  = -l
else ifeq ($(SIM),iverilog)
  COMPILE = iverilog -g2012 -Wall -Wno-timescale -Wno-sensitivity-entire-array -I tb \
              $(addprefix -D,$(DEFS)) \
              -s $(TOP) -o $(BUILD)/sim.vvp $(SRCS) > $(BUILD)/compile.log 2>&1 \
              || { cat $(BUILD)/compile.log; exit 1; }
  RUN     = cd $(BUILD) && vvp -n sim.vvp
  RUNLOG  = >
else
  $(error Unknown SIM=$(SIM); use vcs or iverilog)
endif

.PHONY: compile sim unit prog programs random all_tests sw vectors lint syn syn_all clean

# ---------------------------------------------------------------------
# Simulation
# ---------------------------------------------------------------------
compile:
	@mkdir -p $(BUILD) reports/sim
	$(COMPILE)

sim: compile
	$(RUN) +seed=$(SEED) $(PLUSARGS_$(TB)) $(PLUSARGS) $(RUNLOG) $(CURDIR)/$(LOG); \
	  grep -E "TEST (PASSED|FAILED)" $(CURDIR)/$(LOG)

unit:
	@SIM=$(SIM) SEED=$(SEED) scripts/regress.sh $(UNIT_TESTS)

# One program on the SoC. Expectations default to a clean pass; the
# programs list supplies STATUS/CAUSE for fault-injection tests.
TEST   ?= isa_alu
STATUS ?= 1
CAUSE  ?= 11
prog:
	@$(MAKE) --no-print-directory compile TB=tb_soc > /dev/null
	@mkdir -p reports/sim/programs
	@cd build/$(SIM)/tb_soc$(if $(filter 0,$(RF_RESET)),_rf0) && \
	  $(if $(filter vcs,$(SIM)),./simv,vvp -n sim.vvp) \
	  +imem=$(CURDIR)/tests/$(TEST)/imem.hex +dmem=$(CURDIR)/tests/$(TEST)/dmem.hex \
	  +expect_status=$(STATUS) +expect_cause=$(CAUSE) \
	  +trace=$(CURDIR)/reports/sim/programs/$(notdir $(TEST)).rtl.trace $(PLUSARGS) \
	  > $(CURDIR)/reports/sim/programs/$(notdir $(TEST)).$(SIM).log 2>&1; \
	  grep -E "TEST (PASSED|FAILED)" $(CURDIR)/reports/sim/programs/$(notdir $(TEST)).$(SIM).log \
	  || { echo "TEST FAILED: $(TEST) (no verdict, see log)"; tail -20 $(CURDIR)/reports/sim/programs/$(notdir $(TEST)).$(SIM).log; }

programs:
	@SIM=$(SIM) RF_RESET=$(RF_RESET) scripts/run_programs.sh tests/programs.txt

random:
	@SIM=$(SIM) RF_RESET=$(RF_RESET) scripts/run_random.sh $(NRAND) $(SEED)

all_tests:
	@SIM=$(SIM) scripts/run_all.sh

# ---------------------------------------------------------------------
# Software and vectors
# ---------------------------------------------------------------------
sw:
	$(MAKE) -C sw

vectors:
	$(PYTHON) model/gen_decoder_vectors.py -o tests/vectors/decoder_vectors.hex
	$(PYTHON) model/acc_model.py --hex tests/vectors/acc_vectors.hex

# ---------------------------------------------------------------------
# Lint (Verilator) and synthesis (Design Compiler)
# ---------------------------------------------------------------------
lint:
	@for m in $(basename $(notdir $(filter-out $(PKG),$(ALL_RTL)))); do \
	  verilator --lint-only -Wall $(ALL_RTL) --top-module $$m \
	    && echo "lint clean: $$m" || exit 1; \
	done

DESIGN ?= rv32i_core
CLK_NS ?= 10.0
syn:
	@mkdir -p syn/work/$(DESIGN)
	cd syn/work/$(DESIGN) && DESIGN=$(DESIGN) CLK_NS=$(CLK_NS) \
	  dc_shell -f ../../scripts/dc_synth.tcl | tee dc_shell.log

syn_all:
	$(MAKE) syn DESIGN=rv32i_core
	$(MAKE) syn DESIGN=acc_top
	$(MAKE) syn DESIGN=soc_top

clean:
	rm -rf build build_*.out reports/sim/*.log reports/sim/programs reports/sim/random \
	       tests/random *.vcd ucli.key csrc simv* syn/work
