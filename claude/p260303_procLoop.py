#!/usr/bin/env python3
"""
p260303_procLoop.py — Python port of the AlexRig behavioral processing loop.

Runs the full pipeline for specified days:
  1. proc_events (noDisplay pass, per rec)
  2. detect_display_states (per day)
  3. proc_events (full pass, per rec)
  4. proc_eye (per rec)
  5. proc_saccade (per rec)
  6. proc_hand (per rec)
  7. proc_reach (per rec)
  8. save_trials (per day)

Usage:
  source /vol/brains/raid/thalamus_env/bin/activate
  python p260303_procLoop.py
"""

import os
import sys
import traceback

# Ensure the claude directory (parent of proc_pipeline) is on sys.path
_this_dir = os.path.dirname(os.path.abspath(__file__))
if _this_dir not in sys.path:
    sys.path.insert(0, _this_dir)

from proc_pipeline.proc_events import proc_events
from proc_pipeline.detect_display_states import detect_display_states
from proc_pipeline.proc_eye import proc_eye
from proc_pipeline.proc_saccade import proc_saccade
from proc_pipeline.proc_hand import proc_hand
from proc_pipeline.proc_reach import proc_reach
from proc_pipeline.save_trials import save_trials
from proc_pipeline.helpers import MONKEYDIR, get_recs

# ---------------------------------------------------------------------------
# Configure which days to process
# ---------------------------------------------------------------------------
target_days = ['260220']

# Suffix appended to all Python pipeline output files (e.g. rec001_py.Events.mat).
# Set to '' for production (overwrites MATLAB files); keep '_py' during testing
# so MATLAB-generated outputs are preserved for comparison.
OUT_SUFFIX = '_py'

# ---------------------------------------------------------------------------
# Main loop
# ---------------------------------------------------------------------------

def run_pipeline(target_days):
    for day in target_days:
        day_dir = os.path.join(MONKEYDIR, day)
        if not os.path.isdir(day_dir):
            print(f'\nERROR: day directory not found: {day_dir}')
            continue

        recs = get_recs(day_dir)
        if not recs:
            print(f'\nERROR: no rec directories found for day {day}')
            continue

        print(f'\n{"="*64}')
        print(f'Processing day {day}  ({len(recs)} recs: {recs})')
        print(f'{"="*64}')

        # ---- Pass 1: noDisplay proc_events -----------------------------------
        print('\n--- Pass 1: proc_events (noDisplay) ---')
        for rec in recs:
            try:
                proc_events(day, rec, use_display=False, out_suffix=OUT_SUFFIX)
            except Exception as e:
                print(f'  ERROR proc_events noDisplay rec {rec}: {e}')
                traceback.print_exc()

        # ---- detect_display_states ------------------------------------------
        print('\n--- detect_display_states ---')
        try:
            detect_display_states(day, out_suffix=OUT_SUFFIX)
        except Exception as e:
            print(f'  ERROR detect_display_states day {day}: {e}')
            traceback.print_exc()

        # ---- Pass 2: full proc_events + per-rec processing -------------------
        print('\n--- Pass 2: full processing per rec ---')
        for rec in recs:
            print(f'\n  --- rec {rec} ---')

            try:
                proc_events(day, rec, use_display=True, out_suffix=OUT_SUFFIX)
            except Exception as e:
                print(f'  ERROR proc_events rec {rec}: {e}')
                traceback.print_exc()

            try:
                proc_eye(day, rec, out_suffix=OUT_SUFFIX)
            except Exception as e:
                print(f'  ERROR proc_eye rec {rec}: {e}')
                traceback.print_exc()

            try:
                proc_saccade(day, rec, out_suffix=OUT_SUFFIX)
            except Exception as e:
                print(f'  ERROR proc_saccade rec {rec}: {e}')
                traceback.print_exc()

            try:
                proc_hand(day, rec, out_suffix=OUT_SUFFIX)
            except Exception as e:
                print(f'  ERROR proc_hand rec {rec}: {e}')
                traceback.print_exc()

            try:
                proc_reach(day, rec, out_suffix=OUT_SUFFIX)
            except Exception as e:
                print(f'  ERROR proc_reach rec {rec}: {e}')
                traceback.print_exc()

        # ---- save_trials ----------------------------------------------------
        print('\n--- save_trials ---')
        try:
            save_trials(day, out_suffix=OUT_SUFFIX)
        except Exception as e:
            print(f'  ERROR save_trials day {day}: {e}')
            traceback.print_exc()

        print(f'\n=== Done day {day} ===')


if __name__ == '__main__':
    run_pipeline(target_days)
