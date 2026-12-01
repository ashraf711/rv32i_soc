#!/usr/bin/env python3
"""
rv32i_iss.py -- architectural reference model (instruction-set simulator)
for the RV32I SoC, following docs/spec_isa_mmio.tex v1.1.

Written independently of the SystemVerilog RTL (decode is table-driven by
mnemonic, immediates are assembled from the spec's bit-field diagrams) so
that the two implementations can check each other.

Models: 32 registers, IMEM (fetch-only), DMEM, the simulation test device
(TEST_STATUS / CONSOLE / VALUE writes), and the precise fault/halt model
(spec Table 3). Accesses to the accelerator window or CYCLE register are
NOT modeled (they are timing dependent) and raise UnsupportedAccess.

Commit-trace format (must match tb/tb_soc.sv exactly):
    <pc:08x> <instr:08x>[ r<n>=<val:08x>][ st <waddr:08x> <be:x> <data:08x>]
    HALT cause=<c> pc=<pc:08x> tval=<tval:08x>
    FINAL x<n>=<val:08x>              (n = 1..31, after the halt)
    FINAL dmem[<addr:08x>]=<val:08x>  (all 1024 DMEM words)
'st' data is the store data with disabled byte lanes masked to zero and
waddr is the word-aligned address. Register writes to x0 are not printed.

Usage:
    python3 model/rv32i_iss.py --imem imem.hex [--dmem dmem.hex]
                               [--trace out.trace] [--max-steps N]
"""
import argparse
import sys

M32 = 0xFFFF_FFFF

IMEM_BASE, IMEM_BYTES = 0x0000_0000, 4096
DMEM_BASE, DMEM_BYTES = 0x0001_0000, 4096
ACC_BASE, ACC_BYTES = 0x4000_0000, 256
TEST_BASE, TEST_BYTES = 0x4000_1000, 256

CAUSE = dict(INSTR_MISALIGNED=0, INSTR_ACCESS=1, ILLEGAL=2, BREAKPOINT=3,
             LOAD_MISALIGNED=4, LOAD_ACCESS=5, STORE_MISALIGNED=6,
             STORE_ACCESS=7, ECALL=11)


class UnsupportedAccess(Exception):
    pass


def sext(v, bits):
    v &= (1 << bits) - 1
    return (v - (1 << bits)) & M32 if v >> (bits - 1) else v


def signed(v):
    return v - (1 << 32) if v & 0x8000_0000 else v


def bits(x, hi, lo):
    return (x >> lo) & ((1 << (hi - lo + 1)) - 1)


# --------------------------------------------------------------------------
# Decode: returns (mnemonic, fields) or None if illegal (spec sec. 3.1)
# --------------------------------------------------------------------------
def imm_i(x): return sext(bits(x, 31, 20), 12)
def imm_s(x): return sext((bits(x, 31, 25) << 5) | bits(x, 11, 7), 12)
def imm_b(x): return sext((bits(x, 31, 31) << 12) | (bits(x, 7, 7) << 11) |
                          (bits(x, 30, 25) << 5) | (bits(x, 11, 8) << 1), 13)
def imm_u(x): return x & 0xFFFF_F000
def imm_j(x): return sext((bits(x, 31, 31) << 20) | (bits(x, 19, 12) << 12) |
                          (bits(x, 20, 20) << 11) | (bits(x, 30, 21) << 1), 21)


BRANCH = {0: 'beq', 1: 'bne', 4: 'blt', 5: 'bge', 6: 'bltu', 7: 'bgeu'}
LOAD = {0: 'lb', 1: 'lh', 2: 'lw', 4: 'lbu', 5: 'lhu'}
STORE = {0: 'sb', 1: 'sh', 2: 'sw'}
OPIMM = {0: 'addi', 2: 'slti', 3: 'sltiu', 4: 'xori', 6: 'ori', 7: 'andi'}
OP0 = {0: 'add', 1: 'sll', 2: 'slt', 3: 'sltu', 4: 'xor', 5: 'srl', 6: 'or', 7: 'and'}
OP1 = {0: 'sub', 5: 'sra'}


def decode(x):
    opc, rd, f3 = bits(x, 6, 0), bits(x, 11, 7), bits(x, 14, 12)
    rs1, rs2, f7 = bits(x, 19, 15), bits(x, 24, 20), bits(x, 31, 25)
    f = dict(rd=rd, rs1=rs1, rs2=rs2, f3=f3)
    if opc == 0b0110111: return 'lui', dict(f, imm=imm_u(x))
    if opc == 0b0010111: return 'auipc', dict(f, imm=imm_u(x))
    if opc == 0b1101111: return 'jal', dict(f, imm=imm_j(x))
    if opc == 0b1100111:
        return ('jalr', dict(f, imm=imm_i(x))) if f3 == 0 else None
    if opc == 0b1100011:
        return (BRANCH[f3], dict(f, imm=imm_b(x))) if f3 in BRANCH else None
    if opc == 0b0000011:
        return (LOAD[f3], dict(f, imm=imm_i(x))) if f3 in LOAD else None
    if opc == 0b0100011:
        return (STORE[f3], dict(f, imm=imm_s(x))) if f3 in STORE else None
    if opc == 0b0010011:
        if f3 in OPIMM: return OPIMM[f3], dict(f, imm=imm_i(x))
        if f3 == 1:     return ('slli', dict(f, imm=rs2)) if f7 == 0 else None
        if f7 == 0:     return 'srli', dict(f, imm=rs2)
        if f7 == 0x20:  return 'srai', dict(f, imm=rs2)
        return None
    if opc == 0b0110011:
        if f7 == 0:    return OP0[f3], f
        if f7 == 0x20: return (OP1[f3], f) if f3 in OP1 else None
        return None
    if opc == 0b0001111: return ('fence', f) if f3 == 0 else None
    if opc == 0b1110011:
        if x == 0x0000_0073: return 'ecall', f
        if x == 0x0010_0073: return 'ebreak', f
        return None
    return None


# --------------------------------------------------------------------------
# Expected decoder control outputs, used to generate tb_decoder vectors.
# Returns (values, care) dicts over the decoder's output names.
# --------------------------------------------------------------------------
ALU = dict(add=0, sub=1, sll=2, slt=3, sltu=4, xor=5, srl=6, sra=7, or_=8,
           and_=9, pass_b=10)
IMM = dict(I=0, S=1, B=2, U=3, J=4)
WB = dict(ALU=0, MEM=1, PC4=2)
CTRL_NAMES = ['rf_we', 'wb_sel', 'alu_op', 'alu_a_pc', 'alu_b_imm', 'imm_sel',
              'is_branch', 'is_jal', 'is_jalr', 'mem_re', 'mem_we',
              'is_ecall', 'is_ebreak', 'illegal']
# side-effect outputs are always compared
ALWAYS = ['rf_we', 'is_branch', 'is_jal', 'is_jalr', 'mem_re', 'mem_we',
          'is_ecall', 'is_ebreak', 'illegal']


def expected_controls(x):
    v = {n: 0 for n in CTRL_NAMES}
    care = {n: (n in ALWAYS) for n in CTRL_NAMES}
    d = decode(x)
    if d is None:
        v['illegal'] = 1
        return v, care
    m, _ = d

    def use(**kw):
        for k, val in kw.items():
            v[k] = val
            care[k] = True

    alu_of = {'addi': 'add', 'slti': 'slt', 'sltiu': 'sltu', 'xori': 'xor',
              'ori': 'or_', 'andi': 'and_', 'slli': 'sll', 'srli': 'srl',
              'srai': 'sra', 'or': 'or_', 'and': 'and_'}
    if m == 'lui':
        use(rf_we=1, wb_sel=WB['ALU'], alu_op=ALU['pass_b'], alu_b_imm=1, imm_sel=IMM['U'])
    elif m == 'auipc':
        use(rf_we=1, wb_sel=WB['ALU'], alu_op=ALU['add'], alu_a_pc=1, alu_b_imm=1, imm_sel=IMM['U'])
    elif m == 'jal':
        use(rf_we=1, wb_sel=WB['PC4'], is_jal=1, imm_sel=IMM['J'])
    elif m == 'jalr':
        use(rf_we=1, wb_sel=WB['PC4'], is_jalr=1, alu_op=ALU['add'], alu_a_pc=0,
            alu_b_imm=1, imm_sel=IMM['I'])
    elif m in BRANCH.values():
        use(is_branch=1, imm_sel=IMM['B'])
    elif m in LOAD.values():
        use(rf_we=1, wb_sel=WB['MEM'], mem_re=1, alu_op=ALU['add'], alu_a_pc=0,
            alu_b_imm=1, imm_sel=IMM['I'])
    elif m in STORE.values():
        use(mem_we=1, alu_op=ALU['add'], alu_a_pc=0, alu_b_imm=1, imm_sel=IMM['S'])
    elif m in ('addi', 'slti', 'sltiu', 'xori', 'ori', 'andi', 'slli', 'srli', 'srai'):
        use(rf_we=1, wb_sel=WB['ALU'], alu_op=ALU[alu_of[m]], alu_a_pc=0,
            alu_b_imm=1, imm_sel=IMM['I'])
    elif m in ('add', 'sub', 'sll', 'slt', 'sltu', 'xor', 'srl', 'sra', 'or', 'and'):
        use(rf_we=1, wb_sel=WB['ALU'], alu_op=ALU[alu_of.get(m, m)], alu_a_pc=0, alu_b_imm=0)
    elif m == 'fence':
        pass
    elif m == 'ecall':
        use(is_ecall=1)
    elif m == 'ebreak':
        use(is_ebreak=1)
    return v, care


# --------------------------------------------------------------------------
# Hex image I/O ($readmemh format: one 32-bit word per line)
# --------------------------------------------------------------------------
def read_hex(path, nwords):
    words = [0] * nwords
    i = 0
    with open(path) as fh:
        for line in fh:
            line = line.split('//')[0].strip()
            if not line:
                continue
            if line.startswith('@'):
                i = int(line[1:], 16)
                continue
            for tok in line.split():
                words[i] = int(tok, 16)
                i += 1
    return words


# --------------------------------------------------------------------------
# Simulator
# --------------------------------------------------------------------------
class Halt(Exception):
    def __init__(self, cause, pc, tval):
        super().__init__(cause)
        self.cause, self.pc, self.tval = cause, pc, tval


class ISS:
    def __init__(self, imem_words, dmem_words=None):
        self.imem = list(imem_words)
        self.dmem = bytearray(DMEM_BYTES)
        for i, w in enumerate(dmem_words or []):
            self.dmem[4 * i:4 * i + 4] = (w & M32).to_bytes(4, 'little')
        self.x = [0] * 32
        self.pc = 0
        self.test_status = 0
        self.console = []
        self.values = []
        self.trace = []
        self.halt = None
        self.steps = 0

    # ---- data memory map ----
    def _region(self, a):
        if DMEM_BASE <= a < DMEM_BASE + DMEM_BYTES: return 'dmem'
        if ACC_BASE <= a < ACC_BASE + ACC_BYTES: return 'acc'
        if TEST_BASE <= a < TEST_BASE + TEST_BYTES: return 'test'
        return None

    def _load_word(self, a):
        r = self._region(a)
        w = a & ~3
        if r == 'dmem':
            o = w - DMEM_BASE
            return int.from_bytes(self.dmem[o:o + 4], 'little')
        if r == 'test':
            off = w - TEST_BASE
            if off == 0x00: return self.test_status
            if off in (0x08, 0x0C): return 0
            if off == 0x04: raise UnsupportedAccess('CYCLE read at pc=%08x' % self.pc)
            return 0  # RAZ
        raise UnsupportedAccess('load from %08x (acc not modeled)' % a)

    def _store(self, a, be, data):
        r = self._region(a)
        w = a & ~3
        if r == 'dmem':
            o = w - DMEM_BASE
            for i in range(4):
                if be >> i & 1:
                    self.dmem[o + i] = (data >> (8 * i)) & 0xFF
            return
        if r == 'test':
            off = w - TEST_BASE
            word = int.from_bytes(bytes((data >> 8 * i) & 0xFF if be >> i & 1 else 0
                                        for i in range(4)), 'little')
            if off == 0x00 and word != 0:
                self.test_status = word
            elif off == 0x08 and be & 1:
                self.console.append(chr(data & 0xFF))
            elif off == 0x0C:
                self.values.append(word)
            return
        raise UnsupportedAccess('store to %08x (acc not modeled)' % a)

    # ---- one instruction ----
    def step(self):
        pc = self.pc
        if not (IMEM_BASE <= pc < IMEM_BASE + IMEM_BYTES):
            raise Halt(CAUSE['INSTR_ACCESS'], pc, pc)
        ins = self.imem[(pc - IMEM_BASE) >> 2]
        d = decode(ins)
        if d is None:
            raise Halt(CAUSE['ILLEGAL'], pc, ins)
        m, f = d
        if m == 'ebreak': raise Halt(CAUSE['BREAKPOINT'], pc, pc)
        if m == 'ecall':  raise Halt(CAUSE['ECALL'], pc, 0)

        x = self.x
        a, b = x[f['rs1']], x[f['rs2']]
        imm = f.get('imm', 0)
        rd_val = None
        st = None
        npc = (pc + 4) & M32

        def take(target):
            if target & 3:
                raise Halt(CAUSE['INSTR_MISALIGNED'], pc, target)
            return target

        if m == 'lui':     rd_val = imm
        elif m == 'auipc': rd_val = (pc + imm) & M32
        elif m == 'jal':
            npc = take((pc + imm) & M32); rd_val = (pc + 4) & M32
        elif m == 'jalr':
            npc = take(((a + imm) & M32) & ~1); rd_val = (pc + 4) & M32
        elif m in BRANCH.values():
            cond = {'beq': a == b, 'bne': a != b,
                    'blt': signed(a) < signed(b), 'bge': signed(a) >= signed(b),
                    'bltu': a < b, 'bgeu': a >= b}[m]
            if cond:
                npc = take((pc + imm) & M32)
        elif m in LOAD.values():
            addr = (a + imm) & M32
            size = {'lb': 1, 'lbu': 1, 'lh': 2, 'lhu': 2, 'lw': 4}[m]
            if addr % size:
                raise Halt(CAUSE['LOAD_MISALIGNED'], pc, addr)
            if self._region(addr) is None:
                raise Halt(CAUSE['LOAD_ACCESS'], pc, addr)
            word = self._load_word(addr)
            v = (word >> (8 * (addr & 3))) & ((1 << (8 * size)) - 1)
            rd_val = sext(v, 8 * size) if m in ('lb', 'lh') else v
        elif m in STORE.values():
            addr = (a + imm) & M32
            size = {'sb': 1, 'sh': 2, 'sw': 4}[m]
            if addr % size:
                raise Halt(CAUSE['STORE_MISALIGNED'], pc, addr)
            if self._region(addr) is None:
                raise Halt(CAUSE['STORE_ACCESS'], pc, addr)
            sh = 8 * (addr & 3)
            be = ((1 << size) - 1) << (addr & 3)
            data = ((b & ((1 << (8 * size)) - 1)) << sh) & M32
            self._store(addr, be, data)
            st = (addr & ~3, be, data)
        elif m == 'fence':
            pass
        else:
            sh = (imm if m in ('slli', 'srli', 'srai') else b) & 31
            op2 = imm if m in ('addi', 'slti', 'sltiu', 'xori', 'ori', 'andi') else b
            if m in ('addi', 'add'):    rd_val = (a + op2) & M32
            elif m == 'sub':            rd_val = (a - b) & M32
            elif m in ('slti', 'slt'):  rd_val = int(signed(a) < signed(op2))
            elif m in ('sltiu', 'sltu'): rd_val = int(a < (op2 & M32))
            elif m in ('xori', 'xor'):  rd_val = a ^ op2
            elif m in ('ori', 'or'):    rd_val = a | op2
            elif m in ('andi', 'and'):  rd_val = a & op2
            elif m in ('slli', 'sll'):  rd_val = (a << sh) & M32
            elif m in ('srli', 'srl'):  rd_val = a >> sh
            elif m in ('srai', 'sra'):  rd_val = (signed(a) >> sh) & M32
            else:
                raise AssertionError('unhandled ' + m)

        # ---- commit ----
        line = '%08x %08x' % (pc, ins)
        if rd_val is not None and f['rd'] != 0:
            x[f['rd']] = rd_val & M32
            line += ' r%d=%08x' % (f['rd'], rd_val & M32)
        if st is not None:
            line += ' st %08x %x %08x' % st
        self.trace.append(line)
        self.pc = npc
        self.steps += 1

    def run(self, max_steps=200_000):
        try:
            while self.steps < max_steps:
                self.step()
        except Halt as h:
            self.halt = h
            self.trace.append('HALT cause=%d pc=%08x tval=%08x' % (h.cause, h.pc, h.tval))
            for r in range(1, 32):
                self.trace.append('FINAL x%d=%08x' % (r, self.x[r]))
            for w in range(DMEM_BYTES // 4):
                v = int.from_bytes(self.dmem[4 * w:4 * w + 4], 'little')
                self.trace.append('FINAL dmem[%08x]=%08x' % (DMEM_BASE + 4 * w, v))
            return h
        raise RuntimeError('ISS: no halt within %d steps' % max_steps)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[1])
    ap.add_argument('--imem', required=True)
    ap.add_argument('--dmem')
    ap.add_argument('--trace')
    ap.add_argument('--max-steps', type=int, default=200_000)
    ap.add_argument('--expect', action='store_true',
                    help='print only "<TEST_STATUS hex> <halt cause>" (for scripts)')
    args = ap.parse_args()
    iss = ISS(read_hex(args.imem, IMEM_BYTES // 4),
              read_hex(args.dmem, DMEM_BYTES // 4) if args.dmem else None)
    h = iss.run(args.max_steps)
    if args.expect:
        print('%x %d' % (iss.test_status, h.cause))
        return 0
    if args.trace:
        with open(args.trace, 'w') as fh:
            fh.write('\n'.join(iss.trace) + '\n')
    print('ISS: %d instructions, halt cause=%d pc=%08x tval=%08x, TEST_STATUS=%08x'
          % (iss.steps, h.cause, h.pc, h.tval, iss.test_status))
    if iss.console:
        print('ISS console: ' + ''.join(iss.console))
    return 0


if __name__ == '__main__':
    sys.exit(main())
