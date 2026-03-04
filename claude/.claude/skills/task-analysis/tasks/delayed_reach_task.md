# delayed_reach_task

## Effectors
- touch: YES (touch_listener assigned; circular acceptance windows per target)
- gaze: NO

## Timing Parameters
| Config Key | Description |
|---|---|
| intertrial_timeout | Blank screen; touch forbidden |
| start_timeout | Time to acquire start target |
| baseline_timeout | Hold start target before peripheral appears |
| cue_timeout | Hold start target while peripheral is visible |
| reach_timeout | Time to reach peripheral after go cue |
| hold_timeout | Hold peripheral target |
| blink_timeout | Lapse tolerance in wait_for_hold |
| fail_timeout | Penalty period after failure |
| success_timeout | Post-reward display period |

## State Machine
| # | State | Events.mat | Display | Behavior | Timer | Success Exit | Fail Conditions |
|---|---|---|---|---|---|---|---|
| 1 | INTERTRIAL | (gap before StartOn) | Blank | No touch | intertrial_timeout | Timeout with no touch | Touch detected |
| 2 | START_ON | StartOn | Start target ON | Touch start target | start_timeout | Start acquired | Blank screen touched; silent retry on timeout |
| 3 | START_ACQ | StartAq | Start target ON | Hold start target | baseline_timeout | Hold complete | Release > blink_timeout |
| 4 | TARGS_ON | TargsOn | Start ON + peripheral(s) ON | Hold start target | cue_timeout | Hold complete | Release > blink_timeout |
| 5 | GO | Go | Start DIMMED; peripheral(s) ON | Reach to peripheral | reach_timeout | Peripheral acquired | Timeout; blank touch |
| 6 | TARGS_ACQ | TargAq | Start dimmed; peripheral(s) ON | Hold peripheral | hold_timeout | Hold complete | Not in window at entry; release > blink_timeout |
| 7 | SUCCESS | End (Success=1) | All off | — | success_timeout | — | — |
| 8 | FAIL | End (Success=0) | All off | — | fail_timeout | — | — |

## Notes on START_ON retry
Timeout at START_ON without blank touch → silent retry (loop back to INTERTRIAL, no FAIL logged).

## Behavioral Result Fields
| Field | Description |
|---|---|
| presented_target_ids | List of peripheral target indices shown (1 in forced, all in choice) |
| selected_target_id | Index of peripheral target touched (set on reach acquisition) |

## Choice Mode
- is_choice=False: one peripheral randomly selected; presented_target_ids has 1 entry
- is_choice=True: all peripherals shown; subject picks; selected_target_id records choice

## Target Config Fields Used
- is_fixation: marks start target (defaults to index 0 if none set)
- radius, angle: polar position
- width, height: target size (degrees)
- window_size: acceptance window radius (degrees)
- color, on_luminance, off_luminance: appearance
- reward_channel: which channel gets reward pulse

## Key Analysis Notes
- Reach RT = TargAq - Go
- Hold duration ≈ hold_timeout for successful trials (End - TargAq)
- blink_timeout allows brief hand lifts during hold without failing
- blank_space_touched flag resets at INTERTRIAL start and before GO
- Reward on reward_channel of selected_target
