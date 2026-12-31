#!/usr/bin/env python3
"""Writes tests/chord_cases.tsv: the names every copy of the chord reader has to
give (decision 0020). The names are the script's own, so run this only after a
change of naming you mean, and read the diff: it is the list of what moved.

    python3 -I tools/chord_cases.py [lua]

Then copy the file to the plugin's Tests/chord_cases.tsv, byte for byte.

Every set of pitch classes over C with no scale selected, then for each of the
selectable keys a dozen voicings: triads and thicker chords, inverted, doubled
and moved about, from a fixed seed so a rerun picks the same ones.
"""
import os
import random
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
SCRIPT = os.path.join(HERE, "..", "reascripts", "ScaleView Pro.lua")
OUT = os.path.join(HERE, "..", "tests", "chord_cases.tsv")
LUA = sys.argv[1] if len(sys.argv) > 1 else "lua5.4"
PER_KEY = 12

source = open(SCRIPT, encoding="utf-8").read()


def table(name):
    body = source.split("local " + name, 1)[1].split("\n}", 1)[0]
    return re.findall(r'\{\s*name\s*=\s*"([^"]+)"', body)


def names(key, voicings):
    lines = "".join(" ".join(map(str, v)) + "\n" for v in voicings)
    command = [LUA, os.path.join(HERE, "runner.lua"), SCRIPT] + ([key] if key else [])
    out = subprocess.run(command, input=lines, capture_output=True, text=True, check=True).stdout
    rows = [line.split("\t") for line in out.splitlines()]
    assert len(rows) == len(voicings), key
    return ["\t".join([key or "-"] + row) for row in rows]


def voicing(rng):
    notes = rng.sample(range(12), rng.choice([3, 3, 3, 4, 4, 5]))
    rng.shuffle(notes)
    chord, low = [], 48
    for pc in notes:                       # stacked upwards, so the first is the bass
        low += (pc - low) % 12 or 12
        chord.append(low)
    for pc in rng.sample(notes, rng.choice([0, 1, 1, 2])):
        chord.append(low + ((pc - low) % 12 or 12))
    return sorted(set(chord))


rng = random.Random(20261230)
jobs = [(None, [[48] + [48 + pc for pc in range(1, 12) if mask >> pc & 1]
                for mask in range(0, 4096, 2)])]
for root in table("ROOTS"):
    for scale in table("SCALES"):
        jobs.append((root + " " + scale, [voicing(rng) for _ in range(PER_KEY)]))

with ThreadPoolExecutor(4) as pool:
    rows = [row for part in pool.map(lambda job: names(*job), jobs) for row in part]
with open(OUT, "w", encoding="utf-8", newline="\n") as out:
    out.write("# key, notes, name. Written by ScaleView-for-Reaper's tools/chord_cases.py; do not edit.\n")
    out.write("\n".join(rows) + "\n")
print(len(jobs) - 1, "keys,", len(rows), "cases")
