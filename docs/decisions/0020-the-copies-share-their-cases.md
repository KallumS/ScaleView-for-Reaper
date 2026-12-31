# 0020. The copies share their cases

Status   - Accepted
Date     - 2026-12-30

## Context

The chord reader exists in Lua here and in C++ in the plugin. They were
compared over hundreds of thousands of voicings after each change, but by
scripts that were never kept, so nothing stopped them drifting apart after.

## Decision

`tests/chord_cases.tsv` holds 5,504 names: every set of notes over C with no
scale, and twelve voicings in each of the 288 keys. `tools/chord_cases.py`
writes it from Pro. Pro's suite reads it, and the plugin keeps a byte-for-byte
copy that its suite reads too.

## Consequences

- A naming change here fails this suite until the file is rewritten, and the
  diff is the list of what moved.
- **Copying the file is still by hand.** Once copied, the plugin's suite fails
  until the change is ported.

## Evidence

The plugin's reader from before 0015 and 0016 fails 44 of them.
