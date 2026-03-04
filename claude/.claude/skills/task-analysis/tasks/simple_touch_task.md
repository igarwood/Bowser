# simple_touch_task
PyTaskType: `simple_touch_task`

## Effectors
- touch: YES (touch_listener assigned; circular acceptance windows)
- gaze: NO

## Timing Parameters
| Config Key | Description |
|---|---|
| intertrial_timeout | Blank screen between trials (no touch check — no fail during ITI) |
| start_timeout | Time to acquire the presented target |
| hold_timeout | Required hold duration on presented target |
| blink_timeout | Lapse tolerance in wait_for_hold |
| fail_timeout | Penalty period after failure |
| success_timeout | Post-reward period |

## State Machine
| # | State | Events.mat | Display | Behavior | Timer | Success Exit | Fail Conditions |
|---|---|---|---|---|---|---|---|
| 1 | INTERTRIAL | (gap before StartOn) | Blank | — (no touch check) | intertrial_timeout | Timeout elapses | None (no fail in ITI) |
| 2 | START_ON | StartOn | Presented target ON | Touch presented target | start_timeout | Target acquired AND no blank touch | Blank space touched; silent retry on timeout |
| 3 | START_ACQ | StartAq | Presented target ON | Hold target | hold_timeout | Hold complete | Release > blink_timeout |
| 4 | SUCCESS | End (Success=1) | All off | — | success_timeout | — | — |
| 5 | FAIL | End (Success=0) | All off | — | fail_timeout | — | — |

## Key Structural Notes
- NO start (fixation) target — all targets are peripheral; `i_periph_targs = [x for x in range(ntargets)]`
- NO is_fixation concept used
- No TARGS_ON or GO states — simple single-step task
- procEvents: TargsOn = StartOn (no separate targs_on); Go = NaN
- INTERTRIAL has no touch detection — subject can touch freely during ITI
- START_ON retry: timeout without blank touch → silent retry (no FAIL logged)

## Behavioral Result Fields
| Field | Description |
|---|---|
| presented_target_ids | List of target indices shown this trial |
| selected_target_id | Index of target touched (set at START_ACQ entry) |

## Choice Mode
- is_choice=False: one target randomly selected; presented_target_ids has 1 entry
- is_choice=True: all targets shown; subject picks

## Target Config Fields Used
- radius, angle: polar position
- width, height: target size
- window_size: acceptance window radius
- color, on_luminance, off_luminance: appearance
- reward_channel: reward delivery

## Key Analysis Notes
- No baseline period — subject touches target directly (StartAq ≈ StartOn + reaction time)
- TargAq = StartAq in procEvents (no separate go/reach sequence)
- Task RT = StartAq - StartOn
