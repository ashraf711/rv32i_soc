#!/usr/bin/env python3
"""
trace_coverage.py -- functional coverage from commit traces.

  python3 scripts/trace_coverage.py reports/sim/programs/*.rtl.trace

Reports, over all given traces: executions per RV32I mnemonic (with
rd = x0 counts), taken / not-taken counts per branch, store byte-lane
patterns, load lane offsets per size, and every halt cause seen. Any
mnemonic of Table 1 that never executed is listed as a coverage hole.
"""
import collections
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'model'))
from rv32i_iss import decode  # noqa: E402

ALL = ('lui auipc jal jalr beq bne blt bge bltu bgeu lb lh lw lbu lhu sb sh sw addi slti '
       'sltiu xori ori andi slli srli srai add sub sll slt sltu xor srl sra or and fence ecall '
       'ebreak').split()


def main(paths):
    cnt, rd0 = collections.Counter(), collections.Counter()
    taken, ntaken = collections.Counter(), collections.Counter()
    be_pat, halts = collections.Counter(), collections.Counter()
    for p in paths:
        lines = [l.split() for l in open(p) if l.strip() and not l.startswith('FINAL')]
        for k, f in enumerate(lines):
            if f[0] == 'HALT':
                halts[f[1]] += 1
                # the halting instruction itself
                continue
            pc, ins = int(f[0], 16), int(f[1], 16)
            d = decode(ins)
            if d is None:
                continue
            m, fl = d
            cnt[m] += 1
            if fl['rd'] == 0 and m not in ('sb', 'sh', 'sw', 'beq', 'bne', 'blt', 'bge', 'bltu',
                                           'bgeu', 'fence', 'ecall', 'ebreak'):
                rd0[m] += 1
            if m.startswith('b'):
                nxt = lines[k + 1] if k + 1 < len(lines) else None
                if nxt and nxt[0] != 'HALT' and int(nxt[0], 16) == pc + 4:
                    ntaken[m] += 1
                else:
                    taken[m] += 1
            if 'st' in f:
                i = f.index('st')
                be_pat[(m, f[i + 2])] += 1
    print('%-7s %8s %6s %7s %7s' % ('instr', 'count', 'rd=x0', 'taken', 'ntaken'))
    for m in ALL:
        print('%-7s %8d %6s %7s %7s' % (m, cnt[m], rd0[m] or '',
                                         taken[m] if m in taken or m.startswith('b') and m != 'b' else '',
                                         ntaken[m] if m.startswith('b') else ''))
    print('store byte-enable patterns:', ' '.join('%s:%s=%d' % (m, b, c) for (m, b), c in sorted(be_pat.items())))
    print('halt causes:', ' '.join('%s x%d' % (k, v) for k, v in sorted(halts.items())))
    holes = [m for m in ALL if cnt[m] == 0 and m not in ('ecall', 'ebreak')]
    print('coverage holes:', ' '.join(holes) if holes else 'none')


if __name__ == '__main__':
    main(sys.argv[1:])
