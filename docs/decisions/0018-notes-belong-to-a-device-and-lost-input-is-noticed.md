# 0018. Notes belong to a device, and lost input is noticed

Status   - Accepted
Date     - 2026-12-30

## Context

A second outside review found three faults, all reproduced:

- Two controllers on one channel shared their notes: C E G held on one, E
  tapped on the other, and `C` became `C5`.
- Events overwritten in REAPER's history before they were read were lost. A
  note-off among them left the chord up, and in every chord after it.
- When the input could not be read, the last chord stayed on screen for good,
  because a chord is drawn ahead of the error.

## Decision

- Keys and pedal are kept per **device and channel**.
- A walk that ends without meeting the last event applied, **and** whose oldest
  number does not follow it, has a gap. The notes are cleared and everything
  the history still holds is applied.
- An unreadable input clears the notes, shows the error, and is tried again
  every second, from the start of the history.
- **Reset Playing Notes**, and `R`, for anything else.

## Consequences

- Both halves of the gap test matter. Without the second, old events merely
  dropping out of a full history would clear a chord still being held.
- After a gap, a key held since before it is not seen until it is played again.
- There is no device or channel selector: keeping them apart was the fault.
- The plugin has none of this to do. A host hands it one stream, with no device
  in it and no history to lose.

## Evidence

The end of `tests/test_scaleview_pro.lua`. Also run in REAPER 7.86, with
`StuffMIDIMessage`: note-offs pushed out of the history by 60,000 events while
the script was paused, a chord held through 60,000 more, the pedal, and the
input taken away and given back.
