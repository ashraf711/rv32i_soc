# Build the project report. Tables are regenerated from logs first.
PY ?= python3
report.pdf: report.tex sections/*.tex
	$(PY) ../../scripts/gen_report_tables.py
	pdflatex -interaction=nonstopmode -halt-on-error report.tex > build.log || { tail -30 build.log; exit 1; }
	pdflatex -interaction=nonstopmode -halt-on-error report.tex > build.log
	@grep -E "Warning|Overfull" build.log | grep -v "Font shape" || true
	@echo "built docs/report/report.pdf"
.PHONY: report.pdf clean
clean:
	rm -f *.aux *.log *.out *.toc report.pdf
