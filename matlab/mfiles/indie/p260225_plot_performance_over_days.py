#!/usr/bin/env python3
"""
plot_performance_over_days.py
Summary panel: number of successful trials per day.
Panels: All trials | Reach trials | one panel per task type.

Reads AllTrials.mat for each day (includes successful and failed trials).
"""

import os
import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import scipy.io

DATA_ROOT  = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig'
FIGURE_DIR = os.path.join(DATA_ROOT, 'figures', 'indie')

# Tableau 10 palette — muted, harmonious, distinguishable
TASK_COLORS = {
    'simple_touch_task':          np.array([ 78, 121, 167]) / 255,
    'simple_saccade_touch_task':  np.array([242, 142,  43]) / 255,
    'simple_touch_and_look_task': np.array([ 89, 161,  79]) / 255,
    'delayed_saccade':            np.array([225,  87,  89]) / 255,
    'delayed_saccade_touch':      np.array([176, 122, 161]) / 255,
    'delayed_reach_and_saccade':  np.array([156, 117,  95]) / 255,
    'luminance_reward_selection': np.array([237, 201,  72]) / 255,
}

TASK_LABELS = {
    'simple_touch_task':          'Simple Touch',
    'simple_saccade_touch_task':  'Simple Sacc+Touch',
    'simple_touch_and_look_task': 'Simple Touch+Look',
    'delayed_saccade':            'Delayed Saccade',
    'delayed_saccade_touch':      'Delayed Sacc+Touch',
    'delayed_reach_and_saccade':  'Delayed Reach+Sacc',
    'luminance_reward_selection': 'Luminance Reward',
}


def load_alltrials(path):
    data   = scipy.io.loadmat(path, squeeze_me=True, struct_as_record=False)
    trials = data['AllTrials']
    if not isinstance(trials, np.ndarray):
        trials = np.array([trials])
    elif trials.ndim == 0:
        trials = trials.reshape(1)
    return trials


def get_field(t, field, default=None):
    try:
        return getattr(t, field)
    except AttributeError:
        return default


def trial_is_reach(t):
    r = get_field(t, 'Reach', None)
    if r is None:
        return False
    if isinstance(r, np.ndarray):
        if r.size == 0:
            return False
        r = r.flat[0]
    try:
        return bool(r) and not (isinstance(r, float) and np.isnan(r))
    except (ValueError, TypeError):
        return False


def draw_panel(ax, x, x_lbls, counts, color, title):
    ax.bar(x, counts, color=color, edgecolor='none')
    ax.set_xticks(x)
    ax.set_xticklabels(x_lbls, rotation=45, ha='right', fontsize=8)
    ax.set_xlabel('Day',       fontsize=9)
    ax.set_ylabel('Successes', fontsize=9)
    ax.set_title(title, fontsize=10, fontweight='bold')
    ax.set_ylim(0, max(counts.max(), 1) * 1.1)
    ax.grid(True, axis='y', alpha=0.4)


def main():
    # ── Find days with AllTrials.mat ─────────────────────────────────────
    days = sorted(
        e for e in os.listdir(DATA_ROOT)
        if os.path.isfile(os.path.join(DATA_ROOT, e, 'mat', 'AllTrials.mat'))
    )
    n_days = len(days)
    print(f'Days with AllTrials.mat: {", ".join(days)}')

    # ── First pass: discover all task types ──────────────────────────────
    all_tasks = set()
    for day in days:
        trials = load_alltrials(os.path.join(DATA_ROOT, day, 'mat', 'AllTrials.mat'))
        for t in trials:
            tt = str(get_field(t, 'PyTaskType', '')).strip()
            if tt:
                all_tasks.add(tt)
    all_tasks    = sorted(all_tasks)
    n_tasks      = len(all_tasks)
    task_to_idx  = {task: i for i, task in enumerate(all_tasks)}
    print(f'Task types: {", ".join(all_tasks)}')

    # ── Second pass: count successes per day ─────────────────────────────
    all_success   = np.zeros(n_days, dtype=int)
    reach_success = np.zeros(n_days, dtype=int)
    task_success  = np.zeros((n_tasks, n_days), dtype=int)

    for di, day in enumerate(days):
        trials = load_alltrials(os.path.join(DATA_ROOT, day, 'mat', 'AllTrials.mat'))
        print(f'  {day}: {len(trials)} trials')

        for t in trials:
            suc = int(get_field(t, 'Success', 0) == 1)
            all_success[di] += suc

            if trial_is_reach(t):
                reach_success[di] += suc

            tt = str(get_field(t, 'PyTaskType', '')).strip()
            if tt in task_to_idx:
                task_success[task_to_idx[tt], di] += suc

    # ── Plot ─────────────────────────────────────────────────────────────
    n_panels = 2 + n_tasks
    n_cols   = min(n_panels, 4)
    n_rows   = -(-n_panels // n_cols)   # ceiling division

    fig, axes = plt.subplots(n_rows, n_cols,
                             figsize=(3.4 * n_cols, 2.8 * n_rows),
                             squeeze=False)
    axes_flat = axes.flatten()

    x      = np.arange(n_days)
    x_lbls = [d[2:] for d in days]     # strip '26' prefix

    draw_panel(axes_flat[0], x, x_lbls, all_success,   np.array([186, 176, 172]) / 255, 'All Trials')
    draw_panel(axes_flat[1], x, x_lbls, reach_success, np.array([118, 183, 178]) / 255, 'Reach Trials')

    for tk, task in enumerate(all_tasks):
        color = TASK_COLORS.get(task, [0.5, 0.5, 0.5])
        label = TASK_LABELS.get(task, task.replace('_', ' '))
        draw_panel(axes_flat[2 + tk], x, x_lbls, task_success[tk], color, label)

    for i in range(n_panels, len(axes_flat)):
        axes_flat[i].set_visible(False)

    fig.suptitle('Bowser — Successes Per Day', fontsize=14, fontweight='bold')
    fig.tight_layout()

    os.makedirs(FIGURE_DIR, exist_ok=True)
    out_path = os.path.join(FIGURE_DIR, 'performance_over_days.png')
    fig.savefig(out_path, dpi=150)
    print(f'Saved: {out_path}')


if __name__ == '__main__':
    main()
