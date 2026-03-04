#!/usr/bin/env python3
"""
Analyze display (photodiode) data from AlexRig recordings in 260212.

Display data is stored as flat float32 binary files. The signal was 30x
upsampled from 1000 Hz NIDAQ sampling, giving an effective sample rate of
30000 Hz. The photodiode should flip between high and low states when the
screen changes.

Known issues:
- rec001: signal was non-functional early on, became partially working later
- All recs may have high-frequency noise that needs filtering

Usage:
    source /vol/brains/raid/thalamus_env/bin/activate && python3 analyze_display.py
"""

import os
import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from scipy.signal import butter, sosfiltfilt

# -- Configuration ----------------------------------------------------------
DATA_ROOT = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/260212'
OUTPUT_DIR = '/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/display_analysis'
REC_IDS = ['001', '002', '003', '004', '005', '006', '007']
FS = 30000          # effective sample rate in Hz
DTYPE = np.float32

# Filter parameters
LOWPASS_CUTOFF = 300.0   # Hz - preserve state transitions, remove HF noise
FILTER_ORDER = 4         # Butterworth filter order

# Zoom window duration (seconds)
ZOOM_DURATION = 2.0

# Decimation factor for full-recording overview plots
DECIMATE_FACTOR = 100


def load_display_data(rec_id):
    path = os.path.join(DATA_ROOT, rec_id, f'rec{rec_id}.display.dat')
    if not os.path.isfile(path):
        print(f"  WARNING: File not found: {path}")
        return None
    data = np.fromfile(path, dtype=DTYPE)
    return data


def design_lowpass_filter(cutoff, fs, order=4):
    nyq = fs / 2.0
    sos = butter(order, cutoff / nyq, btype='low', output='sos')
    return sos


def apply_filter(data, sos):
    return sosfiltfilt(sos, data)


def estimate_transitions(filtered_data):
    threshold = np.median(filtered_data)
    binary = (filtered_data > threshold).astype(np.int8)
    return int(np.sum(np.abs(np.diff(binary))))


def pick_zoom_window(data, fs, zoom_duration, frac=0.7):
    n = len(data)
    zoom_samples = int(zoom_duration * fs)
    start = min(int(frac * n), n - zoom_samples)
    start = max(0, start)
    return start, start + zoom_samples


def make_rec_figure(rec_id, raw_data, filtered_data, fs, output_dir):
    n_samples = len(raw_data)
    duration = n_samples / fs
    time_full = np.arange(n_samples) / fs

    dec = DECIMATE_FACTOR
    raw_dec = raw_data[::dec]
    filt_dec = filtered_data[::dec]
    time_dec = time_full[::dec]

    zoom_start, zoom_end = pick_zoom_window(raw_data, fs, ZOOM_DURATION)
    zoom_time = time_full[zoom_start:zoom_end]
    zoom_raw = raw_data[zoom_start:zoom_end]
    zoom_filt = filtered_data[zoom_start:zoom_end]

    fig, axes = plt.subplots(5, 1, figsize=(16, 20))
    fig.suptitle(f'Display (Photodiode) Analysis - rec{rec_id}\n'
                 f'Duration: {duration:.1f}s | {n_samples:,} samples | fs={fs} Hz',
                 fontsize=14, fontweight='bold')

    # Panel 1: Raw overview
    axes[0].plot(time_dec, raw_dec, linewidth=0.3, color='steelblue')
    axes[0].set_title('Panel 1: Raw Signal Overview (decimated)')
    axes[0].set_xlabel('Time (s)')
    axes[0].set_ylabel('Amplitude')
    axes[0].set_xlim(0, duration)
    axes[0].grid(True, alpha=0.3)

    # Panel 2: Zoomed raw
    axes[1].plot(zoom_time, zoom_raw, linewidth=0.5, color='steelblue')
    axes[1].set_title(f'Panel 2: Raw Signal Zoomed ({zoom_time[0]:.2f} - {zoom_time[-1]:.2f} s)')
    axes[1].set_xlabel('Time (s)')
    axes[1].set_ylabel('Amplitude')
    axes[1].grid(True, alpha=0.3)

    # Panel 3: Filtered overview
    axes[2].plot(time_dec, filt_dec, linewidth=0.3, color='darkorange')
    axes[2].set_title(f'Panel 3: Filtered Signal Overview (Butterworth LP, '
                      f'cutoff={LOWPASS_CUTOFF} Hz, order={FILTER_ORDER})')
    axes[2].set_xlabel('Time (s)')
    axes[2].set_ylabel('Amplitude')
    axes[2].set_xlim(0, duration)
    axes[2].grid(True, alpha=0.3)

    # Panel 4: Zoomed filtered
    axes[3].plot(zoom_time, zoom_filt, linewidth=0.5, color='darkorange')
    axes[3].set_title(f'Panel 4: Filtered Signal Zoomed ({zoom_time[0]:.2f} - {zoom_time[-1]:.2f} s)')
    axes[3].set_xlabel('Time (s)')
    axes[3].set_ylabel('Amplitude')
    axes[3].grid(True, alpha=0.3)

    # Panel 5: Histogram
    axes[4].hist(filtered_data[::10], bins=200, color='darkorange', alpha=0.7,
                 edgecolor='none', density=True)
    med = np.median(filtered_data)
    axes[4].axvline(med, color='red', linestyle='--', linewidth=1.5, label=f'Median = {med:.4f}')
    axes[4].set_title('Panel 5: Histogram of Filtered Signal Values')
    axes[4].set_xlabel('Amplitude')
    axes[4].set_ylabel('Density')
    axes[4].legend()
    axes[4].grid(True, alpha=0.3)

    plt.tight_layout(rect=[0, 0, 1, 0.96])
    out_path = os.path.join(output_dir, f'rec{rec_id}_display_analysis.png')
    fig.savefig(out_path, dpi=150, bbox_inches='tight')
    plt.close(fig)
    print(f"  Saved: {out_path}")


def make_rec001_transition_figure(raw_data, filtered_data, fs, output_dir):
    """Special figure for rec001: find when photodiode becomes functional."""
    duration = len(raw_data) / fs
    dec = DECIMATE_FACTOR
    time_dec = np.arange(len(raw_data))[::dec] / fs
    raw_dec = raw_data[::dec]
    filt_dec = filtered_data[::dec]

    # Rolling std to detect functional onset
    window_samples = int(1.0 * fs)
    step = window_samples // 4
    n_windows = (len(filtered_data) - window_samples) // step
    rolling_std = np.zeros(n_windows)
    time_centers = np.zeros(n_windows)
    for i in range(n_windows):
        start = i * step
        end = start + window_samples
        rolling_std[i] = np.std(filtered_data[start:end])
        time_centers[i] = (start + end) / 2.0 / fs

    max_std = np.max(rolling_std) if len(rolling_std) > 0 else 1.0
    threshold = 0.3 * max_std
    onset_indices = np.where(rolling_std > threshold)[0]
    onset_time = time_centers[onset_indices[0]] if len(onset_indices) > 0 else 0.0

    fig, axes = plt.subplots(3, 1, figsize=(16, 14))
    fig.suptitle('rec001 - Transition from Non-Functional to Functional Photodiode',
                 fontsize=14, fontweight='bold')

    axes[0].plot(time_dec, raw_dec, linewidth=0.3, color='steelblue')
    axes[0].axvline(onset_time, color='red', linestyle='--', linewidth=2,
                    label=f'Estimated onset: {onset_time:.1f} s')
    axes[0].set_title('Raw Signal with Estimated Functional Onset')
    axes[0].set_xlabel('Time (s)')
    axes[0].set_ylabel('Amplitude')
    axes[0].set_xlim(0, duration)
    axes[0].legend(fontsize=12)
    axes[0].grid(True, alpha=0.3)

    axes[1].plot(time_dec, filt_dec, linewidth=0.3, color='darkorange')
    axes[1].axvline(onset_time, color='red', linestyle='--', linewidth=2,
                    label=f'Estimated onset: {onset_time:.1f} s')
    axes[1].set_title('Filtered Signal with Estimated Functional Onset')
    axes[1].set_xlabel('Time (s)')
    axes[1].set_ylabel('Amplitude')
    axes[1].set_xlim(0, duration)
    axes[1].legend(fontsize=12)
    axes[1].grid(True, alpha=0.3)

    axes[2].plot(time_centers, rolling_std, linewidth=1.0, color='green')
    axes[2].axvline(onset_time, color='red', linestyle='--', linewidth=2,
                    label=f'Estimated onset: {onset_time:.1f} s')
    axes[2].axhline(threshold, color='gray', linestyle=':', linewidth=1,
                    label='Threshold (30% of max std)')
    axes[2].set_title('Rolling Standard Deviation (1-second window)')
    axes[2].set_xlabel('Time (s)')
    axes[2].set_ylabel('Std Dev')
    axes[2].set_xlim(0, duration)
    axes[2].legend(fontsize=12)
    axes[2].grid(True, alpha=0.3)

    plt.tight_layout(rect=[0, 0, 1, 0.96])
    out_path = os.path.join(output_dir, 'rec001_transition_analysis.png')
    fig.savefig(out_path, dpi=150, bbox_inches='tight')
    plt.close(fig)
    print(f"  Saved: {out_path}")
    return onset_time


def main():
    print("=" * 70)
    print("Display (Photodiode) Analysis - AlexRig 260212")
    print("=" * 70)
    print(f"Sample rate: {FS} Hz")
    print(f"Filter: Butterworth LP, cutoff={LOWPASS_CUTOFF} Hz, order={FILTER_ORDER}")
    print()

    os.makedirs(OUTPUT_DIR, exist_ok=True)
    sos = design_lowpass_filter(LOWPASS_CUTOFF, FS, FILTER_ORDER)

    all_data = {}

    for rec_id in REC_IDS:
        print(f"\nProcessing rec{rec_id}...")
        raw_data = load_display_data(rec_id)
        if raw_data is None:
            continue

        n_samples = len(raw_data)
        duration = n_samples / FS

        print(f"  Filtering ({n_samples:,} samples, {duration:.1f}s)...")
        filtered_data = apply_filter(raw_data, sos)
        n_transitions = estimate_transitions(filtered_data)

        all_data[rec_id] = {
            'raw': raw_data,
            'filtered': filtered_data,
            'n_samples': n_samples,
            'duration': duration,
            'raw_min': raw_data.min(),
            'raw_max': raw_data.max(),
            'raw_mean': raw_data.mean(),
            'raw_std': raw_data.std(),
            'n_transitions': n_transitions,
        }

        print(f"  Stats: min={raw_data.min():.4f} max={raw_data.max():.4f} "
              f"mean={raw_data.mean():.4f} std={raw_data.std():.4f} transitions={n_transitions:,}")
        make_rec_figure(rec_id, raw_data, filtered_data, FS, OUTPUT_DIR)

    if '001' in all_data:
        print(f"\nGenerating rec001 transition analysis...")
        onset = make_rec001_transition_figure(
            all_data['001']['raw'], all_data['001']['filtered'], FS, OUTPUT_DIR)
        print(f"  Estimated functional onset in rec001: {onset:.1f} s")

    print("\n" + "=" * 70)
    print("SUMMARY")
    print("=" * 70)
    print(f"{'Rec':<8} {'Samples':>12} {'Duration':>10} {'Min':>10} {'Max':>10} "
          f"{'Mean':>10} {'Std':>10} {'Transitions':>13}")
    print("-" * 85)
    for rec_id in REC_IDS:
        if rec_id not in all_data:
            continue
        d = all_data[rec_id]
        print(f"{'rec'+rec_id:<8} {d['n_samples']:>12,} {d['duration']:>9.1f}s "
              f"{d['raw_min']:>10.4f} {d['raw_max']:>10.4f} {d['raw_mean']:>10.4f} "
              f"{d['raw_std']:>10.4f} {d['n_transitions']:>13,}")

    print(f"\nFigures saved to: {OUTPUT_DIR}")
    print("Done.")


if __name__ == '__main__':
    main()
