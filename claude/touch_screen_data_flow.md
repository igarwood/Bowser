# Touch Screen Data Flow — Bowser AlexRig

This document traces how touch position data flows from the physical touchscreen
hardware through Thalamus, procThalamus_indie.py, and procHand.m to produce
`scaledhnd.dat` (visual degrees, centered on canvas, y-up).

---

## 1. Hardware → Thalamus Nodes

### Node 2: SERIAL_TOUCH_SCREEN
- **Source**: ELO serial touchscreen connected via RS-232
- **Rate**: ~50 Hz (event-driven), 19200 baud
- **Output**: raw 16-bit integer X, Y sensor coordinates (nominal range 0–65535)
- **Implementation**: `Thalamus/src/thalamus/serialtouchscreen_node.cpp`

### Node 3: TOUCH_SCREEN *(vestigial)*
- **Source**: `'Touch Picker'` — a Thalamus calibration UI tool, **not** Node 2
- **Operation**: applies its own 3×3 affine `Transform` matrix to whatever its Source outputs
- **Output**: transformed coordinates (coordinate space depends on Transform + Source)
- **Status**: vestigial; was likely the original calibrated node before Node 22 was added
- **Implementation**: `Thalamus/src/touchscreen_node.cpp`

### Node 22: TOUCH_SCREEN *(correct, active)*
- **Source**: `'Node 2'` — the SERIAL_TOUCH_SCREEN
- **Operation**: applies a 3×3 affine `Transform` matrix: `raw (0–65535) → global monitor pixels`
- **Output**: global monitor pixel coordinates (px_global, py_global)
- **Used for**: touch_tform extraction in procThalamus_indie.py (line 481)
- **Implementation**: `Thalamus/src/touchscreen_node.cpp`

---

## 2. Live Task Path (during recording)

```
Node 2 (raw serial)
    → Node 22 (Transform → global monitor px)
        → canvas.py on_ros_touch()
            → mapFromGlobal(QPoint(x, y))   ← converts global → widget-local px
                → task logic (compares to target positions in degrees)
```

**canvas.py** (`Thalamus/thalamus/task_controller/canvas.py`):
```python
def on_ros_touch(self, x, y):
    local_pt = self.mapFromGlobal(QPoint(int(x), int(y)))
    # delivers local_pt to task touch_listener callback
```

> **OPEN QUESTION**: Does canvas.py subscribe to Node 3 or Node 22?
> Whichever node it subscribes to determines what coordinate space the live task
> receives. If it uses Node 22 (correct), the task sees properly calibrated touches.
> If it uses Node 3 (vestigial), the task may see miscalibrated touches.

---

## 3. Recording Path (procThalamus_indie.py)

### Touch Transform Extraction (lines 476–483)
```python
touch_transform = [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0]  # identity default
for node in behave_config['nodes']:
    if node['type'] == 'TOUCH_SCREEN' and 'Transform' in node and node.get('Source') == 'Node 2':
        touch_transform = numpy.array(node['Transform']).T.flatten().tolist()
        break
```
- Finds Node 22 (the TOUCH_SCREEN with `Source='Node 2'`)
- Extracts its calibration matrix and stores as `touch_tform`
- `touch_tform` is then injected into every trial's `task_config` JSON (line 561):
  ```python
  new_task_config['touch_tform'] = touch_transform
  ```
- Written to `rec0XX.bag/mat/trial_summary_task_config.yaml`

### Hand Data Extraction (lines 527–638)
```python
HAND_NODE = 'Node 3'   # line 532
# ...
elif record.node == HAND_NODE:
    # reads analog spans 'X' and 'Y' from Node 3's output
    hand_events.append((t_ns, float(x), float(y)))
```
- Reads from the node **named** `'Node 3'` in the recording — the vestigial TOUCH_SCREEN node
- Node 3's output is its own Transform applied to its Source (`'Touch Picker'`)

### hnd.dat Writing (lines 738–787)
- Touch events placed on a **1000 Hz grid** (forward-filled between events at 50 Hz)
- Explicit `(0.0, 0.0)` from the touchscreen signals hand-off; forward-fill stops there
- Format: interleaved float32 `[x0, y0, x1, y1, ...]` at 1000 Hz
- **Coordinate space**: Node 3's transformed output (coordinate system unknown without
  knowing what `'Touch Picker'` outputs and what Node 3's Transform matrix contains)

---

## 4. Offline Processing Path (procHand.m → scaledhnd.dat)

### get_task_controller_touch_transform_from_bag (v3)
Reads `trial_summary_task_config.yaml` and builds matrix M mapping
**raw sensor values → mm** (centered on canvas, y-up):

```matlab
M = reshape(trial_config_struct.touch_tform, 3,3);
% 1. touch_tform: raw (0–65535) → ??? pixels (Node 22's mapping)

M(1:2, 3) = M(1:2, 3) + local_to_global_translation;
% 2. add local_to_global_translation (default [-1920; 0] for older days)

center_coord = [trial_config_struct.frame_width/2; trial_config_struct.frame_height/2];
M(1:2, 3) = M(1:2, 3) - center_coord;
% 3. subtract canvas center → centered pixels (y-down)

yflipper = eye(3); yflipper(2,2) = -1;
M = yflipper*M;
% 4. flip y → centered pixels (y-up)

dpi = trial_config_struct.dpi;
M = 1./dpi*25.4*M;   % NOTE: typo in source — 'M no= ...' should be 'M = ...'
% 5. scale pixels → mm at dpi=96
```

**Intended input**: raw sensor values (0–65535 from Node 2 / SERIAL_TOUCH_SCREEN)
**Output**: mm coordinates centered on canvas, x-right, y-up

### procHand.m Application
```matlab
[M, dpi] = get_task_controller_touch_transform_from_bag(bag_dir);
mapped_hnd_mm = M * [hnd; ones(1, length(hnd))];   % apply transform
deg_per_mm = atand(1/eye_to_screen_distance_mm);    % = atand(1/400)
mapped_hnd_deg = mapped_hnd_mm .* deg_per_mm;       % mm → degrees
```
- Saves as `rec0XX.scaledhnd.dat` (interleaved float32, 1000 Hz, degrees)
- No-touch times set to -100

---

## 5. Known Issues

### Issue A: Possible Double-Transform
- **hnd.dat** = Node 3's output = already transformed (Node 3 applies its `Transform` matrix)
- **M** (from `get_task_controller_touch_transform_from_bag`) is designed to take **raw**
  sensor values and produce mm
- Applying M to already-transformed data from Node 3 applies the transform **twice**

**Consequence**: scaledhnd.dat positions will be in the wrong location and scale.

**Correct fix options**:
- **Option A**: Change `HAND_NODE` from `'Node 3'` to `'Node 2'` in procThalamus_indie.py.
  Then hnd.dat contains raw serial values and M applies correctly.
- **Option B**: Modify procHand.m (or `get_task_controller_touch_transform_from_bag`) to
  skip the raw→pixel step and apply only centering + y-flip + DPI scaling, given that
  hnd.dat is already in pixel coordinates.

### Issue B: Node 3 vs Node 22 Transform Mismatch
- `touch_tform` is extracted from **Node 22** (Source='Node 2', correct calibration)
- hnd.dat comes from **Node 3** (Source='Touch Picker', possibly different calibration)
- Even if the double-transform were resolved, the wrong calibration matrix may be in use

**Correct fix**: If Option A above is chosen (use Node 2 raw values for hnd.dat),
`touch_tform` from Node 22 is the correct transform to apply.

### Issue C: No-Touch Detection in procHand.m
- procHand.m detects no-touch periods as: `hnd < 70% of 25th-percentile value`
  (designed for raw analog voltage baseline on Behave1 rig)
- AlexRig's hnd.dat uses `(0, 0)` to indicate no-touch (set by procThalamus_indie.py)
- The 25th-percentile threshold will not correctly identify no-touch periods for AlexRig;
  it should simply check `hnd == 0`

---

## 6. Coordinate Space Summary

| Stage | Data | Coordinate Space |
|-------|------|-----------------|
| Node 2 output | live stream | Raw 16-bit sensor (0–65535) |
| Node 3 output | live stream | Node 3's Transform applied to 'Touch Picker' source |
| Node 22 output | live stream | Global monitor pixels (correct calibration) |
| canvas.py input | live stream | Global monitor pixels (Node ?? — see open question) |
| canvas.py → task | live stream | Widget-local pixels (after mapFromGlobal) |
| hnd.dat | recorded | Node 3 transformed output (coordinate space TBD) |
| touch_tform | recorded | Node 22's raw→pixel matrix (correct calibration) |
| M (MATLAB) | computed | raw sensor → mm (centered, y-up), via touch_tform |
| scaledhnd.dat | computed | **INCORRECT** — M applied to wrong input space |
| scaledhnd.dat (goal) | computed | Visual degrees (centered on canvas, y-up) |

---

## 7. Open Questions

1. **What does `'Touch Picker'` output?** Is it raw serial values (same as Node 2)?
   Or is it something else (e.g., already-calibrated pixel coordinates from a UI)?
   → Check `Thalamus/src/` for a `touch_picker_node.cpp` or similar.

2. **Does canvas.py subscribe to Node 3 or Node 22?**
   → Check canvas.py subscription setup (which node name it subscribes to).

3. **Do Node 3 and Node 22 have the same Transform matrix?**
   → Compare `Transform` entries in `test.json` for both nodes.
   → If identical, the only issue is the double-transform (Issue A).
   → If different, there is also a calibration mismatch (Issue B).

4. **Is the correct fix Option A or Option B?**
   → Determine whether Node 2 raw data is accessible in the recording
   (i.e., is Node 2 set to record in Thalamus?).
   → If yes, Option A (change HAND_NODE to 'Node 2') is cleaner.

---

## 8. Relevant Files

| File | Purpose |
|------|---------|
| `Thalamus/src/thalamus/serialtouchscreen_node.cpp` | Node 2: reads raw 16-bit serial touch values |
| `Thalamus/src/touchscreen_node.cpp` | Node 3/22: applies affine Transform |
| `Thalamus/thalamus/task_controller/canvas.py` | Converts global→local pixels for task |
| `/vol/brains/raid/procThalamus_indie.py` | Extracts hnd.dat and touch_tform (lines 476–787) |
| `/vol/brains/raid/analyze/proc/PyTaskCtrl/v3/get_task_controller_touch_transform_from_bag.m` | Builds M matrix from touch_tform |
| `/vol/brains/raid/analyze/proc/PyTaskCtrl/v7/procHand.m` | Applies M to hnd.dat → scaledhnd.dat |
