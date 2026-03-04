"""
plot_example_trials_260219.py

One example trial per task type for day 260219.
Each panel shows:
  - Targets as filled colored rectangles (from TargetValues color field)
  - Dashed circular acceptance window around each target (from TargetConfigs window_size)
  - Eye X,Y trace (degrees, from lp.seye.dat)
  - Hand X,Y trace (converted to degrees via affine calibration from known target acquisitions)

Right column: time series of eye H/V and hand X/Y with event markers.

Output: plot_example_trials_260219.png
"""

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
import numpy as np
import scipy.io
import os

# ── paths ─────────────────────────────────────────────────────────────────────
DAY       = '260219'
DATA_ROOT = f'/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/{DAY}'
OUT_PATH  = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/plot_example_trials_260219.png'
FS        = 1000   # Hz

# ── load Trials.mat ───────────────────────────────────────────────────────────
mat    = scipy.io.loadmat(f'{DATA_ROOT}/mat/Trials.mat', squeeze_me=True)
T      = mat['Trials']

# ── helpers ───────────────────────────────────────────────────────────────────

def load_eye(rec):
    return np.fromfile(f'{DATA_ROOT}/{rec}/rec{rec}.lp.seye.dat',
                       dtype=np.float32).reshape(-1, 2)

def load_hnd(rec):
    # scaledhnd.dat is in visual degrees (procHand.m output).
    # Off-screen sentinel value is -100.
    return np.fromfile(f'{DATA_ROOT}/{rec}/rec{rec}.scaledhnd.dat',
                       dtype=np.float32).reshape(-1, 2)

def polar_to_xy(radius, angle_deg):
    """Polar (eccentricity deg, angle deg) → Cartesian (x_deg, y_deg)."""
    a = np.radians(angle_deg)
    return float(radius) * np.cos(a), float(radius) * np.sin(a)

def get_trial_targets(trial):
    """
    Return list of dicts with per-target display info.
    Position from TargetValues (radius, angle → x,y in degrees).
    Color from TargetValues.
    Window size from TargetConfigs.
    """
    tv = trial['TargetValues']
    if tv.ndim == 0:
        tv = tv.reshape(1)
    tc = trial['TargetConfigs']
    if tc.ndim == 0:
        tc = tc.reshape(1)
    targets = []
    for i, t in enumerate(tv):
        x, y = polar_to_xy(t['radius'], t['angle'])
        cfg   = tc[i] if i < len(tc) else tc[0]
        win   = float(cfg['window_size'])
        color = np.array(t['color'], dtype=float) / 255.0
        targets.append(dict(
            name=str(t['name']).strip(),
            x=x, y=y,
            w=float(t['width']), h=float(t['height']),
            window_size=win,
            color=color,
        ))
    return targets

# ── no calibration needed ─────────────────────────────────────────────────────
# scaledhnd.dat is already in visual degrees (procHand.m: M transform + atand(1/400)).
# Off-screen sentinel is -100 for both channels.
OFFSCREEN = -100.0

def apply_calib(hnd_xy, calib):
    """No-op: scaledhnd is already in degrees."""
    return hnd_xy.copy()

calibrations = {rec: True for rec in np.unique(np.array(T['Rec']))}

# ── select one example trial per task type ────────────────────────────────────

TASK_TYPES = sorted(np.unique(T['PyTaskType']))
print('\nTask types:', TASK_TYPES)

def pick_trial(task_type, T):
    """
    Pick a 'good' example trial: successful, clear timing markers available,
    preferably from a rec with a valid calibration.
    """
    mask  = (np.array(T['PyTaskType']) == task_type) & (np.array(T['Success']) == 1)
    idxs  = np.where(mask)[0]
    if len(idxs) == 0:
        return None
    # Prefer recs with calibration
    for i in idxs:
        if calibrations.get(T['Rec'][i]) is not None:
            return i
    return idxs[0]

examples = {tt: pick_trial(tt, T) for tt in TASK_TYPES}
print('Example trials:', {tt: idx for tt, idx in examples.items()})

# ── cached rec data (lazy) ────────────────────────────────────────────────────
_eye_cache = {}
_hnd_cache = {}

def get_eye(rec):
    if rec not in _eye_cache:
        _eye_cache[rec] = load_eye(rec)
    return _eye_cache[rec]

def get_hnd(rec):
    if rec not in _hnd_cache:
        _hnd_cache[rec] = load_hnd(rec)
    return _hnd_cache[rec]

# ── draw one trial ────────────────────────────────────────────────────────────

def draw_targets(ax, targets, with_labels=True):
    """Draw colored target rectangles and dashed acceptance-window circles."""
    for tg in targets:
        # Filled rectangle (width × height in degrees, centered at x,y)
        rect = mpatches.FancyBboxPatch(
            (tg['x'] - tg['w'] / 2, tg['y'] - tg['h'] / 2),
            tg['w'], tg['h'],
            boxstyle='square,pad=0',
            facecolor=tg['color'], edgecolor='k', linewidth=0.8,
            zorder=3
        )
        ax.add_patch(rect)
        # Dashed acceptance window circle
        circ = mpatches.Circle(
            (tg['x'], tg['y']), tg['window_size'],
            fill=False, linestyle='--', edgecolor=tg['color'],
            linewidth=1.2, zorder=2
        )
        ax.add_patch(circ)
        if with_labels:
            ax.text(tg['x'], tg['y'] + tg['window_size'] + 0.3,
                    tg['name'], fontsize=6, ha='center', va='bottom', zorder=4)

def make_event_markers(trial, ax_time):
    """Draw vertical event markers on the time-series axes."""
    events = {}
    # Times are relative to StartOn in Trials.mat
    for field, label, color in [
        ('TargsOn',  'TargsOn',  '#888888'),
        ('Go',       'Go',       '#e74c3c'),
        ('StartAq',  'Acq',      '#27ae60'),
        ('TargAq',   'TargAq',   '#2980b9'),
        ('ReachStart','Reach↑',  '#e67e22'),
        ('SaccStart','Sacc↑',   '#9b59b6'),
    ]:
        val = float(trial[field]) if not np.isscalar(trial[field]) else float(trial[field])
        if not np.isnan(val) and val > 0:
            ax_time.axvline(val, color=color, lw=1.0, linestyle='--', alpha=0.8)
            ax_time.text(val, ax_time.get_ylim()[1] * 0.97,
                        label, rotation=90, fontsize=6, va='top',
                        color=color, ha='right', clip_on=True)

CHUNK = 4
N     = len(TASK_TYPES)
chunks = [TASK_TYPES[i:i+CHUNK] for i in range(0, N, CHUNK)]

for page, chunk_types in enumerate(chunks):
    n = len(chunk_types)
    fig, axes = plt.subplots(n, 2, figsize=(14, 4.5 * n),
                             gridspec_kw={'width_ratios': [1, 1.8]})
    if n == 1:
        axes = axes[np.newaxis, :]
    fig.suptitle(f'Example Trials — Bowser {DAY}  ({page+1}/{len(chunks)})',
                 fontsize=14, fontweight='bold')

    out_path = OUT_PATH.replace('.png', f'_{page+1}.png')

    for row, task_type in enumerate(chunk_types):
        ax_sp   = axes[row, 0]
        ax_time = axes[row, 1]

        tidx = examples[task_type]
        if tidx is None:
            ax_sp.set_visible(False)
            ax_time.set_visible(False)
            continue

        trial    = T[tidx]
        rec      = str(trial['Rec'])
        start_on = float(trial['StartOn'])
        duration = float(trial['End'])

        # integer sample bounds within rec
        i0 = max(0, int(round(start_on)))
        i1 = int(round(start_on + duration))
        eye = get_eye(rec)
        hnd = get_hnd(rec)
        i1  = min(i1, len(eye), len(hnd))

        eye_seg = eye[i0:i1]
        hnd_seg = hnd[i0:i1]
        t_ms    = np.arange(len(eye_seg))

        # mask off-screen sentinel (-100)
        hnd_deg   = hnd_seg.astype(float)
        on_screen = hnd_seg[:, 0] > OFFSCREEN + 1
        hnd_deg[~on_screen] = np.nan

        targets = get_trial_targets(trial)

        # ── LEFT: spatial panel ───────────────────────────────────────────
        draw_targets(ax_sp, targets)

        ax_sp.plot(eye_seg[:, 0], eye_seg[:, 1],
                   color='steelblue', lw=1.0, alpha=0.8, label='Eye', zorder=5)
        ax_sp.plot(eye_seg[0, 0], eye_seg[0, 1],
                   'o', color='steelblue', ms=4, zorder=6)

        ax_sp.plot(hnd_deg[:, 0], hnd_deg[:, 1],
                   color='darkorange', lw=1.0, alpha=0.8, label='Hand', zorder=5)
        first_on = np.where(on_screen)[0]
        if len(first_on):
            ax_sp.plot(hnd_deg[first_on[0], 0], hnd_deg[first_on[0], 1],
                       'o', color='darkorange', ms=4, zorder=6)

        all_x  = [tg['x'] for tg in targets]
        all_y  = [tg['y'] for tg in targets]
        all_w  = [tg['window_size'] for tg in targets]
        margin = 3
        xlo = min(x - w for x, w in zip(all_x, all_w)) - margin
        xhi = max(x + w for x, w in zip(all_x, all_w)) + margin
        ylo = min(y - w for y, w in zip(all_y, all_w)) - margin
        yhi = max(y + w for y, w in zip(all_y, all_w)) + margin
        cx   = (xlo + xhi) / 2
        cy   = (ylo + yhi) / 2
        half = max((xhi - xlo) / 2, (yhi - ylo) / 2)
        ax_sp.set_xlim(cx - half, cx + half)
        ax_sp.set_ylim(cy - half, cy + half)
        ax_sp.axhline(0, color='k', lw=0.3, alpha=0.3)
        ax_sp.axvline(0, color='k', lw=0.3, alpha=0.3)
        ax_sp.set_xlabel('H (deg)', fontsize=8)
        ax_sp.set_ylabel('V (deg)', fontsize=8)
        ax_sp.tick_params(labelsize=7)
        ax_sp.legend(fontsize=7, loc='upper right')
        ax_sp.set_title(
            f'{task_type}\nrec{rec}, trial {int(trial["Trial"])}, {duration:.0f} ms',
            fontsize=8, fontweight='bold'
        )

        # ── RIGHT: time series ────────────────────────────────────────────
        ax_time.plot(t_ms, eye_seg[:, 0], color='steelblue', lw=0.8, label='Eye H')
        ax_time.plot(t_ms, eye_seg[:, 1], color='cornflowerblue', lw=0.8,
                     linestyle='--', label='Eye V')
        ax_time.set_ylabel('Eye (deg)', fontsize=8, color='steelblue')
        ax_time.tick_params(axis='y', labelcolor='steelblue', labelsize=7)
        ax_time.tick_params(axis='x', labelsize=7)

        ax2 = ax_time.twinx()
        ax2.plot(t_ms, hnd_deg[:, 0], color='darkorange', lw=0.8, label='Hnd X')
        ax2.plot(t_ms, hnd_deg[:, 1], color='gold', lw=0.8, linestyle='--', label='Hnd Y')
        ax2.set_ylabel('Hand (deg)', fontsize=8, color='darkorange')
        ax2.tick_params(axis='y', labelcolor='darkorange', labelsize=7)

        ax_time.set_xlabel('Time from trial start (ms)', fontsize=8)
        ax_time.set_title(f'Time series — {task_type.replace("_", " ")}', fontsize=8)

        ylo_t, yhi_t = ax_time.get_ylim()
        for field, label, color in [
            ('TargsOn',    'TargsOn', '#888888'),
            ('Go',         'Go',      '#e74c3c'),
            ('StartAq',    'Acq',     '#27ae60'),
            ('TargAq',     'TargAq',  '#2980b9'),
            ('ReachStart', 'Reach',   '#e67e22'),
            ('SaccStart',  'Sacc',    '#9b59b6'),
        ]:
            val = float(trial[field])
            if not np.isnan(val) and 0 < val <= duration:
                ax_time.axvline(val, color=color, lw=1.0, linestyle='--',
                                alpha=0.8, zorder=10)
                ax_time.text(val + 2, yhi_t * 0.95, label,
                             rotation=90, fontsize=6, va='top',
                             color=color, ha='left', clip_on=True)

        lines1, labs1 = ax_time.get_legend_handles_labels()
        lines2, labs2 = ax2.get_legend_handles_labels()
        ax_time.legend(lines1 + lines2, labs1 + labs2, fontsize=6,
                       loc='upper left', ncol=2)

    plt.tight_layout(rect=[0, 0, 1, 0.98])
    fig.savefig(out_path, dpi=120, bbox_inches='tight')
    plt.close(fig)
    print(f'Saved: {out_path}')
