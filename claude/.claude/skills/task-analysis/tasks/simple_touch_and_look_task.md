# simple_touch_and_look_task
PyTaskType: `simple_touch_and_look_task`

## Effectors
- touch: YES (touch_listener assigned)
- gaze: YES (gaze_listener assigned)

## Timing Parameters
| Config Key | Description |
|---|---|
| intertrial_timeout | Blank screen between trials (no touch check) |
| start_timeout | Time to simultaneously acquire touch AND gaze targets |
| baseline_timeout | Required simultaneous hold on both targets |
| hand_blink | Touch lapse tolerance in wait_for_dual_hold |
| eye_blink | Gaze lapse tolerance in wait_for_dual_hold |
| fail_timeout | Penalty period |
| success_timeout | Post-reward period |

## State Machine
| # | State | Events.mat | Display | Behavior | Timer | Success Exit | Fail Conditions |
|---|---|---|---|---|---|---|---|
| 1 | INTERTRIAL | (gap before StartOn) | Blank | — (no touch check) | intertrial_timeout | Timeout elapses | None |
| 2 | START_ON | StartOn | Touch target ON + Gaze target ON | Simultaneously touch touch-target AND fixate gaze-target | start_timeout | Both acquired | Timeout → silent retry |
| 3 | START_ACQ | StartAq | Both targets ON | Hold both simultaneously for baseline_timeout | baseline_timeout | Dual hold complete | Touch leaves > hand_blink OR gaze leaves > eye_blink |
| 4 | SUCCESS | End (Success=1) | All off | — | success_timeout | — | — |
| 5 | FAIL | End (Success=0) | All off | — | fail_timeout | — | — |

## Key Structural Notes
- This task has SEPARATE touch and gaze targets at DIFFERENT positions (unlike other tasks where effectors go to same target)
- Target config uses `target_type` (fixation/peripheral) and `target_effector` (touch/gaze) to define role
- Touch fixation target: `target_type=='fixation' and target_effector=='touch'`
- Gaze fixation target: `target_type=='fixation' and target_effector=='gaze'`
- If no fixation target defined for an effector, defaults to index 0
- Uses `wait_for_dual_hold` for baseline hold
- No TARGS_ON or GO — simple task; both targets appear at START_ON and stay
- procEvents: TargsOn = StartOn; Go = NaN
- INTERTRIAL has no touch check (safe to touch during ITI)
- Comment in file: "this task is designed to have different touch and look targets. It is NOT the analog to delayed_reach_and_saccade, where every reach target must also be gazed"

## Behavioral Result Fields
| Field | Description |
|---|---|
| touch_target_id | Index of the touch fixation target |
| gaze_target_id | Index of the gaze fixation target |
| selected_target_id | Index of the touch target (last_touched_target at START_ACQ entry) |

## Target Config Fields Used
- target_type: 'fixation' marks the start target for each effector
- target_effector: 'touch' or 'gaze'
- radius, angle: polar position (touch and gaze targets at different locations)
- window_size: acceptance window

## Key Analysis Notes
- Touch and gaze targets are at separate spatial locations — this is an important structural difference from all other tasks
- Both effectors must be acquired and held simultaneously
- No reach/saccade movement — subject holds both targets for the full baseline period
- Task RT = StartAq - StartOn (time to co-acquire both targets)
- No selected_target in the traditional sense — just the fixation touch target

## Known Task Variant: Large Acceptance Window on Gaze Target
The gaze (look) target's `window_size` may be set very large — large enough to cover the touch target's location or the full screen. In this variant:
- The gaze condition (`start_target_gazed`) is effectively always satisfied once the subject is anywhere near the screen
- The task degenerates into a touch-only task: subject only needs to touch and hold the touch target
- The gaze target is still displayed but the subject can ignore it behaviorally
- **How to detect**: check `TargetValues` for the gaze target's `window_size`; if it is much larger than the touch target's window or the inter-target distance, this variant is likely in effect
- **Analysis implication**: do not interpret gaze data as a behavioral requirement for these trials; treat as a simple touch hold task
