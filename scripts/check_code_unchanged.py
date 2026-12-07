#!/usr/bin/env python3
"""Check that only comments changed: compare each file, comments stripped, with git.

  check_code_unchanged.py [--ref HEAD] [PATH ...]     (default: rtl tb model scripts syn/scripts sw Makefile)

Comments are removed per file type (SV/C/asm/linker: // and /* */; Python: # and
docstrings; Tcl, shell, Make: #). What remains is compared line by line, keeping
indentation and collapsing other whitespace runs, and ignoring blank lines.
Prints "code unchanged" or "CODE CHANGED" per file; exit 1 if any file changed.
"""
import argparse
import io
import re
import subprocess
import sys
import tokenize

DEFAULT_PATHS = ['rtl', 'tb', 'model', 'scripts', 'syn/scripts', 'sw', 'Makefile']
# Comments that tools read (lint/synthesis pragmas) count as code and must stay.
PRAGMA = re.compile(r'\b(verilator|synopsys|pragma|shellcheck|noqa|pylint|type:\s*ignore)\b')


# ---------------------------------------------------------------- strippers
def strip_c(text, char_quotes=False):
    """// and /* */ comments; "..." strings kept (and '...' when char_quotes)."""
    out, i, n = [], 0, len(text)
    quotes = '"\'' if char_quotes else '"'
    while i < n:
        c = text[i]
        if c in quotes:
            j = i + 1
            while j < n and text[j] != c and text[j] != '\n':
                j += 2 if text[j] == '\\' else 1
            out.append(text[i:j + 1]); i = j + 1
        elif text.startswith('//', i):
            j = text.find('\n', i)
            j = n if j < 0 else j
            if PRAGMA.search(text[i:j]):
                out.append(text[i:j])
            i = j
        elif text.startswith('/*', i):
            j = text.find('*/', i + 2)
            j = n if j < 0 else j + 2
            out.append(text[i:j] if PRAGMA.search(text[i:j]) else ' ' + '\n' * text.count('\n', i, j)); i = j
        else:
            out.append(c); i += 1
    return ''.join(out)


def strip_hash(text, shell=False):
    """# comments for Tcl / shell / Make: a # that starts a word, outside quotes."""
    lines = []
    for k, line in enumerate(text.split('\n')):
        if k == 0 and line.startswith('#!'):
            lines.append(line); continue                      # shebang is code
        q, res, i = None, [], 0
        while i < len(line):
            c = line[i]
            if q:
                if c == '\\' and q == '"':
                    res.append(line[i:i + 2]); i += 2; continue
                if c == q:
                    q = None
            elif c in '"\'' and (shell or c == '"'):
                q = c
            elif c == '\\':
                res.append(line[i:i + 2]); i += 2; continue
            elif c == '#':
                prev = line[i - 1] if i else ' '
                if prev in ' \t;' and not line[max(0, i - 2):i].endswith(('$', '${')):
                    if PRAGMA.search(line[i:]):
                        res.append(line[i:])
                    break
            res.append(c); i += 1
        lines.append(''.join(res))
    return '\n'.join(lines)


def strip_python(text):
    """Comments and docstrings (string-only statements) via tokenize."""
    toks = list(tokenize.generate_tokens(io.StringIO(text).readline))
    keep, prev = [], None
    for k, t in enumerate(toks):
        if t.type == tokenize.NL or (t.type == tokenize.COMMENT and not PRAGMA.search(t.string)):
            continue
        if t.type == tokenize.STRING and (prev is None or prev.type in
                                          (tokenize.NEWLINE, tokenize.INDENT, tokenize.DEDENT)):
            nxt = next((u for u in toks[k + 1:] if u.type not in (tokenize.COMMENT, tokenize.NL)), None)
            if nxt is None or nxt.type in (tokenize.NEWLINE, tokenize.ENDMARKER):
                prev = t
                continue                                          # docstring
        if t.type == tokenize.NEWLINE and prev is not None and prev.type == tokenize.STRING \
                and keep and keep[-1][0] in ('NEWLINE', 'INDENT', 'DEDENT'):
            prev = t
            continue                                              # its NEWLINE
        keep.append((tokenize.tok_name[t.type], t.string))
        prev = t
    return '\n'.join('%s %r' % kv for kv in keep)


def kind(path):
    name = path.rsplit('/', 1)[-1]
    ext = name.rsplit('.', 1)[-1] if '.' in name else ''
    if name == 'Makefile' or ext == 'mk':
        return 'make'
    return {'sv': 'c', 'svh': 'c', 'v': 'c', 'vh': 'c', 'c': 'c2', 'h': 'c2', 'S': 'c', 's': 'c',
            'ld': 'c', 'py': 'py', 'tcl': 'hash', 'sh': 'shell'}.get(ext)


def strip(path, text):
    k = kind(path)
    if k == 'py':
        return strip_python(text)
    body = {'c': lambda t: strip_c(t), 'c2': lambda t: strip_c(t, char_quotes=True),
            'hash': lambda t: strip_hash(t), 'shell': lambda t: strip_hash(t, shell=True),
            'make': strip_make}[k](text)
    norm = []
    for line in body.split('\n'):
        if not line.strip():
            continue
        indent = re.match(r'[ \t]*', line).group(0)
        norm.append(indent + re.sub(r'[ \t]+', ' ', line.strip()))
    return '\n'.join(norm)


def strip_make(text):
    """Make: # comments; recipe lines (tab) follow shell rules."""
    out = []
    for line in text.split('\n'):
        out.append(strip_hash(line, shell=line.startswith('\t')))
    return '\n'.join(out)


# ---------------------------------------------------------------- main
def git(*args):
    return subprocess.run(['git', *args], capture_output=True, text=True)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('paths', nargs='*', default=DEFAULT_PATHS)
    ap.add_argument('--ref', default='HEAD')
    a = ap.parse_args()
    files = git('ls-files', '--', *a.paths).stdout.split()
    changed = 0
    for f in files:
        if kind(f) is None:
            continue                                              # binaries, data files
        old = git('show', '%s:%s' % (a.ref, f))
        if old.returncode:
            print('%-44s new file (not in %s)' % (f, a.ref)); continue
        try:
            new = open(f).read()
        except FileNotFoundError:
            print('%-44s CODE CHANGED (file deleted)' % f); changed += 1; continue
        s_old, s_new = strip(f, old.stdout), strip(f, new)
        if s_old == s_new:
            print('%-44s code unchanged' % f)
        else:
            changed += 1
            ol, nl = s_old.split('\n'), s_new.split('\n')
            k = next((i for i, (x, y) in enumerate(zip(ol, nl)) if x != y), min(len(ol), len(nl)))
            print('%-44s CODE CHANGED near stripped line %d:' % (f, k + 1))
            print('    %s: %s' % (a.ref, ol[k] if k < len(ol) else '<end>'))
            print('    now : %s' % (nl[k] if k < len(nl) else '<end>'))
    print('%d file(s) with code changes' % changed if changed else 'all files: code unchanged')
    sys.exit(1 if changed else 0)


if __name__ == '__main__':
    main()
