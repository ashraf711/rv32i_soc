#!/usr/bin/env python3
"""
gen_decoder_vectors.py -- expected-value vectors for tb/tb_decoder.sv,
produced by the independent Python reference decoder (rv32i_iss.py).

Each output line is one 96-bit hex word:  {instr[31:0], exp[31:0], care[31:0]}
Control fields are packed LSB-first in this order (widths in brackets):
  rf_we[1] wb_sel[2] alu_op[4] alu_a_pc[1] alu_b_imm[1] imm_sel[3]
  is_branch[1] is_jal[1] is_jalr[1] mem_re[1] mem_we[1]
  is_ecall[1] is_ebreak[1] illegal[1]                     (20 bits total)

Corpus: every legal mnemonic with random fields, systematic near-misses
(every funct3 x selected funct7 per opcode), special SYSTEM/FENCE words,
and fully random 32-bit words.
"""
import argparse
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from rv32i_iss import expected_controls, CTRL_NAMES  # noqa: E402

WIDTH = dict(rf_we=1, wb_sel=2, alu_op=4, alu_a_pc=1, alu_b_imm=1, imm_sel=3,
             is_branch=1, is_jal=1, is_jalr=1, mem_re=1, mem_we=1,
             is_ecall=1, is_ebreak=1, illegal=1)
OPCODES = [0x37, 0x17, 0x6F, 0x67, 0x63, 0x03, 0x23, 0x13, 0x33, 0x0F, 0x73]


def pack(d):
    v, pos = 0, 0
    for n in CTRL_NAMES:
        w = WIDTH[n]
        v |= (int(d[n]) & ((1 << w) - 1)) << pos
        pos += w
    return v


def care_mask(care):
    m, pos = 0, 0
    for n in CTRL_NAMES:
        w = WIDTH[n]
        if care[n]:
            m |= ((1 << w) - 1) << pos
        pos += w
    return m


def corpus(rng, n_random):
    words = []
    # systematic: each opcode x funct3 x funct7 in {0, 0x20, 0x01, 0x40, 0x7f}
    for opc in OPCODES:
        for f3 in range(8):
            for f7 in (0x00, 0x20, 0x01, 0x40, 0x7F):
                for _ in range(4):
                    w = rng.getrandbits(32)
                    w = (w & ~0x7F) | opc
                    w = (w & ~(7 << 12)) | (f3 << 12)
                    w = (w & ~(0x7F << 25)) | (f7 << 25)
                    words.append(w)
    # special words
    words += [0x0000_0000, 0xFFFF_FFFF, 0x0000_0073, 0x0010_0073, 0x0020_0073,
              0x1050_0073, 0x3020_0073, 0x0000_100F, 0x0FF0_000F, 0x8330_000F,
              0x0100_000F, 0x3400_1073, 0x0000_0013, 0x0000_0001]
    # opcode-structured random
    for _ in range(n_random):
        w = (rng.getrandbits(32) & ~0x7F) | rng.choice(OPCODES)
        words.append(w)
    # fully random
    for _ in range(n_random // 4):
        words.append(rng.getrandbits(32))
    return words


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('-o', '--out', default='tests/vectors/decoder_vectors.hex')
    ap.add_argument('--seed', type=int, default=1)
    ap.add_argument('-n', type=int, default=20000)
    a = ap.parse_args()
    rng = random.Random(a.seed)
    os.makedirs(os.path.dirname(a.out) or '.', exist_ok=True)
    words = corpus(rng, a.n)
    n_illegal = 0
    with open(a.out, 'w') as fh:
        for w in words:
            v, c = expected_controls(w)
            n_illegal += v['illegal']
            fh.write('%08x%08x%08x\n' % (w, pack(v), care_mask(c)))
    print('wrote %d vectors (%d illegal) to %s' % (len(words), n_illegal, a.out))


if __name__ == '__main__':
    main()
