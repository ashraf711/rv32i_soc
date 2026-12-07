# Final report (IEEE conference format). Builds paper.pdf from paper.tex + refs.bib.
# Figures come from ../figures (regenerate with `make figures` at the repo root).
paper.pdf: paper.tex refs.bib ../figures/system.tex
	python3 ../../../scripts/check_paper_numbers.py paper.tex
	pdflatex -interaction=nonstopmode -halt-on-error paper.tex > build.log || { tail -30 build.log; exit 1; }
	bibtex paper > bibtex.log || { cat bibtex.log; exit 1; }
	pdflatex -interaction=nonstopmode -halt-on-error paper.tex > build.log
	pdflatex -interaction=nonstopmode -halt-on-error paper.tex > build.log
	@grep -E "Warning|Overfull|undefined" build.log | grep -v "Font shape" || true
	@echo "built docs/report/final/paper.pdf"
.PHONY: paper.pdf clean
clean:
	rm -f *.aux *.log *.out *.bbl *.blg paper.pdf
