#!/usr/bin/env python3
"""
Diagnose procSaccade issues: plot eye data around TargsOn for all task types.

Eye data is in rec0xx.lp.seye.dat: 2 interleaved float32 channels (H, V)
at 1000 Hz, in degrees. Events timestamps are in ms.
"""
import os
import numpy as np
import scipy.io as sio
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

DATA_ROOT = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/260212'
OUTPUT_DIR = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/saccade_diagnosis'
REC_IDS = ['001','002','003','004','005','006','007']
FS = 1000  # eye data sample rate after procEye interpolation
PRE_MS = 500
POST_MS = 1000

os.makedirs(OUTPUT_DIR, exist_ok=True)

for rec_id in REC_IDS:
    rec_dir = os.path.join(DATA_ROOT, rec_id)
    rec_pref = os.path.join(rec_dir, f'rec{rec_id}')

    eye_file = f'{rec_pref}.lp.seye.dat'
    events_file = f'{rec_pref}.Events.mat'

    if not os.path.isfile(eye_file):
        print(f'rec{rec_id}: no lp.seye.dat, skipping')
        continue
    if not os.path.isfile(events_file):
        print(f'rec{rec_id}: no Events.mat, skipping')
        continue

    # Load eye data: 2 interleaved float32 channels
    raw = np.fromfile(eye_file, dtype=np.float32)
    n_samples = len(raw) // 2
    eye = raw.reshape(2, n_samples, order='F')  # row 0 = H, row 1 = V
    eye_h = eye[0]
    eye_v = eye[1]

    print(f'\nrec{rec_id}: {n_samples} samples ({n_samples/FS:.1f}s)')
    print(f'  eye_h: [{eye_h.min():.2f}, {eye_h.max():.2f}], mean={eye_h.mean():.2f}, std={eye_h.std():.2f}')
    print(f'  eye_v: [{eye_v.min():.2f}, {eye_v.max():.2f}], mean={eye_v.mean():.2f}, std={eye_v.std():.2f}')
    print(f'  NaN: h={np.isnan(eye_h).sum()}, v={np.isnan(eye_v).sum()}')

    # Load Events
    mat = sio.loadmat(events_file, squeeze_me=True)
    Events = mat['Events']
    targs_on = Events['TargsOn'].item().flatten().astype(float)
    success = Events['Success'].item().flatten().astype(float)
    task_types = Events['PyTaskType'].item().flatten()

    # Only trials with valid TargsOn
    valid = ~np.isnan(targs_on)
    print(f'  Trials: {len(targs_on)}, valid TargsOn: {valid.sum()}')

    unique_tasks = sorted(set(task_types[valid]))
    # Filter to task types that actually have TargsOn
    print(f'  Task types with TargsOn: {unique_tasks}')

    # Extract windows
    pre_samp = int(PRE_MS / 1000 * FS)
    post_samp = int(POST_MS / 1000 * FS)
    time_axis = np.arange(-pre_samp, post_samp) / FS * 1000  # ms

    # Group traces by task type
    traces_by_task = {}
    for task in unique_tasks:
        mask = valid & (task_types == task)
        trial_idx = np.where(mask)[0]
        h_traces = []
        v_traces = []
        for ti in trial_idx:
            center = int(targs_on[ti] / 1000 * FS)
            s = center - pre_samp
            e = center + post_samp
            if s < 0 or e > n_samples:
                continue
            h_traces.append(eye_h[s:e])
            v_traces.append(eye_v[s:e])
        if h_traces:
            traces_by_task[task] = {
                'h': np.array(h_traces),
                'v': np.array(v_traces),
                'success': success[trial_idx[:len(h_traces)]],
            }
            print(f'    {task}: {len(h_traces)} traces extracted')

    if not traces_by_task:
        print(f'  No traces extracted, skipping plots')
        continue

    # Plot: one row per task type, cols = H traces, V traces, mean+std
    n_tasks = len(traces_by_task)
    fig, axes = plt.subplots(n_tasks, 3, figsize=(18, 4 * n_tasks), squeeze=False)

    for ti, (task, data) in enumerate(sorted(traces_by_task.items())):
        h = data['h']
        v = data['v']
        succ = data['success']
        n_tr = len(h)

        # Col 0: H traces
        for i in range(min(n_tr, 80)):
            color = 'steelblue' if succ[i] else 'salmon'
            axes[ti, 0].plot(time_axis, h[i], alpha=0.3, linewidth=0.5, color=color)
        axes[ti, 0].axvline(0, color='r', linestyle='--', linewidth=1)
        axes[ti, 0].set_ylabel(f'{task}\n(n={n_tr})\nEye H (deg)')
        axes[ti, 0].grid(True, alpha=0.3)

        # Col 1: V traces
        for i in range(min(n_tr, 80)):
            color = 'steelblue' if succ[i] else 'salmon'
            axes[ti, 1].plot(time_axis, v[i], alpha=0.3, linewidth=0.5, color=color)
        axes[ti, 1].axvline(0, color='r', linestyle='--', linewidth=1)
        axes[ti, 1].set_ylabel('Eye V (deg)')
        axes[ti, 1].grid(True, alpha=0.3)

        # Col 2: Mean +/- std
        h_mean = np.nanmean(h, axis=0)
        h_std = np.nanstd(h, axis=0)
        v_mean = np.nanmean(v, axis=0)
        v_std = np.nanstd(v, axis=0)
        axes[ti, 2].plot(time_axis, h_mean, 'b-', linewidth=2, label='H mean')
        axes[ti, 2].fill_between(time_axis, h_mean - h_std, h_mean + h_std, alpha=0.2, color='b')
        axes[ti, 2].plot(time_axis, v_mean, 'r-', linewidth=2, label='V mean')
        axes[ti, 2].fill_between(time_axis, v_mean - v_std, v_mean + v_std, alpha=0.2, color='r')
        axes[ti, 2].axvline(0, color='k', linestyle='--', linewidth=1)
        axes[ti, 2].legend(fontsize=8)
        axes[ti, 2].set_ylabel('deg')
        axes[ti, 2].grid(True, alpha=0.3)

    for col in range(3):
        axes[-1, col].set_xlabel('Time from TargsOn (ms)')
    axes[0, 0].set_title('Eye H individual traces (blue=success, red=fail)')
    axes[0, 1].set_title('Eye V individual traces')
    axes[0, 2].set_title('Mean +/- std')

    fig.suptitle(f'rec{rec_id} - Eye data around TargsOn', fontsize=14, fontweight='bold')
    plt.tight_layout(rect=[0, 0, 1, 0.97])
    out_path = os.path.join(OUTPUT_DIR, f'rec{rec_id}_eye_around_targson.png')
    fig.savefig(out_path, dpi=150, bbox_inches='tight')
    plt.close(fig)
    print(f'  Saved: {out_path}')

print('\nDone.')
