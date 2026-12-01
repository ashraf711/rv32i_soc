#!/usr/bin/env python3
"""
compare_trace.py -- compare an RTL commit trace (tb_soc +trace=) with the
architectural reference model (model/rv32i_iss.py) for the same program.

  python3 scripts/compare_trace.py --imem I.hex --dmem D.hex --rtl R.trace [--name N]

Prints exactly one line "TEST PASSED: trace <name> ..." or
"TEST FAILED: trace <name> ..." followed by context around the first
mismatch. Exit status 0 on match.
"""
import argparse
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'model'))
from rv32i_iss import ISS, read_hex, IMEM_BYTES, DMEM_BYTES, UnsupportedAccess  # noqa: E402


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--imem', required=True)
    ap.add_argument('--dmem')
    ap.add_argument('--rtl', required=True)
    ap.add_argument('--name', default='')
    ap.add_argument('--save-iss', help='also write the ISS trace here')
    ap.add_argument('--max-steps', type=int, default=2_000_000)
    ap.add_argument('--allow-x', action='store_true',
                    help='an RTL x/X hex digit matches any ISS digit (use only for '
                         'RF_RESET=0, where unwritten registers are architecturally unknown)')
    a = ap.parse_args()
    name = a.name or os.path.basename(a.rtl)

    iss = ISS(read_hex(a.imem, IMEM_BYTES // 4),
              read_hex(a.dmem, DMEM_BYTES // 4) if a.dmem else None)
    try:
        iss.run(a.max_steps)
    except UnsupportedAccess as e:
        print('TEST FAILED: trace %s (program not supported by ISS: %s)' % (name, e))
        return 1
    ref = iss.trace
    if a.save_iss:
        with open(a.save_iss, 'w') as fh:
            fh.write('\n'.join(ref) + '\n')
    rtl = [l.rstrip('\n') for l in open(a.rtl) if l.strip()]

    def same(r, t):
        if r == t:
            return True
        if not a.allow_x or len(r) != len(t):
            return False
        return all(c1 == c2 or (c2 in 'xX' and c1 in '0123456789abcdef') for c1, c2 in zip(r, t))

    n = min(len(ref), len(rtl))
    for i in range(n):
        if not same(ref[i], rtl[i]):
            print('TEST FAILED: trace %s (first mismatch at commit %d of %d)' % (name, i, len(ref)))
            for j in range(max(0, i - 3), min(n, i + 3)):
                mark = '>>' if j == i else '  '
                print('%s %6d ISS: %s' % (mark, j, ref[j]))
                print('%s %6d RTL: %s' % (mark, j, rtl[j]))
            return 1
    if len(ref) != len(rtl):
        print('TEST FAILED: trace %s (length ISS %d vs RTL %d; last common line %d)'
              % (name, len(ref), len(rtl), n))
        print('   ISS next: %s' % (ref[n] if n < len(ref) else '<end>'))
        print('   RTL next: %s' % (rtl[n] if n < len(rtl) else '<end>'))
        return 1
    halt = next(l for l in ref if l.startswith('HALT'))
    ncommit = sum(1 for l in ref if not l.startswith(('HALT', 'FINAL')))
    print('TEST PASSED: trace %s (%d commits + final x1-x31/DMEM identical, %s)' % (name, ncommit, halt))
    return 0


if __name__ == '__main__':
    sys.exit(main())
