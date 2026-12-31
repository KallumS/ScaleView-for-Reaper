# 0015. A dead draw counts up from the key's root

Status   - Accepted
Date     - 2026-12-29

## Context

When every tie-break of 0010 is level, the first root tried won, and roots were
tried from C. So a chord and its key moved together could change reading:
D# F A B in C major is `F7b5/D#`, and the same shape in Db major was `C7b5/E`.
An outside review found 49 such sets among the sweep's 17,688 in the major
keys; the diminished scales had 148.

## Decision

Roots are tried counting up from the **key's own root**, C with no scale. The
second chord is `Gb7b5/E`.

## Consequences

- Every scale gives the same reading of a shape in all twelve keys.
- **No name moves in C or with no scale selected.** Counting up from the bass,
  as the review suggested, is as consistent but changes names there too.
- It only decides what nothing else could; 0002 and 0010 stand.

## Evidence

`tests/test_scaleview_pro.lua` section 3g.
