"""
Debug hand/event alignment for 260220 rec003.

Strategy:
  1. Detect hand reach onsets from hnd.dat (zero -> nonzero transitions).
  2. Match each detected onset to the nearest Events.ReachStart.
  3. Compute the distribution of offsets.
  4. Also check what w_drift_ros implies about the clock relationship.
  5. Produce a zoomed single-trial plot so the misalignment is visually clear.
"""
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import numpy as np
import scipy.io
import pathlib

REC_DIR  = pathlib.Path('/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/260220/003')
OUT_ZOOM = pathlib.Path('/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/debug_hand_alignment_zoom.png')
OUT_HIST = pathlib.Path('/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/debug_hand_alignment_hist.png')

# ── Load data ────────────────────────────────────────────────────────────────
ev = scipy.io.loadmat(str(REC_DIR / 'rec003.Events.mat'), simplify_cells=True)['Events']
w  = scipy.io.loadmat(str(REC_DIR / 'rec003.w_alignment.mat'), simplify_cells=True)

raw  = np.fromfile(str(REC_DIR / 'rec003.hnd.dat'), dtype=np.float32)
hnd  = raw.reshape(-1, 2).T   # (2, N): X, Y; index i = ms i from session_start
n_samples = hnd.shape[1]

reach_start_ev = np.array(ev['ReachStart'], dtype=float)   # ms, Events reference
start_on_ev    = np.array(ev['StartOn'],    dtype=float)
success_ev     = np.array(ev['Success'],    dtype=float)
reach_ev       = np.array(ev['Reach'],      dtype=float)
go_ev          = np.array(ev['Go'],         dtype=float)
reach_stop_ev  = np.array(ev['ReachStop'],  dtype=float)
targ_aq_ev     = np.array(ev['TargAq'],     dtype=float)

w_drift = w['w_drift_ros']   # shape (2,): [offset_ms, slope]
print(f'w_drift_ros: offset={w_drift[0]:.2f} ms, slope={w_drift[1]:.8f}')
print(f'hnd.dat: {n_samples} samples ({n_samples/1000:.1f} s)')
print(f'ReachStart events: {np.sum(np.isfinite(reach_start_ev))} finite out of {len(reach_start_ev)}')

# ── Detect hand onsets from hnd.dat ──────────────────────────────────────────
# Reach onset = hand magnitude goes from 0 to >0
mag = np.sqrt(hnd[0]**2 + hnd[1]**2).astype(float)
is_touch = mag > 0
transitions = np.where(np.diff(is_touch.astype(int)) == 1)[0] + 1  # rising edges
print(f'\nDetected {len(transitions)} hand onset transitions in hnd.dat')

# ── Match each detected onset to nearest ReachStart event ────────────────────
rs_finite = reach_start_ev[np.isfinite(reach_start_ev)]
offsets = []
for t_hnd in transitions:
    diffs = rs_finite - t_hnd
    nearest_idx = np.argmin(np.abs(diffs))
    nearest_diff = diffs[nearest_idx]
    if np.abs(nearest_diff) < 5000:   # only count close matches (within 5s)
        offsets.append(nearest_diff)

offsets = np.array(offsets)
print(f'\nMatched {len(offsets)} onsets to a ReachStart within 5s')
print(f'Offset (Events.ReachStart - hnd_onset_ms):')
print(f'  mean = {np.mean(offsets):.1f} ms')
print(f'  median = {np.median(offsets):.1f} ms')
print(f'  std  = {np.std(offsets):.1f} ms')
print(f'  range = [{np.min(offsets):.1f}, {np.max(offsets):.1f}] ms')

# ── Plot 1: Zoomed single trial ───────────────────────────────────────────────
# Pick a clear successful reach trial in the middle of the recording
succ_reach_mask = (success_ev == 1) & (reach_ev == 1) & np.isfinite(reach_start_ev)
succ_idx = np.where(succ_reach_mask)[0]
trial_i  = succ_idx[len(succ_idx) // 2]   # middle trial

t_go    = go_ev[trial_i]
t_rs    = reach_start_ev[trial_i]
t_rsp   = reach_stop_ev[trial_i]
t_taq   = targ_aq_ev[trial_i]
t_start = start_on_ev[trial_i]

# Window: 2s before Go to 3s after TargAq
t_zoom_start = t_start - 500
t_zoom_end   = t_taq + 2000 if np.isfinite(t_taq) else t_rs + 5000
i0 = max(0, int(t_zoom_start))
i1 = min(n_samples, int(t_zoom_end))
t_ax = np.arange(i0, i1)   # ms from session_start
t_ax_s = (t_ax - i0) / 1000.0

fig, (ax1, ax2) = plt.subplots(2, 1, figsize=(12, 5), sharex=True)
fig.subplots_adjust(hspace=0.1, top=0.85)

ax1.plot(t_ax_s, hnd[0, i0:i1], lw=1, color='C0', label='Hand X (raw)')
ax2.plot(t_ax_s, hnd[1, i0:i1], lw=1, color='C1', label='Hand Y (raw)')

event_list = [
    ('StartOn',    t_start, 'black',      '-',  'Start'),
    ('Go',         t_go,    'green',      '-',  'Go'),
    ('ReachStart', t_rs,    'darkorange', '-',  'RchSt'),
    ('ReachStop',  t_rsp,   'darkorange', '--', 'RchSp'),
    ('TargAq',     t_taq,   'red',        '-',  'TrgAq'),
]
for _, t_ev, color, ls, lbl in event_list:
    if np.isfinite(t_ev):
        t_s = (t_ev - t_zoom_start) / 1000.0
        for ax in (ax1, ax2):
            ax.axvline(t_s, color=color, ls=ls, lw=1.5, alpha=0.8)
        ax1.text(t_s, ax1.get_ylim()[1]*0.95, lbl, color=color,
                 fontsize=8, ha='center', va='top')

ax1.set_ylabel('Hand X (raw sensor)')
ax2.set_ylabel('Hand Y (raw sensor)')
ax2.set_xlabel('Time from zoom start (s)')

# Also mark detected hand onsets in this window
for t_hnd in transitions:
    if i0 <= t_hnd < i1:
        t_s = (t_hnd - i0) / 1000.0
        for ax in (ax1, ax2):
            ax.axvline(t_s, color='purple', ls=':', lw=1.0, alpha=0.6)
        ax1.text(t_s, ax1.get_ylim()[1]*0.75, 'hnd↑', color='purple',
                 fontsize=7, ha='center', va='top')

from matplotlib.lines import Line2D
legend_extra = [Line2D([0],[0], color='purple', ls=':', lw=1, label='Detected hnd onset')]
ax1.legend(handles=legend_extra, fontsize=7, loc='upper left')

fig.suptitle(f'Zoomed trial {trial_i} | '
             f'StartOn={t_start:.0f}ms  Go={t_go:.0f}ms  '
             f'ReachStart(ev)={t_rs:.0f}ms\n'
             f'Offset (ev - hnd): median={np.median(offsets):.0f}ms  '
             f'mean={np.mean(offsets):.0f}ms', fontsize=9)
fig.savefig(str(OUT_ZOOM), dpi=150, bbox_inches='tight')
print(f'\nSaved: {OUT_ZOOM}')

# ── Plot 2: Offset histogram ──────────────────────────────────────────────────
fig2, ax = plt.subplots(figsize=(7, 4))
ax.hist(offsets, bins=50, color='steelblue', edgecolor='white')
ax.axvline(np.median(offsets), color='red',    lw=1.5, ls='--', label=f'median={np.median(offsets):.0f} ms')
ax.axvline(np.mean(offsets),   color='orange', lw=1.5, ls='--', label=f'mean={np.mean(offsets):.0f} ms')
ax.axvline(0, color='black', lw=1, ls='-', label='zero')
ax.set_xlabel('Events.ReachStart − hnd_onset (ms)')
ax.set_ylabel('Count')
ax.set_title('Hand onset alignment: Events vs hnd.dat\n260220 rec003')
ax.legend(fontsize=8)
fig2.savefig(str(OUT_HIST), dpi=150, bbox_inches='tight')
print(f'Saved: {OUT_HIST}')
