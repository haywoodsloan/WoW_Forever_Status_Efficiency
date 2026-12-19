-- Status Efficiency: which spells leave a status effect, on whom, and for how long.
--
-- A status effect is one of two kinds: a "debuff" the spell puts on enemies, or
-- a "buff" it puts on you (or on the friend you have targeted).
--
-- WoW Forever has its own class design, so what the addon knows of its skills
-- beforehand comes from Forever's own spell tables (Data.lua, see "The game's
-- own data" below), not from any older game. A spell is treated as applying a
-- status effect when one of these holds, strongest first:
--
--   1. You said so with /se track, /se buff or /se debuff (or said the opposite
--      with /se ignore).
--   2. The addon has seen an effect of yours carrying the spell's own name: a
--      debuff on an enemy, or a buff on you. Where the game's own data does
--      not know the spell, that also settles which of the two it leaves,
--      whatever it can be cast on. Where the data does know it, the data
--      says where its effect goes (see KindOf), and an effect of the other
--      sort seen under the spell's name does not change that.
--   3. The game's own data says it leaves an effect, and where. Where that data
--      says the spell leaves nothing at all, nothing below can give it an icon:
--      what other players' effects do while you cast it is no evidence.
--   4. Its tooltip says how long an effect lasts and the client says where it
--      can land: on enemies (a debuff), on friends or only on yourself (a
--      buff). A time that is something else, such as how soon after a kill the
--      skill has to be used, does not count. A few well known area debuffs
--      count too. Casting it (this goes for 3 as well) must not have kept
--      failing to leave anything behind; if it has, it gets its icon back once
--      its casts are seen to leave something after all.
--   5. Casting it has repeatedly been followed by a new effect of yours.
--
-- By itself the addon gives no icon to a spell whose effect is over at once
-- (BRIEF below): its icon would show the green check all but the whole time.
--
-- The tooltip is read for two more things. How many times over an effect can
-- be on one unit: a skill whose effect stacks is worth using until the last
-- stack is on. And whether the effect is each caster's own, as damage or
-- healing over time is, or one that a unit carries only once whoever put it
-- there: another player's copy of that kind does what yours would.

local _, ns = ...

local Spells = {}
ns.Spells = Spells

local type, tonumber, tostring, pairs, next = type, tonumber, tostring, pairs, next
local floor, max, min = math.floor, math.max, math.min
local sort, concat = table.sort, table.concat

local DEFAULT_DURATION = 12 -- seconds, when nothing better is known
local MAX_DURATION = 3600
local MIN_DURATION = 1

local LOAD_TRIES = 8 -- spell text can arrive late, so ask a few times
local LOAD_RETRY = 1.5

-- How cast results change what is tracked.
-- A likely status spell that keeps leaving nothing loses its icon. A real one
-- misses, is dodged or meets an immune enemy now and then, so this asks for more
-- than a short run of bad luck: of the first six casts, at most one may land.
local DEMOTE_CASTS, DEMOTE_RATIO = 6, 0.2
-- One that has never once left anything is found out sooner, by its first
-- three casts. A real status spell that lands three times in four, which is
-- what was measured in play, starts with three empty casts about one time in
-- sixty, and then has its icon back after two casts that land.
local EMPTY_CASTS = 3
-- One that lost its icon has to do clearly better than that to get it back, so
-- that a spell near the line does not keep losing and regaining it.
local RESTORE_RATIO = 0.4
local PROMOTE_CASTS, PROMOTE_RATIO = 6, 0.8 -- an unlikely one that keeps leaving something
local EARLIER_RATIO = 0.75 -- the most that counts from before 0.5.36 are taken to show: short of earning an icon
local EVIDENCE_CAP = 40 -- halve the counts past this so old results fade
-- An effect that lasts no longer than this many seconds is over at once: you
-- cannot use the skill again much sooner than that, so its icon would show
-- the green check all but the whole time and tell you nothing. Such a skill
-- has no icon unless you give it one (a stun of one second, for one).
local BRIEF = 2

Spells.DEFAULT_DURATION = DEFAULT_DURATION
Spells.MAX_DURATION = MAX_DURATION
Spells.MIN_DURATION = MIN_DURATION

--------------------------------------------------------------------------------
-- The game's own data
--
-- Data.lua holds, by spell id, what WoW Forever's own spell tables say each
-- player skill leaves behind. tools/gen_spell_data.py makes it from the
-- tables of one build of the game. A skill that is not in it (one the tables
-- cannot answer for, or one from a later build) is judged as before. Each
-- entry is a short code: a letter for what the skill leaves, then how many
-- seconds that lasts, then what more is known.
--
--   N   nothing: every effect is over at once (damage, healing, power, an
--       interrupt), so it never gets an icon by itself
--   E   a debuff on the enemy it is cast at
--   A   a debuff on the enemies around you, or where it lands
--   S   a buff on you
--   F   a buff on the friend it is cast at, or on you
--   P   a buff on you and your group around you
--
-- "i" marks an effect that lasts until it is taken off, "x5" one that can
-- stack five times, "r10" an area effect that reaches 10 yards, and "t" one
-- that a second spell set off by the skill puts on. "k3" marks a debuff
-- that only goes on some sorts of creature, in the tables' own figure: 1
-- for beasts, 2 for dragonkin, 4 for demons, 8 for elementals and so on
-- (two to the power of the game's number for the sort, less one), added
-- up. 3 is beasts and dragonkin, which is Hibernate.
--
-- "w" marks a debuff whose skill strikes the enemy in the same cast, where
-- the effect has a nature of its own that a creature can be immune to by
-- itself (bleeding, being slowed): a druid's Rake on a water elemental. The
-- hit lands, the effect does not, and the game says nothing but that the
-- hit landed (see "Turned away without a word" in Tracker.lua).
--------------------------------------------------------------------------------

local DATA_KIND = { E = "debuff", A = "debuff", S = "buff", F = "buff", P = "buff" }

--- The sorts of creature such a figure stands for: a table with the game's
--- number for each as a key, or nil for none.
local function SortsFigured(figure)
    local sorts
    local number = 1
    while figure >= 1 do
        if figure % 2 >= 1 then
            sorts = sorts or {}
            sorts[number] = true
        end
        figure = floor(figure / 2)
        number = number + 1
    end
    return sorts
end

--- What the game's own data says of a spell: { nothing = true } for one that
--- leaves nothing, or { kind, area, duration, stacks, reach, sorts, wordless },
--- or nil when the data does not have the spell. Whether a buff can go on a
--- friend as well is left to what the client says of the spell, as before.
--- `sorts` and `wordless` are only ever there for a debuff: of a buff the
--- figure would say what your pet has to be, or your friend.
function Spells:Data(info)
    local data = info.data
    if data == nil then
        data = false
        local code = ns.SpellData and ns.SpellData[info.id]
        if type(code) == "string" then
            local letter = code:sub(1, 1)
            if letter == "N" then
                data = { nothing = true }
            elseif DATA_KIND[letter] then
                local seconds = tonumber(code:match("^%u([%d%.]+)"))
                data = {
                    kind = DATA_KIND[letter],
                    area = letter == "A",
                    duration = code:find("i", 2, true) and MAX_DURATION or seconds,
                    stacks = tonumber(code:match("x(%d+)")),
                    reach = tonumber(code:match("r([%d%.]+)")),
                    sorts = DATA_KIND[letter] == "debuff" and SortsFigured(tonumber(code:match("k(%d+)")) or 0) or nil,
                    wordless = (DATA_KIND[letter] == "debuff" and code:find("w", 2, true) ~= nil) or nil,
                }
            end
        end
        info.data = data
    end
    return data or nil
end

--- True for a skill that strikes an enemy and leaves its effect there in one
--- cast, where the game's data says that the effect can be turned away by
--- itself while the hit lands, with no word from the game ("w" above).
function Spells:Wordless(info)
    local data = self:Data(info)
    return data ~= nil and data.wordless == true
end

--------------------------------------------------------------------------------
-- Well known area debuffs
--
-- Spells with no target cannot be recognised from the client's "can be cast on
-- an enemy" answer. These are looked up by id only to get their name in the
-- game's language; an id the client does not know is skipped, and results in
-- play still override the list.
--------------------------------------------------------------------------------

local SEED_IDS = {
    6343, -- Thunder Clap
    1160, -- Demoralizing Shout
    12323, -- Piercing Howl
    5246, -- Intimidating Shout
    1161, -- Challenging Shout
    99, -- Demoralizing Roar
    5209, -- Challenging Roar
    122, -- Frost Nova
    120, -- Cone of Cold
    11113, -- Blast Wave
    31661, -- Dragon's Breath
    5484, -- Howl of Terror
    8122, -- Psychic Scream
}

-- How far around you each of them reaches, in yards, for one whose description
-- does not say. Where versions of the game differ, the longer reach: an
-- enemy is only left out of a skill's count when it is proven to be further
-- off than this (see "Enemies out of reach" in Core.lua).
local SEED_REACH = {
    [6343] = 8, [1160] = 10, [12323] = 12, [5246] = 10, [1161] = 10, [99] = 10, [5209] = 10,
    [122] = 12, [120] = 12, [11113] = 10, [31661] = 12, [5484] = 10, [8122] = 8,
}

local seedNames -- name -> true, built on first use
local seedReach -- name -> yards

local function IsSeed(name)
    if not seedNames then
        seedNames, seedReach = {}, {}
        for i = 1, #SEED_IDS do
            local seedName = ns.SpellName(SEED_IDS[i])
            if seedName then
                seedNames[seedName] = true
                seedReach[seedName] = SEED_REACH[SEED_IDS[i]]
            end
        end
    end
    return seedNames[name] == true
end

--------------------------------------------------------------------------------
-- Reading a duration out of tooltip text
--
-- A description names times that are not how long anything lasts: how soon
-- after something the skill has to be used, how often an effect ticks, a
-- cooldown, how much longer or shorter something else becomes. One of those
-- taken for the length of an effect puts an icon on a skill that leaves
-- nothing behind. So each time is read with the words around it, and the ones
-- those words rule out are passed over.
--
-- The words are English ones. In another language every time counts, as it
-- did before, and a skill that gets its icon that way loses it again after a
-- few casts that leave nothing (see "How cast results change what is
-- tracked").
--------------------------------------------------------------------------------

-- Seconds per unit, for the words that follow a number in a spell description.
local UNIT_WORDS = {
    s = 1, sec = 1, secs = 1, second = 1, seconds = 1,
    sek = 1, sekunde = 1, sekunden = 1,
    seconde = 1, secondes = 1,
    seg = 1, segundo = 1, segundos = 1,
    secondo = 1, secondi = 1,
    min = 60, mins = 60, minute = 60, minutes = 60,
    minuten = 60, minuto = 60, minutos = 60, minuti = 60,
    hr = 3600, hrs = 3600, hour = 3600, hours = 3600,
    std = 3600, stunde = 3600, stunden = 3600,
    heure = 3600, heures = 3600, hora = 3600, horas = 3600,
}

-- Units written without a space or in another script; matched as a prefix.
local UNIT_PREFIXES = {
    { "сек", 1 }, { "мин", 60 }, { "час", 3600 },
    { "초", 1 }, { "분", 60 }, { "시간", 3600 },
    { "秒", 1 }, { "分", 60 }, { "小时", 3600 }, { "小時", 3600 },
}

local function SecondsPer(word)
    local seconds = UNIT_WORDS[word:lower()]
    if seconds then
        return seconds
    end
    for i = 1, #UNIT_PREFIXES do
        local prefix = UNIT_PREFIXES[i]
        if word:sub(1, #prefix[1]) == prefix[1] then
            return prefix[2]
        end
    end
    return nil
end

-- Words that can stand between the telling word and the number without
-- changing what the number is: "by up to 6 sec", "used for the next 10 sec".
local FILLERS = { "up to", "the next", "the first", "an additional", "at least", "at most" }

-- Words right before a time that make it something other than the length of
-- an effect. Only wordings that are never one are listed. A time the list
-- lets through wrongly costs a skill three casts with an icon it should not
-- have; one it keeps out wrongly costs a real status skill its icon until its
-- casts have earned it, which takes longer. So "within" and "for" alone are
-- not on it: "if the target dies within 5 sec" is an effect that lasts 5.
local NOT_A_LENGTH = {
    "every", "each", "per", -- how often something happens
    -- How soon the skill has to be used: "can only be used within 20 sec after
    -- you kill an enemy", "usable for 5 sec after the target dodges".
    "used within", "used only within", "usable within", "usable only within",
    "useable within", "useable only within", "use within", "cast within", "performed within",
    "used for", "usable for", "useable for", "available for",
    "by", -- how much something else changes
    "the last", "the past", "the previous", -- looking back
    "less than", "more than", "longer than", "shorter than", -- a condition
    "cooldown of", "cooldown is",
    "from being cast for", -- how long an interrupted spell stays locked: nothing the enemy shows
}

-- A word right after a time that does the same: "a 30 sec cooldown".
local NOT_A_LENGTH_AFTER = { cooldown = true, recharge = true, cast = true }

local LEAD = 40 -- characters before a time that are looked at
local SHOWN = 28 -- of those, how many are kept for the saved report

--- True when `lead` ends with the word or words in `phrase`.
local function EndsWith(lead, phrase)
    local before = #lead - #phrase
    if before < 0 or lead:sub(before + 1) ~= phrase then
        return false
    end
    return before == 0 or not lead:sub(before, before):find("%a")
end

--- Whether a time can be how long an effect lasts, going by the words before
--- it (lower case, single spaces, none at the end) and the text after it.
--- When it is the word after the time that rules it out, that word is
--- returned as well.
local function IsLength(lead, follow)
    for i = 1, #FILLERS do
        local filler = FILLERS[i]
        if EndsWith(lead, filler) then
            lead = lead:sub(1, #lead - #filler):gsub(" $", "")
            break
        end
    end
    for i = 1, #NOT_A_LENGTH do
        if EndsWith(lead, NOT_A_LENGTH[i]) then
            return false
        end
    end
    local word = follow:match("^%s*(%a+)")
    if word and NOT_A_LENGTH_AFTER[word] then
        return false, word
    end
    return true
end

--- The last words before a time together with the time itself, for the saved
--- report: "damage over 15 sec".
local function Quote(lead, time)
    if #lead > SHOWN then
        lead = lead:sub(-SHOWN):gsub("^%S*%s", "")
    end
    -- Cut by bytes, so it may begin inside a character of more than one: drop
    -- what is left of that character.
    lead = lead:gsub("^[\128-\191]+", "")
    return lead == "" and time or (lead .. " " .. time)
end

--- The longest time in a spell description that can be how long its effect
--- lasts, in seconds, or nil. "X damage every 3 sec for 15 sec" gives 15, and
--- "can only be used within 20 sec after you kill an enemy" gives nothing.
--- Also returns the words that time was read from, and the first time that was
--- passed over with the words that ruled it out (each nil when there is none).
function Spells.ParseDuration(text)
    if type(text) ~= "string" or text == "" then
        return nil
    end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|n", " ")

    local best, read, passed
    local position = 1
    while true do
        local first, last, number, word = text:find("(%d+[%.,]?%d*)%s*([^%s%d%p]+)", position)
        if not first then
            break
        end
        position = last + 1
        local seconds = SecondsPer(word)
        local value = seconds and tonumber((number:gsub(",", ".")))
        if value then
            value = value * seconds
            local lead = text:sub(max(1, first - LEAD), first - 1):lower():gsub("%s+", " "):gsub(" $", "")
            local quote = Quote(lead, text:sub(first, last))
            local length, after = IsLength(lead, text:sub(last + 1, last + 16):lower())
            if not length then
                passed = passed or (after and (quote .. " " .. after) or quote)
            elseif value >= MIN_DURATION and value <= MAX_DURATION and (not best or value > best) then
                best, read = value, quote
            end
        end
    end
    return best, read, passed
end

--------------------------------------------------------------------------------
-- Reading stacks, and whose effect it is, out of tooltip text
--
-- The words are English ones here too. In another language nothing is read:
-- a skill then counts as one whose effect does not stack and is your own,
-- which is how every skill was treated before 0.4.0. /se stacks and
-- /se anyone say otherwise for a skill.
--------------------------------------------------------------------------------

local STACKS_MIN, STACKS_MAX = 2, 100

--- A description without colour codes, in lower case with single spaces.
local function Plainly(text)
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|n", " ")
    return (text:lower():gsub("%s+", " "))
end

-- Words right before a number that make it the most times an effect stacks.
local UP_TO = { "up to", "maximum of", "max of", "a total of" }

local function StartsWithAny(text, phrases)
    for i = 1, #phrases do
        if text:sub(1, #phrases[i]) == phrases[i] then
            return true
        end
    end
    return false
end

local function EndsWithAny(lead, phrases)
    for i = 1, #phrases do
        if EndsWith(lead, phrases[i]) then
            return true
        end
    end
    return false
end

--- The most times a spell's effect can be on one unit, read from its
--- description, or nil for one that says nothing of the kind. "Can be
--- applied up to 5 times", "Stacks up to 5 times" and "up to 5 stacks" all
--- give 5. Also returns the words it was read from.
function Spells.ParseStacks(text)
    if type(text) ~= "string" or text == "" then
        return nil
    end
    text = Plainly(text)
    for first, number, last in text:gmatch("()(%d+)()") do
        local value = tonumber(number)
        -- Part of a number with a point in it, "2.5", is no count of anything.
        local before, after = text:sub(first - 1, first - 1), text:sub(last, last + 1)
        if value and value >= STACKS_MIN and value <= STACKS_MAX and not before:find("[%d%.,]")
            and not after:find("^[%.,]%d") then
            -- Only the sentence the number stands in is looked at.
            local lead = text:sub(max(1, first - LEAD), first - 1):gsub("^.*%. ", ""):gsub(" $", "")
            local word = text:sub(last, last + 16):match("^ ?(%a+)")
            local told
            if word == "times" then
                -- "applied up to 5 times", "stacks 3 times": a count of how
                -- often something else happens has neither word before it.
                told = (lead:find("stack") ~= nil or lead:find("appl") ~= nil)
                    and (EndsWithAny(lead, UP_TO) or lead:find("stack%a*$") ~= nil or lead:find("appl%a*$") ~= nil)
            elseif word == "stacks" or word == "applications" then
                told = EndsWithAny(lead, UP_TO) or EndsWith(lead, "max") or EndsWith(lead, "maximum")
            else
                told = lead:find("stack%a* up to$") ~= nil or lead:find("stack%a* to$") ~= nil
            end
            if told then
                local words = (word == "times" or word == "stacks" or word == "applications")
                    and (number .. " " .. word) or number
                return value, Quote(lead, words)
            end
        end
    end
    return nil
end

-- Wordings that show an effect to be each caster's own. One that does its
-- work bit by bit, damage or healing: every caster's adds to the others'.
-- And one that makes the enemy attack its caster: someone else's does not do
-- that for you. Anything else that lasts is taken to be on a unit only once.
local OWN_PLAIN = {
    "damage over", "over time", "per sec", "every sec", "each sec", "periodic",
    "attacks on you", "attack you", "taunt",
}
local OWN_TIMED = { "over (%d+[%.,]?%d*) ?([^%s%d%p]+)", "every (%d+[%.,]?%d*) ?([^%s%d%p]+)" }

--- The words in a spell description that show its effect to be each
--- caster's own, or nil when there are none: "damage over 18 sec", "every 3
--- sec", "attacks on you".
function Spells.ParseOwn(text)
    if type(text) ~= "string" or text == "" then
        return nil
    end
    text = Plainly(text)
    for i = 1, #OWN_TIMED do
        local position = 1
        while true do
            local first, last, _, word = text:find(OWN_TIMED[i], position)
            if not first then
                break
            end
            if SecondsPer(word) then
                return text:sub(first, last)
            end
            position = last + 1
        end
    end
    for i = 1, #OWN_PLAIN do
        local first, last = text:find(OWN_PLAIN[i], 1, true)
        if first then
            return text:sub(first, last)
        end
    end
    return nil
end

local YARDS = { yards = true, yard = true, yds = true, yd = true }
-- After "within 10 yards", words that put the middle of it somewhere else
-- than where you stand.
local ELSEWHERE = { " of the target", " of your target", " of the enemy", " of that", " of it", " of the impact",
    " of the location", " of each other", " of one another", " of the totem", " of your pet", " of the pet" }

--- How far around you a skill reaches, read out of its description: 10 for
--- "all enemies within 10 yards", with the words it was read from. Nil when
--- the description names no such distance, or names it around something
--- else ("within 8 yards of the target").
function Spells.ParseReach(text)
    if type(text) ~= "string" or text == "" then
        return nil
    end
    text = Plainly(text)
    local position = 1
    while true do
        local first, last, number, word = text:find("within (%d+[%.,]?%d*) ?([^%s%d%p]+)", position)
        if not first then
            return nil
        end
        if YARDS[word] then
            local after = text:sub(last + 1, last + 20)
            local elsewhere = false
            for i = 1, #ELSEWHERE do
                if after:sub(1, #ELSEWHERE[i]) == ELSEWHERE[i] then
                    elsewhere = true
                    break
                end
            end
            local yards = tonumber((number:gsub(",", ".")))
            if not elsewhere and yards and yards > 0 then
                return yards, text:sub(first, last)
            end
        end
        position = last + 1
    end
end

--------------------------------------------------------------------------------
-- Skills for some sorts of creature
--
-- A few skills only work on creatures of certain sorts: Hibernate on beasts
-- and dragonkin, Banish on demons and elementals. The game does not let such
-- a skill be cast at a creature of any other sort, and yet calls it usable
-- whatever is targeted, so the icon has to know by itself. The skill's
-- description says it, in a sentence of its own: "Only works on Beasts and
-- Dragonkin." That sentence is read, and nothing looser: a description that
-- names a sort in passing ("Scares a beast") is not taken to mean that the
-- skill works on nothing else.
--
-- The sorts are the game's own, by its number for each (see ns.SORT_WORDS
-- in Compat.lua), and what sort a creature is the game says (ns.IsTotem).
--
-- Since 0.5.49 the game's own data comes first (see "The game's own data"
-- above): its tables name the sorts each spell can be cast at, and
-- Hibernate's entry says beasts and dragonkin. The description is only read
-- for a skill the data does not have, or has nothing of the kind for.
--
-- Should the effect of such a skill be seen on a creature of another sort
-- after all, the description was read wrongly, or the data is of another
-- version of the game: the rule ends for the skill (Spells:SortTook), until
-- what was learned of it is forgotten.
--------------------------------------------------------------------------------

-- The sorts by name, for what is said and kept of a skill whose sorts the
-- game's data gives (a description is quoted in its own words).
local SORT_NAMES = { "beasts", "dragonkin", "demons", "elementals", "giants", "undead", "humanoids", "critters",
    "mechanicals", [11] = "totems", [15] = "aberrations" }

--- The sorts in a table like the ones above, in words: "beasts and dragonkin".
local function SortsNamed(sorts)
    local numbers, names = {}, {}
    for number in pairs(sorts) do
        numbers[#numbers + 1] = number
    end
    sort(numbers)
    for i = 1, #numbers do
        names[i] = SORT_NAMES[numbers[i]] or "creatures of type " .. numbers[i]
    end
    if #names == 1 then
        return names[1]
    end
    return concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

-- The words a description says it with, wherever they stand in a sentence.
local ONLY = { "only works on ", "only works against ", "only usable on ", "only usable against ", "only affects ",
    "can only be used on ", "can only be used against ", "can only be cast on " }
-- The ones that say it at the start of a sentence only ("Usable against
-- Demons and Undead.").
local USABLE = { "usable against ", "usable on " }
-- What may stand between two sorts.
local BETWEEN = { ", and ", ", or ", " and ", " or ", ", " }
-- What may follow the last one: the end of the sentence, or words that
-- narrow it down further ("Humanoids that are not in combat").
local AFTER = { ".", ")", " that ", " targets", " creatures", " enemies" }
-- And what follows it in a sentence that is nothing but the sorts ("Beasts
-- and Dragonkin only.").
local LAST = { " only.", " only)" }

--- The sort a word of a description names: "beasts" and "beast" are sort 1.
local function SortNamed(word)
    local words = ns.SORT_WORDS
    return words[word] or (word:sub(-1) == "s" and words[word:sub(1, -2)]) or nil
end

--- The sorts named from `position` on in a description, as a list like
--- "beasts, humanoids and critters", and the place right after the list.
--- Nil when a word in it is no sort.
local function SortList(text, position)
    local sorts = {}
    while true do
        local word = text:match("^%a+", position)
        local number = word and SortNamed(word)
        if not number then
            return nil
        end
        sorts[number] = true
        position = position + #word
        local more = false
        for i = 1, #BETWEEN do
            if text:sub(position, position + #BETWEEN[i] - 1) == BETWEEN[i] then
                position = position + #BETWEEN[i]
                more = true
                break
            end
        end
        if not more then
            return sorts, position
        end
    end
end

--- The sorts named from `position` on, where what follows the list is one
--- of `after`, or with `open` the end of the description: the sorts, and the
--- place right after the list.
local function SortsThen(text, position, after, open)
    local sorts, stop = SortList(text, position)
    if not sorts then
        return nil
    end
    local rest = text:sub(stop, stop + 12)
    if (open and rest == "") or StartsWithAny(rest, after) or (after == LAST and rest == " only") then
        return sorts, stop
    end
    return nil
end

--- The sorts of creature a skill works on, read out of its description: a
--- table with the game's number for each as a key, and the words it was read
--- from. Nil for a description that does not say so in so many words, and
--- for one whose sentence holds anything that is not understood.
function Spells.ParseSorts(text)
    if type(text) ~= "string" or text == "" then
        return nil
    end
    text = Plainly(text)
    for i = 1, #ONLY do
        local from = 1
        while true do
            local first, last = text:find(ONLY[i], from, true)
            if not first then
                break
            end
            -- The words begin with a word of their own ("commonly works
            -- on" is another matter), and "not only works on beasts" says
            -- the opposite.
            if not text:sub(first - 1, first - 1):find("%a") and text:sub(first - 4, first - 1) ~= "not " then
                local sorts, stop = SortsThen(text, last + 1, AFTER, true)
                if sorts then
                    return sorts, text:sub(first, stop - 1)
                end
            end
            from = last + 1
        end
    end
    -- Sentence by sentence: one starts where the description does, after a
    -- full stop, and inside brackets.
    local start = 1
    while start <= #text do
        for i = 1, #USABLE do
            if text:sub(start, start + #USABLE[i] - 1) == USABLE[i] then
                local sorts, stop = SortsThen(text, start + #USABLE[i], AFTER, true)
                if sorts then
                    return sorts, text:sub(start, stop - 1)
                end
            end
        end
        local sorts, stop = SortsThen(text, start, LAST)
        if sorts then
            return sorts, text:sub(start, stop + 4)
        end
        local _, ends = text:find("[.(] ?", start)
        if not ends then
            break
        end
        start = ends + 1
    end
    return nil
end

--------------------------------------------------------------------------------
-- What the client says about a spell
--------------------------------------------------------------------------------

local cache = {} -- spell id -> info
local sortsOf = {} -- spell name -> what was read of a spell that only works on some sorts of creature (its info)

local function Load(info, now)
    local id = info.id
    if not info.name then
        info.name = ns.SpellName(id)
    end
    if info.name then
        if info.harmful == nil then
            info.harmful = ns.SpellIsHarmful(id, info.name)
        end
        if info.helpful == nil then
            info.helpful = ns.SpellIsHelpful(id, info.name)
        end
        if info.selfOnly == nil then
            info.selfOnly = ns.SpellIsSelfOnly(id)
        end
        info.passive = ns.SpellIsPassive(id)
        info.range, info.least = ns.SpellRange(id)
        -- Which sorts of creature it works on: the game's own data says, for
        -- a skill it has. Its description is only read where the data is
        -- silent.
        local data = Spells:Data(info)
        local figured = data and data.sorts
        if figured then
            info.sorts, info.sortsRead, info.sortsData = figured, SortsNamed(figured), true
            sortsOf[info.name] = info
        end
        local text = ns.SpellDescription(id)
        if text and text ~= "" then
            info.tooltipDuration, info.tooltipRead, info.tooltipPassed = Spells.ParseDuration(text)
            info.tooltipStacks, info.stacksRead = Spells.ParseStacks(text)
            info.ownRead = Spells.ParseOwn(text)
            info.tooltipReach, info.reachRead = Spells.ParseReach(text)
            if not figured then
                info.sorts, info.sortsRead = Spells.ParseSorts(text)
                sortsOf[info.name] = info.sorts and info or nil
            end
            info.described = true
            info.done = true
        end
    end
    if not info.done then
        info.tries = info.tries + 1
        if info.tries >= LOAD_TRIES then
            info.done = true
        else
            info.retry = now + LOAD_RETRY
            ns.RequestSpellLoad(id)
        end
    end
end

--- Static facts about a spell: { id, name, harmful, helpful, selfOnly, passive,
--- range, least, tooltipDuration, tooltipRead, tooltipPassed, tooltipStacks,
--- stacksRead, ownRead, tooltipReach, reachRead, sorts, sortsRead, described,
--- gameStacks }.
--- `range` and `least` are how far the spell goes and how near its target
--- may be. `tooltipRead` and `tooltipPassed` are the
--- words the duration was read from and the first time in the description
--- that was not taken for one. `stacksRead` is the words the most stacks were
--- read from, `ownRead` the words that show the effect to be each caster's
--- own, `tooltipReach` and `reachRead` how far around you the description
--- says the spell reaches and the words for it, `sorts` and `sortsRead` the
--- sorts of creature it says the spell works on and the words for that, and
--- `described` is true once a description was there to read.
--- Returns nil while the client does not know the spell's name, with a second
--- value of true if it is still worth asking again.
function Spells:Get(spellID, now)
    if type(spellID) ~= "number" then
        return nil, false
    end
    local info = cache[spellID]
    if not info then
        info = { id = spellID, tries = 0, retry = 0, done = false }
        cache[spellID] = info
    end
    if not info.done and now >= info.retry then
        Load(info, now)
    end
    if info.name then
        return info, not info.done
    end
    return nil, not info.done
end

--- Forget everything read from the client (spells changed, or text arrived).
function Spells:Reset(spellID)
    if spellID then
        cache[spellID] = nil
    else
        for id in pairs(cache) do
            cache[id] = nil
        end
        ns.Wipe(sortsOf)
        seedNames = nil
    end
end

--------------------------------------------------------------------------------
-- Tracking decisions
--------------------------------------------------------------------------------

-- What was learned by seeing an effect with the spell's own name, per kind.
local SEEN_FIELD = { debuff = "exact", buff = "buff" }

-- Where cast results are counted, per kind. "No new debuff on the enemy" says
-- nothing about a buff on you, so the two are never mixed.
local CASTS_FIELD = { debuff = "casts", buff = "buffCasts" }
local HITS_FIELD = { debuff = "hits", buff = "buffHits" }

-- Set while a likely spell is without its icon because its casts left nothing.
local DROPPED_FIELD = { debuff = "dropped", buff = "buffDropped" }

--- True when casts of a spell have left too little behind for it to be taken
--- for a status spell on the strength of its tooltip.
local function LeavesNothing(casts, hits)
    return (casts >= EMPTY_CASTS and hits == 0) or (casts >= DEMOTE_CASTS and hits / casts <= DEMOTE_RATIO)
end

--- Where the spell's effect lands: "debuff" (on enemies) or "buff" (on you, or
--- on the friend you have targeted).
local function KindOf(info, user, learned, seed, data)
    if user and (user.kind == "buff" or user.kind == "debuff") then
        return user.kind
    end
    if data and data.kind then
        return data.kind
    end
    if seed then
        return "debuff"
    end
    -- What has been seen says more than what the client says a spell can be
    -- cast on: an attack can leave its effect on you rather than on its target.
    if learned and learned.exact then
        return "debuff"
    end
    if learned and learned.buff then
        return "buff"
    end
    if info.harmful == true then
        return "debuff"
    end
    if info.helpful == true or info.selfOnly == true then
        return "buff"
    end
    return "debuff"
end

--- Decides how a spell is treated.
--- Returns tracked, area, duration, source, kind, followed:
---   tracked   whether its status effect is followed and gets an icon
---   area      whether a debuff is judged against every enemy in the fight
---             (true) or only your target (false); always false for a buff
---   duration  how long the effect is assumed to last when it cannot be watched
---   source    why: "you", "ignored", "seen", "data" (the game's own data),
---             "built-in", "tooltip", "learned", "demoted", "brief" (its effect
---             is over at once, so it has no icon), "nothing" (the game's own
---             data says it leaves nothing), or nil when it simply does not
---             look like a status effect
---   kind      "debuff" or "buff"
---   followed  whether its casts are entered in the books. The same as
---             tracked, but for a spell that only goes without an icon
---             because its effect is over at once: that effect is followed
---             like any other, so that its ending is known for what it is
---             and is not taken for another cast landing.
function Spells:Tracking(info)
    local name = info.name
    local user = ns.db.spells[name]
    local learned = ns.db.learned[name]
    local seed = IsSeed(name)
    local data = self:Data(info)
    local kind = KindOf(info, user, learned, seed, data)
    -- What the game's data says, where it speaks of the kind of effect that
    -- will be looked for.
    local known = data and data.kind == kind

    local tracked, source = false, nil
    if user and user.track ~= nil then
        tracked = user.track
        source = tracked and "you" or "ignored"
    elseif info.passive then
        tracked = false
    elseif learned and learned[SEEN_FIELD[kind]] then
        tracked, source = true, "seen"
    elseif data and data.nothing then
        -- Its effects are all over at once. Whatever changed on the enemy
        -- while it was cast was someone else's doing.
        source = "nothing"
    else
        local casts = learned and learned[CASTS_FIELD[kind]] or 0
        local hits = learned and learned[HITS_FIELD[kind]] or 0
        local likely
        if known then
            likely = true
        elseif kind == "buff" then
            likely = (info.helpful == true or info.selfOnly == true) and info.tooltipDuration ~= nil
        else
            likely = seed or (info.harmful == true and info.tooltipDuration ~= nil)
        end
        if likely then
            local share = casts > 0 and hits / casts or 1
            if LeavesNothing(casts, hits)
                or (learned and learned[DROPPED_FIELD[kind]] and share < RESTORE_RATIO) then
                source = "demoted"
            elseif known then
                tracked, source = true, "data"
            else
                tracked, source = true, (seed and kind == "debuff") and "built-in" or "tooltip"
            end
        elseif casts >= PROMOTE_CASTS and hits / casts >= PROMOTE_RATIO then
            tracked, source = true, "learned"
        end
    end

    local area
    if kind == "buff" then
        area = false
    elseif user and user.aoe ~= nil then
        area = user.aoe
    elseif known then
        area = data.area
    elseif seed then
        area = true
    else
        -- Not castable on an enemy and not a helpful spell: no target at all.
        area = info.harmful == false and info.helpful ~= true
    end

    -- A tooltip shows the length as your talents make it; the game's data
    -- only the length the skill starts with.
    local dataDuration = known and data.duration or nil
    local duration = (user and user.duration)
        or (learned and learned.duration)
        or info.tooltipDuration
        or dataDuration
        or DEFAULT_DURATION

    -- An effect that is over at once earns no icon by itself. Always is your
    -- word for an icon, and a length you gave the effect is your word for
    -- that, so neither is second-guessed. A length that is only a guess is
    -- not known to be short. One whose casts kept leaving nothing has no icon
    -- for this reason first: it had none to lose.
    local followed = tracked
    if (tracked or source == "demoted") and source ~= "you" and not (user and user.duration) then
        local lasts = (learned and learned.duration) or info.tooltipDuration or dataDuration
        if type(lasts) == "number" and lasts <= BRIEF then
            tracked, source = false, "brief"
        end
    end

    return tracked, area, duration, source, kind, followed
end

--- What the game's own data says of how often a spell's effect stacks: the
--- number for one that does, false for one that does not, nil while the
--- client has not said. It may keep that back while effect details are
--- hidden, so it is asked again until it has answered, or has had nothing to
--- say with the details open: then this client cannot be asked. Once it has
--- answered it is not asked again.
---
--- `info.gameOnce` is set where a game that can be asked has the effect as
--- going on once: it answered with less than two, or with nothing while the
--- details were open. That is more than a client that cannot be asked at all
--- has to say (see Spells:Stacking).
function Spells:GameStacks(info)
    local most = info.gameStacks
    if most == nil then
        local asked
        most, asked = ns.SpellMaxStacks(info.id)
        if most ~= nil then
            info.gameOnce = most < STACKS_MIN or nil
            most = most >= STACKS_MIN and most <= STACKS_MAX and most
        elseif not ns.AurasSecret() then
            most = false
            info.gameOnce = asked or nil
        end
        info.gameStacks = most
    end
    return most
end

--- The most times a spell's effect can be on one unit, when that is more than
--- once: what you said with /se stacks, or else the largest of what the game
--- says of the spell (or its data says, where the game cannot be asked or
--- keeps that back), what its tooltip says, and what has been read off a
--- unit. Nil for an effect that does not stack.
---
--- A number read off a unit is not always a number of stacks. An effect with
--- charges (it works so many times and is then used up, like a buff that
--- answers the next thirty blows) shows what is left of them in the same
--- place. So what was read does not count once the number was seen to go
--- down while the effect stayed (Spells:LearnCharges). Nor where the game's
--- own data has the effect as going on once, unless the number was seen to
--- go up on a unit: that is a stack being added, whatever the data says.
function Spells:Stacking(info)
    local user = ns.db.spells[info.name]
    local most = user and user.stacks
    if type(most) ~= "number" then
        local game = self:GameStacks(info)
        if not game and not info.gameOnce then
            -- The game would not say, or cannot be asked: its data can.
            local data = self:Data(info)
            game = data and data.stacks
        end
        local learned = ns.db.learned[info.name]
        local seen = learned and (learned.stacked or not info.gameOnce) and learned.stacks
        most = info.tooltipStacks
        if type(seen) == "number" and (not most or seen > most) then
            most = seen
        end
        if game and (not most or game > most) then
            most = game
        end
    end
    if type(most) == "number" and most >= STACKS_MIN then
        return most
    end
    return nil
end

--- Where the most stacks of a spell comes from: "you", "tooltip", "game" (the
--- game's own data for the spell), "seen" (read off a unit in play), or nil
--- for one that does not stack.
function Spells:StackingSource(info)
    local most = self:Stacking(info)
    if not most then
        return nil
    end
    local user = ns.db.spells[info.name]
    if user and type(user.stacks) == "number" then
        return "you"
    end
    if info.tooltipStacks == most then
        return "tooltip"
    end
    if info.gameStacks == most then
        return "game"
    end
    local data = not info.gameStacks and not info.gameOnce and self:Data(info)
    return data and data.stacks == most and "game" or "seen"
end

--- True when a unit carries the spell's effect only once, whoever put it
--- there, so that another player's copy counts for as much as yours: what you
--- said with /se anyone or /se mine, or else what the tooltip shows (see
--- Spells.ParseOwn). A spell whose description could not be read counts as
--- your own.
function Spells:Shared(info)
    local user = ns.db.spells[info.name]
    if user and user.shared ~= nil then
        return user.shared
    end
    return info.described == true and info.ownRead == nil
end

--- Your own choices for a spell, made on first use: { track, kind, aoe,
--- duration, stacks, shared }.
function Spells:Choice(name)
    local choice = ns.db.spells[name]
    if not choice then
        choice = {}
        ns.db.spells[name] = choice
    end
    return choice
end

--- Drops a spell's choices again once none are left, so that it is treated
--- exactly like a spell nobody has touched.
function Spells:Tidy(name)
    local choice = ns.db.spells[name]
    if choice and next(choice) == nil then
        ns.db.spells[name] = nil
    end
end

--- Where a spell's assumed duration comes from: "you", "seen" (read off a unit
--- in play), "tooltip", "data" (the game's own data for the skill), or
--- "guess" when nothing better is known.
function Spells:DurationSource(info)
    local user = ns.db.spells[info.name]
    local learned = ns.db.learned[info.name]
    if user and user.duration then
        return "you"
    elseif learned and learned.duration then
        return "seen"
    elseif info.tooltipDuration then
        return "tooltip"
    end
    local data = self:Data(info)
    if data and data.duration then
        local _, _, _, _, kind = self:Tracking(info)
        if data.kind == kind then
            return "data"
        end
    end
    return "guess"
end

--- Whether the spell's casts are worth following at all. Spells that are not
--- tracked yet are still followed, quietly, so the addon can learn from them.
function Spells:Watched(info)
    local user = ns.db.spells[info.name]
    if user and user.track ~= nil then
        return user.track
    end
    return not info.passive
end

--- True when an effect of this kind carrying this exact name has been seen, so
--- a direct look at the unit can confirm or rule out the spell's effect.
function Spells:IsExact(name, kind)
    local learned = ns.db.learned[name]
    return learned ~= nil and learned[SEEN_FIELD[kind]] == true
end

--------------------------------------------------------------------------------
-- Learning
--------------------------------------------------------------------------------

local function Learned(name)
    local learned = ns.db.learned[name]
    if not learned then
        learned = { casts = 0, hits = 0 }
        ns.db.learned[name] = learned
    end
    return learned
end

--- Records the outcome of one cast: did a new effect of yours, of the kind
--- the cast was judged as, follow it?
function Spells:Evidence(name, hit, kind)
    local learned = Learned(name)
    local castsField, hitsField = CASTS_FIELD[kind] or "casts", HITS_FIELD[kind] or "hits"
    local casts = (learned[castsField] or 0) + 1
    local hits = (learned[hitsField] or 0) + (hit and 1 or 0)
    if casts > EVIDENCE_CAP then
        casts, hits = casts / 2, hits / 2
    end
    learned[castsField], learned[hitsField] = casts, hits
    local dropped = DROPPED_FIELD[kind] or "dropped"
    if LeavesNothing(casts, hits) then
        learned[dropped] = true
    elseif hits / casts >= RESTORE_RATIO then
        learned[dropped] = nil
    end
    ns.Log("%s: %s (%d of %d casts left an effect)", name, hit and "new effect seen" or "no new effect",
        floor(hits + 0.5), floor(casts + 0.5))
    ns.MarkDirty()
end

--- Takes down what earlier versions counted, once, when their saved settings
--- are first loaded.
---
--- Before 0.3.6, a skill used on an enemy that died in that moment counted
--- as having left something there: the dead enemy's effects going looked
--- like one arriving. Before 0.5.36, a change on an enemy within a cast's
--- wait counted for the cast even while somebody in your group was fighting
--- near you, whose own effects were as likely to be the change (see
--- "Someone else's effects" in Tracker.lua): that earned a druid's Wrath an
--- icon in a party. For a real status spell either only ever erred on the
--- side of keeping its icon, and nothing changes for it here. For a skill
--- that leaves nothing it could add up to an icon it should not have. Which
--- of the counts came that way is not known, so they no longer earn an icon
--- by themselves: a skill that nothing else speaks for has to be seen
--- leaving something a few more times.
function Spells.DiscountEarlier(learned)
    for _, record in pairs(learned) do
        if type(record) == "table" and not record.exact then
            local casts, hits = record.casts, record.hits
            if type(casts) == "number" and type(hits) == "number" and hits > casts * EARLIER_RATIO then
                record.hits = floor(casts * EARLIER_RATIO)
            end
        end
    end
end

--- Records that an effect with the spell's own name was read outright: a debuff
--- off an enemy, or a buff off you or a friend.
function Spells:LearnExact(name, duration, kind)
    local learned = Learned(name)
    local field = SEEN_FIELD[kind]
    local changed = not learned[field]
    learned[field] = true
    if kind == "buff" and duration == 0 then
        duration = MAX_DURATION -- a buff with no timer lasts until something removes it
    end
    if type(duration) == "number" and duration >= MIN_DURATION and duration <= MAX_DURATION then
        if learned.duration ~= duration then
            learned.duration = duration
            changed = true
        end
    end
    if changed then
        ns.Log("%s: its %s was read directly, lasts %s", name, kind,
            learned.duration and (learned.duration .. "s") or "an unknown time")
        ns.MarkDirty()
    end
end

-- The most spell ids kept for one skill's effect. Each rank of a skill has an
-- id of its own, and few skills have more ranks than this.
local IDS_MOST = 24

--- Records the spell id an effect of yours with the spell's own name was read
--- under on an enemy. That is what the game's own display goes by (see "The
--- game decides" in Core.lua): a skill whose effect was read under the id of
--- the skill itself is one the game can be left to judge alone. True when
--- the id is new.
function Spells:LearnId(name, id)
    if type(id) ~= "number" or id <= 0 then
        return false
    end
    local learned = Learned(name)
    local ids = learned.ids
    if type(ids) ~= "table" then
        ids = {}
        learned.ids = ids
    end
    if ids[id] then
        return false
    end
    local count = 0
    for _ in pairs(ids) do
        count = count + 1
    end
    if count >= IDS_MOST then
        return false
    end
    ids[id] = true
    ns.Log("%s: its effect was read under spell id %d", name, id)
    ns.MarkDirty()
    return true
end

--- The spell ids a skill's effect was read under on an enemy, as a set, or
--- nil when it never was.
function Spells:Ids(name)
    local learned = ns.db.learned[name]
    local ids = learned and learned.ids
    return type(ids) == "table" and ids or nil
end

--- Records how many times over an effect with the spell's own name was read
--- on a unit. That is how a spell whose tooltip does not say so in words this
--- file knows is found to stack: to at least that many. `grew` is true when
--- the number was seen to go up on an effect that stayed on the unit.
function Spells:LearnStacks(name, stacks, grew)
    if type(stacks) ~= "number" or stacks < STACKS_MIN or stacks > STACKS_MAX then
        return
    end
    local learned = Learned(name)
    if learned.charges then
        return -- that number is of its charges
    end
    if grew and not learned.stacked then
        learned.stacked = true
        ns.MarkDirty()
    end
    if type(learned.stacks) ~= "number" or stacks > learned.stacks then
        learned.stacks = stacks
        ns.Log("%s: read %d times over on a unit, so its effect stacks", name, stacks)
        ns.MarkDirty()
    end
end

--- Records that the number read on a spell's effect went down while the
--- effect stayed on the unit as it was. Stacks do not do that: the number
--- counts what is left of the effect (its charges), not how many times over
--- it is there. What was taken for its stacks is dropped, and no number read
--- off a unit is taken for them again.
function Spells:LearnCharges(name)
    local learned = Learned(name)
    if learned.charges ~= true then
        learned.charges = true
        learned.stacks, learned.stacked = nil, nil
        ns.Log("%s: the number on its effect went down while the effect stayed, so it counts charges, not stacks", name)
        ns.MarkDirty()
    end
end

--- Drops every number of stacks that versions before 0.5.20 read off a unit,
--- once, when their saved settings are first loaded: until then the charges
--- of an effect were taken for stacks, and a buff with charges showed the
--- green check for as long as it was on. A real number of stacks is read
--- again the next time the effect is seen.
function Spells.ForgetStacksRead(learned)
    for _, record in pairs(learned) do
        if type(record) == "table" then
            record.stacks = nil
        end
    end
end

--------------------------------------------------------------------------------
-- How long another player's copy lasts
--
-- A talent can make your effect last longer than the same spell does from
-- someone without it: a warrior's shouts last half again as long with one. So
-- how long yours lasts is not how long theirs does. In a fight, where a group
-- member's cast is heard and nothing on the unit can be read, giving theirs
-- your time would leave the cross up after their effect had gone.
--
-- Out of a fight their copy can be read, and often who put it there. What a
-- member's own copy was read to last is what their casts are given from then
-- on. Without that, theirs is given two thirds of yours, and no more than the
-- shortest copy of anyone else's that was read. An effect that stacks is one
-- effect which every caster adds to and renews, so it keeps its whole time.
--
-- None of this is saved. It is about the people you are with, and is dropped
-- when the group changes (Core.lua).
--------------------------------------------------------------------------------

local THEIR_SHARE = 2 / 3 -- of how long yours lasts, for a copy nothing is known of

local copyTimes = {} -- spell name -> the shortest another player's copy of its effect was read to last
local memberTimes = {} -- group token -> { spell name -> the shortest that member's copy was read to last }

--- Records that another player's copy of a spell's effect was read off a
--- unit: how long it lasts and, where the game says who put it there, which
--- group member that is (`token`, see ns.GroupToken). Returns "member" or
--- "anyone" when that was news, about the member or about nobody in
--- particular, and nil when it was not.
function Spells:LearnCopy(name, duration, token)
    if type(duration) ~= "number" or duration < MIN_DURATION or duration > MAX_DURATION then
        return nil -- one with no timer, say: nothing to go by
    end
    local news
    local shortest = copyTimes[name]
    if not shortest or duration < shortest then
        copyTimes[name] = duration
        news = "anyone"
    end
    if token then
        local times = memberTimes[token]
        if not times then
            times = {}
            memberTimes[token] = times
        end
        if not times[name] or duration < times[name] then
            times[name] = duration
            news = "member"
            ns.Log("%s: the copy %s put there lasts %ds", name, token, duration)
        end
    end
    return news
end

--- How long a group member's cast of a spell is taken to leave its effect
--- for, where it can only be heard. `mine` is how long yours lasts, or their
--- rank of it where that is less. `token` is the name the member was heard
--- under, and `stacking` is true for an effect that stacks.
function Spells:CopyTime(name, mine, token, stacking)
    local times = token and memberTimes[token]
    local known = times and times[name]
    if known then
        return known
    end
    local time = stacking and mine or mine * THEIR_SHARE
    local shortest = copyTimes[name]
    if shortest and shortest < time then
        time = shortest
    end
    return time
end

--- Forgets what was read of other players' copies: the group has changed, and
--- with it whom each party or raid name stands for.
function Spells:ForgetCopies()
    ns.Wipe(copyTimes)
    ns.Wipe(memberTimes)
end

--------------------------------------------------------------------------------
-- How far an area skill reaches
--
-- A skill that hits every enemy around you does nothing for one that stands
-- further off than it reaches (see "Enemies out of reach" in Core.lua). How
-- far that is comes from the skill's description where it says ("all
-- enemies within 10 yards"), else from the game's own data, and from the list
-- of well known area debuffs for one of those. For any other skill it is not
-- known, and no enemy is ever left out of its count. Nor for one that is
-- thrown further than the data says it spreads (since 0.5.45): that figure
-- is measured from where the skill lands, not from where you stand.
--
-- That figure can be too small: a talent, another version of the game. A
-- cast that shows on an enemy taken to be out of reach says so. One such
-- cast could be a coincidence, somebody else's effect arriving there in the
-- same moment. From the second on, the skill is taken to reach past where
-- the nearest of those enemies stood, and that is kept with the settings.
--------------------------------------------------------------------------------

local REACH_PROOF = 2 -- casts seen to show on an enemy out of reach before the reach is put further
local REACH_PAST = 1 -- yards past where that enemy stood

--- How far around you an area skill reaches, in yards, or nil when that is
--- not known.
function Spells:Reach(info)
    local reach = info.tooltipReach
    if not reach then
        local data = self:Data(info)
        reach = data and data.area and data.reach
        if reach and type(info.range) == "number" and info.range > reach then
            -- Thrown, or cast at an enemy, further than its effect spreads:
            -- the data's figure is then how far it spreads around the place
            -- it lands, and says nothing of how near to you an enemy has to
            -- be. A shout or a stomp has no range of its own.
            reach = nil
        end
    end
    if not reach then
        IsSeed(info.name)
        reach = seedReach[info.name]
    end
    if not reach then
        return nil
    end
    local learned = ns.db.learned[info.name]
    local further = learned and learned.reach
    if type(further) == "number" and further > reach then
        reach = further
    end
    return reach
end

--- A cast of this skill showed on an enemy that was taken to be at least
--- `far` yards away, which is further than the skill was thought to reach.
--- Returns the reach it is given from now on when that makes it further,
--- and nil while one such cast is all there is.
function Spells:Outreached(name, far)
    local learned = Learned(name)
    local seen = (type(learned.beyond) == "number" and learned.beyond or 0) + 1
    local nearest = type(learned.beyondAt) == "number" and learned.beyondAt < far and learned.beyondAt or far
    if seen < REACH_PROOF then
        learned.beyond, learned.beyondAt = seen, nearest
        return nil
    end
    learned.beyond, learned.beyondAt = nil, nil
    local reach = nearest + REACH_PAST
    if type(learned.reach) == "number" and learned.reach >= reach then
        return nil
    end
    learned.reach = reach
    return reach
end

--- Drops every reach that versions before 0.5.42 learned, and what they had
--- noted toward one, once, when their saved settings are first loaded. They
--- took any change in a cast's wait on an enemy out of reach for the skill
--- reaching it, also one of somebody else's effects in a group's fight, and
--- one that came a second after a skill that lands the moment it is used.
--- What they learned could only ever make a reach too long, and nothing took
--- it back: a skill then showed the half circle for enemies it cannot reach.
--- One that really reaches further is found out again by two casts. Done
--- once more for versions before 0.5.52, which could take a large creature
--- at your side for one 25 yards off (a druid's Demoralizing Roar was taken
--- to reach 26 yards that way).
function Spells.ForgetReach(learned)
    for _, record in pairs(learned) do
        if type(record) == "table" then
            record.reach, record.beyond, record.beyondAt = nil, nil, nil
        end
    end
end

--------------------------------------------------------------------------------
-- Creatures that are immune
--
-- When the game calls an enemy immune to a skill of yours (see "Immune units"
-- in Tracker.lua), that is nearly always true of every creature of its kind:
-- an elemental does not bleed. So it is kept by kind of creature, with the
-- settings, and the next one of that kind is known for it before the first
-- cast.
--
-- Not on the bare word, though. An immunity can be passing (a shield, a
-- banishment), and the word can be about someone else's attack in the moment
-- yours missed. A kind is counted on as immune once the game has said so on
-- two occasions, or on one that was proven: you were on your own, and your
-- hits landed on the creature right before and right after it turned the
-- spell away, so that it was behind no shield (see "Immune units" in
-- Tracker.lua). And only while no creature of that kind has been seen to
-- carry the effect. A kind that was both called immune and seen to carry
-- the effect has an immunity that comes and goes: that is kept too, and
-- such a kind is never counted on as immune, in this session or a later one.
--
-- ns.db.immune[spell name][kind] = {
--     seen    on how many occasions the game called that kind immune
--     proven  true once one of them was proven to be no shield
--     name    the creature's name, for showing
--     told    true when you said so yourself (/se immune): that stands until
--             you take it back
--     passes  true for a kind whose immunity comes and goes
-- }
-- `kind` is what ns.UnitKind gives: "#" and the game's number for the
-- creature, or its name where the game tells no number.
--
-- Totems are the one sort of creature that is taken to be immune without
-- the game's word: most of what a skill leaves on an enemy will not go on a
-- totem, and a skill that hits every enemy around you passes a totem by
-- without the game saying anything. Which skills do work on a totem is told
-- nowhere, so that is learned the other way round: once a skill's effect is
-- seen on a totem, totems are judged like any other enemy for that skill.
-- "Seen" is the effect read off a totem, or a cast of the skill seen to land
-- on one on two occasions: a single change in the moment of a cast may have
-- been something else. What is kept of that sits with the kinds, under a
-- name no creature has:
--
-- ns.db.immune[spell name]["*totems"] = {
--     took    on how many occasions a cast was seen to land on a totem
--     passes  true once totems are known to take the effect
-- }
--------------------------------------------------------------------------------

local SURE = 2 -- occasions on which the game called a kind immune before that is counted on
local SEEN_CAP = 99

local takers = {} -- spell name -> { kind -> true }: seen to carry the spell's effect this session

--- What is kept for a spell, by kind. With `create`, a table to add to.
local function Kinds(name, create)
    local saved = ns.db.immune
    if type(saved) ~= "table" then
        if not create then
            return nil
        end
        saved = {}
        ns.db.immune = saved
    end
    local kinds = saved[name]
    if type(kinds) ~= "table" then
        if not create then
            return nil
        end
        kinds = {}
        saved[name] = kinds
    end
    return kinds
end

--- How often a kind was called immune, as far as the saved entry says.
local function Seen(entry)
    return type(entry.seen) == "number" and entry.seen > 0 and entry.seen or 0
end

--- True for a saved entry that says its kind is, or may be, immune: one you
--- named yourself, or one the game called immune that has not been seen to
--- carry the effect since.
local function Held(entry)
    return type(entry) == "table"
        and (entry.told == true or (entry.passes ~= true and (Seen(entry) > 0 or entry.proven == true)))
end

--- True for a saved entry whose kind is counted on as immune.
local function Sure(entry)
    return entry.told == true or (entry.passes ~= true and (entry.proven == true or Seen(entry) >= SURE))
end

--- The game called a creature of this kind immune to a spell, on a new
--- occasion (`shown` is the creature's name, where that is told). Returns
--- "passing" when that kind has been seen to carry the effect, or when
--- this very creature has (`carried`): its immunity comes and goes, which is
--- what is kept of it. Otherwise whether the kind is counted on as immune
--- now, and how many occasions that makes.
function Spells:SawImmune(name, kind, shown, carried)
    local kinds = Kinds(name, true)
    local entry = kinds[kind]
    if type(entry) ~= "table" then
        entry = {}
        kinds[kind] = entry
    end
    entry.name = shown or entry.name
    local took = takers[name]
    if carried or entry.passes == true or (took and took[kind]) then
        if entry.told ~= true then
            entry.passes = true
            entry.seen, entry.proven = nil, nil
        end
        return "passing"
    end
    entry.seen = min(SEEN_CAP, Seen(entry) + 1)
    return Sure(entry), entry.seen
end

--- The last occasion on which a creature of this kind was called immune was
--- proven to be no shield: its kind is counted on as immune from now on.
--- Returns true when that is news.
function Spells:ProveImmune(name, kind)
    local kinds = Kinds(name)
    local entry = kinds and kinds[kind]
    if type(entry) ~= "table" or entry.passes == true or Seen(entry) < 1 then
        return false -- nothing the game said is kept of it, or its immunity comes and goes
    end
    local news = not Sure(entry)
    entry.proven = true
    return news
end

--- An occasion on which a creature of this kind was called immune turned
--- out to be a shield: it is not held against the kind after all.
function Spells:Unsee(name, kind)
    local kinds = Kinds(name)
    local entry = kinds and kinds[kind]
    if type(entry) ~= "table" or entry.passes == true or Seen(entry) < 1 then
        return
    end
    entry.seen = Seen(entry) - 1
    if entry.seen == 0 and entry.told ~= true and entry.proven ~= true then
        kinds[kind] = nil
        if next(kinds) == nil then
            ns.db.immune[name] = nil
        end
    end
end

--- A creature of this kind was seen to carry the spell's effect, so the kind
--- is not immune to it by nature. Returns true when the game had called it
--- immune before: what was kept of that is turned into "comes and goes".
function Spells:Takes(name, kind)
    local took = takers[name]
    if not took then
        took = {}
        takers[name] = took
    end
    took[kind] = true
    local kinds = Kinds(name)
    local entry = kinds and kinds[kind]
    if entry == nil then
        return false -- nothing kept
    end
    if type(entry) ~= "table" then
        kinds[kind] = nil -- not something this addon wrote
        return false
    end
    if entry.told == true or not Held(entry) then
        return false -- you said so yourself, or known for it already
    end
    entry.passes = true
    entry.seen, entry.proven = nil, nil
    return true
end

--- Is this kind of creature counted on as immune to the spell?
function Spells:KindImmune(name, kind)
    local kinds = Kinds(name)
    local entry = kinds and kinds[kind]
    return type(entry) == "table" and Sure(entry)
end

local TOTEMS = "*totems" -- what is kept of totems for a spell, among its kinds

--- Are totems taken to be immune to the spell? They are until its effect
--- has been seen on one.
function Spells:TotemsImmune(name)
    local kinds = Kinds(name)
    local entry = kinds and kinds[TOTEMS]
    return not (type(entry) == "table" and entry.passes == true)
end

--- True once the spell's effect was seen on a creature of a sort its
--- description does not name: the description was read wrongly then. That
--- is kept with what else was learned of the spell (`learned[name].sorts`),
--- so that it goes when that is forgotten: /se auto, and "Forget what it
--- saw" in the settings.
local function AnySort(name)
    local learned = ns.db.learned[name]
    local entry = learned and learned.sorts
    return type(entry) == "table" and entry.passes == true
end

--- Is a creature of this sort one the spell does not work on, as its
--- description has it? Never for a spell whose effect was seen on a creature
--- of a sort it was taken not to work on.
function Spells:Misfit(name, number)
    local only = sortsOf[name]
    return only ~= nil and not only.sorts[number] and not AnySort(name)
end

--- What is kept in the saved report of the sorts a spell works on alone:
--- the words of its description, or the sorts the game's data gives, marked
--- as that. Nil for a spell that works on every sort.
function Spells:SortsKept(info)
    return info.sortsData and "the game's data: " .. info.sortsRead or info.sortsRead
end

--- The spells the addon has looked at that only work on some sorts of
--- creature, by name: { { name, read, data } ... } with the words of the
--- description that say so, or with `data` the sorts the game's data gives,
--- in words. One whose effect was seen on another sort after all is not
--- among them.
function Spells:SortSpells()
    local list = {}
    for name, only in pairs(sortsOf) do
        if not AnySort(name) then
            list[#list + 1] = { name = name, read = only.sortsRead, data = only.sortsData }
        end
    end
    sort(list, function(a, b)
        return a.name < b.name
    end)
    return list
end

local tookAt = {} -- spell name -> when a cast of it was last seen to land on a totem
local sortTookAt = {} -- and on a creature of a sort it was taken not to work on

--- The spell's effect was seen at `when` where it was taken not to go (on
--- a totem, or on a creature of a sort its description does not name): read
--- off the unit with `sure`, otherwise by a cast that was seen to land there.
--- `entry` is what is kept of that for the spell, and `at` when the last
--- such landing was, by spell. Returns true when that settles it, false
--- when it is the first of the two occasions that takes, and nothing at all
--- when it was no new occasion.
local function Took(entry, at, name, sure, when)
    if entry.passes == true then
        return nil -- known already
    end
    if sure then
        entry.passes = true
        return true
    end
    if at[name] == when then
        return nil
    end
    at[name] = when
    local took = type(entry.took) == "number" and entry.took > 0 and entry.took or 0
    entry.took = min(SEEN_CAP, took + 1)
    if entry.took >= SURE then
        entry.passes = true
        return true
    end
    return false
end

--- A totem was seen to carry the spell's effect at `when`: read off it with
--- `sure`, otherwise by a cast that was seen to land there. Returns true
--- when that settles it: from now on totems are judged like any other enemy
--- for this spell. Otherwise false, and nothing at all when it was no new
--- occasion: several totems that change in one moment are one occasion,
--- because whatever else it may have been was the same for all of them.
function Spells:TotemTook(name, sure, when)
    local kinds = Kinds(name, true)
    local entry = kinds[TOTEMS]
    if type(entry) ~= "table" then
        entry = {}
        kinds[TOTEMS] = entry
    end
    return Took(entry, tookAt, name, sure, when)
end

--- The same for a creature of a sort the spell was taken not to work on:
--- once it is settled, the spell is judged on every sort of creature again.
function Spells:SortTook(name, sure, when)
    local learned = Learned(name)
    if type(learned.sorts) ~= "table" then
        learned.sorts = {}
    end
    return Took(learned.sorts, sortTookAt, name, sure, when)
end

--- The names of the spells whose effect totems are known to take, in order.
function Spells:TotemSpells()
    local names = {}
    local saved = ns.db.immune
    if type(saved) == "table" then
        for name, kinds in pairs(saved) do
            local entry = type(name) == "string" and type(kinds) == "table" and kinds[TOTEMS]
            if type(entry) == "table" and entry.passes == true then
                names[#names + 1] = name
            end
        end
    end
    sort(names)
    return names
end

--- You said it yourself: this kind of creature is immune to the spell.
function Spells:SetImmune(name, kind, shown)
    local kinds = Kinds(name, true)
    local entry = kinds[kind]
    if type(entry) ~= "table" then
        entry = { seen = 0 }
        kinds[kind] = entry
    end
    entry.told = true
    entry.passes = nil
    entry.name = shown or entry.name
end

--- What is kept of the kinds of creature that are, or may be, immune to a
--- spell, by name: { { kind, name, seen, told, sure } ... }. `sure` is true
--- for one that is counted on, and `told` for one you named yourself. A kind
--- whose immunity comes and goes is not among them.
function Spells:ImmuneKinds(name)
    local list = {}
    local kinds = Kinds(name)
    if kinds then
        for kind, entry in pairs(kinds) do
            if type(kind) == "string" and Held(entry) then
                local told = entry.told == true
                list[#list + 1] = {
                    kind = kind,
                    name = type(entry.name) == "string" and entry.name or tostring(kind),
                    seen = Seen(entry),
                    told = told or nil,
                    sure = Sure(entry),
                }
            end
        end
    end
    sort(list, function(a, b)
        if a.name ~= b.name then
            return a.name < b.name
        end
        return tostring(a.kind) < tostring(b.kind)
    end)
    return list
end

--- A kind of creature was found to go by this name: what is kept of it
--- without one gets it, for showing.
function Spells:NameKind(kind, shown)
    local saved = ns.db.immune
    if type(saved) ~= "table" then
        return
    end
    for _, kinds in pairs(saved) do
        local entry = type(kinds) == "table" and kinds[kind]
        if type(entry) == "table" and entry.name == nil then
            entry.name = shown
        end
    end
end

--- The names of the spells some kind of creature is, or may be, immune to
--- as far as is kept, in order.
function Spells:ImmuneSpells()
    local names = {}
    local saved = ns.db.immune
    if type(saved) == "table" then
        for name, kinds in pairs(saved) do
            if type(name) == "string" and type(kinds) == "table" then
                for kind, entry in pairs(kinds) do
                    if type(kind) == "string" and Held(entry) then
                        names[#names + 1] = name
                        break
                    end
                end
            end
        end
    end
    sort(names)
    return names
end

--- Forgets what is kept of immune creatures for one spell, or for every
--- spell with no name given, and with it which kinds were seen to carry the
--- effect. Returns how many kinds that were, or might have been, immune
--- were dropped, and whether totems were known to take an effect among
--- them: they are taken to be immune to it again.
function Spells:ForgetImmune(name)
    local dropped, totems = 0, false
    local saved = ns.db.immune
    if type(saved) == "table" then
        for spell, kinds in pairs(saved) do
            if not name or spell == name then
                if type(kinds) == "table" then
                    for kind, entry in pairs(kinds) do
                        if type(kind) == "string" and Held(entry) then
                            dropped = dropped + 1
                        end
                    end
                    local entry = kinds[TOTEMS]
                    if type(entry) == "table" and entry.passes == true then
                        totems = true
                    end
                end
                saved[spell] = nil
            end
        end
    end
    if name then
        takers[name] = nil
    else
        ns.Wipe(takers)
    end
    return dropped, totems
end

--------------------------------------------------------------------------------
-- Effects that take each other's place
--
-- Some effects will not go on a unit together: the one that comes takes the
-- place of the one that was there, or is kept off by it. A skill then does no
-- more for a unit that carries the other effect than for one that carries
-- its own, and its icon shows the same for both (see Carries in Core.lua).
--
-- The game has no list of such effects that an addon could read, and WoW
-- Forever has its own class design, so there is none in here either. One
-- effect is counted for another in two ways:
--
--   * You say so: /se same <skill> = <effect> puts the effect's name with
--     your choices for the skill (`same`, a list of names). That stands
--     until you take it back, whatever the game shows.
--   * The game shows it. Where the effects on a unit can be read, an effect
--     that is gone well before its time at the very reading that finds a new
--     one there has made way for it (see Tracker:Listed). That is kept from
--     the first time and counted on from the second (SURE_SWAPS): an effect
--     can be taken off a unit in the moment another lands for other reasons.
--     And never once the two have been read on one unit together: effects
--     that are there side by side do go together.
--
-- The game is only gone by where one of the two effects was another
-- player's. Two effects of your own that push each other out are as often a
-- choice between two things as the same thing twice, and a skill that uses up
-- an effect of yours as it leaves its own looks no different. Those are
-- yours to name.
--
-- ns.db.alike[one name][the other] = { swaps, apart }, filed under the name
-- that sorts first:
--     swaps   how often one was seen to take the other's place
--     apart   true once both were read on one unit at the same time
--------------------------------------------------------------------------------

local SURE_SWAPS = 2 -- times one effect was seen to take another's place before the two are counted for each other
local SWAPS_CAP = 99
local SAME_MOST = 8 -- effects you can name for one skill

local alikeStamp = 0 -- goes up whenever what counts for what may have changed
local alikeFor = {} -- spell name -> { stamp, same = the names you gave it as they were saved, list = names counted for it or false }
local partners = {} -- effect name -> { other name -> true } for every pair the game showed that is not known to go together
local partnersAt = -1 -- the stamp that was listed at
local spellings = {} -- an effect's name in small letters -> the way the game was seen to spell it

--- What is kept of two effects, in either order. With `create`, an entry to
--- add to.
local function Pair(a, b, create)
    if b < a then
        a, b = b, a
    end
    local saved = ns.db.alike
    if type(saved) ~= "table" then
        if not create then
            return nil
        end
        saved = {}
        ns.db.alike = saved
    end
    local row = saved[a]
    if type(row) ~= "table" then
        if not create then
            return nil
        end
        row = {}
        saved[a] = row
    end
    local entry = row[b]
    if type(entry) ~= "table" then
        if not create then
            return nil
        end
        entry = { swaps = 0 }
        row[b] = entry
    end
    return entry
end

--- How often one of a pair was seen to take the other's place, as far as the
--- saved entry says.
local function Swaps(entry)
    return type(entry.swaps) == "number" and entry.swaps > 0 and entry.swaps or 0
end

--- True for a saved entry whose two effects were seen to take each other's
--- place often enough to be counted for each other, unless they are known to
--- go together (`apart`, which is for the caller to look at).
local function Counted(entry)
    return Swaps(entry) >= SURE_SWAPS
end

--- The effects you named for a spell, as they are saved: a list of names, or
--- nil.
local function Named(name)
    local user = ns.db.spells[name]
    local same = user and user.same
    return type(same) == "table" and same or nil
end

--- An effect was seen to arrive on a unit as another one went from it before
--- its time: the one took the other's place. Returns "counted" when the two
--- are counted for each other from now on, "seen" when this was the first
--- time, nil when they were counted on already, and false when nothing is
--- made of it: the two are known to go together.
function Spells:SawSwap(came, went)
    if type(came) ~= "string" or type(went) ~= "string" or came == went then
        return false
    end
    local entry = Pair(came, went, true)
    if entry.apart == true then
        return false
    end
    local before = Counted(entry)
    entry.swaps = min(SWAPS_CAP, Swaps(entry) + 1)
    alikeStamp = alikeStamp + 1
    if before then
        return nil
    end
    return Counted(entry) and "counted" or "seen"
end

--- Two effects were read on one unit at the same time, so they do go
--- together. Returns true when they had been counted for each other until
--- now, false when one had only been seen to take the other's place, and nil
--- when nothing was kept of the two.
function Spells:SawTogether(a, b)
    local entry = Pair(a, b)
    if not entry or entry.apart == true then
        return nil
    end
    local was = Counted(entry)
    entry.apart = true
    alikeStamp = alikeStamp + 1
    return was
end

--- The effects one was seen to take the place of, or to make way for, and
--- has not been read together with: other name -> true. Nil when there are
--- none.
function Spells:Partners(name)
    if partnersAt ~= alikeStamp then
        partnersAt = alikeStamp
        ns.Wipe(partners)
        local saved = ns.db.alike
        if type(saved) == "table" then
            for a, row in pairs(saved) do
                if type(a) == "string" and type(row) == "table" then
                    for b, entry in pairs(row) do
                        if type(b) == "string" and type(entry) == "table" and entry.apart ~= true and Swaps(entry) > 0 then
                            partners[a] = partners[a] or {}
                            partners[a][b] = true
                            partners[b] = partners[b] or {}
                            partners[b][a] = true
                        end
                    end
                end
            end
        end
    end
    return partners[name]
end

--- The effects that count as a spell's own on a unit: the ones you named for
--- it, and the ones the game was seen to put in its place or the other way
--- round. A list of names, or nil when there are none. `seen` on the list
--- holds the names that came from the game.
function Spells:Alike(name)
    local kept = alikeFor[name]
    local same = Named(name)
    -- (Your choices for a spell can be cleared as a whole from elsewhere,
    -- and the names with them: then the list they were in is not this one.)
    if kept and kept.stamp == alikeStamp and kept.same == same then
        return kept.list or nil
    end
    local list, has = { seen = {} }, {}
    if same then
        for i = 1, #same do
            local other = same[i]
            if type(other) == "string" and other ~= name and not has[other] then
                has[other] = true
                list[#list + 1] = other
            end
        end
    end
    local shown = self:Partners(name)
    if shown then
        for other in pairs(shown) do
            local entry = Pair(name, other)
            if entry and Counted(entry) then
                list.seen[other] = true
                if not has[other] then
                    has[other] = true
                    list[#list + 1] = other
                end
            end
        end
    end
    sort(list)
    if not kept then
        kept = {}
        alikeFor[name] = kept
    end
    kept.stamp, kept.same = alikeStamp, same
    kept.list = #list > 0 and list or false
    return kept.list or nil
end

--- A number that changes whenever the answer of Spells:Alike may have.
function Spells:AlikeStamp()
    return alikeStamp
end

--- What counts as a spell's own effect and who said so, for showing:
--- { { name, told, seen } ... } in order, where `told` is true for one you
--- named and `seen` for one the game showed.
function Spells:SameAs(name)
    local out = {}
    local list = self:Alike(name)
    if list then
        local told = {}
        local same = Named(name)
        if same then
            for i = 1, #same do
                told[same[i]] = true
            end
        end
        for i = 1, #list do
            out[#out + 1] = { name = list[i], told = told[list[i]] or nil, seen = list.seen[list[i]] or nil }
        end
    end
    return out
end

--- You said it yourself: a unit that carries this effect is as good as one
--- that carries the spell's own. Returns true when that is news, false when
--- you had named it already, and nil with "self" for the spell's own name or
--- "full" when no more can be named for one spell. The third return is the
--- name as it is kept: spelled the way the game spells it where that is
--- known, from a skill it knows by that name or from an effect seen on a
--- unit.
function Spells:NameSame(name, effect)
    local known = ns.SpellName(effect)
    if known and known:lower() == effect:lower() then
        effect = known
    else
        effect = spellings[effect:lower()] or effect
    end
    if effect:lower() == name:lower() then
        return nil, "self"
    end
    local same = Named(name)
    if same then
        for i = 1, #same do
            if type(same[i]) == "string" and same[i]:lower() == effect:lower() then
                return false
            end
        end
        if #same >= SAME_MOST then
            return nil, "full"
        end
    else
        same = {}
        self:Choice(name).same = same
    end
    same[#same + 1] = effect
    alikeStamp = alikeStamp + 1
    return true, nil, effect
end

--- Takes back what you named for a spell: one effect, or all of them with
--- no effect given. Returns how many names that were.
function Spells:UnnameSame(name, effect)
    local same = Named(name)
    if not same then
        return 0
    end
    local dropped = 0
    for i = #same, 1, -1 do
        if not effect or (type(same[i]) == "string" and same[i]:lower() == effect:lower()) then
            table.remove(same, i)
            dropped = dropped + 1
        end
    end
    if #same == 0 then
        ns.db.spells[name].same = nil
        self:Tidy(name)
    end
    return dropped
end

--- You said the opposite: this effect, or every effect with none given, is
--- not to count as the spell's own. A name of yours is taken back. A pair
--- the game showed is put down as one that goes together, so that it is not
--- counted on again whatever the game shows next; naming it brings it back.
--- Returns how many effects no longer count.
function Spells:NotSame(name, effect)
    local list = self:Alike(name)
    local wanted = effect and effect:lower()
    local dropped = 0
    if list then
        for i = 1, #list do
            local other = list[i]
            if not wanted or other:lower() == wanted then
                dropped = dropped + 1
                if list.seen[other] then
                    local entry = Pair(name, other)
                    if entry then
                        entry.apart = true
                    end
                end
            end
        end
    end
    self:UnnameSame(name, effect)
    alikeStamp = alikeStamp + 1
    return dropped
end

--- The game spells an effect this way. A name you typed in other letters,
--- small for capital, is put right, so that it is found on a unit.
function Spells:Spelled(effect)
    local lower = effect:lower()
    if spellings[lower] == effect then
        return
    end
    spellings[lower] = effect
    for _, user in pairs(ns.db.spells) do
        local same = type(user) == "table" and user.same
        if type(same) == "table" then
            for i = 1, #same do
                if type(same[i]) == "string" and same[i] ~= effect and same[i]:lower() == lower then
                    same[i] = effect
                    alikeStamp = alikeStamp + 1
                end
            end
        end
    end
end

--- Forgets what the game showed of effects taking each other's place: for
--- one name, or all of it with no name given.
function Spells:ForgetAlike(name)
    local saved = ns.db.alike
    if type(saved) == "table" then
        for a, row in pairs(saved) do
            if type(row) == "table" then
                for b in pairs(row) do
                    if not name or a == name or b == name then
                        row[b] = nil
                    end
                end
                if next(row) == nil then
                    saved[a] = nil
                end
            else
                saved[a] = nil -- not something this addon wrote
            end
        end
    end
    alikeStamp = alikeStamp + 1
end

--------------------------------------------------------------------------------
-- How long a cast takes to show on its target
--
-- When the only thing the client reports is that a unit's effects changed, a
-- cast is judged by whether that happens soon after it. The shorter the wait,
-- the less often something else changing on the unit is mistaken for the cast,
-- and the more often a cast that was slow to show is called a miss.
--
-- A spell used at arm's length shows at once, so the gap is timed and the wait
-- cut down to fit. One cast from a distance may have to fly there, for longer
-- or shorter depending on where you stand, so it always gets the full wait.
--
-- A wait of half a second is still long in a group, where an enemy's effects
-- change a few times a second for reasons that are none of yours. In play,
-- about one cast in three of a skill that leaves nothing was followed by
-- such a change within its wait, and a cast that missed was shown as landed
-- as often. So a spell is held to what its casts have been seen to do:
--
--   * One whose casts have kept showing at once is given a quarter of a
--     second and no more.
--   * One whose casts have kept showing in the very frame they were
--     announced, which is what the game was seen to do with every skill used
--     at arm's length, is held to that frame, give or take a twentieth of a
--     second for a report that comes a frame apart from its cast.
--
-- Whatever shows inside the shorter wait and not in the frame itself counts
-- against it, so a spell that stops showing that fast gets its time back. What
-- comes later than that is no longer taken for the cast, with one exception:
-- where the game says in a word what an attack did, a cast that got neither
-- a word nor a change in its frame was not answered yet, and the first
-- fitting change in the next half second or so is its landing (see "Landing
-- late" in Tracker.lua). Core.lua keeps a few lines about every change that
-- came after the frame in the saved report, taken for the cast or not, so
-- that it can be checked afterwards that this went the right way.
--------------------------------------------------------------------------------

local WAIT_MIN, WAIT_MAX = 0.5, 3.0 -- seconds
local WAIT_NEAR = 1.5 -- for a spell used at arm's length that has not been timed yet
local NEAR = 10 -- yards: no flight time to speak of within this
local LAG_TIMED = 3 -- landings to time before a spell's gap is trusted
local LAG_FADE = 0.3 -- how fast an old, longer gap is forgotten
local PROMPT = 0.15 -- a cast that showed within this long of being announced showed at once
local PROMPT_SEEN, PROMPT_SHARE = 5, 0.8 -- how many landings at once, and what share of all, hold a spell to it
local WAIT_PROMPT = 0.25 -- how long such a spell is given
local INSTANT_SEEN, INSTANT_SHARE = 3, 0.9 -- the same for landings in the very frame of the cast
local WAIT_INSTANT = 0.05 -- how long such a spell is given, before the cast is announced and after
local LATE_SEEN, LATE_SHARE = 3, 0.5 -- how many landings, and how few of them in the frame, make a spell one that shows late
local PROMPT_CAP = 20 -- halve the counts past this so old results fade

Spells.WAIT_MAX = WAIT_MAX
Spells.WAIT_PROMPT = WAIT_PROMPT
Spells.WAIT_INSTANT = WAIT_INSTANT

--- How long to wait for a cast of this spell to change the effects on its
--- target before deciding that it left nothing there. The second value is
--- true for a spell that is held to the frame of its cast: a change is then
--- not looked for any longer before the cast is announced than after it.
function Spells:Wait(info)
    if type(info.range) ~= "number" or info.range > NEAR then
        return WAIT_MAX
    end
    local learned = ns.db.learned[info.name]
    local prompt = learned and learned.prompt
    if type(prompt) == "number" then
        local landings = prompt + (type(learned.tardy) == "number" and learned.tardy or 0)
        local instant = learned.instant
        if type(instant) == "number" and instant >= INSTANT_SEEN and instant >= INSTANT_SHARE * landings then
            return WAIT_INSTANT, true
        end
        if prompt >= PROMPT_SEEN and prompt >= PROMPT_SHARE * landings then
            return WAIT_PROMPT
        end
    end
    local lag = learned and learned.lag
    local timed = learned and learned.timed
    if type(lag) ~= "number" or type(timed) ~= "number" or timed < LAG_TIMED then
        return WAIT_NEAR
    end
    return max(WAIT_MIN, min(WAIT_MAX, 2 * lag + 0.5))
end

--- True for a spell whose casts have mostly shown on the unit outside the
--- frame they were announced in: a change that comes a while after a cast of
--- it is then as good a sign of its landing as there is.
function Spells:ShowsLate(name)
    local learned = ns.db.learned[name]
    local prompt = learned and learned.prompt
    if type(prompt) ~= "number" then
        return false
    end
    local landings = prompt + (type(learned.tardy) == "number" and learned.tardy or 0)
    local instant = type(learned.instant) == "number" and learned.instant or 0
    return landings >= LATE_SEEN and instant < LATE_SHARE * landings
end

--- True for a spell that reaches its target the moment it is cast, as far as
--- is known: one used at arm's length that is not known to show late, or one
--- cast from further off whose casts have kept showing in the very frame they
--- were announced in. What the game says of the target in that moment can be
--- about such a cast. (One that has to fly there is answered when it arrives,
--- and a word said as it sets off is about something else.)
function Spells:AtOnce(info)
    if self:ShowsLate(info.name) then
        return false
    end
    if type(info.range) == "number" and info.range <= NEAR then
        return true
    end
    local learned = ns.db.learned[info.name]
    local prompt = learned and learned.prompt
    local instant = learned and learned.instant
    if type(prompt) ~= "number" or type(instant) ~= "number" then
        return false
    end
    local landings = prompt + (type(learned.tardy) == "number" and learned.tardy or 0)
    return instant >= INSTANT_SEEN and instant >= INSTANT_SHARE * landings
end

--- Records that a cast of this spell showed on its target `delay` seconds
--- after it went off: none at all when it showed in the very frame the cast
--- was announced, and less than none when it showed before that.
function Spells:Landed(name, delay)
    local learned = Learned(name)
    local sameFrame = delay == 0
    delay = max(0, min(WAIT_MAX, delay))
    local lag = learned.lag
    if type(lag) ~= "number" then
        lag = delay
    else
        lag = max(delay, lag - LAG_FADE * (lag - delay))
    end
    learned.lag = floor(lag * 100 + 0.5) / 100
    local timed = type(learned.timed) == "number" and learned.timed or 0
    learned.timed = min(LAG_TIMED, timed + 1)
    -- How many of its landings showed at once, and how many later. And of
    -- the ones at once, how many in the very frame of the cast.
    local prompt = type(learned.prompt) == "number" and learned.prompt or 0
    local tardy = type(learned.tardy) == "number" and learned.tardy or 0
    local instant = type(learned.instant) == "number" and learned.instant or 0
    if delay <= PROMPT then
        prompt = prompt + 1
        if sameFrame then
            instant = instant + 1
        end
    else
        tardy = tardy + 1
    end
    if prompt + tardy > PROMPT_CAP then
        prompt, tardy, instant = prompt / 2, tardy / 2, instant / 2
    end
    learned.prompt, learned.tardy, learned.instant = prompt, tardy, instant
end

--- Takes a landing back out of the counts above: the change it was read
--- from turned out not to be known for the cast (the game said two things
--- about it). That is only ever found out of a change in the moment of the
--- cast, so of a landing that showed at once. The longest wait seen is left
--- as it is: it fades by itself.
function Spells:Unlanded(name, delay)
    local learned = ns.db.learned[name]
    if not learned or type(learned.prompt) ~= "number" then
        return
    end
    learned.prompt = max(0, learned.prompt - 1)
    if delay == 0 and type(learned.instant) == "number" then
        learned.instant = max(0, learned.instant - 1)
    end
end

--------------------------------------------------------------------------------
-- Whether an effect is reported ending when its length says it should
--
-- A change on a unit just as one of your effects there was due to run out is
-- most likely that effect ending, and not a cast landing. That is taken to be
-- so from the start, because the other way round a cast that missed would show
-- as one that landed. It only holds for a spell whose length is right and on a
-- client that reports endings promptly, so it is kept an eye on: each time
-- such an effect comes due, either a change is reported then or it is not, and
-- a spell whose endings mostly go unreported is no longer judged this way.
--------------------------------------------------------------------------------

local ENDS_MISSED = 2 -- endings that have to go unreported before any doubt
local ENDS_CAP = 20 -- halve the counts past this so old results fade

--- Records whether an effect of this spell that came due was reported ending
--- just then.
function Spells:Ended(name, onTime)
    local learned = Learned(name)
    local due = (type(learned.due) == "number" and learned.due or 0) + (onTime and 1 or 0)
    local late = (type(learned.late) == "number" and learned.late or 0) + (onTime and 0 or 1)
    if due + late > ENDS_CAP then
        due, late = due / 2, late / 2
    end
    learned.due, learned.late = due, late
    ns.Log("%s: %s (%d of %d endings were reported on time)", name,
        onTime and "its ending was reported when it was due" or "nothing was reported when it was due to end",
        floor(due + 0.5), floor(due + late + 0.5))
end

--- True when a change at the moment this spell's effect was due to run out
--- can be put down to that. It can, unless its endings have gone unreported
--- at least twice and more than one time in three.
function Spells:EndsOnTime(name)
    local learned = ns.db.learned[name]
    local late = learned and learned.late
    if type(late) ~= "number" or late < ENDS_MISSED then
        return true
    end
    local due = type(learned.due) == "number" and learned.due or 0
    return due >= 2 * late
end

--- The cast record for a spell judged as one kind, for display: casts, hits
--- (both may be fractional).
function Spells:Record(name, kind)
    local learned = ns.db.learned[name]
    if not learned then
        return 0, 0
    end
    return learned[CASTS_FIELD[kind] or "casts"] or 0, learned[HITS_FIELD[kind] or "hits"] or 0
end
