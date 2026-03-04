"""
validate_targets_260216.py

Spatial validation of target layout and effector endpoints for Bowser 260216.

Each panel shows one trial:
  - All targets from TargetValues as colored squares at their (radius, angle) position
  - Dashed acceptance-window circle (radius = window_size) around each target
  - Selected-target highlight: bright border on the target at Events.ChosenTarget index
  - Blue line/star : raw eye H×V trajectory from StartAq → End, endpoint at SaccStop
  - Red  dots/star : raw hand X×Y during trial (touch only), endpoint at ReachStop

Rows = task type, columns = up to 3 example successful trials.

Output: validate_targets_260216.png
"""

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import matplotlib.patches as mpatches
from matplotlib.lines import Line2D
import numpy as np
import scipy.io
import os

# ── Constants ─────────────────────────────────────────────────────────────────
DAY        = '260216'
DATA_ROOT  = f'/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/{DAY}'
OUT_DIR    = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/effectors'
RECS       = ['002', '003', '004', '005', '001']   # rec001 eye corrupted, put last
FS         = 1000   # Hz
N_PER_TYPE = 5      # example trials shown per task type

# ── Hand calibration (hnd.dat → degrees) ─────────────────────────────────────
# scaledhnd.dat is corrupted (double-applied calibration).  Use hnd.dat directly.
# Empirically derived from delayed_reach_and_saccade touch endpoints vs target
# positions across recs 002-005.  Non-touch (0,0) maps to x≈-118, filtered by
# the existing x > -50 sentinel check.
HND_CX = 2879.0    # screen centre in hnd.dat X pixels
HND_CY = 1630.0    # screen centre in hnd.dat Y pixels
HND_SX = -0.041    # deg / pixel  (touchscreen X is mirrored: pixel right = visual left)
HND_SY = -0.022    # deg / pixel  (Y_pix increases downward; deg_y increases upward)

TASK_TYPES_WANT = [
    'delayed_saccade',
    'delayed_saccade_touch',
    'delayed_reach_and_saccade',
    'simple_saccade_touch_task',
    'simple_touch_task',
    # 'simple_touch_and_look_task' — not run on 260216
]

# Simple tasks never have a Go event (Go = NaN by design); skip go_t filter for them
SIMPLE_TASKS = {
    'simple_touch_task',
    'simple_saccade_touch_task',
    'simple_touch_and_look_task',
}

# Tasks that require hand touch — only select trials where touch is confirmed
TOUCH_TASKS = {
    'delayed_saccade_touch',
    'delayed_reach_and_saccade',
    'simple_saccade_touch_task',
    'simple_touch_task',
}

# ── Helpers ───────────────────────────────────────────────────────────────────

def targ_xy(radius, angle_deg):
    a = np.deg2rad(float(angle_deg))
    return float(radius) * np.cos(a), float(radius) * np.sin(a)


def draw_trial_panel(ax, info):
    """Render one trial panel: targets, eye trace, hand trace."""
    ax.set_aspect('equal')
    ax.set_xlim(-18, 18)
    ax.set_ylim(-18, 18)
    ax.set_facecolor('#181818')
    ax.tick_params(labelsize=5, colors='#888888')
    for sp in ax.spines.values():
        sp.set_edgecolor('#444444')


    # Presented-target index (1-based, NaN if unknown)
    chosen_idx = info.get('chosen_idx')   # 0-based index into TargetValues (ChosenTarget - 1)

    # Draw all targets from TargetValues
    for i, tv in enumerate(info['target_values']):
        x, y   = targ_xy(tv.radius, tv.angle)
        color  = np.clip(np.array(tv.color, dtype=float) / 255.0, 0, 1)
        size   = float(getattr(tv, 'width', 3))
        window = float(tv.window_size)
        name   = str(tv.name)
        is_chosen = (chosen_idx is not None) and (i == chosen_idx)

        # Square target body
        alpha = 0.95 if is_chosen else 0.35
        ax.add_patch(mpatches.FancyBboxPatch(
            (x - size/2, y - size/2), size, size,
            boxstyle='square,pad=0',
            facecolor=color, edgecolor='white' if is_chosen else 'none',
            linewidth=1.2 if is_chosen else 0,
            alpha=alpha, zorder=3))

        # Acceptance window circle (dashed)
        win_alpha = 0.7 if is_chosen else 0.25
        ax.add_patch(mpatches.Circle(
            (x, y), window,
            facecolor='none', edgecolor=color,
            lw=1.1 if is_chosen else 0.6,
            ls='--', alpha=win_alpha, zorder=2))

        # Label: only for fixation and chosen target to reduce clutter
        if is_chosen or float(tv.radius) == 0:
            ax.text(x, y + window + 0.4, name,
                    ha='center', va='bottom', fontsize=5,
                    color=np.clip(color * 1.4, 0, 1), zorder=4)

    # ── Eye trajectory ────────────────────────────────────────────────────────
    et = info.get('eye_trace')
    if et is not None and len(et) > 1:
        # Mask obvious blinks / out-of-range samples
        good = (np.abs(et[:, 0]) < 40) & (np.abs(et[:, 1]) < 40)
        if good.sum() > 1:
            ax.plot(et[good, 0], et[good, 1],
                    '-', color='#6dc8e8', lw=2.0, alpha=0.85, zorder=5)

    ep = info.get('eye_endpoint')
    if ep is not None and not np.any(np.isnan(ep)):
        ax.plot(ep[0], ep[1], '*', color='#00eeff',
                ms=10, markeredgewidth=0.6, markeredgecolor='white', zorder=7)

    # ── Hand trajectory ───────────────────────────────────────────────────────
    ht = info.get('hand_trace')
    if ht is not None and len(ht) > 0:
        touch = ht[:, 0] > -50      # -100 = no touch
        if touch.sum() > 0:
            # Marker diameter = 1/5 target width (3 deg), converted to points
            _xy = ax.transData.transform(np.array([[0., 0.], [1., 0.]]))
            _ms = max(1.5, 3.0 / 5.0 * abs(_xy[1, 0] - _xy[0, 0]) / (ax.figure.dpi / 72.0))
            ax.plot(ht[touch, 0], ht[touch, 1],
                    'o', color='#ff9955', ms=_ms, alpha=0.90,
                    markeredgewidth=0, zorder=5)

    rp = info.get('reach_endpoint')
    # For delayed_saccade_touch the hand never reaches the peripheral — ReachStop marks
    # liftoff from the start target, not a reach endpoint.  Suppress the star.
    if rp is not None and not np.any(np.isnan(rp)) and info.get('ttype') != 'delayed_saccade_touch':
        ax.plot(rp[0], rp[1], '*', color='#ff3333',
                ms=10, markeredgewidth=0.6, markeredgecolor='white', zorder=7)

    succ = '✓' if info['success'] else '✗'
    ax.set_title(f"rec{info['rec']}  t{info['trial']}  {succ}",
                 fontsize=6, color='#cccccc', pad=2)


# ── Pre-load raw binary data per rec (load once, slice many times) ─────────────
print('Loading raw data...')
raw = {}   # raw[rec] = {'eye': array, 'hnd': array}
for rec in RECS:
    pref = f'{DATA_ROOT}/{rec}/rec{rec}'
    raw[rec] = {}
    # Eye: already in degrees
    eye_path = pref + '.lp.seye.dat'
    if os.path.exists(eye_path):
        raw[rec]['eye'] = np.fromfile(eye_path, dtype='float32').reshape(-1, 2)

    # Hand: use hnd.dat (raw pixel coords) and convert to degrees.
    # scaledhnd.dat is double-calibrated and unusable for this session.
    # Non-touch frames are exactly (0,0) in hnd.dat.  With HND_SX < 0 they
    # would calibrate to +118 deg (passing the x > -50 filter), so we
    # detect non-touch in raw pixel space first and write -100 sentinel.
    hnd_path = pref + '.hnd.dat'
    if os.path.exists(hnd_path):
        hnd_raw = np.fromfile(hnd_path, dtype='float32').reshape(-1, 2)
        no_touch = (hnd_raw[:, 0] == 0) & (hnd_raw[:, 1] == 0)
        hnd_deg = np.empty_like(hnd_raw)
        hnd_deg[:, 0] = (hnd_raw[:, 0] - HND_CX) * HND_SX
        hnd_deg[:, 1] = (hnd_raw[:, 1] - HND_CY) * HND_SY
        hnd_deg[no_touch, 0] = -100.0   # restore sentinel for x > -50 check
        raw[rec]['hnd'] = hnd_deg

# ── Collect N_PER_TYPE successful trials per task type ────────────────────────
collected = {tt: [] for tt in TASK_TYPES_WANT}

for rec in RECS:
    pref    = f'{DATA_ROOT}/{rec}/rec{rec}'
    ev_path = pref + '.Events.mat'
    if not os.path.exists(ev_path):
        continue

    ev = scipy.io.loadmat(ev_path, squeeze_me=True, struct_as_record=False)
    E  = ev['Events']

    ttypes     = np.array([str(x) for x in E.PyTaskType])
    success    = np.asarray(E.Success, dtype=bool).ravel()
    go_t       = np.asarray(E.Go,         dtype=float).ravel()
    end_t      = np.asarray(E.End,        dtype=float).ravel()
    reach_stop = np.asarray(E.ReachStop,  dtype=float).ravel()
    sacc_stop  = np.asarray(E.SaccStop,   dtype=float).ravel()
    etl        = np.asarray(E.EyeTargetLocation, dtype=float)
    chosen_target_idx = np.asarray(E.ChosenTarget, dtype=float).ravel()  # selected_target_id + 1 (1-based, all tasks)

    rc = raw.get(rec, {})

    start_on_t  = np.asarray(E.StartOn,  dtype=float).ravel()
    start_aq_t  = np.asarray(E.StartAq,  dtype=float).ravel()

    for tt in TASK_TYPES_WANT:
        if len(collected[tt]) >= N_PER_TYPE:
            continue

        # Simple tasks have Go=NaN by design — don't filter on go_t for them
        mask = (ttypes == tt) & success
        if tt not in SIMPLE_TASKS:
            mask &= ~np.isnan(go_t)
        candidates = list(np.where(mask)[0])

        # For touch tasks: require touch confirmed near the appropriate target.
        # For eye-only tasks: any successful trial is fine.
        def _trial_window(ti):
            """Return (i0, i1) sample indices for StartAq → End."""
            if np.isnan(end_t[ti]): return None, None
            if not np.isnan(start_aq_t[ti]):
                i0 = max(0, int(round(start_aq_t[ti])))
            else:
                i0 = max(0, int(round(start_on_t[ti]))) if not np.isnan(start_on_t[ti]) else max(0, int(round(go_t[ti])) - 1500)
            i1 = int(round(end_t[ti]))
            return i0, i1

        def _touch_window(ti):
            """Return touch samples (N×2) in StartAq→End window, or None."""
            if 'hnd' not in rc: return None
            i0, i1 = _trial_window(ti)
            if i0 is None: return None
            hnd = rc['hnd']
            i1  = min(len(hnd), i1)
            seg = hnd[i0:i1]
            t   = seg[seg[:, 0] > -50]
            return t if len(t) else None

        def has_touch_near_target(ti):
            """Median touch position must be within window_size of the chosen target."""
            t = _touch_window(ti)
            if t is None: return False
            if np.isnan(chosen_target_idx[ti]): return False
            tv   = np.atleast_1d(E.TargetValues[ti])
            cidx = int(chosen_target_idx[ti]) - 1   # ChosenTarget is 1-based → 0-based
            targ = tv[cidx]
            ang  = float(targ.angle); rad = float(targ.radius)
            tx   = rad * np.cos(np.deg2rad(ang))
            ty   = rad * np.sin(np.deg2rad(ang))
            win  = float(targ.window_size)
            med_x = np.median(t[:, 0]); med_y = np.median(t[:, 1])
            return np.sqrt((med_x - tx)**2 + (med_y - ty)**2) < win

        def has_touch(ti):
            """Any touch anywhere in the trial window."""
            return _touch_window(ti) is not None

        if tt == 'delayed_reach_and_saccade':
            # Require touch to land within acceptance window of the reach target
            candidates = [ti for ti in candidates if has_touch_near_target(ti)]
        elif tt in TOUCH_TASKS:
            candidates = [ti for ti in candidates if has_touch(ti)]

        for ti in candidates:
            if len(collected[tt]) >= N_PER_TYPE:
                break

            tv = np.atleast_1d(E.TargetValues[ti])

            # ChosenTarget = selected_target_id + 1 (1-based) for all tasks
            if not np.isnan(chosen_target_idx[ti]):
                cidx = int(chosen_target_idx[ti]) - 1   # 1-based → 0-based
            else:
                cidx = None

            # Eye trace: StartAq → End
            eye_trace = None
            if 'eye' in rc:
                i0, i1 = _trial_window(ti)
                if i0 is not None:
                    eye = rc['eye']
                    eye_trace = eye[i0:min(len(eye), i1), :]

            # Eye endpoint: raw eye at SaccStop; fallback to EyeTargetLocation
            eye_ep = None
            if 'eye' in rc and not np.isnan(sacc_stop[ti]):
                eye = rc['eye']
                i_s = int(round(sacc_stop[ti]))
                if 0 <= i_s < len(eye):
                    eye_ep = eye[i_s, :].copy()
            if eye_ep is None and not np.any(np.isnan(etl[ti])):
                eye_ep = etl[ti].copy()

            # Hand trace: StartAq → End
            hand_trace = None
            if 'hnd' in rc:
                i0, i1 = _trial_window(ti)
                if i0 is not None:
                    hnd = rc['hnd']
                    hand_trace = hnd[i0:min(len(hnd), i1), :]

            # Reach endpoint: raw hand at ReachStop (the landing position)
            reach_ep = None
            if 'hnd' in rc and not np.isnan(reach_stop[ti]):
                hnd = rc['hnd']
                i_r = int(round(reach_stop[ti]))
                if 0 <= i_r < len(hnd) and hnd[i_r, 0] > -50:
                    reach_ep = hnd[i_r, :].copy()

            collected[tt].append({
                'rec':           rec,
                'trial':         int(E.Trial[ti]),
                'ttype':         tt,
                'success':       True,
                'target_values': tv,
                'chosen_idx':    cidx,
                'eye_trace':     eye_trace,
                'eye_endpoint':  eye_ep,
                'hand_trace':    hand_trace,
                'reach_endpoint': reach_ep,
            })

# ── Assemble figure ────────────────────────────────────────────────────────────
types_present = [tt for tt in TASK_TYPES_WANT if collected[tt]]
n_rows = len(types_present)
n_cols = N_PER_TYPE

fig, axes = plt.subplots(n_rows, n_cols,
                         figsize=(n_cols * 3.0, n_rows * 3.0))
fig.patch.set_facecolor('#111111')
fig.suptitle(f'Target & Effector Validation — Bowser {DAY}',
             fontsize=13, color='white', fontweight='bold', y=0.998)

if n_rows == 1:
    axes = axes[np.newaxis, :]
if n_cols == 1:
    axes = axes[:, np.newaxis]

for ri, tt in enumerate(types_present):
    for ci in range(n_cols):
        ax = axes[ri, ci]
        if ci < len(collected[tt]):
            draw_trial_panel(ax, collected[tt][ci])
        else:
            ax.set_facecolor('#111111')
            ax.axis('off')
        if ci == 0:
            ax.set_ylabel(tt.replace('_', ' ') + '\n\nV (deg)',
                          fontsize=6, color='#aaaaaa')
        else:
            ax.set_ylabel('')
        if ri == n_rows - 1:
            ax.set_xlabel('H (deg)', fontsize=6, color='#aaaaaa')
        else:
            ax.set_xlabel('')

# Figure legend
legend_els = [
    Line2D([0], [0], marker='*', color='#00eeff', ms=9, lw=0,
           label='eye endpoint (SaccStop)'),
    Line2D([0], [0], color='#6dc8e8', lw=1.5,
           label='eye trace (StartAq → End)'),
    Line2D([0], [0], marker='*', color='#ff3333', ms=9, lw=0,
           label='hand endpoint (ReachStop)'),
    Line2D([0], [0], marker='.', color='#ff9955', ms=6, lw=0,
           label='hand trace (touch only)'),
    mpatches.Patch(facecolor='none', edgecolor='white', ls='--',
                   label='acceptance window'),
    mpatches.Patch(facecolor='gray', edgecolor='white', lw=1.2,
                   label='presented target (bright border)'),
]
fig.legend(handles=legend_els, loc='lower center', ncol=6, fontsize=7,
           facecolor='#222222', labelcolor='white',
           framealpha=0.85, edgecolor='#555555',
           bbox_to_anchor=(0.5, -0.005))

plt.tight_layout(rect=[0, 0.045, 1, 0.998])
out = os.path.join(OUT_DIR, f'validate_targets_{DAY}.png')
fig.savefig(out, dpi=130, bbox_inches='tight', facecolor=fig.get_facecolor())
plt.close(fig)
print(f'Saved: {out}')
