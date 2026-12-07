# RV32I SoC with a 2×2 INT8 matrix-multiply accelerator

This is a CPE 527 course project at the University of Alabama in Huntsville.

It is a single-cycle 32-bit RISC-V (RV32I) processor with a small memory-mapped accelerator that
multiplies two 2×2 matrices of signed 8-bit numbers. The repository contains:
- the specification;
- the SystemVerilog RTL;
- testbenches and test programs;
- a Python reference model the RTL is checked against;
- the Synopsys flow used to take the design to a routed layout in the SAED90 library;
- the report, paper and slides.

The design rules (supported instructions, memory map, fault behaviour, accelerator registers) are
written down in [`docs/spec_isa_mmio.pdf`](docs/spec_isa_mmio.pdf). Read that first if you want to
know what the hardware is supposed to do.

## Folder layout

```
rtl/          synthesizable RTL: core (rv32i_*), accelerator (acc_*), SoC top and address decoder (soc_*)
tb/           unit testbenches, the SoC testbench tb_soc, and simulation-only memory/test-device models
model/        Python reference model (rv32i_iss.py), accelerator model, vector and random-program generators
sw/           assembly and C sources for the test programs, startup code and linker script
tests/        pre-built program images (imem.hex, dmem.hex, disassembly) and programs.txt
scripts/      regression, trace comparison, gate-level simulation, figure and report helpers, demo
syn/scripts/  Design Compiler, Formality, IC Compiler, PrimeTime and power Tcl scripts
reports/      simulation logs and summaries; reports/impl/ holds the synthesis, P&R and power reports
docs/         spec, report (docs/report), paper (docs/report/final), slides, demo guide
Makefile      every command below goes through it
```

## Setup on blackhawk

```sh
source /apps/synopsys2023/synopsys2023.bashrc   # VCS, dc_shell, fm_shell, icc_shell, pt_shell
git clone git@github.com:ashraf711/rv32i_soc.git
cd rv32i_soc
```

You also need Python 3 (NumPy only for `make vectors`). The RISC-V GCC toolchain is only needed if
you change a test program; the images in `tests/` are already built. Run everything from the
repository root.

## Simulation

VCS is the default simulator. Add `SIM=iverilog` to any of these to use Icarus Verilog instead.

```sh
make unit                         # 9 module-level unit testbenches
make sim TB=tb_acc                # one unit testbench (SEED=n to change the seed)
make programs                     # all 36 programs on the SoC, with trace comparison against the Python model
make prog TEST=isa_alu            # one program
make prog TEST=f_ebreak STATUS=0 CAUSE=3    # fault tests need the expected status and cause
make random NRAND=20 SEED=1       # constrained-random programs compared with the Python model
scripts/run_all.sh                # all of the above (+ lint if Verilator is installed)
make lint                         # Verilator -Wall on every RTL module
```

The expected status and cause for each program are listed in `tests/programs.txt`. Other options:
- `WAVES=1` dumps a VCD;
- `RF_RESET=0` builds the register file without reset;
- `PLUSARGS="..."` passes extra plusargs to the simulator.

Only if you change sources:

```sh
make sw            # rebuild tests/*/imem.hex, dmem.hex (needs riscv64-unknown-elf-gcc)
make vectors       # regenerate the decoder and accelerator test vectors
```

## Implementation flow

This is the same sequence as the course lab tutorials: SAED90 at the max corner, `soc_top` at
10 ns. Run the steps in order. Each step prints one summary line and copies its reports to
`reports/impl/`.

```sh
make syn           # 1 Design Compiler          -> build/dc-syn/soc_top/
make fm            # 2 Formality, RTL vs netlist
make gls_syn       # 3 gate-level simulation of the synthesized netlist (all programs)
make par           # 4 IC Compiler place and route -> build/icc-par/  (takes a while; use tmux)
make gls_par       # 5 gate-level simulation of the routed netlist
make power         # 6 fw_acc on the routed netlist -> SAIF -> PrimeTime power
make power_icc     # 6' same power analysis in IC Compiler, if pt_shell does not run
make impl_all      # steps 1-6 in one go
```

Useful variants:
- `make syn DESIGN=rv32i_core` synthesizes another design; `make syn_all` synthesizes `soc_top`,
  `rv32i_core` and `acc_top`.
- `make syn CLK_NS=8` changes the clock target.
- `make sweep DESIGN=soc_top PERIODS="12 10 8 7 6"` runs a clock-period sweep into
  `reports/impl/sweep_soc_top.txt`.
- `make clean` removes the simulation builds; `make clean_impl` removes the implementation work
  directories.

The memories sit outside the synthesized block, so the scripts give each one a fixed access-time
budget: 1.5 ns by default, changed with the environment variables `T_IMEM_NS` and `T_DMEM_NS`
(for example `T_IMEM_NS=2 make syn`). A clock-period result only means something
together with `reports/impl/dc-syn/<design>/reports/<design>_budget.rpt`.

**PrimeTime on blackhawk:** `pt_shell` aborted during our power run. The Makefile already works
around one known library-loading error with `LD_PRELOAD`. If `make power` still fails at the
`pt_shell` step, run `make power_icc`. It reuses the SAIF file that `make power` produced before
the failure.

## Where the results are

| What | File |
|---|---|
| Full regression summary | `reports/summary_vcs.txt` (Icarus: `reports/summary_iverilog.txt`) |
| Per-test simulation logs | `reports/sim/`, `reports/sim/programs/` |
| Synthesis (area, timing, QoR, power estimate) | `reports/impl/dc-syn/soc_top/` |
| Formality | `reports/impl/dc-syn/soc_top/fm_summary.txt` |
| Gate-level simulations | `reports/impl/gls_syn_summary.txt`, `reports/impl/gls_par_summary.txt` |
| Place and route (timing, utilization, DRC) | `reports/impl/icc-par/` |
| Power with switching activity | `reports/impl/pt-pwr/` |
| Every number, with its file and line | `docs/report/RESULTS_INDEX.md` |

In short, the last runs give these results:
- every unit test, program and random program passes in VCS and Icarus;
- Formality reports the netlist equivalent to the RTL;
- all 36 programs pass on both gate-level netlists;
- the routed design misses 10 ns by 2.475 ns, with no hold violations and no routing DRCs;
- the accelerator is 9.3× faster than software for one 2×2 product (8.1× on a random input).

`RESULTS_INDEX.md` has the details, and the gaps.

## Report, paper, slides and demo

```sh
make figures                 # charts and timing diagrams -> docs/report/figures/
make -C docs/report          # project report  -> docs/report/report.pdf
make -C docs/report/final    # IEEE-format paper -> docs/report/final/paper.pdf
make -C docs/slides          # presentation    -> docs/slides/slides.pdf
scripts/demo.sh --prepare    # then scripts/demo.sh; see docs/demo/DEMO_GUIDE.md
```

These steps need the following:
- **Figures:** `make figures` runs Python through `uv` to get matplotlib. If your `python3`
  already has matplotlib, use `make figures PLOT_PY=python3`.
- **Report:** the project report regenerates its tables from `reports/` first.
- **Paper and slides:** these builds check that every number in them appears in
  `RESULTS_INDEX.md`. They need `pdflatex`, and the paper also needs `bibtex`; the slides use the
  metropolis Beamer theme. The speaker notes are in `docs/slides/speaker_notes.md`.

## Conventions

The RTL follows these rules:
- SystemVerilog-2012, `default_nettype none`, one module per file;
- `always_ff` for state, and `always_comb` with defaults (no latches);
- `_q` marks register outputs and `_n` active-low signals;
- every testbench prints exactly one `TEST PASSED:` or `TEST FAILED:` line.

The RTL stays compatible with Icarus and Verilator, so the free simulators can still check it.
Changes to the instruction set, memory map, faults or accelerator registers go into the spec
first.
