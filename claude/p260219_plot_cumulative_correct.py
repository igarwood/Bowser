"""
plot_cumulative_correct.py

For each day with a Trials.mat file, plot the cumulative number of correct
trials per task type in 10-minute time bins.

Assumes 0 minutes between recordings (StartOn timestamps are reset each rec;
we offset each rec by the cumulative end time of all previous recs).
"""

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import numpy as np
import scipy.io as sio
import os

DATA_ROOT = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig'
FIGURE_DIR = os.path.join(DATA_ROOT, 'figures', 'indie')
BIN_MIN = 10  # minutes per bin

TASK_COLORS = {
    'simple_touch_task':            '#1f77b4',
    'simple_saccade_touch_task':    '#ff7f0e',
    'simple_touch_and_look_task':   '#2ca02c',
    'delayed_saccade':              '#d62728',
    'delayed_saccade_touch':        '#9467bd',
    'delayed_reach_and_saccade':    '#8c564b',
}
TASK_LABELS = {
    'simple_touch_task':            'Simple Touch',
    'simple_saccade_touch_task':    'Simple Sacc+Touch',
    'simple_touch_and_look_task':   'Simple Touch+Look',
    'delayed_saccade':              'Delayed Saccade',
    'delayed_saccade_touch':        'Delayed Sacc+Touch',
    'delayed_reach_and_saccade':    'Delayed Reach+Sacc',
}


def load_trials(day):
    path = os.path.join(DATA_ROOT, day, 'mat', 'Trials.mat')
    mat = sio.loadmat(path, simplify_cells=True)
    return mat['Trials']


def build_absolute_times(trials):
    """
    Assign an absolute timestamp (ms) to each trial.

    If timestamps are already session-absolute (each rec continues where the
    previous left off), use them as-is. If they reset each rec, offset each
    rec by the cumulative max of all previous recs (0-gap assumption).

    Timestamps are normalized so the first trial starts at 0.

    Returns list of (abs_time_ms, task_type, success) for trials with valid StartOn.
    """
    recs = sorted(set(t['Rec'] for t in trials))

    # Collect per-rec (min, max) StartOn to detect absolute vs per-rec timestamps
    rec_ranges = {}
    for rec in recs:
        valid = [t['StartOn'] for t in trials if t['Rec'] == rec and not np.isnan(t['StartOn'])]
        if valid:
            rec_ranges[rec] = (min(valid), max(valid))

    valid_recs = [r for r in recs if r in rec_ranges]

    # Detect: if rec[i+1].min > rec[i].max for all consecutive pairs -> already absolute
    already_absolute = all(
        rec_ranges[valid_recs[i+1]][0] > rec_ranges[valid_recs[i]][1]
        for i in range(len(valid_recs) - 1)
    )

    events = []
    offset_ms = 0.0

    for rec in valid_recs:
        rec_trials = [t for t in trials if t['Rec'] == rec]
        valid = [(t['StartOn'], t['PyTaskType'], int(t['Success']))
                 for t in rec_trials if not np.isnan(t['StartOn'])]

        if already_absolute:
            for start_ms, task, success in valid:
                events.append((start_ms, task, success))
        else:
            for start_ms, task, success in valid:
                events.append((offset_ms + start_ms, task, success))
            rec_max = max(s for s, _, _ in valid)
            offset_ms += rec_max

    # Normalize so first trial is at t=0
    if events:
        t_min = min(t for t, _, _ in events)
        events = [(t - t_min, task, s) for t, task, s in events]

    return events


def plot_day(day, ylim=None):
    trials = load_trials(day)
    events = build_absolute_times(trials)

    if not events:
        print(f'  {day}: no valid timestamps, skipping')
        return

    total_ms = max(t for t, _, _ in events)
    total_min = total_ms / 60000.0

    bin_edges = np.arange(0, total_min + BIN_MIN, BIN_MIN)  # minutes
    bin_centers = bin_edges  # plot cumulative at left edge of each bin

    # Collect task types present in this day
    task_types = sorted(set(task for _, task, _ in events))

    fig, ax = plt.subplots(figsize=(10, 5))

    def cum_for_mask(times_min, successes):
        order = np.argsort(times_min)
        t_sorted = times_min[order]
        s_sorted = successes[order]
        return [s_sorted[t_sorted <= edge].sum() for edge in bin_edges]

    for task in task_types:
        task_times_min = np.array([t / 60000.0 for t, tk, _ in events if tk == task])
        task_success   = np.array([s          for _, tk, s in events if tk == task])
        color = TASK_COLORS.get(task, None)
        label = TASK_LABELS.get(task, task)
        ax.step(bin_edges, cum_for_mask(task_times_min, task_success),
                where='post', color=color, label=label, linewidth=2)

    # Touch/Reach line: all tasks except delayed_saccade
    tr_times = np.array([t / 60000.0 for t, tk, _ in events if tk != 'delayed_saccade'])
    tr_succ  = np.array([s           for _, tk, s in events if tk != 'delayed_saccade'])
    if len(tr_times):
        ax.step(bin_edges, cum_for_mask(tr_times, tr_succ),
                where='post', color='black', linestyle='--', label='Touch/Reach', linewidth=2)

    # All trials line
    all_times = np.array([t / 60000.0 for t, _, _ in events])
    all_succ  = np.array([s           for _, _, s in events])
    ax.step(bin_edges, cum_for_mask(all_times, all_succ),
            where='post', color='black', linestyle='-', label='All', linewidth=2)

    ax.set_xlabel('Time (minutes)', fontsize=12)
    ax.set_ylabel('Cumulative correct trials', fontsize=12)
    ax.set_title(f'Cumulative correct trials — Day {day}', fontsize=13)
    ax.legend(loc='upper left', fontsize=9)
    ax.set_xlim(0, bin_edges[-1])
    if ylim is not None:
        ax.set_ylim(0, ylim)
    ax.grid(True, alpha=0.3)

    out_path = os.path.join(FIGURE_DIR, f'{day}_cumulative_correct.png')
    fig.tight_layout()
    fig.savefig(out_path, dpi=150)
    plt.close(fig)
    print(f'  Saved: {out_path}')


def main():
    days = []
    for name in sorted(os.listdir(DATA_ROOT)):
        trials_path = os.path.join(DATA_ROOT, name, 'mat', 'Trials.mat')
        if os.path.isfile(trials_path):
            days.append(name)

    # Compute global y-axis max across all days
    global_max = 0
    all_events = {}
    for day in days:
        trials = load_trials(day)
        events = build_absolute_times(trials)
        all_events[day] = events
        day_total = sum(s for _, _, s in events)
        global_max = max(global_max, day_total)
    ylim = global_max * 1.05

    print(f'Days with Trials.mat: {days}')
    for day in days:
        print(f'Processing {day}...')
        plot_day(day, ylim=ylim)

    print('Done.')


if __name__ == '__main__':
    main()
