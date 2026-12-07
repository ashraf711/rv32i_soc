#!/usr/bin/env python3
"""Result charts for the report (PDF), drawn from the logs under reports/.

  result_plots.py [--out DIR] [--index FILE] [speedup|area|power|timing|all ...]

No number is typed into this script. Each value is read with a regex from the log
or report that docs/report/RESULTS_INDEX.md cites. Every plotted value must also
appear in RESULTS_INDEX.md. The few derived values (a sum, a difference, a ratio)
must be listed there as **derived**, with the same digits. If any check fails, the
script stops and draws nothing.

  speedup.pdf          fw_acc software vs accelerator cycles (fw_acc.vcs.log)
  area_breakdown.pdf   DC hierarchical cell area (soc_top_area.rpt)
  power_breakdown.pdf  SAIF power, total and per block (soc_top_icc_pwr*.rpt)
  timing_dc_vs_icc.pdf worst setup/hold slack, DC vs routed ICC, same clock

Needs matplotlib. `make figures` runs it through `uv run --with matplotlib` by default.
"""
import argparse
import os
import re
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
R = lambda *p: os.path.join(ROOT, 'reports', *p)

SRC = {
    'fw_acc': R('sim', 'programs', 'fw_acc.vcs.log'),
    'DCA':    R('impl', 'dc-syn', 'soc_top', 'reports', 'soc_top_area.rpt'),
    'DCS':    R('impl', 'dc-syn', 'soc_top', 'summary.txt'),
    'DCH':    R('impl', 'dc-syn', 'soc_top', 'reports', 'soc_top_timing_hold.rpt'),
    'ICS':    R('impl', 'icc-par', 'summary.txt'),
    'PW':     R('impl', 'pt-pwr', 'reports', 'soc_top_icc_pwr.rpt'),
    'PWH':    R('impl', 'pt-pwr', 'reports', 'soc_top_icc_pwr_hier.rpt'),
}

# Reference categorical palette (dataviz skill, light mode), slots used in fixed order.
SERIES = ['#257de0', '#f47230', '#00b894', '#f2a600']
TEXT, TEXT2, GRID = '#191919', '#666666', '#d9d9d9'


class Index:
    """RESULTS_INDEX.md text; every plotted value must be found in it."""

    def __init__(self, path):
        self.path = os.path.relpath(path, ROOT) if os.path.abspath(path).startswith(ROOT + os.sep) else path
        with open(path) as fh:
            self.text = fh.read()

    def need(self, s, what):
        if s not in self.text:
            raise ValueError(f'{what}: "{s}" is not in {self.path}; '
                             'add it there (with its source) before plotting it')
        return s


def grep(tag, pattern, what):
    """First match of pattern (MULTILINE) in a source file -> (groups, line number)."""
    path = SRC[tag]
    with open(path) as fh:
        text = fh.read()
    m = re.search(pattern, text, re.M)
    if not m:
        raise ValueError(f'{what}: /{pattern}/ not found in {os.path.relpath(path, ROOT)}')
    return m.groups(), text.count('\n', 0, m.start()) + 1


def report(name, rows):
    print(f'{name}:')
    for label, value, src in rows:
        print(f'  {label:<34} {value:<26} {src}')


# ----------------------------------------------------------------------------- data
def data_speedup(ix):
    path = SRC['fw_acc']
    vals = []
    with open(path) as fh:
        for n, line in enumerate(fh, 1):
            m = re.match(r'VALUE: 0x[0-9a-f]+ \((-?\d+)\)', line)
            if m:
                vals.append((int(m.group(1)), n))
    if len(vals) != 4:
        raise ValueError(f'speedup: expected 4 VALUE lines in fw_acc.vcs.log, found {len(vals)}')
    # Order from the firmware console string (sw/c/fw_acc.c:99):
    # sw(-128 case), acc(-128 case), sw(random), acc(random).
    cases = []
    for name, (sw, ln_sw), (acc, ln_acc) in (('All elements −128', vals[0], vals[1]),
                                              ('Random vector', vals[2], vals[3])):
        ix.need(f'| {sw} | {acc} |', 'speedup cycles')
        ratio = f'{sw / acc:.1f}'
        ix.need(f'{sw} / {acc} = {sw / acc:.3f} → {ratio}×', 'speedup (derived)')
        cases.append(dict(name=name, sw=sw, acc=acc, ratio=ratio, lines=(ln_sw, ln_acc)))
    report('speedup', [(f"{c['name']} sw/acc", f"{c['sw']} / {c['acc']} = {c['ratio']}x",
                        f"fw_acc.vcs.log:{c['lines'][0]}-{c['lines'][1]}") for c in cases])
    return cases


def data_area(ix):
    def row(name):
        (tot, pct), ln = grep('DCA', rf'^{re.escape(name)}\s+([\d.]+)\s+([\d.]+)\s', f'area {name}')
        ix.need(tot, f'area {name}')
        return float(tot), tot, pct, ln

    top, core, rf, acc, dec = (row(n) for n in
                               ('soc_top', 'u_core', 'u_core/u_regfile', 'u_acc', 'u_decode'))
    (comb, noncomb), ln_top = grep('DCA', r'^soc_top\s+[\d.]+\s+[\d.]+\s+([\d.]+)\s+([\d.]+)\s',
                                   'soc_top local logic')
    rest_core = f'{core[0] - rf[0]:.4f}'
    ix.need(f'{core[1]} − {rf[1]} = {rest_core}', 'u_core excluding u_regfile (derived)')
    other = f'{float(comb) + float(noncomb) + dec[0]:.4f}'
    ix.need(f'{comb} + {noncomb} + {dec[1]} = {other}', 'rest of soc_top (derived)')
    for v, what in ((rf[2], 'regfile %'), (core[2], 'core %'), (acc[2], 'acc %')):
        ix.need(f'| {v} |', what)
    segs = [('u_regfile', rf[1], rf[2], f'DCA:{rf[3]}'),
            ('rest of u_core', rest_core, None, f'derived, DCA:{core[3]}-{rf[3]}'),
            ('u_acc', acc[1], acc[2], f'DCA:{acc[3]}'),
            ('other (u_decode + top)', other, None, f'derived, DCA:{ln_top},{dec[3]}')]
    report('area_breakdown', [(s[0], s[1] + (f' ({s[2]}%)' if s[2] else ''), s[3]) for s in segs]
           + [('u_core', f'{core[1]} ({core[2]}%)', f'DCA:{core[3]}'),
              ('soc_top', top[1], f'DCA:{top[3]}')])
    return dict(segs=segs, core=core, top=top)


def data_power(ix):
    tot = {}
    for key, pat in (('internal', r'Cell Internal Power\s*=\s*([\d.]+) uW'),
                     ('switching', r'Net Switching Power\s*=\s*([\d.]+) uW'),
                     ('dynamic', r'Total Dynamic Power\s*=\s*([\d.]+) mW'),
                     ('leakage', r'Cell Leakage Power\s*=\s*([\d.]+) uW')):
        (v,), ln = grep('PW', pat, f'power {key}')
        tot[key] = (v, ln)
        ix.need(v, f'power {key}')
    blocks = []
    for name in ('u_core', 'u_acc', 'u_decode'):
        (sw, it, lk, t, pct), ln = grep(
            'PWH', rf'^\s*{name} \(\S+\)\s+([\d.e+]+)\s+([\d.e+]+)\s+([\d.e+]+)\s+([\d.e+]+)\s+([\d.]+)\s*$',
            f'hier power {name}')
        for v in (sw, it, lk, t, pct):
            ix.need(v, f'hier power {name}')
        # leakage is reported in pW; 1 uW = 1e6 pW (unit conversion only)
        blocks.append(dict(name=name, sw=float(sw), it=float(it), lk=float(lk) / 1e6,
                           lk_s=lk, total=t, pct=pct, ln=ln))
    pcts = ' − '.join(b['pct'] for b in blocks)
    m = re.search(r'100 − ' + re.escape(pcts) + r' = ([\d.]+)', ix.text)
    if not m:
        raise ValueError(f'power residual: "100 − {pcts} = ..." not in RESULTS_INDEX.md')
    rest = m.group(1)
    report('power_breakdown',
           [(k, f'{v} {"mW" if k == "dynamic" else "uW"}', f'PW:{ln}') for k, (v, ln) in tot.items()]
           + [(b['name'], f"sw {b['sw']} int {b['it']} lk {b['lk_s']} pW = {b['total']} ({b['pct']}%)",
               f"PWH:{b['ln']}") for b in blocks]
           + [('rest (top-level, clock tree)', f'{rest}%', 'derived in RESULTS_INDEX §9')])
    return dict(tot=tot, blocks=blocks, rest=rest)


def data_timing(ix):
    def kv(tag):
        with open(SRC[tag]) as fh:
            return dict(re.findall(r'(\w+)=(\S+)', fh.read()))
    dcs, ics = kv('DCS'), kv('ICS')
    (dc_hold,), ln_h = grep('DCH', r'^\s*slack \(MET\)\s+([\d.]+)\s*$', 'DC hold slack')
    clk = dcs['clk_ns']
    vals = dict(dc_setup=dcs['wns_ns'], icc_setup=ics['wns_ns'], dc_hold=dc_hold,
                icc_hold=ics['hold_wns_ns'])
    ix.need(f'| Clock period | {clk} ns', 'DC clock period')
    for k, v in vals.items():
        ix.need(v.lstrip('-'), k)          # the index writes negatives with a U+2212 minus
    report('timing_dc_vs_icc', [('clock period', f'{clk} ns', 'DCS:1'),
                                ('DC setup WNS', vals['dc_setup'], 'DCS:1'),
                                ('ICC setup WNS (routed)', vals['icc_setup'], 'ICS:1'),
                                ('DC worst hold slack', dc_hold, f'DCH:{ln_h}'),
                                ('ICC hold WNS (routed)', vals['icc_hold'], 'ICS:1')])
    return dict(clk=clk, **vals)


# ----------------------------------------------------------------------------- drawing
def mpl():
    try:
        import matplotlib
    except ImportError:
        sys.exit('result_plots.py: matplotlib is not installed. Run `make figures` '
                 '(uses uv) or: uv run --with matplotlib python3 scripts/result_plots.py')
    matplotlib.use('Agg')
    import matplotlib.pyplot as plt
    plt.rcParams.update({
        'pdf.fonttype': 42, 'font.family': 'sans-serif', 'font.size': 7.5,
        'axes.edgecolor': GRID, 'axes.labelcolor': TEXT2, 'axes.titlesize': 8,
        'axes.titleweight': 'bold', 'axes.titlecolor': TEXT, 'axes.titlelocation': 'left',
        'xtick.color': TEXT2, 'ytick.color': TEXT2, 'text.color': TEXT,
        'axes.spines.top': False, 'axes.spines.right': False, 'legend.frameon': False,
        'legend.fontsize': 7, 'hatch.linewidth': 0.6})
    return plt


def clean_x(ax):
    ax.grid(axis='x', color=GRID, lw=0.5)
    ax.set_axisbelow(True)
    ax.spines['left'].set_visible(False)
    ax.tick_params(axis='y', length=0)


def plot_speedup(plt, cases, out):
    fig, ax = plt.subplots(figsize=(3.4, 2.4))
    w = 0.36
    xs = range(len(cases))
    for i, (key, label) in enumerate((('sw', 'Software (RV32I, shift-add)'), ('acc', 'Accelerator (MMIO)'))):
        pos = [x + (i - 0.5) * (w + 0.02) for x in xs]
        vals = [c[key] for c in cases]
        ax.bar(pos, vals, w, color=SERIES[i], label=label, edgecolor='white', lw=1)
        for p, v in zip(pos, vals):
            ax.text(p, v + 8, str(v), ha='center', va='bottom', fontsize=7)
    for x, c in zip(xs, cases):
        ax.text(x, max(c['sw'] for c in cases) * 1.2, f"{c['ratio']}× faster", ha='center',
                fontsize=7.5, fontweight='bold')
    ax.set_xticks(list(xs), [c['name'] for c in cases])
    ax.set_ylabel('Cycles (one 2×2 product)')
    ax.set_ylim(0, max(c['sw'] for c in cases) * 1.32)
    ax.grid(axis='y', color=GRID, lw=0.5)
    ax.set_axisbelow(True)
    ax.tick_params(axis='x', length=0)
    ax.legend(loc='upper center', bbox_to_anchor=(0.5, -0.12), ncol=2)
    ax.set_title('fw_acc: cycles per 2×2 INT8 product (VCS)')
    fig.tight_layout()
    fig.savefig(out)
    plt.close(fig)


def plot_area(plt, d, out):
    fig, ax = plt.subplots(figsize=(3.4, 2.0))
    left = 0.0
    for i, (name, val, pct, _) in enumerate(d['segs']):
        v = float(val)
        ax.barh(0, v, 0.5, left=left, color=SERIES[i], edgecolor='white', lw=1.2,
                label=f'{name}: {float(val):,.0f} µm²' + (f' ({pct}%)' if pct else ''))
        if v / d['top'][0] > 0.12:
            ax.text(left + v / 2, 0, f'{pct}%' if pct else f'{v / 1000:.1f}k',
                    ha='center', va='center', fontsize=7, color='white', fontweight='bold')
        left += v
    core_end = float(d['segs'][0][1]) + float(d['segs'][1][1])
    y = 0.36
    ax.plot([0, 0, core_end, core_end], [y - 0.04, y, y, y - 0.04], color=TEXT2, lw=0.7)
    ax.text(core_end / 2, y + 0.03, f"u_core (rv32i_core) {d['core'][2]}%", ha='center',
            va='bottom', fontsize=7)
    ax.set_xlim(0, d['top'][0])
    ax.set_ylim(-0.4, 0.62)
    ax.set_yticks([])
    ax.set_xlabel('Cell area (µm²)')
    ax.xaxis.set_major_formatter(plt.FuncFormatter(lambda v, _: f'{v / 1000:.0f}k'))
    clean_x(ax)
    ax.set_title(f"DC cell area by block (soc_top {d['top'][0]:,.0f} µm²)")
    fig.legend(*ax.get_legend_handles_labels(), loc='lower left', bbox_to_anchor=(0.02, 0.0),
               ncol=1, handlelength=1.2)
    fig.tight_layout(rect=(0, 0.36, 1, 1))
    fig.savefig(out)
    plt.close(fig)


def plot_power(plt, d, out):
    fig, (a1, a2) = plt.subplots(2, 1, figsize=(3.4, 3.4), height_ratios=[1, 1.4])
    comp = (('Switching', SERIES[0]), ('Internal', SERIES[1]), ('Leakage', SERIES[2]))
    t = d['tot']
    sw, it, lk = float(t['switching'][0]), float(t['internal'][0]), float(t['leakage'][0])
    a1.barh(1, sw, 0.55, color=comp[0][1], edgecolor='white', lw=1)
    a1.barh(1, it, 0.55, left=sw, color=comp[1][1], edgecolor='white', lw=1)
    a1.barh(0, lk, 0.55, color=comp[2][1], edgecolor='white', lw=1)
    a1.text(sw + it + 25, 1, f"{t['dynamic'][0]} mW", va='center', fontsize=7)
    a1.text(lk + 25, 0, f"{t['leakage'][0]} µW", va='center', fontsize=7)
    a1.set_yticks([1, 0], ['Dynamic', 'Leakage'])
    a1.set_xlim(0, (sw + it) * 1.25)
    a1.set_title('(a) soc_top total (SAIF, fw_acc)')
    clean_x(a1)

    names = [b['name'] for b in d['blocks']]
    ys = list(range(len(names)))[::-1]
    for i, (key, (lab, col)) in enumerate(zip(('sw', 'it', 'lk'), comp)):
        lefts = [sum(b[k] for k in ('sw', 'it', 'lk')[:i]) for b in d['blocks']]
        a2.barh(ys, [b[key] for b in d['blocks']], 0.55, left=lefts, color=col, label=lab,
                edgecolor='white', lw=1)
    for y, b in zip(ys, d['blocks']):
        a2.text(b['sw'] + b['it'] + b['lk'] + 25, y, f"{b['total']} µW ({b['pct']}%)",
                va='center', fontsize=7)
    a2.set_yticks(ys, names)
    a2.set_xlim(a1.get_xlim())
    a2.set_xlabel('Power (µW); leakage converted from pW')
    a2.set_title('(b) per block (hierarchical report)')
    clean_x(a2)
    fig.legend(*a2.get_legend_handles_labels(), loc='lower center', bbox_to_anchor=(0.5, 0.0),
               ncol=3, handlelength=1.2)
    fig.tight_layout(rect=(0, 0.06, 1, 1))
    fig.savefig(out)
    plt.close(fig)


def plot_timing(plt, d, out):
    fig, (a1, a2) = plt.subplots(1, 2, figsize=(3.4, 1.6), width_ratios=[1.6, 1])
    tools = ('DC (synthesis)', 'ICC (routed)')
    ys = [1, 0]
    for ax, vals, title, fmt in (
            (a1, (float(d['dc_setup']), float(d['icc_setup'])), 'Setup WNS (ns)', '{:.3f}'),
            (a2, (float(d['dc_hold']), float(d['icc_hold'])), 'Hold slack (ns)', '{:.3g}')):
        ax.barh(ys, vals, 0.55, color=SERIES[:2], edgecolor='white', lw=1)
        ax.axvline(0, color=TEXT2, lw=0.8)
        lo, hi = min(0, *vals), max(0, *vals)
        span = hi - lo
        ax.set_xlim(lo - 0.08 * span if lo < 0 else 0, hi + 0.3 * span if hi > 0 else 0.3 * span)
        for y, v in zip(ys, vals):
            inside = abs(v) > 0.5 * span          # long bar: label inside its end, in white
            side = (-1 if v < 0 else 1) * (-1 if inside else 1)
            ax.text(v + side * 0.03 * span, y, fmt.format(v).replace('-', '−'),
                    ha='left' if side > 0 else 'right', va='center', fontsize=7,
                    color='white' if inside else TEXT, fontweight='bold' if inside else None)
        ax.set_title(title)
        clean_x(ax)
    a1.set_yticks(ys, tools)
    a2.set_yticks([])
    fig.tight_layout()
    fig.savefig(out)
    plt.close(fig)


CHARTS = {
    'speedup': (data_speedup, plot_speedup, 'speedup.pdf'),
    'area':    (data_area, plot_area, 'area_breakdown.pdf'),
    'power':   (data_power, plot_power, 'power_breakdown.pdf'),
    'timing':  (data_timing, plot_timing, 'timing_dc_vs_icc.pdf'),
}


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('charts', nargs='*', choices=list(CHARTS) + ['all'], help='default: all')
    ap.add_argument('--out', default=os.path.join(ROOT, 'docs', 'report', 'figures'))
    ap.add_argument('--index', default=os.path.join(ROOT, 'docs', 'report', 'RESULTS_INDEX.md'))
    args = ap.parse_args()
    names = list(CHARTS) if not args.charts or 'all' in args.charts else args.charts
    try:
        ix = Index(args.index)
        data = {n: CHARTS[n][0](ix) for n in names}      # all checks before any drawing
    except (OSError, ValueError) as e:
        sys.exit(f'result_plots.py: {e}')
    plt = mpl()
    os.makedirs(args.out, exist_ok=True)
    for n in names:
        out = os.path.join(args.out, CHARTS[n][2])
        CHARTS[n][1](plt, data[n], out)
        print(f'-> {os.path.relpath(out, ROOT)}')


if __name__ == '__main__':
    main()
