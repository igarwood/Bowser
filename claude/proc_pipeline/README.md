# proc_pipeline — Python Port of AlexRig Behavioral Processing Pipeline

Python port of the MATLAB v7 pipeline (`/vol/brains/raid/analyze/proc/PyTaskCtrl/v7/`).
Produces identical output file formats so existing MATLAB analysis scripts continue to work.

Created: 2026-03-04

---

## Pipeline Overview

Orchestrated by `../p260303_procLoop.py`. Run order:

```
Pass 1 (noDisplay):
  proc_events(day, rec, use_display=False)   ← per rec

detect_display_states(day)                   ← per day

Pass 2 (full):
  proc_events(day, rec, use_display=True)    ← per rec
  proc_eye(day, rec)
  proc_saccade(day, rec)
  proc_hand(day, rec)
  proc_reach(day, rec)

save_trials(day)                             ← per day
```

---

## Module Index

| File | MATLAB source | Output |
|---|---|---|
| `helpers.py` | Multiple utils | — (shared library) |
| `pre_proc.py` | `preProcPyTask.m` | `recNNN.ev.mat` |
| `proc_events.py` | `procEvents.m` | `recNNN.Events.mat`, `recNNN.w_alignment.mat` |
| `proc_display.py` | `procDisplay_new.m` | `recNNN.displayEvents.mat` |
| `detect_display_states.py` | `m260216_detect_display_states.m` | `recNNN.display_corrected.dat`, diagnostic PNG |
| `proc_eye.py` | `procEye.m` | `recNNN.lp.seye.dat` |
| `proc_saccade.py` | `procSaccade.m` | updates `recNNN.Events.mat` |
| `proc_hand.py` | `procHand.m` | `recNNN.hnd.dat`, `recNNN.scaledhnd.dat` |
| `proc_reach.py` | `procReach.m` | updates `recNNN.Events.mat` |
| `save_trials.py` | `dbAlldatabasePyTask.m` / `dbdatabase.m` | `DAY/mat/Trials.mat` |

---

## Key Technical Decisions

### Clock alignment (AlexRig single-clock shortcut)
AlexRig is a single-machine rig: `remote_time ≈ local_time`. When `max(|ros - local|) < 1e-9`,
`simhead_weights = [0, 1]` is used directly (no regression needed). Stored in `recNNN.w_alignment.mat`
as `w_drift_ros = [offset, slope]`, applied as `t_rec = w[0] + w[1] * t_ros`.

### Binary .dat file format
All `.dat` files are flat `float32`, 2-channel interleaved, column-major (matching MATLAB `fwrite`):
```
[ch0_s0, ch1_s0, ch0_s1, ch1_s1, ...]
```
Read in Python as: `np.fromfile(f, dtype=np.float32).reshape(-1, 2).T` → shape `(2, N)`.

### Eye processing (proc_eye)
- Source: `oculomatic_eye.mat` (from `bag/mat/`)
- `1e6` sentinel → NaN masking
- Quadrant-gain gaze transform: `get_gaze_transform(bag_dir)` → `quadrant_gains` (2×4 array)
- pchip interpolation to 1 ms grid: `scipy.interpolate.PchipInterpolator`
- Multitaper LP filter at 50 Hz: `scipy.signal.windows.dpss(NW=2.5, K=4)`, spectral-domain zeroing
- Patch first 50 samples; re-center to original mean
- Output: `recNNN.lp.seye.dat` (float32, 1000 Hz, degrees)

### Saccade detection (proc_saccade)
- Eye velocity: `savgol_filter(E, window=51, poly=5, deriv=1, delta=1e-3)` → deg/s
- Peak detection: `scipy.signal.find_peaks`
- Start/stop: search back/forward from peak until velocity < 10% of peak
- `max_vel < 70 deg/s` → NaN (not a saccade)
- Second saccade: Targ2On window, 50 ms minimum separation loop

### Hand / reach processing
- `serialhnd.mat` (timestamps + X, Y) from `bag/mat/` — written by `procThalamus_indie.py`
- Clock-aligned, interpolated to 1 ms grid with `interp1d(kind='previous')`
- Touch transform: `get_touch_transform(bag_dir)` → 3×3 homogeneous matrix M
- `notouch_val = [0, 0]` → `-100` in `scaledhnd.dat`
- Reach detection: `diff(H[0]) < -20` (reach start), `> 20` (reach stop)
- Distance filter: skip spurious reaches with `d < 0.5 deg`

### Event matching (display)
`event_match()` in `helpers.py` ports `event_match.m`:
- Cross-correlation with Gaussian kernel (`scipy.signal.fftconvolve`)
- Iteratively removes unmatched display transitions
- `median_latency` estimated from early matched events

### MATLAB → Python mappings
| MATLAB | Python |
|---|---|
| `sgolay` + derivative | `savgol_filter(..., deriv=1, delta=1e-3)` |
| `findpeaks` | `scipy.signal.find_peaks` |
| `pchip` | `scipy.interpolate.PchipInterpolator` |
| `interp1(...,'previous')` | `interp1d(..., kind='previous')` |
| `medfilt1(x, 99)` | `scipy.signal.medfilt(x, 99)` |
| `normpdf` | `scipy.stats.norm.pdf` |
| `conv(...,'same')` | `scipy.signal.fftconvolve(..., mode='same')` |
| `fitlm` | `np.polyfit(x, y, 1)` |
| `ReadYaml` / `jsondecode` | `yaml.safe_load` / `json.loads` |
| `loadmat` / `save` | `scipy.io.loadmat(simplify_cells=True)` / `scipy.io.savemat` |
| `mtfilter([0.05 50], 1000)` | `dpss(NW=2.5, K=4)`, spectral zeroing |

---

## What Was Removed vs MATLAB

- All `notbag` fallback paths (AlexRig uses only the `bag/` directory)
- Commented-out dead code blocks in `procSaccade`, `procReach`, `procDisplay_new` (~150–300 lines each)
- `notbag` parallel loading paths in helpers

---

## Known Issues / TODO

- **`proc_events.py` `_populate_behav_results`**: `touch_target_id` / `gaze_target_id` from
  `simple_touch_and_look_task` behav_results may be returned as a list `[0]` rather than a scalar.
  Fix: extract first element safely before assigning to `Events['Target']`.
- End-to-end test on day `260220` not yet completed (stopped at above bug).
- Output verification against MATLAB (5-trial spot-check) pending.

---

## Verification Plan

1. Run `p260303_procLoop.py` on day `260220`
2. Compare `.Events.mat` timestamps between MATLAB and Python output (spot-check 5 trials)
3. Load `.lp.seye.dat` in MATLAB, compare to MATLAB `procEye` output via `m260303_plot_eye_events.m`
4. Run `m260303_plot_example_trials_gui.m` against Python-generated `Trials.mat`
5. Check `SaccStart`/`SaccStop` events are within a few ms of MATLAB output
