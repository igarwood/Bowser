#!/usr/bin/env python3
"""
Step 1: Investigate the data directory structure and read procSaccade.m
"""
import os
import sys

# Step 1: Read procSaccade.m
print("=" * 80)
print("STEP 1: Reading procSaccade.m")
print("=" * 80)
procsaccade_path = "/vol/brains/raid/analyze/proc/PyTaskCtrl/v7/procSaccade.m"
if os.path.exists(procsaccade_path):
    with open(procsaccade_path, 'r') as f:
        content = f.read()
    print(content)
else:
    print(f"File not found: {procsaccade_path}")
    # Try to find it
    for root, dirs, files in os.walk("/vol/brains/raid/analyze/proc/PyTaskCtrl/"):
        for fn in files:
            if 'procSaccade' in fn:
                full = os.path.join(root, fn)
                print(f"Found: {full}")

print("\n" + "=" * 80)
print("STEP 1b: Reading procEye.m")
print("=" * 80)
proceye_path = "/vol/brains/raid/analyze/proc/PyTaskCtrl/v7/procEye.m"
if os.path.exists(proceye_path):
    with open(proceye_path, 'r') as f:
        content = f.read()
    print(content)
else:
    print(f"File not found: {proceye_path}")
    for root, dirs, files in os.walk("/vol/brains/raid/analyze/proc/PyTaskCtrl/"):
        for fn in files:
            if 'procEye' in fn:
                full = os.path.join(root, fn)
                print(f"Found: {full}")

# Step 2: Check directory structure
print("\n" + "=" * 80)
print("STEP 2: Data directory structure")
print("=" * 80)
data_root = "/vol/cortex/cd4/pesaranlab/Bowser_Behavior_AlexRig/260212"
if os.path.exists(data_root):
    print(f"Contents of {data_root}:")
    for item in sorted(os.listdir(data_root)):
        full_path = os.path.join(data_root, item)
        if os.path.isdir(full_path):
            print(f"  [DIR] {item}/")
            subcontents = sorted(os.listdir(full_path))
            for sub in subcontents:
                sub_full = os.path.join(full_path, sub)
                size = os.path.getsize(sub_full) if os.path.isfile(sub_full) else 0
                print(f"        {sub}  ({size:,} bytes)" if os.path.isfile(sub_full) else f"        [DIR] {sub}/")
        else:
            size = os.path.getsize(full_path)
            print(f"  {item}  ({size:,} bytes)")
else:
    print(f"Directory not found: {data_root}")

# Specifically look for eye-related files
print("\n" + "=" * 80)
print("STEP 2b: Eye-related files across all recs")
print("=" * 80)
for rec_num in range(1, 8):
    rec_dir = os.path.join(data_root, f"{rec_num:03d}")
    if os.path.exists(rec_dir):
        eye_files = [f for f in os.listdir(rec_dir) if 'eye' in f.lower() or 'Eye' in f]
        print(f"\nRec {rec_num:03d}: {eye_files if eye_files else 'NO EYE FILES FOUND'}")
        # Also check for .mat files
        mat_files = [f for f in os.listdir(rec_dir) if f.endswith('.mat')]
        print(f"  .mat files: {mat_files}")
        # Also check for .dat files
        dat_files = [f for f in os.listdir(rec_dir) if f.endswith('.dat')]
        print(f"  .dat files: {dat_files}")
