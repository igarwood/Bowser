# Bowser AlexRig — Task Type Summary

Last updated: 2026-02-24

---

## Quick Reference

| Task | Touch | Gaze | Start Target | Peripheral | States | Key Feature |
|---|---|---|---|---|---|---|
| `simple_touch_task` | YES | no | no | YES | ITI → StartOn → StartAq | Touch target directly; no fixation required |
| `simple_saccade_touch_task` | YES | YES | no | YES | ITI → StartOn → StartAq | Co-acquire same target with both hand+eye |
| `simple_touch_and_look_task` | YES | YES | YES (separate) | no | ITI → StartOn → StartAq | Touch one target, look at another (different positions) |
| `delayed_reach_task` | YES | no | YES | YES | ITI → StartOn → StartAq → TargsOn → Go → TargAq | Hand reaches peripheral after delay |
| `delayed_saccade_task` | PROHIBITED | YES | YES | YES | ITI → StartOn → StartAq → TargsOn → Go → TargAq | Eye saccades to peripheral; any touch = fail |
| `delayed_saccade_touch_task` | YES | YES | YES | YES | ITI → StartOn → StartAq → TargsOn → Go → TargAq | Gaze moves to peripheral; hand STAYS on start |
| `delayed_reach_and_saccade_task` | YES | YES | YES | YES | ITI → StartOn → StartAq → TargsOn → Go → TargAq | BOTH hand and eye move to same peripheral |

---

## Events.mat Mapping

| Task | TargsOn | Go | TargAq | Notes |
|---|---|---|---|---|
| `simple_touch_task` | = StartOn | NaN | = StartAq | No delay/go epoch |
| `simple_saccade_touch_task` | = StartOn | NaN | = StartAq | No delay/go epoch |
| `simple_touch_and_look_task` | = StartOn | NaN | = StartAq | No delay/go epoch |
| `delayed_reach_task` | distinct | distinct | distinct | Full 8-state sequence |
| `delayed_saccade_task` | distinct | distinct | distinct | Full 8-state sequence |
| `delayed_saccade_touch_task` | distinct | distinct | distinct | Full 8-state sequence |
| `delayed_reach_and_saccade_task` | distinct | distinct | distinct | Full 8-state sequence |

---

## RT Definitions

| Task | RT Formula | What it measures |
|---|---|---|
| `simple_touch_task` | StartAq − StartOn | Time to touch target |
| `simple_saccade_touch_task` | StartAq − StartOn | Time to co-acquire target (hand+eye) |
| `simple_touch_and_look_task` | StartAq − StartOn | Time to co-acquire both targets simultaneously |
| `delayed_reach_task` | TargAq − Go | Reach RT after go cue |
| `delayed_saccade_task` | TargAq − Go | Saccade RT after go cue |
| `delayed_saccade_touch_task` | TargAq − Go | Saccade RT (hand stays on start) |
| `delayed_reach_and_saccade_task` | TargAq − Go | Slower of reach/saccade (both required) |

---

## Task Descriptions

### `simple_touch_task`
Touch-only task. A single peripheral target appears; subject touches and holds it. No fixation required. No baseline/delay epoch. ITI has no touch monitoring (free to touch). Start timeout retries silently.

**Effectors:** touch only
**Key params:** `start_timeout`, `hold_timeout`, `blink_timeout`
**behav_results:** `presented_target_ids`, `selected_target_id`

---

### `simple_saccade_touch_task`
Both hand and eye must co-acquire the **same** peripheral target. No start/fixation target — target is peripheral. Subject must simultaneously touch and fixate the same location. ITI monitors for touch (touch = fail). Target has dual-rect display (primary + adjacent colored rect). Has `failure_mode` codes.

**Effectors:** touch + gaze (same target)
**Key params:** `start_timeout`, `hold_timeout`, `hand_blink`, `eye_blink`
**behav_results:** `presented_target_ids`, `selected_target_id`, `failure_mode`

---

### `simple_touch_and_look_task`
Touch and gaze targets are at **different spatial positions**. Subject must simultaneously touch the touch-target and fixate the gaze-target and hold both. Both targets appear at StartOn. No GO epoch.

**Important variant:** If the gaze target's `window_size` is very large (covering the whole screen), the gaze requirement is effectively eliminated and this degenerates into a simple touch-hold task.

**Effectors:** touch + gaze (separate targets)
**Key params:** `start_timeout`, `baseline_timeout`, `hand_blink`, `eye_blink`
**behav_results:** `touch_target_id`, `gaze_target_id`, `selected_target_id`

---

### `delayed_reach_task`
Canonical delayed-reach task. Subject touches and holds a start (fixation) target, then a peripheral appears (TargsOn), then go cue (start dims), then subject reaches to peripheral and holds. Touch-only; no gaze monitoring. Choice mode available.

**Effectors:** touch only
**Key params:** `baseline_timeout`, `cue_timeout`, `reach_timeout`, `hold_timeout`, `blink_timeout`
**behav_results:** `presented_target_ids`, `selected_target_id`

---

### `delayed_saccade_task`
Structurally identical to `delayed_reach_task` but uses gaze instead of touch. **Any touch at any point = immediate fail** (`touched` flag, never reset). Subject fixates start target, peripheral appears, go cue (start dims), subject saccades to peripheral.

**Effectors:** gaze only (touch PROHIBITED)
**Key params:** `baseline_timeout`, `cue_timeout`, `saccade_timeout`, `hold_timeout`, `blink_timeout`
**behav_results:** `presented_target_ids`, `selected_target_id`

---

### `delayed_saccade_touch_task`
**Gaze-moves, hand-holds task.** Both hand and gaze start on start target and hold through delay. At GO: **only gaze** moves to peripheral; **hand stays on start**. TARGS_ACQ holds hand on start + gaze on peripheral (spatial dissociation). Start target has dual-rect display; dual rect disappears at GO as go cue. Has detailed `failure_mode` codes (11 codes).

**Effectors:** touch + gaze (diverge at GO: hand stays, eye moves)
**Key params:** `baseline_timeout`, `cue_timeout`, `saccade_timeout`, `hold_timeout`, `hand_blink`, `eye_blink`
**behav_results:** `presented_target_ids`, `selected_target_id`, `failure_mode`

---

### `delayed_reach_and_saccade_task`
**Both-effectors-move task.** Both hand and gaze hold start through delay. At GO: **both** hand and eye must move to the **same** peripheral target. Both hold on peripheral at TARGS_ACQ. Both start and peripheral targets have dual-rect display. TargAq reflects the slower effector (typically hand; eye leads in practice).

**Effectors:** touch + gaze (both move to same peripheral)
**Key params:** `baseline_timeout`, `cue_timeout`, `reach_timeout`, `hold_timeout`, `hand_blink`, `eye_blink`
**behav_results:** `presented_target_ids`, `selected_target_id`

---

## Key Structural Distinctions

### Simple vs Delayed
- **Simple tasks** (3 states): target appears → acquire → hold. No fixation, no delay, no go cue. `Go = NaN`, `TargsOn = StartOn`.
- **Delayed tasks** (8 states): fixation → baseline hold → cue → go → reach/saccade → hold. Full sequence with distinct Events timestamps.

### What moves at GO
| Task | What moves |
|---|---|
| `delayed_reach_task` | Hand only |
| `delayed_saccade_task` | Eye only |
| `delayed_saccade_touch_task` | Eye only (hand stays on start) |
| `delayed_reach_and_saccade_task` | Both hand and eye (to same target) |

### Touch during ITI
| Task | Touch in ITI? |
|---|---|
| `simple_touch_task` | Allowed (no check) |
| `simple_touch_and_look_task` | Allowed (no check) |
| `simple_saccade_touch_task` | Fail |
| All delayed tasks | Fail |
