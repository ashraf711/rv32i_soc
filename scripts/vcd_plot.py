#!/usr/bin/env python3
"""vcd_plot.py -- draw digital timing diagrams from a VCD file to PDF (no simulator).

Clock and single-bit signals are drawn as step waveforms. Buses are drawn as hexagon
segments labelled in hex. x/z values are drawn in red.

Report presets (windows are picked automatically from signal events and printed):
    scripts/vcd_plot.py --waves docs/report/waves --out docs/report/figures all
    scripts/vcd_plot.py --waves docs/report/waves --out docs/report/figures soc_branch

Ad-hoc use:
    scripts/vcd_plot.py --vcd soc.vcd --sig tb_soc.dut.clk --sig tb_soc.dut.u_core.pc_q \\
        --sig tb_soc.dut.u_acc.c:31:0=C00 --from 100 --to 220 -o out.pdf

A signal spec is NAME[:MSB:LSB][=LABEL]. NAME is the full dotted hierarchical name, or any
unique suffix of it. Times are in ns.

Needs matplotlib. `make figures` runs it through `uv run --with matplotlib` by default.
"""
import argparse
import bisect
import difflib
import os
import sys

_UNITS = {'s': 1e9, 'ms': 1e6, 'us': 1e3, 'ns': 1.0, 'ps': 1e-3, 'fs': 1e-6}


# --------------------------------------------------------------------------- VCD parsing
class Vcd:
    """Header of a VCD plus value-change traces for the requested signals.

    A trace is a list of (time_ns, value) with value an MSB-first string of 0/1/x/z of
    the declared width; consecutive equal values are merged."""

    def __init__(self, path):
        self.path = path
        self.vars = {}          # full name -> (id, width)
        self.ns_per_tick = 1.0
        self._body_offset = 0
        self._read_header()

    def _read_header(self):
        toks = []
        with open(self.path, 'r', errors='replace') as fh:
            while True:
                line = fh.readline()
                if not line:
                    raise ValueError(f'{self.path}: no $enddefinitions')
                toks.extend(line.split())
                if '$enddefinitions' in line:
                    self._body_offset = fh.tell()
                    break
        scopes, i = [], 0
        while i < len(toks):
            t = toks[i]
            if t == '$scope':
                scopes.append(toks[i + 2])
                i += 4
            elif t == '$upscope':
                scopes.pop()
                i += 2
            elif t == '$var':
                end = toks.index('$end', i)
                width, ident, ref = int(toks[i + 2]), toks[i + 3], toks[i + 4]
                self.vars['.'.join(scopes + [ref])] = (ident, width)
                i = end + 1
            elif t == '$timescale':
                end = toks.index('$end', i)
                spec = ''.join(toks[i + 1:end])
                num = ''.join(c for c in spec if c.isdigit()) or '1'
                self.ns_per_tick = int(num) * _UNITS[spec[len(num):]]
                i = end + 1
            else:
                i += 1

    def resolve(self, name):
        """Full name for an exact name or a unique dotted suffix."""
        if name in self.vars:
            return name
        hits = [n for n in self.vars if n.endswith('.' + name)]
        if len(hits) == 1:
            return hits[0]
        if len(hits) > 1:
            raise KeyError(f'{name!r} is ambiguous in {self.path}: ' + ', '.join(sorted(hits)[:6]))
        leaf = name.split('.')[-1]
        close = [n for n in self.vars
                 if difflib.get_close_matches(leaf, [n.split('.')[-1]], n=1, cutoff=0.75)][:5]
        raise KeyError(f'{name!r} not found in {self.path}'
                       + (f'; close matches: {", ".join(close)}' if close else ''))

    def traces(self, names):
        """Stream the body once and return {full_name: trace} for the given full names."""
        by_id = {}
        for n in names:
            ident, width = self.vars[n]
            by_id.setdefault(ident, (width, []))
        t = 0.0
        with open(self.path, 'r', errors='replace') as fh:
            fh.seek(self._body_offset)
            for line in fh:
                if not line or line[0] == '$':
                    continue
                c = line[0]
                if c == '#':
                    t = int(line[1:]) * self.ns_per_tick
                    continue
                if c in 'bB':
                    val, ident = line[1:].split()
                elif c in 'rR':
                    continue
                elif c in '01xzXZ':
                    val, ident = c, line[1:].strip()
                else:
                    continue
                ent = by_id.get(ident)
                if ent is None:
                    continue
                width, tr = ent
                val = val.lower()
                if len(val) < width:
                    pad = val[0] if val[0] in 'xz' else '0'
                    val = pad * (width - len(val)) + val
                if tr and tr[-1][0] == t:
                    tr[-1] = (t, val)
                    if len(tr) > 1 and tr[-2][1] == val:
                        tr.pop()
                elif not tr or tr[-1][1] != val:
                    tr.append((t, val))
        return {n: by_id[self.vars[n][0]][1] for n in names}


def slice_bits(trace, width, msb, lsb):
    out = []
    for t, v in trace:
        s = v[width - 1 - msb: width - lsb]
        if not out or out[-1][1] != s:
            out.append((t, s))
    return out


def rises(trace, after=float('-inf')):
    """Times where a 1-bit trace becomes 1 from a non-1 value, strictly after `after`."""
    out = []
    for k in range(1, len(trace)):
        if trace[k][1] == '1' and trace[k - 1][1] != '1' and trace[k][0] > after:
            out.append(trace[k][0])
    return out


def sample(trace, t):
    """Value of a trace at time t ('x' before its first change)."""
    i = bisect.bisect_right([p[0] for p in trace], t) - 1
    return trace[i][1] if i >= 0 else 'x'


def to_hex(v):
    if all(b in '01' for b in v):
        return format(int(v, 2), '0{}X'.format((len(v) + 3) // 4))
    if all(b == 'z' for b in v):
        return 'z'
    if all(b in 'xz' for b in v):
        return 'x'
    v = v.zfill((len(v) + 3) // 4 * 4)
    out = ''
    for k in range(0, len(v), 4):
        nib = v[k:k + 4]
        out += format(int(nib, 2), 'X') if all(b in '01' for b in nib) else 'x'
    return out


# --------------------------------------------------------------------------- signals
class Sig:
    def __init__(self, label, trace, width):
        self.label, self.trace, self.width = label, trace, width


def load(vcd, specs):
    """specs: list of NAME[:MSB:LSB][=LABEL] strings -> list of Sig."""
    parsed = []
    for spec in specs:
        label = None
        if '=' in spec:
            spec, label = spec.split('=', 1)
        parts = spec.split(':')
        full = vcd.resolve(parts[0])
        rng = (int(parts[1]), int(parts[2])) if len(parts) == 3 else None
        parsed.append((full, rng, label))
    tr = vcd.traces(sorted({p[0] for p in parsed}))
    sigs = []
    for full, rng, label in parsed:
        width = vcd.vars[full][1]
        t = tr[full]
        if rng:
            t, width = slice_bits(t, width, *rng), rng[0] - rng[1] + 1
        sigs.append(Sig(label or full.split('.')[-1], t, width))
    return sigs


# --------------------------------------------------------------------------- rendering
def plot(sigs, t0, t1, out, title=None, clk_trace=None):
    import matplotlib
    matplotlib.use('Agg')
    matplotlib.rcParams.update({'pdf.fonttype': 42, 'ps.fonttype': 42,
                                'font.size': 7, 'font.family': 'DejaVu Sans'})
    import matplotlib.pyplot as plt
    from matplotlib.patches import Polygon

    row_h, hi = 1.0, 0.7
    fig_w = 7.0
    fig_h = 0.55 + 0.30 * len(sigs) + (0.2 if title else 0)
    fig, ax = plt.subplots(figsize=(fig_w, fig_h))
    left_in = 0.95
    fig.subplots_adjust(left=left_in / fig_w, right=0.985,
                        bottom=0.38 / fig_h, top=1 - (0.28 if title else 0.08) / fig_h)
    span = t1 - t0
    ns_per_in = span / (fig_w * (1 - left_in / fig_w - 0.015))
    slope = min(span * 0.006, 0.6)
    char_ns = 0.62 * 6.5 / 72 * ns_per_in        # approx. width of one 6.5 pt glyph in ns
    red = '#c0392b'

    if clk_trace:
        for t in rises(clk_trace):
            if t0 <= t <= t1:
                ax.axvline(t, color='#bbbbbb', lw=0.4, ls=':', zorder=0)

    def segments(trace):
        """(start, end, value) pieces of a trace clipped to [t0, t1]; 'x' before the first change."""
        i = bisect.bisect_right([p[0] for p in trace], t0) - 1
        cur_t, cur_v = t0, (trace[i][1] if i >= 0 else 'x')
        segs = []
        for k in range(i + 1, len(trace)):
            if trace[k][0] >= t1:
                break
            segs.append((cur_t, trace[k][0], cur_v))
            cur_t, cur_v = trace[k]
        segs.append((cur_t, t1, cur_v))
        return [g for g in segs if g[1] > g[0]]

    yt, yl = [], []
    for r, sig in enumerate(sigs):
        base = -r * row_h
        yt.append(base + hi / 2)
        yl.append(sig.label)
        segs = segments(sig.trace)
        if sig.width == 1:
            prev = None
            for s, e, v in segs:
                if v in '01':
                    y = base + (hi if v == '1' else 0)
                    ax.plot([s, e], [y, y], color='black', lw=0.9, solid_capstyle='butt')
                    if prev is not None and prev != y:
                        ax.plot([s, s], [prev, y], color='black', lw=0.9)
                    prev = y
                else:
                    ax.add_patch(plt.Rectangle((s, base + 0.1), e - s, hi - 0.2,
                                               facecolor=red, alpha=0.25, lw=0))
                    ax.plot([s, e], [base + hi / 2] * 2, color=red, lw=0.9)
                    prev = None
        else:
            mid = base + hi / 2
            for s, e, v in segs:
                d = min(slope, (e - s) / 3)
                lft = d if s > t0 else 0
                rgt = d if e < t1 else 0
                pts = [(s, mid), (s + lft, base + hi), (e - rgt, base + hi),
                       (e, mid), (e - rgt, base), (s + lft, base)]
                bad = any(b in 'xz' for b in v)
                ax.add_patch(Polygon(pts, closed=True, lw=0.7,
                                     edgecolor=red if bad else 'black',
                                     facecolor='#f6d5d1' if bad else 'white'))
                room = (e - s) - 2 * d
                full = to_hex(v)
                short = full.lstrip('0') or '0'
                for txt, fs in ((full, 6.5), (full, 5.5), (short, 6.5), (short, 5.5)):
                    if len(txt) * char_ns * fs / 6.5 < room:
                        ax.text((s + e) / 2, mid, txt, ha='center', va='center',
                                fontsize=fs, family='DejaVu Sans Mono',
                                color=red if bad else 'black')
                        break

    ax.set_xlim(t0, t1)
    ax.set_ylim(-(len(sigs) - 1) * row_h - 0.25, hi + 0.25)
    ax.set_yticks(yt)
    ax.set_yticklabels(yl, family='DejaVu Sans Mono')
    ax.tick_params(axis='y', length=0)
    ax.set_xlabel('time (ns)')
    for side in ('top', 'right', 'left'):
        ax.spines[side].set_visible(False)
    if title:
        ax.set_title(title, fontsize=8)
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    fig.savefig(out)
    plt.close(fig)


# --------------------------------------------------------------------------- presets
def clk_edges(vcd, clk):
    tr = vcd.traces([vcd.resolve(clk)])
    tr = next(iter(tr.values()))
    return tr, rises(tr)


def edge_idx(edges, t):
    """Index of the last rising clock edge at or before t."""
    return bisect.bisect_right(edges, t + 1e-9) - 1


def report(name, out, edges, i0, i1, anchor):
    t0, t1 = edges[i0], edges[i1]
    print(f'{name}: window [{t0:g}, {t1:g}] ns ({i1 - i0} cycles), {anchor} -> {out}')


def fig_acc(waves, outdir):
    vcd = Vcd(os.path.join(waves, 'acc_unit.vcd'))
    clk_tr, edges = clk_edges(vcd, 'tb_acc.dut.clk')
    tr = vcd.traces([vcd.resolve('tb_acc.dut.rst_n'), vcd.resolve('tb_acc.dut.busy_q'),
                     vcd.resolve('tb_acc.dut.done_q')])
    rst, busy, done = (tr[vcd.resolve(n)] for n in ('tb_acc.dut.rst_n', 'tb_acc.dut.busy_q',
                                                     'tb_acc.dut.done_q'))
    c = vcd.traces([vcd.resolve('tb_acc.dut.c')])[vcd.resolve('tb_acc.dut.c')]
    t_rst = rises(rst)[0]
    # first START -> DONE transaction whose result C is not all zero (a readable example)
    for t_busy in rises(busy, t_rst):
        t_done = rises(done, t_busy)[0]
        if '1' in sample(c, t_done):
            break
    i0, i1 = edge_idx(edges, t_busy) - 2, edge_idx(edges, t_done) + 3
    out = os.path.join(outdir, 'acc_transaction.pdf')
    sigs = load(vcd, ['tb_acc.dut.clk', 'tb_acc.dut.start_req', 'tb_acc.dut.busy_q',
                      'tb_acc.dut.done_q', 'tb_acc.dut.err_q', 'tb_acc.dut.k_q',
                      'tb_acc.dut.c:31:0=C00', 'tb_acc.dut.c:63:32=C01',
                      'tb_acc.dut.c:95:64=C10', 'tb_acc.dut.c:127:96=C11'])
    plot(sigs, edges[i0], edges[i1], out, clk_trace=clk_tr,
         title='acc_top: one START -> DONE transaction (tb_acc)')
    report('acc_transaction', out, edges, i0, i1,
           f'anchor first busy_q rise with C != 0 @ {t_busy:g} ns, done_q rise @ {t_done:g} ns')


def fig_soc_acc(waves, outdir):
    vcd = Vcd(os.path.join(waves, 'soc_acc_basic.vcd'))
    clk_tr, edges = clk_edges(vcd, 'tb_soc.dut.clk')
    nb, nd = vcd.resolve('dut.u_acc.busy_q'), vcd.resolve('dut.u_acc.done_q')
    na, ns = vcd.resolve('tb_soc.dut.ext_addr'), vcd.resolve('tb_soc.dut.sel_acc')
    tr = vcd.traces([nb, nd, na, ns])
    t_busy = rises(tr[nb])[0]
    t_done = rises(tr[nd], t_busy)[0]
    # STATUS reads (ACC base + 0x04), sampled mid-cycle; window ends one cycle after the
    # first STATUS read that sees DONE
    status = format(0x40000004, '032b')
    polls = [k for k in range(edge_idx(edges, t_busy), len(edges) - 1)
             if sample(tr[ns], edges[k] + 2.5) == '1' and sample(tr[na], edges[k] + 2.5) == status]
    k_last = next(k for k in polls if edges[k] >= t_done)
    i0, i1 = edge_idx(edges, t_busy) - 4, k_last + 2
    out = os.path.join(outdir, 'soc_acc.pdf')
    sigs = load(vcd, ['tb_soc.dut.clk', 'dut.u_core.pc_q', 'dut.u_core.instr',
                      'tb_soc.dut.dmem_we', 'tb_soc.dut.d_we', 'tb_soc.dut.sel_acc',
                      'tb_soc.dut.ext_addr', 'dut.u_acc.busy_q=acc.busy_q',
                      'dut.u_acc.done_q=acc.done_q'])
    plot(sigs, edges[i0], edges[i1], out, clk_trace=clk_tr,
         title='SoC: accelerator START store and STATUS poll (acc_basic)')
    report('soc_acc', out, edges, i0, i1,
           f'anchor acc busy_q rise @ {t_busy:g} ns, done_q rise @ {t_done:g} ns, '
           f'STATUS reads @ {", ".join(f"{edges[k]:g}" for k in polls if k < i1)} ns')


def fig_soc_branch(waves, outdir, ncyc=12):
    vcd = Vcd(os.path.join(waves, 'soc_isa_branch.vcd'))
    clk_tr, edges = clk_edges(vcd, 'tb_soc.dut.clk')
    nbr, nib, nrst = (vcd.resolve(n) for n in ('dut.u_core.br_taken', 'dut.u_core.is_branch',
                                                'tb_soc.dut.rst_sync_q'))
    tr = vcd.traces([nbr, nib, nrst])
    t_rst = rises(tr[nrst])[0]
    # per-cycle branch outcome, sampled mid-cycle: None (no branch), True/False (taken or not)
    outcome = [None if sample(tr[nib], t + 2.5) != '1' else sample(tr[nbr], t + 2.5) == '1'
               for t in edges]
    # earliest ncyc-cycle window after reset with a taken and a not-taken branch,
    # starting 2 cycles before its first branch
    k_rst = edge_idx(edges, t_rst) + 1
    for i0 in range(k_rst, len(edges) - ncyc):
        w = outcome[i0 + 2:i0 + ncyc]
        if outcome[i0 + 2] is not None and True in w and False in w:
            break
    i1 = i0 + ncyc
    t_br = edges[i0 + 2]
    out = os.path.join(outdir, 'soc_branch.pdf')
    sigs = load(vcd, ['tb_soc.dut.clk', 'dut.u_core.pc_q', 'dut.u_core.instr',
                      'dut.u_core.is_branch', 'dut.u_core.br_taken', 'dut.u_core.redirect',
                      'dut.u_core.rf_we_commit'])
    plot(sigs, edges[i0], edges[i1], out, clk_trace=clk_tr,
         title='SoC: branches in isa_branch')
    report('soc_branch', out, edges, i0, i1, f'first branch @ {t_br:g} ns; branches (cycle start: taken?) '
           + ', '.join(f'{edges[k]:g}:{"T" if outcome[k] else "N"}'
                       for k in range(i0, i1) if outcome[k] is not None))


PRESETS = {'acc': fig_acc, 'soc_acc': fig_soc_acc, 'soc_branch': fig_soc_branch}


# --------------------------------------------------------------------------- main
def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('preset', nargs='*', help='acc | soc_acc | soc_branch | all')
    ap.add_argument('--waves', default='docs/report/waves', help='directory of the preset VCDs')
    ap.add_argument('--out', default='docs/report/figures', help='output directory for presets')
    ap.add_argument('--vcd', help='ad-hoc mode: VCD file')
    ap.add_argument('--sig', action='append', default=[], help='NAME[:MSB:LSB][=LABEL]')
    ap.add_argument('--clk', help='clock for gridlines (ad-hoc; default: first --sig)')
    ap.add_argument('--from', dest='t0', type=float, help='start time (ns)')
    ap.add_argument('--to', dest='t1', type=float, help='end time (ns)')
    ap.add_argument('-o', '--output', help='ad-hoc mode: output PDF')
    ap.add_argument('--title')
    a = ap.parse_args()

    try:
        import matplotlib  # noqa: F401
    except ImportError:
        sys.exit('vcd_plot.py: matplotlib not found. Run `make figures` (uses '
                 '`uv run --with matplotlib`) or install matplotlib for this python.')

    try:
        if a.vcd:
            if not (a.sig and a.output and a.t0 is not None and a.t1 is not None):
                ap.error('ad-hoc mode needs --sig, --from, --to and -o')
            vcd = Vcd(a.vcd)
            sigs = load(vcd, a.sig)
            clk = vcd.traces([vcd.resolve(a.clk or a.sig[0].split(':')[0].split('=')[0])])
            plot(sigs, a.t0, a.t1, a.output, a.title, next(iter(clk.values())))
            print(f'{a.output}: window [{a.t0:g}, {a.t1:g}] ns')
            return
        names = a.preset or ['all']
        if 'all' in names:
            names = list(PRESETS)
        for n in names:
            if n not in PRESETS:
                ap.error(f'unknown preset {n!r}; choose from {", ".join(PRESETS)} or all')
            PRESETS[n](a.waves, a.out)
    except (KeyError, IndexError, ValueError) as e:
        sys.exit(f'vcd_plot.py: {e.args[0] if e.args else e}')


if __name__ == '__main__':
    main()
