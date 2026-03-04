# CLAUDE.md — Bowser Behavior AlexRig

## Naming Conventions
- **Analysis scripts**: `mYYMMDD_description.m` (MATLAB) / `pYYMMDD_description.py` (Python) where `YYMMDD` is the date the script is created (e.g. `m260303_plot_reach_accuracy.m`, `p260303_plot_reach_accuracy.py`)

## Ground Rules
- **NEVER modify data files to work around processing code issues.** Always fix the processing code instead.
- Scripts are written in both Python and MATLAB — always produce both versions when creating any script (analysis, diagnostic, debug, or otherwise). No exceptions.
- Use `matplotlib.use('Agg')` in Python scripts (no display server available).
- MATLAB figures must always be visible — do **not** use `figure('Visible', 'off')`.
- **Script reading policy**: Prefer reading scripts inside the Bowser directory first. Only read scripts outside the Bowser directory (e.g. `/vol/brains/raid/`) if the answer cannot be inferred from context, memory, or the Bowser-local code. Always ask for permission before reading outside the Bowser directory.

## Project Overview
Behavioral neuroscience data processing pipeline for monkey "Bowser" on the AlexRig recording setup. The AlexRig is a single-machine rig (unlike the two-machine Behave1 rig), which affects clock alignment and data layout throughout the pipeline.

## Key Paths
| What | Path |
|---|---|
| Data root | `/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/` |
| Day directories | `260211/`, `260212/`, `260213/`, etc. (YYMMDD format) |
| Processing scripts | `/vol/brains/raid/` |
| procThalamus (AlexRig) | `/vol/brains/raid/procThalamus_indie.py` |
| procThalamus (original) | `/vol/brains/raid/procThalamus.py` |
| procEvents (v7) | `/vol/brains/raid/analyze/proc/PyTaskCtrl/v7/procEvents.m` |
| Experiment definition | `.../Bowser_Behavior_AlexRig/Bowser_Behavior_AlexRig/prototype.experiment.mat` |
| Python environment | `source /vol/brains/raid/thalamus_env/bin/activate` |
| Claude working dir | `.../Bowser_Behavior_AlexRig/claude/` |

## AlexRig vs Behave1 Differences
- **Single file**: All data in `behave.*` (no separate `recorder.tha.*`)
- **Single clock**: `remote_time = 0`, use `analog.time` for both fiducial and fiducial_pulse
- **NIDAQ channels**: `Dev1/ai0` (fiducial), `ai1` (photodiode/display), `ai2` (reward)
- **Hand data**: Touchscreen `Node 2` (SERIAL_TOUCH_SCREEN, raw serial coordinates); transform applied later in `procHand.m`
- **Video**: Pre-extracted `.mp4` files (no muxing needed)
- **No fiducial upsample needed** (but 30x applied for compatibility)

## Data Format
- Binary `.dat` files: flat `float32` arrays
- Eye data (`rec0xx.lp.seye.dat`): 2 interleaved float32 channels (H, V) at 1000 Hz, in degrees
- Display data (`rec0xx.display.dat`): float32 at 30000 Hz (30x upsampled from 1000 Hz NIDAQ)
- Events in `.Events.mat`: timestamps in ms
- Each recording day has multiple recs (e.g., `001` through `007`)

## Processing Pipeline Order
1. `procThalamus_indie.py` — extract raw signals from binary behave files
2. `procEvents.m` (v7) — event extraction and clock alignment
3. `procEye.m` — eye signal processing (depends on Events + w_alignment.mat)
4. `procSaccade.m` — saccade detection (depends on procEye)
5. `procHand.m` — hand/touch data processing (depends on Events)
6. `procReach.m` — reach detection (depends on Events)
7. `saveTrials.m` — aggregate into trial structure

## Known Fixes Applied
- **procEvents v7**: Single-clock identity alignment when `ev_times_ros ≈ ev_times_local` (sets `simhead_weights = [0, 1]`)
- **procEvents v7**: `Fs_rec` loaded from experiment definition (not recorder_meta.mat)
- **procThalamus_indie.py**: Fiducial uses `analog.time` (not `remote_time`), hand data from Node 2 (raw), 30x upsample on fiducial and display channels; touch transform lookup filters `Source == 'Node 2'` to skip vestigial `Touch Screen` node
- **procThalamus_indie.py hand output**: Saves `serialhnd.mat` (timestamps + X, Y) to `bag/mat/`; NOT a `.hnd.dat` flat binary — that is written by `procHand.m`
- **procHand.m (AlexRig)**: Reads `serialhnd.mat`, applies `w_alignment.mat` clock correction, interpolates to 1ms grid (`interp1(...,'previous')`), applies transform M to mm then degrees (400mm eye-screen dist); `notouch_val=[0;0]` for serial touch; saves `.hnd.dat` (raw interpolated) and `.scaledhnd.dat` (degrees)

## Session Log
- See `claude_250212_procThalamus.md` for the full debug log from the initial session
