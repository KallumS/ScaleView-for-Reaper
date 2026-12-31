# 0016. A scale's 3rd and 5th are found by letter

Status   - Accepted
Date     - 2026-12-29

## Context

0003 takes the slash off a doubled root that is the key's 1st, 3rd or 5th. It
read those as the first, third and fifth *entries* of the scale's list, which
is right for seven notes and wrong for fewer: C major pentatonic gave C, E and
A. So B D G G was `G/B` there and `G` in C major.

## Decision

They are the notes two and four letters above the root. Where a scale has two
notes on one letter - both blues scales, and half-whole - the **later** is the
degree: E in C major blues, with Eb the blue note beside it; G in C minor
blues, not Gb.

## Consequences

- Names move only for doubled roots, and only in the two pentatonics, the two
  blues scales and Diminished Half-Whole.
- `SCALES`' `letters` now decide a name as well as a spelling.

## Evidence

`tests/test_scaleview_pro.lua` section 3g.
