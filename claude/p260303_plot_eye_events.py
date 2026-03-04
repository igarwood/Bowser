# p260303_plot_eye_events.py
# Plot eye H/V for the 3-minute window with the most successful delayed_saccade
# trials in 260220. Task events are annotated with labeled vertical lines.

import os
import numpy as np
import scipy.io
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

DATA_ROOT = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/260220'
OUT_PATH  = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/plot_eye_events_260220.png'

WINDOW_MS = 3 * 60 * 1000  # 3 minutes in ms

# Events to annotate: (field, label, color, linestyle)
EVENT_DEFS = [
    ('StartOn',    'Start',   (0.00, 0.00, 0.00), '-'),
    ('StartAq',    'StAq',    (0.50, 0.00, 0.50), '--'),
    ('disTargsOn', 'TargsOn', (0.27, 0.51, 0.71), '--'),
    ('Go',         'Go',      (0.00, 0.60, 0.00), '-'),
    ('SaccStart',  'SacSt',   (1.00, 0.55, 0.00), '-'),
    ('SaccStop',   'SacSp',   (1.00, 0.55, 0.00), '--'),
    ('TargAq',     'TrgAq',   (0.80, 0.00, 0.00), '-'),
    ('End',        'End',     (0.50, 0.50, 0.50), ':'),
]

# ── 1. Find the best (rec, window) ───────────────────────────────────────────
best_count     = -1
best_rec       = None
best_win_start = 0
best_win_end   = 0
best_ev        = None

for rec_idx in [1, 2, 3]:
    rec     = f'{rec_idx:03d}'
    ev_path = os.path.join(DATA_ROOT, rec, f'rec{rec}.Events.mat')
    if not os.path.exists(ev_path):
        continue
    ev = scipy.io.loadmat(ev_path, simplify_cells=True)['Events']

    success = np.array(ev['Success'], dtype=float).ravel()
    saccade = np.array(ev['Saccade'], dtype=float).ravel()
    start   = np.array(ev['StartOn'], dtype=float).ravel()
    tasks   = np.array(ev['PyTaskType']).ravel()

    is_delayed_sacc = np.array([t == 'delayed_saccade' for t in tasks])
    is_succ_sacc    = (success == 1) & (saccade == 1) & is_delayed_sacc
    succ_starts_raw = start[is_succ_sacc]
    succ_starts     = np.sort(succ_starts_raw[np.isfinite(succ_starts_raw)])

    for t0 in succ_starts:
        t1    = t0 + WINDOW_MS
        count = int(np.sum((succ_starts >= t0) & (succ_starts < t1)))
        if count > best_count:
            best_count     = count
            best_rec       = rec
            best_win_start = t0
            best_win_end   = t1
            best_ev        = ev

assert best_count > 0, 'No trials matched the filter (delayed_saccade). Check Events.mat.'

print(f'Best window: rec{best_rec}, {best_win_start/1000:.1f}s – {best_win_end/1000:.1f}s '
      f'({best_count} successful saccade trials)')

# ── 2. Load lp.seye.dat ───────────────────────────────────────────────────────
eye_path  = os.path.join(DATA_ROOT, best_rec, f'rec{best_rec}.lp.seye.dat')
raw       = np.fromfile(eye_path, dtype=np.float32)
n_samples = len(raw) // 2
raw       = raw[:n_samples * 2].reshape(2, n_samples, order='F')
eye_h     = raw[0]
eye_v     = raw[1]
print(f'lp.seye.dat: {n_samples} samples ({n_samples/1000:.1f} s)')

i0 = max(0,         int(round(best_win_start)))
i1 = min(n_samples, int(round(best_win_end)) + 1)

t_ms      = np.arange(i0, i1)
t_s       = (t_ms - t_ms[0]) / 1000.0
eye_h_win = eye_h[i0:i1]
eye_v_win = eye_v[i0:i1]

# ── 3. Collect events inside the window ──────────────────────────────────────
event_times_s = []
for field, label, color, ls in EVENT_DEFS:
    vals   = np.array(best_ev[field], dtype=float).ravel()
    in_win = vals[(vals >= best_win_start) & (vals < best_win_end)]
    event_times_s.append((in_win - best_win_start) / 1000.0)

all_start_on   = np.array(best_ev['StartOn'], dtype=float).ravel()
all_task_types = np.array(best_ev['PyTaskType']).ravel()
in_win_mask    = (all_start_on >= best_win_start) & (all_start_on < best_win_end)
win_start_ons  = all_start_on[in_win_mask]
win_task_types = all_task_types[in_win_mask]

n_trials_in_win = int(np.sum(in_win_mask))
print(f'Trials in window: {n_trials_in_win}')

# ── 4. Plot ───────────────────────────────────────────────────────────────────
fig, axes = plt.subplots(2, 1, figsize=(14, 5), sharex=True)
fig.subplots_adjust(top=0.82, hspace=0.08)

subplot_data = [
    (eye_h_win, 'Eye H (deg)', (0.12, 0.47, 0.71)),
    (eye_v_win, 'Eye V (deg)', (1.00, 0.50, 0.05)),
]

label_y_fracs = [0.97, 0.82, 0.67]

for ax_idx, (ax, (sig, ylabel_str, sig_color)) in enumerate(zip(axes, subplot_data)):
    ax.plot(t_s, sig, color=sig_color, linewidth=0.6)
    ax.set_ylabel(ylabel_str, fontsize=9)
    ax.spines['top'].set_visible(False)
    ax.spines['right'].set_visible(False)

    yl = ax.get_ylim()

    for e_idx, ((field, label, color, ls), times) in enumerate(zip(EVENT_DEFS, event_times_s)):
        alpha_color = (*color, 0.6)
        for ti, t in enumerate(times):
            ax.plot([t, t], list(yl), color=alpha_color, linestyle=ls, linewidth=0.5)

            if ax_idx == 0:
                y_frac  = label_y_fracs[e_idx % len(label_y_fracs)]
                if field == 'StartOn':
                    t_ms_val = t * 1000 + best_win_start
                    idx      = int(np.argmin(np.abs(win_start_ons - t_ms_val)))
                    tt       = win_task_types[idx]
                    lbl_txt  = f'Start\n{tt}'
                else:
                    lbl_txt = label
                ax.text(t, yl[0] + y_frac * (yl[1] - yl[0]), lbl_txt,
                        fontsize=7, color=color, rotation=90,
                        va='top', ha='right', clip_on=True)

    ax.set_ylim(yl)

axes[-1].set_xlabel('Time within window (s)', fontsize=9)

# Legend on top axes
legend_handles = [
    plt.Line2D([0], [0], color=color, linestyle=ls, linewidth=1.2,
               label=f'{label} ({field})')
    for field, label, color, ls in EVENT_DEFS
]
axes[0].legend(handles=legend_handles, orientation='horizontal' if False else None,
               ncol=len(EVENT_DEFS), fontsize=7, loc='upper center',
               bbox_to_anchor=(0.5, 1.45), frameon=False)

fig.suptitle(
    f'Eye data — 260220 rec{best_rec} | {best_win_start/1000:.1f}s – {best_win_end/1000:.1f}s '
    f'({best_count} successful saccade trials)',
    fontsize=10, y=0.98
)

fig.savefig(OUT_PATH, dpi=150, bbox_inches='tight')
print(f'Saved: {OUT_PATH}')
