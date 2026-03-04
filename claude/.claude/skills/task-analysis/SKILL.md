---
name: task-analysis
description: Analyze and summarize a Bowser AlexRig task implementation. Use when the user wants to understand how a task works, what events are generated, what effectors are monitored, the state machine sequence, or failure modes for any task in the task_controller directory.
argument-hint: "<task_name> [e.g. delayed_reach_task, simple_touch_and_look_task]"
---

# Task Analysis Skill

You are reading and summarizing a behavioral task implementation for the Bowser AlexRig neuroscience experiment. Your goal is to produce a clear, structured description of the task that can guide downstream analysis of behavioral and neural data.

## Task Cache

Pre-analyzed task summaries are stored in:
```
/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/.claude/skills/task-analysis/tasks/<task_name>.md
```

**Always check the cache first.** If a cache file exists for the requested task, read it and use it directly to produce the summary — do not re-read the task source file.

If the cache file does not exist, analyze the source file and then **write a new cache file** before returning the summary. The cache file should be compact (tables + bullet points, no prose) and contain:
- Effectors monitored
- All timing parameter config keys + descriptions
- State machine table (state, Events.mat field, display, behavior, timer, success exit, fail conditions)
- Any special notes about state behavior (e.g. silent retry loops)
- Behavioral result fields
- Choice/forced mode behavior
- Target config fields used
- Key analysis notes (RT definitions, gotchas, etc.)

## Instructions

1. **Check the cache** for `tasks/<task_name>.md` (strip `.py` from argument if present):
   - Cache path: `/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/claude/.claude/skills/task-analysis/tasks/`
   - If found: read cache file → produce summary → done
   - If not found: continue to step 2

2. **Locate the task source file** from `$ARGUMENTS`:
   - Directory: `/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/Thalamus/thalamus/task_controller/`
   - Accept task name with or without `.py` extension
   - If ambiguous, list matching files and ask for clarification

3. **Read the task source file** in full.

4. **Write a cache file** at `tasks/<task_name>.md` using the compact format described above.

5. **Produce a structured summary** following the template below.

---

## Summary Template

Use this exact section structure. Fill in every section; write "N/A" if not applicable.

---

### Task: `<filename>`

#### Overview
One paragraph describing what the subject is required to do from the subject's perspective (not the code's). Use plain language, as if explaining to a collaborator unfamiliar with the code.

#### Effectors Monitored
State which effectors the task tracks. Identify this by looking for handler assignments in the code (e.g. `context.widget.touch_listener`, `context.widget.gaze_listener`).

| Effector | Monitored? | Notes |
|---|---|---|
| Touch (hand) | Yes / No | e.g. touchscreen, acceptance windows |
| Gaze (eye) | Yes / No | e.g. eye tracker, fixation windows |

#### Configurable Timing Parameters
List all timing intervals drawn from `task_config` (found in the `Config` namedtuple or equivalent). These are the knobs an experimenter can adjust.

| Parameter | Config Key | Description |
|---|---|---|
| Intertrial interval | `intertrial_timeout` | Duration of blank screen between trials |
| ... | ... | ... |

#### State Machine

List each state in execution order. For each state:
- **State name**: The name logged via `BehavState=<name>` → recorded in `Events.mat` as `Events.<FieldName>`
- **Display**: What is shown or hidden on screen during this state
- **Required behavior**: What the subject must do
- **Duration / timeout**: Which timing parameter governs this state
- **Exit condition (success)**: What ends the state successfully
- **Failure conditions**: What triggers a fail (immediately exit this state and go to FAIL)

Format as a numbered list of states:

**1. INTERTRIAL**
- **Events.mat field**: `Events.StartTrial` (trial onset; the first `start_on` event of next trial marks its end)
- **Display**: Screen blank; no targets visible
- **Required behavior**: Subject must not touch the screen
- **Duration**: `intertrial_timeout`
- **Exit (success)**: Timeout elapses with no touch
- **Failure**: Touch detected → FAIL

*(continue for each state...)*

#### Behavioral Result Fields (`behav_result`)
Fields written to `context.behav_result` and available in `AllTrials` / `Events` after processing.

| Field | Type | Description |
|---|---|---|
| `presented_target_ids` | list of int | ... |
| `selected_target_id` | int | ... |

#### Event Name → `Events.mat` Field Mapping
The `BehavState=<name>` log strings are parsed by `procEvents.m`. List the mapping here so downstream analysis knows which `Events` field to use.

| BehavState logged | `Events.mat` field | Notes |
|---|---|---|
| `START_ON` | `Events.StartOn` | Start target appears |
| `START_ACQ` | `Events.StartAq` | Subject acquires start target |
| `TARGS_ON` | `Events.TargsOn` | Peripheral target(s) appear |
| `GO` | `Events.Go` | Go cue (start target dims/disappears) |
| `TARGS_ACQ` | `Events.TargAq` | Subject acquires peripheral target |
| `SUCCESS` | `Events.End` (Success=1) | Trial ends in reward |
| `FAIL` | `Events.End` (Success=0) | Trial ends in failure |

*(Include only states actually present in this task. Add any task-specific states not in this default list.)*

#### Failure Modes (Complete List)
Enumerate every condition that causes a trial to fail, in the order they can occur.

| # | When | Condition | Consequence |
|---|---|---|---|
| 1 | INTERTRIAL | Touch detected | Fail timeout, trial restarts |
| ... | ... | ... | ... |

#### Trial Flow Diagram (ASCII)
Draw a compact flow from start to end showing states and branch points.

```
INTERTRIAL ──(no touch)──► START_ON ──(touch start)──► START_ACQ ──(hold baseline)──► ...
     │                         │                            │
  (touch)                  (timeout/                    (release)
     ▼                     blank touch)                     ▼
   FAIL ◄───────────────────────────────────────────────── FAIL
```

#### Notes for Downstream Analysis
Key facts an analyst needs when writing trial-parsing code:

- Which field in `Events.mat` to use for each epoch boundary
- Any special cases (e.g. is_choice mode, blink tolerance window, multiple peripheral targets)
- What `TargetValues` fields are most relevant (e.g. radius, angle, name, color)
- Any quirks or gotchas found in the code

---

## Implementation Notes

### Identifying Effectors
- **Touch**: Look for `context.widget.touch_listener = touch_handler`
- **Gaze**: Look for `context.widget.gaze_listener = gaze_handler`
- Touch acceptance windows: `distance(rect.center(), cursor) < window_size`
- Gaze acceptance windows: similarly, distance from fixation point

### Identifying States
- States are defined as a `State` enum (e.g. `class State(enum.Enum)`)
- Each state is entered by calling `next_state(context, State.X, ...)` which logs `BehavState=X`
- `procEvents.m` parses these logs (case-insensitive) to fill `Events.mat` fields

### Mapping States to Events.mat
- `START_ON` / `start_on` → `Events.StartOn`
- `START_ACQ` / `start_acq` → `Events.StartAq`
- `TARGS_ON` / `targs_on` → `Events.TargsOn`
- `GO` / `go` → `Events.Go`
- `TARGS_ACQ` / `targs_acq` → `Events.TargAq`
- `SUCCESS` / `success` → `Events.End` with `Events.Success = 1`
- `FAIL` / `fail` → `Events.End` with `Events.Success = 0`
- Task-specific states (not in the list above) are logged but may not have a dedicated `Events` field — note these explicitly

### Simple Tasks
- Simple tasks (e.g. `simple_touch_and_look_task`) have no `TARGS_ON` or `GO` states — all targets appear at `START_ON`
- `procEvents.m` handles this: if no `targs_on` event exists, `Events.TargsOn = Events.StartOn`

### Timing and `wait_for` / `wait_for_hold`
- `wait_for(context, condition, timeout)`: waits until condition is true or timeout elapses; returns True if condition met
- `wait_for_hold(context, condition, hold_duration, blink_tolerance)`: waits until condition is continuously true for `hold_duration`, allowing brief lapses up to `blink_tolerance`
- These correspond to the acquisition and hold requirements at each state

### Choice vs. Forced
- If `is_choice = True`: all peripheral targets are shown; subject selects one; `selected_target_id` records which was chosen
- If `is_choice = False`: one peripheral target is randomly selected and shown; `presented_target_ids` has one element

### Task Variants via Acceptance Window Manipulation

Task logic can be modified without changing the code by setting a target's `window_size` unusually large or small. **Always flag this in the "Notes for Downstream Analysis" section** when producing a summary, and check `TargetValues.window_size` in actual session data before drawing conclusions.

**Common variant patterns to watch for:**

| Pattern | What it means | How to detect |
|---|---|---|
| One effector's target has a very large `window_size` | That effector's acquisition condition is effectively always satisfied — the task degenerates to single-effector | window_size >> inter-target distance, or window_size covers the full display |
| A target's `window_size = 0` | That target can never be acquired — effectively disables the associated task branch | window_size near 0 |
| Peripheral target has enormous window | Reach/saccade accuracy requirement is eliminated — subject can move anywhere | window_size much larger than target size |
| Start target has very large window | Subject doesn't need to precisely touch/fixate start — lowers task entry threshold | window_size >> target width/height |
| Target is black / zero luminance | Target is invisible to the subject even though it exists in the task config and the behavioral requirement still applies | `color` = (0,0,0), or `on_luminance` = 0, or `color` scaled by `on_luminance` ≈ black |

**Detecting invisible targets:**
A target is effectively invisible when its rendered color is black. This can happen two ways:
- `color` field is (0, 0, 0) (black RGB)
- `on_luminance` = 0 (scales any color to black: `rendered = luminance * color`)
- Both can combine. Check `TargetValues.color` and `TargetValues.on_luminance` (or `off_luminance` if the target is shown in its dimmed state).

An invisible target that still has a valid acceptance window means the subject must acquire a location they cannot see — this indicates memory-guided behavior, implicit training, or a degenerate task condition. Flag these trials explicitly in analysis.

**Known instances:**
- `simple_touch_and_look_task`: gaze target `window_size` may be set very large → subject only needs to touch the touch target; gaze requirement is effectively removed. Treat as a simple touch hold task for analysis.

When summarizing a task, remind the analyst to verify `TargetValues.window_size`, `TargetValues.color`, and `TargetValues.on_luminance` per session before assuming standard task logic applies.
