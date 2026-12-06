# RV32I SoC with a 2×2 INT8 Matrix-Multiplication Accelerator

A single-cycle 32-bit RISC-V (RV32I) processor with a memory-mapped 2×2 signed
INT8 multiply-accumulate accelerator. It comes with self-checking verification
down to the instruction level, against an independent architectural reference
model, plus a Synopsys VCS / Design Compiler flow.

| Item | Where |
|---|---|
| Architectural contract (ISA subset, memory map, faults, MMIO) | `docs/spec_isa_mmio.pdf` (v1.1) |
| Synthesizable RTL (SystemVerilog-2012) | `rtl/` |
| Testbenches and simulation-only models | `tb/` |
| Test programs (assembly + C) and pre-built images | `sw/`, `tests/` |
| Python reference models and generators | `model/` |
| Regression, trace comparison and coverage scripts | `scripts/` |
| ASIC flow scripts (DC, Formality, ICC, PrimeTime) | `syn/scripts/`, results in `reports/impl/` |

---

## Contents
1. [Quick start (Synopsys)](#1-quick-start-synopsys)
2. [Architecture](#2-architecture)
3. [Directory layout](#3-directory-layout)
4. [Verification strategy](#4-verification-strategy)
5. [Running simulations](#5-running-simulations)
6. [Synthesis with Design Compiler](#6-synthesis-with-design-compiler)
7. [Software flow](#7-software-flow)
8. [Results obtained so far](#8-results-obtained-so-far)
9. [Design decisions and trade-offs](#9-design-decisions-and-trade-offs)
10. [Known limitations and next steps](#10-known-limitations-and-next-steps)
11. [Milestone 1 deliverable checklist](#11-milestone-1-deliverable-checklist)
12. [Troubleshooting](#12-troubleshooting)

---

## 1. Quick start (Synopsys)

```sh
source /apps/synopsys2023/synopsys2023.bashrc     # UAH lab setup (put it in ~/.bashrc)
unzip rv32i_soc.zip && cd rv32i_soc

# --- RTL verification with VCS (default simulator) ---
make unit                 # 9 module-level unit tests
make programs             # 36 programs on the SoC + trace comparison vs. the ISS
make random NRAND=20      # 20 constrained-random programs vs. the ISS
scripts/run_all.sh        # all of the above -> reports/summary_vcs.txt

# --- ASIC flow, same steps as the lab tutorials (section 6) ---
make syn                  # 1 Design Compiler, soc_top at 10 ns
make fm                   # 2 Formality: RTL == netlist
make gls_syn              # 3 post-synthesis gate-level simulation (all 36 programs)
make par                  # 4 IC Compiler placement & routing
make gls_par              # 5 post-P&R gate-level simulation
make power                # 6 PrimeTime PX power from fw_acc switching activity
#   or all six:  make impl_all
make syn_all              # also synthesize rv32i_core and acc_top
make sweep PERIODS="12 10 8 7 6"   # achievable clock period

# --- report ---
make -C docs/report       # tables generated from reports/ -> docs/report/report.pdf
```

What you need:

| Tool | Needed for | Status |
|---|---|---|
| Synopsys VCS (SystemVerilog) | all simulation | yours |
| Synopsys DC, Formality, IC Compiler, PrimeTime + SAED90 EDK | ASIC flow | on blackhawk (`/apps/synopsys2023`, `/apps/designlib/SAED90_EDK`) |
| Python 3 with NumPy | trace comparison, vector generation | standard |
| RISC-V GNU toolchain (`riscv64-unknown-elf-gcc`, rv32i multilib) | only for **rebuilding** programs | optional: images are pre-built in `tests/` |
| Icarus Verilog ≥ 12, Verilator ≥ 5 | free pre-check (`SIM=iverilog`), lint | optional |

> **Not yet run with VCS or DC.** The design was verified here with
> Icarus Verilog 12.0 and linted with Verilator 5.020 (see §8). The Makefile and
> testbenches use only standard SystemVerilog that VCS supports, but the VCS
> commands and the DC script have **not** been run in this environment. Your
> first `make unit` / `make syn` is their first real run. §12 lists what to
> check if something fails.

---

## 2. Architecture

### 2.1 System

```
            +-----------------------------------------------------------+
            |  soc_top  (synthesis boundary)                            |
 rst_n ---->| 2-FF reset synchronizer                                   |
            |                                                           |
  IMEM <----| imem_addr   +-------------+  d_addr/wdata/be/we/re        |
(sim model) |------------>| rv32i_core  |---------------+               |
  imem_rdata| imem_err <--|  single-    |<--------+     |               |
            |  (decoder)  |  cycle      | d_rdata |     v               |
            |             +-------------+  d_err  | soc_addr_decoder    |
            |                                     | + read mux          |
            |                    +----------------+--+-------+          |
            |                    |                   |       |          |
            |             +------v------+            |       |          |
            |             |  acc_top    |  sel_acc   |       |          |
            |             | regs + FSM  |<-----------+       |          |
            |             | 2x2 MAC arr |                    |          |
            |             +-------------+                    |          |
            +------------------------------------------------|----------+
                                    ext bus: dmem_we/test_we |
                       DMEM (sim model) <--------------------+---> test device (sim)
```

IMEM, DMEM and the test device are simulation models **outside** the
synthesis boundary. Their access times enter synthesis as input/output delay
budgets (§6.2).

### 2.2 Memory map (spec Table 2)

| Region | Range | Notes |
|---|---|---|
| IMEM | `0x0000_0000`–`0x0000_0FFF` | fetch only; reset PC = 0 |
| DMEM | `0x0001_0000`–`0x0001_0FFF` | `.rodata/.data/.bss`, stack top `0x0001_1000` |
| Accelerator | `0x4000_0000`–`0x4000_00FF` | registers below |
| Test device (sim) | `0x4000_1000`–`0x4000_10FF` | `TEST_STATUS`, `CYCLE`, `CONSOLE`, `VALUE` |
| anything else | — | access fault → halt |

### 2.3 Core datapath (`rtl/rv32i_core.sv`)

```
 pc_q ─┬─> imem_addr          imem_rdata = instr ──> decoder ──> control
       │                                      ├──> imm_gen
       ├─> +4 ───────────────┐                └──> regfile rs1/rs2
       └─> +imm (JAL/branch) ┤                         │
                             │   alu_a = rs1 | pc, alu_b = rs2 | imm
     {alu[31:1],0} (JALR) ───┤                ALU ──> dmem_addr ──> LSU (be, wdata, misaligned)
           branch_cmp ───────┴> next_pc mux
 write-back: ALU | LSU.load_data(dmem_rdata) | pc+4  ──> regfile (gated by commit)
```

* One instruction commits on every rising edge. Every path between the PC
  register and the register file is combinational.
* There are two adders besides the ALU. PC+4 computes the link value and
  sequential PC. PC+imm computes the JAL and branch targets. The JALR target
  reuses the ALU (rs1 + imm) with bit 0 cleared.
* **Precise halt.** All fault conditions are evaluated in the same cycle, by
  priority: fetch access > illegal > EBREAK/ECALL > misaligned target or data >
  data access. If any fault is present, nothing commits. `halted`,
  `fault_cause`, `fault_pc` and `fault_tval` are latched and hold until reset.
  The cause codes reuse RISC-V `mcause` numbers (0, 1, 2, 3, 4, 5, 6, 7, 11).
* **No combinational loop.** `dmem_err` depends on `dmem_addr`/`re`/`we`, so
  `dmem_re`/`dmem_we` are gated only by locally known conditions and never by
  `dmem_err`. A store to an unmapped address is harmless because the decoder
  never writes there.

| Module | Function |
|---|---|
| `rv32i_pkg` | opcodes, funct codes, ALU/imm/write-back enums, cause codes, memory map |
| `rv32i_decoder` | main control + exact illegal-instruction rules (spec §3.1) |
| `rv32i_imm_gen` | I/S/B/U/J immediates |
| `rv32i_regfile` | 32×32, 2R/1W, x0 = 0, optional reset (`RESET_REGS`) |
| `rv32i_alu` | ADD/SUB/SLT/SLTU share one 33-bit adder; shifts use b[4:0] |
| `rv32i_branch_cmp` | `taken = base(funct3[2:1]) ^ funct3[0]` |
| `rv32i_lsu` | byte enables, lane replication, load extract/extend, misalignment |
| `rv32i_core` | datapath, next-PC, write-back, fault priority, halt state |

### 2.4 Accelerator (`rtl/acc_top.sv`, `acc_mac_array.sv`, `acc_mac_pe.sv`)

Output-stationary broadcast array: PE(i,j) owns C[i][j]. In step k, column k of
A is broadcast along the rows and row k of B down the columns, so after N = 2
steps `C = A·B`.

```
          B[k][0]   B[k][1]
            |         |
 A[0][k] --PE00------PE01        PE: acc <= (first ? 0 : acc) + a*b
            |         |              8x8 signed -> 16-bit, 32-bit accumulator
 A[1][k] --PE10------PE11
```

| Offset | Register | Access | Meaning |
|---|---|---|---|
| 0x00 | CTRL | W | bit0 START (needs `be[0]`), reads 0 |
| 0x04 | STATUS | R | bit0 BUSY, bit1 DONE, bit2 ERR (sticky; cleared by accepted START) |
| 0x08 | A | RW | A00[7:0] A01[15:8] A10[23:16] A11[31:24], byte-writable |
| 0x0C | B | RW | same packing |
| 0x10–0x1C | C00 C01 C10 C11 | R | signed INT32 results |
| 0x20 | ID | R | `0xACC0_0202` |

* No separate capture registers. A and B are the operand registers: writes
  are refused while BUSY, so they stay stable during the computation. The PE
  accumulators are the result registers: they change only while BUSY.
* **Latency is exactly 2 cycles.** The instruction right after the START store
  reads BUSY=1, and any read from the next cycle on sees DONE=1.
* Writes to A/B, or a START, while BUSY are ignored and set ERR. Writes to
  read-only registers are ignored silently. Reads never have side effects.
* Value range: |a·b| ≤ 2^14, so C ∈ [−32512, 32768] and 32 bits cannot overflow.

---

## 3. Directory layout

```
rv32i_soc/
├── Makefile                 top-level flow (simulation, lint, synthesis)
├── README.md                this file
├── docs/spec_isa_mmio.{tex,pdf}    frozen architectural spec (v1.1)
├── rtl/                     13 synthesizable modules (1 package + 12 modules)
├── tb/
│   ├── tb_util.svh          shared check/RNG helpers (portable $random(state) RNG)
│   ├── tb_alu.sv … tb_acc.sv    9 unit testbenches
│   ├── tb_soc.sv            program-level testbench (+trace, invariants)
│   └── sim_imem.sv sim_dmem.sv sim_test_dev.sv   simulation-only models
├── model/
│   ├── rv32i_iss.py         architectural reference model (ISS) + trace writer
│   ├── acc_model.py         accelerator golden model, vector/header generator
│   ├── gen_decoder_vectors.py   expected decoder controls from the ISS decoder
│   └── gen_random_prog.py   constrained-random program generator (+ --selftest vs GNU as)
├── scripts/
│   ├── regress.sh           unit-test runner
│   ├── run_programs.sh      program runner + ISS trace comparison
│   ├── run_random.sh        random-program regression
│   ├── run_all.sh           everything -> reports/summary_<sim>.txt
│   ├── compare_trace.py     RTL vs ISS commit-trace comparison
│   ├── trace_coverage.py    instruction / branch / byte-lane / halt-cause coverage
│   └── elf2hex.py           ELF -> imem.hex / dmem.hex
├── sw/
│   ├── Makefile             builds tests/<name>/{imem,dmem}.hex, prog.elf, prog.dis
│   ├── common/              crt0.S, link.ld, libc_min.c
│   ├── include/             soc.h, test_macros.S, acc_vectors.h (generated)
│   ├── asm/                 ISA tests, accelerator test, 28 fault-injection tests
│   └── c/                   c_smoke.c (compiler code), fw_acc.c (accelerator + speedup)
├── tests/
│   ├── programs.txt         program list: name, expected TEST_STATUS, expected cause, ISS?
│   ├── <program>/           pre-built imem.hex, dmem.hex, prog.elf, prog.dis
│   └── vectors/             decoder_vectors.hex, acc_vectors.hex
├── syn/scripts/             common.tcl (library paths), run-dc.tcl, run-fm.tcl, run-icc.tcl,
│                           run-pt.tcl, dc_sweep.sh
├── docs/report/            LaTeX report; tables generated from logs (make -C docs/report)
├── CLAUDE.md, .claude/      Claude Code project memory, skills (/regress /synth /report
│                           /new-feature), rtl-reviewer subagent, permission rules
└── reports/                 simulation logs and summaries (from the run in §8)
```

Conventions: `` `default_nettype none `` in every RTL file; `always_ff` +
non-blocking for state; `always_comb` with a default for every output; one
procedural driver per signal; `_q` marks register outputs and `_n` marks
active-low signals. Prefixes: `rv32i_` (core), `acc_` (accelerator), `soc_`
(SoC), `tb_`/`sim_` (verification only).

---

## 4. Verification strategy

Three layers, each checked against references written independently of the RTL.

### 4.1 Unit tests (module level)

| Testbench | DUT | Reference and stimulus | Checks |
|---|---|---|---|
| `tb_alu` | ALU | directed known answers + exhaustive shift amounts + 20 k random; model uses 64-bit math, native signed compare, loop shifts | 20,215 |
| `tb_imm_gen` | immediates | 20 words assembled **and linked** by GNU binutils + 5 k encode/decode round trips with random non-immediate fields | 25,020 |
| `tb_branch_cmp` | branch compare | all 6 conditions × 10×10 corner pairs + 20 k random | 20,603 |
| `tb_regfile` | register file | reset, x0, no-bypass timing, both ports, 20 k random cycles, async reset | 40,198 |
| `tb_regfile_noreset` | same, `RESET_REGS=0` | same minus reset checks | 40,134 |
| `tb_decoder` | decoder | 26,774 vectors from the **Python** decoder (every opcode × funct3 × funct7 class, special words, random) + "illegal ⇒ no side effects" invariant | 41,948 |
| `tb_lsu` | load/store unit | exhaustive funct3 × offset × {load, store, none} × 500 random words; byte-wise reference | 62,005 |
| `tb_acc_pe` | MAC PE | **all 65,536** INT8 pairs, then accumulate and hold | 196,609 |
| `tb_acc` | accelerator (bus level) | 2,008 Python golden vectors + 2,000 SV-random; exact latency; ERR/BUSY rules; byte writes; read-only/RAZ; back-to-back; async reset mid-transaction | 36,195 |

### 4.2 Program tests (SoC level, `tb_soc`)

`tb_soc` loads a program and runs it until the core halts. It then checks
the halt cause and `TEST_STATUS` against `tests/programs.txt`. Every cycle it
also checks invariants: PC aligned, byte enables iff store, and no RF write,
store or PC change once halted. With `+trace=` it writes a **commit trace**:
one line per instruction with PC, encoding, register write and masked store,
then the halt line, then the final x1–x31 and all of DMEM.

| Group | Programs | What they cover |
|---|---|---|
| ISA | `isa_alu`, `isa_branch`, `isa_jump`, `isa_ldst`, `isa_misc` | every RV32I instruction with corner cases; hand-computed expected values |
| Faults | 28 × `f_*` | every cause code, illegal variants (zero word, CSR, MRET, FENCE.I, shamt[5], bad funct3/funct7), misaligned load/store/target, unmapped and region-boundary accesses, fetch faults |
| Compiler code | `c_smoke` | recursion, a switch compiled to a `.rodata` lookup table, a CRC-32 table in `.rodata` (checked against the standard value 0xCBF43926), function pointers, struct copy, `.data`/`.bss` |
| Accelerator | `acc_basic` (asm), `fw_acc` (C) | cycle-exact CPU-visible behaviour; 32 golden vectors on HW and SW; speedup measurement |

For every program that does not use the accelerator or `CYCLE`, the
same images run on the Python ISS (`model/rv32i_iss.py`), and
`scripts/compare_trace.py` requires the two traces to be **identical** (commit
by commit, plus final state). Because the final state is included, a write
performed by a faulting instruction is caught even though it never appears
as a commit.

### 4.3 Constrained-random programs

`model/gen_random_prog.py` produces legal programs of about 570 instructions:
all ALU/imm/shift ops, aligned loads and stores at random offsets, forward
branches/JAL/JALR (sometimes with an odd target to test the `&~1` rule), x0
destinations, FENCE, random initial registers and memory. Every fourth program
ends in a random fault. Its encoder is checked against the GNU assembler
(`--selftest`: 3,045 instructions, 0 mismatches). Expected results come from
the ISS, and traces are compared as in §4.2.

### 4.4 How the references were themselves validated

* The ISS decoder was compared with GNU `objdump` on 25,483 distinct encodings.
  It differs in exactly two classes, both where objdump does not follow RV32I.
  objdump rejects FENCE words with nonzero reserved fields, which the spec says
  to ignore. objdump accepts `slli`/`srli` with shamt ≥ 32, which RV32I reserves.
* The assembly tests contain hand-computed expected values, and they pass on
  both the ISS and the RTL.
* The accelerator golden vectors are cross-checked inside `tb_acc` against a
  separate SV reference.

### 4.5 Do the tests find bugs? (mutation analysis)

Thirteen realistic bugs were planted one at a time and the regression was
rerun:

| Planted bug | Caught by |
|---|---|
| JALR does not clear bit 0 | `isa_jump` |
| AUIPC uses PC+4 | `isa_alu`, `isa_jump`, `c_smoke`, `fw_acc` |
| faulting instruction still writes the RF | 6 fault tests (final-state compare) |
| not-taken misaligned branch faults | `isa_branch` |
| misaligned store still written | `f_sw_misaligned`, `f_sh_misaligned` |
| LB zero-extends | `tb_lsu`, `isa_ldst`, `fw_acc` |
| SH always writes the low half | `tb_lsu`, `isa_ldst` |
| SRAI decoded as SRLI | `tb_decoder`, `isa_alu` |
| branch funct3 010/011 accepted | `tb_decoder`, `f_illegal_branch_f3` |
| accelerator uses Bᵀ | `tb_acc`, `acc_basic`, `fw_acc` |
| accumulator not restarted | `tb_acc`, `acc_basic`, `fw_acc` |
| ACC window aliases 4 KiB | `f_load_acc_hole` |
| x0 storage written, reads still masked | not caught: **equivalent mutant** (no architectural effect) |

An earlier run missed the 3rd, 5th and 9th bugs and the ACC-aliasing bug. That
led to the final-state trace dump and the region-boundary and funct3 fault
tests. Unit-level mutation runs also caught 6/6 bugs planted in the ALU,
immediate generator, branch compare and register file.

---

## 5. Running simulations

### 5.1 Make targets

| Command | Action |
|---|---|
| `make unit [SIM=vcs] [SEED=n]` | all 9 unit tests → `reports/sim/summary_<sim>.txt` |
| `make sim TB=tb_acc [SEED=n] [WAVES=1]` | one unit test (log in `reports/sim/<tb>.<sim>.log`) |
| `make prog TEST=isa_ldst` | one program; log and trace in `reports/sim/programs/` |
| `make prog TEST=f_ebreak STATUS=0 CAUSE=3` | a program expected to fault |
| `make programs` | all of `tests/programs.txt` with ISS trace comparison |
| `make random NRAND=50 SEED=1000` | random programs (seeds 1000…1049) |
| `scripts/run_all.sh` | lint (if Verilator exists) + unit + programs + random + coverage |
| `make lint` | Verilator `-Wall` on every module |
| `RF_RESET=0` (any target) | simulate the core without register-file reset |
| `SIM=iverilog` (any target) | use Icarus instead of VCS |

Each testbench prints exactly one `TEST PASSED: …` or `TEST FAILED: …` line.
The scripts parse that line, so a test that crashes or times out counts as a
failure.

### 5.2 What the VCS commands look like

The Makefile compiles each testbench once into `build/vcs-src/<tb>/simv`, then
runs it from that directory:

```sh
vcs -full64 -sverilog -timescale=1ns/1ps +incdir+tb -debug_access+all \
    -top tb_soc -Mdir=build/vcs-src/tb_soc/csrc -o build/vcs-src/tb_soc/simv -l .../compile.log \
    rtl/rv32i_pkg.sv rtl/...sv tb/sim_imem.sv tb/sim_dmem.sv tb/sim_test_dev.sv tb/tb_soc.sv
cd build/vcs-src/tb_soc && ./simv +imem=$PWD/../../../tests/isa_alu/imem.hex \
    +dmem=.../dmem.hex +expect_status=1 +expect_cause=11 +trace=.../isa_alu.rtl.trace
```

### 5.3 Waveforms

Add `WAVES=1` to write a VCD file in the build directory. For example,
`make sim TB=tb_acc WAVES=1 SIM=vcs` creates `build/vcs-src/tb_acc/tb_acc.vcd`.
Open it in GTKWave, or convert it for DVE with `vcd2vpd tb_acc.vcd tb_acc.vpd`.
Because the build uses `-debug_access+all`, you can also run
`./simv -gui` in the build directory for interactive DVE/Verdi debugging.

Signals worth adding for the milestone waveform figures:
`tb_soc.dut.u_core.{pc_q, instr, commit, rf_we_commit, rd_addr, wb_data, dmem_addr, dmem_we, dmem_be, halted}`
and `tb_soc.dut.u_acc.{busy_q, done_q, err_q, k_q, a_q, b_q, c}`.

### 5.4 Reading a failure

* Unit test: the first 20 mismatches are printed as `ERROR <what>: got … expected …`.
* Program test, wrong halt cause or status: the log shows
  `cycles=… halted=… cause=… fault_pc=… tval=…`. Use `tests/<name>/prog.dis` to
  map the PC to an instruction.
* Trace mismatch: `compare_trace.py` prints the first differing commit with
  three lines of context from both ISS and RTL, for example
  `>> 57 ISS: 00000104 00a5d533 r10=0000ffff` vs `RTL: … r10=0001ffff`.

---

## 6. ASIC implementation flow (UAH lab convention)

The flow follows the CPE 427/527 tutorials (DC, GCD "VLSI Hello World", ICC,
Lab 4): the same tools, SAED90 EDK paths, `build/` directory layout and,
where possible, the same commands. All library paths live in
`syn/scripts/common.tcl`. The defaults are blackhawk's
`/apps/designlib/SAED90_EDK/SAED_EDK90nm` and the **max** (slow) corner, as in the
GCD flow. Override them with `SAED90_EDK=...` or `LIB_CORNER=typ`.

> These scripts have not been run with the Synopsys tools yet. Their Tcl was
> executed against stubbed tool commands here, so syntax and control flow are
> checked, but the first real run on blackhawk is the actual test. Run the
> steps one at a time the first time.

### 6.1 Steps

| # | Command | Tool and script | Work directory | Key outputs |
|---|---|---|---|---|
| 1 | `make syn [DESIGN=soc_top] [CLK_NS=10]` | `dc_shell -f syn/scripts/run-dc.tcl` | `build/dc-syn/<design>/` | `output/<d>_syn.{ddc,sv,sdc,sdf,svf}`, `reports/<d>_{timing,area,power,qor,...}.rpt`, `summary.txt` |
| 2 | `make fm` | `fm_shell -f run-fm.tcl` (uses the `.svf`) | `build/dc-syn/soc_top/` | `reports/soc_top_formality.rpt`, `fm_summary.txt` |
| 3 | `make gls_syn` | VCS + `saed90nm.v` + netlist + `tb_soc` (`+define+GATE_SIM`) | `build/vcs-post-syn/` | per-program logs, `summary.txt` |
| 4 | `make par` | `icc_shell -shared_license -f run-icc.tcl` | `build/icc-par/` | `output/soc_top_par.{v,sdc,sbpf.max}`, `reports/*.rpt`, `summary.txt` |
| 5 | `make gls_par` | as step 3 with the routed netlist | `build/vcs-post-par/` | per-program logs, `summary.txt` |
| 6 | `make power [POWER_TEST=fw_acc]` | gate-level run with VCD, `vcd2saif`, `pt_shell -f run-pt.tcl` | `build/pt-pwr/` | `reports/soc_top_pwr_average.rpt`, `summary.txt` |

Each step prints the tool's one-line `SUMMARY:` (or the end of the log if it
failed). Its reports and summary are copied to `reports/impl/`, which is
tracked in git and read by `scripts/gen_report_tables.py`. Run long steps
(especially `make par`) inside `tmux`. `make clean_impl` deletes the work
directories.

**Gate-level simulation.** `tb_soc` compiled with `+define+GATE_SIM` uses only
the SoC ports: halt cause, `TEST_STATUS`, and no stores with a frozen PC after
the halt. A synthesized netlist has no internal RTL names, so the commit trace
is RTL-only. As in the tutorials, there is no SDF back-annotation (zero-delay
cell models). If timing-check violations from the cell models produce X values,
rerun with `GLS_OPTS=+notimingcheck scripts/run_gls.sh syn`.

**Power.** `make power` runs `POWER_TEST` (default `fw_acc`: accelerator
regression plus the software baseline, about 18.5k cycles) on the routed
netlist, dumps a VCD of `tb_soc.dut`, converts it with `vcd2saif`, and runs
PrimeTime PX in averaged mode with the routed parasitics, exactly as in the GCD
tutorial. `PT_TIME_BASED=1 make power` adds the time-based analysis.

Other environment options: `T_IMEM_NS`, `T_DMEM_NS` (memory budgets, default
1.5 ns), `COMPILE=ultra` (`compile_ultra` in place of the lab's
`compile -map_effort medium -area_effort medium`), `RF_RESET=0` (area study),
`CORE_UTIL` (ICC, default 0.6).

### 6.2 Constraint methodology (why the single-cycle path needs budgets)

Both memories lie outside the synthesis boundary, but the real single-cycle
path runs through **both** of them:

```
PC reg -> imem_addr ~~IMEM~~> imem_rdata -> decode/RF/ALU -> dmem_addr ~~DMEM~~> dmem_rdata -> align/extend -> RF
```

The script gives each memory a fixed access budget and splits the remaining
logic time L = T − T_IMEM − T_DMEM over the three in-core segments
(5 % / 60 % / 35 %). From that split it derives the input and output delays:
`imem_rdata` arrives at 0.05L + T_IMEM, the data-bus outputs are required
T_DMEM + 0.35L before the edge, and `dmem_rdata` arrives at T − 0.35L. Paths
that don't touch a memory, such as instruction → ALU → RF, are timed against
the full cycle automatically. **Always quote an achieved clock period together
with `reports/budget.rpt`.** Clock uncertainty is 5 % of T, the clock and reset
networks are ideal (pre-CTS), and the asynchronous reset input is a false path.

For `acc_top` alone, its bus inputs are given 60 % of the cycle as input delay
(they come from the core's ALU) and `rdata` is required 30 % before the edge.
`soc_top` is the most meaningful result: there DC times the real paths through
the address decoder, accelerator read mux and fault logic.

### 6.3 Suggested comparisons for the report

1. **Core vs accelerator area:** `make syn DESIGN=rv32i_core` vs `DESIGN=acc_top`
   (MAC-array overhead; four 8×8 multipliers and four 32-bit accumulators).
2. **Achievable clock:** `make sweep DESIGN=soc_top`, and the same sweep with
   `T_IMEM_NS=1.0 T_DMEM_NS=1.0` and `2.0` to show how much the memory budget
   dominates. The table is written to `reports/impl/sweep_soc_top.txt`.
3. **Register-file reset:** `make syn DESIGN=rv32i_core` vs
   `RF_RESET=0 make syn DESIGN=rv32i_core` (992 flops with and without
   asynchronous reset; copy the first summary before running the second).
4. **Synthesis vs. layout:** compare `reports/impl/dc-syn/soc_top/summary.txt`
   (wire-load estimate) with `reports/impl/icc-par/summary.txt` (routed).
5. **Accelerator speedup:** from simulation (§8.3), with area cost from item 1 and
   energy per product from `make power`.

---

## 7. Software flow

Programs are already built, so you only need this if you change them.

```sh
make sw           # = make -C sw ; needs riscv64-unknown-elf-gcc (or CROSS=riscv32-unknown-elf-)
make -C sw isa_ldst
```

* `sw/common/link.ld` places `.text` in IMEM and **everything that is loaded**
  (`.rodata`, `.data`, `.bss`, stack) in DMEM, because IMEM is fetch-only.
* `sw/common/crt0.S` sets `sp = 0x0001_1000`, clears `.bss` and calls
  `main`. It then writes `TEST_STATUS = 1` if `main` returns 0, otherwise
  `0x8000_0000 | ret`, and executes `ECALL`.
* `scripts/elf2hex.py` writes `$readmemh` images from the ELF program headers.
  `sw/Makefile` checks the byte order of every image: word 0 of `imem.hex` must
  equal the first instruction that objdump shows.
* Assembly tests use `CHECK reg, value, id`. On failure they write
  `TEST_STATUS = 0xBAD00000 | id`.
* To add a program: put `foo.S` in `sw/asm/` (or `foo.c` in `sw/c/`), run
  `make sw`, and add a line `foo 1 11 yes` to `tests/programs.txt`. Use `no` in
  the last column if it touches the accelerator or `CYCLE`, which the ISS does
  not model.
* New random programs need no toolchain:
  `python3 model/gen_random_prog.py --seed 42 -o tests/random/rand_42 [--fault random]`.

---

## 8. Results obtained so far

All numbers below come from actual runs in the development environment
(Icarus Verilog 12.0, Verilator 5.020, riscv64-unknown-elf-gcc 13.2.0,
Python 3). Logs are in `reports/`. **No VCS or Design Compiler results exist
yet.** Those runs are yours to do (§1, §6).

### 8.1 Regression (`scripts/run_all.sh`, `SIM=iverilog`)

| Stage | Result |
|---|---|
| Verilator `-Wall` lint, all 12 modules | clean: no warnings, no latch (`LATCH`) or loop (`UNOPTFLAT`) reports |
| Unit tests | 9/9 pass, 482,927 checks (seed 1); also passed on seeds 7 and 123456 |
| Programs | 36/36 pass; 34 of them also have identical ISS traces |
| Random programs | 40/40 pass (seeds 1–40, 22,640 commits, 10 ending in a fault) |
| `RF_RESET=0` variant | 36/36 programs and random programs pass |
| Instruction coverage (random traces) | every RV32I instruction executed (hundreds of times each); both directions of every branch; all byte-lane store patterns; 6 halt causes; directed tests add the other 3 |

### 8.2 Program cycle counts (single-cycle core: CPI = 1)

| Program | Cycles to halt | Instructions retired |
|---|---|---|
| `isa_alu` | 186 | 183 |
| `acc_basic` | 141 | 138 |
| `c_smoke` | 15,280 | 15,277 |
| `fw_acc` (32 vectors on HW + SW, plus timing) | 18,513 | 18,510 |

(Cycles as counted by `tb_soc` = retired + 2 reset-synchronizer cycles + the halting cycle.)

### 8.3 Accelerator speedup (measured by `fw_acc` with the `CYCLE` register)

| One 2×2 INT8 product | Software (shift-and-add MUL) | Accelerator (incl. MMIO) | Speedup |
|---|---|---|---|
| all elements −128 (worst case for shift-and-add) | 486 cycles | 52 cycles | 9.3× |
| random vector | 440 cycles | 54 cycles | 8.1× |

Only 2 of the ~52 accelerator cycles are MAC computation. The rest is operand
packing, 3 MMIO stores, the status poll, 4 MMIO loads and call overhead. That
is the classic argument for wider accelerator interfaces and larger arrays,
because they amortize the fixed MMIO cost (§10).

---

## 9. Design decisions and trade-offs

| Decision | Alternative | Why this choice |
|---|---|---|
| Faults halt with `mcause`-numbered causes | full trap/CSR support | spec scope: Zicsr excluded; numbering is self-documenting and future-proof |
| `fault_tval` output | only cause + PC | costs 32 flops, makes every fault self-explanatory in logs |
| Shared 33-bit adder for ADD/SUB/SLT/SLTU | separate subtractor/comparators | less area; SLT/SLTU come from the carry/sign |
| Dedicated branch comparator | reuse the ALU subtractor | keeps the ALU off the branch-decision path; simpler control (area study candidate) |
| Separate PC+imm adder | route through the ALU | ALU is busy with JALR/address; avoids a mux on the ALU input |
| Store data replicated across lanes | shift by `addr[1:0]·8` | no shifter; `be` selects the lane |
| Register-file reset (default on) | no reset (`RF_RESET=0`) | deterministic simulation; reset-free variant kept for area comparison |
| A/B registers = operand capture; accumulators = results | dedicated capture/result registers | saves about 190 flops (64 capture + 128 result); write-blocking while BUSY guarantees stability |
| Broadcast 2×2 array, 2-cycle latency | skewed systolic array | simplest correct form for N = 2; systolic form is the scalable long-term version |
| RAZ/WI holes inside MMIO windows; faults outside | fault on every unused offset | smaller decoder; holes still fault at window boundaries (tested) |
| `soc_addr_decoder` full 32-bit compare | partial decode with aliasing | no aliasing, so stray pointers fault instead of corrupting MMIO |

---

## 10. Known limitations and next steps

* **Not compliant with the RISC-V privileged architecture**: no CSRs, traps,
  interrupts or counters. Exceptions halt the core (spec §2). The official
  `riscv-tests`/`riscv-arch-test` suites need trap handling, so they are not
  used. The ISS-based comparison plays their role here.
* **ISS limits**: the ISS does not model the accelerator or `CYCLE`, so
  `acc_basic` and `fw_acc` are self-checking only (they use Python golden data).
* **Power**: `report_power` without switching activity is only a rough
  estimate. For a better number, dump SAIF from VCS (`$set_toggle_region` /
  `$toggle_start` / `$toggle_stop` / `$toggle_report` in `tb_soc`, or VCS
  `-saif` options), then use `read_saif` in DC before `report_power`.
* **Gate-level simulation** is not set up. `tb_soc`'s invariant checks and
  trace writer use hierarchical references to RTL-internal signals
  (`dut.u_core.*`). To simulate the DC netlist with the SAED90 Verilog cell
  models, those blocks would first need to be guarded by a `` `define ``, and
  the pass/fail judgement would come from `halted`, `fault_cause` and
  `TEST_STATUS` only.
* **Longest path**: as a single-cycle design, the clock period is bounded by
  IMEM + decode + RF + ALU + DMEM + align + RF setup. Pipelining (a long-term
  goal) is the real fix.

Natural next steps after the course: a parameterized N×N systolic array with
operand buffers and tiling; a wider or DMA-style accelerator interface to
amortize the MMIO overhead in §8.3; a 5-stage pipelined core reusing these
modules and verified with the same trace comparison; SAIF-based power; and
OpenROAD/LibreLane place-and-route.

---

## 11. Milestone 1 deliverable checklist

| Item (course spec §4) | Status | Evidence |
|---|---|---|
| (i) ISA + MMIO spec, frozen memory/register map | done | `docs/spec_isa_mmio.pdf` v1.1 |
| (ii) CPU RTL: PC, decoder, imm gen, RF, ALU, load/store, control | done | `rtl/rv32i_*.sv` |
| (iii) Self-checking CPU and MAC-PE testbenches with passing logs | done (Icarus); **VCS logs to be produced** | `reports/sim/`, run `make unit programs` with VCS |
| (iv) 2×2 MAC datapath + controller + register interface | done (beyond preliminary: verified and integrated) | `rtl/acc_*.sv`, `tb_acc`, `acc_basic`, `fw_acc` |
| (v) Early synthesis / timing baseline | **scripts ready; run `make syn`** | `syn/scripts/`, §6 |
| Submission files `rtl/ tb/ sw/ tests/ scripts/ reports/` | present | this archive |
| Milestone PDF (waveforms, test summaries, remaining tasks) | your write-up; use §5.3, §8 and `reports/summary_vcs.txt` | — |

The integration test planned for the second half of the course (an RV32I program
that configures the accelerator, polls DONE and checks results) already works:
`acc_basic` and `fw_acc`.

---

## 12. Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| VCS reports `rv32i_pkg` as unknown/undefined | `rtl/rv32i_pkg.sv` must be compiled first (the Makefile does this) |
| VCS: `-full64` not recognised | 32-bit installation: remove `-full64` in the Makefile `COMPILE` line |
| `tb_decoder`/`tb_acc`: `loaded 0 vectors` | run from the repository root (`make sim …`), or `make vectors` |
| `sim_imem: WARNING no +imem` | use `make prog TEST=…`, or pass `+imem=<absolute path>` |
| Program test `halt cause` mismatch | check `tests/<name>/prog.dis` at `fault_pc`; compare with `reports/sim/programs/<name>.iss.trace` |
| `dc_shell not found` (or `fm_shell`, `icc_shell`, `pt_shell`) | `source /apps/synopsys2023/synopsys2023.bashrc` |
| `ERROR: library .../saed90nm_max.db not found` | set `SAED90_EDK` to your `SAED_EDK90nm` directory |
| A step prints `FAILED: no SUMMARY line` | read the log it names (`build/<stage>/*.log`); send the first `Error:` lines |
| ICC: `write_verilog` netlist contains filler cells and VCS can't find `SHFILL2` | the script tries `-no_physical_only_cells`/`-no_core_filler_cells`; remove `SHFILL*` instances or tell me your ICC version |
| Gate-level run gives X values / timing-check violations | `GLS_OPTS=+notimingcheck scripts/run_gls.sh syn` |
| DC reports latches > 0 | should not happen (Verilator reports no latches); send `reports/impl/dc-syn/<design>/reports/<design>_latches.rpt` |
| `make sw` fails: `cannot find -lgcc` | the toolchain lacks the rv32i/ilp32 multilib; use the pre-built images or a `riscv32-unknown-elf` toolchain |
