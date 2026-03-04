# simple_saccade_touch_task
PyTaskType: `simple_saccade_touch_task`

## Effectors
- touch: YES (touch_listener assigned)
- gaze: YES (gaze_listener assigned)

## Timing Parameters
| Config Key | Description |
|---|---|
| intertrial_timeout | Blank screen between trials |
| start_timeout | Time to simultaneously acquire touch AND gaze on the target |
| hold_timeout | Required simultaneous hold duration on target |
| hand_blink | Touch lapse tolerance in wait_for_dual_hold |
| eye_blink | Gaze lapse tolerance in wait_for_dual_hold |
| fail_timeout | Penalty period |
| success_timeout | Post-reward period |

## State Machine
| # | State | Events.mat | Display | Behavior | Timer | Success Exit | Fail Conditions |
|---|---|---|---|---|---|---|---|
| 1 | INTERTRIAL | (gap before StartOn) | Blank | No touch (touch_pos.x() > 0) | intertrial_timeout | Timeout with no touch | Any touch detected |
| 2 | START_ON | StartOn | Target ON (primary + dual rect) | Simultaneously touch AND gaze target; not blank | start_timeout | Both acquired | Blank space touched; silent retry on timeout |
| 3 | START_ACQ | StartAq | Target ON | Hold BOTH touch and gaze on target | hold_timeout | Dual hold complete | Touch leaves > hand_blink OR gaze leaves > eye_blink |
| 4 | SUCCESS | End (Success=1) | All off | — | success_timeout | — | — |
| 5 | FAIL | End (Success=0) | All off | — | fail_timeout | — | — |

## Key Structural Notes
- Touch and gaze monitor the SAME target position (unlike simple_touch_and_look which has separate positions)
- Each target has TWO visual rectangles: primary (`color`, at target position) and dual (`dual_color`, shifted right by width)
- No start (fixation) target — all targets are peripheral (`i_targs = [x for x in range(ntargets)]`)
- No TARGS_ON or GO states — simple task
- procEvents: TargsOn = StartOn; Go = NaN
- INTERTRIAL checks for touch: touch during ITI = fail
- START_ON retry: timeout without blank touch → silent retry (no FAIL logged)
- has `failure_mode` list in behav_result (codes: 1=ITI touch, 2=blank touch at START_ON, 3=hand left, 4=gaze left at START_ACQ)

## Behavioral Result Fields
| Field | Description |
|---|---|
| presented_target_ids | List of target indices shown |
| selected_target_id | Index of touched target |
| failure_mode | List of failure code(s) for failed trials |

## Target Config Fields Used
- radius, angle: polar position
- width, height: target size
- window_size: acceptance window (same for both touch and gaze)
- color: primary visual; dual_color: secondary (adjacent) visual
- on_luminance, off_luminance, dual_luminance: luminance scaling
- reward_channel: reward delivery

## Key Analysis Notes
- Subject must co-acquire the same target with both hand and eye simultaneously
- No reach/saccade movement — both effectors go to peripheral target directly
- Task RT = StartAq - StartOn
- TargAq = StartAq in procEvents
- The dual colored rectangle is adjacent to the primary but uses same acceptance window
