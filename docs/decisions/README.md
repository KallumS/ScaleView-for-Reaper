# Architecture decision records

One file per decision that **constrains how the code may change**. A decision
earns a record here when reversing it would cost more than an afternoon, or
when it is the kind of question that gets asked again - by a future session, a
contributor, or the author in six months.

This is not a second copy of `CLAUDE.md`. That file is the standing
instruction set and holds the evidence: the measurements, the corpora, the
REAPER API behaviour, the arithmetic. **A record here is short and says what
was decided, what it rules out, and where the evidence lives.** If the two ever
disagree, `CLAUDE.md` and the code win - see its own warning that it is not
evidence about the code, which applies here twice over.

## Format

```
# NNNN. Title, in the imperative

Status   - Accepted | Superseded by NNNN | Reversed
Date     - when it was taken
Commits  - where it landed

## Context      what forced a choice
## Decision     what was chosen
## Consequences what this now rules out, and what it costs
## Evidence     the section of CLAUDE.md, tool or test that holds the proof
```

## The records

| | | Status |
| --- | --- | --- |
| [0001](0001-read-chords-rather-than-look-them-up.md) | Read chords rather than look them up | Accepted |
| [0002](0002-the-scale-only-breaks-a-draw.md) | The selected scale only breaks a draw | Accepted |
| [0003](0003-the-bass-is-the-lowest-note-bar-a-doubled-root.md) | The bass is the lowest note, bar a doubled root | Accepted |
| [0004](0004-pro-and-simple-are-independent-copies.md) | Pro and Simple are independent copies | Accepted |
| [0005](0005-redraw-on-the-held-set.md) | Redraw on the held set, not the chord name | Accepted |
| [0006](0006-the-played-note-ring-is-unconditional.md) | The played-note ring is unconditional | Accepted |
| [0007](0007-store-settings-by-name.md) | Store settings by name, never by index | Accepted |
| [0008](0008-adopt-the-house-colour-scheme.md) | Adopt the house colour scheme | Accepted |
| [0009](0009-an-altered-dominant-keeps-its-root.md) | An altered dominant on its root keeps its alterations | Accepted |
| [0010](0010-a-draw-goes-to-the-reading-without-a-slash.md) | A draw goes to the reading without a slash | Accepted |
| [0011](0011-starting-blocks-decides-a-chords-roots.md) | Let Starting Blocks decide which roots a chord can have | Reversed |
| [0012](0012-menu-text-follows-apples-writing-guidelines.md) | Write the menus to Apple's writing guidelines | Accepted |
| [0013](0013-apples-hig-foundations.md) | Apple's HIG Foundations are the standard for the icon | Accepted |
| [0014](0014-maj7sus2-is-the-one-root-outside-blocks.md) | Let maj7(sus2) name a chord, the one root outside Starting Blocks | Moot (0011 reversed) |
| [0015](0015-a-dead-draw-counts-up-from-the-keys-root.md) | A dead draw counts up from the key's root | Accepted |
| [0016](0016-a-scales-degrees-are-found-by-letter.md) | A scale's 3rd and 5th are found by letter | Accepted |
| [0017](0017-name-what-sounds-once-it-settles.md) | Name what is sounding, once it settles | Accepted |
| [0018](0018-notes-belong-to-a-device-and-lost-input-is-noticed.md) | Notes belong to a device, and lost input is noticed | Accepted |
| [0019](0019-literal-inversions-are-an-option.md) | Literal inversions are an option | Accepted |
| [0020](0020-the-copies-share-their-cases.md) | The copies share their cases | Accepted |

Records 0001 to 0007 were taken before they were written down; the dates and
commits are when each landed in the code, not when this file was created.
