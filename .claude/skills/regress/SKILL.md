---
name: regress
description: Run the verification regression (lint, unit, programs vs ISS, random) and summarize pass/fail with log locations. Use after any RTL, testbench, model or program change, and before claiming a task is done.
argument-hint: "[vcs|iverilog] [quick|full]"
---

Run the regression for this repository and report the result.

1. Simulator: first argument if given ($ARGUMENTS), otherwise `vcs`; fall back to
   `iverilog` only if VCS is not on PATH, and say so.
2. `quick`: `make lint` (if verilator exists), `make unit`, `make programs`.
   `full` (default): `SIM=<sim> NRAND=40 scripts/run_all.sh`.
3. Report as a short table: stage, passed/total, log path. Quote the exact
   `TEST FAILED` lines for failures; do not paraphrase numbers.
4. For each failure, read the log (and for trace mismatches the context
   printed by scripts/compare_trace.py) and state the most likely cause with
   the file and line. Do not modify RTL in this skill unless asked.
