---
name: analyze-effectors
description: Analyze eye and hand effector data for Bowser AlexRig sessions. Use when the user wants to visualize eye traces, hand reaches, saccade detection, or combined effector summaries for specific recording days/recs.
argument-hint: "<day> [rec] [--eye-only|--hand-only] [--trials 1-10]"
---

# Effector Analysis Skill

You are generating analysis scripts (Python + MATLAB) for eye and hand effector data from the Bowser AlexRig behavioral neuroscience setup, then running them to produce figures.

## Instructions

1. **Parse arguments**: Extract the day (YYMMDD), rec number(s), and any flags from `$ARGUMENTS`.
   - Day is required (e.g., `260212`)
   - Rec defaults to all available recs if not specified
   - `--eye-only` or `--hand-only` restricts analysis
   - `--trials N-M` restricts to specific trial range

2. **Verify data exists** before generating scripts:
   - Day directory: `/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/<day>/`
   - Eye data: `rec00X.lp.seye.dat` (2-channel float32, 1000 Hz, H/V in degrees)
   - Hand data: `rec00X.scaledhnd.dat` (2-channel float32, 1000 Hz, X/Y in degrees, -100 = no touch)
   - Events: `rec00X.Events.mat` (timestamps in ms)

3. **Generate BOTH Python and MATLAB scripts** in the effectors directory:
   - `/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/effectors/analyze_effectors_<day>_rec<NNN>.py`
   - `/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/effectors/analyze_effectors_<day>_rec<NNN>.m`

4. **Run the Python script** to produce figures, saved to the effectors directory.

5. **Report** a summary of findings (trial counts, success rates, effector statistics).

## Data Format Reference

### Eye Data (`rec00X.lp.seye.dat`)
- Flat float32 array, 2 interleaved channels: H (horizontal), V (vertical)
- 1000 Hz sampling rate
- Units: degrees of visual angle
- Load: `data = np.fromfile(path, dtype='float32').reshape(-1, 2)`

### Hand Data (`rec00X.scaledhnd.dat`)
- Flat float32 array, 2 interleaved channels: X, Y
- 1000 Hz sampling rate
- Units: degrees of visual angle; `-100` marks non-touch periods
- Load: `data = np.fromfile(path, dtype='float32').reshape(-1, 2)`

### Events (`rec00X.Events.mat`)
- Load with `scipy.io.loadmat` (or `hdf5storage` if v7.3)
- Key fields (all in ms):
  - Timing: `StartTrial`, `StartAq`, `TargsOn`, `Go`, `TargAq`, `End`
  - Eye: `SaccStart`, `SaccStop`, `EyeTargetLocation` [N x 2]
  - Hand: `ReachStart`, `ReachStop`, `HandTargetLocation` [N x 2]
  - Task: `PyTaskType`, `Success`, `Trial`
  - Target layout: `TargetValues` (cell, one per trial), `TargSeq` (cell, one per trial)

### TargSeq — Target Appearance Sequence

`Events.TargSeq` is a cell array (one cell per trial). Each cell contains a struct array
with one entry per "appearance step" — i.e., each moment targets became visible on screen.

Fields per step:

| Field | Type | Description |
|---|---|---|
| `targ_ids` | `[1×n]` int | 1-based indices into `TargetValues` for targets appearing together |
| `event` | string | Which task event triggered this appearance: `'start_on'`, `'targs_on'`, or `'targ2_on'` |
| `time_ms` | scalar | Timestamp in ms (recorder timebase) |
| `colors` | `{1×n}` cell | Color value per target from `used_values` (e.g. RGB array or string); `[]` if not stored |
targ_ids is indexed equivalently to TargetValues, which is a variable in both the Events, Trials, and AllTrials structures. 
Important information in TargetValues: color, location, size, acceptance window (AW)


**How appearance steps map to task structure:**

| Task family | Step 1 (`start_on`) | Step 2 (`targs_on`) | Step 3 (`targ2_on`) |
|---|---|---|---|
| `simple_*` | all targets | — | — |
| `delayed_*`, `delayed_reach_and_saccade` | fixation target(s) | peripheral target(s) | — |
| `doublestep_*`, `gaze_anchoring*` | fixation target(s) | first peripheral | second peripheral |

**Effector identification:** `TargSeq` does not encode effector directly. Use `colors` as a
hint — in many sessions the reach target and saccade target have distinct colors assigned
in the task config. Cross-reference with `PyTaskType` and `Events.Saccade` / `Events.Reach`
flags for a definitive determination.

**Loading in Python:**
```python
import scipy.io, numpy as np
mat  = scipy.io.loadmat(path, squeeze_me=True, struct_as_record=False)
E    = mat['Events']
# TargSeq for trial t (0-based):
seq  = E.TargSeq[t]          # struct array, length = number of appearance steps
step = seq[0]                 # first step (start_on)
ids  = np.atleast_1d(step.targ_ids)   # 1-based indices into TargetValues
t_ms = float(step.time_ms)
cols = step.colors            # cell/list of color values
```

**Loading in MATLAB:**
```matlab
load('recXXX.Events.mat', 'Events');
seq  = Events.TargSeq{t};    % struct array for trial t
step = seq(1);               % first appearance step
ids  = step.targ_ids;        % 1-based indices into Events.TargetValues{t}
t_ms = step.time_ms;
cols = step.colors;          % cell of color values
targ = Events.TargetValues{t}(ids(1));  % e.g. targ.angle, targ.radius, targ.name
```

## Script Requirements

### Python
- Use `matplotlib.use('Agg')` (no display server)
- Activate env: `source /vol/brains/raid/thalamus_env/bin/activate`
- Use `scipy.io.loadmat` for Events
- Save figures as PNG to the effectors directory

### MATLAB
- MATLAB figures must be visible — do **not** use `figure('Visible', 'off')`
- Use `saveas(fig, 'path.png')` or `print('-dpng', 'path.png')`
- Use `addpath('/vol/brains/raid/analyze/load')` for helper functions
- Can use `loadlpeye(rec_pref, Events, trial, 'Go', [t_start, t_end])` for windowed eye data
- Can use `loadroshnd(rec_pref, Events, trial, 'Go', [t_start, t_end])` for windowed hand data

## Standard Analyses to Include

### Eye Analysis
1. **Eye position trace** — Full-session H and V over time
2. **Trial-aligned eye traces** — Eye position aligned to Go cue, overlaid across trials
3. **Saccade scatter** — Endpoint scatter plot of `EyeTargetLocation` vs actual target positions
4. **Eye velocity profile** — Velocity traces around saccade times (use Savitzky-Golay derivative)

### Hand Analysis
1. **Touch timeline** — Binary touch/no-touch over session (threshold: values != -100)
2. **Trial-aligned hand traces** — Hand X/Y aligned to Go cue
3. **Reach scatter** — Endpoint scatter of `HandTargetLocation` vs target positions
4. **Reach kinematics** — Speed profiles around ReachStart

### Combined
1. **Effector comparison** — Overlay eye saccade and hand reach times per trial
2. **Success by effector** — Success rates broken down by task type and required effector
3. **Latency distributions** — Histograms of saccade RT (SaccStart - Go) and reach RT (ReachStart - Go)

## Figure Layout

Use a multi-panel figure layout. Suggested arrangement:
- Figure 1: Eye overview (4 panels: trace, trial-aligned, scatter, velocity)
- Figure 2: Hand overview (4 panels: timeline, trial-aligned, scatter, kinematics)
- Figure 3: Combined summary (3 panels: comparison, success rates, latency distributions)

Name output files:
- `effectors_<day>_rec<NNN>_eye.png`
- `effectors_<day>_rec<NNN>_hand.png`
- `effectors_<day>_rec<NNN>_combined.png`
