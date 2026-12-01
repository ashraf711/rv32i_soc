#!/usr/bin/env python3
"""
gen_random_prog.py -- constrained-random RV32I program generator.

Writes <out>/imem.hex and <out>/dmem.hex (no toolchain needed: machine code
is produced by the encoder below, which is cross-checked against the GNU
assembler by --selftest). The program is legal and always terminates:

  * x31 holds the DMEM base and is never written; loads/stores use it with
    random offsets aligned for their size (in-range, never faulting);
  * branches and jumps go FORWARD by 1..4 instructions (JALR targets are
    computed with AUIPC, sometimes with bit 0 set to test the &~1 rule);
  * x0 appears as a destination now and then (writes must be discarded);
  * the epilogue writes TEST_STATUS = 1 and executes ECALL.
  * --fault appends one random fault instead of the normal epilogue.

Correctness is judged by comparing the RTL commit trace with the ISS:
  python3 model/gen_random_prog.py --seed 7 -o tests/random/rand_7
"""
import argparse
import os
import random
import subprocess
import sys
import tempfile

M32 = 0xFFFF_FFFF
DMEM_BASE = 0x0001_0000


# ---------------------------------------------------------------- encoder
def r_type(f7, rs2, rs1, f3, rd, opc):
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | opc

def i_type(imm, rs1, f3, rd, opc):
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | opc

def s_type(imm, rs2, rs1, f3, opc=0x23):
    imm &= 0xFFF
    return ((imm >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | ((imm & 0x1F) << 7) | opc

def b_type(imm, rs2, rs1, f3, opc=0x63):
    imm &= 0x1FFF
    return (((imm >> 12) & 1) << 31) | (((imm >> 5) & 0x3F) << 25) | (rs2 << 20) | (rs1 << 15) | \
           (f3 << 12) | (((imm >> 1) & 0xF) << 8) | (((imm >> 11) & 1) << 7) | opc

def u_type(imm20, rd, opc):
    return ((imm20 & 0xFFFFF) << 12) | (rd << 7) | opc

def j_type(imm, rd, opc=0x6F):
    imm &= 0x1FFFFF
    return (((imm >> 20) & 1) << 31) | (((imm >> 1) & 0x3FF) << 21) | (((imm >> 11) & 1) << 20) | \
           (((imm >> 12) & 0xFF) << 12) | (rd << 7) | opc


OP = {'add': (0, 0), 'sub': (0x20, 0), 'sll': (0, 1), 'slt': (0, 2), 'sltu': (0, 3),
      'xor': (0, 4), 'srl': (0, 5), 'sra': (0x20, 5), 'or': (0, 6), 'and': (0, 7)}
OPIMM = {'addi': 0, 'slti': 2, 'sltiu': 3, 'xori': 4, 'ori': 6, 'andi': 7}
SHIMM = {'slli': (0, 1), 'srli': (0, 5), 'srai': (0x20, 5)}
BR = {'beq': 0, 'bne': 1, 'blt': 4, 'bge': 5, 'bltu': 6, 'bgeu': 7}
LD = {'lb': (0, 1), 'lh': (1, 2), 'lw': (2, 4), 'lbu': (4, 1), 'lhu': (5, 2)}
ST = {'sb': (0, 1), 'sh': (1, 2), 'sw': (2, 4)}


def enc(m, rd=0, rs1=0, rs2=0, imm=0):
    """Encode one instruction; returns (word, assembler text)."""
    if m in OP:
        f7, f3 = OP[m]; return r_type(f7, rs2, rs1, f3, rd, 0x33), '%s x%d, x%d, x%d' % (m, rd, rs1, rs2)
    if m in OPIMM:
        return i_type(imm, rs1, OPIMM[m], rd, 0x13), '%s x%d, x%d, %d' % (m, rd, rs1, imm)
    if m in SHIMM:
        f7, f3 = SHIMM[m]; return r_type(f7, imm & 31, rs1, f3, rd, 0x13), '%s x%d, x%d, %d' % (m, rd, rs1, imm)
    if m in LD:
        return i_type(imm, rs1, LD[m][0], rd, 0x03), '%s x%d, %d(x%d)' % (m, rd, imm, rs1)
    if m in ST:
        return s_type(imm, rs2, rs1, ST[m][0]), '%s x%d, %d(x%d)' % (m, rs2, imm, rs1)
    if m in BR:
        return b_type(imm, rs2, rs1, BR[m]), '%s x%d, x%d, .%+d' % (m, rs1, rs2, imm)
    if m == 'lui':
        return u_type(imm, rd, 0x37), 'lui x%d, 0x%x' % (rd, imm & 0xFFFFF)
    if m == 'auipc':
        return u_type(imm, rd, 0x17), 'auipc x%d, 0x%x' % (rd, imm & 0xFFFFF)
    if m == 'jal':
        return j_type(imm, rd), 'jal x%d, .%+d' % (rd, imm)
    if m == 'jalr':
        return i_type(imm, rs1, 0, rd, 0x67), 'jalr x%d, %d(x%d)' % (rd, imm, rs1)
    if m == 'fence':
        return 0x0FF0000F, 'fence iorw, iorw'
    if m == 'ecall':
        return 0x00000073, 'ecall'
    raise ValueError(m)


# ---------------------------------------------------------------- generator
class Gen:
    BASE = 31                                    # x31 = DMEM base, never written

    def __init__(self, rng, n_body):
        self.rng, self.n_body = rng, n_body
        self.code = []                           # list of (word, text)

    def reg(self, allow_zero=True):
        r = self.rng.randrange(0 if allow_zero else 1, 31)    # never x31
        return r

    def dst(self):
        return 0 if self.rng.random() < 0.05 else self.reg(False)

    def emit(self, m, **kw):
        self.code.append(enc(m, **kw))

    def simm12(self):
        r = self.rng.random()
        if r < 0.15: return self.rng.choice([-2048, 2047, -1, 0, 1])
        return self.rng.randint(-2048, 2047)

    def random_alu(self):
        rng = self.rng
        k = rng.random()
        if k < 0.35:
            self.emit(rng.choice(list(OP)), rd=self.dst(), rs1=self.reg(), rs2=self.reg())
        elif k < 0.65:
            self.emit(rng.choice(list(OPIMM)), rd=self.dst(), rs1=self.reg(), imm=self.simm12())
        elif k < 0.80:
            self.emit(rng.choice(list(SHIMM)), rd=self.dst(), rs1=self.reg(), imm=rng.randrange(32))
        elif k < 0.92:
            self.emit('lui', rd=self.dst(), imm=rng.getrandbits(20))
        else:
            self.emit('auipc', rd=self.dst(), imm=rng.getrandbits(20))

    def random_mem(self):
        rng = self.rng
        if rng.random() < 0.5:
            m = rng.choice(list(LD)); size = LD[m][1]
            self.emit(m, rd=self.dst(), rs1=self.BASE, imm=rng.randrange(0, 2048 // size) * size)
        else:
            m = rng.choice(list(ST)); size = ST[m][1]
            self.emit(m, rs2=self.reg(), rs1=self.BASE, imm=rng.randrange(0, 2048 // size) * size)

    def random_ctrl(self):
        """Forward control transfer over 'skip' random instructions."""
        rng = self.rng
        skip = rng.randint(1, 4)
        k = rng.random()
        if k < 0.6:
            self.emit(rng.choice(list(BR)), rs1=self.reg(), rs2=self.reg(), imm=4 * (skip + 1))
        elif k < 0.8:
            self.emit('jal', rd=self.dst(), imm=4 * (skip + 1))
        else:
            t = self.reg(False)
            odd = 1 if rng.random() < 0.3 else 0
            self.emit('auipc', rd=t, imm=0)                    # t = pc of auipc
            self.emit('jalr', rd=self.dst(), rs1=t, imm=4 * (skip + 2) + odd)
        for _ in range(skip):
            self.random_alu()

    def program(self, fault=None):
        rng = self.rng
        self.emit('lui', rd=self.BASE, imm=DMEM_BASE >> 12)    # x31 = 0x0001_0000
        for r in range(1, 31):                                 # random initial registers
            v = rng.getrandbits(32)
            hi, lo = (v + 0x800) >> 12, v & 0xFFF
            self.emit('lui', rd=r, imm=hi & 0xFFFFF)
            self.emit('addi', rd=r, rs1=r, imm=lo - 4096 if lo >= 2048 else lo)
        while len(self.code) < self.n_body:
            k = rng.random()
            if k < 0.55:   self.random_alu()
            elif k < 0.80: self.random_mem()
            elif k < 0.98: self.random_ctrl()
            else:          self.emit('fence')
        if fault is None:
            self.emit('lui', rd=30, imm=0x40001)               # TEST_STATUS
            self.emit('addi', rd=29, rs1=0, imm=1)
            self.emit('sw', rs2=29, rs1=30, imm=0)
            self.emit('ecall')
        else:
            self.fault(fault)
        return self.code

    def fault(self, kind):
        if kind == 'lw_mis':    self.emit('lw', rd=5, rs1=self.BASE, imm=2)
        elif kind == 'sh_mis':  self.emit('sh', rs2=5, rs1=self.BASE, imm=1)
        elif kind == 'ld_acc':  self.emit('lw', rd=5, rs1=0, imm=0x40)
        elif kind == 'st_acc':  self.emit('sw', rs2=5, rs1=0, imm=0x40)
        elif kind == 'illegal': self.code.append((0x0000_0000, '.word 0'))
        elif kind == 'jal_mis': self.emit('jal', rd=1, imm=6)
        else: raise ValueError(kind)


FAULTS = ['lw_mis', 'sh_mis', 'ld_acc', 'st_acc', 'illegal', 'jal_mis']


def write_images(code, out, rng):
    os.makedirs(out, exist_ok=True)
    if len(code) > 1024:
        sys.exit('program too large: %d words' % len(code))
    with open(os.path.join(out, 'imem.hex'), 'w') as fh:
        for i in range(1024):
            fh.write('%08x\n' % (code[i][0] if i < len(code) else 0))
    with open(os.path.join(out, 'dmem.hex'), 'w') as fh:
        for _ in range(1024):
            fh.write('%08x\n' % rng.getrandbits(32))       # random initial data
    with open(os.path.join(out, 'prog.S'), 'w') as fh:
        fh.write('# generated listing (for reading; images are written directly)\n')
        for i, (w, t) in enumerate(code):
            fh.write('/* %04x: %08x */  %s\n' % (4 * i, w, t))


# ---------------------------------------------------------------- self-test
def selftest(n=3000, seed=99):
    """Encode random instructions and compare with GNU as output."""
    cross = os.environ.get('CROSS', 'riscv64-unknown-elf-')
    rng = random.Random(seed)
    g = Gen(rng, 0)
    items = []
    for _ in range(n):
        g.code = []
        rng.choice([g.random_alu, g.random_mem])()
        items += g.code
    for m in BR:
        for imm in (-4096, -2, 2, 4094, 8, -8):
            items.append(enc(m, rs1=rng.randrange(32), rs2=rng.randrange(32), imm=imm))
    for imm in (-1048576, 1048574, 2, -2, 2048):
        items.append(enc('jal', rd=rng.randrange(32), imm=imm))
    for imm in (-2048, 2047, 1, -1):
        items.append(enc('jalr', rd=rng.randrange(32), rs1=rng.randrange(32), imm=imm))
    with tempfile.TemporaryDirectory() as d:
        src = os.path.join(d, 't.S')
        with open(src, 'w') as fh:
            fh.write('.option norvc\n.option norelax\n.text\n')
            for _, t in items:
                fh.write(t.replace('.+', '. + ').replace('.-', '. - ') + '\n')
        obj, elf, binf = (os.path.join(d, x) for x in ('t.o', 't.elf', 't.bin'))
        subprocess.check_call([cross + 'as', '-march=rv32i', '-mabi=ilp32', src, '-o', obj])
        subprocess.check_call([cross + 'ld', '-m', 'elf32lriscv', '-Ttext=0x1000000',
                               '--no-relax', '-e', '0', obj, '-o', elf])
        subprocess.check_call([cross + 'objcopy', '-O', 'binary', '-j', '.text', elf, binf])
        blob = open(binf, 'rb').read()
    bad = 0
    for i, (w, t) in enumerate(items):
        g_w = int.from_bytes(blob[4 * i:4 * i + 4], 'little')
        if g_w != w:
            bad += 1
            if bad <= 10:
                print('MISMATCH %-28s ours %08x gas %08x' % (t, w, g_w))
    print('encoder selftest: %d instructions, %d mismatches' % (len(items), bad))
    return bad == 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--seed', type=int, default=1)
    ap.add_argument('-o', '--out')
    ap.add_argument('-n', type=int, default=700, help='approximate program length (words)')
    ap.add_argument('--fault', choices=FAULTS + ['random'], help='end with a fault')
    ap.add_argument('--selftest', action='store_true', help='check encoder against GNU as')
    a = ap.parse_args()
    if a.selftest:
        sys.exit(0 if selftest() else 1)
    if not a.out:
        ap.error('-o is required')
    rng = random.Random(a.seed)
    fault = rng.choice(FAULTS) if a.fault == 'random' else a.fault
    code = Gen(rng, a.n).program(fault)
    write_images(code, a.out, rng)
    print('gen_random_prog: seed %d -> %s (%d words%s)'
          % (a.seed, a.out, len(code), ', fault ' + fault if fault else ''))


if __name__ == '__main__':
    main()
