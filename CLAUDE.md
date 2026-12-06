# RV32I SoC + 2x2 INT8 MAC accelerator (graduate VLSI course project)

Authority: `docs/spec_isa_mmio.tex` (architectural contract) and the course spec.
Any change to ISA support, memory map, fault model or MMIO map needs a spec
version bump + change-log entry BEFORE the RTL changes.

## Commands
- Full regression: `scripts/run_all.sh` (SIM=vcs default; SIM=iverilog is a free pre-check)
- Unit tests: `make unit` · one test: `make sim TB=tb_acc`
- Programs + ISS trace compare: `make programs` · one: `make prog TEST=isa_ldst`
  (fault tests need `STATUS=0 CAUSE=<n>`; see tests/programs.txt)
- Random vs ISS: `make random NRAND=20 SEED=1`
- Lint: `make lint` (Verilator -Wall; must stay clean)
- Rebuild programs: `make sw` (needs riscv64-unknown-elf-gcc); vectors: `make vectors`
- Tool setup (blackhawk): `source /apps/synopsys2023/synopsys2023.bashrc`
- ASIC flow (UAH lab convention): `make syn` -> `make fm` -> `make gls_syn` -> `make par` -> `make gls_par` -> `make power` (or `make impl_all`); `make syn_all`; `make sweep PERIODS="12 10 8 6"`
  Work dirs build/{dc-syn,vcs-post-syn,icc-par,vcs-post-par,pt-pwr}; results copied to reports/impl/
- Report tables from logs: `python3 scripts/gen_report_tables.py`; report: `make -C docs/report`

## Conventions
- SystemVerilog-2012, `default_nettype none`, one module per file, file = module name
- `always_ff` + `<=` for state; `always_comb` with defaults; one driver per signal; no latches
- Prefixes rv32i_/acc_/soc_ (RTL), tb_/sim_ (verification only); `_q` regs, `_n` active-low
- Every testbench prints exactly one `TEST PASSED:`/`TEST FAILED:` line; randomness via `rnd()` (tb/tb_util.svh), seeded by `+seed=`
- Keep RTL Icarus- and Verilator-compatible (no `inside`, no array literals in TBs) so the free pre-check keeps working

## Gotchas
- IMEM is fetch-only: all loaded data (.rodata too) lives in DMEM (sw/common/link.ld)
- dmem_re/dmem_we must never depend on dmem_err (combinational loop through soc_addr_decoder)
- New programs: add a line to tests/programs.txt; `iss=no` if they touch the accelerator or CYCLE
- RF_RESET=0 runs need `--allow-x` trace comparison (scripts handle it)
- Clock-period results are only meaningful together with reports/impl/dc-syn/<d>/reports/<d>_budget.rpt
- Library paths are only in syn/scripts/common.tcl (SAED90 EDK, max corner like the lab GCD flow)
- Gate-level runs use tb_soc with +define+GATE_SIM (ports only; never reference dut internals there)

## Rules for results and reports
- Never write a simulation, synthesis, timing, area or power number that is not in a log
  under reports/ (incl. reports/impl/). Report tables are generated from logs, not typed.
- A stage is done only when its check has been run and passed (see the new-feature skill).
