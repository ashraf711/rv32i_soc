#!/usr/bin/env python3
"""
elf2hex.py -- convert a linked RV32 ELF into imem.hex / dmem.hex
($readmemh format, one little-endian 32-bit word per line; line n is the
word at region base + 4n). Uses only the ELF program headers (PT_LOAD),
so no third-party packages are needed.

  python3 scripts/elf2hex.py prog.elf outdir/

Byte-order self-check: the first instruction word written to imem.hex is
compared with the raw bytes at the ELF entry point decoded little-endian.
"""
import os
import struct
import sys

REGIONS = {'imem': (0x0000_0000, 4096), 'dmem': (0x0001_0000, 4096)}


def load_segments(path):
    data = open(path, 'rb').read()
    if data[:4] != b'\x7fELF' or data[4] != 1 or data[5] != 1:
        sys.exit('elf2hex: %s is not a 32-bit little-endian ELF' % path)
    (e_type, e_machine, _, e_entry, e_phoff, _, _, _, e_phentsize, e_phnum) = \
        struct.unpack_from('<HHIIIIIHHH', data, 16)
    if e_machine != 243:
        sys.exit('elf2hex: not a RISC-V ELF')
    segs = []
    for i in range(e_phnum):
        p_type, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, _, _ = \
            struct.unpack_from('<IIIIIIII', data, e_phoff + i * e_phentsize)
        if p_type == 1 and p_filesz:                      # PT_LOAD
            segs.append((p_paddr, data[p_offset:p_offset + p_filesz]))
    return e_entry, segs


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    elf, outdir = sys.argv[1], sys.argv[2]
    os.makedirs(outdir, exist_ok=True)
    entry, segs = load_segments(elf)
    images = {k: bytearray(size) for k, (_, size) in REGIONS.items()}
    for addr, blob in segs:
        for name, (base, size) in REGIONS.items():
            if base <= addr and addr + len(blob) <= base + size:
                images[name][addr - base:addr - base + len(blob)] = blob
                break
        else:
            sys.exit('elf2hex: segment at 0x%08x (+%d) is outside IMEM/DMEM' % (addr, len(blob)))
    for name, img in images.items():
        words = struct.unpack('<%dI' % (len(img) // 4), img)
        with open(os.path.join(outdir, name + '.hex'), 'w') as fh:
            fh.write(''.join('%08x\n' % w for w in words))
    # byte-order check at the entry point
    first = struct.unpack_from('<I', images['imem'], entry)[0]
    raw = next(b for a, b in segs if a <= entry < a + len(b))
    seg_base = next(a for a, b in segs if a <= entry < a + len(b))
    expect = int.from_bytes(raw[entry - seg_base:entry - seg_base + 4], 'little')
    if first != expect or first & 3 != 3:
        sys.exit('elf2hex: byte-order check failed (%08x vs %08x)' % (first, expect))
    print('elf2hex: %s -> %s/{imem,dmem}.hex (entry %08x, first instr %08x)'
          % (elf, outdir, entry, first))


if __name__ == '__main__':
    main()
