# Speaker notes — "A Verified RV32I SoC with a 2×2 INT8 MAC Accelerator"

About 50 seconds per slide, 12 slides, about 10 minutes in total. Every number here is in
`docs/report/RESULTS_INDEX.md`.

---

## 1. Title (≈30 s)

Good morning. I'm Md Ashraf Hossain Ifty, and this is my CPE 527 project: a small system-on-chip
with a RISC-V processor and a matrix-multiply accelerator. I took it all the way from a written
specification to a routed layout in the SAED90 library. In the next ten minutes I'll cover the
architecture, how I verified it, how it was implemented, and three findings that surprised me.

## 2. Problem and goal (≈50 s)

A general-purpose CPU with a small fixed-function accelerator is everywhere, from microcontrollers
to machine-learning chips. The CPU runs the control code, and the accelerator does the arithmetic.
My goal was to build one end to end. I didn't want to stop at RTL; I wanted to see what each
decision costs in area, timing and power, and how much speedup you actually get. I also set one
rule for myself: every number I report comes from a tool log. I don't type numbers in by hand.
You'll see that rule matter later, because the logs disagree with each other in an interesting way.

## 3. System architecture (≈55 s)

Here is the whole system. The dashed box is the synthesis boundary, `soc_top`. Inside it are the
RV32I core, a reset synchronizer, the address decoder with its read multiplexer, and the
accelerator, `acc_top`. The accelerator has a register bank and a two-by-two array of MAC
processing elements. Outside the boundary, in grey, are the instruction memory, the data memory
and a test device. These are simulation models, so they aren't synthesized. The processor talks to
everything through one address space: data memory, the accelerator registers and the test device
are all just addresses. Decoding compares all 32 address bits, so a stray pointer faults instead of
silently landing on a peripheral.

## 4. Core and accelerator (≈50 s)

The core is single-cycle: one instruction commits on every clock edge, so the clock period has to
cover fetch, decode, register read, ALU, memory and write-back. A key property is the precise halt.
If an instruction faults, for example with a misaligned address or an illegal encoding, it writes
nothing, and the core latches the cause code and the faulting PC. The accelerator is
output-stationary: each processing element keeps one element of C and accumulates into it, while
A and B are broadcast. Software writes A and B, writes START, and two cycles later DONE is set.
Remember that number, two cycles.

## 5. Verification approach (≈55 s)

Verification has three layers. Unit testbenches test each module, exhaustively where possible; for
example, the multiplier sees every INT8 pair. Directed programs cover every instruction and every
fault cause. Constrained-random programs add volume. The key idea is the independent reference: a
Python instruction-set simulator that I wrote from the specification, not from the RTL. Both run the
same program, and a script requires the traces to be identical, every commit, plus the final
register file and memory. Finally, mutation analysis: I planted realistic bugs one at a time and
checked that the tests caught them. Some first got through, and that is why the final-state
comparison exists.

## 6. Verification results (≈45 s)

The results. All nine unit testbenches pass, with 482,927 checks. All 36 programs pass. Random
programs match the simulator: 20 out of 20 in VCS and 40 out of 40 in Icarus. After synthesis,
Formality proved the netlist equivalent to the RTL, with zero failing compare points. I also re-ran
all 36 programs on the gate-level netlist, both after synthesis and after place and route, and they
all pass. So functionally, the layout does what the specification says.

## 7. Implementation flow (≈55 s)

This is the Synopsys flow from the course labs, at the slow corner and a 10-nanosecond clock
target. Design Compiler synthesizes; Formality checks equivalence; then there are gate-level
simulations; IC Compiler places, builds the clock tree and routes; then come gate-level simulations
again and power analysis with real switching activity. Two details matter. First, the memories are
outside the boundary but sit on the critical path, so I gave each one a fixed 1.5-nanosecond budget
and turned that into port constraints. Second, PrimeTime didn't work on the lab server: it
aborted, so I computed power in IC Compiler with the same activity file. The report says so
explicitly.

## 8. Synthesis, place & route and power (≈55 s)

Here are the implementation numbers. Look at the first row. Design Compiler says the worst setup
slack is minus 66.963 nanoseconds. After routing, IC Compiler says minus 2.475. Same design, same
constraint. Hold is met in both. Cell area is about the same before and after layout. The routed
design is clean: 59.72 percent utilization and zero routing DRCs. Power, with activity from the
accelerator workload, is 1.5072 milliwatts dynamic and 749.3384 microwatts leakage. And the area
line at the bottom: the core is 79.5 percent of the area, and the register file alone is 53.4
percent. The accelerator is only 18.8 percent.

## 9. Accelerator speedup (≈50 s)

Speedup. The firmware measures one two-by-two product with a cycle counter, once in software and
once on the accelerator. The core has no multiplier, so software uses shift-and-add. With all
elements at minus 128, software takes 486 cycles and the accelerator 52, which is 9.3 times faster.
For a random vector it's 440 versus 54, 8.1 times. That's a good result, but look at the orange
bars. Fifty-two cycles, for hardware that needs two. Hold that thought for the next slide.

## 10. Key findings (≈60 s)

Three findings. First, the routed critical path goes through the register-file read, the ALU adder
and the address decoder, 6.17 nanoseconds of logic. That's the defining chain of a single-cycle
core, not a local mistake. Second, Design Compiler was very pessimistic. It used large wire-load
models for a big flat hierarchy, and single cells on its worst path take several nanoseconds; after
routing, the same kinds of cells take well under a nanosecond. Its worst path also shows a control
dependency: the branch comparator feeds the register-file write enable through the precise-halt
logic. Third, MMIO dominates the accelerator: the array needs 2 cycles, and the other 50 go to
loads, stores and polling.

## 11. Demo (≈50 s)

The demo runs the firmware benchmark: `make prog TEST=fw_acc`. On the left is the output from the
logged run. The four VALUE lines are the measured cycles: 486 and 52, then 440 and 54. The run takes
18513 cycles and ends with TEST PASSED, 37034 checks. On the right is the waveform of one
accelerator transaction: the START store to address 0x4000_0000, BUSY for exactly two cycles, then
DONE, with the STATUS polls around it. If the room has VCS, I run the command live; otherwise this
slide shows the recorded result.

## 12. Conclusion and next steps (≈50 s)

To conclude: a specification-first SoC, verified against an independent model with whole-state
trace comparison, and taken to a routed, DRC-clean layout. The routed design misses 10 nanoseconds
by 2.475, on the path a single-cycle core is expected to be limited by. Next steps: a clock-period
sweep and topographical synthesis to settle the DC-versus-ICC gap, timing-annotated gate-level
simulation and more corners, and then a pipelined core and a larger systolic array with DMA, so that
data movement stops dominating. Thank you; I'm happy to take questions.
