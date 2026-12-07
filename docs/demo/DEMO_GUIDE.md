# Live demo guide (~3 minutes, blackhawk over SSH, terminal only)

The demo shows four things in a terminal:
1. the accelerator firmware's measured speedup;
2. a fault test that ends in a precise halt;
3. a commit-trace comparison against the independent Python ISS;
4. the full regression summary.

Everything is driven by [`scripts/demo.sh`](../../scripts/demo.sh), which pauses before each
step. There is no GUI over SSH, so there is no DVE: the waveforms are shown from the slides (see
"Waveforms" below).

All outputs quoted here are copied from the captured logs in [`backup/`](backup/), so a live run
should print the same lines.

---

## 1. Preparation checklist

**The day before**
- [ ] `ssh <user>@blackhawk…` works from the presentation laptop. Test the exact network you will
      use (eduroam or VPN).
- [ ] `cd ~/…/rv32i_soc && git pull` to get the current `main`.
- [ ] `source /apps/synopsys2023/synopsys2023.bashrc`, then `which vcs` prints a path.
- [ ] `scripts/demo.sh --prepare`. This compiles `tb_soc` once, does a dry run of every step, and
      ends with `ready`. The live steps then run the pre-built `build/vcs-src/tb_soc/simv`
      directly, so there is **no compile wait** during the talk. A plain `make prog` recompiles on
      every call.
- [ ] `NOPAUSE=1 scripts/demo.sh` runs the whole demo once without pauses. Check that it matches
      the expected output below.
- [ ] `NOPAUSE=1 scripts/demo.sh --backup` checks that the fallback works too. It needs no tools,
      so also run it on the laptop.

**15 minutes before**
- [ ] Open the SSH session inside `tmux new -s demo`, so a dropped connection doesn't lose
      anything: reconnect with `tmux attach -t demo`.
- [ ] Source the Synopsys setup, `cd` to the repo and run `scripts/demo.sh --prepare` again. That
      also confirms that a VCS license is available right now.
- [ ] Set the terminal font to ≥ 18 pt, use a window ≥ 110 columns wide, choose a dark or light
      theme with high contrast, and run `clear`.
- [ ] Have a second local terminal ready in the repo for the fallback
      (`scripts/demo.sh --backup`), and have the slides open at slide 11 (Demo).

---

## 2. Running order and timing (total ≈ 3:00)

| Time | Step | What you do |
|---|---|---|
| 0:00–0:15 | Intro | "Everything runs on the lab server; I'll press Enter for each step." Then run `scripts/demo.sh`. |
| 0:15–1:05 | 1. Accelerator firmware | Enter, then point at the four VALUE lines. |
| 1:05–1:50 | 2. Fault test | Point at the `sw` at 0x18, Enter, then point at cause, PC and tval. |
| 1:50–2:25 | 3. Trace comparison | Enter, then point at HALT, the unchanged DMEM words and `identical`. |
| 2:25–2:50 | 4. Regression summary | Enter, then read the five summary lines. |
| 2:50–3:00 | Wrap-up | Switch to the slide 11 waveform: "here is that transaction in time." |

To run a single step again: `scripts/demo.sh 2`. Steps can be combined, for example
`scripts/demo.sh 1 3`.

---

## 3. Steps, commands and expected output

### Step 1: accelerator firmware (`make prog TEST=fw_acc`)

The script runs the equivalent of `make prog TEST=fw_acc` from the pre-built binary, then shows
the measurement lines. Expected output (from [`backup/fw_acc.vcs.log`](backup/fw_acc.vcs.log)):

```
VALUE: 0x000001e6 (486)
VALUE: 0x00000034 (52)
VALUE: 0x000001b8 (440)
VALUE: 0x00000036 (54)
cycles=18513 retired=18510 halted=1 cause=11 fault_pc=00000044 tval=00000000
TEST PASSED: tb_soc (37034 checks, seed 1)
```

A live run without `+quiet` also prints the firmware's console line
`fw_acc: cycles sw(-128 case), acc(-128 case), sw(random), acc(random):`, which gives the order of
the VALUE lines ([sw/c/fw_acc.c:99](../../sw/c/fw_acc.c#L99)).

**Say:** "Software takes 486 cycles for one 2×2 product with all elements at −128; the
accelerator takes 52, which is 9.3×. With a random vector it's 440 against 54, which is 8.1×. The
array itself needs only 2 of those 52 cycles. The rest is loads, stores and polling over the bus."

### Step 2: fault test, precise halt (`make prog TEST=f_sw_misaligned STATUS=0 CAUSE=6`)

The script first shows the faulting instruction from `tests/f_sw_misaligned/prog.dis`:

```
  14:	fff00313          	addi	x6,x0,-1
  18:	0062a323          	sw	x6,6(x5) # 10006 <__bss_end+0x6>
  1c:	deadc537          	lui	x10,0xdeadc
```

Expected result (from [`backup/f_sw_misaligned.vcs.log`](backup/f_sw_misaligned.vcs.log)):

```
cycles=9 retired=6 halted=1 cause=6 fault_pc=00000018 tval=00010006
TEST_STATUS=00000000 (written=0)
TEST PASSED: tb_soc (26 checks, seed 1)
```

**Say:** "A word store to 0x00010006, which isn't word-aligned. The core halts with cause 6
(store address misaligned, the RISC-V `mcause` number), the PC of the store (0x18), and the bad
address in `tval`. Six instructions retired; the store did not. That's the precise halt. The
testbench expects exactly this cause, and that the program never reports success."

### Step 3: trace comparison against the reference model

The command (the script prints and runs it on the trace written in step 2):

```
python3 scripts/compare_trace.py --imem tests/f_sw_misaligned/imem.hex \
    --dmem tests/f_sw_misaligned/dmem.hex --rtl build/demo/f_sw_misaligned.rtl.trace
```

Expected output: the first commits, the halt line, the final DMEM words around the faulting
address, then the verdict:

```
00000000 5a5a6537 r10=5a5a6000
00000004 a5a50513 r10=5a5a5a5a
00000008 000103b7 r7=00010000
0000000c 00a3a023 st 00010000 f 5a5a5a5a
00000010 000102b7 r5=00010000
00000014 fff00313 r6=ffffffff
HALT cause=6 pc=00000018 tval=00010006
FINAL dmem[00010000]=5a5a5a5a
FINAL dmem[00010004]=00000000
FINAL dmem[00010008]=00000000
TEST PASSED: trace f_sw_misaligned (6 commits + final x1-x31/DMEM identical, HALT cause=6 pc=00000018 tval=00010006)
```

**Say:** "This is the RTL's commit trace: one line per instruction, then the halt and the full
final state. The Python simulator, written from the specification and not from the RTL, ran the
same image, and every line is identical. The final memory matters: the words at 0x10004 and
0x10008 are still zero, so the faulting store never reached memory, even though it never appears
as a commit."

If someone asks what a failure looks like, show [`backup/compare_mismatch_example.txt`](backup/compare_mismatch_example.txt):
`cat docs/demo/backup/compare_mismatch_example.txt`. It is clearly labelled as made by editing
one value in a copy of the trace, not by a real bug.

### Step 4: regression summary

The script shows the headline lines of the last full regression (`scripts/run_all.sh`, saved in
`reports/summary_vcs.txt`). A full rerun takes longer than the whole demo, so it is not run live.

```
 RV32I SoC full regression   sim=vcs   2026-12-06T17:16:35-06:00
ALL TESTS PASSED
ALL 36 PROGRAMS PASSED
ALL 20 RANDOM PROGRAMS PASSED
coverage holes: none
OVERALL: PASS
```

**Say:** "Nine unit testbenches with 482,927 checks, 36 programs, and 20 random programs, all
compared with the reference model, plus the gate-level reruns of all 36 programs on the
synthesized and routed netlists."

---

## 4. Waveforms (instead of DVE)

There is no X display over SSH, and the demo doesn't need one. The waveforms were dumped by VCS
(`docs/report/waves/*.vcd`) and drawn offline by `make figures`:

| Show | File | Where |
|---|---|---|
| One accelerator transaction in the SoC (START store, BUSY for 2 cycles, STATUS polls) | `docs/report/figures/soc_acc.pdf` | slide 11 (Demo) and paper Fig. 6 |
| START → DONE inside the accelerator with C00–C11 | `docs/report/figures/acc_transaction.pdf` | open the PDF on the laptop |
| Branches: raw `br_taken` vs `is_branch` / `redirect` | `docs/report/figures/soc_branch.pdf` | paper Fig. 7 |

At the end of step 1 or at the wrap-up, switch to slide 11: "This is the same transaction in time:
the START store, BUSY for exactly two cycles, then DONE."

---

## 5. Fallback plan

| Problem | What to do |
|---|---|
| Server unreachable or SSH hangs (> 15 s) | In the local terminal: `scripts/demo.sh --backup`. Same steps and pauses, same output, from `docs/demo/backup/`. Say: "the server isn't reachable, so here are the captured logs from the last run." |
| VCS license unavailable (`simv` exits with a license error) | `scripts/demo.sh --backup` (or from the failed step on, e.g. `--backup 2 3 4`). Without a license there is no fresh RTL trace, so step 3 shows the captured comparison. |
| `--prepare` failed (compile error, missing `vcs`) | Check `source /apps/synopsys2023/synopsys2023.bashrc`; otherwise use `--backup`. |
| A step prints something unexpected | Don't debug live. Say so, then show the same step with `scripts/demo.sh --backup N`. |
| No laptop terminal at all | Slide 11 shows the `fw_acc` output and the waveform. |

The contents of [`backup/`](backup/):
- `fw_acc.vcs.log`, `f_sw_misaligned.vcs.log`, `isa_branch.vcs.log`: VCS logs from the last
  regression (`reports/sim/programs/`, 2026-12-06).
- `summary_vcs.txt`: the full regression summary (`reports/summary_vcs.txt`).
- `f_sw_misaligned.iss.trace`: the reference model's trace. The RTL trace is identical, per the
  logged comparison. RTL traces are not kept in git.
- `compare_f_sw_misaligned.txt`: the trace-comparison verdict from that regression run.
- `compare_mismatch_example.txt`: a synthetic mismatch, made by editing a copy of the trace,
  to show what a failure report looks like.

---

## 6. Likely questions (short answer outlines)

1. **Why is the accelerator only 9.3× faster if it does the multiply in 2 cycles?**
   MMIO overhead: 52 cycles in total, of which 2 are the array and 50 are bus accesses (A and B
   stores, START, STATUS poll, four C loads) plus call overhead. Remedies: wider or burst
   transfers, DMA, or a larger array to amortize the cost.

2. **How do you know the reference model isn't wrong in the same way as the RTL?**
   It was written from the specification, not from the RTL. Its decoder was cross-checked against
   GNU `objdump`, the random-program encoder against the GNU assembler, and the ISA tests carry
   hand-computed expected values that pass on both.

3. **What does "precise halt" guarantee?**
   The faulting instruction writes no register, no memory and no MMIO register, and the PC holds.
   The core latches cause, PC and `tval` until reset. Step 3 proves it through the final-state
   comparison.

4. **Did the tests find real bugs? How do you know they're strong enough?**
   Mutation analysis: realistic bugs were planted one at a time, and the only one not caught has
   no architectural effect. Early misses led to the final-state dump and the boundary fault tests.

5. **Does it meet 10 ns?**
   No. After routing, the worst slack is −2.475 ns, on the path from register-file read through
   the ALU adder and address decoder (6.17 ns of logic) to an output that has a memory budget
   behind it. Hold is met (0.267 ns), with 0 routing DRCs.

6. **Why did Design Compiler report −66.963 ns?**
   DC used large wire-load models for a big flat hierarchy, and single cells on its path take
   several ns. After routing, cells take 0.06–0.55 ns. This is consistent with pessimistic wire
   loads, but not proven; topographical synthesis would confirm it.

7. **Why does a branch comparator end up on the register-write path?**
   A taken branch to a misaligned target is a fault, and a fault blocks the commit that gates the
   register write. Branches never write `rd`, so that term could be left out of the write enable.

8. **Is the gate-level simulation timing-accurate?**
   No: it is zero-delay, with no SDF. It checks that the netlists are functionally correct (36/36
   programs both post-synthesis and post-route), and Formality proves equivalence separately.

9. **Why was power computed in IC Compiler instead of PrimeTime?**
   PrimeTime failed on the RHEL 9 server: first a library-loading error, which has a workaround,
   then an abort with a stack trace. ICC used the same SAIF activity and the routed parasitics:
   1.5072 mW dynamic and 749.3384 µW leakage.

10. **What would you do next?**
    A clock-period sweep and topographical synthesis, SDF-annotated gate-level simulation, more
    corners, then a pipelined core and an N×N systolic array with DMA, verified with the same
    trace comparison.
