#!/usr/bin/env python3
"""Averages the METER lines of a bench.sh result file, one row per setting."""
import re
import statistics
import sys

COLUMNS = ["fps", "captured", "lat50", "lat95", "lat99", "enc50", "enc95", "gap99", "gapmax", "mbps", "maxKB"]
rows, key = {}, None
for line in open(sys.argv[1]):
    if line.startswith("##"):
        key = line[3:].split("|")[0].strip()
        rows.setdefault(key, [])
    elif line.startswith("METER") and key:
        rows[key].append([float(v) for v in re.findall(r"=([\d.]+)", line)])
print("%-24s %2s " % ("mode fps frames", "n") + " ".join("%8s" % c for c in COLUMNS))
for key, samples in rows.items():
    if samples:
        print("%-24s %2d " % (key, len(samples)) + " ".join("%8.1f" % statistics.mean(c) for c in zip(*samples)))
