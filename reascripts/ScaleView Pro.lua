--[[
 * ReaScript Name: ScaleView Pro
 * Description:    The twelve pitch classes drawn as circles - five black keys
 *                 on the top row over seven white keys on the bottom - with
 *                 the notes of the selected scale lit, the notes you play
 *                 ringed, and the chord you are holding named underneath.
 *
 *                 Note names are spelled for the key: each degree of a
 *                 seven-note scale takes the next letter of the alphabet and
 *                 whatever accidental that letter needs, so C# major reads
 *                 C# D# E# F# G# A# B# while Db major - the same seven notes -
 *                 reads Db Eb F Gb Ab Bb C.
 *
 *                 The chord is read rather than looked up. The third, fifth
 *                 and seventh give the quality, and whatever is left over is
 *                 described as sixths, ninths, elevenths and thirteenths, so
 *                 a voicing nobody thought to tabulate still comes out with a
 *                 name. Where two readings fit, the one with a complete triad
 *                 in it wins, and the odd notes hang off that.
 *
 *                 "Simplify Note Names" in the options menu turns that off
 *                 and names every note the way a piano key is named: sharps for
 *                 the black keys, and no double accidentals, so Bbb reads A and
 *                 Cb reads B. This is ScaleView Simple's naming, and the two
 *                 scripts merged into this one.
 * Instructions:   Run the script and play.
 *                 Click a circle for the scale list, click anywhere else for
 *                 a random scale and display options. Either mouse button
 *                 does the same thing.
 *                 Press S or Return for the scale list, O for the options,
 *                 D to dock/undock, R to forget the notes being held if one
 *                 is ever stuck, Esc or the window close box to exit.
 * Author:         kallums
 * Version:        1.4.0
 * Provides:       [main] .
--]]

------------------------------------------------------------------------------
-- Configuration
------------------------------------------------------------------------------

local SCRIPT_NAME  = "ScaleView Pro"
local EXT_SECTION  = "ScaleViewPro"

-- Read only when this script has no settings of its own, so the scale, colour,
-- window position and dock state survive the rename. The long tail of earlier
-- sections was dropped with it: the script had one user, whose settings had
-- already been migrated into the key below.
local EXT_LEGACY   = {"kallums_ScaleViewAlt2"}

local MIN_TEXT        = 10   -- points: Apple's smallest text on the Mac (decision 0013)
local MIN_NAME_RADIUS = 9    -- a circle this small still holds "Bbb" at MIN_TEXT
local FACE            = "Arial"  -- the system's own face once the window is open: pickFace()
local DEFAULT_W    = 200
local DEFAULT_H    = 100

-- Colours are 0..1 RGB triplets, tweak to taste.
local COLOR_BG        = {0.1375, 0.1532, 0.1806}  -- icon background, #23272e
local COLOR_OFF       = {0.2275, 0.2510, 0.2902}  -- note not in the selected scale, #3A404A
local COLOR_EDGE      = {0.4275, 0.4588, 0.5059}  -- rim of an unlit circle, #6D7581: 3.2:1 on the background (decision 0013)
local COLOR_LABEL     = {0.7492, 0.7727, 0.8080}  -- scale name text, #BFC5CE
local COLOR_TEXT_OFF  = {0.8667, 0.8824, 0.9059}  -- note name on an unlit circle, #DDE1E7: 8.0:1 (decision 0013)
local COLOR_TEXT_ON   = {0.0786, 0.0904, 0.1100}  -- note name on a lit circle, #14171c
local COLOR_HELD      = {1.00, 0.9492, 0.0000}  -- ring around a played note, always, #FFF200
local COLOR_CHORD     = {0.9492, 0.9570, 0.9688}  -- chord name, brighter than a scale name, #F2F4F7

--[[  Chord analysis, built rather than looked up.

  A chord symbol has two halves. The bottom half - third, fifth and seventh -
  is a closed vocabulary: those three can only combine so many ways, and each
  combination has a name musicians agree on. That half is a table, ordered by
  how common the quality is.

  The top half - sixths, ninths, elevenths, thirteenths and their alterations -
  is not closed, so it is described rather than matched. Whatever the bottom
  half did not account for is read off as an extension, which is why a voicing
  nobody thought to tabulate still comes out with a name.
]]

-- How exceptional each core quality is. Lower is commoner, and the whole
-- reading is chosen by adding this to what the extensions cost, so a plain
-- triad in an inversion beats an outlandish chord in root position.
local CORE_RANK = {
  ["maj/P/none"]  =  1, ["min/P/none"]  =  2,
  ["maj/P/b7"]    =  3, ["min/P/b7"]    =  4, ["maj/P/maj7"] =  5,
  ["min/b/b7"]    =  6, ["min/b/bb7"]   =  7, ["min/b/none"] =  8,
  ["maj/#/none"]  =  9,
  ["sus4/P/none"] = 10, ["sus2/P/none"] = 11,
  ["min/P/maj7"]  = 12,
  ["maj/#/b7"]    = 13, ["maj/b/b7"]    = 14, ["maj/#/maj7"] = 15,
  --[[  maj7b5 belongs in this list and was missing from it. The note above
      says every altered fifth carrying a seventh that musicians play is named
      here - 7b5, aug7, min7b5, maj7#5 - and players write maj7b5 constantly,
      as the Lydian tonic. Without it the quality paid RANK_UNNAMED plus
      RANK_TWICE_ODD, 37 before any slash, and lost to readings with no third
      in them at all: D D# G A read Dsus4b9 rather than D#maj7b5/D. ]]
  ["maj/b/maj7"]  = 16,
  ["sus4/P/b7"]   = 17, ["sus2/P/b7"]   = 18,
  ["sus4/P/maj7"] = 19, ["sus2/P/maj7"] = 20,

  --[[  A missing third is a different chord, not a thinner one, so these sit
      well below anything with a third in it.

      Below, and by more than a slash costs. A third-less shape with a perfect
      fifth is a real voicing - a seventh over a bare fifth is what a guitarist
      plays - but one whose fifth is *also* altered is odd twice over, exactly
      as RANK_TWICE_ODD has it for the qualities that keep their third. Those
      two sit past COST_INVERSION from an unnamed quality with a third in it
      (25), so D E A# reads Bb(b5)/E rather than E7b5(no3), the same way F A B
      reads F(b5) rather than B7b5(no3). The perfect-fifth pair are left where
      they were, which is what keeps C G Bb reading C7(no3). ]]
  ["none/P/b7"]   = 30, ["none/P/maj7"] = 31, ["none/P/none"] = 34,
  ["none/b/maj7"] = 41, ["none/b/b7"]   = 42,
}

--[[  A quality the table does not name is still ranked by the interval that
    decides most about a chord: the third. A real third - major or minor -
    keeps a chord readable however odd the rest of it is, so F A B reads
    F(b5) rather than losing to B7b5(no3), which has no third in it at all.
    A suspension is not a third but a stand-in for one, and a shape with
    neither is the last thing to reach for. ]]
local RANK_UNNAMED   = {maj = 25, min = 25, sus4 = 70, sus2 = 70, none = 90}
--[[  Except that a third only excuses one oddity. Every altered fifth carrying
    a seventh that musicians actually play is named in the table above - 7b5,
    aug7, min7b5, maj7#5 - so a combination that is not there is strange twice
    over, and should not win on the strength of its third alone. Without this
    C D Eb Gb Cb read CminMaj9b5. ]]
local RANK_TWICE_ODD =  12
--[[  A missing fifth is never spoken, but it is not equally unremarkable. A
    seventh chord is routinely voiced without one - that is the standard shell -
    while a triad with no fifth is two notes and a guess, so the two are
    charged differently. ]]
local RANK_NO_FIFTH  =  20  -- a triad that has lost its fifth
local RANK_NO_FIFTH7 =   4  -- a seventh chord voiced as a shell
local RANK_ELEVENTH  =   6  -- a sus4 carrying a seventh and a ninth: C11
local COST_INVERSION =  14  -- naming the bass after a slash
local COST_NATURAL   =   1  -- a ninth/eleventh/thirteenth the number implies
local COST_ADD       =   2  -- one that has to be spelled out as an add
local COST_CLASH     =   6  -- a natural eleventh fighting a major third
local COST_ALTERED   =   5  -- b9, #9, #11, b13 colouring a plain chord
--[[  An alteration that does not belong to the chord it is sitting on costs
    far more, because it usually means the root has been guessed wrong and the
    notes belong to some plainer chord standing on one of the others. A b9, a
    #9 and a b13 are the dominant's alterations: over a minor seventh or a
    plain triad they are not colours a musician hears. A sharpened eleventh is
    the exception - it is at home on almost anything with a perfect fifth -
    and any alteration over a fifth that is already altered is suspect. ]]
local COST_CLASHING  =  18
--[[  A suspension replaces the third rather than decorating it, so it does not
    carry added tones. "sus4 add6 add9" is not a chord anybody writes; those
    notes are an inversion of something with a third in it. ]]
local COST_SUS_EXTRA =  12
local COST_SIXTH     =   4  -- enough that C E A stays Amin/C
--[[  A minor sixth is charged one more than any other, because it is the one
    sixth that is also something else: A C E F# is Amin6 and it is equally the
    half-diminished on its third, F#min7b5. Those two readings tie exactly at
    4, and the half-diminished is the name Scaler prints, the name jazznet's
    labels carry, and the name some 880 analyst labels across DCML and When in
    Rome give it. One point settles the tie without touching any other sixth. ]]
local COST_MIN_SIXTH =   5

--[[  Reading the intervals present into a third, a fifth and a seventh.

    Where both a flattened and a raised fifth are sounding, which one is *the*
    fifth is a real choice and not a lookup, so `preferSharpFive` lets the
    caller ask for the other reading and cost them both. C E F# G# B was named
    Cmaj7b5b13 because the flattened fifth was taken greedily, leaving the G#
    to be described as a b13 over a chord that is not at home with one; read
    the other way round it is Cmaj7#5#11, which costs 14 less. ]]
local function core(has, preferSharpFive)
  local third, fifth, seventh
  local used = {[0] = true}

  if     has[4] then third, used[4] = "maj",  true
  elseif has[3] then third, used[3] = "min",  true
  elseif has[5] then third, used[5] = "sus4", true
  elseif has[2] then third, used[2] = "sus2", true
  else               third = "none" end

  if has[7] then fifth, used[7] = "P", true
  elseif has[6] and has[8] and preferSharpFive then fifth, used[8] = "#", true
  elseif has[6] then fifth, used[6] = "b", true
  elseif has[8] then fifth, used[8] = "#", true
  else               fifth = "none" end

  -- A diminished triad takes the 9 as a doubly flattened seventh.
  if     has[10] then seventh, used[10] = "b7",   true
  elseif has[11] then seventh, used[11] = "maj7", true
  elseif third == "min" and fifth == "b" and has[9] then
                      seventh, used[9]  = "bb7",  true
  else                seventh = "none" end

  return third, fifth, seventh, used
end

-- The name of a core quality. Most are built from their parts; the handful
-- with names of their own are named.
local SPECIAL = {
  ["min/b/none"] = "dim",  ["min/b/bb7"]  = "dim7", ["min/b/b7"] = "min7b5",
  ["maj/#/none"] = "aug",  ["maj/#/b7"]   = "aug7", ["maj/#/maj7"] = "maj7#5",
  ["maj/b/b7"]   = "7b5",  ["min/P/maj7"] = "minMaj7", ["min/none/maj7"] = "minMaj7",
}

local function coreName(third, fifth, seventh)
  local special = SPECIAL[third .. "/" .. fifth .. "/" .. seventh]
  if special then return special end

  local base = (third == "min" and "min") or (third == "sus4" and "sus4")
            or (third == "sus2" and "sus2") or ""
  local sev  = (seventh == "b7" and "7") or (seventh == "bb7" and "dim7")
            or (seventh == "maj7" and (third == "min" and "Maj7" or "maj7")) or ""
  local alt  = (fifth == "b" and "b5") or (fifth == "#" and "#5") or ""

  -- Sevenths are written before a sus, not after it: 7sus4, never sus47.
  local name = (third == "sus4" or third == "sus2") and (sev .. base)
                                                     or (base .. sev)
  name = name .. alt
  -- A bare altered fifth has to be bracketed or the symbol reads as a note
  -- name: C(b5) is a chord on C, Cb5 looks like one on C flat.
  if name == alt and alt ~= "" then name = "(" .. alt .. ")" end
  return name
end

local function rankOf(third, fifth, seventh)
  if fifth == "none" then
    local rank = CORE_RANK[third .. "/P/" .. seventh] or RANK_UNNAMED[third]
    return rank + (seventh == "none" and RANK_NO_FIFTH or RANK_NO_FIFTH7)
  end
  local rank = CORE_RANK[third .. "/" .. fifth .. "/" .. seventh]
  if rank then return rank end
  return RANK_UNNAMED[third] + (seventh ~= "none" and RANK_TWICE_ODD or 0)
end

-- What is left over once the core has taken its notes.
-- interval -> {how it is written, whether it is an alteration, which degree}
local EXTENSION = {
  [1] = {"b9",  true},  [2] = {"9",  false, 9},  [3] = {"#9",  true},
  [5] = {"11",  false, 11}, [6] = {"#11", true}, [8] = {"b13", true},
}

local function analyseAs(has, root, bass, preferSharpFive)
  local third, fifth, seventh, used = core(has, preferSharpFive)
  local rank = rankOf(third, fifth, seventh)
  local name, cost = coreName(third, fifth, seventh), rank

  local naturals, altered, sixth = {}, {}, false
  local asEleventh = false  -- read as an 11 chord, so not a suspension at all
  for i = 1, 11 do
    if has[i] and not used[i] then
      if i == 9 then
        if seventh == "none" then sixth = true else naturals[13] = true end
      else
        local ext = EXTENSION[i]
        if ext and ext[2] then altered[#altered + 1] = ext[1]
        elseif ext then naturals[ext[3]] = true
        else
          -- Only 11 can arrive here: core() always takes 4, 7 and 10 when they
          -- are present, and 9 was dealt with above. So this is the major
          -- seventh left over when a flattened one took the seventh's place.
          altered[#altered + 1] = "maj7"
        end
      end
    end
  end

  if seventh ~= "none" and seventh ~= "bb7" then
    --[[  With a seventh underneath, the highest natural extension names the
        chord - but a stacked number claims everything under it, so it may only
        be used when the ninth is actually being played. Hutchinson's chord
        list (Music Theory for the 21st-Century Classroom, 31.4) prints Cm11
        and Cm7(11) side by side, six noteheads against five: the first has the
        ninth in it, the second does not. So a ninth that is not there is named
        in brackets after the seventh instead of being swallowed by a number.

        A natural eleventh over a major third is the other exception: it
        clashes, so it is bracketed rather than promoted whatever else is
        present. ]]
    --[[  A ninth that has been altered still fills its place in the stack: the
        same list prints C13sus(b9) with six noteheads, the b9 standing where
        the natural ninth would. So a b9 or a #9 lets the number rise too. ]]
    local ninth = naturals[9]
    for _, token in ipairs(altered) do
      if token == "b9" or token == "#9" then ninth = true end
    end

    local number
    if ninth and naturals[13] then number = 13
    elseif ninth and naturals[11] and third ~= "maj" then number = 11
    elseif naturals[9] then number = 9 end

    if third == "sus4" and seventh == "b7" and naturals[9]
       and (fifth == "P" or fifth == "none") then
      -- A sus4 carrying a seventh and a ninth is how an eleventh chord is
      -- voiced - the third is left out precisely because it would clash with
      -- the eleventh - so it is named as one rather than as a suspension.
      name, number, asEleventh = "11", 11, true
      naturals[11] = true
      cost = RANK_ELEVENTH + (fifth == "none" and RANK_NO_FIFTH7 or 0)
    elseif number then
      name = name:gsub("7", tostring(number), 1)
    end

    local spare = {}
    for _, degree in ipairs({9, 11, 13}) do
      if naturals[degree] then
        local implied = number and degree <= number
                        and not (degree == 11 and third == "maj")
        if implied then cost = cost + COST_NATURAL
        else
          cost = cost + (degree == 11 and third == "maj" and COST_CLASH or COST_ADD)
          spare[#spare + 1] = degree
        end
      end
    end
    -- Everything the number did not account for, bracketed as the chord lists
    -- print it: Cm7(11), C7(13), C7(11,13).
    if #spare > 0 then name = name .. "(" .. table.concat(spare, ",") .. ")" end
  else
    -- No seventh, so nothing stacks: everything above the triad is an add.
    if sixth then
      cost = cost + ((third == "min" and fifth == "P") and COST_MIN_SIXTH
                                                        or COST_SIXTH)
      --[[  The sixth stands where a seventh would, so the symbol is rebuilt
          around it rather than having a 6 pasted on the end. An altered fifth
          has to survive that: C Eb G# A is min6#5, and naming it Cmin6 claims
          a perfect fifth that is not being played. ]]
      local mark = (fifth == "b" and "b5") or (fifth == "#" and "#5") or ""
      if naturals[9] and (third == "maj" or third == "min") then
        naturals[9] = nil
        name = (third == "min" and "min6/9" or "6/9") .. mark
        cost = cost + COST_ADD
      elseif third == "min"  then name = "min6" .. mark
      elseif third == "maj"  then name = (fifth == "#" and "aug6") or ("6" .. mark)
      elseif third == "none" then name = "6" .. mark
      else name = name .. "(add6)" end
    end
    --[[  A diminished seventh carrying a ninth is a dim9, not a dim7 with a
        note stuck on the end. The number rises the way it does under every
        other seventh - the bb7 only sat in the "no seventh" branch here
        because it is spelled as a sixth - and Cdim9 is what the chord lists
        and Scaler both print. ]]
    --  Only the spelling changes. It still costs what an added tone costs, so
    --  which reading wins is untouched: this renames, it does not re-rank.
    if seventh == "bb7" and naturals[9] then
      naturals[9] = nil
      name = name:gsub("dim7", "dim9", 1)
      cost = cost + COST_ADD
    end
    for _, degree in ipairs({9, 11, 13}) do
      if naturals[degree] then
        cost = cost + (degree == 11 and third == "maj" and COST_CLASH or COST_ADD)
        name = name .. (name == "" and "add" or "Add") .. degree
      end
    end
  end

  --[[  An alteration is written straight onto the symbol - C7b9, Cmin#11 -
      except where that would read as a note name. "C#11" is a chord on C#,
      so a bare triad says add instead: Cadd#11. ]]
  --[[  Alt 2 differs from Alt here, and only here. Alt asks whether an
      alteration belongs to the chord under it, and only a dominant is at home
      with a b9, a #9 or a b13. Alt 2 also accepts a complete triad - a real
      third with a perfect fifth underneath it - which is what Scaler 3 does:
      given the choice it names the chord that has a whole triad in it and
      hangs the odd notes off that, rather than the thinner reading that needs
      fewer of them. C D Eb Gb Cb is the case that separates them: Alt reads
      D13b9/C, Alt 2 and Scaler read Cbaddb9#9/C. ]]
  local dominant = third == "maj" and seventh == "b7"
  local triad = (third == "maj" or third == "min") and fifth == "P"
  for _, token in ipairs(altered) do
    --[[  A b13 is excluded from the concession, and measurably so. It is the
        one alteration whose note is almost always a chord tone of something
        plainer: E G B with a C in it is Cmaj7 in first inversion, not Emin
        wearing a b13. Letting a complete triad take one cost 207 misnamed
        sonorities across the Bach chorales and 7 points of accuracy on
        inverted jazz voicings, and bought nothing - the chord Alt 2 exists
        for, Cb maj b9 #9, carries a b9 and a #9, not a b13. ]]
    --[[  An altered fifth is no bar on a dominant standing on its own root.
        A b9 or #9 over a b5 or #5 usually means the root has been guessed
        wrong, but over a major third and a flat seventh with the root in the
        bass it is the altered dominant - 7#5b9, 7b5#9, 7b9b13 - which every
        lead sheet writes. Barring it read C7#5b9 as A#min9b5/C. Only from the
        bass, because that is how the chord is played - the bass takes the
        root, the hands take the alterations - and allowing it from an
        inversion as well read F A C G C# over C as Aaug7#9/C, a #9 in the
        bass, and moved 790 names in the sweep where this moves 455. ]]
    local plainFifth = fifth ~= "b" and fifth ~= "#"
    local athome = token ~= "maj7"
                   and ((dominant and (plainFifth or root == bass))
                        or (plainFifth and (token == "#11"
                                            or (triad and token ~= "b13"))))

    --[[  A flattened sixth is a b13 only when a seventh is under it. Without
        one it is an added flat sixth, exactly as a natural sixth is a 6 rather
        than a 13 - "C#(add b6) means a C# major triad with the b6 added"
        (Hutchinson, Music Theory for the 21st-Century Classroom, 31.1-31.2).
        Only the printed name changes: the cost still reads it as a b13, which
        is what keeps E G B C reading Cmaj7/E rather than Emin wearing one. ]]
    --[[  Both sevenths at once is a semitone cluster rather than a colour, and
        it turns up in real music as a passing note against a seventh chord -
        G B D F with an F# over it, 83 voicings across the Beethoven quartets
        and the Chopin mazurkas. Bracket it, or the two seventh names run
        together into "G7maj7", which is not a symbol anybody could read. ]]
    local shown = (token == "b13" and seventh == "none") and "b6"
                  or (token == "maj7" and "(maj7)") or token
    cost = cost + (athome and COST_ALTERED or COST_CLASHING)
    name = name .. ((name == "" and seventh == "none") and "add" or "") .. shown
  end

  if (third == "sus4" or third == "sus2") and not asEleventh then
    local carried = #altered
    for _, degree in ipairs({9, 11, 13}) do
      if naturals[degree] then carried = carried + 1 end
    end
    if sixth then carried = carried + 1 end
    cost = cost + carried * COST_SUS_EXTRA
  end

  --[[  A missing third is the one omission that has to be said out loud, and
      it is said last, so the symbol reads as a chord with a note taken out of
      it: maj7b5(no3), not maj7(no3)b5. A bare fifth with nothing above it is
      the one chord that is only its root and fifth. ]]
  if third == "none" then name = (name == "" and "5" or name .. "(no3)") end

  if root ~= bass then cost = cost + COST_INVERSION end
  -- Two readings can cost the same - Emin6 and C#min7b5 are the same four
  -- notes - so the commoner quality settles it rather than the loop order.
  return name, cost, rank
end

--[[  With both fifths sounding and no perfect one between them, neither is
    obviously the fifth, so both readings are costed and the cheaper wins.
    Everywhere else there is nothing to choose and the second reading is not
    even built. ]]
local function analyse(has, root, bass)
  local name, cost, rank = analyseAs(has, root, bass, false)
  if has[6] and has[8] and not has[7] then
    local altName, altCost, altRank = analyseAs(has, root, bass, true)
    if altCost < cost then return altName, altCost, altRank end
  end
  return name, cost, rank
end

-- Highlight colours offered in the menu. The first is the default.
-- Keep these pale: the note names drawn on top of them are dark. There is
-- deliberately nothing here that the ring around a played note could hide in.
-- That ring is #FFF200, so the colour to keep out is a yellow. White is the
-- nearest the palette comes, and reads 1.2:1 against it where the two touch -
-- which is only the antialiased edge: both strokes sit outside the circle.
local HIGHLIGHTS = {
  {name = "Teal",        rgb = {0.20, 0.80, 0.62}},
  {name = "Orange",      rgb = {0.98, 0.55, 0.15}},
  {name = "Light Green", rgb = {0.55, 0.87, 0.40}},
  {name = "Light Blue",  rgb = {0.40, 0.72, 0.98}},
  {name = "Light Pink",  rgb = {0.98, 0.62, 0.78}},
  {name = "White",       rgb = {1.00, 1.00, 1.00}},
}

------------------------------------------------------------------------------
-- Musical data
------------------------------------------------------------------------------

-- Pitch classes: 0 = C ... 11 = B. These plain names are used for the notes
-- that are *outside* the selected scale, where the key implies no spelling.
local SHARP_NAMES = {"C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"}
local FLAT_NAMES  = {"C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"}

-- The seven letters and the pitch class each one names on its own.
local LETTERS    = {"C", "D", "E", "F", "G", "A", "B"}
local LETTER_PCS = {  0,   2,   4,   5,   7,   9,  11}

local ACCIDENTALS = {[-2] = "bb", [-1] = "b", [0] = "", [1] = "#", [2] = "x"}

-- Roots offered in the scale list: both spellings of every pitch class, plus
-- Cb. C# major and Db major are the same seven notes spelled differently, so
-- each needs its own entry. letter is an index into LETTERS.
local ROOTS = {
  {name = "C",  letter = 1, acc =  0},
  {name = "C#", letter = 1, acc =  1},
  {name = "Db", letter = 2, acc = -1},
  {name = "D",  letter = 2, acc =  0},
  {name = "D#", letter = 2, acc =  1},
  {name = "Eb", letter = 3, acc = -1},
  {name = "E",  letter = 3, acc =  0},
  {name = "F",  letter = 4, acc =  0},
  {name = "F#", letter = 4, acc =  1},
  {name = "Gb", letter = 5, acc = -1},
  {name = "G",  letter = 5, acc =  0},
  {name = "G#", letter = 5, acc =  1},
  {name = "Ab", letter = 6, acc = -1},
  {name = "A",  letter = 6, acc =  0},
  {name = "A#", letter = 6, acc =  1},
  {name = "Bb", letter = 7, acc = -1},
  {name = "B",  letter = 7, acc =  0},
  {name = "Cb", letter = 1, acc = -1},
}

-- Bottom row: the seven white keys of an octave
local WHITE_PCS = {0, 2, 4, 5, 7, 9, 11}

-- Top row: the five black keys of an octave
local BLACK_PCS = {1, 3, 6, 8, 10}

-- Which white-key gap each black key sits above (1 = between white 1 and 2).
-- C#=1, D#=2, (no black key between E and F), F#=4, G#=5, A#=6
local BLACK_SLOTS = {1, 2, 4, 5, 6}

-- Scale definitions as semitone offsets from the root.
-- Scale definitions. intervals are semitones from the root; letters are how
-- many letter-names each degree sits above the root letter, which is what
-- makes the spelling come out right. A seven-note scale simply walks the
-- letters in order (0..6); the others follow the conventional spelling, so
-- major blues repeats a letter for its b3 and 3 (C D Eb E G A) and the
-- diminished scales repeat one letter across their eight notes.
local SCALES = {
  {name = "Major",            intervals = {0, 2, 4, 5, 7, 9, 11},
                              letters   = {0, 1, 2, 3, 4, 5,  6}},
  {name = "Minor (Natural)",  intervals = {0, 2, 3, 5, 7, 8, 10},
                              letters   = {0, 1, 2, 3, 4, 5,  6}},
  {name = "Harmonic Minor",   intervals = {0, 2, 3, 5, 7, 8, 11},
                              letters   = {0, 1, 2, 3, 4, 5,  6}},
  {name = "Ionian",           intervals = {0, 2, 4, 5, 7, 9, 11},
                              letters   = {0, 1, 2, 3, 4, 5,  6}},
  {name = "Dorian",           intervals = {0, 2, 3, 5, 7, 9, 10},
                              letters   = {0, 1, 2, 3, 4, 5,  6}},
  {name = "Phrygian",         intervals = {0, 1, 3, 5, 7, 8, 10},
                              letters   = {0, 1, 2, 3, 4, 5,  6}},
  {name = "Lydian",           intervals = {0, 2, 4, 6, 7, 9, 11},
                              letters   = {0, 1, 2, 3, 4, 5,  6}},
  {name = "Mixolydian",       intervals = {0, 2, 4, 5, 7, 9, 10},
                              letters   = {0, 1, 2, 3, 4, 5,  6}},
  {name = "Aeolian",          intervals = {0, 2, 3, 5, 7, 8, 10},
                              letters   = {0, 1, 2, 3, 4, 5,  6}},
  {name = "Major Pentatonic", intervals = {0, 2, 4, 7, 9},
                              letters   = {0, 1, 2, 4, 5}},
  {name = "Minor Pentatonic", intervals = {0, 3, 5, 7, 10},
                              letters   = {0, 2, 3, 4,  6}},
  {name = "Major Blues",      intervals = {0, 2, 3, 4, 7, 9},
                              letters   = {0, 1, 2, 2, 4, 5}},
  {name = "Minor Blues",      intervals = {0, 3, 5, 6, 7, 10},
                              letters   = {0, 2, 3, 4, 4,  6}},
  {name = "Whole Tone",       intervals = {0, 2, 4, 6, 8, 10},
                              letters   = {0, 1, 2, 3, 4,  5}},
  {name = "Diminished Whole-Half", intervals = {0, 2, 3, 5, 6, 8, 9, 11},
                                   letters   = {0, 1, 2, 3, 4, 5, 5,  6}},
  {name = "Diminished Half-Whole", intervals = {0, 1, 3, 4, 6, 7, 9, 10},
                                   letters   = {0, 1, 2, 2, 3, 4, 5,  6}},
}


------------------------------------------------------------------------------
-- State
------------------------------------------------------------------------------

local state = {
  root      = nil,   -- index into ROOTS, or nil when no scale is selected
  scale     = nil,   -- index into SCALES, or nil
  showNames = true,  -- draw note names inside the circles
  simpleNames = false, -- name notes as piano keys rather than for the key
  literalInversions = false, -- the lowest note is always the bass (decision 0019)
  highlight = 1,     -- index into HIGHLIGHTS
}

local active = {}    -- active[pitchClass] = true when that note is in the scale
local names  = {}    -- names[pitchClass] = how to spell it in the current key

local keyUsesFlats = false -- whether the selected key spells its notes as flats

--[[  Which notes are sounding: the keys down, and the ones let go while their
    channel's sustain pedal was held. Each channel of each MIDI device is kept
    apart, so one part, or one keyboard, letting a note go leaves another's
    sounding (decision 0018). `held` is all of them
    together and is what the rings follow; `settled` is what `held` was once
    the notes last came to rest, and is what the chord is named from
    (decision 0017). ]]
local channels  = {} -- channels[device * 16 + channel] = {down = {}, sustained = {}, pedal = bool}
local held      = {} -- held[midiNote] = true while the note is sounding
local settled   = {} -- the same, once the notes stopped changing
--[[  Fingers never land together, and never lift together either, so naming
    every set of notes on the way flashes chords nobody played: C E G B passes
    through Cmaj(no5) and C. The name waits until the notes have been still
    this long, or this long since they began to change, so a run or a trill is
    still named as it goes. The rings do not wait. ]]
local SETTLE_SECONDS  = 0.050
local LONGEST_SECONDS = 0.150
local notesBegan, notesChanged = nil, nil   -- time_precise(), nil when at rest
local chordName = nil   -- what the settled notes spell, or nil when nothing is sounding

-- Declared here because the project watcher renames the chord when the key
-- changes, and it is defined above the chord reader it has to call.
local detectChord

--[[  Naming a chord needs a key to settle the readings that are a genuine
    draw, and the script starts with no scale chosen. Rather than go quiet
    until one is picked, it reads those draws as if the key were C major.

    Nothing on the icon says so - with no scale selected no circle lights up,
    exactly as before - and choosing C major from the menu gives identical
    names, which is the property `tests/test_scaleview_pro.lua` checks over
    every three- and four-note voicing. C major is the right one to assume
    because it is also what the note names already fall back to: no
    accidentals, so the twelve read C C# D D# E F F# G G# A A# B either way. ]]
local ASSUMED_KEY = {[0] = true, [2] = true, [4] = true, [5] = true,
                     [7] = true, [9] = true, [11] = true}
-- The same assumption's first, third and fifth degrees, for the doubled-degree
-- rule below. Change the assumed key and this has to change with it.
local ASSUMED_TONIC = {[0] = true, [4] = true, [7] = true}
local lastEventSeq = nil -- newest input event already applied
local midiFailed = false -- set while the input history cannot be read at all
local midiRetryAt = 0    -- time_precise() when to try reading it again
local MIDI_RETRY_SECONDS = 1

local MOUSE_BUTTONS = 1 | 2 | 64   -- left, right, middle; the rest are modifiers

-- How long after a menu closes to keep ignoring the mouse. The click that
-- chose the item reaches the window afterwards, and not always in the very
-- next frame, so waiting for the buttons to come up is not enough on its own.
local MENU_SETTLE_SECONDS = 0.25

local prevMouseCap  = 0
local settlingMouse = false   -- true from a menu closing until the mouse is idle
local menuClosedAt  = -1      -- time_precise() when the last menu closed
local pressActive   = false   -- a press began on the icon and has not ended
local pressX, pressY = 0, 0   -- where it began, which decides the menu
local needRedraw   = true
local lastW, lastH, lastDock

------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------

-- Reads a saved setting, falling back to the section used under the earlier
-- name so a rename doesn't reset an existing install's scale, window position
-- or dock state.
local function getSetting(key)
  local value = reaper.GetExtState(EXT_SECTION, key)
  local i = 1
  while value == "" and EXT_LEGACY[i] do
    value = reaper.GetExtState(EXT_LEGACY[i], key)
    i = i + 1
  end
  return value
end

local function setColor(c)
  gfx.set(c[1], c[2], c[3], 1)
end

local function rootPitch(root)
  return (LETTER_PCS[root.letter] + root.acc) % 12
end

-- Spell pitch class pc using the given letter, e.g. letter G and pc 6 gives
-- "Gb". Returns nil when that would need more than a double accidental, which
-- only happens in spellings nobody writes.
local function spellAs(letter, pc)
  letter = (letter - 1) % 7 + 1
  local offset = ((pc - LETTER_PCS[letter] + 6) % 12) - 6   -- -6..+5, 0 = natural
  local accidental = ACCIDENTALS[offset]
  if not accidental then return nil end
  return LETTERS[letter] .. accidental
end

-- Two naming schemes. By default a note is named for the key it is in, which
-- is what makes Gb major read Gb Ab Bb Cb Db Eb F. With "Simplify Note Names"
-- on, every note is named the way its piano key is: sharps for the black keys
-- and never a double accidental, so Bbb reads A, Gx reads A and Cb reads B.
local function noteName(pc)
  if state.simpleNames then return SHARP_NAMES[pc + 1] end
  return names[pc] or SHARP_NAMES[pc + 1]
end

local function highlightColor()
  return HIGHLIGHTS[state.highlight].rgb
end

-- Recalculate which pitch classes are lit for the current selection.
local function refreshActive()
  active, names = {}, {}
  keyUsesFlats = false
  if not (state.root and state.scale) then return end

  local root  = ROOTS[state.root]
  local rootPc = rootPitch(root)
  local scale = SCALES[state.scale]
  local sharps, flats = 0, 0

  for degree, interval in ipairs(scale.intervals) do
    local pc = (rootPc + interval) % 12
    local name = spellAs(root.letter + scale.letters[degree], pc)
    active[pc] = true
    names[pc]  = name
    if name then
      if name:find("#") or name:find("x") then sharps = sharps + 1 end
      if name:find("b", 2) then flats = flats + 1 end   -- skip the note letter B
    end
  end

  -- The notes outside the scale have no spelling of their own, so name them
  -- in whichever direction the key leans.
  keyUsesFlats = flats > sharps
  local outside = keyUsesFlats and FLAT_NAMES or SHARP_NAMES
  for pc = 0, 11 do
    if not names[pc] then names[pc] = outside[pc + 1] end
  end
end

local function displayLabel()
  if chordName then return chordName, true end
  if midiFailed then return "MIDI input unavailable", false end
  if state.root and state.scale then
    return ROOTS[state.root].name .. " " .. SCALES[state.scale].name, false
  end
  return "No scale selected", false
end

local function saveState()
  -- Stored by name throughout, so reordering a table cannot repoint a saved
  -- choice at a different entry.
  reaper.SetExtState(EXT_SECTION, "root",  state.root  and ROOTS[state.root].name   or "", true)
  reaper.SetExtState(EXT_SECTION, "scale", state.scale and SCALES[state.scale].name or "", true)
  reaper.SetExtState(EXT_SECTION, "shownames",   state.showNames and "1" or "0", true)
  reaper.SetExtState(EXT_SECTION, "simplenames", state.simpleNames and "1" or "0", true)
  reaper.SetExtState(EXT_SECTION, "literalinversions", state.literalInversions and "1" or "0", true)
  reaper.SetExtState(EXT_SECTION, "highlight", HIGHLIGHTS[state.highlight].name, true)
end

-- The scale belongs to the project, not to the user: SetProjExtState stores it
-- inside the .RPP, so each project reopens in its own key. Everything else -
-- colour, note names, window - stays global, because those are preferences
-- rather than anything about the music.
local PROJECT_SECTION = "ScaleView"
-- What the section was called before the scripts lost their kallums_ prefix.
-- Read when a project has nothing under the name above, so a project saved
-- earlier still opens in its own key; the next change writes it across.
local PROJECT_LEGACY  = "kallums_ScaleView"

local currentProject = nil   -- the project the scale on screen came from

local function projectApiAvailable()
  return reaper.EnumProjects and reaper.GetProjExtState and reaper.SetProjExtState
end

local function activeProject()
  if not projectApiAvailable() then return nil end
  return reaper.EnumProjects(-1)
end

local function lookupNamed(list, saved)
  for i, entry in ipairs(list) do
    if entry.name == saved then return i end
  end
end

-- Writes the scale into the project. This marks the project as edited, which
-- is the cost of the project remembering it.
local function saveProjectScale()
  local project = activeProject()
  if not project then return end

  reaper.SetProjExtState(project, PROJECT_SECTION, "root",
    state.root and ROOTS[state.root].name or "")
  reaper.SetProjExtState(project, PROJECT_SECTION, "scale",
    state.scale and SCALES[state.scale].name or "")
end

-- The scale this project was left in, or nil when it has never had one.
local function projectScale(project)
  if not project then return nil end

  local _, rootName  = reaper.GetProjExtState(project, PROJECT_SECTION, "root")
  local _, scaleName = reaper.GetProjExtState(project, PROJECT_SECTION, "scale")

  if (rootName or "") == "" and (scaleName or "") == "" then
    _, rootName  = reaper.GetProjExtState(project, PROJECT_LEGACY, "root")
    _, scaleName = reaper.GetProjExtState(project, PROJECT_LEGACY, "scale")
  end

  local root  = lookupNamed(ROOTS,  rootName or "")
  local scale = lookupNamed(SCALES, scaleName or "")

  if root and scale then return root, scale end
  return nil
end

local function loadState()
  local function lookup(list, saved)
    for i, entry in ipairs(list) do
      if entry.name == saved then return i end
    end
  end

  state.root  = lookup(ROOTS,  getSetting("root"))
  state.scale = lookup(SCALES, getSetting("scale"))
  state.highlight = lookup(HIGHLIGHTS, getSetting("highlight")) or 1
  if getSetting("shownames") == "0" then state.showNames = false end
  if getSetting("simplenames") == "1" then state.simpleNames = true end
  if getSetting("literalinversions") == "1" then state.literalInversions = true end

  -- A root without a scale, or the other way round, would light nothing.
  if not (state.root and state.scale) then state.root, state.scale = nil, nil end

  -- A scale saved in the project wins over the last one used anywhere, so
  -- reopening a project puts its own key back on screen.
  currentProject = activeProject()
  local root, scale = projectScale(currentProject)
  if root then state.root, state.scale = root, scale end

  refreshActive()
end

-- Following the project the user is looking at: switching tab, or opening
-- another project, brings that project's scale with it. A project that has
-- never had one is left showing whatever is already up rather than blanking.
local function followProjectChange()
  local project = activeProject()
  if not project or project == currentProject then return false end

  currentProject = project

  local root, scale = projectScale(project)
  if not root then return false end
  if root == state.root and scale == state.scale then return false end

  state.root, state.scale = root, scale
  refreshActive()
  chordName = detectChord()
  return true
end

local function saveWindowState()
  local dock, x, y, w, h = gfx.dock(-1, 0, 0, 0, 0)
  reaper.SetExtState(EXT_SECTION, "wnd", table.concat({dock, x, y, w, h}, " "), true)
end

local function loadWindowState()
  local dock, x, y, w, h = getSetting("wnd"):match(
    "(-?%d+) (-?%d+) (-?%d+) (-?%d+) (-?%d+)")
  if not dock then return 0, nil, nil, DEFAULT_W, DEFAULT_H end
  w, h = tonumber(w), tonumber(h)
  if w < 60 then w = DEFAULT_W end
  if h < 40 then h = DEFAULT_H end
  return tonumber(dock), tonumber(x), tonumber(y), w, h
end

------------------------------------------------------------------------------
-- Layout - everything is derived from the current window size so the icon
-- stays correct if it is resized or docked.
------------------------------------------------------------------------------

local function layout()
  local aspect = DEFAULT_W / DEFAULT_H

  -- The icon keeps its 2:1 proportions inside whatever window it is given and
  -- is centred in it, so a wide docker doesn't smear the circles across the
  -- full width of the dock.
  local boxW = math.min(gfx.w, gfx.h * aspect)
  local boxH = math.min(gfx.h, gfx.w / aspect)
  local originX = (gfx.w - boxW) / 2
  local originY = (gfx.h - boxH) / 2

  local step   = boxW / 7                              -- one white-key slot
  local labelH = boxH * 0.20
  local radius = math.min(step * 0.40, (boxH - labelH) * 0.20)

  return {
    originX = originX,
    boxW    = boxW,
    step    = step,
    radius  = radius,
    topY    = originY + (boxH - labelH) * 0.33,
    botY    = originY + (boxH - labelH) * 0.76,
    labelY  = originY + boxH - labelH,
    labelH  = labelH,
  }
end

------------------------------------------------------------------------------
-- Chord detection
--
-- The held notes give a set of pitch classes and a bass - the lowest note
-- actually sounding, which is found separately from the root. Every pitch
-- class is then tried as a root: the notes above it are read as a third, a
-- fifth and a seventh, and whatever is left over is described as an extension.
-- Each reading is costed, the cheapest wins, and a root that is not in the
-- bass pays for the slash it will need. That is what separates Bsus2 from
-- F#sus4 and keeps C E A as Amin/C.
--
-- The one exception to "the bass is the lowest note" is a root sounding in
-- more than one octave that is a first, third or fifth degree of the key:
-- that reads as root position and the slash comes off. See
-- readAsRootPosition.
------------------------------------------------------------------------------

--[[ A chord is named from the same vocabulary the scale list offers: the
     eighteen spellings in ROOTS. Those are exactly the roots real keys are
     built on, which is what makes a chord in Gb major read Gb rather than F#,
     and one in Cb major read Cb.

     Anything outside that vocabulary falls back to its plain name, leaning the
     way the key does. That covers the double accidentals a key like Gb minor
     blues produces - the circles rightly read Bbb and Dbb, but the chord is
     Amin/C, not Bbbmin/Dbb - and the theoretical spellings no one writes a
     chord on: B#, E# and Fb. In C# major a chord on B# D# E# reads Cmin add11,
     the way it would be written. ]]
local CHORD_ROOT_NAMES = {}
for _, root in ipairs(ROOTS) do CHORD_ROOT_NAMES[root.name] = true end

local function chordNoteName(pc)
  local name = noteName(pc)
  if CHORD_ROOT_NAMES[name] then return name end
  return (keyUsesFlats and FLAT_NAMES or SHARP_NAMES)[pc + 1]
end

local function heldPitchClasses()
  local classes, bass, voices = {}, nil, {}

  for note in pairs(settled) do
    local pc = note % 12
    classes[pc] = true
    voices[pc]  = (voices[pc] or 0) + 1   -- how many octaves it is sounding in
    if not bass or note < bass then bass = note end
  end

  return classes, bass and bass % 12 or nil, voices
end

--[[  The first, third and fifth degrees of the key.

    Taken from the selected scale itself rather than assumed to be a major
    triad, so a minor key offers its own third. They are found by letter - two
    and four letters above the root - because a five-note scale leaves letters
    out, and its third note is not its third. Where a scale has two notes on
    one letter (the blues scales, half-whole), the later is the degree and the
    earlier the blue note beside it. With no scale selected the
    assumed key supplies them, exactly as it supplies the draws, so choosing
    C Major from the menu still gives identical names. ]]
local function tonicDegrees()
  if not (state.root and state.scale) then return ASSUMED_TONIC end

  local scale, byLetter = SCALES[state.scale], {}
  for i, letter in ipairs(scale.letters) do byLetter[letter] = scale.intervals[i] end

  local degrees, rootPc = {}, rootPitch(ROOTS[state.root])
  for _, letter in ipairs({0, 2, 4}) do
    if byLetter[letter] then degrees[(rootPc + byLetter[letter]) % 12] = true end
  end
  return degrees
end

--[[  A doubled degree of the key claims the bass.

    The bass is the lowest note sounding - that is what a slash chord names,
    and everything else here rests on it. The one exception is the case this
    rule exists for: a root that is a first, third or fifth degree of the key
    and is sounding in more than one octave. A doubled root is how a chord is
    voiced in root position, so the reading is that the player laid the chord
    out around its root rather than inverted it, and the slash comes off.

    It can only ever remove a slash, never invent one: the note after a slash
    is always either the lowest note or nothing at all, so the symbol can never
    name a bass that is not there. Scaler reads doubling this way, and it is
    the only place its slash chords and ours parted company on the same notes.

    The cost model is untouched. The reading is still chosen with the lowest
    note as the bass, which is what the corpora measure; this decides how the
    winner is written down.

    "Show Literal Inversions" turns the exception off, and E G C C is C/E. ]]
local function readAsRootPosition(root, bass, voices)
  if root == bass then return true end
  if state.literalInversions then return false end
  if (voices[root] or 0) < 2 then return false end
  return tonicDegrees()[root] == true
end

--[[  Reading the chord.

    Every note being held is tried as the root and the cheapest reading wins.
    The cost is the whole of the judgement: how unusual the quality is, what
    its extensions cost, and whether the root had to be named after a slash.
    That is what keeps a complete triad in an inversion ahead of a rooted
    chord with a hole in it - C E A is Amin/C, not a C6 missing its fifth.

    Where two readings cost exactly the same the selected scale settles it: a
    root that is a degree of the scale is preferred, then a reading whose
    notes sit in it. With no scale selected `active` is empty and the commoner
    quality decides instead, so the naming never depends on a scale being
    chosen - and a chord from outside the key is still named for what it is
    rather than bent to fit. ]]
function detectChord()
  local classes, bass, voices = heldPitchClasses()
  if not bass then return nil end

  local count = 0
  for _ in pairs(classes) do count = count + 1 end
  if count == 1 then return chordNoteName(bass) end

  local function spellOut()
    local spelled = {}
    for pc = 0, 11 do
      if classes[pc] then spelled[#spelled + 1] = chordNoteName(pc) end
    end
    return table.concat(spelled, " ")
  end

  --[[  Two notes are an interval rather than a chord, with two exceptions: the
      bare fifth, and a third.

      A third is enough to name a chord - B D is a B minor and C E a C major -
      but the missing fifth cannot be silent here the way it is in a fuller
      voicing. Printing "C" for C E would claim a G that nobody is playing, so
      the omission is said out loud, which is what Scaler prints too. A third
      also has only one reading: the notes four semitones apart are a major
      third one way and a minor sixth the other, and only one of the two has
      its third.

      Everything else two notes can be - a second, a fourth, a tritone, a
      sixth, a seventh - is an interval and still reads out as notes. ]]
  if count == 2 then
    for root = 0, 11 do
      if classes[root] and classes[(root + 7) % 12] then
        local name = chordNoteName(root) .. "5"
        if not readAsRootPosition(root, bass, voices) then
          name = name .. "/" .. chordNoteName(bass)
        end
        return name
      end
    end
    for root = 0, 11 do
      if classes[root] then
        local quality = (classes[(root + 4) % 12] and "maj")
                     or (classes[(root + 3) % 12] and "min")
        if quality then
          local name = chordNoteName(root) .. quality .. "(no5)"
          if not readAsRootPosition(root, bass, voices) then
            name = name .. "/" .. chordNoteName(bass)
          end
          return name
        end
      end
    end
    return spellOut()
  end

  -- Past a certain thickness there is no chord left to find, only a cluster.
  if count > 7 then return spellOut() end

  --[[  Counted up from the key's root rather than from C, so that a draw
      nothing below settles goes the same way when a chord and its key are
      moved together. With no scale selected that root is C. ]]
  local home = (state.root and state.scale) and rootPitch(ROOTS[state.root]) or 0

  local best
  for step = 0, 11 do
    local root = (home + step) % 12
    if classes[root] then
      local has = {}
      for pc = 0, 11 do
        if classes[pc] then has[(pc - root) % 12] = true end
      end

      local name, cost, rank = analyse(has, root, bass)

      local key = (state.root and state.scale) and active or ASSUMED_KEY
      local fit = key[root] and 100 or 0
      for pc = 0, 11 do
        if classes[pc] and key[pc] then fit = fit + 1 end
      end

      --[[  After the key, a draw goes to the reading that needs no slash, and
          only then to the commoner quality. C D G Bb over C cost the same as
          C7sus2 and as Gmin add11 over C, and the minor triad's rank won it:
          a slash nobody needed, chosen by a tiebreak. ]]
      local slash = root ~= bass
      if not best or cost < best.cost
         or (cost == best.cost and fit > best.fit)
         or (cost == best.cost and fit == best.fit and best.slash and not slash)
         or (cost == best.cost and fit == best.fit and slash == best.slash
             and rank < best.rank) then
        best = {root = root, name = name, cost = cost, rank = rank, fit = fit,
                slash = slash}
      end
    end
  end

  local name = chordNoteName(best.root) .. best.name
  if not readAsRootPosition(best.root, bass, voices) then
    name = name .. "/" .. chordNoteName(bass)
  end
  return name
end

------------------------------------------------------------------------------
-- Live MIDI input
--
-- MIDI_GetRecentInputEvent reads REAPER's global input history: idx 0 is the
-- most recent event and must be asked for first, since it latches the list.
-- Each event carries a sequence number, so walking back until we meet the one
-- we finished on last time gives exactly the events we have not seen yet. It
-- also carries the device it came from, in the low 16 bits of devIdx.
------------------------------------------------------------------------------

--[[  Only a safety stop: the walk ends at the newest event already applied,
    so a poll costs what has arrived since the last one and no more. It is more
    than REAPER keeps, which is 32,768 (7.86). It was 64,
    which a continuous stream of pitch bend or pressure - an MPE controller
    sends both for every finger - or the pause while a menu is open could
    exceed, and every event past it was dropped: a note-off among them left
    the note ringed until something else cleared it. ]]
local MAX_EVENTS_PER_POLL = 65536

local function applyEvent(message, device)
  if #message < 3 then return end

  local status   = message:byte(1)
  local command  = status & 0xF0
  local note     = message:byte(2)
  local velocity = message:byte(3)

  local index   = device * 16 + (status & 0x0F)
  local channel = channels[index]
  if not channel then
    channel = {down = {}, sustained = {}, pedal = false}
    channels[index] = channel
  end

  if command == 0x90 and velocity > 0 then
    channel.down[note] = true
  elseif command == 0x80 or command == 0x90 then
    if channel.pedal and channel.down[note] then channel.sustained[note] = true end
    channel.down[note] = nil
  elseif command == 0xB0 then
    if note == 64 or note == 121 then       -- the pedal / reset all controllers
      channel.pedal = note == 64 and velocity >= 64
      if not channel.pedal then channel.sustained = {} end
    elseif note == 120 or note == 123 then
      channels[index] = nil                 -- all sound off / all notes off
    end
  end
end

-- Gathers every channel into `held`. True when that changed it.
local function gatherHeld()
  local now = {}
  for _, channel in pairs(channels) do
    for note in pairs(channel.down)      do now[note] = true end
    for note in pairs(channel.sustained) do now[note] = true end
  end

  local changed = false
  for note in pairs(now)  do if not held[note] then changed = true end end
  for note in pairs(held) do if not now[note]  then changed = true end end
  held = now
  return changed
end

-- Renames the chord if the notes have come to rest. True when the name moved.
local function settleChord()
  if not notesChanged then return false end

  local now = reaper.time_precise()
  if now - notesChanged < SETTLE_SECONDS and now - notesBegan < LONGEST_SECONDS then
    return false
  end

  notesBegan, notesChanged = nil, nil
  settled = held          -- gatherHeld makes a new table each time, so this keeps
  local detected = detectChord()
  if detected == chordName then return false end
  chordName = detected
  return true
end

--[[  Nothing is sounding, as far as the script knows. For a note left stuck,
    and for when the input can no longer be read: a chord nobody can let go of
    must not stay on screen. ]]
local function forgetNotes()
  channels, held, settled = {}, {}, {}
  notesBegan, notesChanged, chordName = nil, nil, nil
end

local function resetPlayingNotes()
  forgetNotes()
  needRedraw = true
end

local function pollMidiInput()
  local wasFailing = midiFailed
  if wasFailing and reaper.time_precise() < midiRetryAt then return false end

  local fresh, newestSeq, oldestSeq, joined = {}, nil, nil, false

  for index = 0, MAX_EVENTS_PER_POLL - 1 do
    local ok, sequence, message, _, device =
      pcall(reaper.MIDI_GetRecentInputEvent, index)

    if not ok or type(sequence) ~= "number" or type(message) ~= "string" then
      -- Either the API is missing or it does not return what we expect. Say
      -- so rather than throwing in the defer loop on every frame, and look
      -- again now and then: reading from the start of the history once it is
      -- back finds whatever is still held.
      forgetNotes()
      lastEventSeq = nil
      midiFailed   = true
      midiRetryAt  = reaper.time_precise() + MIDI_RETRY_SECONDS
      return not wasFailing
    end

    if sequence == lastEventSeq then joined = true end
    if sequence == 0 or joined then break end
    if index == 0 then newestSeq = sequence end
    oldestSeq = sequence

    fresh[#fresh + 1] = {message = message,
                         device  = type(device) == "number" and device & 0xFFFF or 0}
  end

  midiFailed = false
  if #fresh == 0 then return settleChord() or wasFailing end

  --[[  The history is finite, so events can be overwritten before they are
      read. The walk then ends without meeting the last one applied, and the
      numbers do not follow on from it. A note-off may be among what was lost,
      so start again from what the history still holds. The numbers have to
      disagree as well: a history that has merely dropped old events, all of
      them read, has lost nothing. ]]
  if lastEventSeq and not joined and oldestSeq ~= lastEventSeq + 1 then channels = {} end

  -- The history runs newest first, so apply it backwards to keep note-ons and
  -- note-offs in the order they were played.
  for i = #fresh, 1, -1 do applyEvent(fresh[i].message, fresh[i].device) end

  lastEventSeq = newestSeq or lastEventSeq

  local notesMoved = gatherHeld()
  if notesMoved then
    notesChanged = reaper.time_precise()
    notesBegan   = notesBegan or notesChanged
  end
  local nameMoved = settleChord()

  --[[  A note can join or leave without the name moving: adding B to D E Ab
      is E7/D either way, because B is the fifth and a missing fifth is
      silent. The rings follow the notes, so the held set has to be able to
      ask for a redraw on its own.

      Reported from REAPER as B never lighting up, then lighting up on a
      window resize and staying lit for seconds - which is exactly what
      redrawing only on a name change looks like, since a resize is the other
      thing that forces one. The suite missed it because its `label()` helper
      toggles gfx.w to force a redraw, so every assertion was reading a frame
      the test itself had asked for. ]]
  return notesMoved or nameMoved or wasFailing
end

------------------------------------------------------------------------------
-- Drawing
------------------------------------------------------------------------------

--[[  A note being played is ringed, whether or not it is in the scale, and the
    ring is **always COLOR_HELD**. No exceptions, and do not make it depend on
    the circle underneath: it was tried and it looked broken in REAPER.

    The reason it was tried is worth keeping, because the arithmetic was right
    and the surface was wrong. The ring reads at only 1.4:1 to 2.0:1 against a
    highlight colour, so a dark ring seemed the obvious fix for a played note
    inside the scale - but both strokes are drawn at r + 1.5 and r + 2.5,
    *outside* the filled circle, on the background. #FFF200 reads 12.8:1 there
    and a dark ring reads almost nothing, which is why it disappeared.

    It is also why no highlight may be the ring's own colour: it would swallow
    the ring where the two do touch. ]]
local function drawHeldRing(x, y, r, pc)
  for _, note in ipairs({pc, pc + 12, pc + 24, pc + 36, pc + 48, pc + 60,
                         pc + 72, pc + 84, pc + 96, pc + 108, pc + 120}) do
    if held[note] then
      setColor(COLOR_HELD)
      gfx.circle(x, y, r + 1.5, false, true)
      gfx.circle(x, y, r + 2.5, false, true)
      return
    end
  end
end

local function drawCircle(x, y, r, pc)
  local on = active[pc] == true
  local fill = on and highlightColor() or COLOR_OFF
  local inner = r
  if not on then
    -- A dark circle on the dark background is 1.4:1, too faint to show where
    -- the note sits (Apple's 3:1 for a shape that means something). A rim of
    -- COLOR_EDGE, 3.2:1, shows it and the fill stays dark, so the notes
    -- outside the key still recede. Drawn filled, so the only unfilled
    -- strokes are still the played-note ring.
    setColor(COLOR_EDGE)
    gfx.circle(x, y, r, true, true)
    inner = r - math.max(1, r / 12)
  end
  setColor(fill)
  gfx.circle(x, y, inner, true, true)

  if state.showNames and r >= MIN_NAME_RADIUS then
    local name = noteName(pc)
    -- "Bbb" needs to fit the same circle as "B". Never under MIN_TEXT points,
    -- Apple's smallest for the Mac: a circle too small for that shows no name.
    local fit = ({0.95, 0.80, 0.62})[#name] or 0.55
    gfx.setfont(2, FACE, math.max(MIN_TEXT, math.floor(r * fit)))
    local tw, th = gfx.measurestr(name)
    setColor(on and COLOR_TEXT_ON or COLOR_TEXT_OFF)
    gfx.x, gfx.y = x - tw / 2, y - th / 2
    gfx.drawstr(name)
  end

  drawHeldRing(x, y, r, pc)
end

local function draw()
  setColor(COLOR_BG)
  gfx.rect(0, 0, gfx.w, gfx.h, true)

  local L = layout()

  -- Top row: the five black keys, sitting over the gaps between white keys.
  for i, pc in ipairs(BLACK_PCS) do
    drawCircle(L.originX + BLACK_SLOTS[i] * L.step, L.topY, L.radius, pc)
  end

  -- Bottom row: the seven white keys.
  for i, pc in ipairs(WHITE_PCS) do
    drawCircle(L.originX + (i - 0.5) * L.step, L.botY, L.radius, pc)
  end

  -- Current scale name.
  if L.labelH > 6 then
    gfx.setfont(1, FACE, math.max(MIN_TEXT, math.floor(L.labelH * 0.62)))
    local text, isChord = displayLabel()
    local tw, th = gfx.measurestr(text)
    setColor(isChord and COLOR_CHORD or COLOR_LABEL)
    gfx.x = math.max(2, L.originX + (L.boxW - tw) / 2)
    gfx.y = L.labelY + (L.labelH - th) / 2
    gfx.drawstr(text)
  end
end

------------------------------------------------------------------------------
-- Menus
--
-- gfx.showmenu() returns the 1-based index of the chosen item counting only
-- *selectable* items: separators and submenu headers are in the menu string
-- but are not counted. The action table is therefore keyed by a separate
-- counter that only advances for selectable items, so the indices line up
-- whatever gets added to the menu later.
------------------------------------------------------------------------------

local function newMenu()
  return {fields = {}, actions = {}, selectableCount = 0}
end

local function addField(menu, field)
  menu.fields[#menu.fields + 1] = field
end

-- opts.checked draws a tick, opts.last closes the submenu the item is in.
local function addItem(menu, label, action, opts)
  opts = opts or {}
  local prefix = (opts.last and "<" or "") .. (opts.checked and "!" or "")
  addField(menu, prefix .. label)
  menu.selectableCount = menu.selectableCount + 1
  menu.actions[menu.selectableCount] = action
end

local function addSeparator(menu)
  addField(menu, "")
end

local function addSubmenu(menu, label)
  addField(menu, ">" .. label)
end

-- atX, atY: where a menu opened from the keyboard appears, since the pointer
-- may be anywhere. A click opens it under the pointer.
local function showMenu(menu, atX, atY)
  gfx.x, gfx.y = atX or gfx.mouse_x, atY or gfx.mouse_y
  local choice = gfx.showmenu(table.concat(menu.fields, "|"))
  local action = menu.actions[choice]
  if action then action() end

  -- showmenu() is modal, and the click that picked an item is reported to the
  -- window once the menu closes - sometimes a frame or two later. Left alone
  -- it reads as a fresh click and opens a menu nobody asked for.
  settlingMouse = true
  menuClosedAt  = reaper.time_precise()
end

local function selectScale(root, scaleIdx)
  state.root, state.scale = root, scaleIdx
  refreshActive()
  saveProjectScale()
  -- The chord is spelled for the key, so it has to be renamed when the key
  -- changes: the same notes read Gb in one key and F# in another.
  chordName = detectChord()
  saveState()
  needRedraw = true
end

local function clearScale()
  selectScale(nil, nil)
end

-- Picks a scale at random, never the one already showing.
local function randomScale()
  local root, scale
  repeat
    root  = math.random(#ROOTS)
    scale = math.random(#SCALES)
  until root ~= state.root or scale ~= state.scale
  selectScale(root, scale)
end

local function scaleMenu(atX, atY)
  local menu = newMenu()

  addItem(menu, "Clear Scale", clearScale, {checked = state.scale == nil})
  addSeparator(menu)

  for scaleIdx, scale in ipairs(SCALES) do
    addSubmenu(menu, scale.name)
    for rootIdx, root in ipairs(ROOTS) do
      addItem(menu, root.name .. " " .. scale.name,
        function() selectScale(rootIdx, scaleIdx) end,
        {
          last    = rootIdx == #ROOTS,
          checked = state.root == rootIdx and state.scale == scaleIdx,
        })
    end
  end

  showMenu(menu, atX, atY)
end

-- The dock state is a bitfield: bit 0 says whether the window is docked, and
-- the second byte holds the docker index, which is kept even while undocked.
-- So flip the bit rather than setting 0 or 1 - otherwise an undocked window
-- that still remembers a docker reads as non-zero and never docks again.
local function isDocked()
  return gfx.dock(-1) & 1 == 1
end

local function toggleDock()
  local dock = gfx.dock(-1)
  gfx.dock(dock & 1 == 1 and dock & ~1 or dock | 1)
  saveWindowState()
  needRedraw = true
end

local function optionsMenu(atX, atY)
  local menu = newMenu()

  addItem(menu, "Choose a Random Scale", randomScale)
  addSeparator(menu)

  addItem(menu, "Show Note Names", function()
    state.showNames = not state.showNames
    saveState()
    needRedraw = true
  end, {checked = state.showNames})

  addItem(menu, "Simplify Note Names", function()
    state.simpleNames = not state.simpleNames
    -- The chord is spelled from the note names, so it has to be renamed too.
    chordName = detectChord()
    saveState()
    needRedraw = true
  end, {checked = state.simpleNames})

  addItem(menu, "Show Literal Inversions", function()
    state.literalInversions = not state.literalInversions
    chordName = detectChord()
    saveState()
    needRedraw = true
  end, {checked = state.literalInversions})

  addSubmenu(menu, "Highlight Colour")
  for i, entry in ipairs(HIGHLIGHTS) do
    addItem(menu, entry.name, function()
      state.highlight = i
      saveState()
      needRedraw = true
    end, {last = i == #HIGHLIGHTS, checked = state.highlight == i})
  end

  addSeparator(menu)
  addItem(menu, "Reset Playing Notes", resetPlayingNotes)
  addItem(menu, "Dock Window", toggleDock, {checked = isDocked()})
  addSeparator(menu)
  addItem(menu, "Close", function() gfx.quit() end)

  showMenu(menu, atX, atY)
end

------------------------------------------------------------------------------
-- Input
------------------------------------------------------------------------------

-- Which menu a click opens depends on where it is, not which button was used:
-- the circles are the scale list, everything else is the options. That means
-- there is no wrong menu to open by mistake.
local function isOverCircle(x, y)
  local L = layout()
  local reach = L.radius + 2      -- a little forgiveness around the edge

  for i, _ in ipairs(BLACK_PCS) do
    local cx = L.originX + BLACK_SLOTS[i] * L.step
    local dx, dy = x - cx, y - L.topY
    if dx * dx + dy * dy <= reach * reach then return true end
  end

  for i, _ in ipairs(WHITE_PCS) do
    local cx = L.originX + (i - 0.5) * L.step
    local dx, dy = x - cx, y - L.botY
    if dx * dx + dy * dy <= reach * reach then return true end
  end

  return false
end

local function handleMouse()
  local cap = gfx.mouse_cap
  local buttons = cap & MOUSE_BUTTONS

  -- After a menu closes, ignore the mouse until nothing is held AND a moment
  -- has passed. Whatever it did while the menu was up belongs to the menu.
  if settlingMouse then
    if buttons == 0 and reaper.time_precise() - menuClosedAt >= MENU_SETTLE_SECONDS then
      settlingMouse = false
    end
    prevMouseCap, pressActive = cap, false
    return
  end

  local wasDown = prevMouseCap & MOUSE_BUTTONS ~= 0

  if not wasDown and buttons ~= 0 then
    -- A press. Remember where it started: a click belongs where it began, so
    -- pressing on a circle and drifting off still opens the scale list.
    pressActive = true
    pressX, pressY = gfx.mouse_x, gfx.mouse_y
  elseif wasDown and buttons == 0 and pressActive then
    -- A release, so the click is finished. Firing here rather than on the
    -- press means dragging the window by its edge does not open a menu.
    pressActive = false
    if isOverCircle(pressX, pressY) then scaleMenu() else optionsMenu() end
  end

  prevMouseCap = cap
end

-- Returns false when the script should stop.
-- The keyboard reaches both menus too (decision 0013): S or Return opens the
-- scale list, O the options, from the middle of the icon. Once open, a menu is
-- the system's own, so the arrow keys and Return work in it.
local function handleKeys()
  local char = gfx.getchar()
  if char < 0 or char == 27 then return false end        -- window closed / Esc
  if char == 100 or char == 68 then toggleDock() end     -- d / D
  if char == 114 or char == 82 then resetPlayingNotes() end  -- r / R
  local L = layout()
  local mx, my = L.originX + L.boxW / 2, L.labelY
  if char == 115 or char == 83 or char == 13 then        -- s / S / Return
    scaleMenu(mx, my)
  elseif char == 111 or char == 79 then                  -- o / O
    optionsMenu(mx, my)
  end
  return true
end

------------------------------------------------------------------------------
-- Main loop
------------------------------------------------------------------------------

local function main()
  if followProjectChange() then needRedraw = true end
  if pollMidiInput() then needRedraw = true end

  handleMouse()

  if not handleKeys() then
    saveWindowState()
    gfx.quit()
    return
  end

  local dock = gfx.dock(-1)
  if needRedraw or gfx.w ~= lastW or gfx.h ~= lastH or dock ~= lastDock then
    lastW, lastH, lastDock = gfx.w, gfx.h, dock
    needRedraw = false
    draw()
    gfx.update()
  end

  reaper.defer(main)
end

--[[  The system's own face where REAPER can find it (Apple's Typography page):
    San Francisco on a Mac, Segoe UI on Windows, else Arial as before. gfx takes
    a face by name and quietly substitutes another when it does not know it, so
    each is asked for and gfx.getfont() says what was really given. It needs
    the window, so it runs after gfx.init. As Orchestration Helper does.  ]]
local SYSTEM_FACES = {
  {".AppleSystemUIFont", "applesystemui", ".sf"},   -- reported under either name
  {"Segoe UI", "segoe"},
}
local function pickFace()
  for _, try in ipairs(SYSTEM_FACES) do
    gfx.setfont(1, try[1], 12)
    local _, got = gfx.getfont()
    got = tostring(got or ""):lower()
    for i = 2, #try do
      if got:find(try[i], 1, true) then return try[1] end
    end
  end
  return "Arial"
end

local function init()
  --[[  Tell REAPER the script is on, so a toolbar button bound to it lights up,
      and that re-running the action should stop this instance rather than
      start a second one - which makes the same button toggle it off.
      REAPER 7+; harmless to skip on anything older.  ]]
  if reaper.set_action_options then reaper.set_action_options(1 | 4) end

  math.randomseed(os.time() + math.floor(reaper.time_precise() * 1000))
  loadState()
  local dock, x, y, w, h = loadWindowState()
  if x and y then
    gfx.init(SCRIPT_NAME, w, h, dock, x, y)
  else
    gfx.init(SCRIPT_NAME, w, h, dock)
  end
  FACE = pickFace()
  gfx.setfont(1, FACE, 12)
  main()
end

reaper.atexit(function()
  saveState()
  if reaper.set_action_options then reaper.set_action_options(8) end   -- toggle off
  gfx.quit()
end)

init()
