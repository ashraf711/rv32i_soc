#!/usr/bin/env python3
"""Check that every number in a LaTeX paper appears in docs/report/RESULTS_INDEX.md.

  check_paper_numbers.py PAPER.tex [--index RESULTS_INDEX.md]

Numbers inside comments, \\label/\\ref/\\cite/\\input/\\includegraphics arguments,
hex constants and the architectural constants listed in ARCH (fixed by the
specification, not measured) are skipped. Everything else must occur in the
index text (commas and minus signs normalized). Exit 1 lists the offenders.
"""
import argparse, os, re, sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
# Architectural / specification constants and names that contain digits (not results).
ARCH = {
    '0', '1', '2', '4', '8', '32', '33', '256',   # x0, bit 0, 2x2, INT8, 32-bit, 33-bit adder, 256-byte window
}

def numbers(tex):
    tex = re.sub(r'(?<!\\)%.*', '', tex)                          # comments
    tex = re.sub(r'\\author\{.*?\}\}\s*\n', '', tex, flags=re.S)  # author block (course number etc.)
    tex = re.sub(r'\\(label|ref|cite|input|includegraphics|graphicspath|bibliography\w*|usepackage|usetikzlibrary|documentclass)(\[[^\]]*\])?\{[^}]*\}', '', tex)
    tex = re.sub(r'p\{[^}]*\}|width=[^,\]]*|\\begin\{tabular\}\{[^\n]*', '', tex)  # layout
    tex = re.sub(r'[\d.]+\\(text|column|line)(width|height)|pos=[\d.]+|[\d.]+(mm|pt|cm|em|ex)\b', '', tex)  # layout
    tex = re.sub(r'\(\s*-?[\d.]+\s*,\s*-?[\d.]+\s*\)', '', tex)  # TikZ coordinates
    tex = re.sub(r'0x[0-9A-Fa-f\\_]+', '', tex)                   # addresses / register offsets
    tex = re.sub(r'\+0x[0-9A-Fa-f]+', '', tex)
    tex = re.sub(r'[A-Za-z_\\]+\d+[A-Za-z]*', '', tex)            # names like X0, rs2, C00, INT8, RV32I, SAED90
    tex = re.sub(r'\[\d+(:\d+)?\]', '', tex)                      # bit selects [22], [7:2]
    return re.findall(r'\d[\d,]*(?:\.\d+)?', tex)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('paper')
    ap.add_argument('--index', default=os.path.join(ROOT, 'docs', 'report', 'RESULTS_INDEX.md'))
    a = ap.parse_args()
    idx = open(a.index).read().replace(',', '')
    found = numbers(open(a.paper).read())
    bad = sorted({n for n in found if n.replace(',', '') not in ARCH
                  and not re.search(r'(?<![\d.])' + re.escape(n.replace(',', '')) + r'(?![\d])', idx)})
    if bad:
        print('check_paper_numbers: not in %s: %s' % (os.path.relpath(a.index), ' '.join(bad)))
        sys.exit(1)
    print('check_paper_numbers: %d numbers, all in the index or architectural constants' % len(found))

if __name__ == '__main__':
    main()
