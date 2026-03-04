# delayed_reach_and_saccade_task
PyTaskType: `delayed_reach_and_saccade`

## Effectors
- touch: YES (touch_listener; monitors start target, peripheral target, blank space)
- gaze: YES (gaze_listener; monitors start target and peripheral target)

## Timing Parameters
| Config Key | Description |
|---|---|
| intertrial_timeout | Blank screen; touch = fail |
| start_timeout | Time to simultaneously acquire touch AND gaze on start target |
| baseline_timeout | Hold both touch and gaze on start |
| cue_timeout | Hold both on start while peripheral visible |
| reach_timeout | Time for BOTH reach AND saccade to reach peripheral |
| hold_timeout | Hold both hand and gaze on peripheral |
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
| 4 | TARGS_ON | TargsOn | Start ON + peripheral (primary + dual) ON | Dual hold: touch AND gaze on start | cue_timeout | Dual hold complete | Touch leaves > hand_blink OR gaze leaves > eye_blink |
| 5 | GO | Go | Start DIMMED; peripheral ON | BOTH reach AND saccade to peripheral; not blank | reach_timeout | Both hand AND gaze on peripheral | Timeout; blank touch |
| 6 | TARGS_ACQ | TargAq | Start dimmed; peripheral ON | Hold BOTH hand AND gaze on peripheral | hold_timeout | Dual hold complete | Hand leaves > hand_blink OR gaze leaves > eye_blink |
| 7 | SUCCESS | End (Success=1) | All off | — | success_timeout | — | — |
| 8 | FAIL | End (Success=0) | All off | — | fail_timeout | — | — |

## Key Structural / Behavioral Distinction
**This is a REACH-AND-SACCADE task — both effectors move to the SAME peripheral target:**
- START through TARGS_ON: both hand and gaze on start target
- GO: BOTH hand and eye must move to the SAME peripheral target simultaneously (or near-simultaneously within reach_timeout)
- TARGS_ACQ: both hand AND gaze hold on peripheral
- At GO: condition is `presented_targ_touched and presented_targ_gazed or blank_space_touched`
  - Both effectors must reach the target; blank touch = fail
- TARGS_ACQ: `wait_for_dual_hold(hand: presented_targ_touched, gaze: presented_targ_gazed)`

## Contrast with delayed_saccade_touch
| Feature | delayed_saccade_touch | delayed_reach_and_saccade |
|---|---|---|
| GO effector | Gaze only (hand stays on start) | Both hand AND gaze move |
| TARGS_ACQ | Hand on start, gaze on periph | Both on periph |
| Target | Gaze endpoint only | Both effectors' endpoint |

## Target Display Details
- Start target: primary rect (`color`) + dual rect (`dual_color`, adjacent shifted right); dual disappears at GO (`dim_start_target = True`)
- Peripheral target: primary rect + dual rect (`show_presented_dual_target`) — both visible from TARGS_ON through TARGS_ACQ
- Note: `dim_start_target=True` at GO (unlike delayed_saccade_touch which sets `show_start_dual_target=False`)

## Behavioral Result Fields
| Field | Description |
|---|---|
| presented_target_ids | List of peripheral target indices shown |
| selected_target_id | Index of peripheral target touched (last_touched_target at GO exit) |

## Target Config Fields Used
- is_fixation: marks start target
- radius, angle: polar position
- window_size: acceptance window (same for touch and gaze)
- color, dual_color: primary and secondary visual appearance
- on_luminance, off_luminance, dual_luminance: luminance scaling
- reward_channel: reward delivery

## Key Analysis Notes
- Both hand and eye must reach the same target location at GO
- Reach/Saccade RT = TargAq - Go (whichever effector reaches the window last since both required)
- Hold = both effectors on peripheral from TargAq to End
- Events.Go = start of movement epoch; Events.TargAq = both effectors acquired
- In practice, saccade typically leads reach (eye faster than hand); TargAq reflects the slower effector (hand)
- selected_target_id is determined by last_touched_target (hand), but gaze must also be on the same target
