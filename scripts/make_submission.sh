#!/usr/bin/env bash
# Build submission/rv32i_soc_submission.zip from an explicit include list, then check it.
# Usage: scripts/make_submission.sh
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=submission/rv32i_soc_submission.zip
LIST=$(mktemp)
CHECK=$(mktemp -d)
trap 'rm -rf "$LIST" "$CHECK"' EXIT

# Files to add: one path per line in $LIST.
add_tree() { [ -d "$1" ] && find "$1" -type f "${@:2}" >> "$LIST"; }
add_file() { for f in "$@"; do [ -f "$f" ] && echo "$f" >> "$LIST"; done; }

add_tree rtl
add_tree tb
add_tree sw \( -name '*.S' -o -name '*.c' -o -name '*.h' -o -name '*.ld' -o -name Makefile \)
add_tree tests \( -name '*.hex' -o -name programs.txt \)
add_tree model
add_tree scripts
add_tree syn/scripts
add_tree reports
add_file docs/spec_isa_mmio.pdf
add_file docs/report/final/*.pdf docs/report/final/*.tex docs/report/final/*.bib docs/report/final/Makefile
add_file docs/slides/*.pdf docs/slides/*.tex docs/slides/*.md docs/slides/Makefile
add_tree docs/demo
# needed to rebuild the paper and slides: shared figures and the number index
add_tree docs/report/figures
add_file docs/report/RESULTS_INDEX.md
add_file Makefile README.md

# Excluded items, as grep patterns on the path.
EXCLUDE='(^|/)CLAUDE(\.local)?\.md$|(^|/)\.claude/|(^|/)\.git/|^build/|(^|/)__pycache__/|\.pyc$|^docs/(report|slides)/.*\.(aux|log|bbl|blg|out|nav|snm|toc|vrb|synctex\.gz|fls|fdb_latexmk)$|(^|/)\.DS_Store$'
grep -Ev "$EXCLUDE" "$LIST" | sort -u > "$LIST.keep"
mv "$LIST.keep" "$LIST"

mkdir -p submission
rm -f "$OUT"
zip -q -X "$OUT" -@ < "$LIST"

echo "== contents of $OUT"
unzip -Z1 "$OUT"
echo "== $(unzip -Z1 "$OUT" | wc -l | tr -d ' ') files, $(du -h "$OUT" | cut -f1) ($(wc -c < "$OUT" | tr -d ' ') bytes)"

# Check: unpack into a temporary folder and look for excluded items and required PDFs.
unzip -q "$OUT" -d "$CHECK"
fail=0
bad=$(cd "$CHECK" && find . \( -name CLAUDE.md -o -name CLAUDE.local.md -o -name .claude -o -name .git \
        -o -path ./build -o -name __pycache__ -o -name '*.pyc' -o -name '*.aux' -o -name '*.log' \
        -o -name '*.bbl' -o -name '*.blg' -o -name '*.nav' -o -name '*.snm' -o -name '*.toc' \
        -o -name '*.vrb' -o -name '*.out' \) -print)
# simulation/tool logs in reports/ and docs/demo/backup/ are results, not LaTeX build files
bad=$(printf '%s\n' "$bad" | grep -Ev '^\./(reports|docs/demo)/' | grep -v '^$' || true)
if [ -n "$bad" ]; then echo "FAIL: excluded items found:"; echo "$bad"; fail=1
else echo "ok: no excluded items (CLAUDE*.md, .claude/, .git/, build/, LaTeX build files, __pycache__)"; fi
for p in docs/report/final/paper.pdf docs/slides/slides.pdf docs/spec_isa_mmio.pdf; do
  if [ -s "$CHECK/$p" ]; then echo "ok: $p present"; else echo "FAIL: $p missing"; fail=1; fi
done
exit $fail
