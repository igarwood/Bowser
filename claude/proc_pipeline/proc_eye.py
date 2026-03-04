"""
proc_eye.py — Port of procEye.m.

Loads oculomatic eye data, applies quadrant-gain transform, pchip-interpolates
to 1 ms grid, multitaper low-pass filters at 50 Hz, saves recNNN.lp.seye.dat
(float32, 2×N interleaved column-major).
"""

import os
import numpy as np
from scipy.io import loadmat
from scipy.interpolate import PchipInterpolator
from scipy.signal.windows import dpss

from .helpers import MONKEYDIR, rec_paths, get_fs_rec, get_gaze_transform, load_w_alignment


def proc_eye(day, rec, out_suffix=''):
    """
    Port of procEye(day, rec).

    Saves recNNN.lp.seye.dat as float32 (2×N column-major, i.e. interleaved
    H/V pairs): [H0, V0, H1, V1, ...].
    """
    _, rec_dir, rec_pref, bag_dir = rec_paths(day, rec)
    py_pref = rec_pref + out_suffix
    print(f'\nproc_eye: day={day} rec={rec}')

    # ---- Sampling rate / recording length -----------------------------------
    Fs_rec = get_fs_rec(rec_pref)
    fiducial = np.asarray(
        loadmat(f'{rec_pref}.fiducial.mat', simplify_cells=True)['fiducial'],
        dtype=float).ravel()
    N_rec = len(fiducial)
    t_rec = np.arange(N_rec) / Fs_rec  # seconds, starts at 0

    # ---- Clock alignment ----------------------------------------------------
    w_drift_ros = load_w_alignment(py_pref)

    # ---- Load eye data from bag/mat/ ----------------------------------------
    eye_mat = loadmat(os.path.join(bag_dir, 'mat', 'oculomatic_eye.mat'),
                      simplify_cells=True)
    eye_msgs = eye_mat.get('oculomatic_eye', eye_mat)

    if not eye_msgs or not (isinstance(eye_msgs, dict) and eye_msgs):
        print('  No eye data present, skipping')
        return

    t_eye_header = (np.asarray(eye_msgs['header_stamp_sec'], dtype=float).ravel()
                    + np.asarray(eye_msgs['header_stamp_nanosec'], dtype=float).ravel() * 1e-9)

    eye_in = np.vstack([
        np.asarray(eye_msgs['x'], dtype=float).ravel(),
        np.asarray(eye_msgs['y'], dtype=float).ravel()
    ])  # 2 × n_eye_samples

    # Mask invalid (oculomatic outputs 1e6 when pupil not visible)
    eye_in[eye_in == 1e6] = np.nan

    # ---- Quadrant gain transform → mm ----------------------------------------
    quadrant_gains = get_gaze_transform(bag_dir)  # 2 × 4
    eye_mm = _apply_quadrant_gains(eye_in, quadrant_gains)

    # ---- Fill leading NaNs per channel (for stable pchip interpolation) ------
    for ch in range(2):
        first_valid = np.where(~np.isnan(eye_mm[ch]))[0]
        if len(first_valid) > 0 and first_valid[0] > 0:
            eye_mm[ch, :first_valid[0]] = eye_mm[ch, first_valid[0]]

    # ---- Convert mm → degrees (eye-to-screen distance = 400 mm) -------------
    deg_per_mm = np.degrees(np.arctan(1.0 / 400.0))
    eye_deg = deg_per_mm * eye_mm

    # ---- Clock-align eye timestamps to recorder timebase --------------------
    t_eye_rec = w_drift_ros[0] + w_drift_ros[1] * t_eye_header

    # ---- Pchip interpolation onto 1 ms grid ----------------------------------
    Fs_ds = 1000.0
    t_rec_ds = np.arange(t_rec[0], t_rec[-1] + 1.0 / Fs_ds, 1.0 / Fs_ds)

    eye_deg_rec = np.full((2, len(t_rec_ds)), np.nan)
    for ch in range(2):
        valid = ~np.isnan(eye_deg[ch])
        if np.sum(valid) < 2:
            continue
        pchip = PchipInterpolator(t_eye_rec[valid], eye_deg[ch, valid], extrapolate=False)
        eye_deg_rec[ch] = pchip(t_rec_ds)

    # ---- Multitaper low-pass filter at 50 Hz ---------------------------------
    yA = _mtfilter(eye_deg_rec, T=0.05, W=50.0, Fs=Fs_ds)

    # Patch first floor(T*Fs) = 50 samples: hold value at sample 50
    patch_n = int(np.floor(0.05 * Fs_ds))
    for ch in range(2):
        yA[ch, :patch_n] = yA[ch, patch_n]

    # Re-center to original mean (legacy behaviour)
    for ch in range(2):
        yA[ch] += np.nanmean(eye_deg_rec[ch]) - np.nanmean(yA[ch])

    # ---- Save recNNN.lp.seye.dat as float32 (2×N column-major) --------------
    # Column-major: [H_0, V_0, H_1, V_1, ...] = yA.T.flatten()
    out_file = f'{py_pref}.lp.seye.dat'
    yA.T.astype(np.float32).flatten().tofile(out_file)
    print(f'  Saved {out_file}  ({yA.shape[1]} samples at {int(Fs_ds)} Hz)')


# ---------------------------------------------------------------------------
# Quadrant gain application (port of load_and_scale_task_controller_gaze_positions)
# ---------------------------------------------------------------------------

def _apply_quadrant_gains(eye_in, quadrant_gains):
    """
    Apply per-quadrant gain to eye_in (2 × N).
    quadrant_gains is 2 × 4 (mm/input_unit).
    Quadrant assignment:
      Q0: x>=0, y>=0   Q1: x<0, y>=0   Q2: x<0, y<0   Q3: x>=0, y<0
    """
    eye_mm = eye_in.copy()
    iq = [
        (eye_in[0] >= 0) & (eye_in[1] >= 0),
        (eye_in[0] < 0)  & (eye_in[1] >= 0),
        (eye_in[0] < 0)  & (eye_in[1] < 0),
        (eye_in[0] >= 0) & (eye_in[1] < 0),
    ]
    for q in range(4):
        idx = iq[q]
        eye_mm[0, idx] = eye_in[0, idx] * quadrant_gains[0, q]
        eye_mm[1, idx] = eye_in[1, idx] * quadrant_gains[1, q]
    return eye_mm


# ---------------------------------------------------------------------------
# Multitaper LP filter (port of mtfilter.m)
# ---------------------------------------------------------------------------

def _mtfilter(data, T=0.05, W=50.0, Fs=1000.0):
    """
    Spectral-domain multitaper low-pass filter.

    Parameters
    ----------
    data : 2 × N array
    T    : time half-bandwidth (s), e.g. 0.05
    W    : frequency cutoff (Hz), e.g. 50
    Fs   : sampling rate (Hz)

    Returns
    -------
    y : 2 × N filtered array
    """
    NW = T * W           # time-bandwidth product = 2.5
    K = max(1, int(2 * NW) - 1)   # number of tapers = 4

    n_samples = data.shape[1]
    tapers = dpss(n_samples, NW, K)   # K × n_samples
    freq = np.fft.rfftfreq(n_samples, d=1.0 / Fs)
    lp_mask = freq <= W

    y = np.zeros_like(data)
    for ch in range(data.shape[0]):
        accum = np.zeros(n_samples)
        for k in range(K):
            tapered = data[ch] * tapers[k]
            fft_t = np.fft.rfft(tapered)
            fft_t[~lp_mask] = 0.0
            accum += np.fft.irfft(fft_t, n=n_samples)
        y[ch] = accum / K

    return y
