"""
Effector analysis for Bowser AlexRig — Day 260216
All 5 recs analyzed together.

Figures saved to this directory:
  effectors_260216_eye.png
  effectors_260216_hand.png
  effectors_260216_combined.png
"""

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.gridspec as gridspec
import numpy as np
import scipy.io
import os

# ── paths ────────────────────────────────────────────────────────────────────
DAY = '260216'
DATA_ROOT = f'/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/{DAY}'
OUT_DIR   = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/effectors'
RECS      = ['001', '002', '003', '004', '005']
FS        = 1000  # Hz

# ── helpers ──────────────────────────────────────────────────────────────────

def load_events(day, rec):
    path = f'{DATA_ROOT}/{rec}/rec{rec}.Events.mat'
    mat  = scipy.io.loadmat(path)
    return mat['Events'][0, 0]

def load_eye(day, rec):
    path = f'{DATA_ROOT}/{rec}/rec{rec}.lp.seye.dat'
    return np.fromfile(path, dtype='float32').reshape(-1, 2)

def load_hand(day, rec):
    path = f'{DATA_ROOT}/{rec}/rec{rec}.scaledhnd.dat'
    return np.fromfile(path, dtype='float32').reshape(-1, 2)

def ev_vec(E, field):
    """Return 1-D float64 array for an Events field."""
    return np.array(E[field]).squeeze().astype(float)

def task_type_str(E, n_trials):
    """Return list of task-type strings (one per trial)."""
    raw = np.array(E['PyTaskType']).squeeze()
    out = []
    for v in raw:
        if hasattr(v, '__len__'):
            out.append(str(v[0]))
        else:
            out.append(str(v))
    return out

def is_touch(hnd, threshold=0):
    """Return boolean mask: True where finger is touching (X > threshold)."""
    return hnd[:, 0] > threshold

def savitzky_golay(y, window, poly=3):
    """Simple SG derivative (order 1) for velocity."""
    from scipy.signal import savgol_filter
    return savgol_filter(y, window_length=window, polyorder=poly, deriv=1,
                         delta=1.0 / FS)

def get_eye_window(eye, t_event_ms, t_pre=200, t_post=500):
    """
    Clip eye data around a single event time.
    Returns (time_axis_ms, eye_h, eye_v) or None if out of bounds.
    t_event_ms : event time in ms
    """
    i_center = int(round(t_event_ms))  # 1 ms = 1 sample at 1000 Hz
    i_start  = i_center - t_pre
    i_end    = i_center + t_post
    if i_start < 0 or i_end >= len(eye):
        return None
    t_ax  = np.arange(-t_pre, t_post) / 1000 * 1000  # ms from event
    return t_ax, eye[i_start:i_end, 0], eye[i_start:i_end, 1]

# ── effector requirement sets ─────────────────────────────────────────────────
REQUIRES_SACCADE = {'delayed_saccade', 'delayed_saccade_touch',
                    'delayed_reach_and_saccade', 'simple_saccade_touch_task'}
REQUIRES_REACH   = {'delayed_saccade_touch', 'delayed_reach_and_saccade',
                    'simple_touch_task', 'simple_saccade_touch_task'}

def valid_reach_rt(rt, ttypes):
    """Return mask: reach-required task AND ReachStart is plausible (not timeout artifact).
    Flags any value that accounts for >50% of the non-NaN RT pool as a timeout artifact."""
    task_mask = np.array([t in REQUIRES_REACH for t in ttypes])
    has_rt    = ~np.isnan(rt)
    candidate = task_mask & has_rt
    if candidate.sum() == 0:
        return candidate
    vals = rt[candidate]
    unique, counts = np.unique(vals.round(0), return_counts=True)
    dominant_frac  = counts.max() / len(vals)
    if dominant_frac > 0.5:
        dominant_val = unique[counts.argmax()]
        print(f'  WARNING: {dominant_frac*100:.0f}% of reach RTs = {dominant_val:.0f} ms '
              f'(likely timeout artifact) — excluded from RT plots')
        artifact = np.isclose(rt, dominant_val, atol=0.5)
        return candidate & ~artifact
    return candidate

# ── load all recs ────────────────────────────────────────────────────────────

all_data = {}
for rec in RECS:
    E   = load_events(DAY, rec)
    eye = load_eye(DAY, rec)
    hnd = load_hand(DAY, rec)

    trial       = ev_vec(E, 'Trial')
    success     = ev_vec(E, 'Success').astype(bool)
    go          = ev_vec(E, 'Go')          # ms
    start_trial = ev_vec(E, 'StartTrial')  # ms
    end         = ev_vec(E, 'End')         # ms
    sacc_start  = ev_vec(E, 'SaccStart')   # ms
    sacc_stop   = ev_vec(E, 'SaccStop')    # ms
    reach_start = ev_vec(E, 'ReachStart')  # ms
    reach_stop  = ev_vec(E, 'ReachStop')   # ms
    etl         = np.array(E['EyeTargetLocation'])   # (N, 2)
    htl         = np.array(E['HandTargetLocation'])  # (N, 2)
    ttypes      = task_type_str(E, len(trial))
    ttypes      = np.array(ttypes)

    # ── per-trial effector masks ──────────────────────────────────────────────
    sacc_mask  = np.array([t in REQUIRES_SACCADE for t in ttypes]) & ~np.isnan(sacc_start)
    rrt        = reach_start - go
    reach_mask = valid_reach_rt(rrt, ttypes)  # reach-required + artifact-free

    all_data[rec] = dict(
        E=E, eye=eye, hnd=hnd, trial=trial, success=success,
        go=go, start_trial=start_trial, end=end,
        sacc_start=sacc_start, sacc_stop=sacc_stop,
        reach_start=reach_start, reach_stop=reach_stop,
        etl=etl, htl=htl, ttypes=ttypes,
        sacc_mask=sacc_mask, reach_mask=reach_mask,
    )

# ── task-type color map ───────────────────────────────────────────────────────
TASK_COLORS = {
    'delayed_saccade':              '#1f77b4',
    'delayed_saccade_touch':        '#ff7f0e',
    'delayed_reach_and_saccade':    '#2ca02c',
    'simple_saccade_touch_task':    '#d62728',
    'simple_touch_task':            '#8c564b',
    'other':                        '#9467bd',
}

def task_color(ttype):
    return TASK_COLORS.get(ttype, TASK_COLORS['other'])

# ─────────────────────────────────────────────────────────────────────────────
#  FIGURE 1 — EYE OVERVIEW
# ─────────────────────────────────────────────────────────────────────────────

fig1, axes = plt.subplots(4, len(RECS), figsize=(5 * len(RECS), 16))
fig1.suptitle(f'Eye Analysis — Bowser {DAY}', fontsize=14, fontweight='bold')

for ci, rec in enumerate(RECS):
    d   = all_data[rec]
    eye = d['eye']
    go  = d['go']
    ss  = d['sacc_start']
    sp  = d['sacc_stop']
    etl = d['etl']

    t_eye = np.arange(len(eye)) / FS  # seconds

    # ── Panel 0: Full-session eye trace (downsample 10x for speed) ──────────
    ax = axes[0, ci]
    ds = 10
    ax.plot(t_eye[::ds], eye[::ds, 0], color='steelblue', lw=0.4, alpha=0.8,
            label='H')
    ax.plot(t_eye[::ds], eye[::ds, 1], color='salmon', lw=0.4, alpha=0.8,
            label='V')
    ax.set_title(f'rec{rec}', fontsize=10)
    ax.set_xlabel('Time (s)' if ci == 0 else '')
    ax.set_ylabel('Position (deg)' if ci == 0 else '')
    ax.set_ylim(-50, 50)
    ax.legend(fontsize=7, loc='upper right')
    n_tr = len(d['trial'])
    n_ok = d['success'].sum()
    ax.set_title(f'rec{rec}\n{n_tr} trials, {n_ok} success ({100*n_ok/max(n_tr,1):.0f}%)',
                 fontsize=8)

    # ── Panel 1: Trial-aligned eye traces — saccade-required trials only ─────
    ax = axes[1, ci]
    sacc_trials = np.where(d['sacc_mask'])[0]
    plotted = 0
    for ti in sacc_trials[:80]:  # cap at 80 for clarity
        res = get_eye_window(eye, go[ti], t_pre=200, t_post=500)
        if res is None:
            continue
        t_ax, h, v = res
        col = task_color(d['ttypes'][ti])
        ax.plot(t_ax, h, color=col, lw=0.5, alpha=0.4)
        plotted += 1
    ax.axvline(0, color='k', lw=0.8, linestyle='--')
    ax.set_xlabel('Time from Go (ms)' if ci == 0 else '')
    ax.set_ylabel('Eye H (deg)' if ci == 0 else '')
    ax.set_ylim(-30, 30)
    ax.set_title(f'{plotted} sacc-req trials aligned', fontsize=8)

    # ── Panel 2: Saccade endpoint scatter (EyeTargetLocation) ───────────────
    ax = axes[2, ci]
    etl_valid = etl[~np.isnan(etl[:, 0])]
    if len(etl_valid) > 0:
        unique_targs = np.unique(etl_valid.round(1), axis=0)
        ax.scatter(etl_valid[:, 0], etl_valid[:, 1],
                   s=20, color='steelblue', alpha=0.5, label='Eye targ')
        ax.scatter(unique_targs[:, 0], unique_targs[:, 1],
                   s=80, marker='+', color='k', lw=2, label='Target')
    # Overlay saccade endpoints from actual eye traces
    for ti in np.where(~np.isnan(ss))[0]:
        if np.isnan(sp[ti]):
            continue
        i_stop = int(round(sp[ti]))
        if 0 <= i_stop < len(eye):
            ax.scatter(eye[i_stop, 0], eye[i_stop, 1],
                       s=8, color='tomato', alpha=0.5)
    ax.set_xlabel('H (deg)' if ci == 0 else '')
    ax.set_ylabel('V (deg)' if ci == 0 else '')
    ax.set_title('Saccade endpoints', fontsize=8)
    ax.legend(fontsize=6)
    ax.set_xlim(-25, 25)
    ax.set_ylim(-25, 30)

    # ── Panel 3: Eye velocity profile around saccades ───────────────────────
    ax = axes[3, ci]
    vel_traces = []
    for ti in np.where(~np.isnan(ss))[0][:60]:
        res = get_eye_window(eye, ss[ti], t_pre=100, t_post=300)
        if res is None:
            continue
        t_ax, h, v = res
        # Velocity via central difference (deg/s)
        vel = np.sqrt(np.gradient(h, 1) ** 2 + np.gradient(v, 1) ** 2) * FS
        vel_traces.append(vel)
    if vel_traces:
        vel_arr = np.array(vel_traces)
        t_ax = np.arange(-100, 300)
        mean_vel = np.nanmean(vel_arr, axis=0)
        std_vel  = np.nanstd(vel_arr, axis=0)
        ax.fill_between(t_ax, mean_vel - std_vel, mean_vel + std_vel,
                        alpha=0.3, color='steelblue')
        ax.plot(t_ax, mean_vel, color='steelblue', lw=1.5)
        ax.axvline(0, color='k', lw=0.8, linestyle='--')
    ax.set_xlabel('Time from SaccStart (ms)' if ci == 0 else '')
    ax.set_ylabel('Velocity (deg/s)' if ci == 0 else '')
    ax.set_title(f'{len(vel_traces)} saccade traces', fontsize=8)

# ── legend for task types ────────────────────────────────────────────────────
handles = [plt.Line2D([0], [0], color=c, lw=2, label=t)
           for t, c in TASK_COLORS.items()]
fig1.legend(handles=handles, loc='lower center', ncol=3, fontsize=8,
            title='Task type', bbox_to_anchor=(0.5, -0.01))

plt.tight_layout(rect=[0, 0.05, 1, 1])
out1 = os.path.join(OUT_DIR, f'effectors_{DAY}_eye.png')
fig1.savefig(out1, dpi=120, bbox_inches='tight')
plt.close(fig1)
print(f'Saved: {out1}')

# ─────────────────────────────────────────────────────────────────────────────
#  FIGURE 2 — HAND OVERVIEW
# ─────────────────────────────────────────────────────────────────────────────

fig2, axes = plt.subplots(4, len(RECS), figsize=(5 * len(RECS), 16))
fig2.suptitle(f'Hand Analysis — Bowser {DAY}', fontsize=14, fontweight='bold')

for ci, rec in enumerate(RECS):
    d   = all_data[rec]
    hnd = d['hnd']
    rs  = d['reach_start']
    rsp = d['reach_stop']

    touch = is_touch(hnd)  # bool mask
    t_hnd = np.arange(len(hnd)) / FS  # seconds

    # ── Panel 0: Touch timeline ──────────────────────────────────────────────
    ax = axes[0, ci]
    ds = 5
    ax.fill_between(t_hnd[::ds], 0, touch[::ds].astype(float),
                    step='mid', color='darkorange', alpha=0.7)
    ax.set_ylim(-0.1, 1.3)
    ax.set_xlabel('Time (s)' if ci == 0 else '')
    ax.set_ylabel('Touch' if ci == 0 else '')
    n_touch_s = touch.sum() / FS
    ax.set_title(f'rec{rec}\nTouch: {n_touch_s:.1f} s / {len(hnd)/FS:.1f} s', fontsize=8)

    # ── Panel 1: Trial-aligned hand traces — reach-required, artifact-free ───
    ax = axes[1, ci]
    reach_trials = np.where(d['reach_mask'])[0]
    plotted = 0
    for ti in reach_trials[:80]:
        i_center = int(round(rs[ti]))
        t_pre, t_post = 100, 400
        i_s = i_center - t_pre
        i_e = i_center + t_post
        if i_s < 0 or i_e >= len(hnd):
            continue
        seg = hnd[i_s:i_e, :]
        if touch[i_s:i_e].sum() < 10:
            continue  # skip if no touch in window
        t_ax = np.arange(-t_pre, t_post)
        col = task_color(d['ttypes'][ti])
        ax.plot(t_ax, seg[:, 0], color=col, lw=0.5, alpha=0.4)
        plotted += 1
    ax.axvline(0, color='k', lw=0.8, linestyle='--')
    ax.set_xlabel('Time from ReachStart (ms)' if ci == 0 else '')
    ax.set_ylabel('Hand X (units)' if ci == 0 else '')
    ax.set_title(f'{plotted} reach traces (req+valid)', fontsize=8)

    # ── Panel 2: Touch position scatter ─────────────────────────────────────
    ax = axes[2, ci]
    touch_x = hnd[touch, 0]
    touch_y = hnd[touch, 1]
    if len(touch_x) > 0:
        # downsample for scatter
        ds_idx = np.random.choice(len(touch_x), min(2000, len(touch_x)),
                                  replace=False)
        ax.scatter(touch_x[ds_idx], touch_y[ds_idx],
                   s=4, alpha=0.3, color='darkorange')
    ax.set_xlabel('X (units)' if ci == 0 else '')
    ax.set_ylabel('Y (units)' if ci == 0 else '')
    ax.set_title('Touch positions', fontsize=8)

    # ── Panel 3: Reach speed profiles — reach-required, artifact-free ────────
    ax = axes[3, ci]
    speed_traces = []
    for ti in reach_trials[:60]:
        i_center = int(round(rs[ti]))
        t_pre, t_post = 100, 400
        i_s = i_center - t_pre
        i_e = i_center + t_post
        if i_s < 0 or i_e >= len(hnd):
            continue
        seg = hnd[i_s:i_e, :]
        if touch[i_s:i_e].sum() < 20:
            continue
        vx = np.gradient(seg[:, 0], 1) * FS
        vy = np.gradient(seg[:, 1], 1) * FS
        speed = np.sqrt(vx ** 2 + vy ** 2)
        speed_traces.append(speed)
    if speed_traces:
        sp_arr = np.array(speed_traces)
        t_ax   = np.arange(-100, 400)
        mean_sp = np.nanmean(sp_arr, axis=0)
        std_sp  = np.nanstd(sp_arr, axis=0)
        ax.fill_between(t_ax, mean_sp - std_sp, mean_sp + std_sp,
                        alpha=0.3, color='darkorange')
        ax.plot(t_ax, mean_sp, color='darkorange', lw=1.5)
        ax.axvline(0, color='k', lw=0.8, linestyle='--')
    ax.set_xlabel('Time from ReachStart (ms)' if ci == 0 else '')
    ax.set_ylabel('Speed (units/s)' if ci == 0 else '')
    ax.set_title(f'{len(speed_traces)} speed traces', fontsize=8)

fig2.legend(handles=handles, loc='lower center', ncol=3, fontsize=8,
            title='Task type', bbox_to_anchor=(0.5, -0.01))
plt.tight_layout(rect=[0, 0.05, 1, 1])
out2 = os.path.join(OUT_DIR, f'effectors_{DAY}_hand.png')
fig2.savefig(out2, dpi=120, bbox_inches='tight')
plt.close(fig2)
print(f'Saved: {out2}')

# ─────────────────────────────────────────────────────────────────────────────
#  FIGURE 3 — COMBINED SUMMARY
# ─────────────────────────────────────────────────────────────────────────────

fig3 = plt.figure(figsize=(18, 12))
fig3.suptitle(f'Combined Effector Summary — Bowser {DAY}', fontsize=14, fontweight='bold')
gs = gridspec.GridSpec(3, 3, figure=fig3, hspace=0.45, wspace=0.35)

# ── 3a: Per-rec trial counts and success rates ───────────────────────────────
ax_bar = fig3.add_subplot(gs[0, 0])
rec_labels = RECS
n_trials   = [len(all_data[r]['trial']) for r in RECS]
n_success  = [int(all_data[r]['success'].sum()) for r in RECS]
x = np.arange(len(RECS))
ax_bar.bar(x, n_trials, color='lightgray', label='Total')
ax_bar.bar(x, n_success, color='seagreen', alpha=0.8, label='Success')
ax_bar.set_xticks(x)
ax_bar.set_xticklabels([f'rec{r}' for r in RECS], fontsize=8)
ax_bar.set_ylabel('Trial count')
ax_bar.set_title('Trials per rec')
ax_bar.legend(fontsize=8)

# ── 3b: Success rate by task type (all recs pooled) ─────────────────────────
ax_tt = fig3.add_subplot(gs[0, 1])
type_success = {}
type_total   = {}
for rec in RECS:
    d = all_data[rec]
    for ti, tt in enumerate(d['ttypes']):
        type_total[tt]   = type_total.get(tt, 0) + 1
        type_success[tt] = type_success.get(tt, 0) + int(d['success'][ti])
tt_names = sorted(type_total.keys())
tt_rates = [100 * type_success[t] / max(type_total[t], 1) for t in tt_names]
tt_colors = [task_color(t) for t in tt_names]
ax_tt.barh(range(len(tt_names)), tt_rates, color=tt_colors, alpha=0.8)
ax_tt.set_yticks(range(len(tt_names)))
ax_tt.set_yticklabels([t.replace('_', '\n') for t in tt_names], fontsize=7)
ax_tt.set_xlabel('Success rate (%)')
ax_tt.set_title('Success by task type')
ax_tt.set_xlim(0, 100)
for i, (r, n) in enumerate(zip(tt_rates, [type_total[t] for t in tt_names])):
    ax_tt.text(r + 1, i, f'{r:.0f}% (n={n})', va='center', fontsize=7)

# ── 3c: Saccade RT — saccade-required trials only ───────────────────────────
ax_srt = fig3.add_subplot(gs[0, 2])
all_srt = []
for rec in RECS:
    d  = all_data[rec]
    rt = d['sacc_start'] - d['go']
    all_srt.extend(rt[d['sacc_mask'] & (rt > -500) & (rt < 2000)])
if all_srt:
    ax_srt.hist(all_srt, bins=60, range=(-200, 1200),
                color='steelblue', alpha=0.7, edgecolor='none')
    ax_srt.axvline(np.median(all_srt), color='k', lw=1.5, linestyle='--',
                   label=f'Median: {np.median(all_srt):.0f} ms')
    ax_srt.legend(fontsize=8)
ax_srt.set_xlabel('Saccade RT (ms, from Go)')
ax_srt.set_ylabel('Count')
ax_srt.set_title(f'Saccade latency (sacc-req, n={len(all_srt)})')

# ── 3d: Reach RT — reach-required trials, artifact-free ──────────────────────
ax_rrt = fig3.add_subplot(gs[1, 0])
all_rrt = []
for rec in RECS:
    d  = all_data[rec]
    rt = d['reach_start'] - d['go']
    all_rrt.extend(rt[d['reach_mask'] & (rt > -1000) & (rt < 3000)])
if all_rrt:
    ax_rrt.hist(all_rrt, bins=60, range=(-500, 1500),
                color='darkorange', alpha=0.7, edgecolor='none')
    ax_rrt.axvline(np.median(all_rrt), color='k', lw=1.5, linestyle='--',
                   label=f'Median: {np.median(all_rrt):.0f} ms')
    ax_rrt.legend(fontsize=8)
ax_rrt.set_xlabel('Reach RT (ms, from Go)')
ax_rrt.set_ylabel('Count')
ax_rrt.set_title(f'Reach latency (reach-req+valid, n={len(all_rrt)})')

# ── 3e: Saccade vs Reach latency — trials requiring both effectors ───────────
ax_scat = fig3.add_subplot(gs[1, 1])
for rec in RECS:
    d    = all_data[rec]
    srt  = d['sacc_start'] - d['go']
    rrt  = d['reach_start'] - d['go']
    both = d['sacc_mask'] & d['reach_mask']
    if both.sum() > 0:
        tt_col = [task_color(t) for t in d['ttypes'][both]]
        ax_scat.scatter(srt[both], rrt[both], s=15, alpha=0.5, c=tt_col)
ax_scat.axline((0, 0), slope=1, color='k', lw=0.8, linestyle='--')
ax_scat.set_xlabel('Saccade RT (ms)')
ax_scat.set_ylabel('Reach RT (ms)')
ax_scat.set_title('Sacc vs Reach RT (both required)')
ax_scat.set_xlim(-300, 800)
ax_scat.set_ylim(-300, 800)

# ── 3f: Eye target scatter (all recs combined) ───────────────────────────────
ax_etl = fig3.add_subplot(gs[1, 2])
for rec in RECS:
    d   = all_data[rec]
    etl = d['etl']
    succ = d['success']
    valid = ~np.isnan(etl[:, 0])
    ax_etl.scatter(etl[valid & succ, 0], etl[valid & succ, 1],
                   s=15, alpha=0.4, color='seagreen', label='Success' if rec == RECS[0] else '')
    ax_etl.scatter(etl[valid & ~succ, 0], etl[valid & ~succ, 1],
                   s=15, alpha=0.4, color='tomato', label='Failure' if rec == RECS[0] else '')
ax_etl.set_xlabel('H (deg)')
ax_etl.set_ylabel('V (deg)')
ax_etl.set_title('Eye target locations')
ax_etl.legend(fontsize=8)
ax_etl.set_xlim(-20, 20)
ax_etl.set_ylim(-20, 30)

# ── 3g: Per-rec success rate by task type ────────────────────────────────────
ax_per = fig3.add_subplot(gs[2, :])
tt_all = list(sorted(set(t for rec in RECS for t in all_data[rec]['ttypes'])))
x_base  = np.arange(len(RECS))
bar_w   = 0.8 / max(len(tt_all), 1)
for ti, tt in enumerate(tt_all):
    rates = []
    for rec in RECS:
        d   = all_data[rec]
        mask = d['ttypes'] == tt
        n    = mask.sum()
        ok   = d['success'][mask].sum() if n > 0 else 0
        rates.append(100 * ok / max(n, 1) if n > 0 else np.nan)
    offsets = (ti - (len(tt_all) - 1) / 2) * bar_w
    ax_per.bar(x_base + offsets, rates, width=bar_w * 0.9,
               color=task_color(tt), alpha=0.8, label=tt)
ax_per.set_xticks(x_base)
ax_per.set_xticklabels([f'rec{r}' for r in RECS])
ax_per.set_ylabel('Success rate (%)')
ax_per.set_ylim(0, 115)
ax_per.set_title('Success rate per rec × task type')
ax_per.legend(fontsize=7, ncol=2, loc='upper right')

plt.tight_layout()
out3 = os.path.join(OUT_DIR, f'effectors_{DAY}_combined.png')
fig3.savefig(out3, dpi=120, bbox_inches='tight')
plt.close(fig3)
print(f'Saved: {out3}')

# ── Print summary table ───────────────────────────────────────────────────────
print()
print('=' * 65)
print(f'  EFFECTOR SUMMARY — Bowser {DAY}')
print('=' * 65)
print(f'  {"Rec":>5}  {"N":>5}  {"Succ":>5}  {"Succ%":>6}  '
      f'{"SaccN":>6}  {"ReachN":>7}  {"SaccRT":>8}  {"ReachRT":>9}')
print(f'  {"":>5}  {"":>5}  {"":>5}  {"":>6}  '
      f'{"(req)":>6}  {"(req+v)":>7}  {"median":>8}  {"median":>9}')
print('-' * 65)
for rec in RECS:
    d     = all_data[rec]
    n     = len(d['trial'])
    ok    = int(d['success'].sum())
    srt   = d['sacc_start'] - d['go']
    rrt   = d['reach_start'] - d['go']
    sn    = int(d['sacc_mask'].sum())
    rn    = int(d['reach_mask'].sum())
    smed  = np.median(srt[d['sacc_mask']]) if sn > 0 else float('nan')
    rmed  = np.median(rrt[d['reach_mask']]) if rn > 0 else float('nan')
    print(f'  {rec:>5}  {n:>5}  {ok:>5}  {100*ok/max(n,1):>5.0f}%  '
          f'{sn:>6}  {rn:>7}  {smed:>8.0f}  {rmed:>9.0f}')
print('=' * 65)

total_n  = sum(len(all_data[r]['trial']) for r in RECS)
total_ok = sum(int(all_data[r]['success'].sum()) for r in RECS)
print(f'  {"TOTAL":>5}  {total_n:>5}  {total_ok:>5}  '
      f'{100*total_ok/max(total_n,1):>5.0f}%')
print()

# Task type breakdown
print('Task type breakdown (all recs):')
for tt in sorted(type_total):
    n  = type_total[tt]
    ok = type_success[tt]
    print(f'  {tt:<40s}  n={n:>4}  success={100*ok/max(n,1):>5.1f}%')
print()
print('All figures saved to:', OUT_DIR)
