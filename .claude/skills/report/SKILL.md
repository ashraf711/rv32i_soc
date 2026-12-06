---
name: report
description: Update the LaTeX project report (docs/report) from current logs and synthesis results, then compile it to PDF and check for LaTeX errors.
argument-hint: "[section to update, e.g. verification | synthesis | milestone1]"
---

Update the report. Focus: $ARGUMENTS

1. Regenerate data tables: `python3 scripts/gen_report_tables.py`
   (writes docs/report/generated/*.tex from reports/ and reports/impl/).
2. Edit only the prose in `docs/report/sections/*.tex`. Every quantitative
   claim must come from a generated table or a log file; cite the log path in a
   comment next to it. If data is missing (e.g. DC not run yet), write
   "\pending{...}" rather than a number.
3. Waveform figures: if the user provides PNG/PDF screenshots in
   docs/report/figures/, include them with captions; never fabricate figures.
4. Build: `make -C docs/report` and report any LaTeX errors, overfull boxes
   > 10pt, undefined references, and the final page count.
