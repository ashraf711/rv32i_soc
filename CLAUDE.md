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
- Synthesis: `make syn DESIGN=soc_top CLK_NS=10` (needs `SAED90_DB`); sweep: `syn/scripts/dc_sweep.sh`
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
- Clock-period results are only meaningful together with syn/work/<design>/reports/budget.rpt

## Rules for results and reports
- Never write a simulation, synthesis, timing, area or power number that is not in a log
  under reports/ or syn/work/. Report tables are generated from logs, not typed.
- A stage is done only when its check has been run and passed (see the new-feature skill).
