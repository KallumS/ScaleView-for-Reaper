# 0019. Literal inversions are an option

Status   - Accepted
Date     - 2026-12-30

## Context

0003 reads E G C C as `C`. That is how Scaler reads it and how most players
mean it, but someone learning inversions wants the bass they played.

## Decision

**Show Literal Inversions** in the options, off by default and remembered. On,
the lowest note is always the bass: E G C C is `C/E`.

## Consequences

- 0003 stands as the default, and every measurement in `CLAUDE.md` is of that.
- It only ever adds a slash; the root and quality do not move.
- Pro only. The plugin and the other copies have the default.

## Evidence

The end of `tests/test_scaleview_pro.lua`.
