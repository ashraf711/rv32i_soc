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
#   make figures                   report figures in docs/report/figures/: timing diagrams from
#                                  docs/report/waves/*.vcd and result charts from reports/
#                                  (values checked against RESULTS_INDEX.md; PLOT_PY=python3 if it has matplotlib)
#
# Lint
#   make lint                      Verilator -Wall on every RTL module
#
# ASIC implementation flow (UAH lab convention; needs the Synopsys tools:
#   source /apps/synopsys2023/synopsys2023.bashrc)
#   make syn  [DESIGN=soc_top] [CLK_NS=10]  1 Design Compiler   -> build/dc-syn/<design>
#   make fm   [DESIGN=soc_top]              2 Formality (RTL vs netlist)
#   make gls_syn                            3 post-synthesis gate-level simulation
#   make par                                4 IC Compiler place & route -> build/icc-par
#   make gls_par                            5 post-P&R gate-level simulation
#   make power [POWER_TEST=fw_acc]          6 PrimeTime PX power      -> build/pt-pwr
#   make power_icc                          6' fallback: power in ICC if pt_shell fails
#   make impl_all                           steps 1-6 in order for soc_top
#   make syn_all                            synthesize soc_top, rv32i_core, acc_top
#   make sweep DESIGN=soc_top PERIODS="12 10 8 6"   clock-period sweep
#   Results are copied to reports/impl/ (kept in git; used by the report).
#
#   make clean                     simulation builds only
#   make clean_impl                implementation work directories (build/dc-syn, ...)
# =====================================================================

SIM      ?= vcs
TB       ?= tb_alu
SEED     ?= 1
WAVES    ?= 0
RF_RESET ?= 1
NRAND    ?= 20
PYTHON   ?= python3
PLOT_PY  ?= uv run --with matplotlib python3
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
SIMDIR = $(if $(filter vcs,$(SIM)),vcs-src,$(SIM))
BUILD = build/$(SIMDIR)/$(TB)$(if $(filter 0,$(RF_RESET)),_rf0)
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

.PHONY: compile sim unit prog programs random all_tests sw vectors figures lint syn syn_all fm gls_syn par gls_par \
        power power_icc impl_all sweep clean clean_impl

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
	@cd build/$(SIMDIR)/tb_soc$(if $(filter 0,$(RF_RESET)),_rf0) && \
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

figures:
	$(PLOT_PY) scripts/vcd_plot.py --waves docs/report/waves --out docs/report/figures all
	$(PLOT_PY) scripts/result_plots.py --out docs/report/figures all

# ---------------------------------------------------------------------
# Lint (Verilator) and synthesis (Design Compiler)
# ---------------------------------------------------------------------
lint:
	@for m in $(basename $(notdir $(filter-out $(PKG),$(ALL_RTL)))); do \
	  verilator --lint-only -Wall $(ALL_RTL) --top-module $$m \
	    && echo "lint clean: $$m" || exit 1; \
	done

# ---------------------------------------------------------------------
# ASIC implementation flow (DC -> Formality -> GLS -> ICC -> GLS -> PT)
# ---------------------------------------------------------------------
DESIGN     ?= soc_top
CLK_NS     ?= 10.0
POWER_TEST ?= fw_acc
# PrimeTime on RHEL 9 (blackhawk) loads an older libk5crypto and fails with
# "undefined symbol: krb5int_c_deprecated_enctype"; preloading the system copy fixes it.
PT_ENV     ?= $(if $(wildcard /lib64/libk5crypto.so.3),LD_PRELOAD=/lib64/libk5crypto.so.3)
PERIODS    ?= 12 10 8 7 6
TOOLENV     = PROJ_ROOT=$(CURDIR) DESIGN=$(DESIGN)
SCR         = $(CURDIR)/syn/scripts
# show the tool's one-line summary and any errors; if the tool wrote no
# SUMMARY line, it failed: show the end of its log
define show
	@if grep -q "^SUMMARY:" $(1); then grep "^SUMMARY:" $(1); grep -E "^(Error|ERROR)" $(1) | sort | uniq -c | sort -rn | head -8; \
	 else echo "FAILED: no SUMMARY line in $(1); last lines:"; tail -15 $(1); exit 1; fi
endef
# fail early with a helpful message if a Synopsys tool is not on PATH
define need
	@command -v $(1) > /dev/null || { echo "$(1) not found: run  source /apps/synopsys2023/synopsys2023.bashrc"; exit 1; }
endef

syn:
	$(call need,dc_shell)
	@mkdir -p build/dc-syn/$(DESIGN) reports/impl/dc-syn/$(DESIGN)
	@echo "dc_shell: $(DESIGN) at $(CLK_NS) ns (log: build/dc-syn/$(DESIGN)/dc.log)"
	cd build/dc-syn/$(DESIGN) && $(TOOLENV) CLK_NS=$(CLK_NS) dc_shell -f $(SCR)/run-dc.tcl < /dev/null > dc.log 2>&1 || true
	$(call show,build/dc-syn/$(DESIGN)/dc.log)
	@cp -r build/dc-syn/$(DESIGN)/reports build/dc-syn/$(DESIGN)/summary.txt reports/impl/dc-syn/$(DESIGN)/ 2>/dev/null || true

syn_all:
	$(MAKE) syn DESIGN=soc_top
	$(MAKE) syn DESIGN=rv32i_core
	$(MAKE) syn DESIGN=acc_top

fm:
	$(call need,fm_shell)
	@test -f build/dc-syn/$(DESIGN)/output/$(DESIGN)_syn.ddc || { echo "run make syn DESIGN=$(DESIGN) first"; exit 1; }
	cd build/dc-syn/$(DESIGN) && $(TOOLENV) fm_shell -f $(SCR)/run-fm.tcl < /dev/null > fm.log 2>&1 || true
	$(call show,build/dc-syn/$(DESIGN)/fm.log)
	@cp build/dc-syn/$(DESIGN)/fm_summary.txt build/dc-syn/$(DESIGN)/reports/$(DESIGN)_formality.rpt \
	    reports/impl/dc-syn/$(DESIGN)/ 2>/dev/null || true

gls_syn:
	scripts/run_gls.sh syn

par:
	$(call need,icc_shell)
	@test -f build/dc-syn/soc_top/output/soc_top_syn.ddc || { echo "run make syn first"; exit 1; }
	@mkdir -p build/icc-par reports/impl/icc-par
	@echo "icc_shell: place & route soc_top (log: build/icc-par/icc.log; this takes a while)"
	cd build/icc-par && PROJ_ROOT=$(CURDIR) icc_shell -shared_license -f $(SCR)/run-icc.tcl < /dev/null > icc.log 2>&1 || true
	$(call show,build/icc-par/icc.log)
	@cp -r build/icc-par/reports build/icc-par/summary.txt reports/impl/icc-par/ 2>/dev/null || true

gls_par:
	scripts/run_gls.sh par

power:
	$(call need,pt_shell)
	scripts/run_gls.sh par $(POWER_TEST)
	cd build/vcs-post-par && vcd2saif -input soc.vcd -output soc.saif > vcd2saif.log 2>&1
	@mkdir -p build/pt-pwr reports/impl/pt-pwr
	cd build/pt-pwr && $(PT_ENV) PROJ_ROOT=$(CURDIR) POWER_TEST=$(POWER_TEST) pt_shell -f $(SCR)/run-pt.tcl < /dev/null > pt.log 2>&1 || true
	$(call show,build/pt-pwr/pt.log)
	@cp -r build/pt-pwr/reports build/pt-pwr/summary.txt reports/impl/pt-pwr/ 2>/dev/null || true

# Fallback when pt_shell does not run: power in IC Compiler on the routed
# design with the same SAIF activity (needs make par and make power's VCD/SAIF).
power_icc:
	$(call need,icc_shell)
	@test -f build/vcs-post-par/soc.saif || { echo "no build/vcs-post-par/soc.saif: run make power (or its gls+vcd2saif part) first"; exit 1; }
	@mkdir -p build/pt-pwr reports/impl/pt-pwr
	cd build/pt-pwr && PROJ_ROOT=$(CURDIR) POWER_TEST=$(POWER_TEST) icc_shell -shared_license -f $(SCR)/run-icc-power.tcl < /dev/null > icc_power.log 2>&1 || true
	$(call show,build/pt-pwr/icc_power.log)
	@cp -r build/pt-pwr/reports build/pt-pwr/summary.txt reports/impl/pt-pwr/ 2>/dev/null || true

impl_all:
	$(MAKE) syn DESIGN=soc_top
	$(MAKE) fm DESIGN=soc_top
	$(MAKE) gls_syn
	$(MAKE) par
	$(MAKE) gls_par
	$(MAKE) power

sweep:
	syn/scripts/dc_sweep.sh $(DESIGN) "$(PERIODS)"

clean:
	rm -rf build/vcs-src build/iverilog build/vcs build_*.out reports/sim/*.log \
	       reports/sim/programs reports/sim/random tests/random *.vcd ucli.key csrc simv*

clean_impl:
	rm -rf build/dc-syn build/icc-par build/vcs-post-syn build/vcs-post-par build/pt-pwr