# delayed_saccade_touch_task
PyTaskType: `delayed_saccade_touch`

## Effectors
- touch: YES (touch_listener; monitors start target and blank space)
- gaze: YES (gaze_listener; monitors start target and peripheral target)

## Timing Parameters
| Config Key | Description |
|---|---|
| intertrial_timeout | Blank screen; touch = fail |
| start_timeout | Time to simultaneously acquire touch AND gaze on start target |
| baseline_timeout | Hold both touch and gaze on start |
| cue_timeout | Hold both on start while peripheral visible |
| saccade_timeout | Time for gaze to reach peripheral (hand STAYS on start) |
| hold_timeout | Hold hand on start AND gaze on peripheral |
| hand_blink | Touch lapse tolerance |
| eye_blink | Gaze lapse tolerance |
| fail_timeout | Penalty period |
| success_timeout | Post-reward period |

## State Machine
| # | State | Events.mat | Display | Behavior | Timer | Success Exit | Fail Conditions |
|---|---|---|---|---|---|---|---|
| 1 | INTERTRIAL | (gap before StartOn) | Blank | No touch | intertrial_timeout | Timeout with no touch | Any touch |
| 2 | START_ON | StartOn | Start (primary + dual rect) ON | Touch AND fixate start; not blank | start_timeout | Both acquired | Blank touch → fail; timeout → silent retry |
| 3 | START_ACQ | StartAq | Start ON | Dual hold: touch AND gaze on start | baseline_timeout | Dual hold complete | Touch leaves > hand_blink OR gaze leaves > eye_blink |
| 4 | TARGS_ON | TargsOn | Start ON + peripheral ON | Dual hold: touch AND gaze on start | cue_timeout | Dual hold complete | Touch leaves > hand_blink OR gaze leaves > eye_blink |
| 5 | GO | Go | Start dual rect OFF; peripheral ON | GAZE saccades to peripheral; HAND stays on start | saccade_timeout | Gaze on peripheral AND hand on start | Timeout; hand leaves start before gaze reaches periph |
| 6 | TARGS_ACQ | TargAq | Start (primary) ON; peripheral ON | Hold: HAND on start + GAZE on peripheral | hold_timeout | Dual hold complete | Hand leaves start > hand_blink OR gaze leaves periph > eye_blink |
| 7 | SUCCESS | End (Success=1) | All off | — | success_timeout | — | — |
| 8 | FAIL | End (Success=0) | All off | — | fail_timeout | — | — |

## Key Structural / Behavioral Distinction
**This is a GAZE-moves, HAND-holds task:**
- START through TARGS_ON: both hand and gaze on start target
- GO: ONLY the gaze moves to the peripheral; the hand STAYS on the start target
- TARGS_ACQ: hand on start AND gaze on peripheral (spatial dissociation)
- The "dual rect" for the start target disappears at GO (show_start_dual_target = False)
- At GO: condition is `presented_targ_gazed or not start_target_touched` — exits if gaze reaches periph OR if hand leaves (hand leaving = fail)
- TARGS_ACQ: `wait_for_dual_hold(hand: start_target_touched, gaze: presented_targ_gazed)`

## Target Display Details
- Start target has TWO visual rectangles: primary (`color`) and dual (`dual_color`, adjacent shifted right)
- The dual rect disappears at GO as the go cue
- Peripheral target: single rectangle

## failure_mode codes (behav_result)
| Code | Condition |
|---|---|
| 1 | Touch during ITI |
| 2 | Blank space touched during START_ON |
| 3 | Hand left start during START_ACQ (baseline) |
| 4 | Gaze left start during START_ACQ |
| 5 | Hand left start during TARGS_ON (cue) |
| 6 | Gaze left start during TARGS_ON |
| 7 | Hand left start before gaze reached peripheral (GO) |
| 8 | Gaze did not reach peripheral in time (GO timeout) |
| 9 | Gaze left peripheral during TARGS_ACQ hold |
| 10 | Hand left start during TARGS_ACQ hold |
| 11 | Incomplete dual hold (catchall) |

## Behavioral Result Fields
| Field | Description |
|---|---|
| presented_target_ids | List of peripheral target indices shown |
| selected_target_id | Index of peripheral target gazed (last_gazed_target at GO exit) |
| failure_mode | List of failure code(s) for failed trials |

## Target Config Fields Used
- is_fixation: marks start target
- radius, angle: polar position
- window_size: acceptance window (shared for touch and gaze)
- color, dual_color: primary and secondary visual appearance
- on_luminance, off_luminance, dual_luminance: luminance scaling

## Key Analysis Notes
- Saccade RT = TargAq - Go (time for gaze to reach peripheral)
- Hand should remain on start target throughout trial — no reach movement
- Events.Go = start of saccade epoch; Events.TargAq = gaze on peripheral
- Start target spatial location = hand position throughout trial
- Peripheral target location = gaze endpoint
