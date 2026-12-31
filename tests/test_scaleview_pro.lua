--[[ Headless test for ScaleView Pro. The gfx mock is the same as the
     other suites; on top of it, reaper.MIDI_GetRecentInputEvent is mocked
     with a history that behaves like REAPER's: newest event at index 0, each
     with a sequence number, zero when there are no more. ]]

local HERE = (arg and arg[0] or ""):match("^(.*)[/\\]") or "."
local SCRIPT = HERE .. "/../reascripts/ScaleView Pro.lua"

local ext, drawn, texts, deferred = {}, {}, {}, nil
local now = 1000.0                     -- the clock the script sees
local projectsOn, activeProject = false, "projectA"
local projectStore, actionOptions = {}, {}
local atexitHandler = function() end
local clickLabel, menuOpened, lastMenuStr = nil, nil, nil

-- MIDI input history, newest first.
local history, sequence = {}, 0

local function pushEvent (message, device)
  sequence = sequence + 1
  table.insert (history, 1, { seq = sequence, msg = message, device = device })
end

local function noteOn  (note, velocity) pushEvent (string.char (0x90, note, velocity or 100)) end
local function noteOff (note)           pushEvent (string.char (0x80, note, 0)) end
local function allNotesOff()            pushEvent (string.char (0xB0, 123, 0)) end

reaper = {
  SetExtState = function(s, k, v) ext[s .. ":" .. k] = v end,
  GetExtState = function(s, k) return ext[s .. ":" .. k] or "" end,
  defer = function(f) deferred = f end,
  atexit = function(handler) atexitHandler = handler end,
  time_precise = function() return now end,

  -- Projects. EnumProjects returns nil until a test switches this on, so the
  -- rest of the suite runs as it would on a REAPER without these functions.
  EnumProjects = function() return projectsOn and activeProject or nil end,
  SetProjExtState = function(project, ext, key, value)
    projectStore[project] = projectStore[project] or {}
    projectStore[project][ext .. ":" .. key] = value
    return 1
  end,
  GetProjExtState = function(project, ext, key)
    local value = projectStore[project] and projectStore[project][ext .. ":" .. key]
    if value == nil or value == "" then return 0, "" end
    return 1, value
  end,

  set_action_options = function(flag) actionOptions[#actionOptions + 1] = flag end,
  MIDI_GetRecentInputEvent = function(index)
    local event = history[index + 1]
    if not event then return 0, "", 0, 0, -1, 0 end
    return event.seq, event.msg, -100, event.device or 0, -1, 0
  end,
}

local function classify(field)
  local rest, isSubmenu = field, false
  while true do
    local c = rest:sub(1, 1)
    if c == "<" or c == "!" or c == "#" then rest = rest:sub(2)
    elseif c == ">" then isSubmenu = true rest = rest:sub(2)
    else break end
  end
  if field == "" then return "separator", "" end
  rest = rest:gsub("&(&?)", "%1")
  if isSubmenu then return "submenu", rest end
  return "item", rest
end

-- Fonts as the OS gives them: a face it has is used, any other quietly becomes
-- the first it has, and gfx.getfont reports what was really used.
local systemFaces, fontFaces, fontIdx = {"DejaVu Sans", "Arial"}, {}, 1
gfx = {
  w = 200, h = 100, x = 0, y = 0, mouse_x = 10, mouse_y = 10, mouse_cap = 0,
  init = function() end, quit = function() end, update = function() end,
  rect = function() end,
  setfont = function(i, face)
    fontIdx = i
    if face then
      local got = systemFaces[1]
      for _, f in ipairs(systemFaces) do if f:lower() == face:lower() then got = f end end
      fontFaces[i] = got
    end
  end,
  getfont = function() return fontIdx, fontFaces[fontIdx] end,
  measurestr = function(str) return #str * 6, 12 end,
  set = function(r, g, b) gfx._color = {r, g, b} end,
  circle = function(x, y, r, fill) drawn[#drawn + 1] = {x = x, y = y, r = r, fill = fill, color = gfx._color} end,
  drawstr = function(str) texts[#texts + 1] = str end,
  dock = function(_, a) if a ~= nil then return 0, 100, 100, 200, 100 end return 0 end,
  getchar = function() return 0 end,
  showmenu = function(str)
    lastMenuStr = str
    menuOpened = str:find("Clear Scale", 1, true) and "scale"
              or str:find("Choose a Random Scale", 1, true) and "options" or "?"
    local n = 0
    for field in (str .. "|"):gmatch("([^|]*)|") do
      local kind, label = classify(field)
      if kind == "item" then
        n = n + 1
        if label == clickLabel then return n end
      end
    end
    return 0
  end,
}

dofile(SCRIPT)

local failures = 0
local function fail(message) print("FAIL: " .. message) failures = failures + 1 end

-- One pass of the script's defer loop, with time moving on as it would.
local function step()
  now = now + 1 / 30
  deferred()
end

local function frame()
  drawn, texts = {}, {}
  step()
end

-- The label under the circles is the last string drawn.
local function label()
  for _ = 1, 3 do step() end   -- the name waits for the notes to settle
  -- force a redraw even when nothing changed, so the label can always be read
  gfx.w = gfx.w == 200 and 201 or 200
  frame()
  return texts[#texts]
end

--[[  In a 200x100 icon the first white circle sits at about (14, 61), and
    (100, 8) is clear of every circle. Which menu opens depends on which of
    those a click starts on - not on the button.  ]]
local CIRCLE_X, CIRCLE_Y = 14, 61
local EMPTY_X,  EMPTY_Y  = 100, 8

-- Long enough for the settle window after a menu to pass.
local function settleMouse()
  gfx.mouse_cap = 0
  for _ = 1, 12 do step() end
end

local function clickAt(x, y, item, button)
  settleMouse()
  gfx.mouse_x, gfx.mouse_y = x, y
  clickLabel = item
  menuOpened = nil
  gfx.mouse_cap = button or 1
  step()                       -- press
  drawn, texts = {}, {}
  gfx.mouse_cap = 0
  step()                       -- release, which is when the menu opens
  clickLabel = nil
  return menuOpened
end

local function chooseScale(item, button)  return clickAt(CIRCLE_X, CIRCLE_Y, item, button) end
local function chooseOption(item, button) return clickAt(EMPTY_X, EMPTY_Y, item, button) end

-- Play a set of MIDI notes and read back the chord name.
local function play(notes)
  allNotesOff()
  frame()
  for _, note in ipairs(notes) do noteOn(note) end
  frame()
  return label()
end

local C3, C4 = 48, 60
local function expect(notes, want, why)
  local got = play(notes)
  if got ~= want then
    fail(string.format("%s -> '%s', expected '%s'", table.concat(notes, " "), tostring(got), want))
  else
    print(string.format("  %-28s %-14s %s", table.concat(notes, ","), got, why or ""))
  end
end

-- 1) The two examples from the request.
print("the requested examples:")
expect({C4, C4 + 3, C4 + 7, C4 + 15}, "Cmin", "C Eb G with Eb doubled an octave up")
expect({C4, C4 + 3, C4 + 7, C4 + 10}, "Cmin7", "C Eb G Bb")
expect({59, 61, 66}, "Bsus2", "B C# F#")

-- 2) Triads and sevenths from C.
print("triads and sevenths:")
expect({C4, C4 + 4, C4 + 7}, "C")
expect({C4, C4 + 3, C4 + 7}, "Cmin")
expect({C4, C4 + 3, C4 + 6}, "Cdim")
expect({C4, C4 + 4, C4 + 8}, "Caug")
expect({C4, C4 + 5, C4 + 7}, "Csus4")
expect({C4, C4 + 2, C4 + 7}, "Csus2")
expect({C4, C4 + 4, C4 + 7, C4 + 11}, "Cmaj7")
expect({C4, C4 + 4, C4 + 7, C4 + 10}, "C7")
expect({C4, C4 + 3, C4 + 6, C4 + 10}, "Cmin7b5")
expect({C4, C4 + 3, C4 + 6, C4 + 9}, "Cdim7")
expect({C4, C4 + 4, C4 + 7, C4 + 9}, "C6")
expect({C4, C4 + 2, C4 + 4, C4 + 7}, "Cadd9")
expect({C4, C4 + 2, C4 + 4, C4 + 7, C4 + 10}, "C9")

-- 3) Inversions name the bass after a slash.
print("inversions:")
expect({52, C4, 67}, "C/E", "E in the bass")
expect({43, C4, 64}, "C/G", "G in the bass")
expect({C3, C3 + 4, C3 + 7, C3 + 11}, "Cmaj7", "root position stays plain")

--[[  3b) A doubled degree of the key is read as root position.

    The bass is the lowest note, and a slash names it - except where the root
    itself is sounding in two octaves and is a first, third or fifth degree of
    the key. That is how a chord is voiced around its root rather than
    inverted, it is how Scaler reads it, and the slash comes off.

    The key decides which notes qualify, so the same four notes are Dmin/F in
    C major and Dmin in D minor. The rule can only ever remove a slash: what
    follows one is still always the lowest note sounding. ]]
print("a doubled root of the key takes the bass:")
expect({52, 55, C4, 72}, "C", "E G C C - the root in two octaves, so no slash")
expect({52, 55, C4}, "C/E", "one C and it is a first inversion again")
expect({52, 55, C4, 71}, "Cmaj7/E", "doubling something else changes nothing")
expect({53, 57, 62, 74}, "Dmin/F", "D is not a 1st, 3rd or 5th degree of C major")
chooseScale("D Minor (Natural)")
expect({53, 57, 62, 74}, "Dmin", "in D minor it is one, so the slash comes off")
expect({53, 57, 62}, "Dmin/F", "and an undoubled root is still an inversion")
chooseScale("Clear Scale")

--[[  3c) Four readings changed after a set of twelve chords was put through
    Scaler 3 and reported back. Each of these names exactly the notes played,
    as did the name it replaced; what changed is which of several correct
    names is printed.

    A dim7 carrying a ninth is a dim9, the way a number rises under every
    other seventh. A minor sixth loses to the half-diminished on its third,
    which is the same four notes and the commoner name - Scaler, jazznet's
    labels and some 880 analyst labels in DCML and When in Rome all agree.
    And a shape with a third beats one without, even from an inversion: maj7b5
    is a chord players write constantly and was missing from CORE_RANK, and a
    third-less quality whose fifth is also altered is odd twice over. ]]
print("what the Scaler comparison moved:")
expect({C4, C4 + 2, C4 + 3, C4 + 6, C4 + 9}, "Cdim9", "a dim7 with a ninth in it")
expect({C4, C4 + 16, C4 + 18, C4 + 21}, "F#min7b5/C",
       "A C E F# is the half-diminished, not Amin6")
expect({C4, C4 + 3, C4 + 7, C4 + 9}, "Cmin6", "but a minor sixth in root position stays")
expect({62, 63, 67, 69}, "D#maj7b5/D", "was Dsus4b9, which has no third in it")
expect({64, 70, 74}, "A#(b5)/E", "was E7b5(no3), which has none either")
expect({65, 69, 71}, "F(b5)", "and the case that rule came from still holds")
expect({C4, C4 + 7, C4 + 10}, "C7(no3)",
       "a third-less shape over a perfect fifth is a real voicing, and stays")

--[[  3d) With both fifths sounding and no perfect one between them, which is
    *the* fifth is a choice, so both readings are costed instead of the
    flattened one being taken greedily. Found by running Wikipedia's list of
    chords through the engine: its "major seventh sharp eleventh" came back
    Cmaj7b5b13, a b13 over a chord that is not at home with one, where the
    other reading is 14 cheaper. ]]
print("both fifths sounding:")
expect({C4, C4 + 4, C4 + 6, C4 + 8, C4 + 11}, "Cmaj7#5#11", "was Cmaj7b5b13")
expect({C4, C4 + 14, C4 + 16, C4 + 18, C4 + 20, C4 + 22}, "Caug9#11",
       "the whole-tone six, was C9b5b13")
expect({C4, C4 + 4, C4 + 6, C4 + 11}, "Cmaj7b5", "one flattened fifth is unchanged")
expect({C4, C4 + 4, C4 + 8, C4 + 11}, "Cmaj7#5", "and so is one raised")

--[[  3e) An altered dominant is at home with alterations whatever its fifth.

    A b9 or #9 over an altered fifth usually means the root is wrong - except
    over a dominant seventh, where that combination is the whole point of the
    chord: 7#5b9, 7b5#9 and 7b9b13 are the standard altered dominants, and
    every lead sheet writes them. They were read as some half-diminished or
    minor sixth standing on another note, with the real root as a slash bass.
    Found by round-tripping the chord symbols on 502 public-domain lead sheets
    (OpenEWLD), where E7#5b9 came back Dmin9b5/E. ]]
print("altered dominants:")
expect({C3, C4 + 4, C4 + 8, C4 + 10, C4 + 13}, "Caug7b9", "C7#5b9, was A#min9b5/C")
expect({C3, C4 + 4, C4 + 6, C4 + 10, C4 + 13}, "C7b5b9", "was F#7#11/C")
expect({C3, C4 + 4, C4 + 6, C4 + 10, C4 + 15}, "C7b5#9", "was D#min6b9/C")
expect({C3, C4 + 4, C4 + 10, C4 + 13, C4 + 20}, "Caug7b9", "C7b9b13, was A#min9b5/C")
expect({C3, C4 + 4, C4 + 8, C4 + 10, C4 + 15}, "Caug7#9", "and C7#5#9 already read right")
expect({C3, C4 + 3, C4 + 6, C4 + 10, C4 + 14}, "Cmin9b5",
       "the half-diminished is not a dominant, and is unchanged")

--[[  3f) At equal cost, a symbol with no slash beats one with. The key still
    breaks a draw first; after it, a reading that needs no slash is simpler
    than one that does, and that comes before which quality is commoner.
    C D G Bb read Gmin add11 over C because a minor triad outranks a sus2,
    though both cost the same - the slash was the tiebreak nobody asked. ]]
print("a draw goes to the reading without a slash:")
expect({C3, C4 + 2, C4 + 7, C4 + 10}, "C7sus2", "was GminAdd11/C")
expect({C3, C4 + 2, C4 + 5, C4 + 7}, "Csus4Add9", "G7sus over C, was Dmin7(11)/C")
expect({45, C4, 64, 67}, "Amin7", "a real difference in cost still decides")

-- 4) The classic ambiguity: the same four notes, named by what is underneath.
print("C6 against Amin7 - the bass decides:")
expect({45, C4, 64, 67}, "Amin7", "A in the bass")
expect({C3, 64, 67, 69}, "C6", "C in the bass")
expect({43, C4, 64, 69}, "Amin7/G", "neither: the commoner chord, with a slash")

--[[  4b) No outside dictionary decides the root. Decision 0011 let Starting
    Blocks' chord list do that, and was reversed (November 2026): Blocks lists
    only complete chords, so a voicing with a note left out - the way chords
    are played - lost its root to any complete chord with the same notes.
    Each of these was the Blocks name, shown after "was". ]]
print("the reader decides the root, not a chord list:")
expect({C4, C4 + 2, C4 + 4, C4 + 7, C4 + 9, C4 + 11}, "Cmaj13",
       "the 11th left out, as it always is - was Amin11/C")
expect({C4, C4 + 2, C4 + 3, C4 + 10}, "Cmin9", "a shell with no fifth - was A#add9Add11/C")
expect({C4, C4 + 2, C4 + 10}, "C7sus2", "was A#add9/C")
expect({C4, C4 + 5, C4 + 11}, "Cmaj7sus4", "was Fadd#11(no3)/C")
expect({71, 77}, "F B", "a tritone is an interval, read out - was B(b5)(no3)")

-- 5) One and two notes.
print("one and two notes:")
expect({C4}, "C")
expect({C4, C4 + 7}, "C5", "a bare fifth")
--[[  A third names a two-note chord, and the missing fifth is said out loud
    because with two notes it cannot be silent: printing "C" for C E would
    claim a G nobody is playing. This used to read out as notes. Anything else
    two notes can be is an interval and still does. ]]
expect({C4, C4 + 4}, "Cmaj(no5)", "a major third is a chord")
expect({71, 74}, "Bmin(no5)", "and so is a minor third")
expect({64, C4 + 12}, "Cmaj(no5)/E", "the lower note still names the bass")
expect({C4, C4 + 6}, "C F#", "a tritone is an interval: name the notes")
expect({C4, C4 + 2}, "C D", "so is a second")
expect({C4, C4 + 5}, "F5/C", "a fourth is a fifth upside down, as before")

-- 6) Chord roots are spelled for the selected key.
print("spelling follows the key:")
chooseScale("Gb Major")
expect({54, 58, 61}, "Gb", "Gb Bb Db in Gb major")
expect({54, 58, 61, 65}, "Gbmaj7", nil)
chooseScale("F# Major")
expect({54, 58, 61}, "F#", "the same three notes in F# major")
chooseScale("Clear Scale")

-- 6b) Chord symbols never use double accidentals, even where the key spells
--     the notes that way. Both cases below were reported from REAPER.
print("keys whose notes need double accidentals:")

chooseScale("Gb Minor Blues")
-- Gb minor blues spells these notes Dbb, Fb and Bbb; the chord is still Amin/C.
expect({C4, C4 + 4, C4 + 9}, "Amin/C", "was: Bbbmin/Dbb")

chooseScale("A# Harmonic Minor")
-- A# harmonic minor spells the root Gx and the bass B#. Neither is a spelling
-- a chord gets built on, so both fall back.
expect({C4, C4 + 3, C4 + 9}, "Adim/C", "was: Gxdim/B#")

-- The circles keep the key's spelling: only the chord symbol simplifies.
do
  -- Circles are drawn black row then white row, so texts[] runs in this order.
  local DRAW_ORDER = {1, 3, 6, 8, 10, 0, 2, 4, 5, 7, 9, 11}
  local circleName = {}
  for i, pc in ipairs(DRAW_ORDER) do circleName[pc] = texts[i] end

  if circleName[9] ~= "Gx" then
    fail("the circles should still show Gx in A# harmonic minor, showed "
         .. tostring(circleName[9]))
  else
    print("  circles still read Gx; only the chord symbol simplifies")
  end
end

-- A single accidental is still kept, so a chord in Gb major reads Gb not F#.
chooseScale("Gb Major")
expect({54, 58, 61}, "Gb", "single accidentals are untouched")
chooseScale("Cb Major")
expect({59, 63, 66}, "Cb", "and Cb major still reads Cb")
chooseScale("Clear Scale")

-- 6d) Extensions and incomplete voicings. All three of these were reported
--     from REAPER as showing a list of notes instead of a chord, checked
--     against Scaler 3.
print("extensions and thinner voicings:")

chooseScale("C# Major")
expect({C4, C4 + 3, C4 + 5}, "CminAdd11", "B# D# E#; Scaler: C min add 11")

chooseScale("Eb Minor (Natural)")
expect({61, 66, 67}, "Gmaj7b5(no3)/Db", "Db Gb G; Scaler: G maj7 (no3 b5) / C#")

chooseScale("Eb Harmonic Minor")
expect({C4, 61, 66, 69}, "Gbmin#11/C", "C Db Gb A; Scaler: F# min #11 / C")

chooseScale("Clear Scale")
expect({C4, C4 + 2, C4 + 4}, "Cadd9", "an added ninth with no fifth")
expect({C4, C4 + 4, C4 + 5}, "Cadd11", "an added eleventh with no fifth")
expect({C4, C4 + 4, C4 + 5, C4 + 7}, "Cadd11", "and with one")
expect({C4, C4 + 4, C4 + 6, C4 + 7}, "Cadd#11", nil)
expect({C4, C4 + 7, C4 + 10}, "C7(no3)", "a seventh with no third has to say so")

-- A sixth chord without its fifth stays the complete triad it also is.
expect({C4, C4 + 4, C4 + 9}, "Amin/C", "C E A is an inversion, not C6")
expect({C4, C4 + 3, C4 + 9}, "Adim/C", "C Eb A likewise")

-- 6e) What Alt is for. Every chord below came out of the merged script as a
--     list of notes or as the wrong chord, because no entry in its table
--     matched the notes. Alt builds the name instead of looking it up, so the
--     quality comes from the third, fifth and seventh and everything above
--     them is described.
print("chords the table could not name:")
expect({C4, C4 + 4, C4 + 7, C4 + 8, C4 + 10}, "C7b13")
expect({C4, C4 + 4, C4 + 6, C4 + 7, C4 + 11}, "Cmaj7#11")
expect({C4, C4 + 2, C4 + 4, C4 + 6, C4 + 7, C4 + 11}, "Cmaj9#11")
expect({C4, C4 + 4, C4 + 7, C4 + 9, C4 + 10}, "C7(13)",
       "no ninth in it, so the number cannot claim one")
expect({C4, C4 + 2, C4 + 4, C4 + 7, C4 + 9, C4 + 10}, "C13", "and with the ninth, it can")
expect({C4, C4 + 3, C4 + 7, C4 + 9, C4 + 10}, "Cmin7(13)", nil)
expect({C4, C4 + 1, C4 + 4, C4 + 7, C4 + 9, C4 + 10}, "C13b9")
expect({C4, C4 + 2, C4 + 4, C4 + 6, C4 + 7, C4 + 9, C4 + 10}, "C13#11")
expect({C4, C4 + 3, C4 + 4, C4 + 6, C4 + 7, C4 + 10}, "C7#9#11")
expect({C4, C4 + 2, C4 + 4, C4 + 5, C4 + 7}, "Cadd9Add11")
expect({C4, C4 + 2, C4 + 3, C4 + 5, C4 + 7}, "CminAdd9Add11")
expect({C4, C4 + 3, C4 + 5, C4 + 7, C4 + 10}, "Cmin7(11)",
       "five notes: Hutchinson 31.4 prints exactly this as Cm7(11)")
expect({C4, C4 + 2, C4 + 3, C4 + 5, C4 + 7, C4 + 10}, "Cmin11",
       "six notes, the ninth among them: the same list prints Cm11")
expect({C4, C4 + 3, C4 + 5, C4 + 6, C4 + 10}, "Cmin7b5(11)", nil)

--[[  The interval that decides most about a chord is the root to the third, so
    a quality the table does not name is still ranked by whether it has one.
    F A B was read B7b5(no3)/A - a chord with no third at all - because a major
    triad with a flattened fifth was not in the table and fell to the bottom.
    Reported from REAPER in D# minor; Scaler calls it F maj(b5)/A. ]]
print("a third outranks a quality with none:")
expect({69, 71, 77}, "F(b5)/A", "E# A B over A; Scaler: F maj(b5) / A")
expect({65, 69, 71}, "F(b5)", "and rooted, where the bass does not decide it")
expect({C4, C4 + 4, C4 + 6, C4 + 11}, "Cmaj7b5", "the same shape carrying a seventh")

--[[  A third only excuses one oddity, though. Every altered fifth carrying a
    seventh that anyone plays is already named in the table, so a combination
    that is not there is strange twice over and must not win on its third
    alone - CminMaj9b5 must lose here whichever way the rest is weighted. ]]

--[[  And this is the case Alt 2 exists for. Alt reads it D13b9/C: a third and
    a seventh, one alteration, no fifth. Alt 2 prefers the reading with a whole
    triad in it and hangs the odd notes off that, which is what Scaler 3 does.
    Reported from REAPER in Gb major, where Scaler says Cb maj b9 #9 / C. ]]
print("the complete triad wins:")
chooseScale("Gb Major")
expect({C4, C4 + 2, C4 + 3, C4 + 6, C4 + 11}, "Cbaddb9#9/C",
       "C D Eb Gb Cb; Scaler: Cb maj b9 #9 / C - Alt says D13b9/C")
chooseScale("C Major")

--[[  An alteration still has to belong to the chord underneath it, but Alt 2
    widens what counts as belonging: a complete triad is at home with one, not
    only a dominant, with one exclusion: a b13. That one alteration is nearly
    always a chord tone of something plainer - E G B with a C in it is Cmaj7
    in first inversion, not Emin wearing a b13 - and letting a complete triad
    take one cost 207 misnamed sonorities across 382 Bach chorales while
    buying nothing, since the chord Alt 2 exists for carries a b9 and a #9.

    So this case reads the same in both scripts, and an alteration over an
    already altered fifth is still ruled out in both. ]]
print("alterations belong to the chord under them:")
expect({64, 67, 71, 72, 74}, "Cmaj9/E",
       "a b13 is not a concession: this is Cmaj7 inverted, with a ninth")
expect({64, 67, 70, 72, 74}, "C9/E", "but a b13 over a flat fifth still means a wrong root")
expect({C4, C4 + 4, C4 + 8, C4 + 11}, "Cmaj7#5", "and one over a sharp fifth likewise")

--[[  A flattened sixth is a b13 only when a seventh is under it. Without one it
    is an added flat sixth, exactly as a natural sixth is a 6 rather than a 13:
    "C#(add b6) means a C# major triad with the b6 added" - Hutchinson, Music
    Theory for the 21st-Century Classroom, 31.1-31.2, which states the 6-versus-
    13 rule the flat sixth follows too. Only the name changes; the cost still
    reads it as a b13, which is what keeps the line below it reading Cmaj7/E. ]]
--[[  A stacked number claims every degree beneath it, so it may only be used
    when the ninth is actually played. Hutchinson's chord list (31.4) prints
    Cm11 and Cm7(11) side by side, six noteheads against five. An altered ninth
    still fills the place - C13sus(b9) is six noteheads with the b9 standing
    where the natural ninth would - which is why the b9 case below keeps its
    number. ]]
print("a number may not claim a ninth that is not there:")
expect({C4, C4 + 1, C4 + 4, C4 + 7, C4 + 9, C4 + 10}, "C13b9",
       "the flattened ninth fills the stack, so the thirteenth still names it")

--[[  Both sevenths sounding at once is a semitone cluster, not a colour, and
    it turns up in real music as a passing note over a seventh chord: G B D F
    with an F# above it accounts for every voicing Pro could not name across
    the Beethoven quartets and the Chopin mazurkas. The name has to bracket the
    second seventh or the two run together as "G7maj7", which is unreadable. ]]
print("both sevenths at once:")
expect({55, 59, 62, 66, 77}, "G7(maj7)", "G B D F with an F# over it")

print("a flat sixth is a b6 until a seventh arrives:")
expect({C4, C4 + 4, C4 + 7, C4 + 8}, "Caddb6", "C E G Ab, no seventh")
expect({C4, C4 + 4, C4 + 7, C4 + 8, C4 + 10}, "C7b13", "and a b13 once one does")

--[[  A sixth stands where a seventh would, so the symbol is rebuilt around it
    and an altered fifth has to survive that. The branch used to assign the
    name outright, which threw the fifth away: C D E G# A printed C6/9, laying
    claim to a G nobody played. Found by diffing the two engines against each
    other over every voicing. ]]
print("a sixth does not swallow an altered fifth:")
expect({C4, C4 + 2, C4 + 4, C4 + 8, C4 + 9}, "C6/9#5", "was C6/9, which claims a natural fifth")

-- The rule that keeps the thin voicings honest, stated both ways: a fifth can
-- go missing without being mentioned, a third cannot.
expect({C4, C4 + 4, C4 + 10}, "C7", "a shell voicing is still a seventh chord")
expect({C4, C4 + 7, C4 + 10}, "C7(no3)", "but a missing third changes the quality")

-- A suspension replaces the third rather than decorating it, so where the
-- merged script read D G A C as a suspension carrying extras, Alt prefers the
-- chord that has a third in it.
expect({C4, C4 + 2, C4 + 7, C4 + 11}, "Cmaj7sus2",
       "deliberately not Cmaj9(no3): a 2 with no 3 is a suspension")
-- maj7(sus2) wins from its own root, where an add11 reading would put its own
-- 11 in the bass, and nowhere else: the other positions stay an add11, as
-- Scaler Detector read the same notes on 1 November 2026. (Decision 0014 had to
-- make an exception for this while 0011 was in force; the reader needs none.)
expect({65, 79, 84, 88}, "Fmaj7sus2", "F G C E over F: Scaler Fmaj7(sus2)")
expect({64, 75, 78, 83}, "Emaj7sus2", "E D# F# B over E: Scaler Emaj7(sus2)")
expect({64, 77, 79, 84}, "Cadd11/E", "a chord tone in the bass keeps the add11")
expect({67, 77, 84, 88}, "Cadd11/G", "and over its fifth")
expect({60, 76, 77, 79}, "Cadd11", "and from its own root")

-- 6f) The scale only ever breaks a tie. A chord from outside the key is named
--     for what it is, never bent to fit, and everything still works with no
--     scale selected at all - which is the state the script starts in.
print("the scale does not overrule the notes:")
chooseScale("C Major")
expect({54, 58, 61}, "F#", "F# A# C# is F# major, however far from C major")
expect({C4, C4 + 4, C4 + 7, C4 + 10}, "C7", "and a dominant 7 stays a dominant 7")
chooseScale("Clear Scale")
expect({C4, C4 + 4, C4 + 7, C4 + 10}, "C7", "the same with no scale selected")

-- 6g) The property the whole approach rests on: there is no voicing left that
--     has to be read out as a list of notes. Chord symbols never contain a
--     space, so a space in the label means naming failed.
do
  local unnamed, checked = {}, 0
  local set = {}
  local function sweep(start, left)
    if left == 0 then
      local notes = {}
      for _, pc in ipairs(set) do notes[#notes + 1] = C4 + pc end
      local got = play(notes)
      checked = checked + 1
      if got:find(" ") and #unnamed < 5 then unnamed[#unnamed + 1] = got end
      return
    end
    for pc = start, 11 do
      set[#set + 1] = pc
      sweep(pc + 1, left - 1)
      set[#set] = nil
    end
  end
  sweep(0, 3)
  sweep(0, 4)

  if #unnamed > 0 then
    fail(string.format("%d voicings still came out as note lists, e.g. %s",
                       #unnamed, table.concat(unnamed, ", ")))
  else
    print(string.format("  all %d three- and four-note voicings got a chord name", checked))
  end
end

--[[  6h) With no scale chosen the naming assumes C major, and the assumption is
     meant to be invisible. Two things have to hold for that to be honest:
     nothing on the icon may give it away, and choosing C major from the menu
     must produce the very same names. ]]
print("what no scale means:")

do
  local TEAL = {0.20, 0.80, 0.62}   -- the default highlight
  drawn, texts = {}, {}
  chooseScale("Clear Scale")   -- repaints, so the icon below is the live one

  local circles, lit = 0, 0
  for _, circle in ipairs(drawn) do
    if circle.r then
      circles = circles + 1
      if circle.color[1] == TEAL[1] and circle.color[2] == TEAL[2] then lit = lit + 1 end
    end
  end

  if circles < 12 then
    fail("the icon was not repainted, so nothing was actually checked")
  elseif lit > 0 then
    fail(lit .. " circles lit with no scale selected: the assumption is showing")
  else
    print("  no circle is lit, so nothing on the icon gives the assumption away")
  end
end

do
  local noScale, withC, order, set = {}, {}, {}, {}

  local function sweep(sink, start, left)
    if left == 0 then
      local notes, key = {}, table.concat(set, ",")
      for _, pc in ipairs(set) do notes[#notes + 1] = C4 + pc end
      sink[key] = play(notes)
      if sink == noScale then order[#order + 1] = key end
      return
    end
    for pc = start, 11 do
      set[#set + 1] = pc
      sweep(sink, pc + 1, left - 1)
      set[#set] = nil
    end
  end

  chooseScale("Clear Scale")
  sweep(noScale, 0, 3)
  sweep(noScale, 0, 4)

  chooseScale("C Major")
  sweep(withC, 0, 3)
  sweep(withC, 0, 4)

  local differ = {}
  for _, key in ipairs(order) do
    if noScale[key] ~= withC[key] and #differ < 5 then
      differ[#differ + 1] = string.format("%s -> %s vs %s", key, noScale[key], withC[key])
    end
  end

  if #differ > 0 then
    fail("no scale and C major disagree: " .. table.concat(differ, "; "))
  else
    print(string.format("  all %d voicings name the same with no scale as with C major",
                        #order))
  end
  chooseScale("Clear Scale")
end

-- 6c) "Simplify Note Names" switches to piano-key naming: sharps for the black
--     keys, and never a double accidental. The key-aware spelling is the
--     default; this is the naming ScaleView Simple used.
local SHARP_NAMES = {"C","C#","D","D#","E","F","F#","G","G#","A","A#","B"}
local DRAW_ORDER  = {1, 3, 6, 8, 10, 0, 2, 4, 5, 7, 9, 11}

local function circleNames()
  label()                      -- force a frame so texts[] is current
  local byPc = {}
  for i, pc in ipairs(DRAW_ORDER) do byPc[pc] = texts[i] end
  return byPc
end

local function namesAcross()
  local byPc, out = circleNames(), {}
  for pc = 0, 11 do out[#out + 1] = byPc[pc] end
  return table.concat(out, " ")
end

local function simplified() return table.concat(SHARP_NAMES, " ") end

local function simplify() chooseOption("Simplify Note Names") end

print("simplify note names:")

chooseScale("Gb Major")
local spelledForKey = namesAcross()
if spelledForKey ~= "C Db D Eb E F Gb G Ab A Bb Cb" then
  fail("Gb major should be spelled for the key by default, got " .. spelledForKey)
end
print("  default        Gb Major  " .. spelledForKey)

simplify()
if namesAcross() ~= simplified() then
  fail("simplified naming should be plain sharps, got " .. namesAcross())
end
print("  simplified     Gb Major  " .. namesAcross())

-- Double accidentals are the point of the option: they become piano keys.
chooseScale("Cb Major")
if namesAcross() ~= simplified() then
  fail("Cb major simplified should be plain sharps, got " .. namesAcross())
end
chooseScale("A# Harmonic Minor")
if circleNames()[9] ~= "A" then
  fail("Gx should simplify to A, got " .. tostring(circleNames()[9]))
end
print("  simplified     Cb Major and A# Harmonic Minor lose Cb, Fb and Gx")

-- Turning it off returns to the key's spelling.
simplify()
chooseScale("Cb Major")
if namesAcross() ~= "C Db D Eb Fb F Gb G Ab A Bb Cb" then
  fail("turning it off should restore the key spelling, got " .. namesAcross())
end
print("  back on        Cb Major  " .. namesAcross())

-- Chord detection is untouched; only the names it reports follow the scheme.
chooseScale("Gb Major")
expect({54, 58, 61}, "Gb", "chord root spelled for the key")
simplify()
expect({54, 58, 61}, "F#", "the same chord, simplified")
expect({54, 58, 61, 65}, "F#maj7", "same quality, simplified root")
chooseScale("A# Harmonic Minor")
expect({C4, C4 + 3, C4 + 9}, "Adim/C", "already plain, so both modes agree")
simplify()
chooseScale("A# Harmonic Minor")
expect({C4, C4 + 3, C4 + 9}, "Adim/C", "and back to key spelling")
chooseScale("Clear Scale")

-- The setting survives a restart.
simplify()
drawn, texts = {}, {}
dofile(SCRIPT)
if namesAcross() ~= simplified() then
  fail("the simplify setting should survive a restart, got " .. namesAcross())
end
simplify()
print("  the setting survives a restart")

-- 7) Releasing a note renames the chord; all-notes-off clears it.
print("note-offs:")
play({C4, C4 + 4, C4 + 7})
noteOff(C4 + 4)
frame()
if label() ~= "C5" then fail("releasing the third should leave C5, got " .. tostring(label())) end
noteOff(C4)
noteOff(C4 + 7)
frame()
if label() ~= "No scale selected" then
  fail("releasing everything should fall back to the scale label, got " .. tostring(label()))
end
print("  releasing the third of C leaves C5; releasing all falls back to the scale name")

play({C4, C4 + 4, C4 + 7})
allNotesOff()
frame()
if label() ~= "No scale selected" then fail("all-notes-off did not clear the chord") end
print("  an all-notes-off controller message clears the chord")

-- 8) Events already seen are not applied twice.
print("input history:")
play({C4, C4 + 4, C4 + 7})
local before = label()
frame() frame() frame()
if label() ~= before then fail("re-polling the same events changed the chord") end
noteOn(C4 + 10)
frame()
if label() ~= "C7" then fail("a new event after idle polls was missed, got " .. tostring(label())) end
print("  polling again applies nothing twice, and still catches the next note")

--[[  8a) A burst of other messages cannot push a note-off out of reach.

    The poll used to stop after 64 events, newest first, so anything older in
    the same poll was dropped. Pitch bend and pressure stream continuously
    while keys are held - an MPE controller sends both for every finger - and
    the script stops polling altogether while one of its own menus is open,
    so a note-off with more than 64 messages after it was lost and the note
    stayed ringed until something else cleared it. ]]
play({C4, C4 + 4, C4 + 7})
noteOff(C4 + 4)
for i = 1, 300 do
  pushEvent(string.char(0xE0, i % 128, 64))         -- pitch bend
  pushEvent(string.char(0xA0, C4, i % 128))         -- polyphonic pressure
end
frame()
if label() ~= "C5" then
  fail("a note-off followed by 600 other messages was lost, got " .. tostring(label()))
end
print("  a note-off is not lost behind a burst of pitch bend and pressure")

-- 9) Notes being played are ringed, whichever octave they are in.
play({C4, C4 + 4, C4 + 7})
local rings = 0
for _, circle in ipairs(drawn) do if circle.fill == false then rings = rings + 1 end end
if rings ~= 6 then   -- two rings per held pitch class
  fail("expected 6 ring strokes for a three-note chord, got " .. rings)
end
play({24, 36, 108})   -- the same pitch class three octaves apart
rings = 0
for _, circle in ipairs(drawn) do if circle.fill == false then rings = rings + 1 end end
if rings ~= 2 then fail("one pitch class in three octaves should ring one circle, got " .. rings) end
print("  held notes are ringed, once per pitch class whatever the octave")

--[[  9a) Every ring is RING, whether or not the circle under it is lit.

     Making it depend on the circle was tried and looked broken in REAPER, and
     the reason is that both strokes are drawn at r + 1.5 and r + 2.5 -
     *outside* the filled circle, on the background - so what a ring has to
     contrast with is the background, not the fill. #FFF200 reads 12.8:1 there.
     No exceptions: this test exists to stop it being made conditional again.
     The colour itself is allowed to change; that it is one colour is not. ]]
local RING = {1.00, 0.9492, 0.0000}   -- #FFF200, and COLOR_HELD must match
chooseScale("Gb Major")
play({62, 64, 71})          -- D and E are outside Gb major, Cb is in it
local ringStrokes, otherRings = 0, 0
for _, circle in ipairs(drawn) do
  if circle.fill == false and circle.color then
    if circle.color[1] == RING[1] and circle.color[2] == RING[2]
       and circle.color[3] == RING[3] then
      ringStrokes = ringStrokes + 1
    else
      otherRings = otherRings + 1
    end
  end
end
if ringStrokes ~= 6 then
  fail("expected 6 ring strokes for three held notes, got " .. ringStrokes)
end
if otherRings ~= 0 then
  fail("every ring must be the one ring colour; " .. otherRings .. " were not")
end
print("  and every ring is #FFF200, lit circle or not")

--[[  9b) A note that joins or leaves without changing the chord name still
     has to redraw the icon.

     Adding B to D E Ab is E7/D either way - B is the fifth, and a missing
     fifth is silent - so redrawing only when the NAME changed left B unringed
     until something else forced a frame. Reported from REAPER as B never
     lighting up, then lighting up on a window resize and staying lit for
     seconds afterwards.

     This has to be read from a frame the test did not ask for. `play` and
     `label` both toggle gfx.w to force a redraw, which is exactly why the
     suite never caught this: every assertion was reading a frame it had
     forced itself. So below, `frame()` only - no resize, no label. ]]
allNotesOff()
frame()
noteOn(62) noteOn(64) noteOn(68)       -- D E Ab: the name appears, so it draws
frame()
local function ringStrokes()
  local n = 0
  for _, circle in ipairs(drawn) do if circle.fill == false then n = n + 1 end end
  return n
end
if ringStrokes() ~= 6 then
  fail("three held notes should draw 6 ring strokes, got " .. ringStrokes())
end
noteOn(71)                             -- add B: E7/D is still E7/D
frame()
if ringStrokes() ~= 8 then
  fail("adding a note that does not change the name must still redraw: got "
       .. ringStrokes() .. " ring strokes, wanted 8")
end
noteOff(71)                            -- and taking it away must redraw too
frame()
if ringStrokes() ~= 6 then
  fail("releasing a note that does not change the name must redraw: got "
       .. ringStrokes() .. " ring strokes, wanted 6")
end
print("  a note that does not change the name still redraws the rings")
chooseScale("Clear Scale")

--[[  9b) The settings key was renamed with the file, which it had never been
     allowed to do before. EXT_LEGACY carries the one section that came
     before it, so the rename does not cost anyone their scale, colour,
     window position or dock state. ]]
ext = {}
ext["kallums_ScaleViewAlt2:root"]  = "Gb"
ext["kallums_ScaleViewAlt2:scale"] = "Major"
history, sequence = {}, 0
dofile(SCRIPT)
if label() ~= "Gb Major" then
  fail("settings from the previous key were not carried over, label reads '"
       .. tostring(label()) .. "'")
else
  print("settings saved under the previous key still carry over")
end

-- And this script's own section beats the old one, so a setting changed since
-- the rename is not overwritten by a stale copy of it.
ext = {}
ext["kallums_ScaleViewAlt2:root"]  = "C"    -- stale, from before the rename
ext["kallums_ScaleViewAlt2:scale"] = "Major"
ext["ScaleViewPro:root"]  = "Gb"            -- what was chosen since
ext["ScaleViewPro:scale"] = "Major"
dofile(SCRIPT)
if label() ~= "Gb Major" then
  fail("the current key should win over the legacy one, label reads '"
       .. tostring(label()) .. "'")
else
  print("the current key wins over the one it replaced")
end

-- 10) If the input API is missing or does not return what we expect, the
--     script must say so rather than throwing on every frame of the defer
--     loop. This is the path that matters if REAPER's Lua binding for
--     MIDI_GetRecentInputEvent differs from the documented C signature.
print("when MIDI input cannot be read:")

for _, broken in ipairs({
      { name = "the function is missing", fn = nil },
      { name = "it returns a boolean",    fn = function() return true end },
      { name = "it returns nothing",      fn = function() return end },
      { name = "it throws",               fn = function() error ("boom") end },
    }) do
  reaper.MIDI_GetRecentInputEvent = broken.fn
  history, sequence = {}, 0

  local loaded, err = pcall (dofile, SCRIPT)
  if not loaded then
    fail ("loading threw with " .. broken.name .. ": " .. tostring (err))
  else
    local ran = true
    for _ = 1, 5 do
      local ok, frameErr = pcall (frame)
      if not ok then ran = false fail (broken.name .. " threw in the defer loop: " .. tostring (frameErr)) break end
    end
    if ran then
      local shown = label()
      if shown ~= "MIDI input unavailable" then
        fail (broken.name .. " should report unavailable, showed '" .. tostring (shown) .. "'")
      else
        print ("  " .. broken.name .. " -> " .. shown)
      end
    end
  end
end

-- 11) Which menu opens depends on WHERE the click is, not which button.
--
--     The earlier build had a left-click menu and a right-click menu, and a
--     right click could open the left one, because the click that chooses an
--     item from a modal menu reaches the window afterwards and reads as a
--     fresh left click. Keying on position removes the idea of a wrong menu,
--     and the settle window below removes the stray click itself.
print("clicking:")

for _, button in ipairs({1, 2}) do
  local which = button == 1 and "left" or "right"

  if chooseScale(nil, button) ~= "scale" then
    fail(which .. " click on a circle should open the scale list")
  end
  if chooseOption(nil, button) ~= "options" then
    fail(which .. " click on empty space should open the options")
  end
  print("  " .. which .. " click: circle -> scale list, empty space -> options")
end

-- The stray click a menu leaves behind must open nothing, whether it arrives
-- immediately or a frame or two later. The second case is what still bit in
-- REAPER after the first fix.
for _, delayFrames in ipairs({0, 1, 3}) do
  chooseOption("Choose a Random Scale")          -- use a menu, which leaves the stray click

  for _ = 1, delayFrames do
    menuOpened = nil
    gfx.mouse_cap = 0
    step()
    if menuOpened then fail("an idle frame after a menu opened " .. menuOpened) end
  end

  menuOpened = nil
  gfx.mouse_cap = 1 step()              -- the menu's own click, arriving late
  gfx.mouse_cap = 0 step()

  if menuOpened then
    fail(string.format("the menu's own click %d frame(s) later opened the %s menu",
                       delayFrames, menuOpened))
  else
    print(string.format("  a stray click %d frame(s) after a menu opens nothing", delayFrames))
  end
end

-- And once the settle window has passed, clicking works again.
if chooseScale(nil, 1) ~= "scale" then fail("clicks stopped working after the settle") end
print("  clicks work again once the settle window passes")

-- A click belongs where it began: press on a circle, drift off, still the
-- scale list.
settleMouse()
gfx.mouse_x, gfx.mouse_y = CIRCLE_X, CIRCLE_Y
menuOpened = nil
gfx.mouse_cap = 1 step()                -- press on a circle
gfx.mouse_x, gfx.mouse_y = EMPTY_X, EMPTY_Y
gfx.mouse_cap = 0 step()                -- release over empty space
if menuOpened ~= "scale" then
  fail("a click that began on a circle should open the scale list, opened " .. tostring(menuOpened))
end
print("  a click belongs where it began, not where it ended")

-- 12) The scale belongs to the project. Everything else stays global, because
--     colour and note names are preferences rather than anything musical.
print("per-project scale:")

-- Section 10 left the input API broken on purpose, so start from a clean
-- script with working MIDI and nothing saved.
reaper.MIDI_GetRecentInputEvent = function(index)
  local event = history[index + 1]
  if not event then return 0, "", 0, 0, -1, 0 end
  return event.seq, event.msg, -100, event.device or 0, -1, 0
end
history, sequence = {}, 0

projectsOn, activeProject = true, "projectA"
projectStore, actionOptions = {}, {}
ext = {}
drawn, texts = {}, {}
dofile(SCRIPT)

chooseScale("Gb Major")
local storedA = projectStore["projectA"] or {}
if storedA["ScaleView:root"] ~= "Gb" or storedA["ScaleView:scale"] ~= "Major" then
  fail("picking a scale should write it into the project")
else
  print("  picking Gb Major writes root=Gb scale=Major into the project")
end

-- Only the scale: preferences are not project data.
chooseOption("Light Blue")
chooseOption("Simplify Note Names")
local keys = {}
for key in pairs(projectStore["projectA"]) do keys[#keys + 1] = key end
table.sort(keys)
if table.concat(keys, " ") ~= "ScaleView:root ScaleView:scale" then
  fail("only the scale belongs in the project, found " .. table.concat(keys, " "))
else
  print("  colour and note-name settings stay out of the project")
end
chooseOption("Simplify Note Names")   -- back to key spelling

-- Another project, with its own scale, and the icon follows when it becomes
-- the active one.
projectStore["projectB"] = {
  ["ScaleView:root"]  = "D",
  ["ScaleView:scale"] = "Dorian",
}
activeProject = "projectB"
frame()
if label() ~= "D Dorian" then
  fail("switching project should bring its scale, label reads " .. tostring(label()))
else
  print("  switching to another project brings its scale: " .. label())
end

activeProject = "projectA"
frame()
if label() ~= "Gb Major" then
  fail("switching back should restore that project's scale, got " .. tostring(label()))
else
  print("  and switching back restores the first: " .. label())
end

--[[  Switching project while notes are held used to throw. The project watcher
    renames the chord as the key changes, but it sits above the chord reader in
    the file and nothing was declared ahead of it, so the call found nil. The
    older tests never caught it because they switched project with nothing
    held. ]]
noteOn(C4); noteOn(C4 + 4); noteOn(C4 + 7)
frame()
activeProject = "projectB"
local switched, err = pcall(frame)
if not switched then
  fail("switching project while holding notes threw: " .. tostring(err))
else
  print("  switching project with notes held does not throw: " .. tostring(label()))
end
allNotesOff()
frame()
activeProject = "projectA"
frame()

-- A project that has never had a scale leaves what is showing alone.
activeProject = "projectC"
frame()
if label() ~= "Gb Major" then
  fail("a project with no saved scale should leave the icon alone, got " .. tostring(label()))
else
  print("  a project with no scale of its own changes nothing")
end

-- Reopening a project puts its own scale back, over whatever was used last.
activeProject = "projectB"
ext = {}
ext["ScaleViewPro:root"]  = "C"       -- the last scale used anywhere
ext["ScaleViewPro:scale"] = "Major"
drawn, texts = {}, {}
dofile(SCRIPT)
if label() ~= "D Dorian" then
  fail("the project's scale should beat the last one used, got " .. tostring(label()))
else
  print("  on load the project's scale beats the last one used globally")
end

-- Clearing removes it from the project rather than leaving a stale key.
chooseScale("Clear Scale")
local cleared = projectStore["projectB"]
if cleared["ScaleView:root"] ~= "" or cleared["ScaleView:scale"] ~= "" then
  fail("clearing the scale should clear it in the project too")
else
  print("  clearing the scale clears it in the project")
end

-- 13) Toggle state, so a toolbar button lights up while the script runs.
do
  local sawOn = false
  for _, flag in ipairs(actionOptions) do
    if flag & 4 == 4 then sawOn = true end
    if flag & 1 ~= 1 then
      fail("re-running the action should terminate this instance, flag " .. flag)
    end
  end
  if not sawOn then fail("the script should set its toggle state on at startup") end

  actionOptions = {}
  atexitHandler()
  if #actionOptions ~= 1 or actionOptions[1] & 8 ~= 8 then
    fail("the script should set its toggle state off when it exits")
  else
    print("toolbar toggle: on at startup with re-run set to terminate, off at exit")
  end
end

projectsOn = false

-- 14) The highlight colours. None of them may be the ring colour: the ring
--     around a played note is #FFF200, and a highlight of that would swallow
--     it where the two touch.
do
  local PALETTE = {
    {"Teal", {0.20, 0.80, 0.62}}, {"Orange", {0.98, 0.55, 0.15}},
    {"Light Green", {0.55, 0.87, 0.40}}, {"Light Blue", {0.40, 0.72, 0.98}},
    {"Light Pink", {0.98, 0.62, 0.78}}, {"White", {1.00, 1.00, 1.00}},
  }

  local RING_RGB = {1.00, 0.9492, 0.0000}   -- #FFF200, what COLOR_HELD holds

  chooseScale("C Major")

  for _, entry in ipairs(PALETTE) do
    local name, rgb = entry[1], entry[2]
    chooseOption(name)
    label()

    local lit = 0
    for _, circle in ipairs(drawn) do
      if circle.color[1] == rgb[1] and circle.color[2] == rgb[2] then lit = lit + 1 end
    end

    if lit ~= 7 then fail(name .. " lit " .. lit .. " circles, expected 7") end
    if rgb[1] == RING_RGB[1] and rgb[2] == RING_RGB[2] and rgb[3] == RING_RGB[3] then
      fail(name .. " is the colour the played-note ring uses")
    end
  end
  print(string.format("highlights: %d colours, none of them the ring's", #PALETTE))

  -- Gold was swapped out for White, so its option is gone from the menu.
  chooseOption(nil)
  if lastMenuStr and lastMenuStr:find("Gold", 1, true) then
    fail("Gold is still offered in the menu")
  end

  -- Someone whose saved colour was Gold falls back to the default rather
  -- than breaking, the same as when White, Purple and Red were dropped -
  -- which is the whole point of storing the choice by name.
  ext = {}
  ext["ScaleViewPro:highlight"] = "Gold"
  ext["ScaleViewPro:root"]  = "C"
  ext["ScaleViewPro:scale"] = "Major"
  projectsOn = false
  drawn, texts = {}, {}
  dofile(SCRIPT)
  label()
  local teal = 0
  for _, circle in ipairs(drawn) do
    if circle.color[1] == 0.20 and circle.color[2] == 0.80 then teal = teal + 1 end
  end
  if teal ~= 7 then
    fail("a saved Gold should fall back to the default, lit " .. teal .. " teal circles")
  else
    print("  a saved Gold falls back to the default")
  end
end

-- Docking uses the documented bitfield: bit 0 is "docked", the second byte is
-- the docker index, which REAPER keeps even while the window is undocked. A
-- window that remembers docker 2 while undocked reads as 0x200 - non-zero, but
-- not docked - so the toggle has to test the bit, not the whole value.
do
  local dockState = 0x200        -- undocked, but remembering docker 2
  gfx.dock = function(v, a)
    if v and v >= 0 then dockState = v end
    if a ~= nil then return dockState, 100, 100, 200, 100 end
    return dockState
  end

  chooseOption("Dock Window")

  if dockState & 1 ~= 1 then
    fail(string.format("toggling an undocked window that remembers a docker should dock it (state 0x%X)", dockState))
  elseif dockState >> 8 ~= 2 then
    fail(string.format("docking lost the docker index (state 0x%X)", dockState))
  else
    print(string.format("dock toggle: 0x200 -> 0x%X, docked in docker 2", dockState))
  end

  chooseOption("Dock Window")

  if dockState & 1 ~= 0 then
    fail(string.format("toggling again should undock (state 0x%X)", dockState))
  elseif dockState >> 8 ~= 2 then
    fail(string.format("undocking lost the remembered docker index (state 0x%X)", dockState))
  else
    print(string.format("dock toggle: back to 0x%X, docker index kept", dockState))
  end
end

-- Apple's HIG Foundations (decision 0013): every letter 7:1 on what it sits
-- on, none under 10 points, and both menus reachable from the keyboard.
do
  local function lin(c) return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4 end
  local function lum(c) return 0.2126 * lin(c[1]) + 0.7152 * lin(c[2]) + 0.0722 * lin(c[3]) end
  local function ratio(a, b)
    local x, y = lum(a), lum(b)
    if x < y then x, y = y, x end
    return (x + 0.05) / (y + 0.05)
  end
  local BG = {0.1375, 0.1532, 0.1806}

  local seq, sizes = {}, {}
  local circle, drawstr, setfont = gfx.circle, gfx.drawstr, gfx.setfont
  gfx.circle = function(x, y, r, fill, aa)
    if fill then seq[#seq + 1] = {fill = gfx._color} end
    return circle(x, y, r, fill, aa)
  end
  gfx.drawstr = function(s)
    seq[#seq + 1] = {text = s, color = gfx._color}
    return drawstr(s)
  end
  gfx.setfont = function(i, face, size)
    if size then sizes[#sizes + 1] = size end
    return setfont(i, face, size)
  end

  chooseScale("C Major")
  local function sweep(what)
    local low, names = {}, 0
    seq, sizes = {}, {}
    gfx.w = gfx.w + 1
    frame()
    local under = BG
    for _, e in ipairs(seq) do
      if e.fill then under = e.fill
      else
        local onCircle = under ~= BG
        if onCircle then names = names + 1 end
        local r = ratio(e.color, onCircle and under or BG)
        if r < 7 then low[#low + 1] = string.format("%s %.1f:1", e.text, r) end
        under = BG
      end
    end
    if #low > 0 then fail(what .. ": text under 7:1: " .. table.concat(low, ", ")) end
    return names
  end
  local names = sweep("default highlight")
  if names < 12 then fail("the contrast sweep should read twelve note names, read " .. names) end
  for _, colour in ipairs({"Teal", "Orange", "Light Green", "Light Blue", "Light Pink", "White"}) do
    chooseOption(colour)
    sweep(colour)
  end
  print("every note name and label is 7:1 or more, with every highlight")

  -- Never under 10 points, at the default size or squeezed into a small dock;
  -- a circle too small for that shows no name rather than an unreadable one.
  local small = {}
  for _, size in ipairs({{200, 100}, {150, 75}, {120, 60}, {90, 45}}) do
    gfx.w, gfx.h = size[1], size[2]
    sizes = {}
    frame()
    for _, s in ipairs(sizes) do
      if s < 10 then small[#small + 1] = size[1] .. "x" .. size[2] .. ": " .. s end
    end
  end
  gfx.w, gfx.h = 200, 100
  if #small > 0 then fail("text under 10 points: " .. table.concat(small, ", ")) end
  seq = {}
  gfx.w, gfx.h = 150, 75
  frame()
  local tiny = 0
  for _, e in ipairs(seq) do if e.text and #e.text <= 3 and e.text:match("^[A-G]") then tiny = tiny + 1 end end
  gfx.w, gfx.h = 200, 100
  frame()
  if tiny > 0 then fail("a 150x75 icon's circles are too small for a 10-point name, yet " .. tiny .. " were drawn") end
  print("no text under 10 points; a tiny icon drops the names")

  gfx.circle, gfx.drawstr, gfx.setfont = circle, drawstr, setfont

  -- S or Return opens the scale list, O the options, inside the window.
  local getchar, showmenu = gfx.getchar, gfx.showmenu
  local at
  gfx.showmenu = function(str)
    at = {gfx.x, gfx.y}
    return showmenu(str)
  end
  for _, k in ipairs({{115, "scale"}, {83, "scale"}, {13, "scale"}, {111, "options"}, {79, "options"}}) do
    settleMouse()
    gfx.mouse_x, gfx.mouse_y = -500, -500
    local sent = false
    gfx.getchar = function()
      if sent then return 0 end
      sent = true
      return k[1]
    end
    menuOpened, at = nil, nil
    frame()
    if menuOpened ~= k[2] then
      fail(string.format("key %d should open the %s menu, opened %s", k[1], k[2], tostring(menuOpened)))
    elseif not (at and at[1] >= 0 and at[1] <= gfx.w and at[2] >= 0 and at[2] <= gfx.h) then
      fail(string.format("a menu from key %d should open inside the window", k[1]))
    end
  end
  gfx.getchar, gfx.showmenu = getchar, showmenu
  settleMouse()
  print("S and Return open the scale list, O the options")
end

-- The system's own face (decision 0013, 21 October 2026): San Francisco when
-- getfont says it was given, then Segoe UI, else Arial - and every text after.
do
  local faces, setfont = {}, gfx.setfont
  gfx.setfont = function(i, face, size)
    if face then faces[#faces + 1] = face end
    return setfont(i, face, size)
  end
  for _, case in ipairs({
    {{"DejaVu Sans", "Arial"}, "Arial"},
    {{"Helvetica", ".AppleSystemUIFont", "Arial"}, ".AppleSystemUIFont"},
    {{"Arial", "Segoe UI"}, "Segoe UI"},
  }) do
    systemFaces = case[1]
    dofile(SCRIPT)
    faces = {}
    label()
    local wrong = {}
    for _, f in ipairs(faces) do if f ~= case[2] then wrong[#wrong + 1] = f end end
    if #faces == 0 then fail("no text was drawn to check the face")
    elseif #wrong > 0 then
      fail("with " .. table.concat(case[1], ", ") .. " the face should be " .. case[2]
           .. ", was " .. table.concat(wrong, ", "))
    end
  end
  gfx.setfont, systemFaces = setfont, {"DejaVu Sans", "Arial"}
  print("the system's own face where getfont says it was given, else Arial")
end

-- Every circle's outer edge is 3:1 or more on the background (Apple's floor
-- for a shape that means something): a lit one by its fill, an unlit one by
-- its rim. With every highlight.
do
  local function lin(c) return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4 end
  local function lum(c) return 0.2126 * lin(c[1]) + 0.7152 * lin(c[2]) + 0.0722 * lin(c[3]) end
  local BG = {0.1375, 0.1532, 0.1806}
  chooseScale("C Major")
  local faint, seen = {}, 0
  for _, colour in ipairs({"Teal", "Orange", "Light Green", "Light Blue", "Light Pink", "White"}) do
    chooseOption(colour)
    label()
    local outer = {}
    for _, c in ipairs(drawn) do
      if c.fill then
        local k = c.x .. "," .. c.y
        if not outer[k] or c.r > outer[k].r then outer[k] = c end
      end
    end
    for _, c in pairs(outer) do
      seen = seen + 1
      local a, b = lum(c.color), lum(BG)
      if a < b then a, b = b, a end
      local r = (a + 0.05) / (b + 0.05)
      if r < 3 then faint[#faint + 1] = string.format("%s %.1f:1", colour, r) end
    end
  end
  if seen < 72 then fail("the edge check saw " .. seen .. " circles, expected 72") end
  if #faint > 0 then fail("circles under 3:1 on the background: " .. table.concat(faint, ", ")) end
  print("every circle's edge is 3:1 or more on the background")
end

--[[  3g) A draw that nothing else settles goes to the root nearest above the
    key's own, counting up from it (decision 0015), so a chord and its key moved
    together keep the same reading. It went by pitch class from C, so they did
    not. And the 1st, 3rd and 5th degrees are the scale's own by letter: a
    five-note scale's third note is not its third (0016). ]]
print("a draw follows the key, and a short scale's degrees are its own:")
chooseScale("C Major")
expect({51, 53, 57, 59}, "F7b5/D#", "a dead draw, F7b5 or B7b5")
chooseScale("Db Major")
expect({52, 54, 58, 60}, "Gb7b5/E", "the same chord in the next key up, was C7b5/E")
chooseScale("C Major Pentatonic")
expect({59, 62, 67, 79}, "G", "its fifth is G, the fourth note of five")
expect({60, 64, 69, 81}, "Amin/C", "and A is its sixth")
chooseScale("C Minor Pentatonic")
expect({55, 58, 63, 75}, "Eb", "its third is Eb")
expect({57, 60, 65, 77}, "F/A", "and F its fourth")
chooseScale("C Major Blues")
expect({55, 59, 64, 76}, "Emin", "its third is E")
expect({55, 58, 63, 75}, "Eb/G", "Eb is the blue note beside it")
chooseScale("C Minor Blues")
expect({59, 62, 67, 79}, "G", "its fifth is G, not the flat fifth")
expect({57, 60, 65, 77}, "F/A", "and F its fourth")
chooseScale("Clear Scale")

--[[  The sustain pedal, channels, and the name waiting for the notes to
    settle (decision 0017). ]]
do
  print("the sustain pedal, channels and settling:")
  local function send(status, channel, first, second)
    pushEvent(string.char(status + channel - 1, first, second))
  end
  local function want(got, name, why)
    if got ~= name then fail(why .. ": '" .. tostring(got) .. "', expected '" .. name .. "'")
    else print("  " .. why .. ": " .. got) end
  end
  local none = play({})

  send(0xB0, 1, 64, 127)
  for _, n in ipairs({60, 64, 67}) do noteOn(n) end
  for _, n in ipairs({67, 64, 60}) do noteOff(n) end
  want(label(), "C", "keys let go with the pedal down are still named")
  send(0xB0, 1, 64, 0)
  want(label(), none, "until the pedal lifts")
  send(0xB0, 1, 64, 63) noteOn(60) noteOff(60)
  want(label(), none, "63 is up")

  for _, n in ipairs({60, 64, 67}) do noteOn(n) end
  send(0x90, 2, 60, 100) noteOff(60)
  want(label(), "C", "one channel letting go leaves the other's note")
  send(0xB0, 2, 123, 0)
  want(label(), "Emin(no5)", "a panic clears its own channel only")
  allNotesOff()
  label()

  local seen = {}
  local function look()
    gfx.w = gfx.w == 200 and 201 or 200
    frame()
    if texts[#texts] ~= seen[#seen] then seen[#seen + 1] = texts[#texts] end
  end
  look()
  for _, n in ipairs({60, 64, 67, 71}) do noteOn(n) look() end
  for _ = 1, 5 do look() end
  local shown = table.concat(seen, ", ")
  want(seen[#seen], "Cmaj7", "a rolled chord ends on its name")
  if #seen > 3 then fail("a rolled chord flashed names on the way: " .. shown)
  else print("  names shown while rolling four notes over 130 ms: " .. shown) end

  -- Landing within a frame or two of each other, as a played chord does.
  allNotesOff() label()
  seen = {}
  look()
  noteOn(60) noteOn(64) look() noteOn(67) noteOn(71) look()
  for _ = 1, 4 do look() end
  shown = table.concat(seen, ", ")
  want(shown, none .. ", Cmaj7", "a chord whose fingers land apart shows only itself")
  allNotesOff() label()
end

-- 0018 and 0019: devices, a history that loses events, input that comes and
-- goes, the reset, and literal inversions.
print("devices, lost history and lost input:")
do
  local C, E, G = string.char(0x90, 60, 100), string.char(0x90, 64, 100), string.char(0x90, 67, 100)
  local function chord(device) pushEvent(C, device) pushEvent(E, device) pushEvent(G, device) end
  local function want(got, name, why)
    if got ~= name then
      fail(why .. ": wanted " .. tostring(name) .. ", got " .. tostring(got))
    else
      print("  " .. why .. ": " .. tostring(name))
    end
  end
  local function fresh()
    history = {}
    pushEvent(string.char(0xB0, 123, 0)) label()
    ext, projectsOn = {}, false
    dofile(SCRIPT)
    for _ = 1, 12 do step() end
  end
  local none = "No scale selected"

  fresh()
  chord(0) label()
  pushEvent(E, 1) label()
  pushEvent(string.char(0x80, 64, 0), 1)
  want(label(), "C", "a second keyboard letting go of E leaves the first's")
  pushEvent(string.char(0xB0, 64, 127), 1)
  for _, n in ipairs({60, 64, 67}) do pushEvent(string.char(0x80, n, 0), 0) end
  want(label(), none, "and its pedal does not hold the first's notes")
  chord(0x10000)             -- the same device, flagged as control only
  label()
  for _, n in ipairs({60, 64, 67}) do pushEvent(string.char(0x80, n, 0), 0) end
  want(label(), none, "the control flag is not part of the device")

  -- Only the newest `keep` events survive, as in a ring.
  local function overwrite(keep)
    for i = #history, keep + 1, -1 do history[i] = nil end
  end

  fresh()
  chord() label()
  for _, n in ipairs({60, 64, 67}) do pushEvent(string.char(0x80, n, 0)) end
  for i = 1, 40 do pushEvent(string.char(0xE0, 0, i)) end
  overwrite(20)
  want(label(), none, "note-offs overwritten unread do not leave a chord stuck")

  chord() label()
  pushEvent(string.char(0x90, 71, 100))
  overwrite(1)
  want(label(), "Cmaj7", "old events going once they are read loses nothing")
  history = {}
  want(label(), "Cmaj7", "nor does an empty history")

  for i = 1, 40 do pushEvent(string.char(0xE0, 0, i)) end
  chord()
  overwrite(20)
  want(label(), "C", "what the history still holds is read again after a gap")

  local read = reaper.MIDI_GetRecentInputEvent
  reaper.MIDI_GetRecentInputEvent = function() error("gone") end
  want(label(), "MIDI input unavailable", "losing the input shows the error, not the chord")
  pushEvent(string.char(0x80, 64, 0))
  reaper.MIDI_GetRecentInputEvent = read
  for _ = 1, 40 do step() end
  want(label(), "C5", "and when it is back, what is still held is named")

  chooseOption("Reset Playing Notes")
  want(label(), none, "Reset Playing Notes forgets them")
  chord() label()
  local getchar = gfx.getchar
  gfx.getchar = function() return 114 end
  step()
  gfx.getchar = getchar
  want(label(), none, "and so does R")

  local function voicing(...)
    pushEvent(string.char(0xB0, 123, 0))
    for _, n in ipairs({...}) do pushEvent(string.char(0x90, n, 100)) end
    return label()
  end
  want(voicing(52, 55, 60, 72), "C", "E G C C is C")
  chooseOption("Show Literal Inversions")
  want(label(), "C/E", "and C/E with literal inversions, at once")
  want(voicing(48, 52, 55, 60), "C", "which leaves root position alone")
  want(voicing(52, 55, 60), "C/E", "and an inversion with nothing doubled")
  dofile(SCRIPT)
  for _ = 1, 12 do step() end
  want(voicing(52, 55, 60, 72), "C/E", "the setting survives a restart")
  chooseOption("Show Literal Inversions")
  want(label(), "C", "and turns off again")
  pushEvent(string.char(0xB0, 123, 0)) label()
end

-- 0020: the names every copy of the chord reader has to give.
print("the shared cases:")
do
  ext, projectsOn = {}, false
  dofile(SCRIPT)
  for _ = 1, 12 do step() end
  local count, wrong, scale = 0, 0, "-"
  for line in io.lines(HERE .. "/chord_cases.tsv") do
    local key, notes, name = line:match("^([^#\t][^\t]*)\t([^\t]*)\t(.*)$")
    if key then
      if key ~= scale then chooseScale(key) scale = key end
      history = {}
      pushEvent(string.char(0xB0, 123, 0))
      for n in notes:gmatch("%d+") do pushEvent(string.char(0x90, tonumber(n), 100)) end
      local got = label()
      count = count + 1
      if got ~= name then
        wrong = wrong + 1
        if wrong <= 5 then fail(key .. ", " .. notes .. ": wanted " .. name .. ", got " .. tostring(got)) end
      end
    end
  end
  if count < 5000 then fail("only " .. count .. " shared cases were read") end
  if wrong > 5 then fail("and " .. wrong - 5 .. " more shared cases") end
  if wrong == 0 then print("  all " .. count .. " read as they should") end
end


if failures > 0 then print(failures .. " FAILURE(S)") os.exit(1) end
print("PASS")
