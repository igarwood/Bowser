"""
Plot hand X/Y for the 3-minute window with the most successful reach trials in 260220.
Task events are annotated with labeled vertical lines.
"""
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.lines as mlines
import numpy as np
import scipy.io
import pathlib

DATA_ROOT = pathlib.Path('/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/260220')
OUT_PATH  = pathlib.Path('/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/plot_hand_events_260220.png')

WINDOW_MS = 3 * 60 * 1000   # 3 minutes in ms

# Events to annotate: (field, label, color, linestyle)
EVENT_DEFS = [
    ('StartOn',    'Start',      'black',      '-'),
    ('disTargsOn', 'TargsOn',    'steelblue',  '--'),
    ('Go',         'Go',         'green',      '-'),
    ('ReachStart', 'RchSt',      'darkorange', '-'),
    ('ReachStop',  'RchSp',      'darkorange', '--'),
    ('TargAq',     'TrgAq',      'red',        '-'),
    ('End',        'End',        'gray',       ':'),
]

# ── 1. Find the best (rec, window) ──────────────────────────────────────────
best = {'count': -1, 'rec': None, 'win_start': 0, 'win_end': 0, 'ev': None}

for rec in ['001', '002', '003']:
    ev_path = DATA_ROOT / rec / f'rec{rec}.Events.mat'
    ev = scipy.io.loadmat(str(ev_path), simplify_cells=True)['Events']
    success = np.array(ev['Success'], dtype=float)
    reach   = np.array(ev['Reach'],   dtype=float)
    start   = np.array(ev['StartOn'], dtype=float)

    task_type = np.array(ev['PyTaskType'], dtype=object)
    uv = ev['UsedValues']
    periph_win = np.array([
        min((v[f'targ{i}_window_size'] for i in range(6) if v.get(f'targ{i}_radius', 0) > 0),
            default=np.inf)
        if isinstance(v, dict) else np.inf
        for v in uv
    ])
    is_succ_reach = ((success == 1) & (reach == 1)
                     & (task_type == 'delayed_reach')
                     & (periph_win < 10))
    succ_starts   = start[is_succ_reach]
    succ_starts   = succ_starts[np.isfinite(succ_starts)]
    succ_starts_sorted = np.sort(succ_starts)

    # Sliding window: for each trial i, count trials with StartOn in [i, i+WINDOW_MS)
    for i, t0 in enumerate(succ_starts_sorted):
        t1 = t0 + WINDOW_MS
        count = int(np.sum((succ_starts_sorted >= t0) & (succ_starts_sorted < t1)))
        if count > best['count']:
            best.update({'count': count, 'rec': rec,
                         'win_start': t0, 'win_end': t1, 'ev': ev})

rec      = best['rec']
ev       = best['ev']
win_start = best['win_start']
win_end   = best['win_end']
assert best['count'] > 0, "No trials matched the filter (delayed_reach + periph_win < 10). Check Events.mat."

print(f"Best window: rec{rec}, {win_start/1000:.1f}s – {win_end/1000:.1f}s "
      f"({best['count']} successful reach trials)")

# ── 2. Load hnd.dat ──────────────────────────────────────────────────────────
hnd_path = DATA_ROOT / rec / f'rec{rec}.hnd.dat'
raw = np.fromfile(str(hnd_path), dtype=np.float32)
hnd = raw.reshape(-1, 2).T   # shape (2, N): row 0 = X, row 1 = Y
n_samples = hnd.shape[1]
print(f"hnd.dat: {n_samples} samples ({n_samples/1000:.1f} s)")

# hnd sample index i corresponds to ms i from session start.
# Events.mat StartOn is in ms from session start (same reference).
i0 = max(0,         int(win_start))
i1 = min(n_samples, int(win_end) + 1)
t_ms  = np.arange(i0, i1)          # ms axis
hnd_x = hnd[0, i0:i1]
hnd_y = hnd[1, i0:i1]
t_s   = (t_ms - i0) / 1000.0       # seconds within window (0-relative)

# ── 3. Collect events inside the window ──────────────────────────────────────
start_on    = np.array(ev['StartOn'],    dtype=float)
task_types  = np.array(ev['PyTaskType'], dtype=object)
trial_in_win = (start_on >= win_start) & (start_on < win_end)
print(f"Trials in window: {trial_in_win.sum()} total")

# Map StartOn ms -> task type for trials in the window
start_on_type = {float(t): str(tt)
                 for t, tt in zip(start_on[trial_in_win], task_types[trial_in_win])}

event_times = {}   # field -> array of ms values inside window
for field, label, color, ls in EVENT_DEFS:
    vals = np.array(ev[field], dtype=float)
    in_win = vals[(vals >= win_start) & (vals < win_end)]
    event_times[field] = in_win

# ── 2b. Load scaledhnd.dat ───────────────────────────────────────────────────
scaledhnd_path = DATA_ROOT / rec / f'rec{rec}.scaledhnd.dat'
sraw = np.fromfile(str(scaledhnd_path), dtype=np.float32)
shnd = sraw.reshape(-1, 2).T          # shape (2, N): row 0 = X deg, row 1 = Y deg
shnd_x = shnd[0, i0:i1].copy()
shnd_y = shnd[1, i0:i1].copy()
# no-touch coded as -100; mask for plotting
shnd_x[shnd_x <= -99] = np.nan
shnd_y[shnd_y <= -99] = np.nan
print(f"scaledhnd.dat: {shnd.shape[1]} samples")

# ── 4. Plot ───────────────────────────────────────────────────────────────────
fig, axes = plt.subplots(4, 1, figsize=(18, 10), sharex=True)
fig.subplots_adjust(hspace=0.08, left=0.07, right=0.98, top=0.91, bottom=0.07)

ax_x, ax_y, ax_sx, ax_sy = axes

ax_x.plot(t_s, hnd_x, lw=0.6, color='C0')
ax_x.set_ylabel('Hand X\n(raw sensor)', fontsize=9)

ax_y.plot(t_s, hnd_y, lw=0.6, color='C1')
ax_y.set_ylabel('Hand Y\n(raw sensor)', fontsize=9)

ax_sx.plot(t_s, shnd_x, lw=0.6, color='C0')
ax_sx.set_ylabel('Hand X\n(deg)', fontsize=9)

ax_sy.plot(t_s, shnd_y, lw=0.6, color='C1')
ax_sy.set_ylabel('Hand Y\n(deg)', fontsize=9)
ax_sy.set_xlabel('Time within window (s)', fontsize=9)

# Annotate events
label_y_frac = [0.97, 0.82, 0.67]   # stagger label heights to reduce overlap
for field, label, color, ls in EVENT_DEFS:
    times_s = (event_times[field] - win_start) / 1000.0
    for ax in (ax_x, ax_y, ax_sx, ax_sy):
        ylo, yhi = ax.get_ylim()
        for t in times_s:
            ax.axvline(t, color=color, lw=0.5, ls=ls, alpha=0.7)
    # Label only on top axis, staggered
    lf_idx = list(f for f, *_ in EVENT_DEFS).index(field)
    y_frac = label_y_frac[lf_idx % len(label_y_frac)]
    ylo, yhi = ax_x.get_ylim()
    for t_ms_val, t in zip(event_times[field], times_s):
        if field == 'StartOn':
            tt = start_on_type.get(float(t_ms_val), '')
            txt = f'Start\n{tt}'
        else:
            txt = label
        ax_x.text(t, ylo + y_frac * (yhi - ylo), txt,
                  fontsize=4, color=color, rotation=90,
                  va='top', ha='right', clip_on=True)

# Legend
legend_handles = [
    mlines.Line2D([], [], color=color, ls=ls, lw=1.2, label=f'{label} ({field})')
    for field, label, color, ls in EVENT_DEFS
]
fig.legend(handles=legend_handles, ncol=len(EVENT_DEFS),
           fontsize=7, loc='upper center', bbox_to_anchor=(0.5, 0.99),
           frameon=False)

fig.suptitle(
    f'Hand data — 260220 rec{rec} | '
    f'{win_start/1000:.1f}s – {win_end/1000:.1f}s '
    f'({best["count"]} successful reach trials)',
    fontsize=10, y=1.01
)

fig.savefig(str(OUT_PATH), dpi=150, bbox_inches='tight')
print(f'Saved: {OUT_PATH}')
