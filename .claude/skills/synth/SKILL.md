---
name: synth
description: Run the ASIC implementation flow (DC synthesis, Formality, gate-level simulation, ICC place & route, PrimeTime power) or a clock sweep, and summarize results from reports/impl.
argument-hint: "[syn|fm|gls_syn|par|gls_par|power|all|sweep] [DESIGN] [CLK_NS | \"periods\"]"
disable-model-invocation: true
---

Run implementation step(s) and summarize. Arguments: $ARGUMENTS

1. Check the Synopsys tools are on PATH (`command -v dc_shell fm_shell icc_shell pt_shell vcs`);
   if not, tell me to `source /apps/synopsys2023/synopsys2023.bashrc` and stop.
2. Run the requested make target(s): `make syn DESIGN=<d> CLK_NS=<p>`, `make fm`,
   `make gls_syn`, `make par`, `make gls_par`, `make power`, `make impl_all` (all),
   or `make sweep DESIGN=<d> PERIODS="<periods>"`. Default: `make syn` (soc_top, 10 ns).
   Run them one at a time; stop at the first step that prints FAILED.
3. Summarize from reports/impl/: the summary.txt line of each step run (quote values
   exactly), latches (must be 0), worst path, memory budgets (<d>_budget.rpt),
   Formality status, gate-level pass counts, ICC route DRCs and hold slack, total power.
4. On failure, read the step's log (build/<stage>/*.log), quote the first `Error:` lines
   and propose a minimal fix to the script in syn/scripts/ or the RTL.
5. Run `python3 scripts/gen_report_tables.py` so report tables pick up the new data.
