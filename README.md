# RV32I SoC with a 2×2 INT8 MAC Accelerator

Course baseline: single-cycle RV32I core + memory-mapped 2×2 INT8 MAC array.
Architectural contract: `docs/spec_isa_mmio.tex` (v1.0, frozen 2026-11-30).

## Layout
| Dir | Contents |
|---|---|
| `docs/`    | Frozen ISA/MMIO spec (LaTeX + PDF) |
| `rtl/`     | Synthesizable SystemVerilog (`rv32i_pkg.sv` first in every compile) |
| `tb/`      | Self-checking testbenches, `tb_util.svh` shared helpers |
| `sw/`      | Assembly/C test programs, `crt0.S`, linker script (step 1.5) |
| `tests/`   | Generated `imem.hex` / `dmem.hex` images (step 1.5) |
| `model/`   | Python golden models (step 1.6) |
| `scripts/` | Regression and synthesis scripts |
| `reports/` | Simulation logs (`reports/sim/`), synthesis reports (step 1.7) |

## Running
```sh
make regress                    # all unit tests with VCS -> reports/sim/summary_vcs.txt
make regress SIM=iverilog       # same tests with Icarus Verilog 12 (pre-check)
make sim TB=tb_alu SEED=42      # one test, other seed
make sim TB=tb_alu WAVES=1      # also dump tb_alu.vcd (open in DVE via vcd2vpd, or GTKWave)
make lint                       # Verilator -Wall
```
Testbench contract: each prints exactly one `TEST PASSED:` / `TEST FAILED:` line;
`+seed=<n>` gives reproducible randomness on both simulators (portable `$random(state)` RNG).

## Status (Milestone 1)
| Step | Item | State |
|---|---|---|
| 1.1 | Spec freeze | done (v1.0) |
| 1.2 | Repo, package, Makefile, regression | done |
| 1.3 | Regfile, ALU, imm gen, branch compare + TBs | passing on Icarus 12, lint clean on Verilator 5.020; **VCS run pending** |
| 1.4 | Decoder/control, LSU, next-PC, fault logic | next |
| 1.5 | Core + memories + test programs | |
| 1.6 | MAC PE, 2×2 array, controller, register bank | |
| 1.7 | Early DC synthesis of the core | |

## Design notes for optimization studies (record, do not act yet)
- ALU: ADD/SUB/SLT/SLTU share one 33-bit adder; three separate barrel shifters (merge by bit reversal?).
- Branch compare is a dedicated comparator; sharing the ALU subtractor is the alternative.
- Register file: `RESET_REGS=0` removes reset from 992 flops.
