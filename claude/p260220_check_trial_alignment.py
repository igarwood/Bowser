"""
For 260220: what fraction of delayed_reach trials with periph_win < 10 match the
expected hand sequence:

  StartOn -> hnd nonzero (touch screen) -> StartAq -> disTargsOn
          -> hnd moves (reach) -> End -> hnd == (0,0) [+1s lag]

Each criterion is checked in order; a trial passes only if ALL pass.
Reports per-criterion and cumulative pass rates.
"""
import matplotlib
matplotlib.use('Agg')
import numpy as np
import scipy.io
import json
import pathlib

DATA_ROOT = pathlib.Path('/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/260220')

LAG_MS        = 1000   # serial touch 1s lift-off lag (pre-260225)
LAG_MARGIN_MS =  500   # extra slack around the lag window
MOVE_THRESH   =   50   # min raw-sensor displacement to count as a reach

# Criterion labels (in sequence)
CRITERIA = [
    'StartAq finite',
    'hnd nonzero at StartAq',
    'disTargsOn finite',
    'hnd moves after disTargsOn',
    'End finite',
    'hnd off screen after End (+1s lag)',
]

results = {c: {'pass': 0, 'total': 0} for c in CRITERIA}
n_total = 0
n_all_pass = 0

for rec in ['001', '002', '003']:
    ev_path  = DATA_ROOT / rec / f'rec{rec}.Events.mat'
    hnd_path = DATA_ROOT / rec / f'rec{rec}.hnd.dat'

    ev = scipy.io.loadmat(str(ev_path), simplify_cells=True)['Events']

    raw = np.fromfile(str(hnd_path), dtype=np.float32)
    hnd = raw.reshape(-1, 2).T   # (2, N); index i = ms from session_start
    N   = hnd.shape[1]

    start_on   = np.array(ev['StartOn'],    dtype=float)
    start_aq   = np.array(ev['StartAq'],    dtype=float)
    dis_targs  = np.array(ev['disTargsOn'], dtype=float)
    end_t      = np.array(ev['End'],        dtype=float)
    success    = np.array(ev['Success'],    dtype=float)
    reach      = np.array(ev['Reach'],      dtype=float)
    task_type  = np.array(ev['PyTaskType'], dtype=object)
    uv_list    = ev['UsedValues']

    for i in range(len(start_on)):
        # Filter: delayed_reach, success, periph_win < 10
        if task_type[i] != 'delayed_reach':
            continue
        if success[i] != 1 or reach[i] != 1:
            continue
        uv = uv_list[i]
        if not isinstance(uv, dict):
            continue
        periph_ws = [uv[f'targ{j}_window_size']
                     for j in range(6) if uv.get(f'targ{j}_radius', 0) > 0]
        if not periph_ws or min(periph_ws) >= 10:
            continue

        n_total += 1
        t0 = start_on[i]
        passed = True

        # ── C1: StartAq finite ───────────────────────────────────────────────
        c = CRITERIA[0]
        results[c]['total'] += 1
        ok = np.isfinite(start_aq[i])
        results[c]['pass'] += int(ok)
        passed = passed and ok
        if not passed: continue

        # ── C2: hnd nonzero at StartAq ───────────────────────────────────────
        c = CRITERIA[1]
        results[c]['total'] += 1
        i0 = max(0, int(start_aq[i]) - 100)
        i1 = min(N, int(start_aq[i]) + 100)
        ok = bool(np.any((hnd[0, i0:i1] != 0) | (hnd[1, i0:i1] != 0)))
        results[c]['pass'] += int(ok)
        passed = passed and ok
        if not passed: continue

        # ── C3: disTargsOn finite ────────────────────────────────────────────
        c = CRITERIA[2]
        results[c]['total'] += 1
        ok = np.isfinite(dis_targs[i])
        results[c]['pass'] += int(ok)
        passed = passed and ok
        if not passed: continue

        # ── C4: hnd moves after disTargsOn ───────────────────────────────────
        # Position at StartAq as reference; check max displacement in
        # [disTargsOn, End+200] exceeds MOVE_THRESH.
        c = CRITERIA[3]
        results[c]['total'] += 1
        ref_i = max(0, min(N-1, int(start_aq[i])))
        ref_x, ref_y = hnd[0, ref_i], hnd[1, ref_i]

        mv0 = max(0,   int(dis_targs[i]))
        mv1 = min(N-1, int(end_t[i]) + 200) if np.isfinite(end_t[i]) else min(N-1, mv0 + 5000)
        if mv1 > mv0:
            dx = hnd[0, mv0:mv1] - ref_x
            dy = hnd[1, mv0:mv1] - ref_y
            displacement = np.sqrt(dx**2 + dy**2)
            ok = bool(np.max(displacement) > MOVE_THRESH)
        else:
            ok = False
        results[c]['pass'] += int(ok)
        passed = passed and ok
        if not passed: continue

        # ── C5: End finite ───────────────────────────────────────────────────
        c = CRITERIA[4]
        results[c]['total'] += 1
        ok = np.isfinite(end_t[i])
        results[c]['pass'] += int(ok)
        passed = passed and ok
        if not passed: continue

        # ── C6: hnd goes to (0,0) after End within lag + margin ──────────────
        c = CRITERIA[5]
        results[c]['total'] += 1
        e0 = max(0,   int(end_t[i]) - 200)
        e1 = min(N-1, int(end_t[i]) + LAG_MS + LAG_MARGIN_MS)
        ok = bool(np.any((hnd[0, e0:e1] == 0) & (hnd[1, e0:e1] == 0)))
        results[c]['pass'] += int(ok)
        passed = passed and ok

        if passed:
            n_all_pass += 1

# ── Report ────────────────────────────────────────────────────────────────────
print(f'Total eligible trials (delayed_reach, success, periph_win<10): {n_total}')
print(f'All criteria pass: {n_all_pass} / {n_total}  ({100*n_all_pass/n_total:.1f}%)\n')
print(f'{"Criterion":<45}  {"Pass":>5}  {"Total":>6}  {"Pct":>6}')
print('-' * 68)
cumulative = n_total
for c in CRITERIA:
    p = results[c]['pass']
    t = results[c]['total']
    pct = 100 * p / t if t > 0 else float('nan')
    print(f'  {c:<43}  {p:>5}  {t:>6}  {pct:>5.1f}%')
