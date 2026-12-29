# 0017. Name what is sounding, once it settles

Status   - Accepted
Date     - 2026-12-29

## Context

The script followed keys, not sound: with the sustain pedal down, letting go of
C E G named it `Cmaj(no5)`, `C`, then nothing, while the chord rang on. It kept
one note list for every channel, so one part's note-off silenced another's. And
it named every set of notes on the way to a chord, so Cmaj7 flashed `C`,
`Cmaj(no5)` and `C` first.

## Decision

- A note let go while its **channel's** pedal (CC64, 64 and up) is down goes on
  sounding until the pedal lifts. Rings and name both follow what sounds.
- Channels are kept apart. All notes off and all sound off clear their own
  channel, and its pedal with it, so none is left stuck down.
- **The name waits until the notes have been still for 50 ms**, or 150 ms after
  they began to change, so a run is still named as it goes. The rings do not
  wait.

## Consequences

- 0005 stands: a redraw still follows the held set, which now changes apart
  from the name by design.
- The plugin does the same (`Source/HeldNotes.h`), and lifts the pedals when
  the transport stops, since a clip cut short may never send its pedal-up. The
  script hears live playing only and needs no such thing.
- A test has to let the notes settle before reading a name: `label()` and
  `tools/runner.lua` step three frames first.

## Evidence

The end of `tests/test_scaleview_pro.lua`; the plugin's `Tests/TestHeldNotes.cpp`.
