# Results index: every quantitative result and where it comes from

Each value is copied exactly from the cited file and line. Paths are relative to this
directory (`docs/report/`). Values marked **derived** are not in any file. The arithmetic that
produced each one is shown next to it, and it uses only cited numbers. Nothing here is an estimate.

The `generated/*.tex` tables are produced from these files by
`scripts/gen_report_tables.py`. They are consumers of the logs, not sources, so they are cited
only where the script itself derives a number.

Source abbreviations used below:

| Tag | File |
|---|---|
| VCS | [reports/summary_vcs.txt](../../reports/summary_vcs.txt) |
| IVL | [reports/summary_iverilog.txt](../../reports/summary_iverilog.txt) |
| DCS | [reports/impl/dc-syn/soc_top/summary.txt](../../reports/impl/dc-syn/soc_top/summary.txt) |
| DCQ | [reports/impl/dc-syn/soc_top/reports/soc_top_qor.rpt](../../reports/impl/dc-syn/soc_top/reports/soc_top_qor.rpt) |
| DCA | [reports/impl/dc-syn/soc_top/reports/soc_top_area.rpt](../../reports/impl/dc-syn/soc_top/reports/soc_top_area.rpt) |
| DCT | [reports/impl/dc-syn/soc_top/reports/soc_top_timing.rpt](../../reports/impl/dc-syn/soc_top/reports/soc_top_timing.rpt) |
| DCH | [reports/impl/dc-syn/soc_top/reports/soc_top_timing_hold.rpt](../../reports/impl/dc-syn/soc_top/reports/soc_top_timing_hold.rpt) |
| DCB | [reports/impl/dc-syn/soc_top/reports/soc_top_budget.rpt](../../reports/impl/dc-syn/soc_top/reports/soc_top_budget.rpt) |
| DCP | [reports/impl/dc-syn/soc_top/reports/soc_top_power.rpt](../../reports/impl/dc-syn/soc_top/reports/soc_top_power.rpt) |
| FM | [reports/impl/dc-syn/soc_top/soc_top_formality.rpt](../../reports/impl/dc-syn/soc_top/soc_top_formality.rpt) |
| GS | [reports/impl/gls_syn_summary.txt](../../reports/impl/gls_syn_summary.txt) |
| GP | [reports/impl/gls_par_summary.txt](../../reports/impl/gls_par_summary.txt) |
| ICS | [reports/impl/icc-par/summary.txt](../../reports/impl/icc-par/summary.txt) |
| ICQ | [reports/impl/icc-par/reports/soc_top_route_qor.rpt](../../reports/impl/icc-par/reports/soc_top_route_qor.rpt) |
| ICT | [reports/impl/icc-par/reports/soc_top_route_setup.rpt](../../reports/impl/icc-par/reports/soc_top_route_setup.rpt) |
| ICH | [reports/impl/icc-par/reports/soc_top_route_hold.rpt](../../reports/impl/icc-par/reports/soc_top_route_hold.rpt) |
| ICU | [reports/impl/icc-par/reports/soc_top_route_util.rpt](../../reports/impl/icc-par/reports/soc_top_route_util.rpt) |
| ICV | [reports/impl/icc-par/reports/soc_top_verify_route.rpt](../../reports/impl/icc-par/reports/soc_top_verify_route.rpt) |
| ICC | [reports/impl/icc-par/reports/soc_top_cts_qor.rpt](../../reports/impl/icc-par/reports/soc_top_cts_qor.rpt) |
| ICP | [reports/impl/icc-par/reports/soc_top_route_power.rpt](../../reports/impl/icc-par/reports/soc_top_route_power.rpt) |
| PWS | [reports/impl/pt-pwr/summary.txt](../../reports/impl/pt-pwr/summary.txt) |
| PW | [reports/impl/pt-pwr/reports/soc_top_icc_pwr.rpt](../../reports/impl/pt-pwr/reports/soc_top_icc_pwr.rpt) |
| PWH | [reports/impl/pt-pwr/reports/soc_top_icc_pwr_hier.rpt](../../reports/impl/pt-pwr/reports/soc_top_icc_pwr_hier.rpt) |
| SAIF | [reports/impl/pt-pwr/reports/soc_top_icc_saif.rpt](../../reports/impl/pt-pwr/reports/soc_top_icc_saif.rpt) |

---

## 0. Provenance

| Item | Value | Source |
|---|---|---|
| VCS regression run | 2026-12-06T17:16:35-06:00 | VCS:2 |
| Icarus regression run | 2026-12-06T13:52:21-06:00 | IVL:2 |
| DC version / date | V-2023.12-SP5, Sun Dec 6 14:14:20 2026 | DCA:5-6 |
| Library | saed90nm_max (SAED90 EDK) | DCA:11 |
| Operating condition | WORST, 0.7 V global operating voltage | PW:16, PW:61 |
| ICC route reports date | Sun Dec 6 16:07:03 2026 | ICQ:6 |
| Power report date | Sun Dec 6 16:39:16 2026 | PW:7 |
| Spec version | v1.1 | [docs/spec_isa_mmio.tex:36](../spec_isa_mmio.tex#L36) |

## 1. Verification

### 1.1 Unit testbenches (seed 1; identical counts in VCS and Icarus)

| Testbench | Checks | Source (VCS / IVL) |
|---|---|---|
| tb_alu | 20215 | VCS:6 / IVL:7 |
| tb_imm_gen | 25020 | VCS:7 / IVL:8 |
| tb_branch_cmp | 20603 | VCS:8 / IVL:9 |
| tb_regfile | 40198 | VCS:9 / IVL:10 |
| tb_regfile_noreset | 40134 | VCS:10 / IVL:11 |
| tb_decoder | 41948 | VCS:11 / IVL:12 |
| tb_lsu | 62005 | VCS:12 / IVL:13 |
| tb_acc_pe | 196609 | VCS:13 / IVL:14 |
| tb_acc | 36195 | VCS:14 / IVL:15 |
| Result | ALL TESTS PASSED (9/9) | VCS:15 / IVL:16 |
| Total checks | **derived** 482,927 = 20215+25020+20603+40198+40134+41948+62005+196609+36195. The script writes the same value to [generated/macros.tex:4](generated/macros.tex#L4) | — |

### 1.2 Programs (tests/programs.txt) and ISS trace comparison

| Item | Value | Source |
|---|---|---|
| Programs passed (VCS) | ALL 36 PROGRAMS PASSED | VCS:53 |
| Programs passed (Icarus) | ALL 36 PROGRAMS PASSED | IVL:54 |
| isa_alu | 380 checks, 183 commits identical to ISS | VCS:17 |
| isa_branch | 184 checks, 85 commits | VCS:18 |
| isa_jump | 122 checks, 54 commits | VCS:19 |
| isa_ldst | 292 checks, 139 commits | VCS:20 |
| isa_misc | 322 checks, 154 commits | VCS:21 |
| 28 fault-injection tests | 22–26 checks, 4–6 commits each, all expected halt causes | VCS:22-49 |
| acc_basic | 290 checks (no ISS trace: `iss=no`) | VCS:50 |
| c_smoke | 30568 checks, 15277 commits identical | VCS:51 |
| fw_acc | 37034 checks (no ISS trace) | VCS:52 |
| Program groups (ISA 5/5, Fault 28/28, Acc/C 3/3 with 1 ISS-traced) | **derived by script** from the lines above | [generated/programs.tex:4-6](generated/programs.tex#L4) |

### 1.3 Constrained-random programs

| Item | Value | Source |
|---|---|---|
| VCS | ALL 20 RANDOM PROGRAMS PASSED (seeds 1–20) | VCS:54, VCS:75 |
| Icarus | ALL 40 RANDOM PROGRAMS PASSED (seeds 1–40) | IVL:55, IVL:96 |
| Commits per program (VCS) | 544–598 | VCS:55-74 |
| Total committed (VCS, 20 seeds) | **derived by script** 11,370 (sum of commit counts at VCS:55-74) | [generated/macros.tex:7](generated/macros.tex#L7) |
| Runs ending in a fault (VCS) | **derived by script** 5 (seeds 4, 8, 12, 16, 20 have cause ≠ 11) | [generated/macros.tex:8](generated/macros.tex#L8) |
| Store byte-enable coverage (VCS) | sb:1=94 sb:2=105 sb:4=114 sb:8=83 sh:3=178 sh:c=158 sw:f=2539 | VCS:77 |
| Store byte-enable coverage (Icarus) | sb:1=164 sb:2=198 sb:4=202 sb:8=150 sh:3=342 sh:c=327 sw:f=2923 | IVL:98 |
| Halt causes (VCS, programs+random) | cause=0 x4, 1 x2, 11 x24, 2 x10, 3 x1, 4 x2, 5 x5, 6 x4, 7 x4 | VCS:78 |
| Halt causes (Icarus) | cause=0 x5, 1 x2, 11 x39, 2 x10, 3 x1, 4 x4, 5 x6, 6 x4, 7 x5 | IVL:99 |
| Coverage holes | none (both) | VCS:79, IVL:100 |
| Overall | OVERALL: PASS (both) | VCS:80, IVL:101 |

### 1.4 Lint

| Item | Value | Source |
|---|---|---|
| VCS regression | "lint skipped (verilator not installed)" | VCS:4 |
| Icarus regression | PASS lint: 12 modules clean | IVL:5 |
| Per-module | 12 "lint clean" lines | [reports/lint.log:1-12](../../reports/lint.log) |

### 1.5 RTL cycle counts (VCS)

| Program | cycles / retired | Source |
|---|---|---|
| isa_alu | 186 / 183 | [sim/programs/isa_alu.vcs.log:8](../../reports/sim/programs/isa_alu.vcs.log#L8) |
| acc_basic | 141 / 138 | [sim/programs/acc_basic.vcs.log:8](../../reports/sim/programs/acc_basic.vcs.log#L8) |
| c_smoke | 15280 / 15277 | [sim/programs/c_smoke.vcs.log:8](../../reports/sim/programs/c_smoke.vcs.log#L8) |
| fw_acc | 18513 / 18510 | [sim/programs/fw_acc.vcs.log:12](../../reports/sim/programs/fw_acc.vcs.log#L12) |

## 2. Accelerator speedup (fw_acc, VCS)

The log prints four unlabelled `VALUE:` lines. Their order is given by the firmware's console
string at [sw/c/fw_acc.c:99](../../sw/c/fw_acc.c#L99): "sw(-128 case), acc(-128 case), sw(random), acc(random)".

| Case | Software (cycles) | Accelerator (cycles) | Speedup | Source |
|---|---|---|---|---|
| All elements −128 | 486 | 52 | **derived** 486 / 52 = 9.346 → 9.3× | [fw_acc.vcs.log:7-8](../../reports/sim/programs/fw_acc.vcs.log#L7) |
| Random vector | 440 | 54 | **derived** 440 / 54 = 8.148 → 8.1× | [fw_acc.vcs.log:9-10](../../reports/sim/programs/fw_acc.vcs.log#L9) |

The rounded ratios match [generated/speedup.tex:4-5](generated/speedup.tex#L4).

## 3. Design Compiler synthesis (soc_top, T = 10 ns, max corner)

| Item | Value | Source |
|---|---|---|
| Clock period | 10.000 ns | DCS:1 |
| Setup WNS | −66.963 ns (met=NO) | DCS:1 |
| Critical path slack / length / levels | −66.96 / 74.31 / 46.00 | DCQ:15, DCQ:14, DCQ:13 |
| TNS / violating paths | −84364.38 / 1457 | DCQ:17-18 |
| Worst setup path | imem_rdata[15] → u_core/u_regfile/regs_q_reg[27][23]/D | DCS:1, DCT:22-24 |
| ... input external delay / arrival / required | 1.85 / 76.16 / 9.19 ns | DCT:49, DCT:161, DCT:168 |
| ... clock uncertainty / library setup | −0.50 / −0.31 ns | DCT:165, DCT:167 |
| Hold: worst violation / violating paths | 0.00 / 0 | DCQ:19-21, DCQ:79 |
| Worst reported hold slack | 0.56 (MET) | DCH:50 |
| Cell area | 165135.054671 | DCA:28, DCS:1 |
| Total area (incl. net interconnect) | 175702.110575 | DCA:29 |
| Combinational / noncombinational area | 123271.373919 / 41863.680752 | DCA:22, DCA:24 |
| Buf/inv area (buffers / inverters) | 46651.392574 (17027.48 / 29623.91) | DCA:23, DCQ:45-46 |
| Net interconnect area | 10567.055904 | DCA:26 |
| Ports / nets / cells | 2844 / 18795 / 15877 | DCA:13-15 |
| Combinational / sequential cells | 14526 / 1291 | DCA:16-17 |
| Buf/inv cells (buf / inv) | 6611 (1255 / 5356) | DCQ:30-32 |
| Leaf cells / hierarchical cells | 15817 / 33 | DCQ:29, DCQ:27 |
| Flops | 1291 | DCS:1 |
| Latches | 0 | DCS:1, [soc_top_latches.rpt:1](../../reports/impl/dc-syn/soc_top/reports/soc_top_latches.rpt#L1) |
| Design-rule violations (nets / max-trans / max-cap) | 0 / 0 / 0 of 16396 nets | DCQ:56-59 |
| Memory budgets | T_IMEM 1.5 ns, T_DMEM 1.5 ns, logic L = 7.0 ns | DCB:1 |
| Segment budgets | seg1 PC→imem_addr ≤ 0.350; seg2 instr→dmem_addr ≤ 4.200; seg3 dmem_rdata→RF ≤ 2.450 ns | DCB:2-4 |
| Compile CPU time | 549.73 s | DCQ:71 |
| High-fanout nets | 3 (TIM-134) | [soc_top_check_timing.rpt:61](../../reports/impl/dc-syn/soc_top/reports/soc_top_check_timing.rpt#L61) |
| check_design warnings (counted from file with grep) | LINT-2 62, LINT-8 62, LINT-28 114, LINT-29 26, LINT-32 79, LINT-33 17 | [soc_top_check_design.rpt](../../reports/impl/dc-syn/soc_top/reports/soc_top_check_design.rpt) |
| DC power (wire-load, no SAIF, low effort) | total 614.917 uW (switch 27.141, internal 45.513, leakage 5.42e+08 pW) | DCP:75 |

## 4. Formality (RTL vs DC netlist)

| Item | Value | Source |
|---|---|---|
| Status | SUCCEEDED | [fm_summary.txt:1](../../reports/impl/dc-syn/soc_top/fm_summary.txt#L1), FM:33 |
| Passing compare points | 1462 (Port 171, DFF 1291, LAT 0) | FM:39, FM:43 |
| Failing compare points | 0 | FM:44 |
| Caveat | synopsys_auto_setup mode was enabled | FM:34 |

## 5. Gate-level simulation (no SDF, see §12)

| Item | Post-synthesis | Post-P&R | Source |
|---|---|---|---|
| Result | ALL 36 GATE-LEVEL (syn) PROGRAMS PASSED | ALL 36 GATE-LEVEL (par) PROGRAMS PASSED | GS:38, GP:38 |
| Netlist | build/dc-syn/soc_top/output/soc_top_syn.sv | build/icc-par/output/soc_top_par.v | GS:1, GP:1 |
| isa_alu cycles | 188 | 188 | GS:2, GP:2 |
| acc_basic cycles | 143 | 143 | GS:35, GP:35 |
| c_smoke cycles | 15282 | 15282 | GS:36, GP:36 |
| fw_acc cycles | 18515 | 18515 | GS:37, GP:37 |

## 6. IC Compiler place & route

| Item | Value | Source |
|---|---|---|
| Setup WNS | −2.475 ns (met=NO) | ICS:1 |
| Critical path slack / length / levels | −2.47 / 6.17 / 47.00 | ICQ:14, ICQ:13, ICQ:12 |
| TNS / violating paths | −1873.76 / 1284 | ICQ:16-17 |
| Worst setup path | imem_rdata[22] → test_we (output port) | ICT:22-24 |
| ... input ext. delay / arrival / required | 1.85 / 8.02 / 5.55 ns | ICT:32, ICT:94, ICT:100 |
| ... clock uncertainty / output external delay | −0.50 / −3.95 ns | ICT:98-99 |
| Hold WNS | 0.267 ns | ICS:1 |
| Worst reported hold slack | 0.27 (MET) | ICH:49 |
| Hold violations | 0 | ICQ:18-20 |
| Post-CTS (pre-route) slack / TNS / violating | −2.74 / −2311.62 / 1287 | ICC:79, ICC:81-82 |
| Cell area / design area | 164170.138072 / 184976.965416 | ICQ:51-52, ICS:1 |
| Combinational / noncombinational area | 122498.150191 / 41671.987881 | ICQ:41-42 |
| Buf/inv area / net area | 29893.017536 / 20806.827345 | ICQ:43, ICQ:47 |
| Leaf cells / buf+inv / CT buf/inv | 13781 / 3405 / 14 | ICQ:28-32 |
| Combinational / sequential cells | 12490 / 1291 | ICQ:33-34 |
| Std-cell utilisation | 59.72% (178136/298298 sites) | ICU:8, ICS:1 |
| Utilisation, non-fixed only | 93.05% | ICU:10 |
| Utilisation target | 0.6 | ICS:1 |
| Utilisation after placement | 59.30% | [soc_top_place_util.rpt:8](../../reports/impl/icc-par/reports/soc_top_place_util.rpt#L8) |
| Regions at 0.875–1 utilisation (route) | 1271 (92.84%) | ICU:59 |
| Chip bbox | (30.00 30.00 554.48 554.16) um, 182 rows | ICU:12, ICU:24 |
| Route DRCs | 0 | ICV:100, ICV:197, ICS:1 |
| Open nets | 0 of 14335 | ICV:193 |
| Antenna | "no antenna rules defined" (not checked) | ICV:97, ICV:198 |
| Tie-to-rail | "not checked" | ICV:200-201 |
| Wire length / contacts | 744504 um / 113408 | ICV:103-104 |
| **Electrical (DRV) violations, routed** | 5 nets with violations: 2 max-trans, 5 max-cap (of 14414 nets) | ICQ:58-61 |
| Electrical violations, post-CTS | 3 nets: 1 max-trans, 2 max-cap | ICC:124-126 |
| ICC vectorless power (low effort, not SAIF) | dynamic 315.8488 uW, leakage 737.2834 uW, total 1.0531e+03 uW | ICP:81, ICP:83, ICP:97 |

## 7. Power, SAIF-annotated (workload fw_acc, routed netlist)

`pt-pwr/summary.txt` records `tool=icc` (PWS:1).

| Item | Value | Source |
|---|---|---|
| Dynamic power | 1.5072 mW | PW:78, PWS:1 |
| Cell internal / net switching | 556.9552 uW (37%) / 950.2643 uW (63%) | PW:75-76 |
| Leakage | 749.3384 uW | PW:80, PWS:1 |
| Total (table) | 2.2566e+03 uW | PW:94 |
| clock_network group | 198.5785 uW (8.80%) | PW:89 |
| register group | 118.3696 uW (5.25%) | PW:90 |
| combinational group | 1.9396e+03 uW (85.95%) | PW:92 |
| SAIF annotation: nets / ports / pins | 99.98% / 99.26% / 97.80% | SAIF:19-21 |
| SAIF conflicts | 47 (PWR-19) | SAIF:2 |

## 8. Hierarchical area (DC, cell area, µm²)

Source: DCA:39-72. "Absolute total" includes children.

| Block | Absolute total | % | Source |
|---|---|---|---|
| soc_top | 165135.0547 | 100.0 | DCA:39 |
| **u_core** (rv32i_core) | 131276.3919 | 79.5 | DCA:58 |
| ... u_regfile | 88245.9657 | 53.4 | DCA:71 |
| ... u_alu | 20997.7347 | 12.7 | DCA:61 |
| ... u_branch_cmp | 2794.2912 | 1.7 | DCA:66 |
| ... add_135 / add_134 | 2072.6784 / 981.5040 | 1.3 / 0.6 | DCA:60, DCA:59 |
| ... u_lsu / u_decoder / u_imm_gen | 1927.9872 / 1153.8432 / 550.1952 | 1.2 / 0.7 / 0.3 | DCA:70, DCA:68, DCA:69 |
| ... core local logic | comb 9226.1376, noncomb 3326.0545 | — | DCA:58 |
| ... u_core excluding u_regfile | **derived** 131276.3919 − 88245.9657 = 43030.4262 | — | DCA:58, DCA:71 |
| **u_acc** (acc_top) | 31068.0580 | 18.8 | DCA:40 |
| ... u_array | 25051.8531 | 15.2 | DCA:41 |
| ... PE [0][0] / [0][1] / [1][0] / [1][1] | 6232.7809 / 6270.5665 / 6261.3505 / 6265.0369 | 3.8 each | DCA:42, 46, 50, 54 |
| ... acc_top local logic | comb 3817.2672, noncomb 2198.9376 | — | DCA:40 |
| u_decode (soc_addr_decoder) | 518.8608 | 0.3 | DCA:72 |
| soc_top local logic | comb 2207.2320, noncomb 64.5120 | — | DCA:39 |
| **Rest (everything but core and accelerator)** | **derived** 2207.2320 + 64.5120 + 518.8608 = 2790.6048 | — | DCA:39, DCA:72 |
| Check | **derived** 131276.3919 + 31068.0580 + 2790.6048 = 165135.0547 = DCA:39 | — | — |

The routed design has no hierarchical area report ([soc_top_route_area.rpt](../../reports/impl/icc-par/reports/soc_top_route_area.rpt) is top-level only).

## 9. Hierarchical power (SAIF, fw_acc; µW)

Source: PWH:78-122. Leakage is in pW.

| Block | Switch | Internal | Leakage (pW) | Total | % | Source |
|---|---|---|---|---|---|---|
| soc_top | 950.264 | 556.955 | 7.49e+08 | 2.26e+03 | 100.0 | PWH:78 |
| **u_core** | 745.752 | 486.136 | 5.95e+08 | 1.83e+03 | 80.9 | PWH:79 |
| ... u_regfile | 304.313 | 135.611 | 3.48e+08 | 788.374 | 34.9 | PWH:82 |
| ... u_alu | 241.598 | 206.199 | 1.47e+08 | 594.880 | 26.4 | PWH:83 |
| ... u_lsu | 35.003 | 19.692 | 1.07e+07 | 65.351 | 2.9 | PWH:93 |
| ... u_branch_cmp | 22.785 | 20.901 | 1.19e+07 | 55.579 | 2.5 | PWH:90 |
| ... add_135 / add_134 | 11.689 / 1.862 | 18.596 / 2.239 | 6.65e+06 / 2.77e+06 | 36.930 / 6.866 | 1.6 / 0.3 | PWH:94-95 |
| ... u_decoder / u_imm_gen | 12.265 / 9.905 | 11.989 / 5.604 | 5.16e+06 / 2.79e+06 | 29.418 / 18.294 | 1.3 / 0.8 | PWH:80-81 |
| **u_acc** | 28.243 | 19.207 | 1.30e+08 | 177.255 | 7.9 | PWH:97 |
| ... u_array | 2.209 | 3.733 | 9.78e+07 | 103.721 | 4.6 | PWH:98 |
| ... PE [0][0] / [0][1] / [1][0] / [1][1] | — | — | — | 22.965 / 26.338 / 25.225 / 24.779 | 1.0 / 1.2 / 1.1 / 1.1 | PWH:100, 106, 112, 118 |
| u_decode | 11.295 | 9.064 | 5.03e+06 | 25.392 | 1.1 | PWH:96 |
| **Rest (top-level cells, incl. clock tree)** | — | — | — | not given | **derived** 100 − 80.9 − 7.9 − 1.1 = 10.1 | PWH:79, 96, 97 |

The soc_top and u_core totals are printed to only 3 significant figures (2.26e+03, 1.83e+03).
A µW value for the residual would therefore have only about ±10 µW precision, so none is given.

For comparison, the DC-stage estimate (wire-load, no SAIF, low effort) gives u_core 507.592 uW
(82.5%), u_acc 96.586 uW (15.7%), u_decode 2.196 uW (0.4%), total 614.917 uW (DCP:75-91). It is
not comparable to the SAIF result.

## 10. Derived timing: the "6.2 ns in-core path" (post-route worst path)

All inputs come from ICT (path imem_rdata[22] → test_we):

| Quantity | Arithmetic | Result |
|---|---|---|
| Logic delay, input port → output port | **derived** arrival 8.02 (ICT:94) − input external delay 1.85 (ICT:32) | 6.17 ns ≈ **6.2 ns** (the tool reports the same 6.17 as "Critical Path Length", ICQ:13) |
| Core-only part (port → u_core/dmem_addr[29]) | **derived** 7.09 (ICT:81) − 1.85 (ICT:32) | 5.24 ns, vs. seg2 budget ≤ 4.200 ns (DCB:3) |
| Required time | 10.00 − 0.50 (ICT:98) − 3.95 (ICT:99) | 5.55 ns (ICT:100) |
| Slack | 5.55 − 8.02 | −2.47 ns (ICT:105) |

The 6.17 ns path includes u_regfile, the ALU adder, soc_addr_decoder and top-level glue (ICT:36-93).
It is not just the core.

## 11. Inconsistencies found in the files (stated, not explained)

1. **DC vs ICC setup slack at the same 10 ns**: −66.963 ns (DCS:1) vs −2.475 ns (ICS:1). The DC
   worst path consists of INVX0 and DELLN1X2 delay cells inside u_regfile with stage delays of
   1.47–3.96 ns (DCT:56, 58, 60, 150, 158), giving an arrival of 76.16 ns. No log explains the gap.
   The DC number should not be quoted as the design's timing without that explanation.
2. **GLS cycles are 2 more than RTL cycles** for every program: 188 vs 186, 143 vs 141, 15282 vs 15280,
   18515 vs 18513 (GS:2/35-37 vs §1.5). GLS logs show `retired=0` because the ports-only TB has no
   retire counter.
3. **README §8 is stale**: it says "No VCS or Design Compiler results exist yet"
   ([README.md:518](../../README.md#L518)), and its cycle table ([README.md:536](../../README.md#L536)) uses RTL counts.
4. **Power tool naming**: [sections/synthesis.tex:3](sections/synthesis.tex#L3) mentions PrimeTime PX, but
   PWS:1 says `tool=icc`, and the reports are named `soc_top_icc_pwr*.rpt`.
5. **Clock model in post-route timing**: the setup report uses "clock network delay (ideal)"
   (ICT:31, ICT:97), while the hold report uses "clock network delay (propagated) 0.29" (ICH:32).

## 12. Missing from what a report would normally contain

- **Achievable clock period / fmax.** Both DC and ICC fail at 10 ns, and no period sweep exists
  (`reports/impl/sweep_soc_top.txt` is absent).
- **Post-route setup with propagated clocks**, and a **clock-tree report** (skew, latency,
  insertion delay, CTS buffer count beyond the "CT Buf/Inv Cell Count: 14"). `soc_top_cts_qor.rpt`
  contains only `report_qor`.
- **Breakdown of the 1284 violating paths** (I/O-budget paths vs reg-to-reg). No per-group timing report exists.
- **Post-route hierarchical area**, and **separate core / accelerator syntheses**
  (`DESIGN=rv32i_core`, `DESIGN=acc_top`). There is no **RF_RESET=0 area study** either.
- **Gate count** (NAND2 equivalents) and **die/core area in mm²**. Only a bbox in µm is given (ICU:12).
- **Timing-annotated gate-level simulation.** `scripts/run_gls.sh` has no SDF annotation, so the GLS
  results are functional netlist simulations only.
- **Other corners** (typ/min) and hold/setup across corners. Only the max corner was run.
- **Physical signoff**: antenna (no rules loaded), tie-to-rail (not checked), LVS, signoff DRC,
  IR-drop / electromigration / power-grid analysis.
- **Fixes for the routed electrical violations** (2 max-trans, 5 max-cap nets; ICQ:58-61).
- **Energy per accelerator product** and power for other workloads (idle, CPU-only vs accelerator
  active). Only fw_acc has SAIF power. There is no SAIF-based power at the DC stage.
- **Code coverage** (line/toggle/FSM/branch) from VCS. Only the custom trace coverage exists (§1.3).
- **Lint in the VCS regression** (skipped there; VCS:4). Lint results come only from the Icarus run.

## 13. Path details used in the paper's discussion

Each value below is copied from the cited line. Times are path arrival times in ns.

### 13.1 Routed worst path (ICT: imem_rdata[22] → test_we)

| Point | Arrival (ns) | Source |
|---|---|---|
| u_core/u_regfile/rs2_addr[2] (enter register file) | 2.22 | ICT:35 |
| u_core/u_regfile/rs2_data[8] (leave register file) | 4.58 | ICT:48 |
| u_core/u_alu/b[8] (enter ALU) | 4.90 | ICT:50 |
| u_core/dmem_addr[29] (leave core, ALU sum) | 7.09 | ICT:81 |
| u_decode/sel_test (leave address decoder) | 7.84 | ICT:89 |
| test_we (out) | 8.02 | ICT:94 |
| Register-file read | **derived** 4.58 − 2.22 = 2.36 ns | ICT:35, 48 |
| ALU (operand mux + adder) | **derived** 7.09 − 4.90 = 2.19 ns | ICT:50, 81 |
| Address decoder | **derived** 7.84 − 7.09 = 0.75 ns | ICT:81, 89 |
| Per-cell incremental delays on this path | 0.06–0.55 ns | ICT:36-93 |

### 13.2 DC worst path (DCT: imem_rdata[15] → u_regfile/regs_q_reg[27][23]/D)

| Item | Value | Source |
|---|---|---|
| Wire-load model mode | enclosed | DCT:20 |
| Wire-load models on the path | soc_top 280000; rv32i_regfile_1 and rv32i_core_1 140000; rv32i_branch_cmp 8000 | DCT:31-35 |
| u_regfile/rs1_data[13] (leave register file) | 32.16 | DCT:84 |
| u_branch_cmp/a[13] (enter branch comparator) | 34.55 | DCT:88 |
| u_branch_cmp/taken (leave branch comparator) | 46.35 | DCT:124 |
| u_regfile/we (register-file write enable) | 54.43 | DCT:136 |
| Path data arrival | 76.16 | DCT:161 |
| Cell delays inside u_branch_cmp/r57 after its first INVX0 (wire-load 8000) | 0.16–0.56 ns | DCT:94-112 |
| First INVX0 in u_branch_cmp/r57 | 7.81 ns | DCT:92 |
| Largest cell delays on the path (all in u_regfile, wire-load 140000) | 8.51 ns (DELLN1X2), 3.96 ns (INVX0), 3.54 ns (MUX21X2) | DCT:74, DCT:56, DCT:158 |

In the RTL, `br_taken` feeds `redirect`, the misaligned-target fault check and `commit`, which gates
`rf_we_commit` ([rtl/rv32i_core.sv:136](../../rtl/rv32i_core.sv#L136), [:193](../../rtl/rv32i_core.sv#L193),
[:209-210](../../rtl/rv32i_core.sv#L209)). That is the structural reason the DC path runs from the
comparator to the register-file write enable.

### 13.3 Accelerator latency vs. measured MMIO cost

| Item | Value | Source |
|---|---|---|
| Accelerator compute latency (START to DONE) | 2 cycles; checked exactly by tb_acc | [rtl/acc_top.sv:20-22](../../rtl/acc_top.sv#L20), [tb/tb_acc.sv:8](../../tb/tb_acc.sv#L8) |
| Same in the SoC waveform | BUSY rises at 355 ns, DONE at 375 ns (10 ns clock) | `make figures` output for soc_acc.vcd (docs/report/waves/) |
| Cycles outside the MAC array, −128 case | **derived** 52 − 2 = 50 | §2, row above |
| Cycles outside the MAC array, random case | **derived** 54 − 2 = 52 | §2, row above |
