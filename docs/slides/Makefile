# 10-minute talk. Builds slides.pdf; speaker notes are in speaker_notes.md.
# Figures come from ../report/figures (regenerate with `make figures` at the repo root).
slides.pdf: slides.tex ../report/figures/system.tex
	python3 ../../scripts/check_paper_numbers.py slides.tex
	pdflatex -interaction=nonstopmode -halt-on-error slides.tex > build.log || { tail -30 build.log; exit 1; }
	pdflatex -interaction=nonstopmode -halt-on-error slides.tex > build.log
	@grep -E "Overfull|undefined|Error" build.log || echo "no overfull boxes or undefined references"
	@echo "built docs/slides/slides.pdf"
.PHONY: slides.pdf clean
clean:
	rm -f *.aux *.log *.nav *.out *.snm *.toc *.vrb slides.pdf
