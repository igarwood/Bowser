# delayed_saccade_task
PyTaskType: `delayed_saccade`

## Effectors
- touch: PROHIBITED (touch_handler: any touch sets `touched=True`; any touch at any state = fail)
- gaze: YES (gaze_listener; monitors start target and peripheral target)

## Timing Parameters
| Config Key | Description |
|---|---|
| intertrial_timeout | Blank screen; any touch = fail |
| start_timeout | Time to fixate start target |
| baseline_timeout | Required gaze hold on start target |
| cue_timeout | Hold gaze on start while peripheral visible |
| saccade_timeout | Time to saccade to peripheral after go cue |
| hold_timeout | Required gaze hold on peripheral |
| blink_timeout | Gaze lapse tolerance in wait_for_hold |
| fail_timeout | Penalty period |
| success_timeout | Post-reward period |

## State Machine
| # | State | Events.mat | Display | Behavior | Timer | Success Exit | Fail Conditions |
|---|---|---|---|---|---|---|---|
| 1 | INTERTRIAL | (gap before StartOn) | Blank | No touch; no gaze required | intertrial_timeout | Timeout with no touch | Any touch detected |
| 2 | START_ON | StartOn | Start target ON | Fixate start target; no touch | start_timeout | Gaze on start AND no touch | Any touch → fail; timeout → silent retry |
| 3 | START_ACQ | StartAq | Start target ON | Hold gaze on start; no touch | baseline_timeout | Hold complete | Gaze leaves > blink_timeout; any touch |
| 4 | TARGS_ON | TargsOn | Start ON + peripheral ON | Hold gaze on start; no touch | cue_timeout | Hold complete | Gaze leaves > blink_timeout; any touch |
| 5 | GO | Go | Start DIMMED; peripheral ON | Saccade to peripheral; no touch | saccade_timeout | Gaze on peripheral AND no touch | Timeout; any touch |
| 6 | TARGS_ACQ | TargAq | Start dimmed; peripheral ON | Hold gaze on peripheral; no touch | hold_timeout | Hold complete | Gaze leaves > blink_timeout; any touch |
| 7 | SUCCESS | End (Success=1) | All off | — | success_timeout | — | — |
| 8 | FAIL | End (Success=0) | All off | — | fail_timeout | — | — |

## Key Structural Notes
- GAZE-ONLY task — touch is completely prohibited throughout (any touch = immediate fail)
- touch_handler: fires on any touch with cursor.x() >= 0 → sets `touched = True`
- START_ON: fail if touch; also fails if `touched` was set before (not reset between loops!)
  - Actually: touch during START_ON → `acquired = True` (condition: `start_target_acquired or touched`), then `if touched: fail`
  - Timeout without touch → silent retry (break only on `acquired and not touched`)
- START_ACQ uses `context.any(wait_for_hold(...), context.until(lambda: touched))` — touch cuts short the hold
- `touched` is a simple boolean that is NEVER reset, so once set, the trial fails immediately
- Start target identification: `is_fixation` flag; default index 0
- procEvents: uses `saccade_timeout` where delayed_reach uses `reach_timeout` (same Events field: Go → TargAq window)

## Behavioral Result Fields
| Field | Description |
|---|---|
| presented_target_ids | List of peripheral target indices shown |
| selected_target_id | Index of peripheral target gazed (set at GO exit) |

## Choice Mode
- is_choice=False: one peripheral randomly selected
- is_choice=True: all peripherals shown; gaze to any

## Target Config Fields Used
- is_fixation: marks start/fixation target (default index 0)
- radius, angle: polar position
- window_size: acceptance window (same for touch and gaze, but only gaze matters behaviorally)
- color, on_luminance, off_luminance: appearance

## Key Analysis Notes
- Saccade RT = TargAq - Go
- Hold duration = End - TargAq (successful trials)
- Any trial with touch data in the hand signal during task states is an artifact — touch should not occur
- `touched` flag is never reset within a trial — once set any subsequent state also fails
- Structurally identical to delayed_reach except effector is gaze and touch is forbidden
