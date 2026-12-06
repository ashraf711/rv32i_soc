---
name: new-feature
description: Structured spec -> architecture -> RTL -> verification -> synthesis -> documentation workflow for a new module or feature in this SoC, with a validation gate at each stage.
argument-hint: "<feature, e.g. 'parameterized 4x4 systolic array'>"
disable-model-invocation: true
---

Develop: $ARGUMENTS

Follow the project's 8-step workflow. Stop for my approval at the marked gates.

1. **Specification** - functionality, interfaces (port table), parameters, reset,
   timing/latency, acceptance criteria. If it changes ISA/memory map/MMIO, draft
   the spec diff for docs/spec_isa_mmio.tex. **Gate: wait for approval.**
2. **Architecture** - block diagram (ASCII), datapath, FSM, control signals,
   cycle-by-cycle timing, area/critical-path estimate, alternatives considered.
   **Gate: wait for approval.**
3. **RTL** - follow CLAUDE.md conventions; `make lint` must be clean.
4. **Verification** - self-checking unit TB (directed + random, independent
   reference model, Python where useful), plus SoC-level program(s) if
   CPU-visible. Plant 2-3 realistic bugs and show the tests catch them, then
   restore the RTL.
5. **Simulation** - `/regress full`; everything must pass, not only the new test.
6. **Synthesis** - `/synth` for affected designs; compare with the previous
   summary.txt (area, WNS, flops).
7. **Optimization** - only with measured evidence; one change at a time.
8. **Documentation** - README section, spec change log if applicable, and
   `/report` for the affected section. Commit with a message that lists the
   verification evidence.
