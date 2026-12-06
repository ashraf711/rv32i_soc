---
name: synth
description: Run Design Compiler on rv32i_core, acc_top and/or soc_top (optionally a clock sweep) and summarize area, WNS, latches and critical path from the generated reports.
argument-hint: "[design|all] [period-ns | sweep \"12 10 8 6\"]"
disable-model-invocation: true
---

Synthesize with Design Compiler and summarize. Arguments: $ARGUMENTS

1. Check `SAED90_DB` is set and the file exists; if not, stop and ask for the path.
2. Single run: `make syn DESIGN=<d> CLK_NS=<p>` (default soc_top, 10 ns; `all` =
   rv32i_core, acc_top, soc_top). Sweep: `syn/scripts/dc_sweep.sh <d> "<periods>"`.
3. From `syn/work/<d>/summary.txt` and `reports/*.rpt` report: cell area, flops,
   latches (must be 0), WNS, met/violated, worst path start->end, and the
   memory budgets from `reports/budget.rpt`. Quote values exactly as printed.
4. Read `reports/check_design.rpt` and list any warnings that indicate real
   problems (unconnected ports, multiply-driven nets, latches, unresolved refs).
5. Run `python3 scripts/gen_report_tables.py` so report tables pick up the new data.
