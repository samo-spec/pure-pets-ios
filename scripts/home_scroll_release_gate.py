#!/usr/bin/env python3
"""Fail closed on missing XCTest scrolling measurements or excessive hitch time."""
import argparse
import math
import re
from pathlib import Path

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('log', type=Path, help='Physical-device xcodebuild scrolling benchmark log')
parser.add_argument('--max-hitch-ms-per-s', type=float, default=10.0, help='Project release target, not an XCTest default')
args = parser.parse_args()
if not math.isfinite(args.max_hitch_ms_per_s) or args.max_hitch_ms_per_s <= 0:
    parser.error('maximum hitch ratio must be a finite positive number')
text = args.log.read_text(errors='replace')
lines = [line for line in text.splitlines() if 'testHomeVerticalScrollPerformance' in line]
ratios = [float(m.group(1)) for line in lines if (m := re.search(r'measured \[Hitch Time Ratio \(Scroll_DraggingAndDeceleration\), ms per s\] average: ([0-9.]+)', line))]
passed = any(re.search(r"Test Case '.+testHomeVerticalScrollPerformance\]' passed", line) for line in lines)
if not ratios or not passed:
    print('BLOCKED: no completed passing physical-device scrolling benchmark with hitch metrics')
    raise SystemExit(2)
ratio = ratios[-1]
print(f'Hitch time ratio: {ratio:.3f} ms/s; project limit: {args.max_hitch_ms_per_s:.3f} ms/s')
if ratio > args.max_hitch_ms_per_s:
    print('BLOCKED: scrolling quality target not met')
    raise SystemExit(1)
print('PASS: mean hitch-time target met; other release checks still required')
