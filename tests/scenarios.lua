-- Plays the addon through situations it will meet in the game, against the
-- pretend client in wow_mock.lua. Run with: python3 tests/run_tests.py

local Mock = dofile(REPO_ROOT .. "/tests/wow_mock.lua")

local tests = {}

local function test(name, fn)
    tests[#tests + 1] = { name = name, fn = fn }
end

local function eq(actual, expected, what)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", what or "value", tostring(expected), tostring(actual)), 2)
    end
end

local function check(condition, what)
    if not condition then
        error(what or "check failed", 2)
    end
end

--- The runner plays every scenario twice: once with a client whose change
--- reports say whether effects were added, renewed or removed (the mock's
--- "lists" payload, which is what build 71139 was seen to send), and once
--- with one whose reports say nothing ("sealed"). True in the first. A
--- scenario that is about one of the two names it in its options instead.
local function KindsTold()
    return (DEFAULT_AURA_PAYLOAD or "lists") == "lists"
end

-- What Compat makes of the details that come with a report, for each of the
-- two, when an effect was added.
local SHAPE_LISTS = "hidden, table: full secret, added secret, updated nil, removed nil"
local SHAPE_SEALED = "hidden, sealed table: full secret, added secret, updated secret, removed secret"

--------------------------------------------------------------------------------
-- A small spellbook
--------------------------------------------------------------------------------

-- A cast that leaves nothing on the enemy, and of which the game says no
-- word: a miss on a client that does not say what attacks did. (With
-- { miss = true } alone the pretend client says "MISS", as the game does, and
-- the cast is known for a miss: see "miss words:" further down.)
local SILENT_MISS = { miss = true, word = false }

local REND, HEROIC, SHOUT, BLOODTHIRST, STOMP, MARK, MORTAL, FROSTBOLT, CORRUPTION, WITHER, CLAP =
    100, 101, 102, 104, 105, 106, 107, 108, 109, 110, 6343
local BLOCK, HAWK, MONKEY, COMMAND, FORT, MEND, WARD, RAMPAGE, PROWL = 111, 112, 113, 114, 115, 116, 117, 118, 119
-- Skills whose effect stacks, and ones that more than one player in a group has.
local SUNDER, RAGING, RENEW, FRENZY, DEMO, ROAR = 130, 131, 132, 133, 1160, 12323

local function World(options)
    local w = Mock.new(options)

    -- Most scenarios are about what an icon says, so they run with the icons
    -- appearing whenever there is something to judge: the "always" setting. The
    -- setting itself, and its default, have scenarios of their own, which load
    -- with w:install() or name the setting themselves.
    local load = w.load
    function w:load(saved)
        saved = saved or {}
        if saved.appear == nil then
            saved.appear = "always"
        end
        return load(self, saved)
    end
    --- Loads the addon as a new install does: nothing saved, every default.
    function w:install()
        return load(self, nil)
    end

    w:addSpell(REND, {
        name = "Rend", harmful = true,
        description = "Wounds the target, causing 147 damage over 21 sec.",
        effect = { duration = 21 },
    })
    w:addSpell(HEROIC, {
        name = "Heroic Strike", harmful = true,
        description = "A strong attack that increases melee damage by 44.",
    })
    w:addSpell(SHOUT, {
        name = "Battle Shout", helpful = true,
        description = "Increases the attack power of party members by 185 for 2 min.",
    })
    w:addSpell(BLOODTHIRST, {
        name = "Bloodthirst", harmful = true,
        description = "Instantly attack the target. Your next 5 melee attacks restore health. Lasts 8 sec.",
    })
    w:addSpell(STOMP, {
        name = "Ground Stomp", harmful = false, helpful = false,
        description = "Stomps the ground, dazing every enemy around you.",
        effect = { area = true, duration = 6 },
    })
    w:addSpell(MARK, {
        name = "Hunter's Mark", harmful = true, range = 100,
        description = "Places the Hunter's Mark on the target for 2 min.",
        effect = { duration = 120 },
    })
    w:addSpell(MORTAL, {
        name = "Mortal Strike", harmful = true,
        description = "A vicious strike that wounds the target, reducing healing by 50% for 10 sec.",
        effect = { name = "Mortal Wounds", duration = 10 },
    })
    w:addSpell(FROSTBOLT, {
        name = "Frostbolt", harmful = true, range = 30,
        description = "Launches a bolt of frost, causing 500 damage and slowing movement by 50% for 8 sec.",
        effect = { duration = 8 },
    })
    w:addSpell(CORRUPTION, {
        name = "Corruption", harmful = true, override = WITHER,
        description = "Corrupts the target, causing 800 damage over 18 sec.",
    })
    w:addSpell(WITHER, {
        name = "Wither", harmful = true,
        description = "Withers the target, causing 900 damage over 18 sec.",
        effect = { duration = 18 },
    })
    w:addSpell(CLAP, {
        name = "Thunder Clap", harmful = false, helpful = false,
        description = "Blasts nearby enemies, slowing their attacks by 10% for 30 sec.",
        effect = { area = true, duration = 30, stat = "speed" },
    })

    -- Spells that leave a buff on you.
    w:addSpell(BLOCK, {
        name = "Shield Block", selfOnly = true,
        description = "Increases your chance to block by 75% for 10 sec.",
        effect = { buff = true, duration = 10 },
    })
    w:addSpell(HAWK, {
        name = "Aspect of the Hawk", selfOnly = true,
        description = "Take on the aspect of a hawk, increasing ranged attack power by 120. Only one Aspect at a time.",
        effect = { buff = true, duration = 0, replaces = "Aspect of the Monkey" },
    })
    w:addSpell(MONKEY, {
        name = "Aspect of the Monkey", selfOnly = true,
        description = "Take on the aspect of a monkey, increasing your chance to dodge by 8%. Only one Aspect at a time.",
        effect = { buff = true, duration = 0, replaces = "Aspect of the Hawk" },
    })
    w:addSpell(COMMAND, {
        -- No target, and the client does not call it helpful or a self buff.
        name = "Commanding Shout", harmful = false, helpful = false,
        description = "Increases the maximum health of all party members within 20 yards by 1080. Lasts 2 min.",
        effect = { buff = true, duration = 120 },
    })
    w:addSpell(FORT, {
        name = "Fortitude", helpful = true,
        description = "Increases the target's Stamina by 54 for 30 min.",
        effect = { buff = true, duration = 1800 },
    })
    w:addSpell(MEND, {
        name = "Mending Touch", helpful = true,
        description = "Heals a friendly target for 300. The target cannot be mended again for 20 sec.",
    })
    w:addSpell(WARD, {
        name = "Stone Ward", selfOnly = true,
        description = "Absorbs 500 damage. Lasts 30 sec.",
        effect = { buff = true, name = "Stoneskin", duration = 30 },
    })
    w:addSpell(PROWL, {
        name = "Prowl", selfOnly = true,
        description = "Allows you to stalk around unseen. Cast it again to stop.",
        effect = { buff = true, duration = 0, toggle = true },
    })
    w:addSpell(RAMPAGE, {
        -- An attack whose status effect lands on you, not on what it hits.
        name = "Rampage", harmful = true,
        description = "Strikes the target and enrages you, increasing your attack power by 100 for 12 sec.",
        effect = { buff = true, duration = 12 },
    })

    -- An effect that stacks, and that an enemy carries only once however many
    -- warriors put it there.
    w:addSpell(SUNDER, {
        name = "Sunder Armor", harmful = true,
        description = "Sunders the target's armor, reducing it by 180 per Sunder Armor and causes a high amount "
            .. "of threat. Can be applied up to 5 times. Lasts 30 sec.",
        effect = { duration = 30, shared = true, stacks = 5, stat = "armor" },
    })
    w:addSpell(DEMO, {
        -- One of the well known area debuffs, by its id.
        name = "Demoralizing Shout", harmful = false, helpful = false,
        description = "Reduces the melee attack power of all enemies within 10 yards by 86 for 45 sec.",
        effect = { area = true, duration = 45, shared = true, stat = "power" },
    })
    w:addSpell(ROAR, {
        -- An area debuff that stacks. It borrows the id of a well known one.
        name = "Searing Roar", harmful = false, helpful = false,
        description = "Scorches every enemy around you, increasing the damage they take by 2% for 20 sec. "
            .. "Stacks up to 2 times.",
        effect = { area = true, duration = 20, shared = true, stacks = 2 },
    })
    w:addSpell(RAGING, {
        -- A shout that every warrior in the party has, and that lands on all of them.
        name = "Raging Shout", helpful = true,
        description = "The warrior shouts, increasing the attack power of all party members within 20 yards "
            .. "by 35. Lasts 3 min.",
        effect = { buff = true, duration = 180, shared = true, party = true },
    })
    w:addSpell(RENEW, {
        -- Healing over time: every caster's is their own.
        name = "Renew", helpful = true,
        description = "Heals the target for 300 over 15 sec.",
        effect = { buff = true, duration = 15 },
    })
    w:addSpell(FRENZY, {
        name = "Battle Frenzy", selfOnly = true,
        description = "Increases your attack speed by 10% for 15 sec. Stacks up to 3 times.",
        effect = { buff = true, duration = 15, stacks = 3 },
    })
    return w
end

-- What the addon saves once it has seen this client report, in combat, that a
-- unit's effects changed: from then on it waits for such a report after a cast
-- instead of assuming the cast landed.
local BUILD = "1.60.1.70888"

local function Proven()
    return { proof = { player = BUILD, target = BUILD, softenemy = BUILD, plate = BUILD } }
end

--- How long the addon would wait for a cast of this spell to show on its target.
local function Wait(ns, spellID)
    return ns.Spells:Wait(ns.Spells:Get(spellID, ns.Now()))
end

--- A world with Rend, Heroic Strike and Battle Shout on the first three buttons
--- and one boar targeted, nameplate showing.
---
--- For this helper and the next ones, `options.saved` is what the addon finds
--- saved from an earlier session.
local function Simple(options)
    local w = World(options)
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, HEROIC)
    w:addButton("ActionButton3", 3, SHOUT)
    local ns = w:load(options and options.saved)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    return w, ns, boar
end

--- A world with the given spells on the first buttons and nobody around.
local function Bar(options, ...)
    local w = World(options)
    for i = 1, select("#", ...) do
        w:addButton("ActionButton" .. i, i, (select(i, ...)))
    end
    local ns = w:load(options and options.saved)
    return w, ns
end

--- Targets a new boar and opens the fight on it with Rend.
local function Fight(w)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    w:advance(0.5)
    return boar
end

--- A world with Thunder Clap and Rend on the first two buttons and three
--- kobolds, nameplates showing, the first one targeted.
local function Pack(options)
    local w = World(options)
    w:addButton("ActionButton1", 1, CLAP)
    w:addButton("ActionButton2", 2, REND)
    local ns = w:load(options and options.saved)
    local mobs = {}
    for i = 1, 3 do
        mobs[i] = w:addMob("Kobold " .. i)
        w:showPlate(mobs[i])
    end
    w:target(mobs[1])
    w:advance(0.5)
    return w, ns, mobs
end

-- Globals the addon may create, and game functions it may look for and not find.
local ALLOWED_WRITES = { StatusEfficiencyDB = true, SLASH_STATUSEFFICIENCY1 = true, SLASH_STATUSEFFICIENCY2 = true }
local OPTIONAL_READS = {
    GetSpellInfo = true, GetSpellDescription = true, IsHarmfulSpell = true, IsHelpfulSpell = true,
    IsPassiveSpell = true, FindSpellOverrideByID = true, StatusEfficiencyDB = true,
    SpellIsSelfBuff = true,
    -- Whole parts of the API that some of the pretend clients leave out.
    issecretvalue = true, issecrettable = true, canaccesstable = true, C_Secrets = true, C_UnitAuras = true,
    Settings = true,
    InterfaceOptions_AddCategory = true, GetSpellTexture = true, SOUNDKIT = true, PlaySound = true,
    IsUsableAction = true, IsActionInRange = true, C_Texture = true, UnitIsVisible = true,
    UnitCreatureID = true, UnitCreatureType = true, C_CreatureInfo = true, C_CVar = true, GetCVar = true,
    SetCVar = true,
    -- Fonts, which the settings panel looks for before it borrows one.
    GameFontNormal = true, GameFontNormalLarge = true, GameFontNormalSmall = true, GameFontHighlight = true,
    GameFontHighlightSmall = true, GameFontHighlightHuge = true, GameFontHighlightLarge = true,
    GameFontDisable = true, GameFontDisableSmall = true,
    -- The picture on an action slot, which stands in for a spell's own picture.
    GetActionTexture = true,
}

--- Fails the scenario if the addon wrote a global of its own, or read one that
--- does not exist. Reading a missing global is fine for optional game functions
--- and for buttons of bar addons that are not installed; anything else is a typo.
local function Tidy(w)
    for name in pairs(w.globalWrites) do
        check(ALLOWED_WRITES[name], "unexpected global written: " .. name)
    end
    for name in pairs(w.globalMisses) do
        local button = name:find("^ActionButton%d+$") or name:find("^MultiBar%w+Button%d+$")
            or name:find("^BT4Button%d+$") or name:find("^DominosActionButton%d+$")
            or name:find("^ElvUI_Bar%d+Button%d+$")
        check(OPTIONAL_READS[name] or button, "unexpected global read: " .. name)
    end
end

--- Fails the scenario if the addon threw anywhere, loudly or quietly, let a
--- secret value out, or touched a global it should not.
local function Clean(w)
    eq(#w.leaks, 0, "secret values that got past Compat.lua (" .. tostring(w.leaks[1]) .. ")")
    eq(#w.errors, 0, "errors reaching the client (" .. tostring(w.errors[1]) .. ")")
    eq(w.ns.lastError, nil, "errors the addon caught")
    check(not w:drain():find("hit a problem", 1, true), "the addon reported a problem in chat")
    Tidy(w)
end

--------------------------------------------------------------------------------
-- Out of combat
--------------------------------------------------------------------------------

test("debuff icons appear only on status spells, and only with an enemy targeted", function()
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, HEROIC)
    w:addButton("ActionButton3", 3, SHOUT)
    w:load()
    eq(w:icon("ActionButton1"), nil, "Rend with no target")
    eq(w:icon("ActionButton2"), nil, "Heroic Strike with no target")
    eq(w:icon("ActionButton3"), "check", "Battle Shout is a buff you do not have, target or no target")

    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "Rend on a clean enemy")
    eq(w:icon("ActionButton2"), nil, "Heroic Strike applies nothing")
    eq(w:icon("ActionButton3"), "check", "Battle Shout does not depend on the enemy")

    local friend = w:addMob("Guard", { hostile = false })
    w:target(friend)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "Rend with a friendly target")

    w:target(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "Rend after clearing the target")
    Clean(w)
end)

test("a debuff read off an enemy out of combat is exact", function()
    local w = World()
    w:addButton("ActionButton1", 1, MARK)
    local ns = w:load()
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "before the mark")

    w:cast(MARK, { quiet = true })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "after the mark")
    eq(ns.db.learned["Hunter's Mark"].exact, true, "learned that the debuff carries the spell's name")
    eq(ns.db.learned["Hunter's Mark"].duration, 120, "learned duration")

    w:removeAura(boar, "Hunter's Mark")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "after the mark is removed")
    Clean(w)
end)

test("a dead target shows nothing", function()
    local w, _, boar = Simple()
    eq(w:icon("ActionButton1"), "check")
    w:kill(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil)
    Clean(w)
end)

--------------------------------------------------------------------------------
-- In combat, when the client still shows aura instance ids
--------------------------------------------------------------------------------

test("ids: a cast turns the icon red until the debuff really ends", function()
    local w = Simple({ combatAuras = "ids" })
    w:cast(REND)
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "cross", "right after the cast")
    w:advance(20)
    eq(w:icon("ActionButton1"), "cross", "20 seconds in")
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "after it expired")
    Clean(w)
end)

test("ids: a debuff that drops off early is noticed", function()
    local w, _, boar = Simple({ combatAuras = "ids" })
    w:cast(REND)
    w:advance(5)
    eq(w:icon("ActionButton1"), "cross")
    w:removeAura(boar, "Rend")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "after it was removed")
    Clean(w)
end)

test("ids: a debuff that outlives its tooltip stays red", function()
    local w, _, boar = Simple({ combatAuras = "ids" })
    w.spells[REND].effect.duration = 40 -- talents made it longer than the tooltip says
    w:cast(REND)
    w:advance(30)
    eq(w:icon("ActionButton1"), "cross", "past the tooltip duration")
    w:advance(11)
    eq(w:icon("ActionButton1"), "check", "after it really expired")
    check(boar ~= nil)
    Clean(w)
end)

test("ids: a miss never turns the icon red", function()
    local w, ns, boar = Simple({ combatAuras = "ids" })
    w:cast(REND)
    w:advance(3)
    w:removeAura(boar, "Rend")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "clean again")

    w:cast(REND, { miss = true })
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "check", "nothing changed on the boar, so nothing is assumed")
    w:advance(3.3)
    eq(w:icon("ActionButton1"), "check", "and nothing showed up")
    eq(ns.db.learned.Rend.casts, 1, "a miss the game names is not counted against the spell")
    eq(ns.db.learned.Rend.hits, 1, "hits counted")
    -- One the game says nothing of is: the count showed that it left nothing.
    w:cast(REND, SILENT_MISS)
    w:advance(3.4)
    eq(w:icon("ActionButton1"), "check")
    eq(ns.db.learned.Rend.casts, 2, "casts counted")
    eq(ns.db.learned.Rend.hits, 1)
    Clean(w)
end)

test("ids, no reports: a miss never turns the icon red", function()
    -- A client that never says when a unit's effects change, but lets your
    -- effects be counted: nothing is assumed, and the count says what landed.
    local w, ns, boar = Simple({ combatAuras = "ids", auraEvents = false })
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the count went up")
    w:advance(2.7)
    w:removeAura(boar, "Rend")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "clean again")

    w:cast(REND, { miss = true })
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "check", "nothing is assumed")
    w:advance(2.3)
    eq(w:icon("ActionButton1"), "check", "and nothing showed up")
    eq(ns.db.learned.Rend.casts, 1, "a miss the game names is not counted against the spell")
    eq(ns.db.learned.Rend.hits, 1, "hits counted")
    -- One the game says nothing of is: the count showed that it left nothing.
    w:cast(REND, SILENT_MISS)
    w:advance(3.4)
    eq(w:icon("ActionButton1"), "check")
    eq(ns.db.learned.Rend.casts, 2, "casts counted")
    eq(ns.db.learned.Rend.hits, 1)
    Clean(w)
end)

test("ids: a first cast that nothing is seen of leaves the icon green, and is not held against the spell", function()
    -- Until a debuff of yours has been seen this fight, "nothing there" is not
    -- proof of a miss: the client could simply be hiding it. And until the
    -- enemy has been heard from, its silence is no proof either. So nothing
    -- is shown, and nothing is learned.
    local w, ns = Simple({ combatAuras = "ids" })
    w:cast(REND, { miss = true })
    w:advance(3)
    eq(w:icon("ActionButton1"), "check", "nothing is assumed")
    eq(ns.db.learned.Rend, nil, "and not counted as evidence")
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "one that lands shows")
    Clean(w)
end)

test("an empty answer in combat is never mistaken for a clean enemy", function()
    -- A client that answers the count with an empty list instead of refusing,
    -- with and without reports of a unit's effects changing. Without them the
    -- addon waits three casts for a report before it goes back to assuming.
    for _, events in ipairs({ true, false }) do
        local w, ns = Simple({ combatAuras = "empty", auraEvents = events })
        for i = 1, 6 do
            w:cast(REND)
            w:advance(1)
            if events or i > 3 then
                eq(w:icon("ActionButton1"), "cross", "after cast " .. i)
            else
                eq(w:icon("ActionButton1"), "check", "nothing heard and nothing assumed, cast " .. i)
            end
            w:advance(21)
        end
        local learned = ns.db.learned.Rend
        if events then
            eq(learned.hits, learned.casts, "every cast was seen to land")
        else
            eq(learned, nil, "nothing was learned or unlearned")
        end
        eq(w:icon("ActionButton1"), "check", "timers still run")
        Clean(w)
    end
end)

test("ids: recasting on top refreshes without counting as a miss", function()
    local w, ns = Simple({ combatAuras = "ids" })
    w:cast(REND)
    w:advance(10)
    w:cast(REND)
    w:advance(15)
    eq(w:icon("ActionButton1"), "cross", "25s in, refreshed at 10s")
    w:advance(7)
    eq(w:icon("ActionButton1"), "check", "after the refreshed one expired")
    eq(ns.db.learned.Rend.casts, 1, "only the first cast counts as evidence")
    eq(ns.db.learned.Rend.hits, 1)
    Clean(w)
end)

test("ids: a refresh that replaces the aura instance is followed", function()
    local w = Simple({ combatAuras = "ids", refreshReplaces = true })
    w:cast(REND)
    w:advance(10)
    w:cast(REND)
    w:advance(15)
    eq(w:icon("ActionButton1"), "cross", "25s in, refreshed at 10s")
    w:advance(7)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("ids: a debuff with a different name than its spell is tracked", function()
    local w = World({ combatAuras = "ids" })
    w:addButton("ActionButton1", 1, MORTAL)
    w:load()
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    w:cast(MORTAL)
    w:advance(5)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(6)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("ids: a slow projectile is still credited", function()
    local w = World({ combatAuras = "ids" })
    w:addButton("ActionButton1", 1, FROSTBOLT)
    local ns = w:load()
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    w:cast(FROSTBOLT, { travel = 1.5 })
    w:advance(0.2)
    eq(w:icon("ActionButton1"), "check", "in flight: nothing is on the boar yet, and nothing is assumed")
    w:advance(3)
    eq(w:icon("ActionButton1"), "cross", "landed")
    eq(ns.db.learned.Frostbolt.hits, 1)
    w:advance(7)
    eq(w:icon("ActionButton1"), "check", "expired")
    Clean(w)
end)

test("ids: switching targets keeps each enemy's own state", function()
    local w, _, boar = Simple({ combatAuras = "ids" })
    local wolf = w:addMob("Wolf")
    w:showPlate(wolf)
    w:cast(REND)
    w:target(wolf) -- before the cast is even confirmed
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "the wolf is clean")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the boar still bleeds")
    w:advance(3)
    eq(w:icon("ActionButton1"), "cross", "and stays that way once the cast is judged")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- In combat, when only the number of debuffs can be read
--------------------------------------------------------------------------------

test("count: hit, early drop and miss are all told apart", function()
    local w, ns, boar = Simple({ combatAuras = "count" })
    w:cast(REND)
    w:advance(3)
    eq(w:icon("ActionButton1"), "cross", "after a hit")
    w:removeAura(boar, "Rend")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "after it dropped")

    w:cast(REND, { miss = true })
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "check", "a miss changes nothing on the boar")
    w:advance(3.3)
    eq(w:icon("ActionButton1"), "check", "after a miss")
    eq(ns.db.learned.Rend.casts, 1, "a miss the game names is not counted against the spell")
    eq(ns.db.learned.Rend.hits, 1)
    w:cast(REND, SILENT_MISS)
    w:advance(3.4)
    eq(w:icon("ActionButton1"), "check", "after one the game says nothing of")
    eq(ns.db.learned.Rend.casts, 2, "which the count showed to have left nothing")
    eq(ns.db.learned.Rend.hits, 1)
    Clean(w)
end)

test("count: the timer still ends a debuff nobody saw drop", function()
    local w = Simple({ combatAuras = "count" })
    w:cast(REND)
    w:advance(20.5)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- In combat, when nothing about auras can be read
--------------------------------------------------------------------------------

test("blind: the spell's own duration is used", function()
    local w = Simple({ combatAuras = "none" })
    w:cast(REND)
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "cross", "right after the cast")
    w:advance(20)
    eq(w:icon("ActionButton1"), "cross", "20 seconds in")
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "after the timer ran out")
    Clean(w)
end)

test("blind: no aura API at all still works on timers", function()
    local w = Simple({ noAuraAPI = true })
    eq(w:icon("ActionButton1"), "check")
    w:cast(REND)
    w:advance(10)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(12)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("blind: refused calls are not retried every pass", function()
    local w = Simple({ combatAuras = "none" })
    w:cast(REND)
    w:advance(1)
    local before = w.ns.probe.hidden.sample
    eq(before, "none", "what the addon noted about counting in combat")
    Clean(w)
end)

test("a debuff the client still shows by name in combat is read exactly", function()
    local w, ns, boar = Simple({ combatAuras = "none", byName = { Rend = true } })
    w:cast(REND)
    w:advance(3)
    eq(w:icon("ActionButton1"), "cross")
    eq(ns.db.learned.Rend.exact, true)
    w:removeAura(boar, "Rend")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "seen dropping off by name")

    w:cast(REND, { miss = true })
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "check", "a miss leaves it green")
    w:advance(2.4)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("a debuff shown by name in combat, no reports: a cast is judged by name", function()
    local w = Simple({ combatAuras = "none", byName = { Rend = true }, auraEvents = false })
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "read by name")
    w:advance(21.7)
    eq(w:icon("ActionButton1"), "check", "the first one ran out")
    w:cast(REND, { miss = true })
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "check", "nothing is assumed")
    w:advance(2.4)
    eq(w:icon("ActionButton1"), "check", "and no Rend turned up")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- In combat on the client as it is documented: nothing about a unit's effects
-- can be read, but the client still says when they change
--------------------------------------------------------------------------------

test("reports: a cast turns the icon red when the enemy's effects change, for as long as the spell lasts", function()
    local w, ns = Simple({ saved = Proven() })
    w:cast(REND)
    w:advance(0.15)
    eq(w:icon("ActionButton1"), "cross", "as soon as the boar's effects changed")
    w:advance(20.5)
    eq(w:icon("ActionButton1"), "cross", "20 seconds in")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "after its time ran out")
    eq(ns.db.learned.Rend.hits, 1, "and the cast counts as one that landed")
    Clean(w)
end)

test("reports: a miss, a dodge or a resist leaves the icon green", function()
    local w, ns = Simple({ saved = Proven() })
    w:cast(REND, { miss = true })
    w:advance(0.15)
    eq(w:icon("ActionButton1"), "check", "nothing changed on the boar")
    w:advance(4)
    eq(w:icon("ActionButton1"), "check", "and it stays that way")
    eq(ns.db.learned.Rend, nil, "with nothing reported yet this session, silence is not held against the spell")

    w:cast(REND)
    w:advance(0.15)
    eq(w:icon("ActionButton1"), "cross", "the next one lands")
    w:advance(22)
    eq(w:icon("ActionButton1"), "check", "and runs out")

    w:cast(REND, { miss = true })
    w:advance(4)
    eq(w:icon("ActionButton1"), "check", "a later miss")
    eq(ns.db.learned.Rend.casts, 1, "the game said that it missed: that is not held against the spell")
    w:cast(REND, SILENT_MISS)
    w:advance(4)
    eq(w:icon("ActionButton1"), "check", "and one the game says nothing of")
    eq(ns.db.learned.Rend.casts, 2, "now that reports have been seen, a silent cast counts as one that left nothing")
    eq(ns.db.learned.Rend.hits, 1)
    Clean(w)
end)

test("reports: nothing is assumed, from the very first cast", function()
    -- Nothing is known about this client yet. A cast still counts for nothing
    -- until the enemy reports a change.
    local w, ns = Simple()
    local wolf = w:addMob("Wolf")
    w:showPlate(wolf)
    w:advance(0.3)
    w:drain()
    eq(ns.Trusted("target"), true, "reports are what a cast is judged by from the start")

    w:cast(REND, { miss = true })
    w:advance(0.15)
    eq(w:icon("ActionButton1"), "check", "the very first cast missed, and the icon stays green")

    w:cast(HEROIC) -- nothing changes on the boar
    w:advance(0.5)
    w:removeAura(w.player, "nothing") -- and nothing on you
    w:advance(3)
    eq(w:icon("ActionButton1"), "check", "still green")
    eq(ns.db.learned.Rend, nil, "silence from an enemy that has never been heard from is not held against the spell")
    eq(ns.db.proof and ns.db.proof.target, nil, "and nothing has been proven yet")

    w:cast(REND)
    w:advance(0.15)
    eq(w:icon("ActionButton1"), "cross", "one that lands shows at once")
    eq(ns.signals.target.heard > 0, true, "the boar's effects were reported changing in combat")
    eq(ns.signals.plate.heard > 0, true, "through its nameplate too")
    eq(ns.db.proof.target, BUILD, "which is remembered for the next session")
    w:advance(22)

    w:cast(REND, SILENT_MISS)
    w:advance(4)
    eq(w:icon("ActionButton1"), "check", "a later miss")
    eq(ns.db.learned.Rend.casts, 2, "and now that the boar has been heard from, its silence counts against the cast")
    eq(ns.db.learned.Rend.hits, 1)
    eq(w:drain(), "", "none of which needed a word in chat")
    Clean(w)
end)

test("reports: what is heard about you says nothing about what is reported for a target", function()
    local w, ns = Simple()
    w:cast(REND, SILENT_MISS)
    w:advance(0.15)
    w:applyBuff("Blessing", 60, false) -- someone buffs you in the fight
    w:advance(3)
    eq(ns.signals.player.heard > 0, true, "you have been heard from")
    eq(ns.signals.target.heard, 0, "the boar has not")
    eq(w:icon("ActionButton1"), "check", "nothing was reported for the boar, so nothing is shown")
    eq(ns.db.learned.Rend, nil, "and its silence is not held against the spell yet")
    Clean(w)
end)

test("reports, area: the very first cast is judged by who reported", function()
    local w, ns, mobs = Pack()
    for i = 1, 3 do
        mobs[i].engaged = true
    end
    w:enterCombat()
    w:advance(0.5)
    w:cast(CLAP, { hits = { mobs[1], mobs[2] } })
    w:advance(0.05)
    eq(w:icon("ActionButton1"), "partial", "two of them reported a change, and nobody is assumed hit")
    w:advance(2.5)
    eq(w:icon("ActionButton1"), "partial", "the third one's silence is believed")
    eq(ns.signals.plate.heard > 0, true)
    Clean(w)
end)

test("reports: switching target on a client whose nameplates do not report", function()
    -- Once the boar is no longer the target nothing reports on it any more,
    -- nameplate or not, so its silence is not taken for a miss.
    local w, ns, boar = Simple({ auraTokens = { player = true, target = true }, saved = { proof = { target = BUILD } } })
    local wolf = w:addMob("Wolf")
    w:showPlate(wolf)
    w:advance(0.3)
    w:cast(REND, { travel = 0.5 })
    w:target(wolf)
    w:advance(1)
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "taken to have landed")
    eq(ns.signals.plate.heard, 0, "nameplates have never been heard from")
    Clean(w)
end)

test("reports: a client that stops reporting is found out, and casts are assumed to land again", function()
    -- An earlier session heard this build report, so it is given six casts
    -- before the addon stops waiting. Each of them stays green meanwhile.
    local w, ns = Simple({ auraEvents = "calm", saved = Proven() })
    for i = 1, 6 do
        w:cast(REND)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "check", "cast " .. i .. " landed, but no report came")
        eq(ns.Trusted("target"), true, "still waited for before cast " .. (i + 1))
        w:advance(3)
    end
    eq(ns.db.proof.target, nil, "six casts in a row with no report at all: the proof is dropped")
    eq(ns.db.doubt.target, BUILD, "and this build is on record as not reporting")
    eq(ns.Trusted("target"), false)
    local said = w:drain()
    check(said:find("The game has not reported any change to the effects on your target after several of your casts "
        .. "in a row. Until it does, the addon assumes that such a cast has landed.", 1, true),
        "it says so in chat: " .. said)
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "and casts are assumed to land again")
    check(ns.db.report.notes[1]:find("taken to land there until a change is reported", 1, true),
        "the report says so: " .. ns.db.report.notes[1])
    w:advance(25)
    for _ = 1, 4 do
        w:cast(REND, { miss = true })
        w:advance(25)
    end
    eq(w:drain(), "", "it is said once")
    Clean(w)
end)

test("reports: a client nothing is known about is given three casts to report", function()
    local w, ns = Simple({ auraEvents = false })
    for i = 1, 3 do
        w:cast(REND)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "check", "cast " .. i .. ": nothing heard, nothing assumed")
        w:advance(3)
    end
    eq(ns.db.doubt.target, BUILD)
    w:cast(REND, SILENT_MISS)
    w:advance(3)
    eq(w:icon("ActionButton1"), "cross", "assumed, with nothing to say otherwise")
    w:advance(18.5)
    eq(w:icon("ActionButton1"), "check", "until the timer ends")
    eq(ns.db.learned.Rend, nil, "nothing is learned from any of it")
    Clean(w)

    -- The next session does not wait again: this build is known not to report.
    local saved = w.env.StatusEfficiencyDB
    local w2 = World({ auraEvents = false })
    w2:addButton("ActionButton1", 1, REND)
    local ns2 = w2:load(saved)
    local boar = w2:addMob("Boar")
    w2:target(boar)
    w2:advance(0.3)
    eq(ns2.Trusted("target"), false)
    w2:drain()
    w2:cast(REND)
    w2:advance(4)
    eq(w2:icon("ActionButton1"), "cross", "assumed from the first cast")
    eq(w2:drain(), "", "and not said again")
    w2:slash("debug")
    local debug = w2:drain()
    check(debug:find("your target: 0 (silent after several casts, so a cast there is taken to land)", 1, true),
        "debug says which reports are not counted on: " .. debug)
    check(not debug:find("about you: 0 (", 1, true), "and only those: " .. debug)
    Clean(w2)
end)

test("reports: a client that was written off is relied on again the moment it reports", function()
    local saved = { doubt = { player = BUILD, target = BUILD, softenemy = BUILD, plate = BUILD } }
    local w, ns = Simple({ saved = saved })
    eq(ns.Trusted("target"), false, "an earlier session heard nothing from this build")
    w:cast(REND)
    w:advance(0.15)
    eq(w:icon("ActionButton1"), "cross")
    eq(ns.Trusted("target"), true, "it reported the change")
    eq(ns.db.doubt.target, nil, "so the doubt is gone")
    eq(ns.db.proof.target, BUILD)
    w:advance(22)
    w:cast(REND, { miss = true })
    w:advance(0.15)
    eq(w:icon("ActionButton1"), "check", "and a miss is a miss again")
    Clean(w)
end)

test("reports: what an earlier build did says nothing about this one", function()
    -- Neither its proof nor its silence carries over: nothing is assumed, and
    -- the new build is given its own casts to report.
    for _, field in ipairs({ "proof", "doubt" }) do
        local old = { player = BUILD, target = BUILD, softenemy = BUILD, plate = BUILD }
        local w, ns = Simple({ clientBuild = "70999", saved = { [field] = old } })
        eq(ns.Trusted("target"), true, "judged by reports, after an old build's " .. field)
        w:cast(REND, { miss = true })
        w:advance(0.15)
        eq(w:icon("ActionButton1"), "check", "a miss is a miss")
        w:advance(4)
        w:cast(REND)
        w:advance(0.15)
        eq(w:icon("ActionButton1"), "cross", "and a hit is a hit")
        eq(ns.db.proof.target, "1.60.1.70999")
        Clean(w)
    end
end)

--------------------------------------------------------------------------------
-- A change on a unit just as one of your own effects there was due to run out
--------------------------------------------------------------------------------

--- What the addon saves once it has cast Rend a few times and heard its ending
--- reported on time each time, on top of what Proven() gives.
local function Timed(spell)
    local saved = Proven()
    saved.learned = { [spell or "Rend"] = { casts = 4, hits = 4, due = 4, late = 0 } }
    return saved
end

test("reports: a change that comes just as one of your own effects was due to run out is not taken for a hit", function()
    -- Nothing is saved about how Rend's endings are reported: this holds from
    -- the first fight on.
    local w, ns = Bar({ saved = Proven() }, REND, MORTAL)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    w:advance(20.5)
    w:cast(MORTAL, SILENT_MISS) -- still waiting to be judged when the Rend runs out
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "the Rend is over")
    eq(w:icon("ActionButton2"), "check", "and the change on the boar was that, not the Mortal Strike landing")
    w:advance(3)
    eq(w:icon("ActionButton2"), "check")
    eq(ns.db.learned["Mortal Strike"].casts, 1)
    eq(ns.db.learned["Mortal Strike"].hits, 0, "the miss is counted as one")
    eq(ns.db.report.reports.ended, 2, "put down to the ending, once for each name the boar goes by")
    local heard = 0
    if KindsTold() then
        heard = 1
        eq(ns.db.learned.Rend.due, 1, "the game said an effect went, so the ending was heard on time")
    else
        eq(ns.db.learned.Rend.due, nil, "with a cast waiting it proves nothing about endings, so it is not counted")
    end

    -- An ending with nothing else going on is counted, to keep an eye on
    -- whether this client reports them when they are due.
    w:cast(REND)
    w:advance(22)
    eq(ns.db.learned.Rend.due, heard + 1, "reported when it was due")
    eq(ns.db.learned.Rend.late, 0)
    Clean(w)
end)

test("reports: a spell whose endings mostly go unreported is no longer judged by them", function()
    -- What is saved about how often Rend was reported ending when it was due,
    -- and whether a change at that moment is still put down to it. Where it is
    -- not, the limit that is left shows: the report goes to the cast waiting.
    -- This is how it goes where a report does not say what kind of change it
    -- was. Where it does, none of this is needed: see "kinds:" further down.
    local cases = {
        { late = 1, relied = true }, -- one that went unreported is not held against it
        { late = 2, relied = false },
        { due = 2, late = 3, relied = false },
        { due = 3, late = 2, relied = false },
        { due = 4, late = 2, relied = true }, -- two in three were on time
    }
    for _, case in ipairs(cases) do
        local saved = Proven()
        saved.learned = { Rend = { casts = 5, hits = 5, due = case.due, late = case.late } }
        local w = Bar({ saved = saved, auraPayload = "sealed" }, REND, MORTAL)
        local boar = w:addMob("Boar")
        w:showPlate(boar)
        w:target(boar)
        w:advance(0.3)
        w:cast(REND)
        w:advance(20.5)
        w:cast(MORTAL, SILENT_MISS)
        w:advance(1)
        eq(w:icon("ActionButton2"), case.relied and "check" or "cross",
            (case.due or 0) .. " endings heard on time, " .. case.late .. " not")
        Clean(w)
    end
end)

test("reports: an ending reported a moment early is still known for what it is", function()
    local w, ns, boar = Simple({ saved = Timed() })
    w:addButton("ActionButton2", 2, MORTAL)
    w:advance(2.5)
    w:cast(REND)
    w:advance(20.5)
    w:cast(MORTAL, SILENT_MISS)
    w:advance(0.45)
    w:removeAura(boar, "Rend") -- a twentieth of a second before the books expect it
    w:advance(1)
    eq(w:icon("ActionButton2"), "check", "not the Mortal Strike landing")
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("reports: one ending answers for one change, even in the same frame", function()
    -- A Hunter's Mark in flight lands in the very frame the Rend runs out.
    local w, ns = Bar({ saved = Timed() }, REND, MARK)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    w:advance(20)
    w:cast(MARK, SILENT_MISS) -- on its way: the scenario lands it by hand
    w:advance(0.95)
    w:removeAura(boar, "Rend")
    w:applyAura(boar, "Hunter's Mark", 120)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross", "the second change in that frame is the Mark")
    eq(w:icon("ActionButton1"), "check", "and the first was the Rend ending")
    w:advance(4)
    eq(ns.db.learned["Hunter's Mark"].hits, 1)
    Clean(w)
end)

test("reports: a renewed effect running out is known for what it is, and proves nothing either way", function()
    local w, ns = Bar({ saved = Timed() }, REND, MORTAL)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    w:advance(10)
    w:cast(REND) -- renewed: 21 seconds from here
    w:advance(20.5)
    eq(w:icon("ActionButton1"), "cross", "still on, 31 seconds after the first cast")
    w:cast(MORTAL, SILENT_MISS) -- still waiting to be judged when the Rend runs out
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "the Rend is over")
    eq(w:icon("ActionButton2"), "check", "and the change on the boar was that, not the Mortal Strike landing")
    w:advance(3)

    -- Once more with nothing else going on.
    w:cast(REND)
    w:advance(10)
    w:cast(REND)
    w:advance(22)
    eq(w:icon("ActionButton1"), "check")
    eq(ns.db.learned.Rend.due, 4, "reported when it was due, and still not counted as proof of anything")

    -- The game may give a renewed effect extra time. Then its ending comes
    -- later than its length says, which is not held against the spell.
    w:cast(REND)
    w:advance(10)
    w:cast(REND, SILENT_MISS)
    w:applyAura(boar, "Rend", 26) -- renewed, and given five seconds on top
    w:advance(30)
    eq(w:icon("ActionButton1"), "check")
    eq(ns.db.learned.Rend.due, 4, "neither ending was counted as one heard on time")
    eq(ns.db.learned.Rend.late, 0, "nor as one that went unreported")
    Clean(w)
end)

test("reports: a recast right after the old effect ran out still lands", function()
    local w, ns = Simple({ saved = Timed() })
    w:cast(REND)
    w:advance(21.05)
    eq(w:icon("ActionButton1"), "check", "it has just run out")
    w:cast(REND) -- within the moment in which the ending is expected to be reported
    w:advance(0.15)
    eq(w:icon("ActionButton1"), "cross", "each ending answers for one change, and this one is the new Rend")
    w:advance(20)
    eq(w:icon("ActionButton1"), "cross", "20 seconds into the new one")
    eq(ns.db.learned.Rend.hits, 6)
    Clean(w)
end)

test("reports: renewing an effect a moment before it was due to end is not mistaken for its ending", function()
    -- The renewal is reported within the moment the ending was expected in:
    -- once with the cast announced before the change, and once after it in
    -- the same frame.
    for _, early in ipairs({ false, 0 }) do
        local w, ns = Simple({ saved = Proven() })
        w:cast(REND)
        w:advance(20.95)
        w:cast(REND, { early = early or nil })
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", "still there")
        w:advance(19)
        eq(w:icon("ActionButton1"), "cross", "for another 21 seconds from the renewal")
        w:advance(3)
        eq(w:icon("ActionButton1"), "check", "and then it ran out")
        eq(ns.db.learned.Rend.hits, 2, "both casts landed")
        eq(ns.db.learned.Rend.due, nil, "and neither end was counted as one heard on time")
        eq(ns.db.learned.Rend.late, nil, "or as one that went unreported")
        Clean(w)
    end
end)

test("reports: a renewal reported a frame before its cast, in the old effect's last moment, passes for its ending", function()
    -- The price of never taking an ending for a hit, where a report does not
    -- say what kind of change it was. Where the game reports a landing, it
    -- does so in the frame of the cast, so a change a frame earlier that fits
    -- the old effect running out is put down to that.
    local w, ns = Simple({ saved = Proven(), auraPayload = "sealed" })
    w:cast(REND)
    w:advance(20.95)
    w:cast(REND, { early = 0.05 })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "taken for the old Rend ending, though it was renewed")
    eq(ns.db.learned.Rend.due, nil, "with a cast on its way it proves nothing about endings, so it is not counted")
    w:advance(1)
    w:cast(REND)
    w:advance(0.15)
    eq(w:icon("ActionButton1"), "cross", "the next cast puts it right")
    Clean(w)
end)

test("reports: a recast that misses while the old effect's ending is on its way is not taken for a renewal", function()
    -- Sent a moment before the old Rend runs out, announced a moment after,
    -- and dodged. The ending is reported in between, a little early.
    local w, ns, boar = Simple({ saved = Proven() })
    w:cast(REND)
    w:advance(20.9)
    w.effects[#w.effects + 1] = { at = w.clock + 0.05, run = function()
        w:removeAura(boar, "Rend")
    end }
    w:cast(REND, { castTime = 0.1, miss = true })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "the old Rend ran out, and nothing took its place")
    w:advance(3)
    eq(w:icon("ActionButton1"), "check")
    eq(ns.db.learned.Rend.hits, 1, "the miss is counted as one")
    Clean(w)
end)

test("reports: a recast that misses just before the old effect runs out is not taken for a hit", function()
    local w, ns = Simple({ saved = Timed() })
    w:cast(REND)
    w:advance(20.5)
    w:cast(REND, SILENT_MISS)
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "the old Rend ran out, and the change the boar reported then was that")
    w:advance(3)
    eq(w:icon("ActionButton1"), "check")
    eq(ns.db.learned.Rend.casts, 6)
    eq(ns.db.learned.Rend.hits, 5, "the miss is counted as one")
    Clean(w)
end)

test("reports: a cast that lands in the very frame another effect of yours ends is still seen", function()
    -- The game may send one report for both changes. A change in the frame a
    -- cast is announced goes to the cast, whichever of the two comes first.
    for _, early in ipairs({ false, 0 }) do
        local w, ns = Bar({ saved = Timed() }, REND, MORTAL)
        local boar = w:addMob("Boar")
        w:showPlate(boar)
        w:target(boar)
        w:advance(0.3)
        w:cast(REND)
        w:advance(20.95)
        -- The Rend goes without a report of its own: it is part of the next one.
        for i = #boar.auras, 1, -1 do
            if boar.auras[i].name == "Rend" then
                table.remove(boar.auras, i)
            end
        end
        boar.owed = "removed"
        w:cast(MORTAL, { early = early or nil })
        w:advance(0.3)
        eq(w:icon("ActionButton2"), "cross", "the Mortal Strike landed, and shows")
        eq(w:icon("ActionButton1"), "check", "and the Rend is over")
        w:advance(4)
        eq(ns.db.learned["Mortal Strike"].hits, 1)
        if KindsTold() then
            eq(ns.db.learned.Rend.due, 5, "the report said an effect went as well, so the Rend's ending was heard")
        else
            eq(ns.db.learned.Rend.due, 4, "whether the Rend's ending was reported is left open: not counted as heard")
        end
        eq(ns.db.learned.Rend.late, 0, "and not as missed")
        Clean(w)
    end
end)

--------------------------------------------------------------------------------
-- A client whose reports say what kind of change they are
--
-- Build 71139 hides what is in a report, but not whether effects were added,
-- renewed or removed. A report that only took effects away cannot be a cast
-- landing, whatever the timing. Each scenario here names the way the client
-- reports, and several play both to show what telling the kinds apart changes.
--------------------------------------------------------------------------------

test("kinds: an effect going from the enemy while a cast waits is not the cast landing", function()
    -- Somebody else's curse runs out on the boar a moment after a Mortal
    -- Strike was dodged. Where the game says that an effect went, that cannot
    -- pass for the strike landing. Where it does not say, it still does.
    for payload, icon in pairs({ lists = "check", sealed = "cross" }) do
        local w, ns = Bar({ saved = Proven(), auraPayload = payload }, MORTAL, MARK)
        local boar = w:addMob("Boar")
        w:showPlate(boar)
        w:target(boar)
        w:advance(0.3)
        w:applyAura(boar, "Thorns", 600, false, nil, true) -- before the fight: not among the reports counted below
        w:advance(0.3)
        w:cast(MARK) -- the boar is heard from
        w:advance(1)
        w:applyAura(boar, "Curse of Agony", 5, false)
        w:advance(4.8)
        w:cast(MORTAL, SILENT_MISS)
        w:advance(0.5) -- the curse ran out 0.2 seconds after the cast
        eq(w:icon("ActionButton1"), icon, payload .. ": the Mortal Strike was dodged")
        w:advance(4)
        eq(w:icon("ActionButton1"), icon, payload)
        eq(ns.db.learned["Mortal Strike"].casts, 1)
        eq(ns.db.learned["Mortal Strike"].hits, payload == "lists" and 0 or 1, payload .. ": what is learned of the spell")
        w:removeAura(boar, "Hunter's Mark") -- taken off early, with no cast waiting
        w:advance(0.1)
        local counts = ns.db.report.reports
        eq(counts.ended, 0, payload .. ": none of your own effects was due")
        eq(counts.gone, payload == "lists" and 4 or 0, payload .. ": once for each name the boar goes by")
        eq(counts.spared, payload == "lists" and 1 or 0, payload .. ": one change that a cast was waiting on")
        eq(counts.kinds.went, payload == "lists" and 4 or 0)
        eq(counts.kinds.came, payload == "lists" and 4 or 0, payload .. ": the Mark and the curse arriving")
        eq(counts.kinds.unsaid, payload == "lists" and 0 or 8)
        w:slash("debug")
        local debug = w:drain()
        check(debug:find(payload == "lists" and "an effect arriving 4, one going 4, both 0, not said 0."
            or "an effect arriving 0, one going 0, both 0, not said 8.", 1, true), payload .. ": " .. debug)
        check(debug:find("and not taken for it landing: " .. (payload == "lists" and 1 or 0) .. ".", 1, true),
            payload .. ": " .. debug)
        Clean(w)
    end
end)

test("kinds: an effect going is never a hit, whatever is known about how the spell's endings are reported", function()
    -- The cases in which timing alone gives the report to the cast waiting
    -- (see "a spell whose endings mostly go unreported"). None of them matter
    -- where the game says that an effect went.
    for _, late in ipairs({ 1, 2, 5 }) do
        local saved = Proven()
        saved.learned = { Rend = { casts = 5, hits = 5, late = late } }
        local w, ns = Bar({ saved = saved, auraPayload = "lists" }, REND, MORTAL)
        local boar = w:addMob("Boar")
        w:showPlate(boar)
        w:target(boar)
        w:advance(0.3)
        w:cast(REND)
        w:advance(20.5)
        w:cast(MORTAL, { miss = true })
        w:advance(1)
        eq(w:icon("ActionButton2"), "check", late .. " endings went unreported before: the Mortal Strike was dodged")
        eq(w:icon("ActionButton1"), "check", "and the Rend is over")
        eq(ns.db.learned.Rend.due, 1, "its ending was heard when it was due, with the cast waiting or not")
        eq(ns.db.report.reports.ended, 2, "once for each name the boar goes by")
        eq(ns.db.report.reports.spared, 0, "put down to the Rend, which is another count")
        Clean(w)
    end
end)

test("kinds: one report of effects going answers for every effect of yours that was due", function()
    -- A Rend and the wound from a Mortal Strike run out in the same frame, and
    -- the game sends one report for the two. Timing alone lets one ending
    -- answer for one change, and counts the other as never reported.
    for payload, late in pairs({ lists = 0, sealed = 1 }) do
        local w, ns = Bar({ saved = Proven(), auraPayload = payload }, REND, MORTAL)
        local boar = w:addMob("Boar")
        w:showPlate(boar)
        w:target(boar)
        w:advance(0.3)
        w:cast(REND) -- 21 seconds
        w:advance(11)
        w:cast(MORTAL) -- 10 seconds
        w:advance(9.5)
        eq(w:icon("ActionButton1"), "cross", payload .. ": half a second before both run out")
        eq(w:icon("ActionButton2"), "cross", payload)
        w:advance(2)
        eq(w:icon("ActionButton1"), "check", payload .. ": both over")
        eq(w:icon("ActionButton2"), "check", payload)
        local rend, mortal = ns.db.learned.Rend, ns.db.learned["Mortal Strike"]
        eq((rend.due or 0) + (mortal.due or 0), 2 - late, payload .. ": endings heard on time")
        eq((rend.late or 0) + (mortal.late or 0), late, payload .. ": endings taken to have gone unreported")
        Clean(w)
    end
end)

test("kinds: a recast that misses in the very frame the old effect ends stays green", function()
    -- The old Rend goes in the frame the new one is dodged. Where the game
    -- says an effect went, that is plain both times: once with the cast
    -- announced first, once with the report. Where it only says that
    -- something changed, the change and the game's word for the miss are two
    -- answers to one cast. The old Rend was due to run out in that very
    -- moment, which is reason enough for the change: the best guess is that
    -- the word was the cast's answer.
    for _, payload in ipairs({ "lists", "sealed" }) do
        for _, first in ipairs({ "cast", "report" }) do
            local w, ns, boar = Simple({ saved = Timed(), auraPayload = payload })
            w:cast(REND)
            w:advance(20.95)
            if first == "report" then
                w:removeAura(boar, "Rend")
            end
            w:cast(REND, { miss = true })
            if first == "cast" then
                w:removeAura(boar, "Rend")
            end
            w:advance(0.3)
            eq(w:icon("ActionButton1"), "check", payload .. ", the " .. first .. " first: nothing took the old Rend's place")
            if payload == "sealed" then
                local guesses = ns.db.report.guesses
                eq(guesses and guesses.by.due, 1, "the " .. first .. " first: a guess, by the old Rend being due")
                eq(guesses and guesses.nothing, 1)
            else
                eq(ns.db.report.guesses, nil, "the " .. first .. " first: nothing to guess where the game says what went")
            end
            w:advance(4)
            eq(ns.db.learned.Rend.hits, 5, payload .. ", the " .. first .. " first: not counted as a landing")
            if payload == "lists" then
                eq(ns.db.learned.Rend.due, 5, "the " .. first .. " first: and the old Rend's ending was heard on time")
            end
            Clean(w)
        end
    end
end)

test("kinds: a renewal reported a frame before its cast, in the old effect's last moment, is known for one", function()
    -- Timing alone takes this for the old effect ending (see the scenario of
    -- nearly the same name). The game may report a renewal as the same effect
    -- renewed, or as one going and another arriving.
    for _, replaces in ipairs({ false, true }) do
        local how = replaces and "replaced" or "renewed"
        local w, ns = Simple({ saved = Proven(), auraPayload = "lists", refreshReplaces = replaces })
        w:cast(REND)
        w:advance(20.95)
        w:cast(REND, { early = 0.05 })
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", how .. ": the report said an effect arrived")
        w:advance(19)
        eq(w:icon("ActionButton1"), "cross", how .. ": for another 21 seconds from the renewal")
        w:advance(3)
        eq(w:icon("ActionButton1"), "check", how .. ": and then it ran out")
        eq(ns.db.learned.Rend.hits, 2, how .. ": both casts landed")
        eq(ns.db.learned.Rend.late or 0, 0, how .. ": and no ending went unreported")
        local kinds = ns.db.report.reports.kinds
        eq(kinds.both, replaces and 2 or 0, how .. ": once for each name the boar goes by")
        Clean(w)
    end
end)

test("kinds: an effect arriving on the enemy at the instant of a miss still passes for the cast landing", function()
    -- The limit that is left: the game says an effect arrived, never whose.
    local w, ns, boar = Simple({ saved = Proven(), auraPayload = "lists" })
    w:cast(REND, SILENT_MISS)
    w:advance(0.1)
    w:applyAura(boar, "Curse of Agony", 24, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "nothing says the effect that arrived was somebody else's")
    eq(ns.db.report.reports.spared, 0)
    Clean(w)
end)

test("kinds: a report that says nothing, or everything, is judged by its timing as before", function()
    -- A Rend is dodged, and a moment later the boar reports a change.
    local cases = {
        { what = "removed", icon = "check", said = "went" },
        { what = "updated", icon = "cross", said = "came" },
        { what = { "updated", "removed" }, icon = "cross", said = "both" },
        { what = { "added", "removed" }, icon = "cross", said = "both" },
        { what = { "added", "updated" }, icon = "cross", said = "came" },
        { what = {}, icon = "cross", said = "unsaid" }, -- no list at all
        { what = "full", icon = "cross", said = "unsaid" }, -- everything may have changed
        { what = { "added", "updated", "removed" }, icon = "cross", said = "unsaid" }, -- every list: says nothing
    }
    for i, case in ipairs(cases) do
        local w, ns, boar = Simple({ saved = Proven(), auraPayload = "lists" })
        w:cast(REND, SILENT_MISS)
        w:advance(0.1)
        w:auraChanged(boar, case.what)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), case.icon, "case " .. i .. ", taken as " .. case.said)
        local kinds = ns.db.report.reports.kinds
        for _, said in ipairs({ "came", "went", "both", "unsaid" }) do
            eq(kinds[said], said == case.said and 2 or 0, "case " .. i .. ": reports counted as " .. said)
        end
        Clean(w)
    end

    -- One that says nothing, at the moment an effect of yours was due to run
    -- out, is put down to that by its timing.
    local w, ns = Bar({ saved = Timed(), auraPayload = "lists" }, REND, MORTAL)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    w:advance(20.5)
    w:cast(MORTAL, SILENT_MISS)
    w:advance(0.45)
    for i = #boar.auras, 1, -1 do
        table.remove(boar.auras, i) -- the Rend goes, and the report does not say what kind of change that is
    end
    w:auraChanged(boar, "full")
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "check", "not the Mortal Strike landing")
    eq(w:icon("ActionButton1"), "check")
    eq(ns.db.report.reports.ended, 2)
    eq(ns.db.report.reports.kinds.unsaid, 2)
    Clean(w)
end)

test("kinds: details are read for what they show, whatever their make", function()
    -- A Rend is dodged, and a moment later the boar reports a change with
    -- details made by hand: readable lists, empty ones, values that are not
    -- lists at all. Only a report that plainly took effects away and added
    -- none is kept from the cast.
    local cases = {
        { said = "went", make = function() -- readable, with empty lists where nothing happened
            return { isFullUpdate = false, addedAuras = {}, updatedAuraInstanceIDs = {}, removedAuraInstanceIDs = { 7 } }
        end },
        { said = "came", make = function()
            return { isFullUpdate = false, addedAuras = { { auraInstanceID = 9 } }, removedAuraInstanceIDs = {} }
        end },
        { said = "went", make = function(w) -- as build 71139 sends it
            return { isFullUpdate = w.Secret(false), removedAuraInstanceIDs = w.Secret({ 7 }) }
        end },
        { said = "unsaid", make = function() -- says everything may have changed
            return { isFullUpdate = true, removedAuraInstanceIDs = { 7 } }
        end },
        { said = "unsaid", make = function() -- a number where a list belongs
            return { isFullUpdate = false, removedAuraInstanceIDs = 7 }
        end },
        { said = "unsaid", make = function(w) -- a list that may not be looked into
            return { isFullUpdate = false, removedAuraInstanceIDs = w.Locked() }
        end },
        { said = "unsaid", make = function(w) -- every field hidden
            return w.Sealed({ isFullUpdate = false, removedAuraInstanceIDs = { 7 } })
        end },
        { said = "unsaid", make = function(w) -- a table that may not be touched
            return w.Locked()
        end },
        { said = "unsaid", make = function() -- not a table
            return 5
        end },
    }
    for i, case in ipairs(cases) do
        local w, ns, boar = Simple({ saved = Proven() })
        w:cast(REND, SILENT_MISS)
        w:advance(0.1)
        w:auraChanged(boar, { details = case.make(w) })
        w:advance(0.3)
        eq(w:icon("ActionButton1"), case.said == "went" and "check" or "cross", "case " .. i .. ", taken as " .. case.said)
        local kinds = ns.db.report.reports.kinds
        for _, said in ipairs({ "came", "went", "both", "unsaid" }) do
            eq(kinds[said], said == case.said and 2 or 0, "case " .. i .. ": reports counted as " .. said)
        end
        Clean(w)
    end
end)

test("reports: an enemy dying to a skill without an icon does not make it look like a status skill", function()
    -- A finishing blow, and the dead enemy's effects go a moment later. Where
    -- the game says an effect went, that is never the skill leaving
    -- something. Where it does not say, the change is put down to the cast as
    -- any other would be, but an enemy that died in that moment teaches
    -- nothing about the skill: six kills in a row do not earn it an icon.
    for _, payload in ipairs({ "lists", "sealed" }) do
        local w = World({ auraPayload = payload })
        w:addSpell(903, {
            name = "Finishing Blow", harmful = true,
            description = "Attempts to finish off a wounded foe, causing 600 damage.",
        })
        w:addButton("ActionButton1", 1, 903)
        w:addButton("ActionButton2", 2, MARK)
        local ns = w:load(Proven())
        for i = 1, 6 do
            local boar = w:addMob("Boar " .. i)
            w:showPlate(boar)
            w:target(boar)
            w:advance(0.3)
            w:cast(MARK)
            w:advance(2)
            w:cast(903)
            w:advance(0.1)
            w:kill(boar)
            w:advance(4)
            w:hidePlate(boar)
        end
        local learned = ns.db.learned["Finishing Blow"]
        eq(learned and learned.hits or 0, 0, payload .. ": casts counted as having left something")
        local boar = w:addMob("Boar 7")
        w:showPlate(boar)
        w:target(boar)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), nil, payload .. ": it has no icon")
        eq(ns.db.report.learning["Finishing Blow"].changed, payload == "sealed" and 6 or 0,
            payload .. ": what the report says the enemies did after it")
        eq(ns.db.report.reports.spared, 0, payload .. ": a skill that is only listened to is not a cast waiting to be judged")

        -- An enemy that lives through it and reports nothing is counted, as before.
        w:cast(903)
        w:advance(4)
        eq(ns.db.learned["Finishing Blow"].casts, 1, payload .. ": one cast that left nothing")
        eq(ns.db.learned["Finishing Blow"].hits, 0, payload)
        Clean(w)
    end
end)

test("reports: what an enemy's death taught an earlier version does not earn a skill an icon", function()
    -- Saved by 0.3.5: a finishing move that twelve kills in fifteen casts had
    -- made look like a status skill, a real one that earned its icon by what
    -- the enemy reported, and one that has its icon from its tooltip.
    local function Saved(version)
        local saved = Proven()
        saved.version = version
        saved.learned = {
            ["Finishing Blow"] = { casts = 15, hits = 12 },
            ["Gouge Armor"] = { casts = 8, hits = 8 },
            Rend = { casts = 13, hits = 13 },
        }
        return saved
    end
    local function Play(version)
        local w = World()
        w:addSpell(903, {
            name = "Finishing Blow", harmful = true,
            description = "Attempts to finish off a wounded foe, causing 600 damage.",
        })
        w:addSpell(902, {
            name = "Gouge Armor", harmful = true,
            description = "Tears at the target's armor until it gives way.",
            effect = { duration = 12 },
        })
        w:addButton("ActionButton1", 1, 903)
        w:addButton("ActionButton2", 2, 902)
        w:addButton("ActionButton3", 3, REND)
        local ns = w:load(Saved(version))
        local boar = w:addMob("Boar")
        w:showPlate(boar)
        w:target(boar)
        w:advance(0.3)
        return w, ns
    end

    local w, ns = Play(1)
    eq(ns.db.version, 3, "the saved settings are brought up to date")
    eq(w:icon("ActionButton1"), nil, "the finishing move is without its icon")
    eq(ns.db.learned["Finishing Blow"].casts, 15)
    eq(ns.db.learned["Finishing Blow"].hits, 11, "its count is taken down to short of earning one")
    eq(w:icon("ActionButton3"), "check", "Rend has its icon from its tooltip, whatever was counted")
    eq(w:icon("ActionButton2"), nil, "the skill that earned its icon has to be seen leaving something again")
    w:cast(902)
    w:advance(13)
    eq(w:icon("ActionButton2"), nil, "once is not enough: 7 of 9")
    w:cast(902)
    w:advance(0.8)
    eq(w:icon("ActionButton2"), "cross", "twice is: 8 of 10")
    for _ = 1, 3 do
        w:advance(4)
        w:cast(903)
    end
    w:advance(4)
    eq(w:icon("ActionButton1"), nil, "and the finishing move leaves nothing, so it stays without")
    Clean(w)

    -- Loaded a second time, nothing is taken down again.
    local again = World()
    again:addButton("ActionButton1", 1, REND)
    local kept = { version = 2, learned = { Rend = { casts = 13, hits = 13 }, ["Finishing Blow"] = { casts = 15, hits = 12 } } }
    local ns2 = again:load(kept)
    eq(ns2.db.learned.Rend.hits, 13, "counts of this version are left alone")
    eq(ns2.db.learned["Finishing Blow"].hits, 12)
    Clean(again)

    -- A spell whose effect has been read by its own name is never in doubt.
    local seen = World()
    seen:addButton("ActionButton1", 1, REND)
    local ns3 = seen:load({ version = 1, learned = { Rend = { casts = 13, hits = 13, exact = true, duration = 21 } } })
    eq(ns3.db.learned.Rend.hits, 13, "nothing to take down for a spell that has been seen")
    Clean(seen)
end)

test("kinds, buffs: a buff of yours running out is not another buff landing", function()
    -- Shield Block is used and leaves nothing, in the moment a buff somebody
    -- else gave you runs out. Nothing is known about when that was due, so
    -- only the kind of change tells that no buff arrived.
    for payload, icon in pairs({ lists = "check", sealed = "cross" }) do
        local w, ns = Bar({ saved = Proven(), auraPayload = payload }, BLOCK, REND)
        Fight(w)
        w:applyBuff("Mark of the Wild", 5, false)
        w:advance(4.8)
        w:cast(BLOCK, { miss = true })
        w:advance(0.5)
        eq(w:icon("ActionButton1"), icon, payload .. ": the Shield Block left nothing")
        Clean(w)
    end
end)

test("reports: the line in chat about a client that stopped reporting says whose effects it is silent about", function()
    -- About yours: a buff, six casts of it in a fight, and nothing reported.
    local w, ns = Bar({ auraEvents = "calm", saved = Proven() }, BLOCK)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:enterCombat()
    w:advance(0.3)
    for _ = 1, 5 do
        w:cast(BLOCK)
        w:advance(11)
    end
    eq(w:drain(), "", "five casts are waited for in silence")
    w:cast(BLOCK)
    w:advance(11)
    eq(ns.db.doubt.player, BUILD)
    eq(w:drain(), "|cff66ccffStatus Efficiency|r: The game has not reported any change to the effects on you after "
        .. "several of your casts in a row. Until it does, the addon assumes that such a cast has landed.")
    Clean(w)

    -- About the enemy the game targets for you while you have none targeted.
    local w2, ns2 = Bar({ auraEvents = false }, REND)
    local wolf = w2:addMob("Wolf")
    w2:softTarget(wolf)
    w2:advance(0.3)
    for _ = 1, 3 do
        w2:cast(REND)
        w2:advance(3.5)
    end
    eq(ns2.db.doubt.softenemy, BUILD)
    eq(w2:drain(), "|cff66ccffStatus Efficiency|r: The game has not reported any change to the effects on the enemy "
        .. "that is targeted for you after several of your casts in a row. Until it does, the addon assumes that "
        .. "such a cast has landed.")
    Clean(w2)
end)

test("reports: silence after a spell without an icon says nothing about the client", function()
    local w, ns = Simple()
    for _ = 1, 5 do
        w:cast(HEROIC)
        w:advance(4)
    end
    eq(ns.Trusted("target"), true, "Heroic Strike was never expected to change anything on the boar")
    w:cast(REND, { miss = true })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "so nothing is assumed about a Rend yet")
    Clean(w)
end)

test("reports, buffs: a buff you told the addon to track is taken to land from its first cast", function()
    -- A buff cannot miss, and this client says nothing about your own effects
    -- in a fight: waiting for a report would only keep the icon green.
    local w, ns = Bar({ auraTokens = { target = true, plate = true } }, COMMAND, HAWK, REND)
    w:slash("buff commanding shout")
    Fight(w)
    w:cast(COMMAND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "taken to land, as you asked")
    w:advance(3.5)
    eq(w:icon("ActionButton1"), "cross", "and silence does not take that away")
    eq(ns.Trusted("player"), true, "nor is it held against the client")

    w:cast(HAWK) -- it has no icon: nothing has shown that it leaves a buff
    w:advance(4)
    eq(ns.db.report.learning["Aspect of the Hawk"], nil,
        "and a buff is not learned from reports: your own effects change too often for that")
    Clean(w)
end)

test("reports: a change at the moment a buff of yours was due to run out is not taken for a cast landing", function()
    local saved = Timed("Shield Block")
    saved.learned["Shield Block"].buff = true
    saved.learned["Shield Block"].duration = 10
    local w, ns = Bar({ saved = saved }, BLOCK, WARD, REND)
    Fight(w)
    w:cast(BLOCK)
    w:advance(9.5)
    eq(w:icon("ActionButton1"), "cross")
    w:cast(WARD, { miss = true }) -- leaves nothing on you
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "the Shield Block ran out")
    eq(w:icon("ActionButton2"), "check", "and that is the change you reported, not a Stone Ward")
    Clean(w)
end)

test("reports: an effect that does not end when its length says is soon no longer counted on to", function()
    -- The tooltip says 30 seconds and the effect lasts 20.
    local w = World()
    w:addSpell(901, {
        name = "Shatter Armor", harmful = true,
        description = "Shatters the target's armor for 30 sec.",
        effect = { duration = 20 },
    })
    w:addButton("ActionButton1", 1, 901)
    w:addButton("ActionButton2", 2, MORTAL)
    local ns = w:load(Proven())
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    for _ = 1, 2 do
        w:cast(901)
        w:advance(32)
    end
    local learned = ns.db.learned["Shatter Armor"]
    eq(learned.due, 0, "no change was reported when the books said it should end")
    eq(learned.late, 2)
    w:cast(901)
    w:advance(29.5)
    w:cast(MORTAL, SILENT_MISS)
    w:advance(0.45)
    w:applyAura(boar, "Sunder Armor", 30, false) -- someone else's, just when the books say the armor effect ends
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross", "which is no longer put down to that ending: the limit that is left")
    Clean(w)
end)

test("reports: an ending is only held against a unit that was there to report it", function()
    local w, ns, boar = Simple({ saved = Proven() })
    w:cast(REND)
    w:advance(5)
    w:kill(boar)
    w:advance(20)
    eq(ns.db.learned.Rend.due, nil, "the boar died with the Rend on it")
    eq(ns.db.learned.Rend.late, nil, "and its silence when the Rend was due says nothing about the client")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Spells without an icon are listened for all the same
--------------------------------------------------------------------------------

test("reports: a spell that lost its icon earns it back by landing", function()
    local w, ns = Bar({ saved = Proven() }, MORTAL)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(MORTAL)
    w:advance(11)
    w:drain()
    for _ = 1, 5 do
        w:cast(MORTAL, SILENT_MISS)
        w:advance(3.5)
    end
    eq(w:icon("ActionButton1"), nil, "one cast in six left something: not a status spell, as far as anyone can tell")
    local said = w:drain()
    check(said:find("Mortal Strike lost its icon because 5 of your 6 casts left no effect behind.", 1, true), said)
    check(said:find("gets the icon back by itself", 1, true), "and it says that this is not for good: " .. said)

    for landed = 1, 2 do
        w:cast(MORTAL)
        w:advance(11)
        eq(w:icon("ActionButton1"), nil, "not back yet after " .. landed .. " more that landed")
    end
    eq(ns.db.learned["Mortal Strike"].hits, 3)
    eq(ns.db.learned["Mortal Strike"].casts, 8)
    eq(w:drain(), "", "nothing is said meanwhile")

    w:cast(MORTAL)
    w:advance(0.8)
    eq(w:icon("ActionButton1"), "cross", "4 of 9: the icon is back, and knows about the cast that earned it")
    said = w:drain()
    check(said:find("Mortal Strike does leave an effect behind: 4 of your last 9 casts did. It has its icon back.", 1, true),
        said)
    eq(ns.db.learned["Mortal Strike"].told, nil, "so the next time it is dropped will be told as well")
    w:advance(9.5)
    eq(w:icon("ActionButton1"), "check", "and it runs out like any other")
    for _ = 1, 2 do
        w:cast(MORTAL, SILENT_MISS)
        w:advance(3.5)
    end
    eq(w:icon("ActionButton1"), "check", "4 of 11: back to being a status spell, it is not dropped again over two misses")
    eq(w:drain(), "")
    Clean(w)
end)

test("reports: a status spell whose first three casts all miss has its icon back after two that land", function()
    local w, ns = Bar({ saved = Proven() }, MORTAL, MARK)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(MARK) -- a real debuff, which lasts the whole scenario: the client is heard reporting it
    w:advance(1)
    w:drain()
    for _ = 1, 3 do
        w:cast(MORTAL, SILENT_MISS)
        w:advance(3.5)
    end
    eq(w:icon("ActionButton1"), nil, "three misses to begin with look just like a skill that leaves nothing")
    check(w:drain():find("Mortal Strike lost its icon because 3 of your 3 casts left no effect behind.", 1, true),
        "said in chat")

    w:cast(MORTAL)
    w:advance(11)
    eq(w:icon("ActionButton1"), nil, "1 of 4: one that lands is not enough")
    eq(w:drain(), "")
    w:cast(MORTAL)
    w:advance(0.8)
    eq(ns.db.learned["Mortal Strike"].hits, 2)
    eq(ns.db.learned["Mortal Strike"].casts, 5)
    eq(w:icon("ActionButton1"), "cross", "2 of 5: the icon is back, and knows about the cast that earned it")
    check(w:drain():find("Mortal Strike does leave an effect behind: 2 of your last 5 casts did. It has its icon back.",
        1, true), "said in chat as well")
    w:advance(9.5)
    eq(w:icon("ActionButton1"), "check", "and it runs out like any other")
    w:cast(MORTAL, SILENT_MISS)
    w:advance(3.5)
    eq(w:icon("ActionButton1"), "check", "2 of 6: a miss now does not take it away again")
    eq(w:drain(), "")
    Clean(w)
end)

test("reports: a spell near the line does not keep losing and regaining its icon", function()
    local w, ns = Bar({ saved = Proven() }, BLOODTHIRST, MARK)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(MARK)
    w:advance(1)
    for _ = 1, 6 do
        w:cast(BLOODTHIRST)
        w:advance(3.5)
    end
    eq(w:icon("ActionButton1"), nil, "dropped: six silent casts")
    w:drain()
    -- Now and then something else changes on the boar just as it is used.
    for _ = 1, 2 do
        w:cast(BLOODTHIRST)
        w:advance(0.1)
        w:auraChanged(boar)
        w:advance(3.5)
        w:cast(BLOODTHIRST)
        w:advance(3.5)
    end
    eq(ns.db.learned.Bloodthirst.hits, 2)
    eq(ns.db.learned.Bloodthirst.casts, 10)
    eq(w:icon("ActionButton1"), nil, "2 of 10 is more than it was dropped at, and still not enough to come back")
    eq(w:drain(), "", "so there is nothing new to say")
    local books = ns.Tracker:Describe(ns.Now())
    eq(#books, 1, "nothing is entered in the books for a spell without an icon")
    eq(books[1].name, "Hunter's Mark")
    Clean(w)
end)

test("reports: a spell nobody took for a status spell earns an icon by what the enemy reports", function()
    local w = World()
    w:addSpell(902, {
        -- Castable on enemies, but its tooltip mentions no duration.
        name = "Gouge Armor", harmful = true,
        description = "Tears at the target's armor until it gives way.",
        effect = { duration = 12 },
    })
    w:addButton("ActionButton1", 1, 902)
    w:addButton("ActionButton2", 2, HEROIC)
    local ns = w:load(Proven())
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    for cast = 1, 5 do
        eq(w:icon("ActionButton1"), nil, "no icon before cast " .. cast)
        w:cast(902)
        w:advance(1)
        w:cast(HEROIC)
        w:advance(12)
    end
    w:cast(902)
    w:advance(0.8)
    eq(w:icon("ActionButton1"), "cross", "six casts were each followed by a change on the boar: it has an icon now")
    eq(w:icon("ActionButton2"), nil, "Heroic Strike changed nothing on the boar, and has none")
    eq(ns.db.learned["Heroic Strike"].hits, 0)
    eq(ns.db.learned["Heroic Strike"].casts, 5)
    local learning = ns.db.report.learning
    eq(learning["Gouge Armor"].casts, 6, "the report counts the casts of a spell without an icon")
    eq(learning["Gouge Armor"].changed, 6)
    eq(learning["Heroic Strike"].changed, 0)
    w:advance(12)
    eq(w:icon("ActionButton1"), "check", "and its effect runs out on the 12 seconds nothing better is known than")
    w:drain()
    w:slash("list")
    local list = w:drain()
    check(list:find("Gouge Armor|r puts a debuff that lasts 12 seconds on your target. It has an icon because 6 of your "
        .. "6 casts left an effect behind.", 1, true), "/se list says what it earned its icon by: " .. list)
    Clean(w)
end)

test("reports: a change reported a frame before its cast goes to that cast, not to a spell that only listens", function()
    local w, ns = Simple({ saved = Proven() })
    w:cast(HEROIC) -- no icon, listened for
    w:advance(0.1)
    w:cast(REND, { early = 0.05 }) -- the boar's change is reported before the Rend is announced
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the change is the Rend's")
    w:advance(4)
    eq(ns.db.learned.Rend.hits, 1)
    eq(ns.db.learned["Heroic Strike"].hits, 0, "and the Heroic Strike gave it back")
    eq(ns.db.learned["Heroic Strike"].casts, 1)
    Clean(w)
end)

test("reports: whatever comes with a report, it is only described and a cast is judged all the same", function()
    local shapes = {
        lists = SHAPE_LISTS,
        sealed = SHAPE_SEALED,
        secret = "hidden, secret",
        none = "hidden, nothing",
        forbidden = "hidden, a table addons may not touch",
        open = "hidden, table: full boolean, added list [id number, mine boolean, harmful boolean, spell secret], "
            .. "updated list [number], removed nil",
        full = "hidden, table: full boolean, added nil, updated nil, removed nil",
    }
    for payload, text in pairs(shapes) do
        local w, ns = Simple({ auraPayload = payload })
        w:cast(REND)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", payload .. ": the report is what the cast is judged by")
        w:advance(22)
        w:cast(REND, { miss = true })
        w:advance(4)
        eq(w:icon("ActionButton1"), "check", payload .. ": and a miss stays green")
        local seen = {}
        for shape, count in pairs(ns.db.report.payload) do
            seen[#seen + 1] = shape .. " x" .. count
        end
        check(ns.db.report.payload[text], payload .. ": the saved report says what came: " .. table.concat(seen, "; "))
        eq(ns.db.report.reports.target.readable, payload == "secret" and 0 or ns.db.report.reports.target.hidden,
            payload .. ": and whether it was one secret value")
        Clean(w)
    end
end)

test("reports: only the first reports of a session are described", function()
    local w, ns, boar = Simple({ saved = Proven() })
    w:enterCombat()
    for _ = 1, 80 do
        w:auraChanged(boar)
        w:advance(0.05)
    end
    local payload = ns.db.report.payload
    eq(payload[KindsTold() and SHAPE_LISTS or SHAPE_SEALED], 60)
    eq(payload["hidden, unread"], 100, "the rest are counted and left alone")
    Clean(w)
end)

test("reports: a missed refresh keeps the old timer, and one that lands restarts it", function()
    local w = Simple({ saved = Proven() })
    w:cast(REND)
    w:advance(10)
    w:cast(REND, { miss = true })
    w:advance(8)
    eq(w:icon("ActionButton1"), "cross", "18 seconds after the one that landed")
    w:advance(4)
    eq(w:icon("ActionButton1"), "check", "it ran out on its own time, not the missed cast's")

    w:cast(REND)
    w:advance(10)
    w:cast(REND)
    w:advance(15)
    eq(w:icon("ActionButton1"), "cross", "25 seconds in, refreshed at 10")
    w:advance(7)
    eq(w:icon("ActionButton1"), "check", "the refreshed one ran out")
    Clean(w)
end)

test("reports: a spell cast from a distance turns red when it lands, however long it flies", function()
    local w, ns = Bar({ saved = Proven() }, FROSTBOLT, REND)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    eq(Wait(ns, FROSTBOLT), 3, "a spell that may have to fly is given three seconds")
    for i = 1, 3 do
        w:cast(FROSTBOLT, { travel = 0.2 }) -- from right next to the boar
        w:advance(0.4)
        eq(w:icon("ActionButton1"), "cross", "landed at once, cast " .. i)
        w:advance(9)
    end
    eq(Wait(ns, FROSTBOLT), 3, "and keeps them, however quickly it has landed so far")
    w:cast(FROSTBOLT, { travel = 1.5 }) -- from across the field
    w:advance(1.2)
    eq(w:icon("ActionButton1"), "check", "still in the air")
    w:advance(0.6)
    eq(w:icon("ActionButton1"), "cross", "landed")
    local lag = ns.db.learned.Frostbolt.lag
    check(lag >= 1.45 and lag <= 1.6, "how long it took to arrive: " .. tostring(lag))
    Clean(w)
end)

test("reports: a spell used at arm's length is given less time once it has been timed", function()
    -- A client on which a landing takes a moment to show.
    local w, ns, boar = Simple({ saved = Proven() })
    eq(Wait(ns, REND), 1.5, "before it has been timed")
    for _ = 1, 3 do
        w:cast(REND, { travel = 0.2 })
        w:advance(22)
    end
    check(Wait(ns, REND) >= 0.85 and Wait(ns, REND) <= 1.05, "twice what it took and half a second: " .. Wait(ns, REND))

    w:cast(REND, SILENT_MISS)
    w:advance(1.2)
    w:applyAura(boar, "Sunder Armor", 30, false) -- something else, a good second after the miss
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "is no longer taken for the Rend")

    w:cast(REND, { travel = 0.6 }) -- a slow one
    w:advance(0.8)
    eq(w:icon("ActionButton1"), "cross", "still in time")
    w:advance(22)
    check(Wait(ns, REND) >= 1.6 and Wait(ns, REND) <= 1.9, "and the wait grows to fit what was seen: " .. Wait(ns, REND))
    for _ = 1, 6 do
        w:cast(REND, { travel = 0.2 })
        w:advance(22)
    end
    check(Wait(ns, REND) < 1.3, "then shrinks again as casts show sooner: " .. Wait(ns, REND))
    Clean(w)
end)

test("reports: a change reported a moment before the cast is announced still counts for it", function()
    local w = Simple({ saved = Proven() })
    w:cast(REND, { early = 0.1 })
    w:advance(0.15)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("reports: something else changing on the enemy at that moment passes for a hit", function()
    -- The client says that the boar's effects changed, not which effect or
    -- whose. This is the limit of what an addon can know in combat.
    local w, _, boar = Simple({ saved = Proven() })
    w:applyAura(boar, "Sunder Armor", 30, false) -- someone else's debuff, before the cast
    w:advance(0.4)
    w:cast(REND, SILENT_MISS)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "a change from before the cast is not put down to it")

    w:applyAura(boar, "Sunder Armor", 30, false) -- and again, half a second after the miss
    w:advance(0.2)
    eq(w:icon("ActionButton1"), "cross", "this one is taken for the Rend")
    Clean(w)
end)

test("reports: a change after the wait is over is not put down to the cast", function()
    local w, _, boar = Simple({ saved = Proven() })
    w:cast(REND, SILENT_MISS)
    w:advance(2)
    w:applyAura(boar, "Sunder Armor", 30, false)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

--- True when a spell is held to the frame of its cast (see Spells:Wait).
local function Sharp(ns, spellID)
    local _, sharp = ns.Spells:Wait(ns.Spells:Get(spellID, ns.Now()))
    return sharp == true
end

test("reports: a skill whose casts show in the very frame they are announced is held to that frame", function()
    local w, ns, boar = Simple({ saved = Proven() })
    for _ = 1, 2 do
        w:cast(REND)
        w:advance(22)
    end
    eq(Wait(ns, REND), 1.5, "two casts that showed in their frame: not held to it yet")
    check(not Sharp(ns, REND))
    w:cast(REND)
    w:advance(22)
    eq(Wait(ns, REND), 0.05, "three")
    check(Sharp(ns, REND))
    for _ = 1, 7 do
        w:cast(REND)
        w:advance(22)
    end

    -- What used to pass for a hit: something else changing on the boar a
    -- moment after a miss.
    w:cast(REND, SILENT_MISS)
    w:advance(0.1)
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "a tenth of a second after the miss is no longer taken for the Rend")

    -- Nor is something that changed while the cast was on its way to the
    -- server, before it was announced.
    w:advance(2)
    w.effects[#w.effects + 1] = { at = w.clock + 0.1, run = function()
        w:applyAura(boar, "Thorns", 30, false)
    end }
    w:cast(REND, { miss = true, castTime = 0.3 })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "nor is two tenths before the cast was announced")
    eq(ns.db.learned.Rend.instant, 10)
    eq(ns.db.learned.Rend.prompt, 10, "neither was counted as a landing")
    -- The same where the game has no word for what the cast did: the time
    -- of the change alone says that it was not the Rend.
    w:advance(2)
    w.effects[#w.effects + 1] = { at = w.clock + 0.1, run = function()
        w:applyAura(boar, "Mortal Wounds", 30, false)
    end }
    w:cast(REND, { miss = true, word = false, castTime = 0.3 })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "nor without a word from the game")
    eq(ns.db.learned.Rend.instant, 10)
    eq(ns.db.learned.Rend.prompt, 10)

    -- A landing reported a frame apart from its cast is still in time, on
    -- either side of it.
    w:advance(2)
    w:cast(REND, { travel = 0.05 })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "a frame after")
    w:advance(22)
    check(Sharp(ns, REND), "ten in eleven in the frame itself")
    w:cast(REND, { early = 0.05 })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "a frame before")
    w:advance(22)
    eq(ns.db.learned.Rend.instant, 10, "neither of those was in the frame itself")
    eq(ns.db.learned.Rend.prompt, 12)
    check(not Sharp(ns, REND), "ten in twelve: it does not keep to its frame after all")
    eq(Wait(ns, REND), 0.25, "and is given a quarter of a second again")
    Clean(w)
end)

test("reports: what came too late for a skill held to its frame is kept in the saved report", function()
    local w, ns, boar = Simple({ saved = Proven() })
    for _ = 1, 3 do
        w:cast(REND)
        w:advance(22)
    end
    check(Sharp(ns, REND))
    local late = ns.db.report.late
    eq(#late, 0, "nothing while every cast shows in its frame")

    w:cast(REND, SILENT_MISS)
    w:advance(0.4)
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(#late, 1)
    check(late[1]:find("Rend: nothing in the moment of the cast, then a change 0.40s after it", 1, true), late[1])
    check((late[1]:find("(an effect added)", 1, true) ~= nil) == KindsTold(), "what kind of change it was, where that is told: "
        .. late[1])

    -- Not a change that comes when the cast is long over.
    w:advance(2)
    w:cast(REND, SILENT_MISS)
    w:advance(0.8)
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(0.3)
    eq(#late, 1, "more than half a second after it")

    -- Nor one after a cast that did show in its frame.
    w:advance(2)
    w:cast(REND)
    w:advance(0.2)
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(0.3)
    eq(#late, 1, "the cast had landed")

    -- Only the last twenty are kept.
    for _ = 1, 22 do
        w:advance(22)
        w:cast(REND)
        w:advance(22)
        w:cast(REND, SILENT_MISS)
        w:advance(0.2)
        w:applyAura(boar, "Thorns", 30, false)
        w:advance(0.3)
    end
    eq(#late, 20)
    check(late[20]:find("then a change 0.20s after it", 1, true), late[20])
    check(Sharp(ns, REND), "and none of it is held against the skill")
    local landings = ns.db.learned.Rend.prompt + ns.db.learned.Rend.tardy
    check(landings > 10 and landings <= 20, "the tally of its landings is halved past twenty, so old ones fade: "
        .. landings)
    Clean(w)
end)

test("reports: only the first change after a cast held to its frame is kept, and only one on its own target", function()
    local saved = Proven()
    -- Heroic Strike has no icon, and has been seen to go with a change on the
    -- enemy in the frame of its cast: it is held to that frame like Rend.
    saved.learned = { ["Heroic Strike"] = { prompt = 5, tardy = 0, instant = 5, lag = 0, timed = 3 } }
    local w = World({ saved = saved })
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, HEROIC)
    w:addButton("ActionButton3", 3, SUNDER)
    local ns = w:load(saved)
    local boar, wolf = w:addMob("Boar"), w:addMob("Wolf")
    w:showPlate(boar)
    w:showPlate(wolf)
    w:target(boar)
    w:advance(0.3)
    for _ = 1, 3 do
        w:cast(REND)
        w:advance(22)
    end
    check(Sharp(ns, REND))
    check(Sharp(ns, HEROIC))
    local late = ns.db.report.late
    eq(#late, 0)
    -- The icons are looked at every frame here, so that each change reaches
    -- the books by itself, in the order it came.
    ns.db.interval = 0.01

    -- A change on another enemy says nothing of the cast, and does not use up
    -- the one line it can leave. Then two changes on the boar: one line.
    w:cast(REND, SILENT_MISS)
    w:advance(0.2)
    w:applyAura(wolf, "Thorns", 30, false)
    w:advance(0.1)
    eq(#late, 0, "a change on the wolf")
    check(ns.Tracker:HasEchoes(), "the boar is still listened to")
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(0.1)
    w:applyAura(boar, "Curse of Recklessness", 120, false)
    w:advance(0.3)
    eq(#late, 1, "the first change on the boar after the cast, and that one only")
    check(late[1]:find("Rend: nothing in the moment of the cast, then a change 0.30s after it", 1, true), late[1])

    -- A skill with no icon is not kept an eye on that way: most of them leave
    -- nothing, and every change after one would be noted.
    w:advance(2)
    w:cast(HEROIC)
    w:advance(0.2)
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(0.3)
    eq(#late, 1, "Heroic Strike has no icon")

    -- A change inside the wait is not late, whichever cast it goes to. Rend
    -- misses, and Sunder Armor, used a moment after it, lands a moment later.
    w:advance(2)
    w:cast(REND, { miss = true })
    w:advance(0.02, 0.02)
    w:cast(SUNDER, { travel = 0.02 })
    w:advance(0.02, 0.02)
    w:advance(0.3)
    eq(w:icon("ActionButton3"), "check", "the change went to Sunder Armor")
    check(ns.Tracker:Has(ns.KeyOf("target", "debuff"), "Sunder Armor", ns.Now()), "and is in the books for it")
    eq(w:icon("ActionButton1"), "check")
    eq(#late, 1, "and came four hundredths after Rend: inside its wait, so not too late for it")

    -- A cast is listened for a little longer than its wait, and no longer.
    w:advance(2)
    w:cast(REND, { miss = true })
    w:advance(0.3)
    check(ns.Tracker:HasEchoes(), "three tenths of a second after the miss")
    w:advance(0.7)
    check(not ns.Tracker:HasEchoes(), "and not a second after it")

    -- Nor is a change that comes after that kept, even where the icons are
    -- looked at so seldom that the cast is still listened for by then. (The
    -- bars are read first: reading them brings on a look at the icons, and
    -- this way that does not fall in between.)
    w:advance(2)
    ns.MarkBarsDirty()
    w:advance(0.3)
    w:cast(REND, SILENT_MISS)
    w:advance(0.2)
    ns.db.interval = 5
    w:advance(0.7)
    check(ns.Tracker:HasEchoes(), "nothing has looked since")
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(6)
    eq(#late, 1, "nine tenths of a second after the cast")
    check(not ns.Tracker:HasEchoes())
    Clean(w)
end)

test("reports: a skill whose casts keep showing a moment after they are announced is given a quarter of a second", function()
    -- A client on which a landing is reported a frame after its cast.
    local w, ns, boar = Simple({ saved = Proven() })
    for _ = 1, 4 do
        w:cast(REND, { travel = 0.05 })
        w:advance(22)
    end
    check(Wait(ns, REND) >= 0.5 and Wait(ns, REND) <= 0.7, "four casts that showed at once: not held to it yet: "
        .. Wait(ns, REND))
    w:cast(REND, { travel = 0.05 })
    w:advance(22)
    eq(Wait(ns, REND), 0.25, "five")
    eq(ns.db.learned.Rend.instant, 0, "none of them in the frame of its cast")
    check(not Sharp(ns, REND))

    -- Something else changing on the boar less than half a second after a miss.
    w:cast(REND, SILENT_MISS)
    w:advance(0.4)
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "is no longer taken for the Rend")

    -- A cast that shows a few frames late is still in time.
    w:advance(2)
    w:cast(REND, { travel = 0.1 })
    w:advance(0.4)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(22)
    eq(Wait(ns, REND), 0.25, "and still counts as showing at once")
    eq(ns.db.learned.Rend.prompt, 6)
    eq(ns.db.learned.Rend.tardy, 0)

    -- A change while the cast was on its way to the server still counts for
    -- it: only a skill that keeps to its frame is held to that before the
    -- cast as well.
    w.effects[#w.effects + 1] = { at = w.clock + 0.1, run = function()
        w:applyAura(boar, "Thorns", 30, false)
    end }
    w:cast(REND, { miss = true, castTime = 0.3 })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "this is the limit of what can be told")
    Clean(w)
end)

test("reports: a skill that sometimes shows late is not held to showing at once", function()
    for _, travel in ipairs({ 0, 0.05 }) do
        local w, ns = Simple({ saved = Proven() })
        local opts = travel > 0 and { travel = travel } or nil
        for i = 1, 7 do
            w:cast(REND, (i == 3 or i == 6) and { travel = 0.3 } or opts)
            w:advance(22)
        end
        eq(ns.db.learned.Rend.prompt, 5)
        eq(ns.db.learned.Rend.tardy, 2)
        eq(ns.db.learned.Rend.instant, travel == 0 and 5 or 0)
        check(Wait(ns, REND) >= 0.5, "five at once and two late: it keeps the time its slowest took: " .. Wait(ns, REND))
        check(not Sharp(ns, REND))
        for _ = 1, 3 do
            w:cast(REND, opts)
            w:advance(22)
        end
        eq(Wait(ns, REND), 0.25, "eight in ten at once")
        check(not Sharp(ns, REND), "which is not often enough to hold it to the frame of its cast")
        Clean(w)
    end

    -- A spell cast from a distance is never held to it, however often it has
    -- shown at once.
    local far = Bar({ saved = Proven() }, FROSTBOLT)
    local boar = far:addMob("Boar")
    far:target(boar)
    far:advance(0.3)
    for _ = 1, 8 do
        far:cast(FROSTBOLT)
        far:advance(10)
    end
    eq(Wait(far.ns, FROSTBOLT), 3)
    check(not Sharp(far.ns, FROSTBOLT))
    Clean(far)
end)

test("reports: a change that comes when the wait is over counts for nothing, even before the cast is looked at again", function()
    local w, ns, boar = Simple({ saved = Proven() })
    for _ = 1, 5 do
        w:cast(REND, { travel = 0.05 })
        w:advance(22)
    end
    eq(Wait(ns, REND), 0.25)
    w:cast(REND, SILENT_MISS)
    -- One long frame: the addon does not get to look at the cast between the
    -- end of its wait and the change.
    w.effects[#w.effects + 1] = { at = w.clock + 0.3, run = function()
        w:applyAura(boar, "Thorns", 30, false)
    end }
    w:advance(0.3, 0.3)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the wait was over when it came")
    Clean(w)
end)

test("reports: two casts in a row are each judged on their own", function()
    local w = Bar({ saved = Proven() }, REND, MARK)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(REND, { miss = true })
    w:advance(0.5)
    w:cast(MARK)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the change belongs to the newer cast")
    eq(w:icon("ActionButton2"), "cross")
    w:advance(4)
    eq(w:icon("ActionButton1"), "check", "and the older one is not given it later")
    eq(w:icon("ActionButton2"), "cross")

    local wolf = w:addMob("Wolf")
    w:showPlate(wolf)
    w:target(wolf)
    w:advance(0.3)
    w:cast(REND)
    w:advance(0.5)
    w:cast(MARK, { miss = true })
    w:advance(4)
    eq(w:icon("ActionButton1"), "cross", "the other way round: the first landed")
    eq(w:icon("ActionButton2"), "check", "and the second did not")
    Clean(w)
end)

test("reports: switching target while a cast is still in the air", function()
    local w, _, boar = Simple({ saved = Proven() })
    local wolf = w:addMob("Wolf")
    w:showPlate(wolf)
    w:advance(0.3)
    w:cast(REND, { travel = 0.5 })
    w:target(wolf)
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "the wolf is clean")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the boar's nameplate reported the change")

    w:advance(22)
    w:cast(REND, { travel = 0.5, miss = true, word = false })
    w:target(wolf)
    w:advance(1)
    w:target(boar)
    w:advance(3)
    eq(w:icon("ActionButton1"), "check", "and a miss is still a miss")
    Clean(w)
end)

test("reports: an enemy that goes out of sight during the wait is given the benefit of the doubt", function()
    local w = Bar({ saved = Proven() }, REND)
    local boar = w:addMob("Boar") -- no nameplate: once it is not the target, nothing reports on it
    local wolf = w:addMob("Wolf")
    w:target(boar)
    w:advance(0.3)
    w:cast(REND, { travel = 0.5 })
    w:target(wolf)
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "the wolf is clean")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "nobody was watching when it would have landed, so it is taken to have")
    Clean(w)
end)

test("reports: targeting an enemy and attacking it straight away is still judged", function()
    local w = Simple({ saved = Proven() })
    local wolf = w:addMob("Wolf")
    w:target(wolf)
    w:advance(0.05)
    w:cast(REND)
    w:advance(0.15)
    eq(w:icon("ActionButton1"), "cross", "a hit")

    local fox = w:addMob("Fox")
    w:target(fox)
    w:advance(0.05)
    w:cast(REND, { miss = true })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "a miss")
    Clean(w)
end)

test("reports: a token handed to another enemy is not mistaken for a change on it", function()
    for _, mode in ipairs({ "same", "late" }) do
        local w, ns, boar = Simple({ handover = mode, saved = Proven() })
        local wolf = w:addMob("Wolf")
        w:showPlate(wolf)
        w:advance(0.3)
        w:cast(REND) -- so that targets and nameplates are both known to report in combat
        w:advance(22)
        eq(w:icon("ActionButton1"), "check", "ran out")

        w:cast(REND, SILENT_MISS)
        w:advance(0.2)
        w:target(wolf)
        w:advance(0.2)
        w:target(boar) -- back again: this client announces a change for "target" although nothing changed
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "check", "handover " .. mode .. ": no effect changed on the boar")
        local reports = ns.db.report.reports
        check(reports.sameFrame + reports.handover >= 2, "both handovers were recognised: " .. mode)
        Clean(w)
    end
end)

test("reports, area: only the enemies whose effects changed count as hit", function()
    local w, _, mobs = Pack({ saved = Proven() })
    for i = 1, 3 do
        mobs[i].engaged = true
    end
    w:enterCombat()
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "three enemies without Thunder Clap")

    w:cast(CLAP, { hits = { mobs[1], mobs[2] } })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "two of the three reported a change")
    w:advance(4)
    eq(w:icon("ActionButton1"), "partial", "and the third never did")

    w:cast(CLAP, { hits = { mobs[1], mobs[2], mobs[3] } })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "all three")

    w:cast(CLAP, { miss = true })
    w:advance(4)
    eq(w:icon("ActionButton1"), "cross", "a cast that reaches nobody changes nothing")
    w:advance(27)
    eq(w:icon("ActionButton1"), "check", "all ran out")
    Clean(w)
end)

test("reports, area: a client that reports on your target but not on nameplates", function()
    -- The target is judged by its reports. The enemies only a nameplate shows
    -- are waited for at first. After three casts with nothing ever heard
    -- through a nameplate they are assumed hit, as on any unit nobody reports on.
    local w, ns, mobs = Pack({ auraTokens = { player = true, target = true } })
    for i = 1, 3 do
        mobs[i].engaged = true
    end
    w:enterCombat()
    w:cast(REND)
    w:advance(0.5)
    eq(ns.signals.target.heard > 0, true)
    eq(ns.signals.plate.heard, 0)
    for i = 1, 3 do
        eq(ns.Trusted("plate"), true, "still waited for before cast " .. i)
        w:cast(CLAP, { hits = { mobs[2], mobs[3] } })
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "check", "nobody reported anything, and nobody is assumed hit: cast " .. i)
        w:advance(3)
    end
    eq(ns.Trusted("plate"), false, "three casts with nothing heard through a nameplate")
    eq(ns.Trusted("target"), true, "the target is still judged by what it reports")
    eq(ns.db.learned["Thunder Clap"], nil,
        "and the target's silence is not held against the spell: it may have reached the others unreported")
    check(w:drain():find("The game has not reported any change to the effects on the enemies around your target after",
        1, true),
        "it says so in chat")
    w:cast(CLAP, { hits = { mobs[2], mobs[3] } })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "the target reported nothing, the other two are assumed")
    w:cast(CLAP)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "now the target reported it too")
    Clean(w)
end)

test("reports, buffs: in combat your buff shows once your own effects change", function()
    local w, ns = Bar({ saved = Proven() }, BLOCK, REND)
    Fight(w)
    w:cast(BLOCK)
    w:advance(0.15)
    eq(w:icon("ActionButton1"), "cross", "your effects changed right after the cast")
    w:advance(9)
    eq(w:icon("ActionButton1"), "cross", "9 seconds in")
    w:advance(1.2)
    eq(w:icon("ActionButton1"), "check", "after it ran out")

    w:cast(BLOCK, { miss = true })
    w:advance(0.15)
    eq(w:icon("ActionButton1"), "check", "a cast that leaves nothing on you stays green")
    w:advance(4)
    eq(w:icon("ActionButton1"), "check")
    eq(ns.db.learned["Shield Block"].buffCasts, nil,
        "what is reported about you in a fight is not held for or against a buff spell")
    Clean(w)
end)

test("reports: a spell you told the addon to track is taken to land once reports have shown nothing of it", function()
    local w, ns = Simple({ saved = Proven() })
    w:slash("track heroic strike")
    w:cast(REND) -- the boar is heard from
    w:advance(0.5)
    for i = 1, 2 do
        w:cast(HEROIC)
        w:advance(0.3)
        eq(w:icon("ActionButton2"), "check", "judged by what the boar reports, which is nothing: cast " .. i)
        w:advance(3.5)
    end
    eq(ns.db.learned["Heroic Strike"].casts, 2)
    eq(ns.db.learned["Heroic Strike"].hits, 0)
    w:cast(HEROIC)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross", "reports cannot see what it leaves, and you asked for it to be tracked")
    w:advance(3.5)
    eq(w:icon("ActionButton2"), "cross", "and silence does not take that away")
    check(ns.db.report.casts[#ns.db.report.casts]:find("taken to land on your say-so", 1, true),
        "the report says how it was judged: " .. ns.db.report.casts[#ns.db.report.casts])
    Clean(w)
end)

test("reports: a debuff you told the addon to track is judged by reports from its first cast", function()
    local w, ns = Simple({ saved = Proven() })
    w:slash("track rend")
    w:cast(REND, { miss = true })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "a miss is a miss, although you asked for the spell to be tracked")
    w:advance(3.5)
    eq(w:icon("ActionButton1"), "check")

    for _ = 1, 3 do
        w:cast(REND)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", "and a hit is a hit")
        w:advance(22)
    end
    eq(ns.db.learned.Rend.hits, 3, "three casts were each followed by a change on the boar")

    w:cast(REND, { miss = true })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "a later miss")
    w:advance(3.5)
    eq(w:icon("ActionButton1"), "check")
    check(ns.db.report.casts[1]:find("waited for a report", 1, true), "the report says how the first one was judged: "
        .. ns.db.report.casts[1])
    Clean(w)
end)

test("reports: a debuff you told the addon to track gets through a bad start", function()
    -- Two misses in a row, and reports look as if they cannot see the spell:
    -- it is taken to land for a while. The casts are listened for all the
    -- same, and two that are seen to land put it back to being judged.
    local w, ns = Simple({ saved = Proven() })
    w:slash("track rend")
    w:cast(HEROIC)
    w:advance(0.5)
    w:auraChanged(w.mobs[1]) -- the boar is heard from
    w:advance(3)
    for _ = 1, 2 do
        w:cast(REND, SILENT_MISS)
        w:advance(4)
        eq(w:icon("ActionButton1"), "check")
    end
    w:cast(REND, SILENT_MISS)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "taken to land now, as you asked")
    w:advance(22)
    for _ = 1, 2 do
        w:cast(REND)
        w:advance(22)
    end
    eq(ns.db.learned.Rend.hits, 2)
    eq(ns.db.learned.Rend.casts, 5)
    w:cast(REND)
    w:advance(22)
    w:cast(REND, SILENT_MISS)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "three of six landed where the boar could be heard: a miss is a miss again")
    Clean(w)
end)

test("reports: a tracked spell that leaves nothing stays as you asked, whatever else changes on the enemy", function()
    local w, ns, boar = Simple({ saved = Proven() })
    w:slash("track heroic strike")
    w:cast(REND)
    w:advance(1)
    for _ = 1, 6 do
        w:cast(HEROIC)
        w:advance(3)
    end
    for _ = 1, 3 do
        w:cast(HEROIC)
        w:advance(0.1)
        w:auraChanged(boar) -- something else, at just that moment
        w:advance(3)
    end
    eq(ns.db.learned["Heroic Strike"].hits, 3, "three casts looked as if they left something")
    eq(ns.db.learned["Heroic Strike"].casts, 9, "out of nine")
    w:advance(15)
    eq(w:icon("ActionButton2"), "check", "the last one has run out")
    w:cast(HEROIC)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross", "most of its casts changed nothing, so it is still taken to land as you asked")
    w:advance(3.5)
    eq(w:icon("ActionButton2"), "cross")
    Clean(w)
end)

test("reports: a tracked spell that leaves nothing does not take the credit from a cast waiting for it", function()
    local w, ns = Simple({ saved = Proven() })
    w:slash("track heroic strike")
    w:cast(REND)
    w:advance(22)
    for _ = 1, 2 do
        w:cast(HEROIC) -- reports show nothing of it, so from here on it is taken to land
        w:advance(4)
    end
    w:cast(REND, { travel = 0.2 })
    w:advance(0.1)
    w:cast(HEROIC) -- goes off before the boar has shown the Rend
    w:advance(0.4)
    eq(w:icon("ActionButton1"), "cross", "the change on the boar is the Rend's")
    w:advance(3)
    eq(w:icon("ActionButton1"), "cross")
    eq(ns.db.learned.Rend.hits, 2)
    eq(ns.db.learned["Heroic Strike"].hits, 0, "and is not put down to the spell that is taken to land anyway")
    Clean(w)
end)

test("reports: a spell with no icon does not take the credit from a cast waiting for it either", function()
    -- Heroic Strike has no icon, but is listened for in case it leaves
    -- something after all. That must not cost the Rend its landing.
    local w, ns = Simple({ saved = Proven() })
    w:cast(REND, { travel = 0.2 })
    w:advance(0.1)
    w:cast(HEROIC)
    w:advance(0.4)
    eq(w:icon("ActionButton1"), "cross", "the change on the boar is the Rend's")
    w:advance(3)
    eq(ns.db.learned.Rend.hits, 1)
    eq(ns.db.learned["Heroic Strike"].hits, 0)
    eq(ns.db.learned["Heroic Strike"].casts, 1, "nothing was left over for it")
    Clean(w)
end)

test("reports: a spell set to always show is judged like any other when its effect has been read by name", function()
    local saved = Proven()
    saved.spells = { Rend = { track = true } }
    saved.learned = { Rend = { exact = true, casts = 0, hits = 0, duration = 21 } }
    local w = Simple({ saved = saved })
    w:cast(REND, { miss = true })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "what it leaves is known, so nothing needs to be taken on trust")
    w:advance(3.5)
    eq(w:icon("ActionButton1"), "check")
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("reports, area: on a client known to report nothing, enemies pulled in by the spell are assumed hit", function()
    local quiet = { doubt = { player = BUILD, target = BUILD, softenemy = BUILD, plate = BUILD } }
    local w, ns, mobs = Pack({ auraEvents = false, saved = quiet })
    w:cast(CLAP, { hits = mobs }) -- none of them was in the fight when it was sent
    w:advance(0.05)
    eq(w:icon("ActionButton1"), "check", "nothing to go on yet")
    w:advance(2.5)
    eq(w:icon("ActionButton1"), "cross", "all three are in the fight now and nothing says otherwise")
    eq(ns.Trusted("plate"), false)
    Clean(w)
end)

test("reports, area: a client nothing is known about is given three casts, then everyone in the fight is assumed hit", function()
    local w, ns, mobs = Pack({ auraEvents = false })
    for i = 1, 3 do
        w:cast(CLAP, { hits = mobs })
        w:advance(3.5)
        eq(w:icon("ActionButton1"), "check", "nothing heard, nobody assumed hit: cast " .. i)
    end
    local said = w:drain()
    check(said:find("to the effects on your target or the enemies around your target after", 1, true),
        "one line for both: " .. said)
    w:cast(CLAP, { hits = mobs })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "all three are in the fight and nothing says otherwise")
    Clean(w)
end)

test("reports: a spell that keeps leaving nothing on the enemy loses its icon", function()
    local w, ns = Bar({ saved = Proven() }, BLOODTHIRST, MARK)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "trusted at first: it has a duration in its tooltip")
    w:cast(MARK) -- a real debuff, which lasts the whole scenario: the client is heard reporting it
    w:advance(1)
    w:drain()
    for cast = 1, 3 do
        eq(w:icon("ActionButton1"), "check", "still there before cast " .. cast)
        w:cast(BLOODTHIRST)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "check", "never red: nothing changed on the boar")
        w:advance(3.5)
    end
    eq(ns.db.learned.Bloodthirst.casts, 3)
    eq(ns.db.learned.Bloodthirst.hits, 0)
    eq(w:icon("ActionButton1"), nil, "dropped: its first three casts all left nothing")
    local said = w:drain()
    check(said:find("Bloodthirst lost its icon because 3 of your 3 casts left no effect behind.", 1, true),
        "and it says so, so that the icon does not just go missing: " .. said)
    check(said:find("/se track Bloodthirst", 1, true), "with the way to get it back")
    w:advance(5)
    eq(w:drain(), "", "said once")
    w:slash("list")
    local list = w:drain()
    check(list:find("  |cff999999Bloodthirst|r lost its icon because 3 of your 3 casts left no effect behind.", 1, true),
        "and /se list gives the same reason: " .. list)
    Clean(w)
end)

test("reports: a run of misses does not cost a real status spell its icon", function()
    local w, ns = Bar({ saved = Proven() }, MORTAL)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(MORTAL)
    w:advance(11)
    w:drain()
    for _ = 1, 4 do
        w:cast(MORTAL, SILENT_MISS)
        w:advance(3.5)
    end
    eq(ns.db.learned["Mortal Strike"].casts, 5)
    eq(ns.db.learned["Mortal Strike"].hits, 1)
    eq(w:icon("ActionButton1"), "check", "four misses in a row, and the icon is still there")
    eq(w:drain(), "")
    Clean(w)
end)

test("reports: what the client sent is saved for troubleshooting, and kept over a reload", function()
    local w, ns = Simple()
    w:cast(REND)
    w:advance(1)
    w:cast(REND, { miss = true })
    w:advance(4)
    local report = ns.db.report
    eq(report.addon, ns.VERSION)
    eq(report.client, BUILD)
    check(report.reports.target.hidden >= 1, "changes reported for the target while details were hidden")
    check(report.reports.plate.hidden >= 1, "and for its nameplate")
    eq(report.reports.target.readable, report.reports.target.hidden, "each with a table, not one secret value")
    eq(report.payload[KindsTold() and SHAPE_LISTS or SHAPE_SEALED], 2,
        "what came with them is described, field by field")
    local kinds = report.reports.kinds
    eq(kinds.came, KindsTold() and 2 or 0, "and counted by the kind of change it said it was")
    eq(kinds.unsaid, KindsTold() and 0 or 2, "or as one that did not say")
    eq(kinds.went + kinds.both, 0)
    eq(#report.casts, 2, "one line for each cast")
    check(report.casts[1]:find("Rend (debuff, hidden, waited for a report): changed, 0.00s after the cast", 1, true),
        report.casts[1])
    check(report.casts[2]:find("Rend (debuff, hidden, waited for a report): missed; the game said MISS", 1, true),
        report.casts[2])
    eq(report.verdicts.changed, 1)
    eq(report.verdicts.missed, 1)
    eq(report.verdicts.silent, nil)
    eq(report.spells.Rend.secrecy, 2, "what the client says about hiding Rend's effect")
    eq(report.spells.Rend.why, "tooltip")
    check(report.refusals.GetUnitAuraInstanceIDs ~= nil, "the refusal to count effects is on record")
    eq(report.nameReads.Rend.found, 0)
    check(report.nameReads.Rend.nothing > 0, "asking for Rend by name gave nothing")
    Clean(w)

    w:slash("debug")
    local debug = w:drain()
    check(debug:find("your target: 1, your soft target: 0, nameplates: 1", 1, true),
        "debug counts the reports: " .. debug)
    check(debug:find("put down to an effect of yours running out just then: 0.", 1, true),
        "and those that were only an effect ending: " .. debug)
    check(debug:find(KindsTold() and "an effect arriving 2, one going 0, both 0, not said 0."
        or "an effect arriving 0, one going 0, both 0, not said 2.", 1, true),
        "and what kind of change the game said each was: " .. debug)
    check(debug:find("and not taken for it landing: 0.", 1, true), "and the endings a cast was not credited with: " .. debug)
    check(debug:find("1 left something, 1 left nothing", 1, true), "and the casts judged by them: " .. debug)

    -- The next session starts a report of its own and keeps the old one.
    local saved = w.env.StatusEfficiencyDB
    local w2 = World()
    w2.clock = 5000
    w2:addButton("ActionButton1", 1, REND)
    local ns2 = w2:load(saved)
    local boar = w2:addMob("Boar")
    w2:target(boar)
    w2:advance(0.3)
    w2:cast(REND, { miss = true })
    w2:advance(0.15)
    eq(w2:icon("ActionButton1"), "check", "what was proven last session still holds")
    w2:advance(4)
    local second = ns2.db.report
    check(second ~= report, "a new report")
    eq(#second.casts, 1)
    eq(#second.earlier, 1, "the earlier session is kept")
    eq(second.earlier[1].casts[1], report.casts[1])
    eq(second.earlier[1].earlier, nil, "without nesting")
    Clean(w2)
end)

--------------------------------------------------------------------------------
-- Area spells
--------------------------------------------------------------------------------

test("area: green, yellow and red follow how many enemies have it", function()
    local w, _, mobs = Pack({ combatAuras = "ids" })
    eq(w:icon("ActionButton1"), "check", "before the pull, judged on the target")

    for i = 1, 3 do
        mobs[i].engaged = true
    end
    w:enterCombat()
    w:cast(REND) -- a first debuff, so the client's counts can be believed
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "three enemies without Thunder Clap")

    w:cast(CLAP, { hits = { mobs[1], mobs[2] } })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "partial", "two of three hit")

    w:cast(CLAP, { hits = { mobs[1], mobs[2], mobs[3] } })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "all three hit")

    w:removeAura(mobs[3], "Thunder Clap")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "partial", "one dropped off")
    eq(w:icon("ActionButton2"), "cross", "Rend is still on the target")

    w:advance(31)
    eq(w:icon("ActionButton1"), "check", "all expired")

    w:kill(mobs[2])
    w:kill(mobs[3])
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "only the target left")
    w:kill(mobs[1])
    w:leaveCombat()
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "nobody left")
    Clean(w)
end)

test("area: enemies outside the fight are not counted", function()
    local w, _, mobs = Pack({ combatAuras = "ids" })
    mobs[1].engaged = true
    mobs[2].engaged = true
    w:enterCombat()
    w:advance(0.5)
    w:cast(CLAP, { hits = { mobs[1], mobs[2] } })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "the third kobold is not fighting")
    Clean(w)
end)

test("area, blind: everyone in the fight is assumed hit", function()
    local w, _, mobs = Pack({ combatAuras = "none" })
    for i = 1, 3 do
        mobs[i].engaged = true
    end
    w:enterCombat()
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")
    w:cast(CLAP)
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "cross", "straight away")
    w:advance(29)
    eq(w:icon("ActionButton1"), "cross", "29 seconds in")
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "after the timer")
    Clean(w)
end)

test("area: an opening cast is judged by who shows it", function()
    local w, _, mobs = Pack({ combatAuras = "ids" })
    for i = 1, 3 do
        mobs[i].engaged = true
    end
    w:enterCombat()
    w:advance(0.5)
    w:cast(CLAP, { hits = { mobs[1], mobs[2] } })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "two of them changed, and nobody is assumed hit")
    w:advance(2.5)
    eq(w:icon("ActionButton1"), "partial", "the third kobold never showed it")
    Clean(w)
end)

test("area, blind: a pull from out of combat catches the enemies that join", function()
    local w, _, mobs = Pack({ combatAuras = "none" })
    eq(w:icon("ActionButton1"), "check")
    w:cast(CLAP, { hits = { mobs[1], mobs[2], mobs[3] } })
    w:advance(2.5)
    eq(w:icon("ActionButton1"), "cross", "once the cast has been judged")
    Clean(w)
end)

test("area: a targeted debuff next to an area one is judged separately", function()
    local w, _, mobs = Pack({ combatAuras = "ids" })
    for i = 1, 3 do
        mobs[i].engaged = true
    end
    w:enterCombat()
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross", "Rend on the target")
    eq(w:icon("ActionButton1"), "check", "Thunder Clap on nobody")
    w:target(mobs[2])
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check", "Rend on the next kobold")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Learning
--------------------------------------------------------------------------------

test("an unknown area spell earns an icon once it keeps leaving debuffs", function()
    local w = World({ combatAuras = "ids" })
    w:addButton("ActionButton1", 1, STOMP)
    local ns = w:load()
    local mobs = {}
    for i = 1, 2 do
        mobs[i] = w:addMob("Kobold " .. i)
        w:showPlate(mobs[i])
        mobs[i].engaged = true
    end
    w:target(mobs[1])
    w:enterCombat()
    w:applyAura(mobs[1], "Deep Wounds", 600) -- some other debuff of yours, from a proc
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "not known as a status spell yet")

    for _ = 1, 5 do
        w:cast(STOMP)
        w:advance(8)
    end
    eq(w:icon("ActionButton1"), nil, "five casts are not enough")
    w:cast(STOMP)
    w:advance(8)
    eq(ns.db.learned["Ground Stomp"].hits, 6, "hits recorded")
    eq(w:icon("ActionButton1"), "check", "tracked after six")

    w:cast(STOMP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "and judged like any area spell")
    Clean(w)
end)

test("a spell whose tooltip misleads loses its icon", function()
    local w = World({ combatAuras = "ids" })
    w:addButton("ActionButton1", 1, BLOODTHIRST)
    w:addButton("ActionButton2", 2, MARK)
    local ns = w:load()
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "trusted at first: it has a duration in its tooltip")
    w:cast(MARK) -- a real debuff, so the client's counts can be believed
    w:advance(1)
    for _ = 1, 2 do
        w:cast(BLOODTHIRST)
        w:advance(3.5)
    end
    eq(w:icon("ActionButton1"), "check", "two empty casts are not enough")
    w:cast(BLOODTHIRST)
    w:advance(3.5)
    eq(ns.db.learned.Bloodthirst.casts, 3)
    eq(w:icon("ActionButton1"), nil, "dropped after three that left nothing")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Times in a tooltip that are not how long an effect lasts
--------------------------------------------------------------------------------

local VICTORY = 402927
local VICTORY_TEXT = "Instantly attack the target causing 180 damage and healing you for 10% of your maximum "
    .. "health. Can only be used within 20 sec after you kill an enemy that yields experience or honor."

test("a skill whose tooltip only says how soon it has to be used gets no icon", function()
    local w = World()
    w:addSpell(VICTORY, { name = "Victory Rush", harmful = true, description = VICTORY_TEXT })
    w:addButton("ActionButton1", 1, VICTORY)
    w:addButton("ActionButton2", 2, REND)
    local ns = w:load(Proven())
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "20 sec is how long it can be used for, not how long anything lasts")
    eq(w:icon("ActionButton2"), "check", "the skill next to it, which does leave an effect, has its icon")
    w:drain()
    local info = ns.Spells:Get(VICTORY, ns.Now())
    eq(info.tooltipDuration, nil)
    eq(info.tooltipPassed, "can only be used within 20 sec", "what was passed over, and why, is kept")

    -- It is listened for like any skill without an icon, and nothing is said.
    w:cast(REND)
    w:advance(1)
    for _ = 1, 4 do
        w:cast(VICTORY)
        w:advance(2)
        eq(w:icon("ActionButton1"), nil)
    end
    eq(ns.db.learned["Victory Rush"].casts, 4)
    eq(ns.db.learned["Victory Rush"].hits, 0)
    eq(w:drain(), "", "it never had an icon to lose")
    local noted = ns.db.report.spells
    eq(noted["Victory Rush"].why, "none", "the saved report says it was not taken for a status skill")
    eq(noted["Victory Rush"].passed, "can only be used within 20 sec", "and which words made the difference")
    eq(noted["Victory Rush"].lasts, nil)
    eq(noted.Rend.lasts, "causing 147 damage over 21 sec", "as it says where a length was read from")
    eq(noted.Rend.passed, nil)
    Clean(w)
end)

test("a skill whose casts were already seen to leave nothing has no icon after an update", function()
    -- Saved by a version that still gave it an icon: four casts, and nothing
    -- followed any of them. Its tooltip here would still fool the reader.
    local saved = Proven()
    saved.learned = { ["Victory Rush"] = { casts = 4, hits = 0 } }
    local w = World()
    w:addSpell(VICTORY, {
        name = "Victory Rush", harmful = true,
        description = "Instantly attack the target. Your victory is yours to claim for 20 sec.",
    })
    w:addButton("ActionButton1", 1, VICTORY)
    local ns = w:load(saved)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    eq(ns.Spells:Get(VICTORY, ns.Now()).tooltipDuration, 20, "this wording reads like an effect")
    eq(w:icon("ActionButton1"), nil, "but four casts that left nothing say otherwise, from the first moment")
    check(w:drain():find("Victory Rush lost its icon because 4 of your 4 casts left no effect behind.", 1, true),
        "and that is said once, since the icon was there before")
    Clean(w)
end)

test("tooltip times are read by the words around them", function()
    local w, ns = Bar(nil, REND)
    local Parse = ns.Spells.ParseDuration
    local lengths = {
        -- What is on a warrior's bars.
        { "Wounds the target causing them to bleed for 147 damage over 21 sec.", 21 },
        { "Charge an enemy, generate 9 rage, and stun it for 1 sec. Cannot be used in combat.", 1 },
        { "Maims the enemy, causing 18 damage and slowing the enemy's movement by 40% for 15 sec.", 15 },
        { "Sunders the target's armor, reducing it by 180 per Sunder Armor and causes a high amount of threat. "
            .. "Can be applied up to 5 times. Lasts 30 sec.", 30 },
        { "The warrior shouts, increasing the melee attack power of all party members within 20 yards by 55. "
            .. "Lasts 2 min.", 120 },
        { "Blasts nearby enemies increasing the time between their attacks by 10% for 30 sec and doing 23 damage "
            .. "to them. Will affect up to 4 targets.", 30 },
        { "Generates 10 rage at the cost of health, and then generates an additional 10 rage over 10 sec. The "
            .. "warrior is considered in combat for the duration.", 10 },
        { "Instantly counterattack any enemy that strikes you in melee for 15 sec. Melee attacks made from "
            .. "behind cannot be counterattacked. A maximum of 30 attacks will cause retaliation.", 15 },
        { "A mocking attack that causes 23 damage, a moderate amount of threat and forces the target to focus "
            .. "attacks on you for 6 sec.", 6 },
        { "The warrior shouts, causing up to 5 enemies within 10 yards to cower in fear. The targeted enemy "
            .. "will be unable to move while cowering. Lasts 8 sec.", 8 },
        -- Other ways of saying how long.
        { "Causes 12 damage every 3 sec for 15 sec.", 15 },
        { "Strikes fear into the target, causing it to flee for up to 20 sec.", 20 },
        { "Increases your attack speed for the next 15 sec.", 15 },
        { "Slows the target by 50%. Lasts 12s.", 12 },
        { "Marks the target. The mark has a duration of 5 min.", 300 },
        { "Poisons the enemy for 1.5 sec.", 1.5 },
        -- A time that might be something else, and is as likely an effect of that length.
        { "Plants a charge on the target that goes off after 4 sec.", 4 },
        { "Blasts the target. If it dies within 5 sec, you gain a Soul Shard.", 5 },
        { "Charges an enemy, immobilizing it and interrupting any spell being cast for 4 sec.", 4 },
        -- A length next to a time that is something else: the length is what counts.
        { "Causes the target to bleed for 60 damage over 12 sec. Can only be used within 6 sec after a dodge.", 12 },
        { "Deals 40 damage and slows the target for 8 sec. 1 min cooldown.", 8 },
        { "Burns the enemy for 30 damage every 2 sec. Lasts 10 sec, or 20 sec after a critical strike.", 20 },
    }
    for i = 1, #lengths do
        eq(Parse(lengths[i][1]), lengths[i][2], lengths[i][1])
    end

    local others = {
        { VICTORY_TEXT, "can only be used within 20 sec" },
        { "Overpowers the enemy, causing weapon damage. Usable for 5 sec after the target dodges.",
            "weapon damage. usable for 5 sec" },
        { "Strikes the target. Can be used for up to 6 sec after you parry.", "can be used for up to 6 sec" },
        { "Pummel the target for 20 damage. It also interrupts spellcasting and prevents any spell in that school "
            .. "from being cast for 4 sec.", "school from being cast for 4 sec" },
        { "Deals 30 damage. This attack can be used once every 6 sec.", "can be used once every 6 sec" },
        { "Reduces the remaining cooldown of your shouts by 30 sec.", "cooldown of your shouts by 30 sec" },
        { "Reduces the remaining cooldown of your shouts by up to 30 sec.", "of your shouts by up to 30 sec" },
        { "Strikes for 50 damage. Has a 30 sec cooldown.", "strikes for 50 damage. has a 30 sec cooldown" },
        { "Deals 100 damage. 2 sec cast.", "deals 100 damage. 2 sec cast" },
        { "Strikes for 50 damage. This skill has a cooldown of 1 min.", "skill has a cooldown of 1 min" },
        { "Heals you for 20% of all damage taken in the last 5 sec.", "damage taken in the last 5 sec" },
        { "Your next spell with a casting time of less than 10 sec becomes instant.",
            "a casting time of less than 10 sec" },
        { "Strikes hard. Only usable within the next 4 sec after a parry.", "only usable within the next 4 sec" },
        { "Strikes hard. Usable only within 8 sec of a kill.", "hard. usable only within 8 sec" },
        { "Restores 5 mana per 5 sec.", "restores 5 mana per 5 sec" },
    }
    for i = 1, #others do
        local length, read, passed = Parse(others[i][1])
        eq(length, nil, others[i][1])
        eq(read, nil, others[i][1])
        eq(passed, others[i][2], others[i][1])
    end

    -- Words that only happen to end like one of the telling ones change nothing.
    eq(Parse("Thereafter 5 sec of silence follow."), 5)
    eq(Parse("Stuns all enemies nearby 4 sec."), 4)
    -- Only English words are read this way. Elsewhere every time still counts.
    eq(Parse("Kann nur innerhalb von 20 Sek. nach dem Sieg benutzt werden."), 20)
    eq(Parse("Inflige 147 points de dégâts en 21 s."), 21)
    -- The words kept for the report are cut by bytes, and never begin with half a character.
    local _, read = Parse("目标受到流血效果的影响，在21秒内受到伤害。")
    check(read and not read:find("^[\128-\191]"), "begins with a whole character: " .. tostring(read))
    check(read:find("21秒", 1, true), "and still holds the time: " .. read)
    Clean(w)
end)

test("blind casts teach nothing, so nothing is unlearned by mistake", function()
    local w, ns = Simple({ combatAuras = "none" })
    for _ = 1, 6 do
        w:cast(REND, SILENT_MISS)
        w:advance(3)
    end
    eq(ns.db.learned.Rend, nil, "no evidence recorded")
    eq(w:icon("ActionButton1"), "cross", "still tracked, still assumed")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Buffs on you
--------------------------------------------------------------------------------

test("buffs: a spell that only affects you shows whether you have its buff", function()
    local w, ns = Bar(nil, BLOCK)
    eq(w:icon("ActionButton1"), "check", "no buff yet, and no target needed")
    w:cast(BLOCK)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the buff is up")
    eq(ns.db.learned["Shield Block"].buff, true, "learned that the buff carries the spell's name")
    eq(ns.db.learned["Shield Block"].duration, 10, "learned duration")
    w:advance(9)
    eq(w:icon("ActionButton1"), "cross", "9 seconds in")
    w:advance(1.2)
    eq(w:icon("ActionButton1"), "check", "after it ran out")

    w:cast(BLOCK)
    w:advance(3)
    w:removeAura(w.player, "Shield Block")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "after it was removed early")
    Clean(w)
end)

test("buffs: a buff you already had when the addon loaded is seen straight away", function()
    local w = World()
    w:applyBuff("Shield Block", 10)
    w:addButton("ActionButton1", 1, BLOCK)
    w:load()
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("buffs: the enemy you have targeted makes no difference", function()
    local w = Bar(nil, BLOCK, REND)
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(w:icon("ActionButton2"), "check")
    w:cast(BLOCK)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "your buff")
    eq(w:icon("ActionButton2"), "check", "the boar's debuff is another matter")
    w:target(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "still yours with nothing targeted")
    eq(w:icon("ActionButton2"), nil)
    Clean(w)
end)

test("buffs: one with no timer is learned on sight and followed until it is replaced", function()
    local w, ns = Bar(nil, HAWK, MONKEY)
    eq(w:icon("ActionButton1"), nil, "nothing says it leaves a buff yet")
    w:cast(HAWK)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "seen on you, so it is a buff")
    eq(w:icon("ActionButton2"), nil, "the other aspect is still unknown")
    eq(ns.db.learned["Aspect of the Hawk"].duration, 3600, "no timer")
    w:advance(600, 0.25)
    eq(w:icon("ActionButton1"), "cross", "ten minutes later")
    w:cast(MONKEY)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "replaced")
    eq(w:icon("ActionButton2"), "cross")
    Clean(w)
end)

test("buffs: a spell that switches its own buff off is followed both ways", function()
    local w = Bar(nil, PROWL)
    w:cast(PROWL)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "on")
    w:cast(PROWL)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "off again, without waiting to see whether the cast lands")
    w:cast(PROWL)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "and on")
    Clean(w)
end)

test("buffs: a spell the client says nothing about is recognised once its buff is seen on you", function()
    local w, ns = Bar(nil, COMMAND)
    eq(w:icon("ActionButton1"), nil, "no target, and nothing says where its effect lands")
    w:cast(COMMAND)
    w:advance(0.6)
    eq(w:icon("ActionButton1"), "cross", "its buff turned up on you, and was looked for right after the cast")
    eq(ns.db.learned["Commanding Shout"].buff, true)
    w:advance(118, 0.25)
    eq(w:icon("ActionButton1"), "cross", "still up shortly before the two minutes are over")
    w:advance(2, 0.25)
    eq(w:icon("ActionButton1"), "check", "and gone once they are")
    w:cast(COMMAND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "from then on it is known")
    Clean(w)
end)

test("buffs: a buff that turns up late, or was already there, is still learned from", function()
    local w, ns = Bar(nil, COMMAND, HAWK)
    w:cast(COMMAND, { travel = 1 })
    w:advance(0.6)
    eq(w:icon("ActionButton1"), nil, "nothing on you yet")
    w:advance(2.5)
    eq(w:icon("ActionButton1"), "cross", "found on a later look")

    -- Cast before the addon was watching: no cast to go by at all.
    w:applyBuff("Aspect of the Hawk", 0)
    w:advance(2.5)
    eq(w:icon("ActionButton2"), "cross", "seen on you without a cast")
    eq(ns.db.learned["Aspect of the Hawk"].buff, true)
    Clean(w)
end)

test("buffs: an attack that leaves its effect on you is judged on you once that has been seen", function()
    local w, ns = Bar({ combatAuras = "none" }, RAMPAGE)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "taken for a debuff at first: it is cast on enemies")
    w:cast(RAMPAGE)
    w:advance(2)
    w:kill(boar)
    w:leaveCombat()
    w:advance(0.5)
    eq(ns.db.learned.Rampage.buff, true, "its buff was read off you once the fight was over")
    eq(w:icon("ActionButton1"), "cross", "so it is judged on you, with no enemy left to judge")
    w:advance(10)
    eq(w:icon("ActionButton1"), "check", "and goes green when the buff ends")

    local wolf = w:addMob("Wolf")
    w:target(wolf)
    w:advance(0.3)
    w:cast(RAMPAGE)
    w:advance(1)
    w:target(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "in the next fight it is followed as a buff from the cast on")
    Clean(w)
end)

test("buffs: another player's buff counts when it is one you carry only once, and not when it is each caster's own", function()
    local w, ns = Bar(nil, FORT, RENEW)
    w:applyBuff("Fortitude", 3600, false) -- from a passing priest, who has a talent for it
    w:applyBuff("Renew", 15, false) -- and their healing over time, which yours would add to
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "their Fortitude does what yours would")
    eq(w:icon("ActionButton2"), "check", "their Renew is theirs, and yours is still worth casting")
    eq(ns.db.learned.Fortitude.buff, true, "the buff carries the spell's name, whoever cast it")
    eq(ns.db.learned.Fortitude.duration, nil, "how long theirs lasts says nothing of yours")
    eq(ns.db.learned.Renew, nil, "and nothing is learned from an effect that does not count")
    w:cast(RENEW)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross", "your own")
    w:cast(FORT)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    eq(ns.db.learned.Fortitude.duration, 1800, "yours is what its length is learned from")
    Clean(w)
end)

test("buffs: a spell you can cast on others is judged on the friend you have targeted", function()
    local w = Bar(nil, FORT, BLOCK)
    local guard = w:addMob("Guard", { hostile = false })
    w:cast(FORT)
    w:cast(BLOCK)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "on you")
    eq(w:icon("ActionButton2"), "cross")

    w:target(guard)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the guard does not have it")
    eq(w:icon("ActionButton2"), "cross", "a spell that only affects you is still judged on you")

    w:cast(FORT)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "now the guard has it too")
    eq(#guard.auras, 1, "it landed on the guard")

    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "with an enemy targeted it would land on you, and you have it")
    w:removeAura(w.player, "Fortitude")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "yours is gone")
    w:target(guard)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the guard still has it")
    w:target(w.player)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "targeting yourself")
    w:kill(guard)
    w:target(guard)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "a dead friend cannot take it, so it is judged on you")
    Clean(w)
end)

test("buffs, ids: in combat a buff is followed by its instance id", function()
    local w = Bar({ combatAuras = "ids" }, BLOCK, REND)
    w:applyBuff("Well Fed", 3600) -- a buff of yours, so the client's counts can be believed
    Fight(w)
    w.spells[BLOCK].effect.duration = 14 -- a talent made it longer than the tooltip says
    w:cast(BLOCK)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "right after the cast")
    w:advance(12)
    eq(w:icon("ActionButton1"), "cross", "past its tooltip duration and still there")
    w:advance(2)
    eq(w:icon("ActionButton1"), "check", "gone")

    w:cast(BLOCK)
    w:advance(3)
    w:removeAura(w.player, "Shield Block")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "removed early")
    Clean(w)
end)

test("buffs, ids: with no buff of yours seen yet this fight, a cast that leaves nothing is not held against the spell", function()
    local w, ns = Bar({ combatAuras = "ids" }, BLOCK, REND)
    Fight(w)
    w:cast(BLOCK, { miss = true })
    w:advance(3)
    eq(w:icon("ActionButton1"), "check", "nothing changed on you, so nothing is shown")
    eq(ns.db.learned["Shield Block"], nil, "and not counted as evidence: no buffs could be the client hiding them")
    w:cast(BLOCK)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "one that does leave its buff shows")
    Clean(w)
end)

test("buffs, ids: a buff named differently from its spell is followed, and an empty cast is noticed", function()
    local w, ns = Bar({ combatAuras = "ids" }, WARD, REND)
    eq(w:icon("ActionButton1"), "check", "tracked from the start: it only affects you and its tooltip has a duration")
    Fight(w)
    w:cast(WARD)
    w:advance(5)
    eq(w:icon("ActionButton1"), "cross")
    w:removeAura(w.player, "Stoneskin") -- the shield was used up
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "used up")

    w:cast(WARD, { miss = true })
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "check", "nothing changed on you, so nothing is assumed")
    w:advance(3.3)
    eq(w:icon("ActionButton1"), "check", "and nothing turned up")

    w:cast(WARD)
    w:advance(25)
    eq(w:icon("ActionButton1"), "cross", "25 seconds in")
    w:advance(6)
    eq(w:icon("ActionButton1"), "check", "expired")
    eq(ns.db.learned["Stone Ward"].buffCasts, 2, "casts that could be judged")
    eq(ns.db.learned["Stone Ward"].buffHits, 1)
    Clean(w)
end)

test("buffs, count: a new buff, an early loss and an empty cast are told from the count", function()
    local w, ns = Bar({ combatAuras = "count" }, WARD, REND)
    Fight(w)
    w:cast(WARD)
    w:advance(5)
    eq(w:icon("ActionButton1"), "cross")
    w:removeAura(w.player, "Stoneskin")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "one buff fewer than the books say")

    w:cast(WARD)
    w:advance(3)
    eq(w:icon("ActionButton1"), "cross")
    eq(ns.db.learned["Stone Ward"].buffHits, 1, "the count went up, so the cast landed")
    w:advance(28)
    eq(w:icon("ActionButton1"), "check", "its timer ran out")

    w:cast(WARD, { miss = true })
    w:advance(3.5)
    eq(w:icon("ActionButton1"), "check", "the count did not move")
    eq(ns.db.learned["Stone Ward"].buffCasts, 2)
    Clean(w)
end)

test("buffs: dying clears what you were assumed to have", function()
    local w = Bar({ combatAuras = "none" }, FORT, REND)
    Fight(w)
    w:cast(FORT)
    w:advance(1)
    eq(w:icon("ActionButton1"), "cross", "assumed for half an hour")
    w:die()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "gone with you")
    Clean(w)
end)

test("buffs, blind: in combat the spell's own duration is used", function()
    local w = Bar({ combatAuras = "none" }, BLOCK, REND)
    Fight(w)
    w:cast(BLOCK)
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "cross", "right after the cast")
    w:advance(9)
    eq(w:icon("ActionButton1"), "cross", "9 seconds in")
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "after the timer ran out")
    Clean(w)
end)

test("buffs, blind: one you had before the fight keeps its real end time", function()
    local w = Bar({ combatAuras = "none" }, FORT, REND)
    w:cast(FORT)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    Fight(w)
    w:advance(30)
    eq(w:icon("ActionButton1"), "cross", "still there half a minute into the fight")
    Clean(w)
end)

test("buffs: one the client still shows by name in combat is read exactly", function()
    local w, ns = Bar({ combatAuras = "none", byName = { ["Shield Block"] = true } }, BLOCK, REND)
    Fight(w)
    w:cast(BLOCK)
    w:advance(3)
    eq(w:icon("ActionButton1"), "cross")
    eq(ns.db.learned["Shield Block"].buff, true)
    w:removeAura(w.player, "Shield Block")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "seen dropping off by name")

    w:cast(BLOCK, { miss = true })
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "check", "an empty cast leaves it green")
    w:advance(2.4)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("buffs: a client that hides your buffs but not enemy debuffs is handled one kind at a time", function()
    local w = Bar({ combatAuras = "ids", combatBuffs = "empty" }, BLOCK, REND)
    w:applyBuff("Well Fed", 3600)
    local boar = Fight(w)
    w:cast(BLOCK)
    w:advance(5)
    eq(w:icon("ActionButton1"), "cross", "the empty answer about you is not believed")
    eq(w:icon("ActionButton2"), "cross")
    w:removeAura(boar, "Rend")
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check", "while the enemy's debuffs are still followed by id")
    w:advance(5.5)
    eq(w:icon("ActionButton1"), "check", "your buff ran on its timer")
    Clean(w)
end)

test("buffs: a helpful spell whose tooltip misleads loses its icon", function()
    local w, ns = Bar(nil, MEND)
    w:applyBuff("Well Fed", 3600) -- a buff of yours that no spell on the bars explains
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "trusted at first: it has a duration in its tooltip")
    for _ = 1, 2 do
        w:cast(MEND)
        w:advance(3)
    end
    eq(w:icon("ActionButton1"), "check", "two empty casts are not enough")
    w:drain()
    w:cast(MEND)
    w:advance(3)
    eq(ns.db.learned["Mending Touch"].buffCasts, 3)
    eq(ns.db.learned["Mending Touch"].buffHits, 0)
    eq(w:icon("ActionButton1"), nil, "dropped after three that left nothing")
    check(w:drain():find("Mending Touch lost its icon because 3 of your 3 casts left no effect behind.", 1, true),
        "and it says so")
    Clean(w)
end)

test("buffs: what an earlier version learned about a spell as a debuff does not count against its buff", function()
    -- Before buffs were followed, every cast of a buff spell with an enemy
    -- targeted went down as "left no debuff".
    local w = World()
    w:addButton("ActionButton1", 1, WARD)
    w:load({ learned = { ["Stone Ward"] = { casts = 12, hits = 0 } } })
    eq(w:icon("ActionButton1"), "check", "still gets its icon")
    w:cast(WARD)
    w:advance(1)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("buffs: one buff the client keeps secret even out of combat does not hide the others", function()
    local w, ns = Bar({ alwaysSecret = { ["Sealed Blessing"] = true } }, BLOCK, MEND)
    w:applyBuff("Sealed Blessing", 3600)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    w:cast(BLOCK)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "read by name all the same")
    eq(ns.db.learned["Shield Block"].buff, true)
    w:removeAura(w.player, "Shield Block")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")

    -- With part of the list unreadable, a cast that adds nothing is not held
    -- against the spell: the secret buff could be its doing.
    for _ = 1, 5 do
        w:cast(MEND)
        w:advance(3)
    end
    eq(ns.db.learned["Mending Touch"], nil, "no evidence recorded")
    eq(w:icon("ActionButton2"), "check", "and nothing is assumed either: your effects did not change")
    Clean(w)
end)

test("buffs: secret answers and hidden identity in combat do not break anything", function()
    local w = Bar({ combatAuras = "count", secretFlags = true, combatIdentity = false }, FORT, BLOCK, REND)
    local guard = w:addMob("Guard", { hostile = false })
    w:showPlate(guard)
    w:applyBuff("Well Fed", 3600)
    local boar = Fight(w)
    w:cast(BLOCK)
    w:advance(1)
    eq(w:icon("ActionButton2"), "cross")
    w:target(guard)
    w:advance(0.5)
    w:cast(FORT)
    w:advance(1)
    w:target(w.player)
    w:advance(0.5)
    w:target(boar)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross", "still followed after all that")
    w:kill(boar)
    w:leaveCombat()
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross", "and read outright once the fight is over")
    w:advance(9)
    eq(w:icon("ActionButton2"), "check")
    Clean(w)
end)

test("buffs: a client that cannot say which spells only affect you still learns them", function()
    local w, ns = Bar({ noSelfBuffAPI = true }, BLOCK)
    eq(w:icon("ActionButton1"), nil, "nothing to go on yet")
    w:cast(BLOCK)
    w:advance(2.5)
    eq(w:icon("ActionButton1"), "cross", "seen on you")
    eq(ns.db.learned["Shield Block"].buff, true)
    Clean(w)
end)

test("/se buff and /se debuff say where a spell's effect lands", function()
    local w, ns = Bar(nil, COMMAND)
    eq(w:icon("ActionButton1"), nil)
    w:drain()
    w:slash("track commanding")
    check(w:drain():find("Commanding Shout is now on Always, so it has an icon. The icon checks every enemy in the "
        .. "fight for its debuff. If Commanding Shout gives you a buff instead, type /se buff Commanding Shout.", 1, true),
        "/se track says how it will be judged")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "a debuff with no enemy around")

    w:slash("buff commanding")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "judged on you from now on")
    eq(ns.db.spells["Commanding Shout"].kind, "buff")
    w:cast(COMMAND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    w:slash("list")
    local list = w:drain()
    check(list:find("Commanding Shout|r gives you a buff that lasts 2 minutes. You chose Always, so it has an icon.",
        1, true),
        "the list says so: " .. list)

    w:slash("debuff commanding shout")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "a debuff again, and no enemy around")
    eq(ns.db.spells["Commanding Shout"].kind, "debuff")

    w:slash("aoe commanding")
    w:slash("buff commanding")
    w:drain()
    w:slash("single commanding")
    check(w:drain():find("The effect of Commanding Shout is treated as a buff, so this changes nothing for now.", 1, true),
        "/se single on a buff says it changes nothing")

    w:slash("auto commanding")
    w:advance(2.5)
    eq(ns.db.spells["Commanding Shout"], nil)
    eq(w:icon("ActionButton1"), "cross", "automatic again, and its buff is still on you to be seen")
    Clean(w)
end)

test("a saved choice of kind that makes no sense is ignored", function()
    local w = World()
    w:addButton("ActionButton1", 1, BLOCK)
    w:load({ spells = { ["Shield Block"] = { kind = "sideways" } } })
    eq(w:icon("ActionButton1"), "check", "still a buff on you")
    w:cast(BLOCK)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- What the client hides
--------------------------------------------------------------------------------

test("hidden enemy identity: nameplates keep enemies apart", function()
    local w, _, boar = Simple({ combatAuras = "ids", combatIdentity = false })
    local wolf = w:addMob("Wolf")
    w:showPlate(wolf)
    w:advance(0.3)
    w:cast(REND)
    w:advance(1)
    eq(w:icon("ActionButton1"), "cross", "boar")
    w:target(wolf)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "wolf")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "back on the boar")
    Clean(w)
end)

test("hidden enemy identity with no nameplates: no errors, target-scoped state", function()
    local w = World({ combatAuras = "none", combatIdentity = false })
    w:addButton("ActionButton1", 1, REND)
    w:load()
    local boar = w:addMob("Boar")
    local wolf = w:addMob("Wolf")
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    w:advance(1)
    eq(w:icon("ActionButton1"), "cross", "boar")
    w:target(wolf)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "wolf")
    Clean(w)
end)

test("a nameplate reused for another enemy does not inherit the old one's state", function()
    local w, _, boar = Simple({ combatAuras = "none", combatIdentity = false })
    w:cast(REND)
    w:advance(1)
    eq(w:icon("ActionButton1"), "cross")
    local wolf = w:addMob("Wolf")
    w:hidePlate(boar)
    w:showPlate(wolf) -- gets the nameplate the boar just gave up
    eq(wolf.plate, "nameplate1")
    w:target(wolf)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the wolf took over the boar's nameplate")
    Clean(w)
end)

test("secret yes/no answers in combat do not break anything", function()
    local w = Simple({ combatAuras = "ids", secretFlags = true })
    w:cast(REND)
    w:advance(1)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(21)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("secret answers with hidden identity and no aura access", function()
    local w, _, boar = Simple({ combatAuras = "none", secretFlags = true, combatIdentity = false })
    w:cast(REND)
    w:advance(1)
    eq(w:icon("ActionButton1"), "cross")
    w:kill(boar)
    w:leaveCombat()
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil)
    Clean(w)
end)

test("an older client without secret values reads everything directly", function()
    local w, ns, boar = Simple({ secrets = false })
    eq(ns.hasSecretValues, false)
    w:cast(REND)
    w:advance(1)
    eq(w:icon("ActionButton1"), "cross")
    w:removeAura(boar, "Rend")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("a client without C_Secrets falls back to the combat flag", function()
    local w = Simple({ noCSecrets = true, combatAuras = "none" })
    w:cast(REND)
    w:advance(1)
    eq(w:icon("ActionButton1"), "cross")
    eq(w.ns.AurasSecret(), true)
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Casting details
--------------------------------------------------------------------------------

test("a cast that fails leaves nothing behind", function()
    local w = Simple({ combatAuras = "none" })
    w:cast(REND, { fail = true })
    w:advance(1)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("a cast with a cast time is judged from when it was sent", function()
    local w, ns = Simple({ combatAuras = "ids" })
    w:cast(REND, { castTime = 2 })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(3)
    eq(ns.db.learned.Rend.hits, 1)
    Clean(w)
end)

test("a success with no sent event is judged by what the enemy shows afterwards", function()
    local w, ns = Simple({ combatAuras = "ids" })
    w:cast(REND, { noSent = true })
    w:advance(3)
    eq(w:icon("ActionButton1"), "cross")
    eq(ns.db.learned.Rend.hits, 1, "its effects changed right after the cast")
    Clean(w)
end)

test("a success with no sent event and no reports is not judged", function()
    local w, ns = Simple({ combatAuras = "ids", auraEvents = false })
    w:cast(REND, { noSent = true })
    w:advance(3)
    eq(w:icon("ActionButton1"), "check", "nothing to go on, and nothing is assumed while reports may still come")
    eq(ns.db.learned.Rend, nil, "no before-picture, so no evidence")
    Clean(w)
end)

test("a success with no sent event on a client known not to report is assumed, not judged", function()
    local quiet = { doubt = { player = BUILD, target = BUILD, softenemy = BUILD, plate = BUILD } }
    local w, ns = Simple({ combatAuras = "ids", auraEvents = false, saved = quiet })
    w:cast(REND, { noSent = true })
    w:advance(3)
    eq(w:icon("ActionButton1"), "cross")
    eq(ns.db.learned.Rend, nil, "no before-picture, so no evidence")
    Clean(w)
end)

test("a spell that is not on the bars is ignored", function()
    local w, ns = Simple({ combatAuras = "ids" })
    w:cast(MORTAL)
    w:advance(3)
    eq(ns.db.learned["Mortal Strike"], nil)
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Bars
--------------------------------------------------------------------------------

test("macros that cast a status spell get the icon", function()
    for _, style in ipairs({ "index", "spell" }) do
        local w = World({ macroStyle = style })
        w:addButton("ActionButton1", 1, REND, "macro")
        w:load()
        local boar = w:addMob("Boar")
        w:target(boar)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "check", "macro style " .. style)
        Clean(w)
    end
end)

test("a talent that swaps the spell is followed on both sides", function()
    for _, castAs in ipairs({ WITHER, CORRUPTION }) do
        local w = World({ combatAuras = "none" })
        w:addButton("ActionButton1", 1, CORRUPTION)
        w:load()
        local boar = w:addMob("Boar")
        w:target(boar)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "check")
        w.spells[castAs].effect = { name = "Wither", duration = 18 }
        w.spells[castAs].harmful = true
        w:cast(castAs)
        w:advance(1)
        eq(w:icon("ActionButton1"), "cross", "cast reported as spell " .. castAs)
        Clean(w)
    end
end)

test("moving spells around the bar moves the icon", function()
    local w = Simple()
    eq(w:icon("ActionButton1"), "check")
    w:addButton("ActionButton1", 1, HEROIC)
    w:addButton("ActionButton2", 2, REND)
    w:fire("ACTIONBAR_SLOT_CHANGED", 1)
    w:fire("ACTIONBAR_SLOT_CHANGED", 2)
    w:advance(0.6)
    eq(w:icon("ActionButton1"), nil)
    eq(w:icon("ActionButton2"), "check")
    Clean(w)
end)

test("a hidden bar gets no icon work", function()
    local w = Simple()
    w.env.ActionButton1:Hide()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil)
    w.env.ActionButton1:Show()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("spell text that arrives late is picked up", function()
    local w = World()
    w.spells[REND].unloaded = true
    w.spells[REND].textPending = 2
    w:addButton("ActionButton1", 1, REND)
    w:load()
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(6)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("bar addon buttons are found too", function()
    local w = World()
    local button = w.env.CreateFrame("CheckButton", "BT4Button7", nil)
    button.width = 36
    button._state_action = 7
    w.actions[7] = { kind = "spell", id = REND }
    w:load()
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("BT4Button7"), "check")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Slash commands and settings
--------------------------------------------------------------------------------

test("/se track, ignore and auto", function()
    local w, ns = Simple({ combatAuras = "ids" })
    w:slash("ignore rend")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "ignored")
    w:slash("auto Rend")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "automatic again")
    w:cast(REND) -- the fight is on, and the boar has shown an effect of yours
    w:advance(22)

    w:slash("track heroic")
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "check", "forced on, matched by the start of its name")
    for _ = 1, 2 do
        w:cast(HEROIC)
        w:advance(5)
        eq(w:icon("ActionButton2"), "check", "judged like any other spell at first: it left nothing")
    end
    w:cast(HEROIC)
    w:advance(5)
    eq(w:icon("ActionButton2"), "cross", "after that a forced spell is trusted even with nothing to see")
    w:advance(8)
    eq(w:icon("ActionButton2"), "check", "until the default timer ends")

    w:slash("duration heroic strike 4")
    w:cast(HEROIC)
    w:advance(3)
    eq(w:icon("ActionButton2"), "cross")
    w:advance(1.5)
    eq(w:icon("ActionButton2"), "check", "the duration you set is used")
    eq(ns.db.spells["Heroic Strike"].duration, 4)

    w:slash("track nonsense spell")
    check(w:drain():find("No skill called \"nonsense spell\" is on your action bars.", 1, true),
        "an unknown spell is refused politely")
    eq(#w.errors, 0)
    eq(ns.lastError, nil)
end)

test("/se aoe makes a targeted spell count every enemy in the fight", function()
    local w, _, mobs = Pack({ combatAuras = "ids" })
    for i = 1, 3 do
        mobs[i].engaged = true
    end
    w:enterCombat()
    w:applyAura(mobs[2], "Deep Wounds", 600) -- so the client's counts can be believed
    w:slash("aoe rend")
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "check")
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "partial", "one of three")
    w:slash("single rend")
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross", "target only again")
    Clean(w)
end)

test("/se size and corner move the icon", function()
    local w = Simple()
    local overlay = w:overlay("ActionButton1")
    eq(overlay.width, 16, "about a third of a 45 pixel button")
    eq(overlay.point[1], "TOPLEFT")
    w:slash("size 30")
    w:slash("corner br")
    eq(overlay.width, 30)
    eq(overlay.height, 30)
    eq(overlay.point[1], "BOTTOMRIGHT")
    w:slash("size auto")
    eq(overlay.width, 16)

    w:drain()
    w:slash("size 4")
    check(w:drain():find("Type a size from 8 to 48 pixels, as in /se size 24, or type /se size auto to let the icons "
        .. "follow the size of the button.", 1, true), "too small is refused with how to say it")
    w:slash("size 49")
    check(w:drain():find("Type a size from 8 to 48 pixels, as in /se size 24", 1, true), "and so is too large")
    w:slash("size huge")
    eq(w.ns.db.size, 0, "and changes nothing")
    w:slash("size 48")
    eq(overlay.width, 48, "the largest size")
    Clean(w)
end)

test("with no size chosen the icon follows the size of its button", function()
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    local small = w.env.CreateFrame("CheckButton", "BT4Button7", nil)
    small.width = 36
    small._state_action = 7
    w.actions[7] = { kind = "spell", id = REND }
    local tiny = w.env.CreateFrame("CheckButton", "BT4Button8", nil)
    tiny.width = 20
    tiny._state_action = 8
    w.actions[8] = { kind = "spell", id = REND }
    local ns = w:load()
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    eq(w:overlay("ActionButton1").width, 16, "standard button")
    eq(w:overlay("BT4Button7").width, 13, "smaller button, smaller icon")
    eq(w:overlay("BT4Button8").width, 10, "but never too small to read")
    eq(ns.AutoIconSize(), 16, "the size quoted for auto is the first button's")

    w:slash("size 22")
    eq(w:overlay("ActionButton1").width, 22)
    eq(w:overlay("BT4Button7").width, 22, "a chosen size is the same on every button")
    Clean(w)
end)

test("/se off and on", function()
    local w = Simple()
    w:slash("off")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil)
    w:slash("on")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("/se help, list and debug print something sensible", function()
    local w = Simple({ combatAuras = "count" })
    w:drain()
    w:slash("")
    check(w:drain():find("/se list", 1, true), "help mentions /se list")
    w:slash("list")
    local list = w:drain()
    check(list:find("Rend", 1, true), "list shows Rend")
    check(list:find("Rend|r puts a debuff that lasts 21 seconds on your target.", 1, true),
        "list says where Rend is looked for: " .. list)
    check(list:find("Battle Shout|r gives you, or the friend you have targeted, a buff", 1, true),
        "list shows Battle Shout as a buff: " .. list)
    check(list:find("a buff that lasts 2 minutes.", 1, true), "list gives long durations in minutes: " .. list)
    check(list:find("1 other skill has no icon because it does not seem to leave a buff or a debuff behind. To give it "
        .. "an icon anyway, type /se track <skill>", 1, true), "list counts the rest: " .. list)
    w:cast(REND)
    w:advance(1)
    w:slash("debug")
    local debug = w:drain()
    check(debug:find("interface 16001", 1, true), "debug shows the interface number: " .. debug)
    check(debug:find("the count only", 1, true), "debug shows what counting gives: " .. debug)
    check(debug:find("Rend, ", 1, true), "debug lists the tracked effect: " .. debug)
    check(debug:find("You right now: your buffs countable", 1, true), "debug says what it can read about you: " .. debug)
    check(debug:find("Your buffs, out of combat (", 1, true), "debug says what it could read about you earlier: " .. debug)
    check(debug:find("Options window: yes", 1, true), "debug says the settings panel was added: " .. debug)
    eq(#w.errors, 0)
    eq(w.ns.lastError, nil)
end)

--------------------------------------------------------------------------------
-- What the commands answer
--
-- Every line the addon says in chat is a whole sentence in plain words. It
-- names the skill, the icon and who decided, and it does not lean on the
-- addon's name in front of it to be its subject, as "Status Efficiency: on."
-- did.
--------------------------------------------------------------------------------

local SAID = "|cff66ccffStatus Efficiency|r: "

--- Types a command and returns what the addon answered, having checked that
--- it did answer, and that every line it began is a sentence: a capital letter
--- or a quoted name to begin with, and a full stop, or the colon before a
--- list, to end with.
local function Answer(w, command)
    w:slash(command)
    local text = w:drain()
    check(text:sub(1, #SAID) == SAID, "/se " .. command .. " answers in chat: " .. text)
    for line in text:gmatch("[^\n]+") do
        if line:sub(1, #SAID) == SAID then
            local words = line:sub(#SAID + 1)
            check(words:find("^[%u\"]"), "/se " .. command .. " begins like a sentence: " .. line)
            check(words:find("[%.:]$"), "/se " .. command .. " ends like one: " .. line)
        end
    end
    return text
end

--- Types a command that answers with one line, which has to be this.
local function Replies(w, command, sentence)
    eq(Answer(w, command), SAID .. sentence, "/se " .. command)
end

--- A world with a skill of every sort on the bars, and a boar targeted: a
--- debuff on one enemy, a skill that leaves nothing, a buff for the party, a
--- buff for you alone, a debuff on every enemy, and a debuff that stacks.
--- Mortal Strike is known to the game and on no button.
local function Talkative(options)
    local w = World(options)
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, HEROIC)
    w:addButton("ActionButton3", 3, SHOUT)
    w:addButton("ActionButton4", 4, BLOCK)
    w:addButton("ActionButton5", 5, CLAP)
    w:addButton("ActionButton6", 6, SUNDER)
    local ns = w:load(options and options.saved)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:drain()
    return w, ns, boar
end

test("every command answers in whole sentences", function()
    local w = Talkative()
    local commands = {
        "", "help", "off", "on", "when", "when sometimes", "when combat", "when always",
        "usable", "usable maybe", "usable off", "usable on",
        "early", "early soon", "early 2", "early", "early off",
        "nameplates", "nameplates sideways", "nameplates off", "nameplates", "nameplates tell", "nameplates",
        "nameplates on",
        "track", "track nonsense", "track s", "track rend", "track battle", "track shield", "track thunder",
        "track mortal strike", "buff shield", "buff battle", "buff mortal strike", "debuff heroic", "debuff thunder",
        "debuff mortal strike", "ignore heroic", "auto heroic", "auto mortal strike", "aoe rend", "single rend",
        "single shield", "duration", "duration rend lots", "duration rend 1", "duration rend 18", "duration rend auto",
        "stacks", "stacks sunder lots", "stacks sunder 3", "stacks sunder 1", "stacks sunder auto",
        "anyone rend", "mine rend",
        "same", "same rend", "same rend = rend", "same rend = garrote", "same rend = garrote", "same battle = horn",
        "same heroic = garrote", "same mortal strike = garrote", "same", "same forget", "same forget rend =",
        "same forget rend = garrote", "same forget rend", "same forget battle",
        "immune", "immune rend", "immune", "immune forget rend", "immune forget rend", "immune sunder",
        "immune forget", "immune forget",
        "size", "size 24", "size auto", "corner", "corner tr", "corner center",
        "icons", "icon", "icon green plus", "icon green none", "icon green default", "icon red 136243",
        "icon red nonsense", "icon red default",
        "log", "log", "plain", "plain", "list", "debug", "reset",
        "trak rend", "nonsense",
    }
    for i = 1, #commands do
        Answer(w, commands[i])
    end
    -- With no enemy targeted, and with a player.
    w:target(nil)
    Answer(w, "immune rend")
    Clean(w)
end)

test("a word that is no command gets one line in answer, not the whole list of commands", function()
    local w, ns = Talkative()
    Replies(w, "trak rend", "There is no command \"/se trak\". Type /se to list the commands.")
    eq(ns.db.spells.Rend, nil, "and nothing is done")
    Replies(w, "Optoins", "There is no command \"/se Optoins\". Type /se to list the commands.")
    -- A bar in the word is shown as typed, and cannot start a colour or a link in the line.
    Replies(w, "|cffff0000red", "There is no command \"/se ||cffff0000red\". Type /se to list the commands.")

    -- /se by itself still lists the commands, and so does /se help.
    local help = Answer(w, "")
    check(help:find("Version " .. ns.VERSION .. ". ", 1, true), "the first line gives the version: " .. help)
    check(help:find("\n  /se options - opens the settings window", 1, true), "/se lists the commands: " .. help)
    check(select(2, help:gsub("\n", "\n")) > 20, "all of them")
    eq(Answer(w, "help"), help, "/se help is the same list")
    -- A command is still known in capitals.
    Replies(w, "TRACK rend", "Rend is now on Always, so it has an icon. The icon checks the enemy you have targeted for "
        .. "its debuff. If Rend hits every enemy in the fight, type /se aoe Rend. If it gives you a buff instead, type "
        .. "/se buff Rend.")
    Clean(w)
end)

test("/se track, buff and debuff say what the icon will check", function()
    local w, ns = Talkative()
    -- The three choices go by the names the settings give them: Always, Never and Auto.
    Replies(w, "track rend", "Rend is now on Always, so it has an icon. The icon checks the enemy you have targeted for "
        .. "its debuff. If Rend hits every enemy in the fight, type /se aoe Rend. If it gives you a buff instead, type "
        .. "/se buff Rend.")
    Replies(w, "track thunder", "Thunder Clap is now on Always, so it has an icon. The icon checks every enemy in the "
        .. "fight for its debuff. If Thunder Clap gives you a buff instead, type /se buff Thunder Clap.")
    Replies(w, "track shield", "Shield Block is now on Always, so it has an icon. The icon checks you for its buff. If "
        .. "Shield Block puts a debuff on enemies instead, type /se debuff Shield Block.")
    Replies(w, "track battle", "Battle Shout is now on Always, so it has an icon. The icon checks you, or the friend "
        .. "you have targeted, for its buff. If Battle Shout puts a debuff on enemies instead, type /se debuff Battle "
        .. "Shout.")
    -- A skill the game knows that is on no button: nothing to show yet.
    Replies(w, "track mortal strike", "Mortal Strike is now on Always, but it is not on your action bars right now. It "
        .. "will have an icon as soon as it is. If the addon then gets its effect wrong, type /se buff Mortal Strike "
        .. "for a buff on you, or /se debuff Mortal Strike for a debuff on enemies.")
    eq(ns.db.spells["Mortal Strike"].track, true, "the choice is kept for when it is")

    Replies(w, "buff shield", "Shield Block is now on Always, so it has an icon, and its effect is treated as a buff. "
        .. "The icon checks you for it.")
    Replies(w, "buff battle", "Battle Shout is now on Always, so it has an icon, and its effect is treated as a buff. "
        .. "The icon checks you, or the friend you have targeted, for it.")
    Replies(w, "buff mortal strike", "Mortal Strike is now on Always, and its effect is treated as a buff, but it is "
        .. "not on your action bars right now. It will have an icon as soon as it is.")
    Replies(w, "debuff heroic", "Heroic Strike is now on Always, so it has an icon, and its effect is treated as a "
        .. "debuff. The icon checks the enemy you have targeted for it. If Heroic Strike hits every enemy in the fight, "
        .. "type /se aoe Heroic Strike.")
    Replies(w, "debuff thunder", "Thunder Clap is now on Always, so it has an icon, and its effect is treated as a "
        .. "debuff. The icon checks every enemy in the fight for it. If Thunder Clap only hits your target, type /se "
        .. "single Thunder Clap.")
    Replies(w, "debuff mortal strike", "Mortal Strike is now on Always, and its effect is treated as a debuff on "
        .. "enemies, but it is not on your action bars right now. It will have an icon as soon as it is.")
    eq(ns.db.spells["Mortal Strike"].kind, "debuff")

    Replies(w, "track", "Which skill? Type its name after the command, as in /se track Thunder Clap.")
    Replies(w, "track s", "More than one skill on your action bars starts with \"s\". Type more of the name.")
    Clean(w)
end)

test("/se ignore, auto, aoe, single and duration say what they did", function()
    local w, ns = Talkative()
    Replies(w, "ignore heroic", "Heroic Strike is now on Never, so it has no icon. Type /se track Heroic Strike to "
        .. "give it one again.")
    eq(ns.db.spells["Heroic Strike"].track, false)
    Replies(w, "auto heroic", "Heroic Strike is back on Auto, so the addon decides everything about it by itself "
        .. "again. Your own choices for it are cleared, and so is what the addon had learned about it.")
    eq(ns.db.spells["Heroic Strike"], nil)
    Replies(w, "aoe rend", "The icon for Rend now checks every enemy in the fight.")
    Replies(w, "single rend", "The icon for Rend now checks only the enemy you have targeted.")
    Replies(w, "aoe shield", "The effect of Shield Block is treated as a buff, so this changes nothing for now. It would "
        .. "only matter if you made it a debuff with /se debuff Shield Block.")

    Replies(w, "duration", "Type the skill's name and then how long its effect lasts in seconds. For example: /se "
        .. "duration Thunder Clap 30, or /se duration Thunder Clap auto to let the addon work it out.")
    Replies(w, "duration rend lots", "Type how long the effect lasts in seconds, from 1 to 3600, or type auto to let the "
        .. "addon work it out.")
    Replies(w, "duration rend 0", "Type how long the effect lasts in seconds, from 1 to 3600, or type auto to let the "
        .. "addon work it out.")
    eq(ns.db.spells.Rend.duration, nil, "neither of which set anything")
    Replies(w, "duration rend 1", "The effect of Rend is now set to last 1 second.")
    Replies(w, "duration rend 18", "The effect of Rend is now set to last 18 seconds.")
    eq(ns.db.spells.Rend.duration, 18)
    Replies(w, "duration rend auto", "The addon works out by itself again how long the effect of Rend lasts.")
    eq(ns.db.spells.Rend.duration, nil)

    -- Clearing a list of immune enemies that holds nothing says so, and does not speak of none as "0 kinds".
    Replies(w, "immune forget rend", "No enemy was on the list as immune to Rend.")
    Replies(w, "immune forget", "The list of immune enemies was already empty.")
    Clean(w)
end)

test("/se off, size, corner, icons, log, plain and reset say what they did", function()
    local w, ns = Talkative()
    Replies(w, "off", "The icons are off. Type /se on to turn them back on.")
    Replies(w, "on", "The icons are on. They appear always, and only on skills you can use right now.")
    Replies(w, "size 24", "The icon size is now 24 pixels.")
    Replies(w, "size auto", "The icon size follows the size of the button again.")
    Replies(w, "corner tr", "The icons have moved to the top right of each button.")
    Replies(w, "corner center", "The icons have moved to the middle of each button.")
    Replies(w, "corner nowhere", "Type where the icon goes on the button: tl, top, tr, left, center, right, bl, bottom or "
        .. "br. For example: /se corner tr puts it at the top right.")
    eq(ns.db.corner, "CENTER", "which moved nothing")

    local icons = Answer(w, "icons")
    check(icons:find(SAID .. "These are the icons you can pick with /se icon <green | yellow | red> <name>:\n", 1, true),
        icons)
    check(icons:find("\n  In place of a name you can type the file ID of a picture such as 136243, its path such as\n"
        .. "  Interface\\Icons\\INV_Misc_QuestionMark, none for no icon at all, or default for the usual one.\n", 1, true),
        icons)
    check(icons:find("\n  What the three results show now:\n    Worth casting: check\n    Partly worth casting: partial\n"
        .. "    No need to cast: cross", 1, true), "and what is picked now: " .. icons)
    Replies(w, "icon", "Type which result, green, yellow or red, and then the icon for it. For example: /se icon green "
        .. "plus, or /se icon green default for the usual one. /se icons lists the names.")
    Replies(w, "icon green plus", "\"Worth casting\" now shows the green plus.")
    eq(ns.db.icons.none, "plus", "the example in that line is one that works")
    Replies(w, "icon green default", "\"Worth casting\" is back to its usual icon.")
    -- A picture of your own goes by the name the Icons tab gives it.
    Replies(w, "icon red 136243", "\"No need to cast\" now shows your own picture, 136243.")
    Replies(w, "icon red nonsense", "\"nonsense\" is not an icon name, and not the file ID or the path of a picture the "
        .. "game knows. /se icons lists the names.")
    eq(ns.db.icons.all, "custom", "which changed nothing")
    Replies(w, "icon red default", "\"No need to cast\" is back to its usual icon.")
    -- The way back is given in the words the command takes: not by the name the code has for a result.
    Replies(w, "icon yellow none", "\"Partly worth casting\" now shows no icon. Type /se icon yellow default to bring "
        .. "its icon back.")
    Replies(w, "icon green none", "\"Worth casting\" now shows no icon. Type /se icon green default to bring its icon "
        .. "back.")
    Replies(w, "icon green default", "\"Worth casting\" is back to its usual icon.")
    Replies(w, "icon yellow default", "\"Partly worth casting\" is back to its usual icon.")

    Replies(w, "log", "The log is on: the addon now says in chat what it notices. Type /se log again to turn it off.")
    Replies(w, "log", "The log is off.")
    Replies(w, "plain", "The settings window will draw its own buttons and sliders. Type /reload to see it. Type /se "
        .. "plain again to go back to the game's own.")
    Replies(w, "plain", "The settings window will use the game's own buttons and sliders again, wherever they work. Type "
        .. "/reload to see it.")
    Replies(w, "reset", "Every setting is back to how it started, and everything the addon had learned is cleared.")
    Clean(w)
end)

test("/se list says of every skill what its icon is for, or why it has none", function()
    local w = Talkative()
    w:slash("ignore heroic")
    w:drain()
    local list = Answer(w, "list")
    check(list:find(SAID .. "The skills on your action bars:\n", 1, true), list)
    check(list:find("\n  |cff40d040Thunder Clap|r puts a debuff that lasts 30 seconds on every enemy in the fight. It has "
        .. "an icon because it is a well-known debuff that hits every enemy around you.", 1, true), list)
    check(list:find("\n  |cff40d040Shield Block|r gives you a buff that lasts 10 seconds. It has an icon because its "
        .. "tooltip describes a buff that lasts for a while.", 1, true), list)
    check(list:find("\n  |cff999999Heroic Strike|r is on Never, so it has no icon.", 1, true), list)
    check(not list:find("other skill", 1, true), "every skill on these bars has been spoken for: " .. list)
    -- A length of time is written out: seconds below two minutes, minutes from there, and no figure from an hour on.
    for _, length in ipairs({ { 1, "1 second" }, { 119, "119 seconds" }, { 120, "2 minutes" }, { 3599, "60 minutes" },
        { 3600, "an hour or more" } }) do
        w:slash("duration rend " .. length[1])
        w:drain()
        local again = Answer(w, "list")
        check(again:find("Rend|r puts a debuff that lasts " .. length[2] .. " on your target.", 1, true),
            length[1] .. " seconds: " .. again)
    end
    -- Every line of it is a sentence.
    for line in list:gmatch("[^\n]+") do
        check(line:sub(1, #SAID) == SAID or line:find("^  |cff%x%x%x%x%x%x%u.*%.$"), line)
    end
    Clean(w)

    -- Skills that leave nothing behind are counted, not listed.
    local quiet = Bar(nil, HEROIC, PROWL)
    eq(Answer(quiet, "list"), SAID .. "The skills on your action bars:\n  2 other skills have no icon because they do "
        .. "not seem to leave a buff or a debuff behind. To give one of them an icon anyway, type /se track <skill>, or "
        .. "/se buff <skill> if its effect is a buff on you. The Skills tab of /se options does the same with clicks.")
    Clean(quiet)

    local bare = Bar(nil)
    Replies(bare, "list", "No skills were found on your action bars yet.")
    Clean(bare)
end)

test("a command that fails says so in a sentence, and nothing reaches the game", function()
    local w, ns = Simple()
    ns.Options.RefreshAll = function()
        error("simulated bug")
    end
    w:drain()
    w:slash("on")
    local said = w:drain()
    check(said:find(SAID .. "That command ran into a problem: ", 1, true), said)
    check(said:find("simulated bug", 1, true), "with what went wrong: " .. said)
    eq(#w.errors, 0, "nothing reaches the client's error handler")
end)

test("/se reset forgets settings and what was learned", function()
    local w, ns = Simple({ combatAuras = "ids" })
    w:slash("track heroic strike")
    w:cast(REND)
    w:advance(3)
    check(ns.db.learned.Rend ~= nil)
    w:slash("reset")
    eq(next(ns.db.spells), nil)
    eq(next(ns.db.learned), nil)
    eq(ns.db.enabled, true)
    eq(w.env.StatusEfficiencyDB, ns.db, "still the saved table")
    Clean(w)
end)

test("saved settings are loaded, and damaged ones repaired", function()
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    local ns = w:load({ enabled = "yes", corner = "SIDEWAYS", size = 24, spells = { Rend = { track = false } } })
    eq(ns.db.enabled, true, "wrong type replaced")
    eq(ns.db.corner, "TOPLEFT", "unknown corner replaced")
    eq(ns.db.size, 24, "good value kept")
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "saved choice honoured")
    Clean(w)
end)

test("nothing is said in chat when the addon loads", function()
    -- A first login with nothing saved.
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, HEROIC)
    w:addButton("ActionButton3", 3, SHOUT)
    w:install()
    w:advance(2)
    eq(w:drain(), "", "chat after a first login")
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    w:advance(1)
    eq(w:icon("ActionButton1"), "cross", "and it is at work all the same")
    eq(w:drain(), "", "chat after the first cast")

    -- A later login, with what that session saved.
    local saved = w.env.StatusEfficiencyDB
    local w2 = World()
    w2:addButton("ActionButton1", 1, REND)
    w2:addButton("ActionButton2", 2, HEROIC)
    w2:addButton("ActionButton3", 3, SHOUT)
    local ns2 = w2:load(saved)
    w2:advance(2)
    eq(w2:drain(), "", "chat after a later login")

    -- The first login after an update, with settings an earlier version saved.
    local w3 = World()
    w3:addButton("ActionButton1", 1, REND)
    w3:addButton("ActionButton2", 2, HEROIC)
    local ns3 = w3:load({ version = 1, learned = {
        Rend = { exact = true, casts = 27, hits = 22, duration = 21 },
        ["Heroic Strike"] = { casts = 9, hits = 8 },
    } })
    w3:advance(2)
    eq(ns3.db.version, 3, "the settings were brought up to date")
    eq(w3:drain(), "", "chat after the first login with a new version")

    -- The version is there for the asking.
    w2:slash("")
    local help = w2:drain()
    check(help:find("Version " .. ns2.VERSION .. ".", 1, true), "/se gives the version: " .. help)
    Clean(w)
    Clean(w2)
    Clean(w3)
end)

test("a saved icon size that makes no sense goes back to following the button", function()
    for _, bad in ipairs({ 3, 500, -4 }) do
        local w = World()
        w:addButton("ActionButton1", 1, REND)
        local ns = w:load({ size = bad })
        eq(ns.db.size, 0, "saved size " .. bad)
        local boar = w:addMob("Boar")
        w:target(boar)
        w:advance(0.3)
        eq(w:overlay("ActionButton1").width, 16)
        Clean(w)
    end
end)

--------------------------------------------------------------------------------
-- When the icons appear
--------------------------------------------------------------------------------

test("a new install shows the icons only during a fight, yours or your group's", function()
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, HEROIC)
    w:addButton("ActionButton3", 3, SHOUT)
    local ns = w:install()
    eq(ns.db.appear, "group", "the default")
    eq(w:icon("ActionButton1"), nil, "Rend with nothing targeted")
    eq(w:icon("ActionButton3"), nil, "Battle Shout waits for a fight too")

    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "an enemy is targeted, but there is no fight yet")
    eq(w:icon("ActionButton3"), nil)

    w:cast(REND)
    w:advance(0.5)
    eq(w.combat, true, "the first blow starts the fight")
    eq(w:icon("ActionButton1"), "cross", "Rend is on the boar")
    eq(w:icon("ActionButton2"), nil, "Heroic Strike applies nothing")
    eq(w:icon("ActionButton3"), "check", "Battle Shout, now that you are fighting")

    local guard = w:addMob("Guard", { hostile = false })
    w:target(guard)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "a friend is not an enemy: Rend is judged on the boar, the one enemy of "
        .. "the fight, and the boar has it")
    eq(w:icon("ActionButton3"), "check", "and the fight keeps the icons on")

    w:kill(boar)
    w:leaveCombat()
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "the fight is over")
    eq(w:icon("ActionButton3"), nil)

    -- Someone in your party picks a fight close by.
    local healer = w:addPartyMember("Healer", { engaged = true })
    w:advance(0.3)
    eq(w.combat, false, "you are not in combat yourself")
    eq(w:icon("ActionButton3"), "check", "their fight brings the icons up as well")
    healer.engaged = false
    w:advance(0.3)
    eq(w:icon("ActionButton3"), nil)
    Clean(w)
end)

test("what is not shown is still followed", function()
    local w = World({ combatAuras = "ids" })
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, BLOCK)
    w:install()
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    eq(w:icon("ActionButton2"), "check")

    -- You walk away from the fight and let go of the boar.
    w:leaveCombat()
    w:target(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "no enemy targeted and no fight, no icons")
    eq(w:icon("ActionButton2"), nil)
    w:cast(BLOCK)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), nil, "still none")

    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "an enemy alone does not bring them back")
    w:enterCombat()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "Rend was followed all along")
    eq(w:icon("ActionButton2"), "cross", "and so was the buff cast while the icons were away")
    Clean(w)
end)

test("/se when always shows a buff at any time, and a debuff whenever there is an enemy to check", function()
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton3", 3, SHOUT)
    local ns = w:install()
    w:drain()
    w:slash("when always")
    check(w:drain():find("The icons now appear always.", 1, true), "it says so")
    eq(ns.db.appear, "always")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "nobody to judge Rend on")
    eq(w:icon("ActionButton3"), "check", "Battle Shout needs nobody")
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("/se when combat shows the icons only while you are in combat yourself", function()
    local w, ns = Simple({ combatAuras = "ids" })
    w:drain()
    w:slash("when combat")
    check(w:drain():find("The icons now appear when you are in combat.", 1, true), "it says so")
    eq(ns.db.appear, "combat")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "an enemy is targeted, but there is no fight yet")
    eq(w:icon("ActionButton3"), nil)

    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "the fight is on")
    eq(w:icon("ActionButton3"), "check")

    w:target(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "nobody targeted in the middle of a fight: the boar is the one enemy Rend "
        .. "could go to, and has it")
    eq(w:icon("ActionButton3"), "check", "the buff does not need an enemy")

    w:leaveCombat()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "the fight is over")
    eq(w:icon("ActionButton3"), nil)

    -- A fight that is somebody else's does not count.
    w:addPartyMember("Healer", { engaged = true })
    w:advance(0.3)
    eq(ns.GroupState(), "fighting", "someone in your party is fighting close by")
    eq(w:icon("ActionButton1"), nil, "but you are not")
    eq(w:icon("ActionButton3"), nil)
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Through a fight
--
-- A fight keeps the icons on from its first moment to its last, whatever is
-- targeted: your own fight, and where the setting says so, one that someone
-- in your party or raid is in close by.
--------------------------------------------------------------------------------

test("fight: the icons stay on when your target dies in the middle of a fight", function()
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, HEROIC)
    w:addButton("ActionButton3", 3, SHOUT)
    w:addButton("ActionButton4", 4, CLAP)
    local ns = w:install()
    eq(ns.db.appear, "group", "the default: icons while you or your group are in combat")
    local boar, wolf = w:addMob("Boar"), w:addMob("Wolf")
    w:showPlate(boar)
    w:showPlate(wolf)
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    wolf.engaged = true -- the wolf joins in
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "Rend is on the boar")
    eq(w:icon("ActionButton3"), "check")

    -- The boar dies. Its corpse stays targeted, and the wolf fights on.
    w:kill(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "Rend: nobody you have picked has it")
    eq(w:icon("ActionButton2"), nil, "Heroic Strike still applies nothing")
    eq(w:icon("ActionButton3"), "check", "Battle Shout stays where it was")
    eq(w:icon("ActionButton4"), "check", "Thunder Clap is judged on the wolf")

    -- Letting go of the corpse changes nothing.
    w:target(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(w:icon("ActionButton3"), "check")

    -- The next enemy is judged for what it carries.
    w:target(wolf)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the wolf has no Rend")
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "now it has")

    -- The wolf dies and the fight is over: nothing targeted, nothing shown.
    w:kill(wolf)
    w:leaveCombat()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "no fight and no enemy")
    eq(w:icon("ActionButton3"), nil)
    eq(w:icon("ActionButton4"), nil)
    Clean(w)
end)

test("fight: someone in your party fighting close by keeps the icons on", function()
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton3", 3, SHOUT)
    local ns = w:install()
    local healer = w:addPartyMember("Healer")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "nobody is fighting and nothing is targeted")
    eq(w:icon("ActionButton3"), nil)

    healer.engaged = true
    w:advance(0.3)
    eq(w.combat, false, "you are not in combat yourself")
    eq(w:icon("ActionButton1"), "check", "Rend, with nobody to judge it on yet")
    eq(w:icon("ActionButton3"), "check", "Battle Shout, which you do not have")

    healer.distance = 300
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "a fight far away is not yours")
    eq(w:icon("ActionButton3"), nil)

    healer.distance = 60
    w:advance(0.3)
    eq(w:icon("ActionButton3"), "check", "sixty yards is close by: the game still shows them to you")

    healer.engaged = false
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "their fight is over")
    eq(w:icon("ActionButton3"), nil)

    -- What the game said of the group is kept for troubleshooting: how often
    -- the answer turned to each word.
    local group = ns.db.report.group
    eq(group.alone, 1, "before anyone joined")
    eq(group.quiet, 2)
    eq(group.fighting, 2)
    eq(group.far, 1)
    eq(group.unsaid, nil)
    Clean(w)
end)

test("fight: a fight of someone in your group counts where the setting says so, and only there", function()
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton3", 3, SHOUT)
    local ns = w:load({ appear = "group" })
    local tank = w:addPartyMember("Tank", { engaged = true })
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:advance(0.3)
    eq(w.combat, false, "you are not in combat yourself")
    eq(w:icon("ActionButton1"), "check", "nobody picked yet")
    eq(w:icon("ActionButton3"), "check")

    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the boar has no Rend")
    w:applyAura(boar, "Rend", 21, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "and now it has: an enemy you picked is judged for what it carries")

    -- Set to your own combat only, the tank's fight is not enough.
    w:slash("when combat")
    w:advance(0.3)
    eq(ns.db.appear, "combat")
    eq(ns.GroupState(), "fighting")
    eq(w:icon("ActionButton1"), nil, "the tank is fighting and you are not")
    eq(w:icon("ActionButton3"), nil)
    w:enterCombat()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "your own fight brings them up")
    eq(w:icon("ActionButton3"), "check")
    w:leaveCombat()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "and they go when it ends, though the tank fights on")
    eq(w:icon("ActionButton3"), nil)

    w:slash("when group")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "back to counting the tank's fight")
    eq(w:icon("ActionButton3"), "check")
    tank.engaged = false
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "nobody is fighting any more")
    eq(w:icon("ActionButton3"), nil)
    Clean(w)
end)

test("fight: in a raid, someone fighting close by counts and your own name does not", function()
    local w = World({ raid = true })
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton3", 3, SHOUT)
    local ns = w:install()
    local mage = w:addPartyMember("Mage")
    eq(mage.token, "raid2", "raid1 is you")
    w:advance(0.3)
    eq(w:icon("ActionButton3"), nil)

    -- Your own fight shows under your raid name too. It is yours all the same.
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton3"), "check", "your fight keeps the icons on")
    eq(ns.GroupState(), "quiet", "and is not taken for somebody else's")
    w:kill(boar)
    w:leaveCombat()
    w:target(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton3"), nil)

    mage.engaged = true
    w:advance(0.3)
    eq(ns.GroupState(), "fighting")
    eq(w:icon("ActionButton1"), "check", "the mage's fight keeps them on")
    eq(w:icon("ActionButton3"), "check")
    eq(ns.db.report.group.fighting, 1, "counted once, for the mage")
    Clean(w)
end)

test("fight: a client that will not say what your group is doing leaves it at your own fight", function()
    local w = World({ groupFlags = "secret" })
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton3", 3, SHOUT)
    local ns = w:install()
    w:addPartyMember("Healer", { engaged = true })
    w:advance(0.3)
    eq(ns.GroupState(), "unsaid")
    eq(w:icon("ActionButton3"), nil, "nothing is made of what cannot be read")

    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    w:advance(0.5)
    w:kill(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "your own fight still keeps the icons on")
    eq(w:icon("ActionButton3"), "check")
    eq(ns.db.report.group.unsaid, 1, "and the saved report says what the client kept back")
    Clean(w)

    -- Kept back only whether they are in combat: being close by is not enough.
    w = World({ groupFlags = "combat" })
    w:addButton("ActionButton3", 3, SHOUT)
    ns = w:install()
    w:addPartyMember("Healer", { engaged = true })
    w:advance(0.3)
    eq(ns.GroupState(), "unsaid", "nobody is taken to be fighting on no word of the game's")
    eq(w:icon("ActionButton3"), nil)
    Clean(w)
end)

test("fight: where the game will not say whether it shows someone to you, its range test is asked", function()
    local w = World({ noVisible = true })
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton3", 3, SHOUT)
    local ns = w:install()
    local healer = w:addPartyMember("Healer", { engaged = true, distance = 30 })
    w:advance(0.3)
    eq(ns.GroupState(), "fighting", "thirty yards is in range")
    eq(w:icon("ActionButton3"), "check")
    healer.distance = 60
    w:advance(0.3)
    eq(ns.GroupState(), "far", "sixty is not")
    eq(w:icon("ActionButton3"), nil)

    -- A test the game did not make says nothing, whatever comes with it.
    healer.unchecked = true
    w:advance(0.3)
    eq(ns.GroupState(), "unsaid", "not far: unknown")
    eq(w:icon("ActionButton3"), nil)
    healer.unchecked = nil

    -- In a fight of your own that test answers with secret values. By then
    -- the answer no longer matters: your fight keeps the icons on by itself.
    healer.distance = 30
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    w:advance(0.5)
    eq(ns.GroupState(), "unsaid")
    eq(w:icon("ActionButton3"), "check")
    Clean(w)
end)

test("fight: with nobody to go to, a skill's reach is asked of no one", function()
    -- A client that calls whatever is targeted out of reach, a corpse included,
    -- must not take the icon away with it.
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    local ns = w:install()
    eq(ns.db.usableOnly, true, "the default: an icon only on a skill that can be used")
    local boar, wolf = w:addMob("Boar"), w:addMob("Wolf")
    w:showPlate(boar)
    w:showPlate(wolf)
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    wolf.engaged = true
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")

    w:kill(boar)
    w:setRange(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the corpse is out of reach, and nobody asked")

    w:target(wolf)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "a living enemy out of reach hides it as before")
    w:setRange(1, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("fight: set to always, a debuff with nobody to judge it on shows the green check only during a fight", function()
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton4", 4, CLAP)
    local ns = w:load()
    eq(ns.db.appear, "always")
    eq(w:icon("ActionButton1"), nil, "out of a fight there is nobody to judge Rend on")
    eq(w:icon("ActionButton4"), nil, "nor Thunder Clap")

    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    w:kill(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "in the middle of a fight")
    eq(w:icon("ActionButton4"), "check", "and an area debuff with no enemy in sight likewise")

    w:leaveCombat()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "and not after it")
    eq(w:icon("ActionButton4"), nil)
    Clean(w)
end)

test("fight: /se debug says what your group is doing", function()
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    w:install()
    w:drain()
    w:slash("debug")
    local debug = w:drain()
    check(debug:find("Your group: you are in no party or raid.", 1, true), "alone: " .. debug)

    local healer = w:addPartyMember("Healer")
    w:slash("debug")
    debug = w:drain()
    check(debug:find("Your group: nobody in it is in combat.", 1, true), "quiet: " .. debug)

    healer.engaged = true
    w:slash("debug")
    debug = w:drain()
    check(debug:find("Your group: someone close by is in combat, which keeps the icons on like a fight of your own.",
        1, true), "fighting: " .. debug)

    -- What their fight does for the icons goes by the setting.
    w:slash("when combat")
    w:slash("debug")
    debug = w:drain()
    check(debug:find("Your group: someone close by is in combat, which does not bring the icons up", 1, true),
        "fighting, with the icons set to your own combat: " .. debug)
    w:slash("when always")
    w:slash("debug")
    debug = w:drain()
    check(debug:find("Your group: someone close by is in combat.", 1, true),
        "fighting, with the icons always on: " .. debug)
    w:slash("when group")
    w:drain()

    healer.distance = 300
    w:slash("debug")
    debug = w:drain()
    check(debug:find("Your group: someone in it is in combat, but nobody close by.", 1, true), "far: " .. debug)
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Stacks
--
-- An effect that stacks is worth casting again until the last stack is on: the
-- green check until then, the red X only then. Out of a fight the stacks are
-- read off the unit. In a fight they are counted, one for each cast that is
-- seen to land.
--------------------------------------------------------------------------------

--- A world with Sunder Armor and Rend on the first two buttons, a boar
--- targeted with its nameplate showing, and reports known to arrive.
local function Sundering(options)
    options = options or {}
    options.saved = options.saved or Proven()
    local w, ns = Bar(options, SUNDER, REND)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    return w, ns, boar
end

--- How many times over the addon takes a spell's effect to be on your target.
local function Stacks(ns, name)
    return ns.Tracker:Stacks(ns.KeyOf("target", "debuff"), name, ns.Now())
end

--- What the addon has on its books for an effect by this name, as /se debug
--- lists it: { key, name, how, stacks, left }.
local function Booked(ns, name)
    for _, effect in ipairs(ns.Tracker:Describe(ns.Now())) do
        if effect.name == name then
            return effect
        end
    end
    return nil
end

-- How Sunder Armor behaves, for an effect put on a unit by hand.
local SUNDERED = { shared = true, stacks = 5 }

--- A world with the given spells on the first buttons, a boar targeted with
--- its nameplate showing, a second warrior in the party who has the boar
--- targeted too, and reports known to arrive.
local function Party(options, ...)
    options = options or {}
    options.saved = options.saved or Proven()
    local w, ns = Bar(options, ...)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    local warrior = w:addPartyMember("Warrior", { target = boar })
    w:advance(0.3)
    return w, ns, boar, warrior
end

--- Starts the fight without leaving anything on the boar.
local function Open(w)
    w:cast(REND, { miss = true })
    w:advance(2)
end

test("stacks: a skill whose effect stacks shows the green check until the last stack is on", function()
    local w, ns = Sundering()
    eq(w:icon("ActionButton1"), "check", "no Sunder Armor on the boar yet")
    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "one of five: another one still does something")
    eq(Stacks(ns, "Sunder Armor"), 1)
    eq(w:icon("ActionButton2"), "check", "Rend has nothing to do with it")
    w:cast(SUNDER)
    w:advance(1.5)
    w:cast(SUNDER, { miss = true })
    w:advance(1.5)
    eq(Stacks(ns, "Sunder Armor"), 2, "a cast that missed adds no stack")
    for stack = 3, 4 do
        w:cast(SUNDER)
        w:advance(1.5)
        eq(w:icon("ActionButton1"), "check", stack .. " of five")
        eq(Stacks(ns, "Sunder Armor"), stack)
    end
    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross", "five of five: nothing left to add")
    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross", "and one more leaves it there")
    eq(Stacks(ns, "Sunder Armor"), 5, "never more than it goes")
    w:advance(27)
    eq(w:icon("ActionButton1"), "cross", "28 seconds after the last one")
    w:advance(3)
    eq(w:icon("ActionButton1"), "check", "the stacks ran out together")
    eq(Stacks(ns, "Sunder Armor"), 0)

    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "and the count starts over")
    eq(Stacks(ns, "Sunder Armor"), 1)
    Clean(w)
end)

test("stacks: out of a fight the stacks are read off the enemy, and counted on from there", function()
    local w, ns, boar = Sundering()
    w:applyAura(boar, "Sunder Armor", 30, true, nil, nil, SUNDERED)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "one stack")
    eq(Stacks(ns, "Sunder Armor"), 1)
    eq((ns.db.learned["Sunder Armor"] or {}).stacks, nil, "once on a unit is no sign of an effect that stacks")
    w:applyAura(boar, "Sunder Armor", 30, true, nil, nil, SUNDERED)
    w:applyAura(boar, "Sunder Armor", 30, true, nil, nil, SUNDERED)
    w:advance(0.3)
    eq(Stacks(ns, "Sunder Armor"), 3, "read, not counted: nothing was cast")
    eq(w:icon("ActionButton1"), "check")
    eq(ns.db.learned["Sunder Armor"].stacks, 3, "three times over is, and is kept as the most it was seen to go")

    w:cast(SUNDER) -- the fight starts: from here on a stack is a cast that landed
    w:advance(1.5)
    eq(Stacks(ns, "Sunder Armor"), 4)
    eq(w:icon("ActionButton1"), "check")
    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross", "five, three of them read and two counted")

    -- After the fight what is read replaces what was counted.
    w:leaveCombat()
    w:removeAura(boar, "Sunder Armor")
    w:applyAura(boar, "Sunder Armor", 30, true, nil, nil, SUNDERED)
    w:advance(0.3)
    eq(Stacks(ns, "Sunder Armor"), 1)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("stacks: a landing that only renewed the effect found it there, and one that added it found none", function()
    local w, ns, boar = Sundering()
    w:cast(REND)
    w:advance(1)
    -- Another warrior's Sunder Armor, three times over, in the middle of the
    -- fight. Nothing tells the addon whose effect it was that changed.
    for _ = 1, 3 do
        w:applyAura(boar, "Sunder Armor", 30, false, nil, nil, SUNDERED)
        w:advance(1)
    end
    eq(w:icon("ActionButton1"), "check", "nothing is known of theirs")

    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check")
    if KindsTold() then
        eq(Stacks(ns, "Sunder Armor"), 2, "the report renewed an effect and added none: it was there, so two at least")
    else
        eq(Stacks(ns, "Sunder Armor"), 1, "nothing to tell it from a first stack")
    end
    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "counted low rather than high: five are on it, and it could be fewer")

    -- The effect is taken off the boar, which only shows as an effect going.
    -- The next cast puts it on afresh.
    w:removeAura(boar, "Sunder Armor")
    w:advance(1)
    w:cast(SUNDER)
    w:advance(1.5)
    if KindsTold() then
        eq(Stacks(ns, "Sunder Armor"), 1, "the report only added an effect: there was none, whatever the books said")
    else
        check(Stacks(ns, "Sunder Armor") > 1, "nothing to tell it from one more stack")
    end
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("stacks: a buff that stacks is counted the same way", function()
    local w, ns = Bar({ saved = Proven() }, FRENZY, BLOCK)
    eq(w:icon("ActionButton1"), "check")
    w:cast(FRENZY)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "one of three, read off you")
    eq(ns.Tracker:Stacks(ns.KeyOf("player", "buff"), "Battle Frenzy", ns.Now()), 1)
    w:cast(BLOCK)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross", "a buff that does not stack is there or not")

    local boar = w:addMob("Boar")
    w:target(boar)
    w:enterCombat()
    w:advance(0.3)
    w:cast(FRENZY)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "two of three, counted in the fight")
    eq(ns.Tracker:Stacks(ns.KeyOf("player", "buff"), "Battle Frenzy", ns.Now()), 2)
    w:cast(FRENZY)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "three of three")
    w:advance(16)
    eq(w:icon("ActionButton1"), "check", "and gone")
    Clean(w)
end)

test("stacks, area: the half circle when some enemies carry every stack, the red X when all do", function()
    local w, ns = Bar({ saved = Proven() }, ROAR)
    local mobs = {}
    for i = 1, 2 do
        mobs[i] = w:addMob("Kobold " .. i)
        w:showPlate(mobs[i])
    end
    w:target(mobs[1])
    w:advance(0.5)
    w:cast(ROAR, { hits = mobs })
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "one of two on each of them: room for another on both")
    w:cast(ROAR, { hits = { mobs[1] } })
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "partial", "full on one, and one short on the other: some are full")
    w:cast(ROAR, { hits = { mobs[2] } })
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross", "full on both")
    Clean(w)
end)

test("stacks: a client that does not say how many times an effect is on a unit leaves it at what was counted", function()
    local w, ns, boar = Sundering({ noApplications = true })
    for _ = 1, 3 do
        w:applyAura(boar, "Sunder Armor", 30, true, nil, nil, SUNDERED)
    end
    w:advance(0.3)
    eq(Stacks(ns, "Sunder Armor"), 1, "there, and nothing says how often")
    eq(w:icon("ActionButton1"), "check")
    w:cast(SUNDER, { quiet = true })
    w:advance(0.5)
    eq(Stacks(ns, "Sunder Armor"), 2, "a cast seen to land is still counted")
    Clean(w)
end)

test("stacks: how often an effect stacks is read from the tooltip by the words around the number", function()
    local w, ns = Bar(nil, REND)
    local read = ns.Spells.ParseStacks
    local cases = {
        { "Sunders the target's armor. Can be applied up to 5 times. Lasts 30 sec.", 5, "can be applied up to 5 times" },
        { "Burns the enemy for 10 Fire damage. Stacks up to 5 times. Lasts 12 sec.", 5 },
        { "Reduces armor by 5% for 20 sec, stacking up to 3 times.", 3 },
        { "Increases your attack speed by 10% for 15 sec. This effect stacks up to 3 times.", 3 },
        { "Increases damage taken by 2%. Up to 4 stacks.", 4, "up to 4 stacks" },
        { "Stuns the target for 4 sec. Max 2 stacks.", 2 },
        { "Poisons the target. Maximum of 5 applications.", 5 },
        { "Increases damage by 3. Stacks to 10.", 10 },
        { "|cffffffffRends|r the target. Can be applied|nup to 5 times.", 5 },
        -- Numbers that count something else.
        { "Strikes the target up to 3 times for 20 damage.", nil },
        { "Fires 5 times in 1.5 sec.", nil },
        { "Applies a slow for 8 sec. Hits 3 times.", nil },
        { "Reduces the melee attack power of all enemies within 10 yards by 86 for 45 sec.", nil },
        { "Can be applied up to 1 times.", nil }, -- once is not stacking
        { "Stacks up to 2.5 times.", nil },
        { "", nil },
    }
    for i = 1, #cases do
        local text, most, words = cases[i][1], cases[i][2], cases[i][3]
        local got, from = read(text)
        eq(got, most, "stacks in \"" .. text .. "\"")
        if words then
            eq(from, words, "the words they were read from")
        end
    end
    eq(read(nil), nil, "no text at all")

    -- And whose effect it is: one that works bit by bit is each caster's own.
    local own = ns.Spells.ParseOwn
    eq(own("Wounds the target causing them to bleed for 66 damage over 18 sec."), "over 18 sec")
    eq(own("Poisons the enemy for 13 Nature damage every 3 sec for 12 sec."), "every 3 sec")
    eq(own("Deals 5 damage per sec for 10 sec."), "per sec")
    eq(own("Causes damage over time."), "damage over")
    eq(own("Heals the target for 300 over 15 sec."), "over 15 sec")
    eq(own("A mocking attack that forces the target to focus attacks on you for 6 sec."), "attacks on you")
    eq(own("Taunts the target to attack you."), "attack you")
    eq(own("Reduces the melee attack power of all enemies within 10 yards by 86 for 45 sec."), nil)
    eq(own("Sunders the target's armor, reducing it by 180 per Sunder Armor. Can be applied up to 5 times."), nil)
    eq(own("Increases the attack power of all party members by 35. Lasts 3 min."), nil)
    eq(own("Knocks the enemy over 9 yards away and stuns it for 2 sec."), nil, "a distance is not a time")
    eq(own(""), nil)
    eq(own(nil), nil)
    Clean(w)
end)

-- A skill whose tooltip says nothing of how often its effect stacks, though
-- the game's own data has it at five times.
local CORRODE = 134

--- A world with Corrode and Rend on the first two buttons, a boar targeted
--- with its nameplate showing, and reports known to arrive. `fighting` has
--- you in combat before the addon loads, as after a /reload in a fight.
local function Corroding(options, fighting)
    options = options or {}
    options.saved = options.saved or Proven()
    local w = World(options)
    w:addSpell(CORRODE, {
        name = "Corrode", harmful = true, cumulative = 5,
        description = "Eats into the target's armor, reducing it by 90. Lasts 30 sec.",
        effect = { duration = 30, shared = true, stacks = 5 },
    })
    w:addButton("ActionButton1", 1, CORRODE)
    w:addButton("ActionButton2", 2, REND)
    if fighting then
        w:enterCombat()
    end
    local ns = w:load(options.saved)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    return w, ns, boar
end

test("stacks: the game itself is asked how often an effect stacks, for a tooltip that does not say", function()
    local w, ns = Corroding()
    eq(ns.Spells.ParseStacks("Eats into the target's armor, reducing it by 90. Lasts 30 sec."), nil,
        "nothing in the tooltip says it stacks")
    eq(w:icon("ActionButton1"), "check")
    for stack = 1, 4 do
        w:cast(CORRODE)
        w:advance(1.5)
        eq(w:icon("ActionButton1"), "check", stack .. " of the five the game's own data gives it")
        eq(Stacks(ns, "Corrode"), stack)
    end
    w:cast(CORRODE)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross", "five of five")
    eq(Stacks(ns, "Corrode"), 5)

    local asked = w.maxStackCalls
    check(asked >= 1, "the game was asked")
    w:cast(REND)
    w:advance(5)
    eq(w.maxStackCalls, asked, "and having answered for a skill, it is not asked about it again")
    eq(w:icon("ActionButton2"), "cross", "Rend goes on once, and that is all of it")

    w:drain()
    w:slash("list")
    local list = w:drain()
    check(list:find("Corrode|r puts a debuff that lasts 30 seconds on your target. It has an icon because", 1, true),
        list)
    check(list:find(" Its effect can have up to 5 stacks. The game gives this number for the skill.", 1, true), list)
    check(list:match("Corrode|r[^\n]*stacks") and not list:match("Rend|r[^\n]*stacks"),
        "Rend is not said to stack: " .. list)
    local spells = ns.db.report.spells
    eq(spells["Corrode"].gameStacks, 5, "what the game said is kept for troubleshooting")
    eq(spells["Corrode"].stacks, nil, "next to what the tooltip said, which was nothing")
    eq(spells["Rend"].gameStacks, false, "as is its saying that an effect goes on once")
    Clean(w)
end)

test("stacks: the larger of what the game says and what the tooltip says is how often an effect stacks", function()
    local w, ns = World({ saved = Proven() }), nil
    -- The tooltip has it higher than the game's data: a talent, say.
    w:addSpell(CORRODE, {
        name = "Corrode", harmful = true, cumulative = 3,
        description = "Eats into the target's armor, reducing it by 90. Stacks up to 5 times. Lasts 30 sec.",
        effect = { duration = 30, shared = true, stacks = 5 },
    })
    -- And the other way round.
    w:addSpell(CORRODE + 1, {
        name = "Gnaw", harmful = true, cumulative = 4,
        description = "Gnaws at the target, reducing its armor by 20. Stacks up to 2 times. Lasts 30 sec.",
        effect = { duration = 30, shared = true, stacks = 4 },
    })
    -- Numbers that are no count of stacks are not taken for one.
    w:addSpell(CORRODE + 2, {
        name = "Scratch", harmful = true, cumulative = 1,
        description = "Scratches the target, reducing its armor by 5. Lasts 30 sec.",
        effect = { duration = 30 },
    })
    w:addSpell(CORRODE + 3, {
        name = "Maul", harmful = true, cumulative = 255,
        description = "Mauls the target, reducing its armor by 50. Lasts 30 sec.",
        effect = { duration = 30 },
    })
    for i = 0, 3 do
        w:addButton("ActionButton" .. (i + 1), i + 1, CORRODE + i)
    end
    ns = w:load(Proven())
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    local Spells = ns.Spells
    local function Most(id)
        return Spells:Stacking(Spells:Get(id, ns.Now()))
    end
    eq(Most(CORRODE), 5, "the tooltip's five over the game's three")
    eq(Spells:StackingSource(Spells:Get(CORRODE, ns.Now())), "tooltip")
    eq(Most(CORRODE + 1), 4, "the game's four over the tooltip's two")
    eq(Spells:StackingSource(Spells:Get(CORRODE + 1, ns.Now())), "game")
    eq(Most(CORRODE + 2), nil, "once is not stacking")
    eq(Spells:StackingSource(Spells:Get(CORRODE + 2, ns.Now())), nil)
    eq(Most(CORRODE + 3), nil, "and 255 is no count of stacks")
    eq(Spells:Get(CORRODE + 3, ns.Now()).gameStacks, false)

    -- What you said goes before both, and what was read off a unit only
    -- counts where it is more than either.
    w:slash("stacks Gnaw 3")
    eq(Most(CORRODE + 1), 3)
    eq(Spells:StackingSource(Spells:Get(CORRODE + 1, ns.Now())), "you")
    w:slash("stacks Gnaw auto")
    eq(Most(CORRODE + 1), 4)
    Spells:LearnStacks("Gnaw", 3)
    eq(Most(CORRODE + 1), 4, "three were seen, and the game has it at four")
    Spells:LearnStacks("Gnaw", 6)
    eq(Most(CORRODE + 1), 6, "six were seen: more than anything said of it")
    eq(Spells:StackingSource(Spells:Get(CORRODE + 1, ns.Now())), "seen")
    Spells:LearnStacks("Gnaw", 2)
    eq(Most(CORRODE + 1), 6, "seeing it fewer times over later takes nothing back")
    w:drain()
    w:slash("list")
    local list = w:drain()
    check(list:match("Gnaw|r puts a debuff that lasts 30 seconds on your target%. [^\n]* The addon has seen its effect "
        .. "reach 6 stacks so far, and takes that as the most it can have%. If it can go higher, type /se stacks Gnaw "
        .. "<number>%."), list)
    check(list:match("Corrode|r puts a debuff that lasts 30 seconds on your target%. [^\n]* Its effect can have up to 5 "
        .. "stacks%. The addon read this from the skill's tooltip%."), list)
    w:slash("stacks Corrode 2")
    w:drain()
    w:slash("list")
    list = w:drain()
    check(list:match("Corrode|r puts a debuff that lasts 30 seconds on your target%. [^\n]* Its effect can have up to 2 "
        .. "stacks%. You set this yourself%."), list)
    Clean(w)
end)

test("stacks: a client that keeps how often an effect stacks to itself in a fight is asked again after it", function()
    -- The addon loads in the middle of a fight, as after a /reload there.
    local w, ns, boar = Corroding({ maxStacks = "secret" }, true)
    local info = ns.Spells:Get(CORRODE, ns.Now())
    eq(info.gameStacks, nil, "asked, and not answered")
    local asked = w.maxStackCalls
    check(asked >= 1, "it was asked")
    w:cast(CORRODE)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross", "nothing says it stacks yet: there, and that is all that is known")
    eq(ns.db.report.spells["Corrode"].gameStacks, nil, "nothing to keep of it yet")
    w:cast(CORRODE)
    w:advance(1.5)
    check(w.maxStackCalls > asked, "asked again while the answer is owed")
    eq(info.gameStacks, nil)

    w:leaveCombat()
    w:advance(0.5)
    eq(info.gameStacks, 5, "out of the fight the game answers")
    eq(w:icon("ActionButton1"), "check", "two of five, read off the boar")
    eq(Stacks(ns, "Corrode"), 2)
    asked = w.maxStackCalls
    w:advance(5)
    eq(w.maxStackCalls, asked, "and is asked no more")

    w:cast(CORRODE)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "three of five, counted in the next fight")
    eq(Stacks(ns, "Corrode"), 3)
    eq(ns.db.report.spells["Corrode"].gameStacks, 5, "the answer is kept once it has come")
    eq(ns.db.report.spells["Corrode"].gameOnce, nil, "and five is not the game's word for once")
    Clean(w)
end)

test("stacks: an answer from the game that is no number is no answer", function()
    local w, ns = Corroding({ maxStacks = "words" })
    local Spells = ns.Spells
    eq(Spells:Stacking(Spells:Get(CORRODE, ns.Now())), nil, "\"5\" is not five")
    eq(Spells:Get(CORRODE, ns.Now()).gameStacks, false)
    w:cast(CORRODE)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("stacks: a client that cannot be asked how often an effect stacks leaves it to the tooltip and to what is seen", function()
    local w, ns, boar = Corroding({ maxStacks = "none" })
    local Spells = ns.Spells
    local info = Spells:Get(CORRODE, ns.Now())
    eq(info.gameStacks, false, "nothing to ask: settled the first time, out of a fight")
    eq(Spells:Stacking(info), nil)
    eq(Spells:Stacking(Spells:Get(SUNDER, ns.Now())), 5, "a tooltip that says so is still read")
    w:cast(CORRODE)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross", "nothing says it stacks")
    eq(ns.db.report.spells["Corrode"].gameStacks, false)

    -- Out of the fight it is seen twice over on the boar: it stacks, then,
    -- and that often at the least.
    w:cast(CORRODE)
    w:advance(1.5)
    w:leaveCombat()
    w:advance(0.5)
    eq(Spells:Stacking(info), 2)
    eq(Spells:StackingSource(info), "seen")
    w:applyAura(boar, "Corrode", 30, true, nil, nil, { shared = true, stacks = 5 })
    w:advance(0.5)
    eq(Spells:Stacking(info), 3, "and a third time")
    eq(w:icon("ActionButton1"), "cross", "as far as it has been seen to go")
    w:slash("stacks Corrode 5")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "until you say how far it goes")
    eq(Stacks(ns, "Corrode"), 3)
    Clean(w)
end)

test("stacks: a cast is counted once, however many signs of its landing come in", function()
    -- A client that lets your effects on the enemy be counted in a fight: the
    -- cast shows in the count as well as in the report.
    local w, ns = Sundering({ combatAuras = "ids" })
    w:cast(REND)
    w:advance(1)
    w:cast(SUNDER)
    w:advance(1.5)
    eq(Stacks(ns, "Sunder Armor"), 1, "seen twice over, and one stack all the same")
    w:cast(SUNDER)
    w:advance(1.5)
    eq(Stacks(ns, "Sunder Armor"), 2)
    Clean(w)
end)

test("stacks: a client that swaps an effect for a new one each time it is renewed is counted all the same", function()
    local w, ns = Sundering({ refreshReplaces = true })
    for stack = 1, 4 do
        w:cast(SUNDER)
        w:advance(1.5)
        eq(Stacks(ns, "Sunder Armor"), stack, "an effect going and one coming in the same report is no first stack")
        eq(w:icon("ActionButton1"), "check")
    end
    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("stacks: a renewal reported as one effect going and one coming, in two reports, is no first stack either", function()
    for _, how in ipairs({ "twice", "new first" }) do
        for order = 1, 2 do
            local w, ns = Sundering({ refreshReplaces = how })
            for stack = 1, 5 do
                -- The cast is announced before the reports, or after them.
                w:cast(SUNDER, order == 2 and { early = 0 } or nil)
                w:advance(1.5)
                eq(Stacks(ns, "Sunder Armor"), stack, how .. ", order " .. order)
            end
            eq(w:icon("ActionButton1"), "cross")
            Clean(w)
        end
    end
end)

test("stacks: another effect going as the first stack goes on does not make it more than one", function()
    for order = 1, 2 do
        local w, ns, boar = Sundering()
        w:applyAura(boar, "Curse of Recklessness", 120, false)
        w:advance(0.3)
        w:cast(REND)
        w:advance(1)
        -- The curse is taken off in the very frame Sunder Armor lands.
        if order == 1 then
            w:cast(SUNDER)
            w:removeAura(boar, "Curse of Recklessness")
        else
            w:removeAura(boar, "Curse of Recklessness")
            w:cast(SUNDER)
        end
        w:advance(1.5)
        eq(Stacks(ns, "Sunder Armor"), 1, "order " .. order)
        eq(w:icon("ActionButton1"), "check")
        Clean(w)
    end
end)

test("stacks: something else changing on the enemy a moment after a miss adds no stack", function()
    local w, ns, boar = Sundering()
    for _ = 1, 2 do
        w:cast(SUNDER)
        w:advance(1.5)
    end
    eq(Stacks(ns, "Sunder Armor"), 2)
    -- A miss, and three tenths of a second later another player's effect
    -- arrives. Sunder Armor has not been cast often enough yet to be held to
    -- the moment of its cast, so the change still passes for it landing.
    w:cast(SUNDER, SILENT_MISS)
    w:advance(0.3)
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(1.2)
    local casts = ns.db.report.casts
    check(casts[#casts]:find("Sunder Armor", 1, true) and casts[#casts]:find("changed, 0.30s after the cast", 1, true),
        casts[#casts])
    eq(Stacks(ns, "Sunder Armor"), 2, "but a stack is only counted for a landing in the moment of the cast")
    w:cast(SUNDER)
    w:advance(1.5)
    eq(Stacks(ns, "Sunder Armor"), 3, "like this one")
    Clean(w)
end)

test("stacks: a skill whose landings mostly show in the frame of its cast is not one that shows late", function()
    local w, ns, boar = Sundering()
    -- Two landings in the frame of the cast and one a moment after it: three
    -- landings, and not enough of them in the frame to hold the skill to it.
    for cast = 1, 3 do
        w:cast(SUNDER, cast == 3 and { travel = 0.1 } or nil)
        w:advance(1.5)
    end
    check(not Sharp(ns, SUNDER))
    check(not ns.Spells:ShowsLate("Sunder Armor"), "two in three showed in the frame")
    local before = Stacks(ns, "Sunder Armor")
    -- A miss, and something else changing on the boar three tenths later.
    w:cast(SUNDER, SILENT_MISS)
    w:advance(0.3)
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(1.2)
    eq(Stacks(ns, "Sunder Armor"), before, "which adds no stack: this skill's landings are not known to show late")
    Clean(w)
end)

test("stacks: where the game shows a landing late, stacks are counted once the skill is known for it", function()
    local w, ns = Sundering()
    for cast = 1, 3 do
        w:cast(SUNDER, { travel = 0.1 })
        w:advance(1.5)
        eq(Stacks(ns, "Sunder Armor"), 1, "there, and not counted on yet: cast " .. cast)
        eq(w:icon("ActionButton1"), "check")
    end
    -- Three landings, none of them in the moment of its cast: that is how
    -- this skill shows here, and from now on each one counts.
    for stack = 2, 3 do
        w:cast(SUNDER, { travel = 0.1 })
        w:advance(1.5)
        eq(Stacks(ns, "Sunder Armor"), stack)
    end
    eq(w:icon("ActionButton1"), "check", "five on it and three counted: low rather than high")
    for _ = 1, 2 do
        w:cast(SUNDER, { travel = 0.1 })
        w:advance(1.5)
    end
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("stacks: two reports in one moment that differ are not read for what kind of landing it was", function()
    for order = 1, 4 do
        local w, ns, boar, warrior = Party(nil, SUNDER, REND)
        w:cast(SUNDER)
        w:advance(1.5)
        w:cast(SUNDER)
        w:advance(1.5)
        eq(Stacks(ns, "Sunder Armor"), 2)
        -- Your third Sunder Armor renews the effect, and in that same moment
        -- the other warrior's Rend arrives on the boar.
        if order == 1 then
            w:cast(SUNDER)
            w:partyCast(warrior, REND)
        elseif order == 2 then
            w:partyCast(warrior, REND, { first = "effect" })
            w:cast(SUNDER)
        elseif order == 3 then
            -- Both reports are in before your cast is announced.
            w:partyCast(warrior, REND, { first = "effect" })
            w:cast(SUNDER, { early = 0 })
        else
            -- The same, with the two reports handed to the tracker one after
            -- the other, as they are when something else is announced between them.
            local key, now = ns.KeyOf("target", "debuff"), ns.Now()
            ns.Tracker:Changed(key, now, true)
            ns.Tracker:Changed(key, now, false)
            w:cast(SUNDER, { miss = true }) -- nothing more is reported: those two are all there is
        end
        w:advance(1.5)
        eq(Stacks(ns, "Sunder Armor"), 3, "three, whichever report came first: order " .. order)
        Clean(w)
    end
end)

test("stacks: where nothing is reported, each cast that is taken to land is taken to add its stack", function()
    -- A client that never says when a unit's effects change, and is known for it.
    local quiet = { doubt = { player = BUILD, target = BUILD, softenemy = BUILD, plate = BUILD } }
    local w, ns = Sundering({ auraEvents = false, saved = quiet })
    for stack = 1, 4 do
        w:cast(SUNDER)
        w:advance(2.5)
        eq(Stacks(ns, "Sunder Armor"), stack)
        eq(w:icon("ActionButton1"), "check")
    end
    w:cast(SUNDER)
    w:advance(2.5)
    eq(w:icon("ActionButton1"), "cross", "five casts, with nothing to say that one of them missed")
    Clean(w)
end)

test("stacks: a first cast that is taken to land and then seen to is one stack", function()
    -- A client that was written off for saying nothing, and says something
    -- after all: the cast is taken on trust, and the report of its landing
    -- comes in on top of that.
    local quiet = { doubt = { player = BUILD, target = BUILD, softenemy = BUILD, plate = BUILD } }
    local w, ns = Sundering({ saved = quiet })
    w:cast(SUNDER)
    eq(Stacks(ns, "Sunder Armor"), 1, "taken on trust")
    w:advance(2.5)
    eq(Stacks(ns, "Sunder Armor"), 1, "and seen: one cast all the same")
    w:cast(SUNDER)
    w:advance(2.5)
    eq(Stacks(ns, "Sunder Armor"), 2)
    Clean(w)
end)

test("stacks: a landing that showed late and is then counted among your effects adds its stack, once", function()
    -- A client that lets your effects on the enemy be counted in a fight, and
    -- that puts a new effect in the place of one that is renewed.
    local w, ns = Sundering({ combatAuras = "ids", refreshReplaces = true })
    w:cast(REND)
    w:advance(1)
    w:cast(SUNDER, { travel = 0.2 })
    w:advance(1.5)
    eq(Stacks(ns, "Sunder Armor"), 1, "the late report put the first stack down, and the count shows that same one")
    w:cast(SUNDER, { travel = 0.2 })
    w:advance(1.5)
    eq(Stacks(ns, "Sunder Armor"), 2, "too late to be counted on by the report alone, but a new effect of yours "
        .. "is there: that is a landing")
    w:cast(SUNDER, { miss = true })
    w:advance(1.5)
    eq(Stacks(ns, "Sunder Armor"), 2, "and a miss is still a miss")
    Clean(w)
end)

test("stacks: a landing reported a frame after its cast is counted on, and a change well before it is not", function()
    local w, ns = Sundering()
    w:cast(SUNDER)
    w:advance(1.5)
    w:cast(SUNDER, { travel = 0.02 })
    w:advance(0.02, 0.02)
    w:advance(1.5)
    eq(Stacks(ns, "Sunder Armor"), 2, "two hundredths of a second after the cast was announced")

    -- The boar's effects change two tenths of a second before the cast is
    -- announced. That passes for the cast landing, as it has to, but it is
    -- too far from it to add a stack.
    w:cast(SUNDER, { early = 0.2 })
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check")
    eq(Stacks(ns, "Sunder Armor"), 2)
    local casts = ns.db.report.casts
    check(casts[#casts]:find("Sunder Armor", 1, true) and casts[#casts]:find("changed", 1, true), casts[#casts])
    Clean(w)
end)

test("stacks: a skill you said does not stack keeps no count", function()
    local w, ns = Sundering()
    for _ = 1, 2 do
        w:cast(SUNDER)
        w:advance(1.5)
    end
    eq(Booked(ns, "Sunder Armor").stacks, 2)
    w:slash("stacks Sunder Armor 1")
    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross", "there, and that is all it can be")
    eq(Booked(ns, "Sunder Armor").stacks, nil, "nothing is counted for it")
    w:slash("stacks Sunder Armor auto")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "and when it stacks again the count starts low")
    eq(Stacks(ns, "Sunder Armor"), 1)
    Clean(w)
end)

test("stacks: an enemy that goes out of sight during the wait is given no stack on trust", function()
    local w, ns = Bar({ saved = Proven() }, SUNDER)
    local boar = w:addMob("Boar") -- no nameplate: once it is not the target, nothing reports on it
    local wolf = w:addMob("Wolf")
    w:target(boar)
    w:advance(0.3)
    w:cast(SUNDER)
    w:advance(1.5)
    eq(Stacks(ns, "Sunder Armor"), 1)
    w:cast(SUNDER, { travel = 0.5 })
    w:target(wolf)
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "the wolf is clean")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(Stacks(ns, "Sunder Armor"), 1, "there, and no more times over than it was seen to be")

    -- The same for one that had none: it is taken to be there, once.
    local fox = w:addMob("Fox")
    w:target(fox)
    w:advance(0.3)
    w:cast(SUNDER, { travel = 0.5 })
    w:target(wolf)
    w:advance(1)
    w:target(fox)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(Stacks(ns, "Sunder Armor"), 1)
    Clean(w)
end)

test("stacks: what a report shows of a landing is read for a buff on you as well", function()
    local w, ns = Bar({ saved = Proven() }, FRENZY, BLOCK)
    local function Frenzied()
        return ns.Tracker:Stacks(ns.KeyOf("player", "buff"), "Battle Frenzy", ns.Now())
    end
    local boar = w:addMob("Boar")
    w:target(boar)
    w:enterCombat()
    w:advance(0.3)
    w:cast(FRENZY)
    w:advance(0.5)
    w:cast(FRENZY)
    w:advance(0.5)
    eq(Frenzied(), 2)
    -- The books lose it while it is still on you.
    w:slash("ignore Battle Frenzy")
    w:slash("auto Battle Frenzy")
    w:advance(0.3)
    eq(Frenzied(), 0)
    w:cast(FRENZY)
    w:advance(0.5)
    if KindsTold() then
        eq(Frenzied(), 2, "the report renewed an effect and added none: it was there, so two at least")
    else
        eq(Frenzied(), 1, "nothing to tell it from a first stack")
    end
    Clean(w)
end)

test("stacks: a report that both added an effect and renewed one is not read as either", function()
    local w, ns, boar = Sundering()
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(0.3)
    w:cast(REND)
    w:advance(1)
    -- Someone's Thorns is renewed on the boar in the very frame your first
    -- Sunder Armor lands, and one report tells of both.
    boar.owed = "updated"
    w:cast(SUNDER)
    w:advance(1.5)
    eq(Stacks(ns, "Sunder Armor"), 1, "nothing on the books, and nothing to say it was there: a first stack")
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("stacks: what was read off a unit stands, whatever is reported of that moment afterwards", function()
    local w, ns = Sundering()
    w:cast(SUNDER)
    w:advance(0.05)
    local key, now = ns.KeyOf("target", "debuff"), ns.Now()
    eq(Stacks(ns, "Sunder Armor"), 1, "counted from the report of its landing")
    -- It is read off the boar, four times over, and then a second report of
    -- the moment it landed comes in that shows another kind of change.
    ns.Tracker:Observe(key, "Sunder Armor", { duration = 30, expires = now + 30, stacks = 4 }, now)
    eq(Stacks(ns, "Sunder Armor"), 4)
    ns.Tracker:Changed(key, now - 0.05, nil)
    ns.Tracker:Changed(key, now - 0.05, true)
    ns.Tracker:Changed(key, now - 0.05, false)
    eq(Stacks(ns, "Sunder Armor"), 4, "no count is made again from a report once the effect has been read")
    Clean(w)
end)

test("stacks: what the game said of each change, and what was read from the tooltips, is saved for troubleshooting", function()
    local w, ns = Sundering()
    w:cast(REND)
    w:advance(1)
    for _ = 1, 3 do
        w:cast(SUNDER)
        w:advance(1.5)
    end
    local kinds = ns.db.report.reports.kinds
    if KindsTold() then
        -- Each change is reported twice: by your target, and by its nameplate.
        eq(kinds.added, 4, "Rend, and the first Sunder Armor")
        eq(kinds.renewed, 4, "the second and the third")
    else
        eq(kinds.added, 0)
        eq(kinds.renewed, 0)
    end
    local spells = ns.db.report.spells
    eq(spells["Sunder Armor"].stacks, "can be applied up to 5 times", "the words its stacks were read from")
    eq(spells["Sunder Armor"].own, nil, "nothing says its effect is each caster's own")
    eq(spells.Rend.own, "over 21 sec", "the words that make Rend each caster's own")
    eq(spells.Rend.stacks, nil)
    w:slash("debug")
    local debug = w:drain()
    check(debug:find(KindsTold() and "Of the ones arriving, only added: 4, only renewed: 4." or
        "Of the ones arriving, only added: 0, only renewed: 0.", 1, true), debug)
    check(debug:find("Sunder Armor x3, ", 1, true), debug)
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Other players' effects
--
-- An effect that a unit carries only once, whoever put it there, counts when
-- it is another player's: a second warrior's Demoralizing Shout does what
-- yours would. Out of a fight it is read off the unit. In a fight it can only
-- be followed through that player's cast, where the game says what they cast.
--------------------------------------------------------------------------------

test("others: another player's debuff counts when it is one an enemy carries only once", function()
    local w, ns, boar = Party(nil, DEMO, REND, SUNDER)
    eq(w:icon("ActionButton1"), "check")
    w:applyAura(boar, "Demoralizing Shout", 60, false) -- another warrior's, with a talent that makes it last longer
    w:applyAura(boar, "Rend", 21, false) -- and their Rend
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "their shout does what yours would")
    eq(w:icon("ActionButton2"), "check", "their bleed is theirs: yours would add to it")
    eq(ns.db.learned["Demoralizing Shout"].exact, true, "the effect carries the spell's name, whoever cast it")
    eq(ns.db.learned["Demoralizing Shout"].duration, nil, "how long theirs lasts says nothing of yours")
    eq(ns.db.learned.Rend, nil, "and nothing is learned from an effect that does not count")

    w:removeAura(boar, "Demoralizing Shout")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "gone again")

    for _ = 1, 5 do
        w:applyAura(boar, "Sunder Armor", 30, false, nil, nil, { shared = true, stacks = 5 })
    end
    w:advance(0.3)
    eq(w:icon("ActionButton3"), "cross", "five stacks, none of them yours")

    w:slash("debug")
    check(w:drain():find("Sunder Armor x5, 30s left (another player's)", 1, true), "/se debug says whose it is")
    Clean(w)
end)

test("others: your own effect is the one that counts while both are there", function()
    -- A client on which every player's Demoralizing Shout is an effect of its
    -- own on the enemy, though only one of them does anything.
    local w, ns, boar = Party(nil, DEMO)
    w:applyAura(boar, "Demoralizing Shout", 45, false)
    w:advance(10)
    w:applyAura(boar, "Demoralizing Shout", 45, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(ns.db.learned["Demoralizing Shout"].duration, 45, "yours is what its length is learned from")
    w:advance(36)
    eq(w:icon("ActionButton1"), "cross", "theirs has run out and yours has not")
    w:advance(10)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("others: in a fight, a group member's cast of a skill you both have is followed by what the enemy reports", function()
    local w, ns, boar, warrior = Party(nil, DEMO, REND)
    Open(w)
    eq(w:icon("ActionButton1"), "check")

    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "their shout landed on the boar")
    w:partyCast(warrior, REND)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check", "their Rend is theirs: yours is still worth casting")
    w:advance(29)
    eq(w:icon("ActionButton1"), "cross", "theirs is given two thirds of the time yours lasts")
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check")

    w:partyCast(warrior, DEMO, { miss = true })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "nothing changed on the boar, so theirs left nothing: no cast of theirs is taken on trust")

    w:partyCast(warrior, DEMO, { first = "effect" })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the change may be reported just before the cast, in the same moment")

    local others = ns.db.report.others
    eq(others.casts, 4, "every cast of theirs that was heard")
    eq(others.named, 4, "with a spell that could be read, during the fight")
    eq(others.unnamed, 0)
    eq(others.calm, 0)
    eq(others.followed, 3, "the shouts: a spell of yours that another player's copy counts for")
    eq(others.landed, 2)
    Clean(w)
end)

test("others: a group member's shout is not given the time yours lasts, which a talent may have made longer", function()
    -- Yours lasts 45 seconds. Theirs, without the talent, lasts 30.
    local w, ns, boar, warrior = Party(nil, DEMO, REND)
    warrior.lasts = { ["Demoralizing Shout"] = 30 }
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(29.5)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "theirs has run out, and the cross does not stay on after it")

    -- An effect that stacks is one effect that every caster adds to and
    -- renews, so theirs keeps the whole time.
    w, ns, boar, warrior = Party(nil, SUNDER, REND)
    Open(w)
    w:partyCast(warrior, SUNDER)
    w:advance(0.3)
    local left = Booked(ns, "Sunder Armor").left
    check(left > 29 and left < 30, "all of its 30 seconds: " .. tostring(left))
    Clean(w)
end)

test("others: once a member's own copy has been read, their casts are given what theirs lasts", function()
    for _, lasts in ipairs({ 45, 20 }) do
        local w, ns, boar, warrior = Party(nil, DEMO, REND)
        warrior.lasts = { ["Demoralizing Shout"] = lasts }
        -- Before the fight their shout is on the boar, and the game says who put it there.
        w:partyCast(warrior, DEMO)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross")
        local others = ns.db.report.others
        eq(others.read, 1, "how long theirs lasts was read once")
        eq(others.sourced, 1, "with who put it there")
        w:removeAura(boar, "Demoralizing Shout")
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "check")

        Open(w)
        w:partyCast(warrior, DEMO)
        w:advance(lasts - 0.5)
        eq(w:icon("ActionButton1"), "cross", "theirs lasts " .. lasts .. " seconds, and that is what it is given")
        w:advance(1)
        eq(w:icon("ActionButton1"), "check")
        w:slash("debug")
        check(w:drain():find("Another player's copy read for how long it lasts: 1, and with who put it there: 1.", 1,
            true), "/se debug says what was read")
        Clean(w)
    end

    -- A member whose copies were read to last different times is given the
    -- shortest of them, whichever was read last.
    local w, ns, boar, warrior = Party(nil, DEMO, REND)
    for _, lasts in ipairs({ 20, 45 }) do
        w:partyCast(warrior, DEMO, { lasts = lasts })
        w:advance(0.3)
        w:removeAura(boar, "Demoralizing Shout")
        w:advance(0.3)
    end
    eq(ns.db.report.others.sourced, 1, "the longer one told nothing new")
    Open(w)
    w:partyCast(warrior, DEMO, { lasts = 20 })
    w:advance(20.5)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("others: a copy that nobody is named for can make their casts shorter, and never longer", function()
    local w, ns, boar, warrior = Party({ noSource = true }, DEMO, REND)
    w:partyCast(warrior, DEMO) -- theirs lasts 45 seconds, as yours does
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "read off the boar while nothing is hidden")
    eq(ns.db.report.others.read, 1)
    eq(ns.db.report.others.sourced, 0, "the game did not say whose it was")
    w:removeAura(boar, "Demoralizing Shout")
    w:advance(0.3)
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(29.5)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "it may have been someone else's: two thirds of yours is all theirs is given")

    -- One that was read to last less than that is as long as any of theirs is given.
    w:leaveCombat()
    w:removeAura(boar, "Demoralizing Shout")
    w:advance(0.3)
    w:partyCast(warrior, DEMO, { lasts = 20 })
    w:advance(0.3)
    w:removeAura(boar, "Demoralizing Shout")
    w:advance(0.3)
    eq(ns.db.report.others.read, 2)
    -- A longer one read after it changes nothing: the shortest stands.
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    w:removeAura(boar, "Demoralizing Shout")
    w:advance(0.3)
    eq(ns.db.report.others.read, 2, "which told nothing new")
    w:enterCombat()
    w:partyCast(warrior, DEMO, { lasts = 20 })
    w:advance(19.5)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "twenty seconds, like the shortest that was read")

    -- Someone joins the group: whoever that copy was from may be gone.
    w:addPartyMember("Healer")
    w:advance(2)
    w:partyCast(warrior, DEMO)
    w:advance(29.5)
    eq(w:icon("ActionButton1"), "cross", "two thirds of yours again")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("others: what was read of a member is forgotten when the group changes", function()
    local w, ns, boar, warrior = Party(nil, DEMO, REND)
    w:partyCast(warrior, DEMO) -- theirs lasts 45 seconds
    w:advance(0.3)
    w:removeAura(boar, "Demoralizing Shout")
    w:removePartyMember(warrior)
    local fighter = w:addPartyMember("Fighter", { target = boar, lasts = { ["Demoralizing Shout"] = 30 } })
    eq(fighter.token, "party1", "the name the one who left went by")
    w:advance(0.3)
    Open(w)
    w:partyCast(fighter, DEMO)
    w:advance(29.5)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "what the first one's lasted says nothing of this one's")
    Clean(w)

    -- A client that does not tell when the group changes: then nothing is
    -- kept of who put a copy there, since a name may have changed hands.
    w, ns, boar, warrior = Party({ unknownEvents = { GROUP_ROSTER_UPDATE = true } }, DEMO, REND)
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    eq(ns.db.report.others.read, 1)
    eq(ns.db.report.others.sourced, 0)
    w:removeAura(boar, "Demoralizing Shout")
    w:advance(0.3)
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(30.5)
    eq(w:icon("ActionButton1"), "check", "two thirds of yours, though theirs was read to last as long")
    Clean(w)
end)

test("others: in a raid, a copy named by a member's party name is put down to the raid name their casts are heard under", function()
    local w, ns = Bar({ saved = Proven(), raid = true }, DEMO, REND)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    local warrior = w:addPartyMember("Warrior", { target = boar, subgroup = true })
    w:advance(0.3)
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    eq(boar.auras[1].source, warrior)
    eq(ns.db.report.others.sourced, 1)
    w:removeAura(boar, "Demoralizing Shout")
    w:advance(0.3)
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(44.5)
    eq(w:icon("ActionButton1"), "cross", "theirs was read to last 45 seconds")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check")

    -- Your own copy, read under everyone's effects, is not another player's.
    eq(ns.GroupToken("raid1"), nil, "raid1 is you")
    eq(ns.GroupToken("player"), nil)
    eq(ns.GroupToken("party1"), "raid2")
    eq(ns.GroupToken("raid2"), "raid2")
    eq(ns.GroupToken("target"), nil, "the boar is in nobody's group")
    Clean(w)
end)

test("others: a group member's lower rank of a spell goes by its name, and is given no longer than that rank lasts", function()
    local w, ns, boar, warrior = Party(nil, DEMO, REND)
    local LOWER = 11551
    w:addSpell(LOWER, {
        name = "Demoralizing Shout", harmful = false, helpful = false,
        description = "Reduces the melee attack power of all enemies within 10 yards by 30 for 21 sec.",
        effect = { area = true, duration = 14, shared = true },
    })
    Open(w)
    w:partyCast(warrior, LOWER)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "their shout, whatever rank of it they have")
    w:advance(13.2)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "two thirds of the 21 seconds their rank lasts for you, not of your 45")
    Clean(w)
end)

test("others: their shout taking the place of yours is theirs from then on", function()
    -- A client that lets your effects on the enemy be counted in a fight.
    local w, ns, boar, warrior = Party({ combatAuras = "ids" }, DEMO, REND)
    w:cast(DEMO)
    w:advance(1)
    w:cast(REND)
    w:advance(10)
    eq(w:icon("ActionButton1"), "cross")
    eq(w:icon("ActionButton2"), "cross")
    w:partyCast(warrior, DEMO)
    w:advance(0.5)
    eq(#boar.auras, 2, "the boar carries the shout once")
    eq(w:icon("ActionButton1"), "cross")
    eq(Booked(ns, "Demoralizing Shout").how, "another player's")
    local left = Booked(ns, "Demoralizing Shout").left
    check(left > 29 and left < 30, "and it is given what theirs is, from their cast: " .. tostring(left))
    eq(w:icon("ActionButton2"), "cross", "one effect of yours fewer on the boar is the shout, and not Rend")
    w:advance(8)
    eq(w:icon("ActionButton2"), "cross", "Rend has two seconds left")
    w:advance(3)
    eq(w:icon("ActionButton2"), "check")
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("others: a change that comes in another moment than their cast is not put down to it", function()
    local w, ns, boar, warrior = Party(nil, DEMO, REND)
    Open(w)
    w:partyCast(warrior, DEMO, { travel = 0.2 })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "so much changes on an enemy in a group that only the very moment counts")
    eq(ns.db.report.others.landed, 0)

    -- And a change in the moment of their cast is theirs, not that of a cast
    -- of yours that has been waiting.
    w:advance(30)
    w:cast(REND, SILENT_MISS)
    w:advance(0.2)
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "their shout")
    eq(w:icon("ActionButton2"), "check", "your Rend missed, and their shout does not pass for it")
    Clean(w)
end)

test("others: where the game keeps a group member's spell secret, their copy shows once your own cast renews it", function()
    local w, ns, boar, warrior = Party({ groupCasts = "secret" }, DEMO, REND)
    w:partyCast(warrior, REND) -- before the fight their spells can be read
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "which spell they cast could not be read")
    local others = ns.db.report.others
    eq(others.casts, 2)
    eq(others.calm, 1, "the one before the fight")
    eq(others.unnamed, 1, "and the saved report says what the game kept back")
    eq(others.named, 0)
    eq(others.followed, 0)

    w:cast(DEMO)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "your own cast is followed as ever")
    Clean(w)

    -- A client that sends nothing for anyone but you.
    w, ns, boar, warrior = Party({ groupCasts = "none" }, DEMO, REND)
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(ns.db.report.others, nil, "nothing was heard")
    w:slash("debug")
    check(w:drain():find("Casts heard from your group: none yet.", 1, true))
    Clean(w)
end)

test("others: another warrior's Sunder Armor adds to the stacks", function()
    local w, ns, boar, warrior = Party(nil, SUNDER, REND)
    local wolf = w:addMob("Wolf")
    w:showPlate(wolf)
    w:cast(SUNDER)
    w:advance(1.5)
    w:partyCast(warrior, SUNDER)
    w:advance(0.5)
    w:partyCast(warrior, SUNDER)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "three of five: one of yours and two of theirs")
    eq(Stacks(ns, "Sunder Armor"), 3)
    w:cast(SUNDER)
    w:advance(1.5)
    w:partyCast(warrior, SUNDER, { miss = true })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "four of five: their last one missed")
    eq(Stacks(ns, "Sunder Armor"), 4)
    w:partyCast(warrior, SUNDER)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "five between the two of you")

    -- They turn to the wolf. What they cast there is no longer on the boar.
    warrior.target = wolf
    w:partyCast(warrior, SUNDER)
    w:advance(0.5)
    w:target(wolf)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "one of five on the wolf, and it is theirs")
    eq(Stacks(ns, "Sunder Armor"), 1)
    w:slash("debug")
    local debug = w:drain()
    check(debug:find("Sunder Armor x1, ", 1, true) and debug:find("(another player's)", 1, true), debug)
    check(debug:find("Casts heard from your group: 5. With details hidden, the spell could be read for 5 and was "
        .. "kept secret for 0. Of a spell of yours: 5, seen to land: 4.", 1, true), debug)
    Clean(w)
end)

test("others: one report for two casts in the same moment goes to yours", function()
    local w, ns, boar, warrior = Party(nil, SUNDER, REND)
    w:cast(SUNDER)
    w:partyCast(warrior, SUNDER)
    w:advance(1.5)
    eq(ns.Tracker:Stacks(ns.KeyOf("target", "debuff"), "Sunder Armor", ns.Now()), 1,
        "counted low rather than high: two are on it")
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("others: a second warrior's shout on you in a fight", function()
    local w, ns, boar, warrior = Party(nil, RAGING, BLOCK, REND)
    eq(w:icon("ActionButton1"), "check")
    Open(w)
    w:partyCast(warrior, RAGING)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "their shout is on you, and yours would add nothing")

    -- A skill that only ever lands on its caster cannot have come from them,
    -- whatever changes on you in the moment they use it.
    w:partyCast(warrior, BLOCK)
    w:applyBuff("Mark of the Wild", 1800, false)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check", "their Shield Block is on them")
    Clean(w)
end)

test("others: in a raid a member's cast is heard once, and your own is not taken for someone else's", function()
    local w, ns = Bar({ saved = Proven(), raid = true }, SUNDER, REND)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    local warrior = w:addPartyMember("Warrior", { target = boar, subgroup = true })
    eq(warrior.token, "raid2", "raid1 is you")
    eq(warrior.partyToken, "party1", "and they are in your own party of five as well")
    w:advance(0.3)
    Open(w)
    w:partyCast(warrior, SUNDER)
    w:advance(0.5)
    eq(w.groupCastsSent, 2, "the game announces it under both of their names")
    eq(ns.db.report.others.casts, 1, "one cast")
    eq(ns.Tracker:Stacks(ns.KeyOf("target", "debuff"), "Sunder Armor", ns.Now()), 1, "and one stack")

    -- Your own casts are announced under your raid name too.
    w:partyCast(w.player, SUNDER, { miss = true })
    w:advance(0.5)
    eq(ns.db.report.others.casts, 1, "which is nobody else's cast")
    Clean(w)
end)

test("others: a client that only lists your own effects leaves another player's where it was put", function()
    local w, ns, boar, warrior = Party({ othersHidden = true }, DEMO, REND)
    w:applyAura(boar, "Demoralizing Shout", 45, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "theirs cannot be read")
    w:cast(DEMO, { quiet = true })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "yours can")
    w:removeAura(boar, "Demoralizing Shout")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")

    -- One of theirs that was followed through their cast in a fight stays in
    -- the books after it, until its time is up: nothing says it has gone.
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    w:leaveCombat()
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "it cannot be read, and is not taken to be gone for that")
    Clean(w)

    -- Where theirs can be read, the books follow what is read.
    w, ns, boar, warrior = Party(nil, DEMO, REND)
    w:cast(DEMO, { quiet = true })
    w:advance(46)
    eq(w:icon("ActionButton1"), "check", "yours was read by its name, and has run out")
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    w:removeAura(boar, "Demoralizing Shout")
    w:leaveCombat()
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "read, and gone")
    Clean(w)
end)

test("others: an effect the client still shows by name in a fight is read whoever put it there", function()
    local w, ns, boar, warrior = Party({ byName = { ["Demoralizing Shout"] = true, Rend = true }, groupCasts = "none" },
        DEMO, REND)
    Open(w)
    w:partyCast(warrior, DEMO)
    w:partyCast(warrior, REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "their shout, read by its name")
    eq(w:icon("ActionButton2"), "check", "their Rend is not asked after: only yours counts")
    eq(ns.db.learned["Demoralizing Shout"].duration, nil, "how long theirs lasts says nothing of yours")
    eq(ns.db.report.others.read, 1, "it is kept for their casts, though")
    eq(ns.db.report.others.sourced, 1, "with who put it there")
    local reads = ns.db.report.nameReads
    check(reads["Demoralizing Shout, anyone's"].found > 0, "what asking after everyone's gave is kept apart")
    eq(reads["Demoralizing Shout"].found, 0)
    eq(reads["Rend, anyone's"], nil)
    w:removeAura(boar, "Demoralizing Shout")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "and seen to go")
    Clean(w)
end)

test("others: your own cast landing where theirs was makes the effect yours again", function()
    local w, ns, boar, warrior = Party(nil, DEMO, REND)
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(5)
    eq(Booked(ns, "Demoralizing Shout").how, "another player's")
    w:cast(DEMO)
    w:advance(1.5)
    local booked = Booked(ns, "Demoralizing Shout")
    eq(booked.how, "the unit's effects changed when it was cast", "yours is on it now, whoever's it was")
    check(booked.left > 43 and booked.left < 44, "for as long as yours lasts: " .. booked.left)
    Clean(w)
end)

test("others: you and a group member shouting in the same moment leaves the shorter time of the two", function()
    for order = 1, 2 do
        local w, ns, boar, warrior = Party(nil, DEMO, REND)
        Open(w)
        if order == 1 then
            w:cast(DEMO)
            w:partyCast(warrior, DEMO)
        else
            w:partyCast(warrior, DEMO, { first = "effect" })
            w:cast(DEMO)
        end
        w:advance(1.5)
        eq(w:icon("ActionButton1"), "cross")
        local booked = Booked(ns, "Demoralizing Shout")
        -- Your cast is judged first by a change in its own frame: it landed.
        eq(booked.how, "the unit's effects changed when it was cast", "order " .. order)
        local casts = ns.db.report.casts
        check(casts[#casts]:find("Demoralizing Shout", 1, true) and casts[#casts]:find("changed, 0.00s after the cast",
            1, true), casts[#casts])
        -- Which of the two shouts is on the boar now is not told, and theirs
        -- may not last as long as yours.
        check(booked.left > 28 and booked.left < 29, "order " .. order .. ": " .. booked.left)
        w:advance(27)
        eq(w:icon("ActionButton1"), "cross")
        w:advance(2)
        eq(w:icon("ActionButton1"), "check", "thirty seconds after the two casts")
        w:advance(2)
        eq(ns.db.learned["Demoralizing Shout"].late, nil, "and that nothing was reported just then is not held "
            .. "against the spell: it was not known to end then")
        Clean(w)
    end

    -- A moment apart, each is judged by the change in its own frame, and the
    -- later one is the one on the boar.
    local w, ns, boar, warrior = Party(nil, DEMO, REND)
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(0.1)
    w:cast(DEMO)
    w:advance(1.5)
    local booked = Booked(ns, "Demoralizing Shout")
    eq(booked.how, "the unit's effects changed when it was cast")
    check(booked.left > 43 and booked.left < 44, "yours, for all of its time: " .. booked.left)
    Clean(w)

    -- Theirs is known to last longer than yours: yours is still the shorter
    -- of the two, and the one the books go by.
    w, ns, boar, warrior = Party(nil, DEMO, REND)
    warrior.lasts = { ["Demoralizing Shout"] = 60 }
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    w:removeAura(boar, "Demoralizing Shout")
    w:advance(0.3)
    Open(w)
    w:cast(DEMO)
    w:partyCast(warrior, DEMO)
    w:advance(1.5)
    booked = Booked(ns, "Demoralizing Shout")
    check(booked.left > 43 and booked.left < 44, "45 seconds of yours, not 60 of theirs: " .. booked.left)
    Clean(w)

    -- And a different skill of theirs in the same moment takes nothing from yours.
    w, ns, boar, warrior = Party(nil, DEMO, SUNDER)
    Open(w)
    w:cast(DEMO)
    w:partyCast(warrior, SUNDER)
    w:advance(1.5)
    booked = Booked(ns, "Demoralizing Shout")
    eq(booked.how, "the unit's effects changed when it was cast")
    check(booked.left > 43 and booked.left < 44, "their Sunder Armor is not your shout: " .. booked.left)
    Clean(w)
end)

test("others: when another player's copy runs out is not held against the spell", function()
    local w, ns, boar, warrior = Party(nil, DEMO, REND)
    Open(w)
    w:partyCast(warrior, DEMO) -- theirs lasts 45 seconds, and is given 30
    w:advance(29.5)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(3)
    eq(w:icon("ActionButton1"), "check")
    local learned = ns.db.learned["Demoralizing Shout"] or {}
    eq(learned.late, nil, "nothing was reported when the books had it ending, and nothing was owed")
    eq(learned.due, nil)
    Clean(w)
end)

test("others: an effect of another kind that happens to share a skill's name is not taken for its copy", function()
    local w, ns, boar, warrior = Party(nil, DEMO, REND, BLOCK)
    -- Someone's buff on you, by the name of your debuff, lasting ten seconds.
    w:applyAura(w.player, "Demoralizing Shout", 10, false, nil, true)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "the boar has no Demoralizing Shout")
    local others = ns.db.report.others
    eq(others and others.read or 0, 0, "and that buff says nothing of how long the debuff lasts")
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(12)
    eq(w:icon("ActionButton1"), "cross", "their shout is still given two thirds of yours")
    Clean(w)
end)

test("/se stacks, /se anyone and /se mine set by hand what the tooltip is read for", function()
    local w, ns, boar = Party(nil, SUNDER, REND)
    w:drain()
    w:slash("list")
    local list = w:drain()
    check(list:find("Sunder Armor|r puts a debuff that lasts 30 seconds on your target. It has an icon because its "
        .. "tooltip describes a debuff that lasts for a while. Its effect can have up to 5 stacks. The addon read this "
        .. "from the skill's tooltip. The icon treats another player's Sunder Armor like your own.", 1, true), list)
    local rend = "Rend|r puts a debuff that lasts 21 seconds on your target. It has an icon because its tooltip "
        .. "describes a debuff that lasts for a while."
    check(list:find(rend .. "\n", 1, true) or list:sub(-#rend) == rend,
        "Rend is your own, and does not stack: " .. list)

    w:slash("stacks Sunder Armor 3")
    check(w:drain():find("The effect of Sunder Armor can now have up to 3 stacks. The icon shows the green check "
        .. "until all 3 are there.", 1, true))
    eq(ns.db.spells["Sunder Armor"].stacks, 3)
    for _ = 1, 3 do
        w:applyAura(boar, "Sunder Armor", 30, true, nil, nil, { shared = true, stacks = 5 })
    end
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "three is all of it now")
    w:slash("stacks sunder armor auto")
    check(w:drain():find("The addon works out by itself again how many stacks the effect of Sunder Armor can have, "
        .. "from the game and from the skill's tooltip.", 1, true))
    eq(ns.db.spells["Sunder Armor"], nil, "nothing is left of the choice")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "three of five")
    eq(Stacks(ns, "Sunder Armor"), 3)
    w:slash("stacks Sunder Armor 1")
    check(w:drain():find("The effect of Sunder Armor is now set as one that does not stack.", 1, true))
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "there, and that is all it can be")
    w:slash("list")
    list = w:drain()
    check(list:find("Sunder Armor|r puts a debuff that lasts 30 seconds on your target.", 1, true)
        and not list:match("Sunder Armor|r[^\n]*stacks"), "and /se list no longer says it stacks: " .. list)
    w:slash("stacks Rend 4")
    w:applyAura(boar, "Rend", 21, true)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check", "a skill whose tooltip says nothing of stacks can be given some")
    eq(Stacks(ns, "Rend"), 1, "one of the four it was given")

    w:slash("stacks Sunder Armor lots")
    check(w:drain():find("Type the most stacks the effect can have as a whole number from 1 to 100", 1, true))
    w:slash("stacks Sunder Armor 2.5")
    check(w:drain():find("Type the most stacks the effect can have as a whole number", 1, true))
    w:slash("stacks Sunder Armor 0")
    check(w:drain():find("Type the most stacks the effect can have as a whole number", 1, true))
    w:slash("stacks")
    check(w:drain():find("Type the skill's name and then the most stacks its effect can have. For example: /se stacks "
        .. "Sunder Armor 5", 1, true))
    eq(ns.db.spells["Sunder Armor"].stacks, 1, "none of which changed anything")

    -- Whose effect counts.
    w:removeAura(boar, "Rend")
    w:applyAura(boar, "Rend", 21, false)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check", "another warrior's Rend does not count by itself")
    w:slash("anyone Rend")
    check(w:drain():find("The icon for Rend now treats another player's Rend like your own.", 1, true))
    w:advance(0.3)
    check(Booked(ns, "Rend") and Booked(ns, "Rend").how == "another player's", "now it does: it is in the books as theirs")
    eq(w:icon("ActionButton2"), "check", "one of the four stacks it was given")
    w:slash("mine Rend")
    check(w:drain():find("The icon for Rend now only looks for your own Rend. Another player's is ignored.", 1, true))
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check", "and now it does not again")
    w:slash("mine Sunder Armor")
    w:drain()
    eq(ns.db.spells["Sunder Armor"].shared, false)
    w:removeAura(boar, "Sunder Armor")
    for _ = 1, 5 do
        w:applyAura(boar, "Sunder Armor", 30, false, nil, nil, { shared = true, stacks = 5 })
    end
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the other way round: theirs no longer counts for Sunder Armor")
    w:slash("auto Sunder Armor")
    w:drain()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "back to what the tooltip says: theirs counts, and it is five of five")

    w:slash("help")
    local help = w:drain()
    check(help:find("/se stacks <skill> <number | auto> - sets the most stacks a skill's effect can have", 1, true), help)
    check(help:find("/se anyone <skill> | mine <skill> - counts another player's effect like your own, or ignores it",
        1, true), help)
    Clean(w)
end)

test("/se mine in the middle of a fight drops another player's effect from the books", function()
    local w, ns, boar, warrior = Party(nil, DEMO, REND)
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "their shout")
    eq(w:icon("ActionButton2"), "cross", "your Rend")
    w:slash("mine Demoralizing Shout")
    w:drain()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "theirs no longer counts, and nothing can be read to say so")
    eq(w:icon("ActionButton2"), "cross", "what is yours stays")
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "and their next one is not followed")
    w:cast(DEMO)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "your own is")
    w:slash("mine Demoralizing Shout")
    w:drain()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "and saying it again takes nothing of yours away")
    Clean(w)
end)

test("others: two other players' copies of one effect: the one that lasts longest counts", function()
    for order = 1, 2 do
        local w, ns, boar = Party(nil, DEMO)
        local first, second = order == 1 and 12 or 40, order == 1 and 40 or 12
        w:applyAura(boar, "Demoralizing Shout", first, false, nil, nil, { caster = "one warrior" })
        w:applyAura(boar, "Demoralizing Shout", second, false, nil, nil, { caster = "another" })
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross")
        local left
        for _, effect in ipairs(ns.Tracker:Describe(ns.Now())) do
            left = effect.left
        end
        check(left and left > 39 and left < 40, "it is the longer one that is followed: " .. tostring(left))
        Clean(w)
    end
end)

test("others: when another player's copy ends says nothing about your spell", function()
    local w, ns, boar = Party(nil, DEMO, REND)
    w:applyAura(boar, "Demoralizing Shout", 20, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    Open(w)
    w:advance(20)
    eq(w:icon("ActionButton1"), "check", "theirs ran out when the game said it would")
    eq(ns.db.learned["Demoralizing Shout"].due, nil, "which is not put down as your spell's effect ending on time")

    -- They renew it unseen, so it does not end when it was read to.
    w:leaveCombat()
    w:applyAura(boar, "Demoralizing Shout", 20, false)
    w:advance(0.3)
    Open(w)
    boar.auras[1].expirationTime = boar.auras[1].expirationTime + 30
    w:advance(22)
    eq(ns.db.learned["Demoralizing Shout"].late, nil, "nor as one that went unreported")
    Clean(w)
end)

test("others: where the game reports no changes, a group member's cast is not taken to have landed, though yours is", function()
    local doubt = { doubt = { player = BUILD, target = BUILD, softenemy = BUILD, plate = BUILD } }
    local w, ns, boar, warrior = Party({ saved = doubt, auraEvents = "calm" }, DEMO, REND)
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "nothing is taken on trust for a cast that is not yours")
    eq(ns.db.report.others.followed, 0, "there was no unit to wait for")
    w:cast(DEMO)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "your own is taken to land where nothing can be seen")
    Clean(w)
end)

test("others: a change that went to a group member's cast is not taken back by a cast of yours announced after it", function()
    local w, ns, boar, warrior = Party(nil, DEMO, REND)
    Open(w)
    -- Rend is sent, their shout lands a moment later, and then Rend is
    -- announced, and has missed.
    w.effects[#w.effects + 1] = { at = w.clock + 0.1, run = function()
        w:partyCast(warrior, DEMO)
    end }
    w:cast(REND, { miss = true, castTime = 0.2 })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "their shout")
    eq(w:icon("ActionButton2"), "check", "which does not pass for your Rend")
    Clean(w)
end)

test("others: a skill with no tooltip to read counts as your own until you say otherwise", function()
    local w = World()
    w:addSpell(900, { name = "Mystery Mark", harmful = true })
    w:addButton("ActionButton1", 1, 900)
    local ns = w:load()
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    w:slash("track Mystery Mark")
    w:applyAura(boar, "Mystery Mark", 30, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "another player's, and nothing says a unit carries it only once")
    w:slash("anyone Mystery Mark")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    w:drain()
    Clean(w)
end)

test("others: an effect of yours that is not on the books is still told from another player's when casts are counted", function()
    -- A client that lets your effects on the enemy be counted in a fight. The
    -- boar carries your Rend, a bleed of yours that no skill on the bars
    -- stands for, and another warrior's shout.
    local w, ns, boar = Party({ combatAuras = "ids" }, DEMO, REND, MARK)
    w:applyAura(boar, "Demoralizing Shout", 45, false)
    w:advance(0.3)
    w:cast(REND)
    w:advance(1)
    w:applyAura(boar, "Deep Wounds", 12, true)
    w:advance(1)
    w:cast(MARK, SILENT_MISS)
    w:advance(3.5)
    local casts = ns.db.report.casts
    check(casts[#casts]:find("Hunter's Mark", 1, true) and casts[#casts]:find("unclear", 1, true),
        "two effects of yours and one on the books: the count cannot say the Mark missed. " .. casts[#casts])
    Clean(w)
end)

test("/se when says and sets when the icons appear", function()
    local w, ns = Simple()
    w:drain()
    w:slash("when")
    local said = w:drain()
    check(said:find("The icons appear always.", 1, true), "with nothing after it, it says how things are: " .. said)
    check(said:find("To change that, type /se when always, /se when combat", 1, true), "and how to change them: " .. said)
    check(said:find("/se when combat (when you are in combat) or /se when group (when you or your group are in combat).",
        1, true), "in the words on the buttons of the settings: " .. said)

    w:slash("when group")
    eq(ns.db.appear, "group")
    check(w:drain():find("The icons now appear when you or your group are in combat.", 1, true))
    w:slash("when combat")
    eq(ns.db.appear, "combat")
    check(w:drain():find("The icons now appear when you are in combat.", 1, true))
    w:slash("when party")
    eq(ns.db.appear, "group", "party is another word for the group")
    w:slash("when combat")
    w:slash("when raid")
    eq(ns.db.appear, "group", "and so is raid")
    w:drain()

    w:slash("when sometimes")
    eq(ns.db.appear, "group", "a word it does not know changes nothing")
    check(w:drain():find("type /se when always, /se when combat (when you are in combat) or /se when group", 1, true))
    w:slash("when target")
    eq(ns.db.appear, "group", "nor does the choice that earlier versions had")
    check(w:drain():find("type /se when always, /se when combat (when you are in combat) or /se when group", 1, true),
        "it is told the three there are")
    eq(ns.SetAppear("target"), false, "and nothing else in the addon can set that choice either")
    eq(ns.db.appear, "group")
    w:slash("")
    local help = w:drain()
    check(help:find("/se when <always | combat | group> - sets when the icons appear", 1, true),
        "the list of commands names the same three: " .. help)
    w:slash("when ALWAYS")
    eq(ns.db.appear, "always", "capitals do not matter")

    w:slash("off")
    w:drain()
    w:slash("on")
    check(w:drain():find("The icons are on. They appear always, and only on skills you can use right now.", 1, true),
        "/se on says when to expect them")
    Clean(w)
end)

test("a saved choice of when that makes no sense goes back to the default", function()
    for _, bad in ipairs({ "sometimes", 7, false }) do
        local w = World()
        w:addButton("ActionButton1", 1, REND)
        local ns = w:load({ appear = bad })
        eq(ns.db.appear, "group", "saved as " .. tostring(bad))
        Clean(w)
    end
end)

test("icons that an earlier version showed when targeting an enemy now show when you or your group are in combat", function()
    -- "When targeting an enemy" was the default until 0.3.8, so this is what
    -- most saved settings hold.
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton3", 3, SHOUT)
    local ns = w:load({ appear = "target", version = 2, corner = "BOTTOM" })
    eq(ns.db.appear, "group", "the part of the old choice that is kept: all through a fight")
    eq(ns.db.corner, "BOTTOM", "the other settings are left alone")
    eq(w:drain(), "", "and nothing is said about it in chat")

    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "an enemy targeted before the fight no longer brings the icons up")
    eq(w:icon("ActionButton3"), nil)
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "the fight does")
    eq(w:icon("ActionButton3"), "check")

    -- The settings show the choice it became.
    local view = w:openSettings().view
    eq(view.appear.picked, "group")
    eq(view.appear.buttons.target, nil, "and no longer offer the old one")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Immune enemies
--
-- An enemy that is immune to a skill's effect is no reason to use the skill:
-- it is left out when the skill is judged, and with nobody else to judge it
-- on that is the red X. An enemy is only taken to be immune on the game's own
-- word, said of it in the very moment a cast of yours went to it.
--------------------------------------------------------------------------------

--- A world with Rend, Sunder Armor and Demoralizing Shout on the first three
--- buttons, a fire elemental that is immune to Rend targeted with its
--- nameplate showing, and reports known to arrive.
local function Elemental(options)
    options = options or {}
    options.saved = options.saved or Proven()
    local w, ns = Bar(options, REND, SUNDER, DEMO)
    local elemental = w:addMob("Fire Elemental", { immune = { Rend = true } })
    w:showPlate(elemental)
    w:target(elemental)
    w:advance(0.3)
    return w, ns, elemental
end

--- What a session finds saved when reports are known to arrive and the
--- skills on these bars have long been seen to leave their effects: a cast
--- or two that leave nothing do not cost one of them its icon.
local function Seasoned()
    local saved = Proven()
    saved.learned = {
        Rend = { casts = 12, hits = 12 },
        ["Sunder Armor"] = { casts = 12, hits = 12 },
        ["Thunder Clap"] = { casts = 12, hits = 12 },
    }
    return saved
end

--- The same, with those skills known to show on their target in the very
--- frame of their cast, which is what a best guess about a cast of one goes
--- by.
local function Framed()
    local saved = Seasoned()
    for _, learned in pairs(saved.learned) do
        learned.prompt, learned.tardy, learned.instant, learned.lag, learned.timed = 12, 0, 12, 0, 5
    end
    return saved
end

--- The effect is still in the books on a best guess, from a cast that is
--- taken to have landed (`which` is "landed") or to have left nothing
--- ("missed"): nothing has settled it since.
local function Guessed(ns, name, which, why)
    local booked = Booked(ns, name)
    eq(booked and booked.how or "not in the books", "a best guess: the game said two things about the cast, which is "
        .. "taken to have " .. (which == "missed" and "left nothing" or "landed"), why)
end

--- How the best guesses of the session went, from the saved report: how many
--- casts were taken to have landed, how many to have left nothing, and how
--- many went by `why`.
local function Guesses(ns, why)
    local guesses = ns.db.report.guesses or { landed = 0, nothing = 0, by = {} }
    return guesses.landed, guesses.nothing, guesses.by[why] or 0
end

--- What the addon keeps of a kind of creature being immune to a spell.
local function Kept(ns, spell, mob)
    local kinds = ns.db.immune[spell]
    return kinds and kinds["#" .. mob.kind] or nil
end

--- The last line of a list in the saved report, or "".
local function Last(lines)
    return lines and lines[#lines] or ""
end

--- Another creature walks up: in sight, and targeted.
local function Meet(w, name, fields)
    local mob = w:addMob(name, fields)
    w:showPlate(mob)
    w:target(mob)
    w:advance(0.3)
    return mob
end

test("immune: an enemy the game calls immune to a skill gets the red X on it, and its kind after the second time", function()
    local w, ns, elemental = Elemental()
    eq(w:icon("ActionButton1"), "check", "nothing is known of it yet")
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the game said it is immune: casting Rend again changes nothing")
    eq(w:icon("ActionButton2"), "check", "which says nothing of Sunder Armor")
    eq(w:icon("ActionButton3"), "check")
    eq(Booked(ns, "Rend"), nil, "no Rend is on it")
    local report = ns.db.report
    check(Last(report.casts):find("Rend (debuff, hidden, waited for a report): immune; the game said IMMUNE", 1, true),
        Last(report.casts))
    eq(report.verdicts.immune, 1)
    check(Last(report.combat.immune):find("in the moment of Rend, said just after the cast was announced: taken as its "
        .. "answer", 1, true), Last(report.combat.immune))
    check(Last(report.combat.learned):find("Rend on Fire Elemental: that enemy is left out from now on, and its kind "
        .. "once this is proven or said of the kind again", 1, true), Last(report.combat.learned))
    eq(Kept(ns, "Rend", elemental).seen, 1)
    eq(Kept(ns, "Rend", elemental).name, "Fire Elemental")
    eq(report.combat.target.heard, 1)
    eq(report.combat.plate.heard, 1, "said once for each name the enemy goes by")
    eq(report.combat.words.IMMUNE, 2)
    check(report.combat.listening > 40, "listened for on your target, your soft target and the nameplates")
    eq(report.combat.kinds.calm.number, 1, "and the game named the elemental's kind by its number")

    -- The X does not give way to the check again after a while: an
    -- elemental that does not bleed will not start to.
    w:advance(11)
    eq(w:icon("ActionButton1"), "cross", "eleven seconds on")
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross", "and after twelve, which is how long the X once held")
    w:advance(120)
    eq(w:icon("ActionButton1"), "cross", "and two minutes on")
    eq(Kept(ns, "Rend", elemental).seen, 1, "its kind has been called immune once so far")

    w:cast(REND) -- through the red X
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(Kept(ns, "Rend", elemental).seen, 2, "said again on another occasion: that is its kind")
    check(Last(report.combat.learned):find("its kind is counted on as immune from now on (said 2 times)", 1, true),
        Last(report.combat.learned))
    w:advance(60)
    eq(w:icon("ActionButton1"), "cross", "and it stays")

    -- The next one of its kind is known for it before the first cast.
    Meet(w, "Fire Elemental", { immune = { Rend = true } })
    eq(w:icon("ActionButton1"), "cross", "another fire elemental")
    eq(w:icon("ActionButton2"), "check")
    Meet(w, "Boar")
    eq(w:icon("ActionButton1"), "check", "a boar is another kind of creature")
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "and bleeds")
    check(Booked(ns, "Rend"), "Rend is on the boar")
    Clean(w)
end)

test("immune: two creatures of a kind, each called immune once, make it their kind", function()
    local w, ns, first = Elemental()
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    local second = Meet(w, "Fire Elemental", { immune = { Rend = true } })
    eq(w:icon("ActionButton1"), "check", "one word about the first is not counted on for the second")
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(Kept(ns, "Rend", second).seen, 2)
    w:advance(20)
    eq(w:icon("ActionButton1"), "cross", "long after the one word about it: its kind is known now")
    w:target(first)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "and so is the first one's")
    Clean(w)
end)

test("immune: said again of the same enemy within the first while, it is one occasion and not two", function()
    local w, ns, elemental = Elemental()
    w:cast(REND)
    w:advance(5)
    w:cast(REND) -- through the red X
    w:advance(0.3)
    eq(Kept(ns, "Rend", elemental).seen, 1, "the same shield could be up both times")
    check(Last(ns.db.report.combat.learned):find("Rend on Fire Elemental: said again of the same enemy", 1, true),
        Last(ns.db.report.combat.learned))
    w:advance(12.5)
    eq(w:icon("ActionButton1"), "cross", "and the X stays on that enemy all the same")
    Meet(w, "Fire Elemental", { immune = { Rend = true } })
    eq(w:icon("ActionButton1"), "check", "the next one of its kind is not known for it yet")
    Clean(w)
end)

test("immune: a cast that leaves nothing is not taken for immunity without the game's word", function()
    -- A client that does not say what a cast did to an enemy.
    local w, ns = Elemental({ saved = Seasoned(), combatWords = "none" })
    for cast = 1, 5 do
        w:cast(REND)
        w:advance(2)
        eq(w:icon("ActionButton1"), "check", "cast " .. cast .. " showed nothing, as a miss does")
    end
    eq(next(ns.db.immune), nil, "nothing is kept of it")
    eq(#ns.Tracker:Immunities(ns.Now()), 0)
    local report = ns.db.report
    eq(report.verdicts.immune, nil)
    check(report.combat.listening > 40, "the addon was listening")
    eq(report.combat.target.heard, 0, "and heard nothing")
    Clean(w)
end)

test("immune: a miss, a dodge or a resist is the game's word for a cast that left nothing, and not immunity", function()
    local w, ns = Simple({ saved = Seasoned() })
    w:cast(REND)
    w:advance(22)
    local report
    for _, word in ipairs({ "MISS", "DODGE", "PARRY", "RESIST", "EVADE", "DEFLECT" }) do
        w:cast(REND, { miss = true, word = word })
        w:advance(2)
        eq(w:icon("ActionButton1"), "check", word)
        report = ns.db.report
        check(Last(report.casts):find("Rend (debuff, hidden, waited for a report): missed; the game said " .. word,
            1, true), Last(report.casts))
    end
    eq(next(ns.db.immune), nil)
    eq(report.combat.words.DODGE, 2, "heard under both of the boar's names")
    eq(#report.combat.immune, 0)
    eq(#report.combat.learned, 0)

    -- A hit is no word for a cast that left nothing: it is not put down to the cast.
    w:cast(REND)
    w:said(w.tokens.target, "WOUND", "CRITICAL")
    w:advance(0.5)
    check(Last(report.casts):find("Rend (debuff, hidden, waited for a report): changed, 0.00s after the cast", 1, true),
        Last(report.casts))
    check(not Last(report.casts):find("the game said", 1, true), Last(report.casts))
    eq(report.combat.words.WOUND, 2)

    -- Nor is a heal on the enemy.
    w:advance(22)
    w:cast(REND)
    w:said(w.tokens.target, "HEAL")
    w:advance(0.5)
    check(Last(report.casts):find("Rend (debuff, hidden, waited for a report): changed, 0.00s after the cast", 1, true),
        Last(report.casts))
    check(not Last(report.casts):find("the game said", 1, true), Last(report.casts))
    eq(report.combat.words.HEAL, 2)
    Clean(w)
end)

test("immune: an enemy seen to carry the effect after all is not immune, and its kind is never counted as immune again", function()
    local w, ns, elemental = Elemental()
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(Kept(ns, "Rend", elemental).seen, 1)

    -- It was a shield that nothing else showed up, and the shield is gone.
    -- Rend is used through the red X.
    elemental.immune = nil
    w:advance(12.5)
    eq(w:icon("ActionButton1"), "cross", "nothing has said that it was a shield")
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "Rend is on it now")
    check(Booked(ns, "Rend"), "in the books")
    eq(Kept(ns, "Rend", elemental).passes, true, "what was kept of its kind now says that its immunity comes and goes")
    eq(Kept(ns, "Rend", elemental).seen, nil)
    local report = ns.db.report
    check(Last(report.combat.learned):find("Rend on Fire Elemental: seen to carry it after all, so its kind is not "
        .. "counted as immune", 1, true), Last(report.combat.learned))
    w:advance(21.5)
    eq(w:icon("ActionButton1"), "check", "Rend has run out")

    -- The shield is up again. Of an enemy that has carried the effect, nothing is kept.
    elemental.immune = { Rend = true }
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "this will pass, so the skill stays worth a try")
    check(Last(report.combat.learned):find("Rend on Fire Elemental: it has carried the effect before, so this will "
        .. "pass: nothing kept", 1, true), Last(report.combat.learned))
    eq(#ns.Tracker:Immunities(ns.Now()), 0)

    -- Nor of another one of its kind, shielded from the first cast on.
    Meet(w, "Fire Elemental", { immune = { Rend = true } })
    for cast = 1, 2 do
        w:cast(REND)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "check", "cast " .. cast .. " at the second one")
        check(Last(report.combat.learned):find("Rend on Fire Elemental: its kind has carried the effect before, so "
            .. "this will pass: nothing kept", 1, true), Last(report.combat.learned))
        w:advance(13)
    end
    eq(#ns.Tracker:Immunities(ns.Now()), 0)
    w:slash("immune")
    check(w:drain():find("No enemy has been found immune to one of your skills yet.", 1, true),
        "/se immune does not list a kind whose immunity comes and goes")
    Clean(w)

    -- And that is kept for the sessions after this one.
    local saved = w.env.StatusEfficiencyDB
    local w2, ns2, later = Elemental({ saved = saved })
    for cast = 1, 2 do
        w2:cast(REND)
        w2:advance(0.3)
        eq(w2:icon("ActionButton1"), "check", "next session, cast " .. cast)
        w2:advance(13)
    end
    eq(Kept(ns2, "Rend", later).passes, true)
    Clean(w2)
end)

test("immune: a kind counted on as immune is given up the moment the skill is seen to land on one", function()
    local saved = Proven()
    saved.immune = { Rend = { ["#1001"] = { seen = 2, name = "Fire Elemental" } } }
    local w, ns, elemental = Elemental({ saved = saved })
    eq(elemental.kind, 1001)
    elemental.immune = nil -- these do bleed after all
    eq(w:icon("ActionButton1"), "cross", "known for it from an earlier session")
    w:cast(REND) -- through the red X
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "now because Rend is on it")
    check(Booked(ns, "Rend"), "in the books")
    eq(Kept(ns, "Rend", elemental).passes, true)
    w:advance(21.5)
    eq(w:icon("ActionButton1"), "check", "and when it has run out the skill is worth casting again")
    Meet(w, "Fire Elemental")
    eq(w:icon("ActionButton1"), "check", "on the next one of its kind as well")
    Clean(w)
end)

test("immune: an enemy with the effect on it, whoever put it there, is not immune to it", function()
    local w, ns, elemental = Elemental()
    ns.SetAppear("always")
    elemental.immune = nil
    -- Not in a fight, where effects can be read: a Rend of yours is on the
    -- elemental that no cast was seen to leave there.
    w:applyAura(elemental, "Rend", 21, true)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "read off the elemental")
    w:advance(21.5)
    eq(w:icon("ActionButton1"), "check", "and gone again")

    -- So when the game calls it immune to Rend later, that will pass.
    elemental.immune = { Rend = true }
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(#ns.Tracker:Immunities(ns.Now()), 0)
    eq(Kept(ns, "Rend", elemental).passes, true)
    check(Last(ns.db.report.combat.learned):find("Rend on Fire Elemental: it has carried the effect before, so this "
        .. "will pass: nothing kept", 1, true), Last(ns.db.report.combat.learned))

    -- A kind like that is not one of the immune ones /se immune forget counts.
    w:slash("immune forget")
    check(w:drain():find("The list of immune enemies was already empty.", 1, true), "none was kept as immune")
    eq(next(ns.db.immune), nil, "though what was kept of it is gone with the rest")
    Clean(w)
end)

test("immune: someone else's cast of the skill seen to land on an enemy shows that it is not immune", function()
    local w, ns, boar, warrior = Party(nil, REND, SUNDER)
    boar.immune = { ["Sunder Armor"] = true }
    w:cast(SUNDER)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross", "the game called the boar immune to your Sunder Armor")
    eq(#ns.Tracker:Immunities(ns.Now()), 1)

    -- Whatever shielded it is gone, and the other warrior's Sunder Armor lands.
    boar.immune = nil
    w:advance(2)
    w:partyCast(warrior, SUNDER)
    w:advance(0.3)
    check(Booked(ns, "Sunder Armor"), "theirs is on the boar")
    eq(#ns.Tracker:Immunities(ns.Now()), 0, "so the boar is not immune to it")
    eq(w:icon("ActionButton2"), "check", "one of five: yours would add a stack")
    eq(Kept(ns, "Sunder Armor", boar).passes, true, "and its kind is known for an immunity that comes and goes")
    Clean(w)
end)

test("immune: a change on an enemy that died in the moment of the cast does not show that its kind takes the effect", function()
    local w, ns, first = Elemental({ saved = Seasoned() })
    first.immune = nil
    -- Somebody else's effect is on the elemental. Rend leaves nothing, and
    -- the elemental dies in that frame: all its effects go, which a client
    -- that does not say what changed reports like a cast landing.
    w:applyAura(first, "Corruption", 18, false)
    w:advance(1)
    w:cast(REND, { miss = true, word = false })
    w:kill(first)
    w:advance(2)
    w:hidePlate(first)

    -- The next one of its kind is immune, and the game's word for that counts.
    local second = Meet(w, "Fire Elemental", { immune = { Rend = true } })
    eq(w:icon("ActionButton1"), "check")
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(Kept(ns, "Rend", second).seen, 1)
    eq(Kept(ns, "Rend", second).passes, nil)
    Clean(w)
end)

test("immune: a kind seen to carry the effect is not learned as immune from one of its kind that is called immune", function()
    local w, ns, first = Elemental()
    first.immune = nil
    w:cast(REND)
    w:advance(0.5)
    check(Booked(ns, "Rend"), "Rend is on the first fire elemental")
    eq(next(ns.db.immune), nil, "nothing to keep yet: nobody called one of them immune")

    -- Another of its kind has a shield up.
    local second = Meet(w, "Fire Elemental", { immune = { Rend = true } })
    local report = ns.db.report
    for cast = 1, 2 do
        w:cast(REND)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "check", "cast " .. cast .. ": its kind takes Rend, so this will pass")
        check(Last(report.combat.learned):find("Rend on Fire Elemental: its kind has carried the effect before, so "
            .. "this will pass: nothing kept", 1, true), Last(report.combat.learned))
        w:advance(13)
    end
    eq(#ns.Tracker:Immunities(ns.Now()), 0)
    eq(Kept(ns, "Rend", second).passes, true, "and that is kept for later sessions")
    Clean(w)
end)

test("immune: /se debug names six of the enemies taken to be immune and counts the rest", function()
    local w, ns = Bar({ saved = Proven() }, CLAP)
    local all = {}
    for i = 1, 8 do
        all[i] = w:addMob("Stone Elemental", { immune = { ["Thunder Clap"] = true } })
        w:showPlate(all[i])
    end
    w:target(all[1])
    w:advance(0.5)
    w:cast(CLAP, { hits = all })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "nobody here will ever have it")
    eq(#ns.Tracker:Immunities(ns.Now()), 8)
    w:slash("debug")
    local debug = w:drain()
    local _, named = debug:gsub("Thunder Clap: Stone Elemental is taken to be immune", "")
    eq(named, 6)
    check(debug:find("    and 2 more", 1, true), debug)
    Clean(w)
end)

test("immune: a skill that hits every enemy leaves the immune ones out", function()
    local w, ns = Bar({ saved = Proven() }, CLAP, REND)
    local kobolds = { w:addMob("Kobold"), w:addMob("Kobold") }
    local elemental = w:addMob("Stone Elemental", { immune = { ["Thunder Clap"] = true } })
    local all = { kobolds[1], kobolds[2], elemental }
    for i = 1, #all do
        w:showPlate(all[i])
    end
    w:target(kobolds[1])
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")

    w:cast(CLAP, { hits = all })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "both kobolds have it, and the elemental was called immune")
    local report = ns.db.report
    check(Last(report.casts):find("Thunder Clap (debuff, hidden, waited for a report): changed x2, immune, 0.00s after "
        .. "the cast; the game said IMMUNE", 1, true), Last(report.casts))
    eq(Kept(ns, "Thunder Clap", elemental).seen, 1)

    -- The elemental stays left out, however long ago the game said so.
    w:advance(12.5)
    eq(w:icon("ActionButton1"), "cross", "the elemental is no reason to cast it again")
    w:cast(CLAP, { hits = all })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(Kept(ns, "Thunder Clap", elemental).seen, 2, "said again on another occasion: that is its kind")
    w:advance(29)
    eq(w:icon("ActionButton1"), "cross", "for as long as the kobolds carry it")
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "it has run out on the kobolds: worth casting for them")

    -- Another of its kind joins the fight, and is left out from the start.
    local second = w:addMob("Stone Elemental", { immune = { ["Thunder Clap"] = true } })
    second.engaged = true
    w:showPlate(second)
    all[#all + 1] = second
    w:cast(CLAP, { hits = all })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "two kobolds with it, two elementals that never will have it")
    eq(#report.combat.learned, 2, "said of a kind that is counted on already: nothing new to note")

    -- With only immune enemies left, there is nobody to cast it for.
    w:kill(kobolds[2])
    w:kill(kobolds[1])
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "only the elementals are left")
    w:target(elemental)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(w:icon("ActionButton2"), "check", "Rend is another matter: nothing was said of it")
    Clean(w)
end)

test("immune: an effect that stacks shows the red X on an immune enemy, not the check of a stack to add", function()
    local w, ns = Bar({ saved = Proven() }, SUNDER, ROAR)
    local golem = Meet(w, "Iron Golem", { immune = { ["Sunder Armor"] = true, ["Searing Roar"] = true } })
    eq(w:icon("ActionButton1"), "check")
    w:cast(SUNDER)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "no stack will ever be on it")
    eq(Stacks(ns, "Sunder Armor"), 0)

    -- An area skill that stacks: the golem is left out, and the kobold decides.
    local kobold = w:addMob("Kobold")
    w:showPlate(kobold)
    w:advance(0.3)
    local both = { golem, kobold }
    w:cast(ROAR, { hits = both })
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check", "one of two on the kobold: another cast adds a stack there")
    w:cast(ROAR, { hits = both })
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross", "two of two on the kobold, and the golem never will have any")
    Clean(w)
end)

test("immune: the game's word counts only in the moment of a cast of yours at that enemy", function()
    local w, ns, boar, warrior = Party({ saved = Seasoned() }, REND, SUNDER)
    Open(w)
    local report = ns.db.report

    -- Someone else's attack is called immune, a while after a cast of yours.
    w:said(boar, "IMMUNE")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    check(Last(report.combat.immune):find("2.00s after Rend, too far from it to be its answer", 1, true),
        Last(report.combat.immune))

    -- And with no cast of yours anywhere near.
    w:advance(6)
    w:said(boar, "IMMUNE")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    check(Last(report.combat.immune):find("with no cast of yours at that enemy", 1, true), Last(report.combat.immune))

    -- Two frames after a cast of yours that showed nothing is too late to be its answer.
    w:cast(REND, { miss = true, word = false })
    w:advance(0.1)
    w:said(boar, "IMMUNE")
    w:advance(2)
    eq(w:icon("ActionButton1"), "check")
    check(Last(report.combat.immune):find("0.10s after Rend, too far from it to be its answer", 1, true),
        Last(report.combat.immune))

    -- And two frames before one is too early.
    w:said(boar, "IMMUNE")
    w:advance(0.1)
    w:cast(REND, { miss = true, word = false })
    w:advance(2)
    eq(w:icon("ActionButton1"), "check")
    check(Last(report.combat.immune):find("0.10s before Rend, too far from it to be its answer", 1, true),
        Last(report.combat.immune))

    -- The other warrior's Rend is refused by an enemy that is immune to it. Yours was not cast.
    local elemental = Meet(w, "Fire Elemental", { immune = { Rend = true } })
    warrior.target = elemental
    w:advance(6)
    w:partyCast(warrior, REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the game did not say that of a cast of yours")
    check(Last(report.combat.immune):find("with no cast of yours at that enemy", 1, true), Last(report.combat.immune))

    eq(next(ns.db.immune), nil, "nothing was learned from any of it")
    eq(#ns.Tracker:Immunities(ns.Now()), 0)
    eq(#report.combat.learned, 0)
    eq(report.verdicts.immune, nil)
    Clean(w)
end)

test("immune: an enemy that changed in the moment it was called immune gets the X either way, and nothing is learned from the word", function()
    for _, first in ipairs({ "cast", "word" }) do
        local w, ns, boar = Party(nil, REND, SUNDER)
        -- Your Rend lands in the very moment someone else's attack is called immune.
        if first == "word" then
            w:said(boar, "IMMUNE")
        end
        w:cast(REND)
        if first == "cast" then
            w:said(boar, "IMMUNE")
        end
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", "it carries Rend or is immune to it, " .. first .. " first: the X either way")
        Guessed(ns, "Rend", "landed", "Rend is in the books, as a guess")
        eq(select(3, Guesses(ns, "immune")), 1, "by the icon being the same whichever it was")
        eq(next(ns.db.immune), nil, "and nothing is learned from the word")
        eq(#ns.Tracker:Immunities(ns.Now()), 0)
        local report = ns.db.report
        check(Last(report.combat.immune):find("in the moment of Rend, which was seen to land there just then: left open",
            1, true), Last(report.combat.immune))
        check(Last(report.casts):find("Rend (debuff, hidden, waited for a report): unsure, 0.00s after the cast; the "
            .. "game said IMMUNE", 1, true), Last(report.casts))
        eq(report.verdicts.immune, nil)
        eq(report.verdicts.unsure, 1)
        local learned = ns.db.learned.Rend
        eq(learned and learned.casts or 0, 0, "nor is the cast counted for Rend or against it, " .. first .. " first")

        -- Nor does that landing prove that the boar takes Rend: the game's
        -- word, said again with nothing to show for the cast, is its answer.
        w:advance(21.5)
        eq(w:icon("ActionButton1"), "check", "Rend ran out")
        boar.immune = { Rend = true }
        w:cast(REND)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross")
        eq(Kept(ns, "Rend", boar).seen, 1)
        Clean(w)
    end
end)

test("immune: a change a frame after the cast still leaves it open, and one after that is too late to", function()
    local w, ns, boar = Party(nil, REND, SUNDER)
    -- Called immune in the frame of the cast, and its effects change in the next.
    boar.immune = { Rend = true }
    w:cast(REND)
    w:advance(0.05)
    w:applyAura(boar, "Mortal Wounds", 10, false)
    w:advance(0.3)
    local report = ns.db.report
    check(Last(report.combat.immune):find("in the moment of Rend, which was seen to land there just then: left open",
        1, true), Last(report.combat.immune))
    eq(next(ns.db.immune), nil, "nothing is learned")
    eq(w:icon("ActionButton1"), "cross", "whether the change was the landing is not known: the X either way")
    Guessed(ns, "Rend", "landed")
    Clean(w)

    -- Two frames after: the game's word was the answer, and this is something else.
    w, ns, boar = Party(nil, REND, SUNDER)
    boar.immune = { Rend = true }
    w:cast(REND)
    w:advance(0.1)
    w:applyAura(boar, "Mortal Wounds", 10, false)
    w:advance(0.3)
    report = ns.db.report
    check(Last(report.combat.immune):find("in the moment of Rend, said just after the cast was announced: taken as its "
        .. "answer", 1, true), Last(report.combat.immune))
    eq(Kept(ns, "Rend", boar).seen, 1)
    eq(Booked(ns, "Rend"), nil, "no Rend in the books")
    eq(w:icon("ActionButton1"), "cross", "by the game's word")
    Clean(w)
end)

test("immune: called immune a frame after its effects changed with your cast, an enemy leaves open what the cast did", function()
    local w, ns, boar = Party(nil, REND, SUNDER)
    -- The icons are looked at every frame here, and the frames come faster
    -- than the game's word does: the cast is looked at between the change on
    -- the boar and the word. A cast at an enemy is not judged that soon,
    -- however plainly it showed.
    ns.db.interval = 0.01
    w:cast(REND)
    w:advance(0.04, 0.02)
    w:said(boar, "IMMUNE")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "it carries Rend or is immune to it: the X either way")
    Guessed(ns, "Rend", "landed", "Rend is in the books, as a guess")
    local report = ns.db.report
    check(Last(report.combat.immune):find("in the moment of Rend, which was seen to land there just then: left open",
        1, true), Last(report.combat.immune))
    check(Last(report.casts):find("Rend (debuff, hidden, waited for a report): unsure, 0.00s after the cast; the "
        .. "game said IMMUNE", 1, true), Last(report.casts))
    eq(next(ns.db.immune), nil, "nothing is learned from the word")
    eq(report.verdicts.immune, nil)

    -- Nor from the change: the boar is not known to take Rend. Called immune
    -- again with nothing to show for the cast, that is the cast's answer.
    w:advance(21.5)
    eq(w:icon("ActionButton1"), "check", "Rend ran out")
    boar.immune = { Rend = true }
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(Kept(ns, "Rend", boar).seen, 1)
    Clean(w)
end)

test("immune: where your effects can be counted in a fight, a change that was not yours leaves the game's word standing", function()
    local w, ns, elemental = Elemental({ combatAuras = "ids" })
    -- A count of none is only believed once the fight has shown an effect of
    -- yours through it: Sunder Armor is on the elemental.
    w:cast(SUNDER)
    w:advance(2.5)
    check(Booked(ns, "Sunder Armor"), "Sunder Armor is on it")
    -- Rend is called immune as someone else's effect lands on the elemental.
    -- Counted before and after, it has no new effect of yours: the change
    -- was not the cast landing, and the game said why the cast left nothing.
    w:cast(REND)
    w:applyAura(elemental, "Mortal Wounds", 10, false)
    w:advance(2.5)
    eq(w:icon("ActionButton1"), "cross")
    eq(Booked(ns, "Rend"), nil, "no Rend in the books")
    eq(Kept(ns, "Rend", elemental).seen, 1)
    local report = ns.db.report
    check(Last(report.casts):find("immune", 1, true), Last(report.casts))
    check(Last(report.combat.immune):find("in the moment of Rend, said just after the cast was announced: taken as its "
        .. "answer", 1, true), Last(report.combat.immune))
    local learned = ns.db.learned.Rend
    eq(learned and learned.casts or 0, 0, "and it is not held against Rend as a cast that left nothing")
    Clean(w)
end)

test("immune: called immune in the moment another attack on the enemy missed says nothing of your cast", function()
    for _, first in ipairs({ "cast", "words" }) do
        local w, ns, boar = Party({ saved = Seasoned() }, REND, SUNDER)
        w:cast(REND)
        w:advance(22)
        -- Your Rend is dodged in the very moment someone else's attack is called immune.
        if first == "words" then
            w:said(boar, "IMMUNE")
            w:cast(REND, { miss = true, word = "DODGE", said = "first" })
        else
            w:cast(REND, { miss = true, word = "DODGE" })
            w:said(boar, "IMMUNE")
        end
        w:advance(2)
        eq(w:icon("ActionButton1"), "check", "which of the two words was for the cast is not told, " .. first .. " first")
        eq(next(ns.db.immune), nil)
        eq(#ns.Tracker:Immunities(ns.Now()), 0)
        local report = ns.db.report
        check(Last(report.combat.immune):find("in the moment of Rend, when another attack was turned away there too: "
            .. "left open", 1, true), Last(report.combat.immune))
        check(Last(report.casts):find("Rend (debuff, hidden, waited for a report): missed; the game said DODGE, IMMUNE",
            1, true), Last(report.casts))
        eq(report.verdicts.immune, nil)
        Clean(w)
    end

    -- Whatever the other word was, the two are written on the cast's line in the same order every time.
    for _, word in ipairs({ "MISS", "PARRY", "RESIST", "BLOCK", "ABSORB", "EVADE", "DEFLECT", "REFLECT" }) do
        local w, ns, boar = Party({ saved = Seasoned() }, REND, SUNDER)
        w:cast(REND, { miss = true, word = word })
        w:said(boar, "IMMUNE")
        w:advance(2)
        local both = word < "IMMUNE" and (word .. ", IMMUNE") or ("IMMUNE, " .. word)
        check(Last(ns.db.report.casts):find("; the game said " .. both, 1, true), Last(ns.db.report.casts))
        eq(next(ns.db.immune), nil, word)
        Clean(w)
    end
end)

test("immune: with two casts of yours at an enemy in one moment, neither is taken to be the one that was meant", function()
    for _, order in ipairs({ "both casts, then the word", "the word between the casts", "the word first" }) do
        local w, ns, elemental = Elemental({ saved = Seasoned() })
        if order == "the word first" then
            w:said(elemental, "IMMUNE")
        end
        w:cast(REND, { word = false })
        if order == "the word between the casts" then
            w:said(elemental, "IMMUNE")
        end
        w:cast(SUNDER, { miss = true, word = false })
        if order == "both casts, then the word" then
            w:said(elemental, "IMMUNE")
        end
        w:advance(2)
        eq(w:icon("ActionButton1"), "check", order)
        eq(w:icon("ActionButton2"), "check", order)
        eq(next(ns.db.immune), nil, order)
        eq(#ns.Tracker:Immunities(ns.Now()), 0, order)
        local report = ns.db.report
        check(Last(report.combat.immune):find("in the moment of two casts of yours at that enemy: left open", 1, true),
            order .. ": " .. Last(report.combat.immune))
        eq(#report.combat.immune, 1, "one line for the one word")
        eq(report.verdicts.immune, nil)
        Clean(w)
    end
end)

test("immune: a cast of yours announced a frame after the game's word shares the word with the cast before it", function()
    -- Rend is held to the frame of its cast: a frame later it has nothing
    -- left to wait for. Its cast is kept all the same until the moment of the
    -- game's word is over, for the sake of a second cast in that moment.
    local saved = Seasoned()
    saved.learned.Rend = { casts = 12, hits = 12, prompt = 5, tardy = 0, instant = 5, lag = 0, timed = 3 }
    local w, ns = Elemental({ saved = saved })
    check(Sharp(ns, REND), "Rend is held to the frame of its cast")
    -- The icons are looked at every frame, and the frames come fast: Rend,
    -- the game's word two frames on, and Sunder Armor two frames after that.
    -- The word is in the moment of both casts, which are not in each other's.
    ns.db.interval = 0.01
    w:cast(REND, { said = 0.03 })
    w:advance(0.08, 0.02)
    w:cast(SUNDER, { miss = true, word = false })
    w:advance(2)
    eq(w:icon("ActionButton1"), "check")
    eq(w:icon("ActionButton2"), "check")
    eq(next(ns.db.immune), nil, "it is held against neither")
    eq(#ns.Tracker:Immunities(ns.Now()), 0)
    local report = ns.db.report
    check(Last(report.combat.immune):find("in the moment of two casts of yours at that enemy: left open", 1, true),
        Last(report.combat.immune))
    eq(#report.combat.immune, 1, "one line for the one word")
    eq(report.verdicts.immune, nil)
    Clean(w)
end)

test("immune: the game's word is the cast's answer just before the cast is announced and a frame after it", function()
    local cases = {
        { said = "first", line = "said just before the cast was announced" },
        { said = 0.05, line = "said just after the cast was announced" },
    }
    for _, case in ipairs(cases) do
        local w, ns, elemental = Elemental()
        w:cast(REND, { said = case.said })
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", case.line)
        check(Last(ns.db.report.combat.immune):find("in the moment of Rend, " .. case.line .. ": taken as its answer",
            1, true), Last(ns.db.report.combat.immune))
        eq(Kept(ns, "Rend", elemental).seen, 1)
        Clean(w)
    end

    -- Two frames after it is somebody else's business, as far as can be told.
    local w, ns = Elemental({ saved = Seasoned() })
    w:cast(REND, { said = 0.09 }) -- the frame that starts then
    w:advance(2)
    eq(w:icon("ActionButton1"), "check")
    check(Last(ns.db.report.combat.immune):find("0.10s after Rend, too far from it to be its answer", 1, true),
        Last(ns.db.report.combat.immune))
    eq(next(ns.db.immune), nil)
    Clean(w)
end)

test("immune: a skill that is held to the frame of its cast is answered in that frame too", function()
    local w, ns, boar = Simple({ saved = Proven() })
    for _ = 1, 3 do
        w:cast(REND)
        w:advance(22)
    end
    check(Sharp(ns, REND), "Rend is known to show in the frame of its cast")
    local elemental = Meet(w, "Fire Elemental", { immune = { Rend = true } })
    for _, said in ipairs({ "first", "after", 0.05 }) do
        w:cast(REND, { said = said ~= "after" and said or nil })
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", tostring(said))
        eq(ns.db.report.verdicts.immune, said == "first" and 1 or said == "after" and 2 or 3)
        -- A change on the elemental just after it is not kept as one that
        -- came too late for the cast: the cast has its answer.
        w:applyAura(elemental, "Mortal Wounds", 10, false)
        w:advance(13)
    end
    eq(#ns.db.report.late, 0)
    eq(Kept(ns, "Rend", elemental).seen, 3)
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the boar is no elemental")
    Clean(w)
end)

test("immune: a client that keeps the game's word from addons, or does not send it, learns nothing and breaks nothing", function()
    local cases = {
        { options = { combatWords = "secret" }, heard = 1, unread = 1, listening = true,
            debug = "What the game said attacks did to enemies: heard 4 times, kept secret 4 times. Of those "
                .. "\"immune\": 0." },
        { options = { combatWords = "none" }, heard = 0, unread = 0, listening = true,
            debug = "What the game said attacks did to enemies: heard 0 times, kept secret 0 times. Of those "
                .. "\"immune\": 0." },
        { options = { unknownEvents = { UNIT_COMBAT = true } }, heard = 0, unread = 0, listening = false,
            debug = "This client does not let an addon hear what attacks did to enemies" },
    }
    for _, case in ipairs(cases) do
        case.options.saved = Seasoned()
        local w, ns = Elemental(case.options)
        for _ = 1, 2 do
            w:cast(REND)
            w:advance(2)
            eq(w:icon("ActionButton1"), "check", "nothing told the addon why the cast left nothing")
        end
        eq(next(ns.db.immune), nil)
        local said = ns.db.report.combat
        eq(said.target.heard, case.heard * 2)
        eq(said.target.unread, case.unread * 2)
        eq(said.listening > 0, case.listening)
        eq(next(said.words), nil, "no word could be read")
        w:slash("debug")
        local debug = w:drain()
        check(debug:find(case.debug, 1, true), debug)
        Clean(w)
    end
end)

test("immune: where the game hides what kind of creature an enemy is, only that one enemy is taken to be immune", function()
    local w, ns, first = Elemental({ combatIdentity = false })
    -- Met before the fight, when the game still said what it was.
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(Kept(ns, "Rend", first).seen, 1)

    -- A second one walks into the fight: the game will not say what it is.
    local second = Meet(w, "Fire Elemental", { immune = { Rend = true } })
    eq(w:icon("ActionButton1"), "check")
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "that one enemy")
    eq(Kept(ns, "Rend", first).seen, 1, "nothing is added to what is known of fire elementals")
    local report = ns.db.report
    check(Last(report.combat.learned):find("Rend on an enemy the game does not name: that one enemy is left out from "
        .. "now on", 1, true), Last(report.combat.learned))
    w:advance(12.5)
    eq(w:icon("ActionButton1"), "cross", "and it stays left out")
    local learned = #report.combat.learned
    w:cast(REND) -- through the red X
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(#report.combat.learned, learned + 1, "said on another occasion: noted, and nothing changes")
    eq(Kept(ns, "Rend", first).seen, 1)
    -- Said once more a moment later, of a cast through the red X: it stays as it is.
    w:advance(3)
    w:cast(REND)
    w:advance(0.3)
    check(Last(report.combat.learned):find("said again of the same enemy", 1, true), Last(report.combat.learned))
    w:advance(60)
    eq(w:icon("ActionButton1"), "cross", "for as long as it is about")
    eq(report.combat.kinds.calm.number, 1, "the saved report: one enemy named by its number, out of the fight")
    eq(report.combat.kinds.hidden.none, 1, "and one not named at all, in it")
    w:slash("debug")
    local debug = w:drain()
    check(debug:find("Rend: an enemy the game does not name is taken to be immune, for as long as it is about", 1, true),
        debug)
    w:slash("immune rend")
    check(w:drain():find("The game does not say what kind of enemy your target is right now, so nothing was added.",
        1, true),
        "nor can its kind be marked by hand in the middle of the fight")

    -- It bleeds after all, and Rend is used through the red X: seen to land,
    -- the enemy is not taken to be immune any more.
    second.immune = nil
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "Rend is on it now")
    check(Booked(ns, "Rend"), "in the books")
    local left = ns.Tracker:Immunities(ns.Now())
    eq(#left, 1, "only the first one is still taken to be immune")
    eq(left[1].key, first.guid)
    w:advance(21.5)
    eq(w:icon("ActionButton1"), "check", "and when Rend has run out it is worth casting again")
    Clean(w)
end)

test("immune: where the game tells only an enemy's name in a fight, its kind goes by that name", function()
    local w, ns = Elemental({ combatIdentity = "names" })
    Open(w) -- the fight starts
    for nth = 1, 2 do
        Meet(w, "Lava Spawn", { immune = { Rend = true } })
        eq(w:icon("ActionButton1"), "check", "lava spawn " .. nth)
        w:cast(REND)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross")
        eq(ns.db.immune.Rend["Lava Spawn"].seen, nth)
    end
    Meet(w, "Lava Spawn", { immune = { Rend = true } })
    eq(w:icon("ActionButton1"), "cross", "the third one is known by its name")
    eq(ns.db.report.combat.kinds.hidden.name, 3)
    w:slash("immune")
    local list = w:drain()
    check(list:find("  Rend: Lava Spawn", 1, true), list)
    Clean(w)
end)

test("immune: where the game hides its own name for an enemy in a fight and still tells its number, the kind goes by the number", function()
    local w, ns = Elemental({ combatIdentity = "ids" })
    Open(w) -- the fight starts
    local spawn = Meet(w, "Lava Spawn", { immune = { Rend = true } })
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(Kept(ns, "Rend", spawn).seen, 1)
    eq(Kept(ns, "Rend", spawn).name, "Lava Spawn")
    eq(ns.db.report.combat.kinds.hidden.number, 1, "named by its number, in the fight")
    Clean(w)
end)

test("immune: a client without the call for a creature's number reads it off the enemy's own name for the game", function()
    local w, ns, elemental = Elemental({ noCreatureID = true })
    w:cast(REND)
    w:advance(13)
    w:cast(REND)
    w:advance(0.3)
    eq(Kept(ns, "Rend", elemental).seen, 2)
    Meet(w, "Fire Elemental", { immune = { Rend = true } })
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("immune: a player is never a kind of creature", function()
    local w, ns = Bar({ saved = Proven() }, REND, SUNDER)
    local paladin = Meet(w, "Uther", { npc = false, guid = "Player-1-00000777", immune = true })
    eq(w:icon("ActionButton1"), "check")
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "behind a shield, for now")
    eq(w:icon("ActionButton2"), "check", "nothing was said of Sunder Armor")
    eq(next(ns.db.immune), nil, "nothing is kept: the next player is somebody else")
    local report = ns.db.report
    check(Last(report.combat.learned):find("Rend on a player: that one enemy is immune for now", 1, true),
        Last(report.combat.learned))
    eq(report.combat.kinds.calm.none + report.combat.kinds.hidden.none, 0, "a player is not counted as a creature "
        .. "the game would not name")
    w:slash("immune rend")
    check(w:drain():find("Your target is a player. Only creatures can be added as immune to a skill.", 1, true),
        "nor can a player be marked by hand")

    paladin.immune = nil -- the shield is gone
    w:advance(12.5)
    eq(w:icon("ActionButton1"), "check")
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "Rend is on them")
    check(Booked(ns, "Rend"), "in the books")
    Clean(w)
end)

test("immune: what is known of one enemy only is dropped when it has not been seen for ten minutes", function()
    local w, ns = Bar({ saved = Proven() }, REND, SUNDER)
    local paladin = Meet(w, "Uther", { npc = false, guid = "Player-1-00000777", immune = true })
    w:cast(REND)
    w:advance(13)
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "said twice of that one enemy")
    w:advance(700)
    eq(w:icon("ActionButton1"), "cross", "and it stays while they are about, however long")
    eq(#ns.Tracker:Immunities(ns.Now()), 1)

    w:target(nil)
    w:hidePlate(paladin)
    w:leaveCombat()
    w:advance(300)
    eq(#ns.Tracker:Immunities(ns.Now()), 1, "five minutes out of sight")
    w:advance(340)
    eq(#ns.Tracker:Immunities(ns.Now()), 0, "after ten it is forgotten")
    w:showPlate(paladin)
    w:target(paladin)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("/se immune lists what was learned, marks a kind by hand and forgets", function()
    local w, ns, elemental = Elemental()
    w:slash("help")
    local help = w:drain()
    check(help:find("/se immune - lists the enemies that are immune to a skill", 1, true), help)
    check(help:find("/se immune forget [skill] - clears the list", 1, true), help)
    Replies(w, "immune", "No enemy has been found immune to one of your skills yet. When the game says \"Immune\" as "
        .. "you use a skill on an enemy, the icon stops telling you to use that skill on that enemy. Once the addon "
        .. "is sure the enemy was not just shielded for a moment, it does the same for every enemy of that kind. It "
        .. "is sure at once when you fight alone and your other hits land on that enemy, and otherwise when the game "
        .. "says \"Immune\" of that kind a second time. To add a kind of enemy yourself, target one and type /se "
        .. "immune <skill>. Totems count as immune to every skill without being listed, because most skills do "
        .. "nothing to a totem. That ends for a skill once the addon sees its effect on a totem.")

    w:cast(REND)
    w:advance(0.3)
    w:slash("immune")
    local list = w:drain()
    check(list:find("No kind of enemy counts as immune to one of your skills yet.", 1, true), list)
    check(list:find("Seen immune once so far. These count as immune when the game says so a second time:", 1, true),
        list)
    check(list:find("  Rend: Fire Elemental", 1, true), list)
    w:slash("debug")
    local debug = w:drain()
    check(debug:find("What the game said attacks did to enemies: heard 2 times, kept secret 0 times. Of those "
        .. "\"immune\": 2.", 1, true), debug)
    check(debug:find("Rend: Fire Elemental is taken to be immune, for as long as it is about", 1, true), debug)
    check(debug:find("0 left something, 1 left nothing, 0 could not be judged", 1, true), debug)

    w:advance(13)
    w:cast(REND)
    w:advance(0.3)
    w:slash("immune")
    list = w:drain()
    check(list:find("These enemies are immune to these skills. An icon never tells you to use a skill on an enemy "
        .. "that is immune to it:", 1, true), list)
    check(list:find("  Rend: Fire Elemental", 1, true), list)
    check(not list:find("Seen immune once", 1, true), list)
    check(list:find("Type /se immune forget to clear the list, or /se immune forget <skill> to clear it for one skill.",
        1, true), list)

    -- By hand: the kind you have targeted, for a skill the game has said nothing about.
    eq(w:icon("ActionButton2"), "check")
    w:slash("immune sunder armor")
    check(w:drain():find("You added Fire Elemental to the enemies that are immune to Sunder Armor. It stays on that "
        .. "list until you clear it with /se immune forget Sunder Armor.", 1, true), "it says what it did")
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross", "at once")
    eq(Kept(ns, "Sunder Armor", elemental).told, true)
    w:slash("immune")
    list = w:drain()
    check(list:find("  Sunder Armor: Fire Elemental (added by you)", 1, true), list)

    -- What you said stands, even when the skill is seen to land on one.
    local learned = #ns.db.report.combat.learned
    w:cast(SUNDER)
    w:advance(31)
    eq(w:icon("ActionButton2"), "cross", "Sunder Armor landed and ran out, and your word still holds")
    eq(Kept(ns, "Sunder Armor", elemental).told, true)
    eq(Kept(ns, "Sunder Armor", elemental).passes, nil)
    eq(#ns.db.report.combat.learned, learned, "nor is it written down that its kind is not immune after all")
    -- And when the game then calls that one immune, which would pass for any other kind.
    elemental.immune["Sunder Armor"] = true
    w:cast(SUNDER)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross")
    eq(Kept(ns, "Sunder Armor", elemental).told, true)
    eq(Kept(ns, "Sunder Armor", elemental).passes, nil)

    w:slash("immune forget sunder armor")
    check(w:drain():find("The list of enemies immune to Sunder Armor is cleared. It held 1 kind of enemy.", 1, true),
        "it says what it forgot")
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check")
    eq(w:icon("ActionButton1"), "cross", "Rend's are still kept")
    -- Forgotten with it: that Sunder Armor was seen to land on this one. The
    -- game's word for it counts like a first word again.
    elemental.immune["Sunder Armor"] = true
    w:cast(SUNDER)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross")
    eq(Kept(ns, "Sunder Armor", elemental).seen, 1)
    w:slash("immune forget")
    check(w:drain():find("The list of immune enemies is cleared for every skill. It held 2 kinds of enemy.", 1, true),
        "and all of them")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(next(ns.db.immune), nil)
    eq(#ns.Tracker:Immunities(ns.Now()), 0)

    -- Nothing to mark without an enemy targeted, or for a skill that is not on the bars.
    w:target(nil)
    w:slash("immune rend")
    check(w:drain():find("Target an enemy first.", 1, true), "no target")
    w:target(elemental)
    w:slash("immune no such skill")
    local answer = w:drain()
    check(answer:find("No skill called \"no such skill\" is on your action bars.", 1, true)
        and not answer:find("You added", 1, true), answer)
    eq(next(ns.db.immune), nil)
    Clean(w)
end)

test("/se immune forget with a spell leaves what is known of the other skills", function()
    local w, ns, elemental = Elemental()
    elemental.immune = { Rend = true, ["Sunder Armor"] = true }
    w:cast(REND)
    w:advance(1.5)
    w:cast(SUNDER)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(w:icon("ActionButton2"), "cross")
    eq(#ns.Tracker:Immunities(ns.Now()), 2, "said once of each skill: that one enemy, for now")

    w:slash("immune forget sunder armor")
    check(w:drain():find("The list of enemies immune to Sunder Armor is cleared. It held 1 kind of enemy.", 1, true),
        "it says what it forgot")
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check")
    eq(w:icon("ActionButton1"), "cross", "what the game said of Rend a moment ago still stands")
    eq(#ns.Tracker:Immunities(ns.Now()), 1)
    eq(Kept(ns, "Rend", elemental).seen, 1)
    eq(ns.db.immune["Sunder Armor"], nil)
    Clean(w)
end)

test("immune: what was learned is kept over a reload, and /se reset forgets it", function()
    local w, ns, elemental = Elemental()
    w:cast(REND)
    w:advance(13)
    w:cast(REND)
    w:advance(0.3)
    eq(Kept(ns, "Rend", elemental).seen, 2)
    Clean(w)

    local saved = w.env.StatusEfficiencyDB
    local w2, ns2 = Elemental({ saved = saved })
    eq(w2:icon("ActionButton1"), "cross", "known before the first cast of the next session")
    eq(w2:icon("ActionButton2"), "check")
    w2:slash("reset")
    w2:drain()
    ns2.SetAppear("always") -- as these scenarios have it
    w2:advance(0.5)
    eq(next(ns2.db.immune), nil)
    eq(w2:icon("ActionButton1"), "check", "everything learned is gone")
    Clean(w2)
end)

test("immune: a kind that was kept without its name gets the name when one of its kind is met", function()
    -- Kept in a session in which the game told the creature's number and not its name.
    local saved = Proven()
    saved.immune = { Rend = { ["#1001"] = { seen = 2 } } }
    local w, ns, elemental = Elemental({ saved = saved })
    eq(elemental.kind, 1001)
    eq(w:icon("ActionButton1"), "cross", "counted on by its number")
    eq(Kept(ns, "Rend", elemental).name, "Fire Elemental")
    w:slash("immune")
    local list = w:drain()
    check(list:find("  Rend: Fire Elemental", 1, true), list)
    Clean(w)
end)

test("immune: saved settings that are not what the addon wrote do no harm", function()
    local broken = {
        "broken", 7, true,
        { Rend = "yes" },
        { Rend = { ["#1001"] = "immune" } },
        { Rend = { ["#1001"] = { seen = "often", name = 5 } } },
        { Rend = { ["#1001"] = { seen = -3, passes = "no", told = "yes" } } },
        { [5] = { x = 1 }, Rend = { [7] = { seen = 9 } } },
    }
    for i = 1, #broken do
        local saved = Proven()
        saved.immune = broken[i]
        local w, ns, elemental = Elemental({ saved = saved })
        eq(w:icon("ActionButton1"), "check", "case " .. i .. ": nothing sound was kept")
        w:slash("immune")
        w:drain()
        w:cast(REND)
        w:advance(13)
        w:cast(REND)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", "case " .. i .. ": and it is learned as usual")
        eq(Kept(ns, "Rend", elemental).seen, 2, "case " .. i)
        w:slash("immune")
        check(w:drain():find("  Rend: Fire Elemental", 1, true), "case " .. i)
        w:slash("immune forget")
        w:drain()
        Clean(w)
    end
end)

test("immune: a skill with no icon learns nothing from the game's word, and an immune enemy costs no skill its icon", function()
    local w, ns = Bar({ saved = Proven() }, REND, HEROIC, CLAP)
    local ghost = Meet(w, "Restless Ghost", { immune = true })
    eq(w:icon("ActionButton2"), nil, "Heroic Strike leaves nothing behind")
    w:cast(HEROIC)
    w:said(ghost, "IMMUNE")
    w:advance(2)
    eq(next(ns.db.immune), nil, "nothing is kept for a skill that has no icon to show it on")
    eq(w:icon("ActionButton2"), nil)

    -- Rend has only its tooltip to speak for it: three casts that leave nothing cost it its icon.
    -- Not when the game says why they left nothing.
    for _ = 1, 4 do
        w:cast(REND)
        w:advance(13)
    end
    check(w:icon("ActionButton1") ~= nil, "Rend still has its icon")
    local learned = ns.db.learned.Rend
    eq(learned and learned.casts or 0, 0, "an immune enemy says nothing about what the skill leaves on others")
    Meet(w, "Boar")
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("immune: where casts are taken to land for want of reports, the game's word takes that back", function()
    -- A client that never reports a unit's effects changing: every cast is taken to have landed.
    local quiet = { doubt = { player = BUILD, target = BUILD, softenemy = BUILD, plate = BUILD } }
    local w, ns, elemental = Elemental({ auraEvents = false, saved = quiet })
    w:cast(REND)
    eq(Booked(ns, "Rend") ~= nil, true, "taken to have landed, as it is cast")
    w:advance(0.3)
    eq(Booked(ns, "Rend"), nil, "the game said otherwise")
    eq(w:icon("ActionButton1"), "cross", "by its word now")
    eq(Kept(ns, "Rend", elemental).seen, 1)
    w:advance(12.5)
    eq(w:icon("ActionButton1"), "cross", "and it stays by its word")
    -- Nothing is left in the books that would say Rend is on it: with the
    -- word forgotten, the skill is worth casting.
    w:slash("immune forget")
    w:drain()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("immune: a buff is never refused, and what the game says of a friend is nobody's immunity", function()
    local w, ns, boar, warrior = Party(nil, REND, BLOCK, SUNDER)
    Open(w)
    -- Shield Block goes on you while the boar is called immune to somebody's attack.
    w:cast(BLOCK)
    w:said(boar, "IMMUNE")
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross", "Shield Block is on you")
    eq(w:icon("ActionButton1"), "check")
    eq(next(ns.db.immune), nil)
    local report = ns.db.report
    check(not Last(report.casts):find("the game said", 1, true), "the word is not put down to a buff: "
        .. Last(report.casts))

    -- A friend you have targeted is called immune to something. No enemy, no business of the addon's.
    w:target(warrior)
    w:advance(0.3)
    local before = #report.combat.immune
    w:said(warrior, "IMMUNE")
    w:advance(0.3)
    eq(#report.combat.immune, before, "not even a line in the saved report")
    eq(#ns.Tracker:Immunities(ns.Now()), 0)
    Clean(w)
end)

test("immune: the saved report keeps what the game said within bounds", function()
    local w, ns, boar = Simple({ saved = Proven() })
    w:cast(REND)
    w:advance(1)
    for _ = 1, 30 do
        w:said(boar, "IMMUNE")
        w:advance(0.3)
    end
    local said = ns.db.report.combat
    eq(#said.immune, 20, "the last twenty times it said \"immune\"")
    eq(said.words.IMMUNE, 60)
    for i = 1, 40 do
        w:said(boar, "WORD" .. i)
    end
    w:advance(0.3)
    local kinds = 0
    for _ in pairs(said.words) do
        kinds = kinds + 1
    end
    eq(kinds, 17, "sixteen words kept apart, and the rest together")
    eq(said.words.others, 50)
    eq(next(ns.db.immune), nil)
    Clean(w)
end)

test("immune: meeting more kinds of creature than are remembered at once starts the list over, and loses nothing learned", function()
    local w, ns, elemental = Elemental()
    w:cast(REND)
    w:advance(13)
    w:cast(REND)
    w:advance(0.3)
    eq(Kept(ns, "Rend", elemental).seen, 2)
    w:leaveCombat()
    for i = 1, 210 do
        local mob = w:addMob("Critter " .. i)
        w:target(mob)
        w:advance(0.1)
        w:kill(mob)
    end
    w:target(elemental)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the elemental's kind is asked again, and known")
    local third = Meet(w, "Fire Elemental", { immune = { Rend = true } })
    eq(w:icon("ActionButton1"), "cross")
    eq(Kept(ns, "Rend", third).name, "Fire Elemental")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- The game's words for an attack that did not reach the enemy
--------------------------------------------------------------------------------

test("miss words: a change on the enemy after a cast the game called a miss is not the cast landing", function()
    for _, word in ipairs({ "MISS", "DODGE", "PARRY", "RESIST", "EVADE", "DEFLECT", "REFLECT" }) do
        local w, ns, boar = Simple({ saved = Seasoned() })
        w:cast(REND, { miss = true, word = word })
        w:advance(0.5)
        w:applyAura(boar, "Sunder Armor", 30, false) -- someone else's debuff, half a second on
        w:advance(0.2)
        eq(w:icon("ActionButton1"), "check", "the game said " .. word .. ": the change is something else")
        w:advance(0.5)
        w:removeAura(boar, "Sunder Armor") -- nor is an effect that goes
        w:advance(3)
        eq(w:icon("ActionButton1"), "check", "and it stays green after " .. word)
        local report = ns.db.report
        check(Last(report.casts):find("Rend (debuff, hidden, waited for a report): missed; the game said " .. word,
            1, true), Last(report.casts))
        eq(report.verdicts.missed, 1, word)
        eq(report.verdicts.changed, nil, word)
        eq(Booked(ns, "Rend"), nil, "no Rend in the books")
        eq(ns.db.learned.Rend.casts, 12, "the cast is not counted against Rend")
        eq(ns.db.learned.Rend.hits, 12, "nor for it")
        Clean(w)
    end

    -- Without the game's word, the same change still passes for the landing.
    local w, ns, boar = Simple({ saved = Seasoned() })
    w:cast(REND, SILENT_MISS)
    w:advance(0.5)
    w:applyAura(boar, "Sunder Armor", 30, false)
    w:advance(0.2)
    eq(w:icon("ActionButton1"), "cross", "nothing said: this is as much as can be known")
    eq(ns.db.report.verdicts.missed, nil)
    Clean(w)
end)

test("miss words: a change in the very moment of the miss leaves the cast in doubt, and the icon on the best guess", function()
    for _, first in ipairs({ "cast", "word" }) do
        local w, ns, boar = Party({ saved = Seasoned() }, REND, SUNDER)
        -- Your Rend lands in the very moment someone else's attack on the boar
        -- is dodged. The game does not say whose attack was dodged: this looks
        -- just like your Rend being dodged while something else changed on
        -- the boar. The icon shows the likelier of the two. Nothing is known
        -- here yet of when a Rend shows, and casts land more often than not.
        if first == "word" then
            w:said(boar, "DODGE")
        end
        w:cast(REND)
        if first == "cast" then
            w:said(boar, "DODGE")
        end
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", "the best guess, " .. first .. " first")
        Guessed(ns, "Rend", "landed", "Rend is in the books as a guess, and /se debug says so")
        eq(select(3, Guesses(ns, "untimed")), 1, "Rend is not known yet to show in the frame of its cast")
        local report = ns.db.report
        check(Last(report.casts):find("Rend (debuff, hidden, waited for a report): unsure, 0.00s after the cast; the "
            .. "game said DODGE", 1, true), Last(report.casts))
        eq(report.verdicts.missed, nil)
        eq(report.verdicts.changed, nil)
        eq(report.verdicts.unsure, 1)
        eq(ns.db.learned.Rend.casts, 12, "the cast is not counted against Rend, " .. first .. " first")
        eq(ns.db.learned.Rend.hits, 12, "nor for it")
        w:advance(20)
        eq(w:icon("ActionButton1"), "cross", "for as long as the Rend would run")
        w:advance(1.5)
        eq(w:icon("ActionButton1"), "check", "after that there is none either way")
        Clean(w)
    end
end)

test("miss words: a change a frame after the miss leaves the cast in doubt, and one after that is too late to", function()
    local w, ns, boar = Party({ saved = Seasoned() }, REND, SUNDER)
    w:cast(REND, { miss = true })
    w:advance(0.05)
    w:applyAura(boar, "Mortal Wounds", 10, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "two answers to one cast, and Rend is not known yet to show in the frame "
        .. "of its cast: taken to have landed")
    Guessed(ns, "Rend", "landed")
    eq(select(3, Guesses(ns, "untimed")), 1)
    eq(ns.db.report.verdicts.missed, nil)
    eq(ns.db.report.verdicts.unsure, 1)
    Clean(w)

    -- Two frames after: the game's word was the answer, and this is something else.
    w, ns, boar = Party({ saved = Seasoned() }, REND, SUNDER)
    w:cast(REND, { miss = true })
    w:advance(0.1)
    w:applyAura(boar, "Mortal Wounds", 10, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "by the game's word")
    eq(Booked(ns, "Rend"), nil, "no Rend in the books")
    eq(ns.db.report.verdicts.missed, 1)
    Clean(w)
end)

test("miss words: the word is the cast's answer just before the cast is announced, a frame after it, and no further off", function()
    for _, said in ipairs({ "first", 0.05 }) do
        local w, ns, boar = Simple({ saved = Seasoned() })
        w:cast(REND, { miss = true, said = said })
        w:advance(0.5)
        w:applyAura(boar, "Sunder Armor", 30, false)
        w:advance(3)
        eq(w:icon("ActionButton1"), "check", "said " .. tostring(said))
        eq(ns.db.report.verdicts.missed, 1, "said " .. tostring(said))
        eq(ns.db.learned.Rend.casts, 12)
        Clean(w)
    end

    -- Two frames before the cast, or two after it, is somebody else's miss as far as can be told.
    for _, order in ipairs({ "before", "after" }) do
        local w, ns, boar = Simple({ saved = Seasoned() })
        if order == "before" then
            w:said(boar, "MISS")
            w:advance(0.1)
            w:cast(REND, SILENT_MISS)
        else
            w:cast(REND, { miss = true, said = 0.09 }) -- the frame that starts then
        end
        w:advance(0.5)
        w:applyAura(boar, "Sunder Armor", 30, false)
        w:advance(3)
        eq(w:icon("ActionButton1"), "cross", "the change passes for the landing: the word came two frames " .. order)
        eq(ns.db.report.verdicts.missed, nil, order)
        Clean(w)
    end
end)

test("miss words: what changes on the enemy after a miss the game named is still kept in the saved report", function()
    -- For a skill held to the frame of its cast, the record keeps a line for
    -- a change that came too late to be the cast. It does so after a miss
    -- the game named as well: should the word have been somebody else's and
    -- the landing slow, the line is what shows it afterwards.
    local w, ns, boar = Simple({ saved = Proven() })
    for _ = 1, 3 do
        w:cast(REND)
        w:advance(22)
    end
    check(Sharp(ns, REND))
    local late = ns.db.report.late
    w:cast(REND, { miss = true, word = "PARRY" })
    w:advance(0.4)
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(#late, 1)
    check(late[1]:find("Rend: nothing in the moment of the cast, then a change 0.40s after it", 1, true), late[1])
    check(Last(ns.db.report.casts):find("missed; the game said PARRY", 1, true), Last(ns.db.report.casts))
    check(Sharp(ns, REND), "and none of it is held against the skill")
    Clean(w)
end)

test("miss words: a block or a blow soaked up is no miss, and neither is a word the game keeps to itself", function()
    -- The blow reached the enemy: what it left there is not ruled out.
    for _, word in ipairs({ "BLOCK", "ABSORB" }) do
        for _, said in ipairs({ "after the cast", "first" }) do
            local how = { miss = true, word = word, said = said == "first" and said or nil }
            local what = word .. ", said " .. said
            local w, ns, boar = Simple({ saved = Seasoned() })
            w:cast(REND, how)
            w:advance(0.5)
            w:applyAura(boar, "Sunder Armor", 30, false)
            w:advance(0.2)
            eq(w:icon("ActionButton1"), "cross", what .. ": the change passes for the landing")
            w:advance(22)
            w:cast(REND, how)
            w:advance(3)
            eq(w:icon("ActionButton1"), "check", what)
            eq(ns.db.report.verdicts.missed, nil, what)
            eq(ns.db.learned.Rend.casts, 14, what .. ": a cast that showed nothing counts as one that left nothing")
            eq(ns.db.learned.Rend.hits, 13, what)
            Clean(w)
        end
    end

    -- A client that hides the word in a fight, or sends none: as before.
    for _, mode in ipairs({ "secret", "none" }) do
        local w, ns, boar = Simple({ saved = Seasoned(), combatWords = mode })
        w:cast(REND, { miss = true })
        w:advance(0.5)
        w:applyAura(boar, "Sunder Armor", 30, false)
        w:advance(0.2)
        eq(w:icon("ActionButton1"), "cross", mode .. ": the change passes for the landing")
        w:advance(22)
        w:cast(REND, { miss = true })
        w:advance(3)
        eq(w:icon("ActionButton1"), "check", mode)
        eq(ns.db.report.verdicts.missed, nil, mode)
        eq(ns.db.learned.Rend.casts, 14, mode .. ": the silent cast counts as one that left nothing")
        Clean(w)
    end
end)

test("miss words: misses the game names to begin with do not cost a skill its icon", function()
    local w, ns = Bar({ saved = Proven() }, MORTAL, MARK)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(MARK) -- a real debuff, which lasts the whole scenario: the client is heard reporting it
    w:advance(1)
    w:drain()
    for i, word in ipairs({ "MISS", "DODGE", "PARRY", "MISS", "DODGE" }) do
        w:cast(MORTAL, { miss = true, word = word })
        w:advance(3.5)
        eq(w:icon("ActionButton1"), "check", "miss " .. i .. ": the game said why the cast left nothing")
    end
    eq(ns.db.learned["Mortal Strike"], nil, "none of them is held against the skill")
    eq(w:drain(), "", "and nothing is said")
    eq(ns.db.report.verdicts.missed, 5)

    w:cast(MORTAL)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "the first one that lands shows")
    eq(ns.db.learned["Mortal Strike"].casts, 1)
    eq(ns.db.learned["Mortal Strike"].hits, 1)
    Clean(w)
end)

test("miss words: where casts are taken to land for want of reports, the game's word takes that back", function()
    -- A client that never reports a unit's effects changing: every cast is taken to have landed.
    local quiet = { doubt = { player = BUILD, target = BUILD, softenemy = BUILD, plate = BUILD } }
    local w, ns = Simple({ auraEvents = false, saved = quiet })
    w:cast(REND, { miss = true, said = 0.05 })
    eq(Booked(ns, "Rend") ~= nil, true, "taken to have landed, as it is cast")
    w:advance(0.3)
    eq(Booked(ns, "Rend"), nil, "the game said otherwise")
    eq(w:icon("ActionButton1"), "check", "worth casting again")
    w:advance(3)
    eq(w:icon("ActionButton1"), "check", "and it stays that way")
    check(Last(ns.db.report.casts):find("missed; the game said MISS", 1, true), Last(ns.db.report.casts))

    -- One the game says nothing of is taken to land, as before.
    w:cast(REND, SILENT_MISS)
    w:advance(3)
    eq(w:icon("ActionButton1"), "cross", "nothing says otherwise")
    Clean(w)

    -- A recast that misses: the effect that was there runs on as it did before.
    w, ns = Simple({ auraEvents = false, saved = quiet })
    w:cast(REND)
    w:advance(15)
    local before = Booked(ns, "Rend").left
    w:cast(REND, { miss = true, word = "PARRY" })
    w:advance(0.3)
    local after = Booked(ns, "Rend")
    check(after ~= nil, "the first Rend is still on the books")
    check(math.abs(after.left - (before - 0.3)) < 0.05, "with the time it had left, not a new 21 seconds: "
        .. tostring(after.left))
    eq(w:icon("ActionButton1"), "cross")
    w:advance(6)
    eq(w:icon("ActionButton1"), "check", "it runs out when the first cast's time is up")
    eq(Booked(ns, "Rend"), nil)
    Clean(w)

    -- Nor does it add a stack to an effect that stacks.
    w, ns = Sundering({ auraEvents = false, saved = quiet })
    for _ = 1, 2 do
        w:cast(SUNDER)
        w:advance(1.5)
    end
    eq(Stacks(ns, "Sunder Armor"), 2, "each cast is taken to add its stack")
    w:cast(SUNDER, { miss = true, word = "DODGE" })
    w:advance(0.3)
    eq(Stacks(ns, "Sunder Armor"), 2, "but not one the game says was dodged")
    w:cast(SUNDER)
    w:advance(0.3)
    eq(Stacks(ns, "Sunder Armor"), 3)
    Clean(w)

    -- A skill tracked on your say-so is taken to land whatever is seen, but not against the game's word.
    w, ns = Simple({ saved = Proven() })
    w:slash("track heroic strike")
    w:cast(REND) -- the boar is heard from
    w:advance(0.5)
    for _ = 1, 2 do
        w:cast(HEROIC)
        w:advance(3.8)
    end
    w:cast(HEROIC)
    w:said(w.tokens.target, "DODGE")
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check", "taken to land on your say-so, but not against the game's word")
    check(Last(ns.db.report.casts):find("missed; the game said DODGE", 1, true), Last(ns.db.report.casts))
    w:advance(3.5)
    w:cast(HEROIC)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross", "the next one is taken to land")
    Clean(w)
end)

test("miss words: two casts of yours in one moment share the word, and neither is judged by it", function()
    for _, order in ipairs({ "both casts, then the word", "the word between the casts", "the word first" }) do
        local w, ns, boar = Party({ saved = Seasoned() }, REND, SUNDER)
        w:cast(REND) -- the boar is heard from
        w:advance(22)
        if order == "the word first" then
            w:said(boar, "MISS")
        end
        w:cast(REND, SILENT_MISS)
        if order == "the word between the casts" then
            w:said(boar, "MISS")
        end
        w:cast(SUNDER, SILENT_MISS)
        if order == "both casts, then the word" then
            w:said(boar, "MISS")
        end
        w:advance(3)
        eq(w:icon("ActionButton1"), "check", order)
        eq(w:icon("ActionButton2"), "check", order)
        local report = ns.db.report
        eq(report.verdicts.missed, nil, order .. ": which of the two missed is not told")
        eq(ns.db.learned.Rend.casts, 14, order .. ": so each counts as a cast that left nothing")
        eq(ns.db.learned.Rend.hits, 13, order)
        eq(ns.db.learned["Sunder Armor"].casts, 13, order)
        check(Last(report.casts):find("; the game said MISS", 1, true), order .. ": " .. Last(report.casts))
        Clean(w)
    end
end)

test("miss words: a cast of yours announced a frame after the word shares it with the cast before it", function()
    local w, ns, boar = Party({ saved = Seasoned() }, REND, SUNDER)
    w:cast(REND) -- the boar is heard from
    w:advance(22)
    -- The icons are looked at every frame, and the frames come fast: Rend,
    -- the game's word two frames on, and Sunder Armor two frames after that.
    -- The word is in the moment of both casts, which are not in each other's.
    ns.db.interval = 0.01
    w:cast(REND, { miss = true, said = 0.03 })
    w:advance(0.08, 0.02)
    w:cast(SUNDER, SILENT_MISS)
    w:advance(3)
    eq(w:icon("ActionButton1"), "check")
    eq(w:icon("ActionButton2"), "check")
    eq(ns.db.report.verdicts.missed, nil, "which of the two missed is not told")
    eq(ns.db.learned.Rend.casts, 14, "so each counts as a cast that left nothing")
    eq(ns.db.learned["Sunder Armor"].casts, 13)
    Clean(w)
end)

test("miss words: a skill that shows late, or has to fly to the enemy, is not judged by a word said as it is cast", function()
    -- Rend is known here to show a while after its cast: the miss said in
    -- the moment of the cast is somebody else's.
    local saved = Seasoned()
    saved.learned.Rend = { casts = 12, hits = 12, prompt = 1, tardy = 5, instant = 0, lag = 0.4, timed = 5 }
    local w, ns, boar = Simple({ saved = saved })
    check(ns.Spells:ShowsLate("Rend"), "Rend is known to show late")
    for _, first in ipairs({ "word", "cast" }) do
        if first == "word" then
            w:said(boar, "MISS")
        end
        w:cast(REND, { travel = 0.4 })
        if first == "cast" then
            w:said(boar, "MISS")
        end
        w:advance(0.6)
        eq(w:icon("ActionButton1"), "cross", "the landing is seen when it comes, " .. first .. " first")
        eq(ns.db.report.verdicts.missed, nil, first .. " first")
        w:advance(22)
    end
    Clean(w)

    -- Frostbolt is cast from thirty yards off and has to fly there.
    w, ns = Bar({ saved = Proven() }, FROSTBOLT)
    boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    for _, first in ipairs({ "word", "cast" }) do
        if first == "word" then
            w:said(boar, "MISS") -- somebody's swing, as the bolt sets off
        end
        w:cast(FROSTBOLT, { travel = 1.5 })
        if first == "cast" then
            w:said(boar, "MISS")
        end
        w:advance(1.7)
        eq(w:icon("ActionButton1"), "cross", "it landed, and is seen to, " .. first .. " first")
        eq(ns.db.report.verdicts.missed, nil, first .. " first")
        w:advance(12)
    end
    Clean(w)

    -- Two landings in the very frame of the cast are too few to go by, and
    -- three are not enough when as many showed late.
    for _, record in ipairs({
        { casts = 2, hits = 2, prompt = 2, tardy = 0, instant = 2, lag = 0, timed = 2 },
        { casts = 6, hits = 6, prompt = 3, tardy = 3, instant = 3, lag = 0.5, timed = 6 },
    }) do
        saved = Proven()
        saved.learned = { Frostbolt = record }
        w, ns = Bar({ saved = saved }, FROSTBOLT)
        boar = w:addMob("Boar")
        w:showPlate(boar)
        w:target(boar)
        w:advance(0.3)
        check(not ns.Spells:ShowsLate("Frostbolt"), "not known to show late either")
        w:cast(FROSTBOLT, { travel = 1.5 })
        w:said(boar, "MISS")
        w:advance(1.7)
        eq(w:icon("ActionButton1"), "cross", "it landed, and is seen to, with " .. record.instant .. " of "
            .. record.casts .. " landings in the frame")
        eq(ns.db.report.verdicts.missed, nil)
        Clean(w)
    end

    -- Once its casts have kept showing in the very frame they were announced, the word counts for it too.
    saved = Proven()
    saved.learned = { Frostbolt = { casts = 6, hits = 6, prompt = 6, tardy = 0, instant = 6, lag = 0, timed = 6 } }
    w, ns = Bar({ saved = saved }, FROSTBOLT)
    boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(FROSTBOLT, { miss = true, word = "RESIST" })
    w:advance(0.5)
    w:applyAura(boar, "Sunder Armor", 30, false)
    w:advance(3)
    eq(w:icon("ActionButton1"), "check", "resisted, and the change after it is something else")
    eq(ns.db.report.verdicts.missed, 1)
    Clean(w)
end)

test("miss words: an enemy that goes out of sight after the game called the cast a miss gets no benefit of the doubt", function()
    local w, ns = Bar({ saved = Seasoned() }, REND)
    local boar = w:addMob("Boar") -- no nameplate: once it is not the target, nothing reports on it
    local wolf = w:addMob("Wolf")
    w:target(boar)
    w:advance(0.3)
    w:cast(REND, { miss = true })
    w:target(wolf) -- in the very frame of the cast
    w:advance(1)
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the game said that it missed: there is no doubt to give the benefit of")
    eq(ns.db.report.verdicts.missed, 1)

    -- Nor is a Rend that is running there taken to have been renewed.
    w:cast(REND)
    w:advance(15)
    eq(w:icon("ActionButton1"), "cross", "Rend is on the boar, with six seconds to go")
    w:cast(REND, { miss = true, word = "DODGE" })
    w:target(wolf)
    w:advance(1)
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the first Rend is still there")
    w:advance(6)
    eq(w:icon("ActionButton1"), "check", "and ran out on its own time, not 21 seconds after the dodge")
    Clean(w)

    -- With nothing said, it is taken to have landed while nobody was watching.
    w = Bar({ saved = Seasoned() }, REND)
    boar = w:addMob("Boar")
    wolf = w:addMob("Wolf")
    w:target(boar)
    w:advance(0.3)
    w:cast(REND, SILENT_MISS)
    w:target(wolf)
    w:advance(1)
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("miss words, area: the word counts for the one enemy it was said of", function()
    local w, ns, mobs = Pack({ saved = Seasoned() })
    for i = 1, 3 do
        mobs[i].engaged = true
    end
    w:enterCombat()
    w:advance(0.5)
    w:cast(CLAP, { hits = { mobs[1], mobs[2] } })
    w:said(mobs[3], "MISS") -- the third one is missed
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "partial", "two of three")
    w:applyAura(mobs[3], "Sunder Armor", 30, false) -- someone else's debuff on the third
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "which is not the Thunder Clap landing there after all")
    local report = ns.db.report
    eq(report.verdicts.missed, 1)
    eq(report.verdicts.changed, 2)
    eq(ns.db.learned["Thunder Clap"].hits, 13, "the cast landed, as far as the skill goes")
    Clean(w)

    -- With nothing said, that change passes for the landing.
    w, ns, mobs = Pack({ saved = Seasoned() })
    for i = 1, 3 do
        mobs[i].engaged = true
    end
    w:enterCombat()
    w:advance(0.5)
    w:cast(CLAP, { hits = { mobs[1], mobs[2] } })
    w:advance(0.5)
    w:applyAura(mobs[3], "Sunder Armor", 30, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- On which skills the icons appear
--------------------------------------------------------------------------------

test("an icon only shows on a skill that can be used right now", function()
    local w, ns = Simple()
    eq(ns.db.usableOnly, true, "the default")
    eq(w:icon("ActionButton1"), "check")
    eq(w:icon("ActionButton3"), "check")

    w:setRange(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "Rend with the boar out of reach: too far, or too close for a skill with a shortest range")
    eq(w:icon("ActionButton3"), "check", "Battle Shout does not mind")
    w:setRange(1, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "back in reach")
    w:drain()
    w:slash("debug")
    check(w:drain():find("Whether a skill can be used: told by the action bar. Whether its target is in reach: "
        .. "told by the action bar.", 1, true), "/se debug says who answers")

    w:setUsable(1, false)
    w:setUsable(3, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "the wrong stance for Rend")
    eq(w:icon("ActionButton3"), nil, "and Battle Shout held back by the game: buffs follow the same rule")
    w:setUsable(1, true)
    w:setUsable(3, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(w:icon("ActionButton3"), "check")
    Clean(w)
end)

test("being short of rage does not take an icon away", function()
    local w, ns = Simple()
    w:setUsable(1, false, true)
    w:setUsable(3, false, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "no rage for Rend: it is still worth pressing once there is")
    eq(w:icon("ActionButton3"), "check", "nor for Battle Shout: buffs follow the same rule")

    w:setRange(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "no rage and out of reach: out of reach still counts")
    w:setRange(1, true)
    w:setUsable(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "and so does the wrong stance")
    w:setUsable(1, false, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")

    local said = ns.db.report.usable
    check(said.Rend.yes and said.Rend.short and said.Rend.no and said.Rend["short, far"],
        "what the game answered is kept for a look afterwards")
    eq(said.Rend.short, 2, "counted each time the answer turned to it, not each time it was asked")
    Clean(w)
end)

test("an icon stays through a fight in which every skill empties the rage bar", function()
    -- A warrior's fight: each skill is pressed the moment there is rage for it,
    -- and spends it, so the game dims every rage skill right after each press.
    local w = World({ combatAuras = "none" })
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, CLAP)
    w:addButton("ActionButton3", 3, BLOCK)
    local ns = w:load()
    eq(ns.db.usableOnly, true, "the default: an icon only on a skill that can be used")
    local function Spend()
        for slot = 1, 3 do
            w:setUsable(slot, false, true)
        end
    end
    local function Regain()
        for slot = 1, 3 do
            w:setUsable(slot, true)
        end
    end
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    Spend() -- no rage before the pull
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "before the pull, with an empty rage bar")
    eq(w:icon("ActionButton3"), "check")

    w:enterCombat()
    Regain()
    w:advance(0.3)
    w:cast(REND)
    Spend()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "Rend went on, and its red X is there although the rage is gone")
    eq(w:icon("ActionButton2"), "check", "Thunder Clap is still to come")
    eq(w:icon("ActionButton3"), "check")

    Regain()
    w:advance(1.5)
    w:cast(BLOCK)
    Spend()
    w:advance(0.3)
    eq(w:icon("ActionButton3"), "cross", "Shield Block too")
    eq(w:icon("ActionButton1"), "cross")
    eq(w:icon("ActionButton2"), "check")

    Regain()
    w:advance(1.5)
    w:cast(CLAP)
    Spend()
    for _ = 1, 20 do
        w:advance(0.1)
        eq(w:icon("ActionButton1"), "cross", "no blinking while the rage bar is empty")
        eq(w:icon("ActionButton2"), "cross")
        eq(w:icon("ActionButton3"), "cross")
    end
    Clean(w)
end)

test("when the game will not say why a skill cannot be used, the icon shows", function()
    -- Not of the action, not of the spell, and on a button with no colours to read.
    local w = Simple({ usableAPI = "reason secret", buttonLook = "none" })
    w:setUsable(1, false, true)
    w:setUsable(3, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "it could be rage, and rage must not hide an icon")
    eq(w:icon("ActionButton3"), "check", "so the doubt goes the icon's way here as well")
    w:setRange(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "out of reach is still told plainly")
    Clean(w)
end)

test("a skill that cannot be used loses its red X as well, and what it did is still known", function()
    local w = Simple({ combatAuras = "ids" })
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    w:setRange(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "nothing to say about a skill that cannot be used")
    w:setRange(1, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "Rend is still on the boar")
    Clean(w)
end)

test("the same skill on two buttons is judged button by button", function()
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, REND, "macro") -- a macro that casts it on something else
    w:load()
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:setRange(2, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(w:icon("ActionButton2"), nil, "only the button that cannot be used goes bare")
    Clean(w)
end)

test("/se usable off shows the icon on every skill", function()
    local w, ns = Simple()
    w:setRange(1, false)
    w:setUsable(3, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil)
    eq(w:icon("ActionButton3"), nil)

    w:drain()
    w:slash("usable off")
    check(w:drain():find("The icons now appear on every skill.", 1, true), "it says so")
    eq(ns.db.usableOnly, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "out of reach, and shown all the same")
    eq(w:icon("ActionButton3"), "check")

    w.usableAsked = 0
    w:advance(2)
    eq(w.usableAsked, 0, "and the game is no longer asked")

    w:slash("usable on")
    check(w:drain():find("The icons now appear only on skills you can use right now.", 1, true))
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil)
    Clean(w)
end)

test("/se usable says and sets on which skills the icons appear", function()
    local w, ns = Simple()
    w:drain()
    w:slash("usable")
    local said = w:drain()
    check(said:find("The icons appear only on skills you can use right now.", 1, true),
        "with nothing after it, it says how things are: " .. said)
    check(said:find("To change that, type /se usable on (only on skills you can use right now) or /se usable off (on "
        .. "every skill).", 1, true), "and how to change them: " .. said)

    w:slash("usable maybe")
    eq(ns.db.usableOnly, true, "a word it does not know changes nothing")
    check(w:drain():find("type /se usable on (only on skills you can use right now) or /se usable off", 1, true))
    w:slash("usable OFF")
    eq(ns.db.usableOnly, false, "capitals do not matter")

    w:slash("off")
    w:drain()
    w:slash("on")
    check(w:drain():find("The icons are on. They appear always, and on every skill.", 1, true),
        "/se on says what to expect")
    w:slash("help")
    check(w:drain():find("/se usable <on | off>", 1, true), "and /se lists the command")
    Clean(w)
end)

test("when the game will not say whether a skill can be used, the icon shows", function()
    -- Not of the action, not of the spell, and on a button with no colours to read.
    for _, api in ipairs({ "none", "secret" }) do
        local w = Simple({ usableAPI = api, buttonLook = "none" })
        w:setRange(1, false)
        w:setUsable(3, false)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "check", api .. ": Rend")
        eq(w:icon("ActionButton3"), "check", api .. ": Battle Shout")
        w:drain()
        w:slash("usable")
        check(w:drain():find("The game is not telling the addon whether a skill can be used, so for now the icons "
            .. "are shown on every skill.", 1, true),
            api .. ": and /se usable owns up to it")
        Clean(w)
    end

    local w = Simple()
    w:drain()
    w:slash("usable")
    check(not w:drain():find("not telling", 1, true), "no such note on a client that answers")
    Clean(w)
end)

test("an older client's plain answers about using a skill are understood", function()
    local w = Simple({ usableAPI = "globals" })
    eq(w:icon("ActionButton1"), "check", "1 for usable, and no word on range")
    w:setRange(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "0 for out of reach")
    w:setRange(1, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "1 for in reach")
    w:setUsable(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "nothing at all for a skill that cannot be used")
    w:setUsable(1, false, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "nothing and then 1 for a skill there is no rage for")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Other ways of finding out whether a skill can be used
--------------------------------------------------------------------------------

test("when the action bar will not say whether a skill can be used, the spell is asked", function()
    local w, ns = Simple({ usableAPI = "secret", spellAPI = "plain", buttonLook = "none" })
    eq(w:icon("ActionButton1"), "check")
    eq(w:icon("ActionButton3"), "check")

    w:setUsable(1, false)
    w:setUsable(3, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "the wrong stance for Rend, as the game says of the spell")
    eq(w:icon("ActionButton3"), nil, "and Battle Shout held back")
    w:setUsable(1, false, true)
    w:setUsable(3, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "only short of rage: that does not hide an icon")
    eq(w:icon("ActionButton3"), "check")

    w:setUsable(1, true)
    w:setRange(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "out of reach, as the game says of the spell")
    w:setRange(1, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")

    w:drain()
    w:slash("usable")
    check(not w:drain():find("not telling", 1, true), "nothing to own up to: the setting does its work")
    w:slash("debug")
    local said = w:drain()
    check(said:find("Whether a skill can be used: not told by the action bar, so asked about the spell. Whether "
        .. "its target is in reach: not told by the action bar, so asked about the spell.", 1, true),
        "/se debug says who answers: " .. said)
    local from = ns.db.report.usableFrom
    check(from and from.calm["spell / spell"], "and so does the saved report, for Rend")
    check(from.calm["spell / -"], "and for Battle Shout, whose reach is not asked: it goes on you")
    eq(from.fight, nil, "nothing from a fight: there was none")
    Clean(w)
end)

test("when neither the action bar nor the spell will say, the button itself is looked at", function()
    local w = Simple({ usableAPI = "secret" })
    eq(w:icon("ActionButton1"), "check", "the game has painted the picture white: the skill can be used")
    eq(w:icon("ActionButton3"), "check")

    w:setUsable(1, false)
    w:setUsable(3, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "Rend is painted grey")
    eq(w:icon("ActionButton3"), nil, "and so is Battle Shout")
    w:setUsable(1, false, true)
    w:setUsable(3, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "blue is short of rage, which does not hide an icon")
    eq(w:icon("ActionButton3"), "check")

    w:setUsable(1, true)
    w:setRange(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "the key's name is red: out of reach")
    w:setRange(1, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")

    w:drain()
    w:slash("usable")
    check(not w:drain():find("not telling", 1, true), "nothing to own up to")
    w:slash("debug")
    local said = w:drain()
    check(said:find("Whether a skill can be used: read off the button's own colours. Whether its target is in "
        .. "reach: read off the button's own colours.", 1, true), "/se debug says how it knows: " .. said)
    Clean(w)

    -- Some bar addons turn the whole picture red out of reach, not the key's name.
    w = Simple({ usableAPI = "secret", buttonLook = "red icon" })
    eq(w:icon("ActionButton1"), "check")
    w:setRange(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "a red picture is out of reach as well")
    w:setRange(1, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)

    -- Colours an addon may not read say nothing, so the icons show.
    w = Simple({ usableAPI = "secret", buttonLook = "secret" })
    w:setRange(1, false)
    w:setUsable(3, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "secret colours: Rend")
    eq(w:icon("ActionButton3"), "check", "secret colours: Battle Shout")
    w:drain()
    w:slash("usable")
    check(w:drain():find("not telling the addon whether a skill can be used", 1, true), "and /se usable owns up")
    Clean(w)
end)

test("why a skill cannot be used is found out another way when the action bar keeps it back", function()
    -- Rend is short of rage and Battle Shout is held back for another reason. The
    -- action bar says of both that they cannot be used, and of neither why.
    local function Told(options, how)
        local w = Simple(options)
        w:setUsable(1, false, true)
        w:setUsable(3, false)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "check", how .. ": short of rage, so the icon stays")
        eq(w:icon("ActionButton3"), nil, how .. ": not rage, so it goes")
        w:setUsable(3, false, true)
        w:advance(0.3)
        eq(w:icon("ActionButton3"), "check", how .. ": and comes back when rage is all that is missing")
        Clean(w)
    end
    Told({ usableAPI = "reason secret", spellAPI = "plain", buttonLook = "none" }, "asked of the spell")
    Told({ usableAPI = "reason secret" }, "read off the button, blue for rage and grey for the rest")
end)

test("a skill does not lose its icon for good to a source that says no to everything", function()
    -- The game does not know the spells by the numbers the bar gives: asked
    -- about them, it says "cannot be used" every time.
    local w = Simple({ usableAPI = "secret", spellAPI = "strange", buttonLook = "none" })
    w:advance(2)
    eq(w:icon("ActionButton1"), "check", "a \"no\" from a source that has never said anything else is not believed")
    eq(w:icon("ActionButton3"), "check")
    w:drain()
    w:slash("usable")
    check(w:drain():find("not telling the addon whether a skill can be used", 1, true), "and /se usable owns up")
    Clean(w)

    -- The bars paint every picture dim, whatever the skill.
    w = Simple({ usableAPI = "none", buttonLook = "dim" })
    w:advance(2)
    eq(w:icon("ActionButton1"), "check", "a bar that is all grey says nothing")
    eq(w:icon("ActionButton3"), "check")
    Clean(w)

    -- Once a button has shown that it can be told apart, its grey counts.
    w = Simple({ usableAPI = "none" })
    eq(w:icon("ActionButton1"), "check")
    w:setUsable(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "white a moment ago, grey now")
    Clean(w)
end)

--- Rend, Thunder Clap and Battle Shout on the bar and a boar targeted, on a
--- client that answers about skills out of a fight and not in one.
local function QuietInFights(options)
    options = options or {}
    options.usableAPI = "combat secret"
    local w = World(options)
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, CLAP)
    w:addButton("ActionButton3", 3, SHOUT)
    return w
end

local function Pull(w)
    local ns = w:load()
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.6)
    return ns
end

test("what a fight hides about skills is read off the buttons, which were checked while the game still answered", function()
    local w = QuietInFights()
    w:setUsable(1, false) -- the wrong stance for Rend, from the start
    local ns = Pull(w)
    eq(w:icon("ActionButton1"), nil, "out of a fight the action bar says so")
    eq(w:icon("ActionButton2"), "check")
    eq(w:icon("ActionButton3"), "check")

    w:enterCombat()
    w:advance(0.6)
    eq(w:icon("ActionButton1"), nil, "in the fight Rend's grey is believed, although Rend was never seen any "
        .. "other way: the other two buttons proved that these bars paint as the game does")
    eq(w:icon("ActionButton2"), "check")
    eq(w:icon("ActionButton3"), "check")
    w:setUsable(1, true)
    w:setUsable(2, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the right stance at last")
    eq(w:icon("ActionButton2"), nil, "and Thunder Clap held back")

    local from = ns.db.report.usableFrom
    check(from.calm["bar / bar"], "the saved report: the action bar answered out of the fight")
    check(from.fight["look / look"] or from.fight["look / bar"], "and the buttons' colours in it")
    Clean(w)
end)

test("a button whose colours contradict the action bar is not believed once the bar falls silent", function()
    local w = QuietInFights({ spellAPI = "none" })
    -- A fourth skill, on a bar addon's button that is drawn dim whatever the skill.
    local odd = w:addButton("BT4Button1", 4, MARK)
    odd.icon.paint = function()
        return 0.4, 0.4, 0.4, 1
    end
    Pull(w)
    eq(w:icon("BT4Button1"), "check", "out of a fight the action bar says it can be used")

    w:enterCombat()
    w:advance(0.6)
    eq(w:icon("BT4Button1"), "check", "grey, and not believed: it was grey while the action bar said yes")
    w:setUsable(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "the game's own buttons are still read")
    w:drain()
    w:slash("usable")
    check(not w:drain():find("not telling", 1, true), "one button without an answer is not the client keeping quiet")
    Clean(w)
end)

test("a spell the game answers wrongly about is not believed once the action bar falls silent", function()
    local w = QuietInFights({ spellAPI = "plain", buttonLook = "none" })
    w:addButton("ActionButton4", 4, MARK)
    w.spells[MARK].strange = true -- it says "cannot be used" of this one whatever happens
    Pull(w)
    eq(w:icon("ActionButton4"), "check", "out of a fight the action bar says it can be used")

    w:enterCombat()
    w:advance(0.6)
    eq(w:icon("ActionButton4"), "check", "\"cannot be used\", and not believed: it said so while the action bar said yes")
    w:setUsable(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "what it says of the other spells still counts")
    Clean(w)
end)

test("the spell and the button are left alone once it is settled that they agree with the action bar", function()
    local w = Simple()
    w:advance(1)
    w.spellAsked, w.lookAsked = 0, 0
    w:setUsable(1, false)
    w:advance(1)
    w:setUsable(1, true)
    w:setRange(1, false)
    w:advance(1)
    eq(w.spellAsked, 0, "the action bar answers, so the spell is not asked")
    eq(w.lookAsked, 0, "and the button is not looked at")
    Clean(w)
end)

test("reach is judged to whoever the skill would go to", function()
    -- A buff that goes on you does not mind how far away your target is.
    local w = Simple()
    w:setRange(3, false)
    w:advance(0.3)
    eq(w:icon("ActionButton3"), "check", "Battle Shout, with the boar out of reach")
    Clean(w)

    -- An attack that leaves its effect on you still has to reach the enemy.
    w = Bar(nil, RAMPAGE)
    w:slash("buff Rampage") -- judged as a buff on you from here on
    local wolf = w:addMob("Wolf")
    w:showPlate(wolf)
    w:target(wolf)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "Rampage, with the wolf in reach")
    w:setRange(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "the wolf is out of reach, and Rampage strikes the wolf")
    Clean(w)

    -- A buff for a friend does mind how far the friend is.
    w = Bar(nil, FORT)
    local guard = w:addMob("Guard", { hostile = false })
    w:target(guard)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "Fortitude for the guard")
    w:setRange(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "the guard is out of reach")
    w:target(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "with nobody targeted it goes on you, and you are always in reach")
    Clean(w)

    -- With nothing targeted, a debuff goes to the enemy the game picks by itself.
    w = Bar(nil, REND)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:softTarget(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "Rend for the boar the game picked")
    w:setRange(1, false, "softenemy")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "which is out of reach")
    check(w.rangeAsked.softenemy, "the game was asked about that boar by name")
    w:setRange(1, true, "softenemy")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)

    -- A client whose call takes no unit is asked the plain way. (Nothing else
    -- to go by here: no call about the spell, no colours on the button.)
    w = Bar({ usableAPI = "no unit", spellAPI = "none", buttonLook = "none" }, REND)
    boar = w:addMob("Boar")
    w:showPlate(boar)
    w:softTarget(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    w:setRange(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "its own notion of who the skill goes to")
    Clean(w)
end)

test("a saved choice about usable skills is kept, and one that makes no sense goes back to the default", function()
    for _, bad in ipairs({ "sometimes", 7 }) do
        local w = World()
        w:addButton("ActionButton1", 1, REND)
        local ns = w:load({ usableOnly = bad })
        eq(ns.db.usableOnly, true, "saved as " .. tostring(bad))
        Clean(w)
    end
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    local ns = w:load({ usableOnly = false })
    eq(ns.db.usableOnly, false, "a real choice survives a reload")
    w:slash("reset")
    eq(ns.db.usableOnly, true, "/se reset goes back to usable skills only")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- The settings panel
--------------------------------------------------------------------------------

local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"

local function Art(w, button)
    return w:overlay(button).textures[1].path
end

local function near(actual, expected, what)
    if math.abs(actual - expected) > 0.01 then
        error(string.format("%s: expected about %s, got %s", what or "value", tostring(expected), tostring(actual)), 2)
    end
end

--- A scenario for the panel runs twice: on a client that has the game's own
--- buttons, tick boxes and sliders, and on one that has none of them, where the
--- panel draws its own. `fn` gets the options to make its world with.
local function panel(name, fn)
    test("settings: " .. name, function()
        fn({})
    end)
    test("settings, drawn by the addon: " .. name, function()
        fn({ noTemplates = true })
    end)
end

--- The tile for an icon, on offer for one of the three results: brings up the
--- Icons tab and picks the result first, as the mouse would.
local function Swatch(w, view, result, choice)
    if view.tab ~= "icons" then
        w:click(view.tabs.icons)
    end
    if view.picked ~= result then
        w:click(view.results[result])
    end
    return view.tiles[choice]
end

local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

--- One step down (-1) or up (1) with the buttons at the ends of the size slider.
local function Step(w, view, direction)
    local slider = view.size.slider
    if slider.native then
        w:click(direction < 0 and slider.frame.Back or slider.frame.Forward)
    else
        w:click(direction < 0 and slider.less or slider.more)
    end
end

test("settings: the panel is added to the game's Options window", function()
    local w = Simple()
    eq(#w.settings.addons, 1, "panels registered under AddOns")
    eq(w.settings.addons[1].name, "Status Efficiency")
    local canvas = w:openSettings()
    check(canvas.view ~= nil, "the panel is built when it is first shown")
    eq(canvas.view.tab, "display", "and opens on the Display tab")
    eq(canvas.view.pages.display:IsVisible(), true)
    eq(canvas.view.pages.icons:IsVisible(), false)
    eq(canvas.view.pages.spells:IsVisible(), false)
    local tabs = 0
    for _ in pairs(canvas.view.tabs) do
        tabs = tabs + 1
    end
    eq(tabs, 4, "four tabs: Display, Icons, Skills and Advanced")
    Clean(w)
end)

panel("the game's own controls are used where the client has them", function(options)
    local w = Simple(options)
    local view = w:openSettings().view
    local native = not options.noTemplates
    eq(view.enable.native == true, native, "the tick box")
    eq(view.size.slider.native == true, native, "the size slider")
    eq(view.size.auto.native == true, native, "the Auto tick box")
    eq(view.defaults.native == true, native, "the Defaults button")
    eq(view.confirm.yes.native == true, native, "the buttons that confirm it")
    eq(view.pane.reset.native == true, native, "the button that resets one spell")
    w:slash("options")
    local window = w.env.StatusEfficiencyOptions
    eq(window.close.template == "UIPanelCloseButtonNoScripts", native, "the window's close button")
    eq(window.view.enable.native == true, native, "and the same in the window of its own")
    Clean(w)
end)

test("/se plain makes the panel draw its own controls from the next reload", function()
    local w, ns = Simple()
    w:drain()
    w:slash("plain")
    eq(ns.db.plain, true)
    check(w:drain():find("/reload", 1, true), "it says a reload is needed")
    eq(w:openSettings().view.enable.native, nil, "panels built from then on are plain")

    local saved = ns.db
    w = Simple() -- the same client, after the reload
    w.ns.db.plain = saved.plain
    local view = w:openSettings().view
    eq(view.enable.native, nil, "no game tick box")
    eq(view.size.slider.native, nil, "no game slider")
    eq(view.defaults.native, nil, "no game button")
    w:click(view.enable.frame)
    eq(w.ns.db.enabled, false, "and it all still works")
    w:drain()
    w:slash("plain")
    eq(w.ns.db.plain, false, "/se plain again goes back")
    check(w:drain():find("game's own buttons and sliders again", 1, true))
    Clean(w)
end)

test("settings: a control of the game's that does not work as expected is replaced, not left half made", function()
    local w, ns = Simple({ brokenTemplates = { MinimalSliderWithSteppersTemplate = true } })
    local view = w:openSettings().view
    eq(view.size.slider.native, nil, "the slider is the addon's own")
    eq(view.enable.native, true, "the other controls are still the game's")
    for i = 1, #w.frames do
        if w.frames[i].template == "MinimalSliderWithSteppersTemplate" then
            eq(w.frames[i].shown, false, "the game's slider that failed is hidden")
        end
    end
    w:slide(view.size.slider.widget, 26)
    eq(ns.db.size, 26, "and the replacement works")
    Clean(w)

    -- Only some of the templates exist.
    w, ns = Simple({ noTemplates = { MinimalCheckboxTemplate = true } })
    view = w:openSettings().view
    eq(view.enable.native, nil)
    eq(view.size.slider.native, true)
    w:click(view.enable.frame)
    eq(ns.db.enabled, false)
    Clean(w)
end)

test("settings: a client short of a font, an atlas, lines or sounds still gets the whole panel", function()
    local w, ns = Simple({
        missingFonts = { GameFontHighlightHuge = true, GameFontHighlightLarge = true }, noAtlas = true, noLines = true,
        noSounds = true, noSpellTexture = true, noActionTexture = true,
    })
    local view = w:openSettings().view
    check(view ~= nil, "the panel is built")
    w:click(Swatch(w, view, "all", "hidden"))
    eq(ns.db.icons.all, "hidden", "the tile for no icon works without its stroke")
    w:click(view.tabs.spells)
    eq(view.spells.rows[1].icon.path, QUESTION, "a spell whose picture cannot be asked for gets a question mark")
    w:slash("options")
    check(w.env.StatusEfficiencyOptions:IsShown())
    Clean(w)
end)

--------------------------------------------------------------------------------
-- The settings panel: looking after itself
--
-- Nobody should have to type a command, or even notice, when something of the
-- game's is missing or does not behave: the panel finds out and helps itself.
--------------------------------------------------------------------------------

--- Every label that has been made in this world, on screen or not.
local function Labels(w)
    local list = {}
    for i = 1, #w.frames do
        for _, label in ipairs(w.frames[i].strings) do
            list[#list + 1] = label
        end
    end
    return list
end

--- How many frames were made from one of the game's templates.
local function Made(w, template)
    local count = 0
    for i = 1, #w.frames do
        if w.frames[i].template == template then
            count = count + 1
        end
    end
    return count
end

local SLIDER, TICK, BUTTON = "MinimalSliderWithSteppersTemplate", "MinimalCheckboxTemplate", "UIPanelButtonTemplate"

test("settings: a control of the game's that fails its test is replaced without a word", function()
    -- What is wrong with it, which control that is, and how to try the replacement.
    local faults = {
        { SLIDER, "stuck", "slider" }, { SLIDER, "hollow", "slider" }, { SLIDER, "mute", "slider" },
        { TICK, "forgets", "tick" }, { TICK, "huge", "tick" }, { BUTTON, "wordless", "button" },
    }
    for _, fault in ipairs(faults) do
        local what = fault[2] .. " " .. fault[3]
        local w, ns = Simple({ brokenTemplates = { [fault[1]] = fault[2] } })
        w:drain()
        local view = w:openSettings().view
        check(view ~= nil, "the panel is built with a " .. what)
        eq(view.size.slider.native == true, fault[3] ~= "slider", "the slider, with a " .. what)
        eq(view.enable.native == true, fault[3] ~= "tick", "the tick box, with a " .. what)
        eq(view.size.auto.native == true, fault[3] ~= "tick", "the Auto tick box, with a " .. what)
        eq(view.defaults.native == true, fault[3] ~= "button", "the Defaults button, with a " .. what)
        eq(view.pane.reset.native == true, fault[3] ~= "button", "the button that resets a spell, with a " .. what)
        eq(Made(w, fault[1]), 1, "one that failed is not tried again for the next control, with a " .. what)

        -- Everything still works.
        w:slide(view.size.slider.widget, 26)
        eq(ns.db.size, 26, "the size slider works, with a " .. what)
        w:click(view.enable.frame)
        eq(ns.db.enabled, false, "the tick box works, with a " .. what)
        w:click(view.enable.frame)
        w:click(view.defaults)
        w:click(view.confirm.yes)
        eq(ns.db.size, 0, "the Defaults button works, with a " .. what)

        -- The window of its own goes the same way, and nothing is said in chat.
        w:slash("options")
        local window = w.env.StatusEfficiencyOptions.view
        eq(window.size.slider.native == true, fault[3] ~= "slider", "the window's slider, with a " .. what)
        eq(Made(w, fault[1]), 1, "nor is it tried again for the window, with a " .. what)
        eq(w:drain(), "", "nothing is said, with a " .. what)

        -- Why is kept, and saved with the settings once the panel closes.
        check(ns.Options.notes.controls[fault[3]]:find("^own: "), "the reason is noted, with a " .. what)
        w:closeSettings()
        eq(ns.db.panel.controls[fault[3]], ns.Options.notes.controls[fault[3]], "and saved, with a " .. what)
        Clean(w)
    end
end)

test("settings: the game's slider is heard whichever way it tells of a move, and once", function()
    for _, fault in ipairs({ false, "no notice", "no hook" }) do
        local what = fault or "nothing wrong"
        local w, ns = Simple(fault and { brokenTemplates = { [SLIDER] = fault } } or nil)
        local view = w:openSettings().view
        eq(view.size.slider.native, true, "the game's slider is kept, with " .. what)

        local changes = 0
        local relayout = ns.Relayout
        ns.Relayout = function(...)
            changes = changes + 1
            return relayout(...)
        end
        w:slide(view.size.slider.widget, 26)
        eq(ns.db.size, 26, "a drag is heard, with " .. what)
        eq(changes, 1, "and acted on once, with " .. what)
        Step(w, view, 1)
        eq(ns.db.size, 27, "so is a step, with " .. what)
        eq(changes, 2, "once, with " .. what)
        eq(view.size.readout:GetText(), "27")
        Clean(w)
    end
end)

test("settings: a control whose art this client lacks is not used, since it would not be seen", function()
    local w = Simple({ missingAtlases = { ["checkmark-minimal"] = true } })
    local view = w:openSettings().view
    eq(view.enable.native, nil, "a tick box whose tick would not show")
    eq(view.size.slider.native, true, "the slider's art is all there")
    check(w.ns.Options.notes.controls.tick:find("art", 1, true), "and why is noted")
    Clean(w)

    w = Simple({ missingAtlases = { Minimal_SliderBar_Button = true } })
    view = w:openSettings().view
    eq(view.size.slider.native, nil, "a slider with no thumb to drag")
    eq(view.enable.native, true)
    Clean(w)

    w = Simple({ missingAtlases = { ["RedButton-Exit"] = true, Options_HorizontalDivider = true } })
    local canvas = w:openSettings()
    w:slash("options")
    eq(w.env.StatusEfficiencyOptions.close.template, nil, "a close button with no face")
    local line
    for _, texture in ipairs(canvas.host.textures) do
        line = line or texture.color
        eq(texture.wantedAtlas, nil, "the heading's rule is not left to art that is not there")
    end
    check(line, "the addon draws the rule under the heading itself")
    Clean(w)

    -- A client that cannot be asked about its art is taken at its word.
    w = Simple({ noAtlasQuery = true })
    view = w:openSettings().view
    eq(view.enable.native, true)
    eq(view.size.slider.native, true)
    Clean(w)
end)

test("settings: if the panel breaks while it is built with the game's controls, it is built again with its own", function()
    -- The game's button is made without complaint, and fails once it is given a click to act on.
    local w, ns = Simple({ brokenTemplates = { [BUTTON] = "late" } })
    w:drain()
    local canvas = w:openSettings()
    local view = canvas.view
    check(view ~= nil, "there is a panel all the same")
    eq(w:drain(), "", "and nothing is said about it")
    eq(view.defaults.native, nil, "its buttons are the addon's own")
    eq(view.enable.native, nil, "and so is the rest, so that it is all of a piece")
    eq(view.size.slider.native, nil)
    eq(#ns.Options.views, 1, "the half-built copy is not kept")
    check(canvas.host:IsVisible(), "the copy that worked is the one on screen")
    local hidden = 0
    for _, child in ipairs(canvas.children) do
        if not child.shown then
            hidden = hidden + 1
        end
    end
    eq(hidden, 1, "and the half-built one is put away")

    w:click(view.zones.RIGHT)
    eq(ns.db.corner, "RIGHT", "it works")
    w:click(view.defaults)
    w:click(view.confirm.yes)
    eq(ns.db.corner, "TOPLEFT")

    -- Later copies do not try the game's controls again this session.
    local made = Made(w, BUTTON)
    w:slash("options")
    local window = w.env.StatusEfficiencyOptions
    check(window:IsShown(), "the window of its own opens")
    eq(window.view.defaults.native, nil)
    eq(window.close.template, nil)
    eq(Made(w, BUTTON), made, "the game's button is not made again")
    eq(w:drain(), "")

    check(ns.Options.notes.rebuilt:find("click script", 1, true), "what went wrong is noted")
    w:closeSettings()
    check(ns.db.panel.rebuilt:find("click script", 1, true), "and saved with the settings")
    eq(ns.db.plain, false, "the player's own choice of drawing is left alone")
    Clean(w)

    -- The same when the window of its own is the first copy to be built.
    w, ns = Simple({ brokenTemplates = { [BUTTON] = "late" } })
    w:drain()
    w:slash("options")
    window = w.env.StatusEfficiencyOptions
    check(window:IsShown(), "the window opens")
    eq(w:drain(), "")
    eq(window.view.defaults.native, nil)
    eq(#w.env.UISpecialFrames, 1, "Escape closes it, and only it")
    eq(#ns.Options.views, 1)
    w:click(window.close)
    eq(window:IsShown(), false)
    eq(w:openSettings().view.defaults.native, nil, "and the Options window follows suit")
    Clean(w)
end)

--- Brings everything the panel can say on screen at least once, in both
--- copies: all four tabs, the note for two results on one icon, the box for a
--- texture of your own, each spell in the pane, and the question before a reset.
local function Tour(w)
    local canvas = w:openSettings()
    w:slash("options")
    local window = w.env.StatusEfficiencyOptions
    if not window:IsShown() then
        w:slash("options")
    end
    for _, view in ipairs({ canvas.view, window.view }) do
        w:click(view.tabs.display)
        w:click(view.defaults)
        w:click(view.confirm.no)
        w:click(Swatch(w, view, "some", "check")) -- two results share an icon, so the note about it is up
        w:click(Swatch(w, view, "all", "custom"))
        w:click(view.defaults)
        w:click(view.confirm.no)
        w:click(view.tabs.spells)
        for _, info in ipairs(view.spells.items) do
            view.Select(info.name)
        end
        -- Each group in the pane, with a question about it up: the offensive
        -- skills differ in who they are checked on, so a click there asks first.
        local group = view.groupPane
        w:click(view.spells.groups.defensive)
        w:click(view.spells.groups.offensive)
        for _, button in ipairs({ group.on.buttons.all, group.shared.buttons.mine }) do
            if group:IsShown() and group.same[button == group.on.buttons.all and "on" or "shared"] == nil then
                w:click(button)
                w:click(view.confirm.no)
            end
        end
        w:click(view.defaults)
        w:click(view.confirm.no)
        -- A skill's list of other effects: one named and taken off again, its question up once.
        for _, info in ipairs(view.spells.items) do
            if w.ns.Spells:Tracking(info) then
                view.Select(info.name)
                w:click(view.pane.listed)
                local list = view.samePane
                w:type(list.box, "Expose Armor")
                w:click(list.clear)
                w:click(view.confirm.no)
                w:click(list.lines[1].remove)
                w:click(list.back)
                break
            end
        end
        -- The Advanced tab, with each of its three questions up once.
        w:click(view.tabs.advanced)
        w:click(view.defaults)
        w:click(view.confirm.no)
        w:click(view.wipe)
        w:click(view.confirm.no)
        if view.immuneAll:IsEnabled() then
            w:click(view.immuneAll)
            w:click(view.confirm.no)
        end
    end
    return canvas.view, window.view
end

test("settings: in the game's standard font no label is drawn smaller", function()
    local w = Bar(nil, REND, HEROIC, SHOUT, CLAP, MARK, HAWK, SUNDER, DEMO)
    local view = Tour(w)
    local fitted = 0
    for _, label in ipairs(Labels(w)) do
        if label.fitRoom then
            fitted = fitted + 1
            eq(label.textScale or 1, 1, "the scale of \"" .. tostring(label.text) .. "\"")
            check(not label.fitCut, "\"" .. tostring(label.text) .. "\" is whole")
        end
    end
    check(fitted > 150, "the panel's labels are measured: " .. fitted)
    for _, preview in pairs(view.previews) do
        eq(preview.caption.textScale or 1, 1, "the captions beside the preview")
    end
    eq(next(w.ns.Options.notes.fonts), nil, "no font had to be replaced")
    Clean(w)
end)

--- Fails unless every fitted label in the world is inside the room it has.
local function Fits(w, what)
    local smaller, which = 0, {}
    for _, label in ipairs(Labels(w)) do
        local scale = label.textScale or 1
        check(scale >= 0.7 - 1e-9, "\"" .. tostring(label.text) .. "\" is too small to read, " .. what)
        if scale < 1 then
            smaller = smaller + 1
            which[#which + 1] = string.format("\"%s\" at %.2f", tostring(label.text), scale)
        end
        if label.fitLines then
            eq(label.maxLines, label.fitLines, "lines \"" .. tostring(label.text) .. "\" may take, " .. what)
        elseif label.fitRoom then
            check(label:GetStringWidth() <= label.fitRoom + 0.5, string.format("\"%s\" is %.0f wide in room for %.0f, %s",
                tostring(label.text), label:GetStringWidth(), label.fitRoom, what))
        end
    end
    return smaller, table.concat(which, "; ")
end

test("settings: the rooms are large enough for letters a third wider than the standard font's", function()
    -- The game's own font was measured a fifth wider than the pretend client's
    -- letters, and up to two fifths on a short word. Nothing may have to give
    -- for that: no label is drawn smaller, and none is cut short.
    for _, wider in ipairs({ 1.2, 1.35 }) do
        local what = "letters " .. wider .. " times as wide"
        local w = Bar({ fontWidth = wider }, REND, HEROIC, SHOUT, CLAP, MARK, HAWK, SUNDER, DEMO)
        Tour(w)
        local smaller, which = Fits(w, what)
        eq(smaller, 0, "labels that had to shrink, with " .. what .. ": " .. which)
        for _, label in ipairs(Labels(w)) do
            check(not label.fitCut, "\"" .. tostring(label.text) .. "\" is whole, with " .. what)
        end
        Clean(w)
    end
end)

test("settings: in a far wider font labels are drawn smaller, and none outgrows its room", function()
    for _, wider in ipairs({ 1.8, 2.5 }) do
        local what = "letters " .. wider .. " times as wide"
        local w, ns = Bar({ fontWidth = wider }, REND, HEROIC, SHOUT, CLAP, MARK, HAWK, SUNDER, DEMO)
        local view = Tour(w)
        check(Fits(w, what) > 0, "some labels had to shrink, with " .. what)

        -- What a result is called ends before the note at the far end of its line.
        w:click(view.tabs.icons)
        for _, key in ipairs({ "none", "some", "all" }) do
            local name, clash, row = view.names[key], view.clashes[key], view.results[key]
            local ends = 48 + name:GetStringWidth()
            local starts = clash:IsShown() and row.width - 8 - clash:GetStringWidth() or row.width
            check(ends <= starts + 0.5, "the name of " .. key .. " ends before the note, with " .. what)
        end

        -- A click on a tick box's words still lands on the box, and no further.
        local auto = view.size.auto
        local reach = -auto.frame.hitInsets[2] - 6
        near(reach, auto.label:GetStringWidth(), "how far the tick box reaches, with " .. what)

        -- What had to give is noted for later.
        w:closeSettings()
        check(next(ns.db.panel.tight) ~= nil, "tight labels are saved with the settings, with " .. what)
        Clean(w)
    end
end)

test("settings: a client whose labels cannot be drawn smaller still gets the whole panel", function()
    local w, ns = Bar({ fontWidth = 2.5, noTextScale = true }, REND, HEROIC, SHOUT)
    local view = w:openSettings().view
    check(view ~= nil, "the panel is built")
    for _, label in ipairs(Labels(w)) do
        eq(label.textScale, nil)
    end
    w:click(view.tabs.spells)
    eq(view.spells.intro.maxLines, 2, "what wraps is still kept to the lines it has room for")
    local name = view.pane.showArea.label
    eq(name:GetText(), "Show an icon")
    check(name:GetUnboundedStringWidth() > 112, "what a row is called is too long for its room in this font")
    check(name.fitCut and name:GetStringWidth() <= 112 and name.wordWrap == false,
        "and what has one line is cut short where its room ends, so that it never runs into what comes after it")
    for _, label in ipairs(Labels(w)) do
        if label.fitRoom and not label.fitLines then
            check(label:GetStringWidth() <= label.fitRoom + 0.5, "\"" .. tostring(label.text) .. "\" keeps to its room")
        end
    end
    w:click(view.tabs.display)
    w:click(view.zones.RIGHT)
    eq(ns.db.corner, "RIGHT")
    Clean(w)
end)

test("settings: a font this client lacks is replaced by its nearest neighbour", function()
    local w, ns = Simple({ missingFonts = { GameFontHighlightSmall = true, GameFontDisableSmall = true } })
    local view = w:openSettings().view
    eq(view.sizeNote.font, "GameFontNormalSmall", "the font of a line under a control")
    eq(view.footer.font, "GameFontNormalSmall", "the font of the line at the foot of the panel")
    eq(view.input.font, "GameFontNormalSmall", "the font of a box to type in")
    eq(ns.Options.notes.fonts.GameFontHighlightSmall, "GameFontNormalSmall", "it is noted")
    w:click(view.appear.buttons.combat)
    eq(ns.db.appear, "combat")
    Clean(w)

    -- The large white font of the headings has a gold neighbour of the same size.
    w, ns = Simple({ missingFonts = { GameFontHighlightLarge = true } })
    view = w:openSettings().view
    eq(ns.Options.notes.fonts.GameFontHighlightLarge, "GameFontNormalLarge")
    Clean(w)

    -- Not one of the fonts: the game's everyday typeface, by its file.
    local all = {}
    for _, font in ipairs({ "GameFontNormal", "GameFontNormalLarge", "GameFontNormalSmall", "GameFontHighlight",
        "GameFontHighlightSmall", "GameFontHighlightHuge", "GameFontHighlightLarge", "GameFontDisable",
        "GameFontDisableSmall" }) do
        all[font] = true
    end
    w, ns = Simple({ missingFonts = all, noTemplates = true })
    w:drain()
    view = w:openSettings().view
    check(view ~= nil, "the panel is built without a single font to borrow")
    eq(w:drain(), "")
    eq(view.footer.fontFile, "Fonts\\FRIZQT__.TTF")
    eq(view.footer.fontHeight, 10, "small text stays small")
    eq(view.tabs.spells.label.fontHeight, 12)
    eq(view.input.fontFile, "Fonts\\FRIZQT__.TTF", "boxes to type in too")
    eq(ns.Options.notes.fonts.GameFontNormal, "none")
    w:click(view.tabs.spells)
    eq(view.spells.rows[1].name:GetText(), "Battle Shout")
    w:slash("options")
    check(w.env.StatusEfficiencyOptions:IsShown())
    Clean(w)
end)

test("settings: on a smaller page of the Options window the whole panel is drawn smaller", function()
    local w, ns = Simple()
    local canvas = w:openSettings()
    eq(canvas.host.scale, nil, "the usual page: drawn as it is")
    eq(ns.Options.notes.page, "665 x 601", "the page it was given is noted")
    near(canvas.view.previews.none.button.width, 45, "the pretend buttons are life-size")
    local point, anchor, _, x = canvas.view.divider:GetPoint(1)
    check(point == "TOP" and anchor == canvas and x == 0,
        "the game's divider runs across the middle of the page, which is wider than the panel, as on the game's own pages")
    Clean(w)

    w, ns = Simple({ settingsPage = { 500, 450 } })
    canvas = w:openSettings()
    near(canvas.host.scale, 0.75, "three quarters as large, to fit 500 by 450")
    check(640 * canvas.host.scale <= 500 and 600 * canvas.host.scale <= 450, "all of it is on the page")
    near(canvas.view.previews.none.button.width, 60,
        "the pretend buttons grow in the panel's units, so that they stay life-size on screen")
    w:click(canvas.view.zones.RIGHT)
    eq(ns.db.corner, "RIGHT")

    -- The Options window settles on another size while the panel is up.
    w.settingsCanvas:SetSize(320, 601)
    canvas.scripts.OnSizeChanged(canvas, 320, 601)
    near(canvas.host.scale, 0.5, "half as large, and no smaller than that")
    w.settingsCanvas:SetSize(900, 700)
    canvas.scripts.OnSizeChanged(canvas, 900, 700)
    near(canvas.host.scale, 1, "back to full size on a roomy page, and never larger")
    near(canvas.view.previews.none.button.width, 45)
    w:closeSettings()
    eq(ns.db.panel.page, "900 x 700")
    eq(ns.db.panel.scale, 1)
    Clean(w)

    -- A window of its own is not at the mercy of anybody's page.
    w:slash("options")
    eq(w.env.StatusEfficiencyOptions.scale, nil)
    Clean(w)
end)

test("settings: what the panel found out about this client is saved with the settings", function()
    local w, ns = Simple()
    eq(ns.db.panel, nil, "nothing until the panel has been built")
    w:openSettings()
    local saved = ns.db.panel
    eq(saved.version, ns.VERSION)
    eq(saved.build, BUILD)
    eq(saved.plain, false)
    eq(saved.controls.button, "game")
    eq(saved.controls.tick, "game")
    eq(saved.controls.slider, "game")
    eq(saved.rebuilt, nil)
    eq(saved.failed, nil)
    w:slash("options")
    eq(ns.db.panel.controls.close, "game", "the window adds its close button")
    Clean(w)

    w, ns = Simple({ noTemplates = true })
    w:openSettings()
    check(ns.db.panel.controls.tick:find("^own: .*MinimalCheckboxTemplate"), "a missing template is named")
    Clean(w)
end)

panel("the tick box turns the icons off and on, like /se off and /se on", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    w:slash("options")
    local window = w.env.StatusEfficiencyOptions.view
    w:advance(0.2)
    eq(view.enable.ticked, true)
    eq(w:icon("ActionButton1"), "check")

    w:click(view.enable.frame)
    eq(ns.db.enabled, false)
    eq(view.enable.ticked, false)
    eq(window.enable.ticked, false, "the other copy follows")
    if view.enable.native then
        eq(window.enable.frame:GetChecked(), false, "the game's box is unticked too")
    end
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "no icons, not even samples")
    check(view.footer:GetText():find("turned off", 1, true), "and the panel says why")
    eq(view.off:GetText(), "The icons are turned off.", "beside the tick box too")

    w:slash("on")
    eq(view.enable.ticked, true, "/se on ticks it again")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    w:slash("off")
    eq(view.enable.ticked, false, "/se off unticks it")

    w:click(window.enable.frame)
    eq(ns.db.enabled, true)
    eq(view.enable.ticked, true)
    if view.enable.native then
        eq(view.enable.frame:GetChecked(), true)
    end
    Clean(w)
end)

panel("picking when the icons appear", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    eq(view.appear.picked, "always", "what these scenarios load with")
    eq(view.appear.buttons.always.picked, true)
    eq(view.appear.buttons.always.label:GetText(), "Always")
    eq(view.appear.buttons.combat.label:GetText(), "When you are in combat")
    eq(view.appear.buttons.group.label:GetText(), "When you or your group are in combat")
    eq(view.appear.buttons.target, nil, "three choices, and the one earlier versions had is not among them")

    w:click(view.appear.buttons.combat)
    eq(ns.db.appear, "combat")
    eq(view.appear.picked, "combat")
    eq(view.appear.buttons.always.picked, false)
    w:slash("when group")
    eq(view.appear.picked, "group", "/se when moves it too")
    w:click(view.appear.buttons.always)
    eq(ns.db.appear, "always")
    w:click(view.appear.buttons.group)
    eq(ns.db.appear, "group")
    eq(view.appear.buttons.group.picked, true)

    local title, lines = w:hover(view.appear.buttons.group)
    eq(title, "When you or your group are in combat")
    check(lines[1]:find("party or raid", 1, true), "each choice explains itself: " .. tostring(lines[1]))
    w:unhover(view.appear.buttons.group)
    eq(w.tooltip, nil)
    title, lines = w:hover(view.appear.buttons.combat)
    eq(title, "When you are in combat")
    check(lines[1]:find("only while you yourself are in combat", 1, true), tostring(lines[1]))
    w:unhover(view.appear.buttons.combat)

    w:click(view.enable.frame)
    near(view.appear.frame:GetAlpha(), 0.35, "dimmed while the icons are off")
    w:click(view.appear.buttons.always)
    eq(ns.db.appear, "group", "and a click on a choice changes nothing then")
    w:click(view.enable.frame)
    near(view.appear.frame:GetAlpha(), 1)

    w:closeSettings()
    w:advance(0.3)
    eq(w:icon("ActionButton3"), nil, "an enemy is targeted, but nobody is fighting")
    w:enterCombat()
    w:advance(0.3)
    eq(w:icon("ActionButton3"), "check", "and now you are")
    Clean(w)
end)

panel("picking on which skills the icons appear", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    w:slash("options")
    local window = w.env.StatusEfficiencyOptions.view
    eq(view.usable.picked, "usable", "only on usable skills to begin with")
    eq(view.usable.buttons.usable.picked, true)
    eq(view.usable.buttons.always.label:GetText(), "Every skill")
    eq(view.usable.buttons.usable.label:GetText(), "Only skills you can use right now")
    eq(view.usableNote:GetText(), "A skill that is only waiting for rage, mana, energy or its cooldown keeps its icon.",
        "what does not hide an icon is said under the two")

    w:click(view.usable.buttons.always)
    eq(ns.db.usableOnly, false)
    eq(view.usable.picked, "always")
    eq(view.usableNote:GetText(), "", "nothing to add to every skill")
    eq(window.usable.picked, "always", "the other copy follows")
    w:slash("usable on")
    eq(view.usable.picked, "usable", "/se usable moves it too")

    local title, lines = w:hover(view.usable.buttons.usable)
    eq(title, "Only skills you can use right now")
    check(lines[1]:find("out of range", 1, true), "each choice explains itself: " .. tostring(lines[1]))
    check(lines[1]:find("cooldown", 1, true), "and says what does not count")
    w:unhover(view.usable.buttons.usable)

    w:click(view.enable.frame)
    near(view.usable.frame:GetAlpha(), 0.35, "dimmed while the icons are off")
    w:click(view.enable.frame)
    near(view.usable.frame:GetAlpha(), 1)

    -- Sample icons are for judging the look, so they show on every button.
    w:setUsable(1, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "a sample, on a skill that cannot be used")
    w:closeSettings()
    w.env.StatusEfficiencyOptions:Hide()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "the real icon stays away")
    eq(w:icon("ActionButton3"), "check")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- The settings panel, Advanced tab: what the addon does when enemy nameplates are off
--------------------------------------------------------------------------------

local PLATES_READ = "The addon reads the enemies near you from their nameplates."
local PLATES_NEEDED = "Without enemy nameplates, the icons see fewer enemies."
local PLATES_MISSED = "Enemy nameplates are off, so the icons see fewer enemies."
local PLATES_LATER = "The addon turns enemy nameplates on when your fight ends."

panel("Advanced tab, enemy nameplates: three choices, the same setting as /se nameplates, and a line that says what is so now",
    function(options)
        local w, ns = Simple(options)
        local view = w:openSettings().view
        w:slash("options")
        local window = w.env.StatusEfficiencyOptions.view
        w:click(view.tabs.advanced)
        w:click(window.tabs.advanced)
        eq(ns.db.nameplates, "on", "a new install turns them back on and says so")
        eq(view.plates.picked, "on")
        eq(view.plates.buttons.on.picked, true)
        eq(view.platesNote:GetText(), PLATES_READ, "under the choices: why the addon cares")
        local title, lines = w:hover(view.platesLabel)
        eq(title, "If nameplates are off")
        eq(lines[1], "The addon reads the enemies around you from their nameplates. While enemy nameplates are off, a "
            .. "skill that hits every enemy around you is only checked on your target, your focus, the enemy under your "
            .. "mouse, the enemy the game picks for you and your party's targets. Choose what the addon does when it "
            .. "finds them off.")
        w:unhover(view.platesLabel)

        -- The choices are the ones the addon knows, in its order, and each says what it does.
        local choices = ns.Options.PLATES_CHOICES
        eq(#choices, #ns.NAMEPLATE_CHOICES, "as many choices as the addon has")
        for i = 1, #choices do
            eq(choices[i].key, ns.NAMEPLATE_CHOICES[i], "choice " .. i)
            check(view.plates.buttons[choices[i].key], "a button for " .. choices[i].key)
        end
        eq(view.plates.buttons.on.label:GetText(), "Turn them on and tell me")
        eq(view.plates.buttons.tell.label:GetText(), "Only tell me")
        eq(view.plates.buttons.off.label:GetText(), "Do nothing")
        title, lines = w:hover(view.plates.buttons.on)
        eq(title, "Turn them on and tell me")
        eq(lines[1], "The addon switches enemy nameplates back on and says so in chat. The game does not allow that "
            .. "during a fight, so then the addon does it when the fight ends.")
        w:unhover(view.plates.buttons.on)
        title, lines = w:hover(view.plates.buttons.tell)
        eq(title, "Only tell me")
        eq(lines[1], "The addon says in chat that enemy nameplates are off, and leaves them off.")
        w:unhover(view.plates.buttons.tell)
        title, lines = w:hover(view.plates.buttons.off)
        eq(title, "Do nothing")
        eq(lines[1], "The addon leaves enemy nameplates off, and says nothing in chat.")
        w:unhover(view.plates.buttons.off)

        -- The row stands in the column of the other settings, its line under it, all inside the page.
        local row, note = view.plates.frame, view.platesNote
        eq(row.point[4], view.appear.frame.point[4], "the choices start where the controls of the other tabs do")
        check(row.point[4] + row:GetWidth() <= 624.01, "and end inside the page")
        eq(note.point[4], row.point[4], "the line starts under the choices")
        check(note.point[5] <= row.point[5] - 20, "below them")
        check(note.point[4] + note.fitRoom <= 624.01, "and ends inside the page")
        check(view.problemHeading.point[5] <= note.point[5] - 13 - 6, "the next heading stands clear of the line")

        -- "Do nothing" leaves the game's setting as it finds it.
        w:click(view.plates.buttons.off)
        eq(ns.db.nameplates, "off")
        eq(view.plates.picked, "off")
        eq(view.plates.buttons.on.picked, false)
        eq(window.plates.picked, "off", "the other copy follows")
        eq(w:platesShown(), true, "the choice never turns the nameplates off")
        eq(view.platesNote:GetText(), PLATES_NEEDED, "the line says what the nameplates are for")
        w:setPlates(false)
        w:advance(0.6)
        eq(w:platesShown(), false, "you can turn them off yourself, and they stay off")
        eq(view.platesNote:GetText(), PLATES_MISSED,
            "the row follows the game's setting while the tab is open, and says what it costs")
        eq(window.platesNote:GetText(), PLATES_MISSED)

        -- "Only tell me" leaves them off as well.
        w:click(window.plates.buttons.tell)
        eq(ns.db.nameplates, "tell")
        eq(w:platesShown(), false)
        eq(view.plates.picked, "tell")
        eq(view.platesNote:GetText(), PLATES_MISSED)
        w:setPlates(true)
        w:advance(0.6)
        eq(view.platesNote:GetText(), PLATES_NEEDED)

        -- "Turn them on and tell me", picked while they are off, brings them back at once.
        w:setPlates(false)
        w:advance(0.6)
        w:click(view.plates.buttons.on)
        eq(ns.db.nameplates, "on")
        eq(w:platesShown(), true, "picking it turns them on")
        eq(view.plates.picked, "on")
        eq(view.platesNote:GetText(), PLATES_READ)

        -- The chat command and the row are one setting, and chat puts it in the words of the choices.
        local byKey = {}
        for i = 1, #choices do
            byKey[choices[i].key] = choices[i]
        end
        for _, key in ipairs({ "off", "tell", "on" }) do
            local said = Answer(w, "nameplates " .. key)
            check(said:find("When enemy nameplates are off, the addon now " .. byKey[key].words .. ".", 1, true),
                "/se nameplates " .. key .. " says it in the row's words: " .. said)
            eq(ns.db.nameplates, key)
            eq(view.plates.picked, key, "/se nameplates " .. key .. " moves the row")
            eq(window.plates.picked, key, "in both copies")
        end
        check(Answer(w, "nameplates"):find("When enemy nameplates are off, the addon " .. byKey.on.words .. ".", 1, true),
            "/se nameplates alone says which choice is set, in the same words")

        -- With the icons turned off the addon does nothing by itself, so the row is greyed and says why.
        w:click(view.tabs.display)
        w:click(view.enable.frame)
        eq(ns.db.enabled, false)
        w:click(view.tabs.advanced)
        eq(view.plates.enabled, false, "greyed while the icons are off, like the rows of the Display tab")
        eq(view.platesNote:GetText(), "While the icons are off, the addon leaves nameplates alone.")
        w:click(view.plates.buttons.off)
        eq(ns.db.nameplates, "on", "and it takes no clicks")
        w:click(view.tabs.display)
        w:click(view.enable.frame)
        w:click(view.tabs.advanced)
        eq(view.plates.enabled, true)
        eq(view.platesNote:GetText(), PLATES_READ)
        w:drain()
        Clean(w)
    end)

panel("Advanced tab, enemy nameplates: in a fight the row says that they come back when it ends", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    w:click(view.tabs.advanced)
    w:enterCombat()
    w:setPlates(false) -- a slip of the finger in the middle of a fight
    w:advance(0.6)
    eq(w:platesShown(), false, "the game lets no addon change this in a fight")
    eq(w.platesBlocked or 0, 0, "so the addon does not try")
    eq(view.plates.picked, "on")
    eq(view.platesNote:GetText(), PLATES_LATER)

    -- Another choice and back again in the fight: nothing is tried then either.
    w:click(view.plates.buttons.off)
    eq(view.platesNote:GetText(), PLATES_MISSED)
    w:click(view.plates.buttons.on)
    eq(ns.db.nameplates, "on")
    eq(w.platesBlocked or 0, 0, "a choice made in a fight waits for its end as well")
    eq(view.platesNote:GetText(), PLATES_LATER)

    w:leaveCombat()
    w:advance(0.6)
    eq(w:platesShown(), true, "the fight is over, and they are back")
    eq(view.platesNote:GetText(), PLATES_READ)
    Clean(w)
end)

panel("Advanced tab, enemy nameplates: where the game will not let the addon turn them on, the row says so", function(options)
    options.plates = false
    options.platesLocked = true
    local w, ns = Simple(options)
    w:advance(2.5)
    local view = w:openSettings().view
    w:click(view.tabs.advanced)
    eq(w:platesShown(), false)
    eq(view.plates.picked, "on", "the choice is still what you asked for")
    eq(view.platesNote:GetText(), "The game did not let the addon turn enemy nameplates on.")
    w:click(view.plates.buttons.off)
    eq(ns.db.nameplates, "off")
    eq(view.platesNote:GetText(), PLATES_MISSED, "left alone, the row says what nameplates that are off cost")
    Clean(w)
end)

panel("Advanced tab, enemy nameplates: in a game that does not announce the change, the row says that they come back in a moment",
    function(options)
        options.settingEvents = false
        local w = Simple(options)
        local view = w:openSettings().view
        w:click(view.tabs.advanced)
        w:setPlates(false)
        w:advance(0.6)
        eq(w:platesShown(), false, "the addon has not looked at the game's setting yet")
        eq(view.platesNote:GetText(), "The addon turns enemy nameplates on in a moment.")
        w:advance(2)
        eq(w:platesShown(), true, "the addon looked, and turned them on")
        w:advance(0.6)
        eq(view.platesNote:GetText(), PLATES_READ)
        Clean(w)
    end)

panel("Advanced tab, enemy nameplates: where the game's setting cannot be read, the row still says what the choice does",
    function(options)
        options.noCVars = true
        local w, ns = Simple(options)
        local view = w:openSettings().view
        w:click(view.tabs.advanced)
        eq(ns.EnemyPlates(), nil, "the addon cannot tell whether they are on")
        eq(view.plates.picked, "on")
        eq(view.platesNote:GetText(), PLATES_READ)
        w:click(view.plates.buttons.tell)
        eq(ns.db.nameplates, "tell")
        eq(view.platesNote:GetText(), PLATES_NEEDED)
        Clean(w)
    end)

panel("sample icons show on the real buttons while the Display or the Icons tab is open", function(options)
    local w = World(options)
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, HEROIC)
    w:addButton("ActionButton3", 3, SHOUT)
    w:addButton("ActionButton4", 4, nil)
    w:install() -- icons only with an enemy targeted, and nothing is targeted
    eq(w:icon("ActionButton1"), nil)

    local view = w:openSettings().view
    w:advance(0.2)
    eq(w:icon("ActionButton1"), "check", "the three results in turn")
    eq(w:icon("ActionButton2"), "partial", "on every button that holds a spell, with an icon of its own or not")
    eq(w:icon("ActionButton3"), "cross")
    eq(w:icon("ActionButton4"), nil, "an empty button stays empty")
    check(view.footer:GetText():find("sample icons", 1, true), "the panel says what they are")

    w:click(view.tabs.spells)
    w:advance(0.2)
    eq(w:icon("ActionButton1"), nil, "not while the Skills tab is up")
    w:click(view.tabs.icons)
    w:advance(0.2)
    eq(w:icon("ActionButton2"), "partial", "the Icons tab is about how they look too")
    check(view.footer:GetText():find("sample icons", 1, true), "and says so")
    w:click(view.tabs.advanced)
    w:advance(0.2)
    eq(w:icon("ActionButton2"), nil, "not while the Advanced tab is up, which is not about how they look")
    check(not view.footer:GetText():find("sample icons", 1, true), "and nothing is said of them there")
    w:click(view.tabs.display)
    w:advance(0.2)
    eq(w:icon("ActionButton2"), "partial")

    w:closeSettings()
    w:advance(0.2)
    eq(w:icon("ActionButton2"), nil, "gone when the Options window closes")
    w:openSettings()
    w:advance(0.2)
    eq(w:icon("ActionButton2"), "partial", "back when it opens again")
    w:leaveSettings()
    w:advance(0.2)
    eq(w:icon("ActionButton2"), nil, "gone when the Options window moves to another page")

    w:slash("options")
    w:advance(0.2)
    eq(w:icon("ActionButton2"), "partial", "the window of its own does the same")
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.1) -- a report in the very frame a target is picked is about the picking
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "in a fight the real icons take over")
    eq(w:icon("ActionButton2"), nil)
    w:leaveCombat()
    w:target(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "partial", "and the samples come back after it")
    w:slash("options")
    w:advance(0.2)
    eq(w:icon("ActionButton2"), nil, "until the window closes")
    Clean(w)
end)

panel("the preview shows all three icons life-size, where and as large as on the bars", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    for _, state in ipairs(ns.Icons.STATES) do
        local preview = view.previews[state.key]
        eq(preview.button.width, 45, "a pretend button as large as a real one")
        eq(preview.icon.path, ns.Icons.Texture(state.key), "with the icon for " .. state.key)
        eq(preview.icon.width, 16, "the size it is on the bars")
        eq(preview.icon.point[1], "TOPLEFT", "in the same spot")
        eq(preview.caption:GetText(), state.title, "and the result's name beside it")
        local title, lines = w:hover(preview.slot)
        eq(title, state.title, "the mouse on it says what the result means")
        eq(lines[1], state.detail)
        w:unhover(preview.slot)
    end
    eq(view.previews.none.face.path, 130000 + SHOUT, "the pretend buttons wear spells from your own bars")
    eq(view.previews.some.face.path, 130000 + REND, "those with an icon first")
    eq(view.previews.all.face.path, 130000 + HEROIC)

    w:slash("size 30")
    w:slash("corner br")
    eq(view.previews.some.icon.width, 30)
    eq(view.previews.some.icon.point[1], "BOTTOMRIGHT")
    Clean(w)
end)

test("settings: the preview follows the size the action buttons are really drawn at", function()
    local w = World()
    local button = w:addButton("ActionButton1", 1, REND)
    button.scale = 0.8 -- a bar that has been scaled down
    local ns = w:load()
    local view = w:openSettings().view
    near(view.previews.none.button.width, 36, "45 wide drawn at 0.8")
    near(view.previews.none.icon.width, 16 * 0.8, "and the icon scaled with it")

    button.scale, button.width = 1, 90 -- or a bar addon with very large buttons
    ns.Relayout()
    ns.Options.RefreshAll()
    eq(view.previews.none.button.width, 60, "a pretend button never outgrows its room")
    near(view.previews.none.icon.width, 32 * 60 / 90, "the icon keeps its share of the button")

    w:slash("size 48")
    eq(view.previews.none.slot.clips, true, "an icon set far too large is cut off at the edge of the room")
    Clean(w)

    -- Before any button has been found there is still something to show.
    w = World()
    w:load()
    view = w:openSettings().view
    eq(view.previews.none.button.width, 45, "a standard button")
    eq(view.previews.none.face.path, "Interface\\Icons\\INV_Misc_QuestionMark")
    Clean(w)
end)

panel("nine squares say where the icon sits, and a click on one moves it on every button", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    eq(w:overlay("ActionButton1").point[1], "TOPLEFT", "starts in the top left")
    eq(view.zones.TOPLEFT.picked, true, "and that square is the one marked")
    eq(view.where:GetText(), "Top left", "with its name beside the nine")

    w:click(view.zones.BOTTOMRIGHT)
    eq(ns.db.corner, "BOTTOMRIGHT")
    eq(w:overlay("ActionButton1").point[1], "BOTTOMRIGHT", "the real icon moved")
    eq(view.previews.none.icon.point[1], "BOTTOMRIGHT", "and so did all three previews")
    eq(view.previews.some.icon.point[1], "BOTTOMRIGHT")
    eq(view.zones.BOTTOMRIGHT.picked, true)
    eq(view.zones.TOPLEFT.picked, false, "one square is marked at a time")
    eq(view.where:GetText(), "Bottom right")

    w:click(view.zones.TOP)
    eq(w:overlay("ActionButton1").point[1], "TOP", "edges work as well as corners")
    eq(w:hover(view.zones.CENTER), "Middle", "each square says where it is")
    w:unhover(view.zones.CENTER)

    -- The squares are laid out like the button itself: three lines of three.
    local count = 0
    for position, zone in pairs(view.zones) do
        count = count + 1
        local _, _, _, x, y = zone:GetPoint(1)
        eq(x, (zone.column - 1) * 22, position .. " is in its column")
        eq(y, -(zone.row - 1) * 22, position .. " is on its line")
    end
    eq(count, 9)
    eq(view.zones.TOPLEFT.row .. "," .. view.zones.TOPLEFT.column, "1,1")
    eq(view.zones.RIGHT.row .. "," .. view.zones.RIGHT.column, "2,3")
    eq(view.zones.BOTTOM.row .. "," .. view.zones.BOTTOM.column, "3,2")

    w:slash("corner left")
    eq(view.zones.LEFT.picked, true, "/se corner moves the mark too")
    eq(view.where:GetText(), "Left")
    Clean(w)
end)

panel("the size slider runs from 8 to 48, with a tick box to follow the button", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    local overlay = w:overlay("ActionButton1")
    local slider = view.size.slider
    eq(view.size.auto.ticked, true, "starts out following the button")
    eq(view.size.readout:GetText(), "16")
    eq(slider.widget:GetValue(), 16, "the slider sits at the size in use")
    local low, high = slider.widget:GetMinMaxValues()
    eq(low, 8)
    eq(high, 48)

    w:slide(slider.widget, 30)
    eq(ns.db.size, 30)
    eq(overlay.width, 30, "the real icon follows straight away")
    eq(view.size.readout:GetText(), "30")
    eq(view.size.auto.ticked, false)

    Step(w, view, -1)
    eq(ns.db.size, 29, "the buttons at the ends go one at a time")
    Step(w, view, 1)
    Step(w, view, 1)
    eq(ns.db.size, 31)
    eq(slider.widget:GetValue(), 31)

    w:slide(slider.widget, 500)
    eq(ns.db.size, 48, "it stops at the largest size")
    Step(w, view, 1)
    eq(ns.db.size, 48)
    w:slide(slider.widget, 2)
    eq(ns.db.size, 8, "and at the smallest")
    Step(w, view, -1)
    eq(ns.db.size, 8)

    w:click(view.size.auto.frame)
    eq(ns.db.size, 0, "ticking Auto follows the button again")
    eq(overlay.width, 16)
    eq(slider.widget:GetValue(), 16)
    eq(view.size.readout:GetText(), "16")

    w:click(view.size.auto.frame)
    eq(ns.db.size, 16, "unticking keeps the icon the size it was, as a size of its own")
    eq(view.size.auto.ticked, false)
    eq(w:hover(view.size.auto.frame), "Auto")
    Clean(w)
end)

test("settings: both copies of the panel stay in step", function()
    local w, ns = Simple()
    w:slash("options")
    local window = w.env.StatusEfficiencyOptions.view
    local inOptions = w:openSettings().view
    w:slash("size 24")
    eq(window.size.readout:GetText(), "24")
    eq(inOptions.size.readout:GetText(), "24")
    Step(w, window, -1)
    eq(inOptions.size.readout:GetText(), "23", "a click in one copy shows in the other")
    eq(inOptions.size.slider.widget:GetValue(), 23)

    w:click(inOptions.zones.LEFT)
    eq(window.previews.all.icon.point[1], "LEFT", "and the other way round")
    eq(window.zones.LEFT.picked, true)
    w:click(inOptions.appear.buttons.combat)
    eq(window.appear.picked, "combat")

    -- Each copy has its own tab open and its own result picked, and shows the
    -- same settings on whatever that is.
    w:click(Swatch(w, window, "some", "exclaim"))
    w:click(inOptions.tabs.icons)
    eq(inOptions.picked, "none", "the other copy has another result picked")
    eq(inOptions.tiles.exclaim.ring.shown, false)
    w:click(inOptions.results.some)
    eq(inOptions.tiles.exclaim.ring.shown, true, "and shows the same icon in use for this one")
    w:click(inOptions.tiles.star)
    eq(window.tiles.star.ring.shown, true, "a click there shows here at once")
    check(tostring(window.current.some.path):find("RaidTargetingIcon_1", 1, true), "in the result's own line too")

    w:slash("size auto")
    w:click(window.tabs.display)
    eq(window.size.auto.ticked, true)
    eq(ns.db.size, 0)
    Clean(w)
end)

panel("picking an icon changes what the buttons show", function(options)
    options.combatAuras = "none"
    local w, ns = Simple(options)
    local view = w:openSettings().view
    w:advance(0.2)
    eq(w:icon("ActionButton1"), "check")
    w:click(view.tabs.icons)
    eq(view.picked, "none", "the first result is the one picked to begin with")
    eq(view.results.none.picked, true)
    eq(view.results.none.chosen:IsShown(), true, "its line is marked")
    eq(view.results.all.chosen:IsShown(), false)
    eq(view.offer:GetText(), "Icon for \"Worth casting\"", "and the icons under the three are for it")
    eq(view.tiles.check.ring.shown, true, "the icon in use is framed")

    w:click(view.tiles.greendot)
    eq(ns.db.icons.none, "greendot")
    check(Art(w, "ActionButton1"):find("DotGreen.tga", 1, true), "the button shows the green dot straight away")
    eq(view.tiles.greendot.ring.shown, true)
    eq(view.tiles.check.ring.shown, false)
    check(view.current.none.path:find("DotGreen.tga", 1, true), "the result's line shows the icon in use")

    w:click(view.results.all)
    eq(view.picked, "all")
    eq(view.offer:GetText(), "Icon for \"No need to cast\"")
    eq(view.results.all.picked, true)
    eq(view.results.none.picked, false, "one result at a time")
    eq(view.tiles.cross.ring.shown, true, "the other results are untouched")
    eq(view.tiles.greendot.ring.shown, false, "the frame is on the icon of the result that is picked")
    eq(w:hover(view.results.some), "Partly worth casting", "a result says what it is")
    w:unhover(view.results.some)

    w:click(view.tiles.skull)
    eq(ns.db.icons.all, "skull")
    w:click(view.tabs.display)
    check(view.previews.none.icon.path:find("DotGreen.tga", 1, true), "the preview on the Display tab shows them too")
    eq(view.previews.all.icon.path, SKULL)
    w:closeSettings()
    w:cast(REND)
    w:advance(0.5)
    eq(Art(w, "ActionButton1"), SKULL, "the skull now means there is no need to cast")
    Clean(w)
end)

test("settings: the addon's ten icons are on one line and the game's eleven on the next", function()
    local w, ns = Simple()
    local view = w:openSettings().view
    w:click(view.tabs.icons)
    local own, game = 0, 0
    local lineOne, lineTwo
    for _, choice in ipairs(ns.Icons.CHOICES) do
        local tile = view.tiles[choice.key]
        check(tile, "missing tile " .. choice.key)
        eq(tile.art.path, choice.texture)
        local _, _, _, _, y = tile:GetPoint(1)
        if choice.own then
            own = own + 1
            lineOne = lineOne or y
            eq(y, lineOne, choice.key .. " is on the first line")
        else
            game = game + 1
            lineTwo = lineTwo or y
            eq(y, lineTwo, choice.key .. " is on the second line")
        end
    end
    check(lineTwo < lineOne, "the game's icons sit under the addon's")
    eq(own, 10, "the addon's own icons")
    eq(game, 11, "the game's icons")
    for _, state in ipairs(ns.Icons.STATES) do
        check(ns.Icons.Choice(state.default), "default for " .. state.key .. " exists")
    end
    eq(w:hover(view.tiles.reddot), "Red dot", "each one says what it is")
    w:unhover(view.tiles.reddot)

    -- One grid serves all three results: a click gives the icon to whichever is picked.
    w:click(view.results.some)
    w:click(view.tiles.reddot)
    eq(ns.db.icons.some, "reddot")
    eq(ns.db.icons.none, nil)
    eq(ns.db.icons.all, nil)
    Clean(w)
end)

test("the three results are named for what they tell you to do", function()
    local w, ns = Simple()
    local view = w:openSettings().view
    eq(ns.Icons.State("none").title, "Worth casting")
    eq(ns.Icons.State("some").title, "Partly worth casting")
    eq(ns.Icons.State("all").title, "No need to cast")
    eq(view.previews.all.caption:GetText(), "No need to cast")
    w:drain()
    w:slash("icons")
    local listing = w:drain()
    check(listing:find("Worth casting: check", 1, true), "/se icons uses the same names: " .. listing)
    check(listing:find("No need to cast: cross", 1, true), listing)
    w:slash("icon worth plus")
    eq(ns.db.icons.none, "plus", "and /se icon takes them, as well as the colours")
    w:slash("icon noneed stop")
    eq(ns.db.icons.all, "stop")
    Clean(w)
end)

panel("an icon set changes all three icons, and the set in use is marked", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    w:click(view.tabs.icons)
    eq(view.sets.marks.picked, true, "starts on the check, half circle and X")
    eq(view.sets.dots.picked, false)
    eq(view.setName:GetText(), "Check, half circle and X", "the set in use is named beside the four")

    w:click(view.sets.dots)
    eq(ns.db.icons.none, "greendot")
    eq(ns.db.icons.some, "yellowdot")
    eq(ns.db.icons.all, "reddot")
    eq(view.sets.dots.picked, true)
    eq(view.sets.marks.picked, false)
    eq(view.setName:GetText(), "Green, yellow and red dots")
    w:advance(0.2)
    check(Art(w, "ActionButton3"):find("DotRed.tga", 1, true), "the sample on the third button is the red dot")

    w:click(Swatch(w, view, "some", "star"))
    eq(view.sets.dots.picked, false, "a mix is no set")
    eq(view.setName:GetText(), "Your own mix of icons")
    w:click(view.sets.ready)
    eq(ns.db.icons.some, "waiting")
    eq(w:hover(view.sets.symbols), "Plus, exclamation mark and stop sign", "each set says what is in it")
    w:unhover(view.sets.symbols)
    Clean(w)
end)

panel("two results that share an icon are pointed out", function(options)
    local w = Simple(options)
    local view = w:openSettings().view
    w:click(view.tabs.icons)
    eq(view.clashes.some:IsShown(), false, "nothing to say to begin with")

    w:click(Swatch(w, view, "some", "check"))
    eq(view.clashes.some:IsShown(), true)
    eq(view.clashes.some:GetText(), "Same icon as \"Worth casting\"")
    eq(view.clashes.none:IsShown(), false, "only the later of the two says so")
    w:click(Swatch(w, view, "all", "check"))
    eq(view.clashes.all:GetText(), "Same icon as \"Worth casting\"")

    w:click(Swatch(w, view, "some", "hidden"))
    eq(view.clashes.some:IsShown(), false, "no icon clashes with nothing")
    w:click(Swatch(w, view, "none", "hidden"))
    eq(view.clashes.all:IsShown(), false)
    Clean(w)
end)

panel("a result can be given no icon at all", function(options)
    options.combatAuras = "none"
    local w, ns = Simple(options)
    local view = w:openSettings().view
    local hidden = Swatch(w, view, "all", "hidden")
    local title, lines = w:hover(hidden)
    eq(title, "No icon")
    eq(lines[1], "Nothing is drawn on the action button for this result.")
    w:unhover(hidden)

    w:click(hidden)
    eq(ns.db.icons.all, "hidden")
    eq(hidden.ring.shown, true, "the bare tile is framed")
    eq(view.tiles.cross.ring.shown, false)
    eq(view.current.all:IsShown(), false, "the result's line shows no icon")
    eq(view.results.all.none:IsShown(), true, "but the mark that stands for none")
    eq(view.results.none.none:IsShown(), false)
    w:advance(0.2)
    eq(w:icon("ActionButton3"), nil, "the sample for that result is bare too")
    eq(w:icon("ActionButton1"), "check", "the other results keep their icons")
    w:click(view.tabs.display)
    eq(view.previews.all.icon:IsShown(), false, "and so is the pretend button")
    eq(view.previews.none.icon:IsShown(), true)

    w:closeSettings()
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "Rend is on the boar, and that result shows nothing")
    w:slash("icon red default")
    w:advance(0.2)
    eq(w:icon("ActionButton1"), "cross")

    w:drain()
    w:slash("icon red none")
    check(w:drain():find("now shows no icon", 1, true), "/se icon ... none does the same")
    eq(ns.db.icons.all, "hidden")
    w:advance(0.2)
    eq(w:icon("ActionButton1"), nil)
    eq(ns.Icons.CurrentName("all"), "No icon")
    w:slash("icons")
    check(w:drain():find("No need to cast: none", 1, true), "and /se icons lists it")
    Clean(w)
end)

panel("the icons to pick from line up in one grid, under the three results", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    w:click(view.tabs.icons)
    local tiles = view.tiles
    local first, last = tiles.check.point, tiles.skull.point
    local hidden, custom = tiles[ns.Icons.HIDDEN].point, tiles.custom.point
    eq(hidden[5], first[5], "\"no icon\" sits on the first line, with the addon's own icons")
    eq(hidden[4], last[4], "in the column the second line ends in")
    eq(custom[5], first[5], "your own texture comes after it")
    eq(custom[4] - hidden[4], tiles.ring.point[4] - tiles.stop.point[4], "one step along")
    check(custom[4] + tiles.custom.width <= 624, "and the line ends inside the page")

    local lowest = view.results.all
    check(view.offer.point[5] < lowest.point[5] - lowest.height, "what the grid is for is said under the last result")
    check(first[5] <= view.offer.point[5] - 16, "and the grid starts under that")

    -- The box for a texture of your own opens under the grid, clear of it.
    local editor = view.editor
    check(editor.point[5] <= last[5] - tiles.skull.height, "under the second line")
    eq(editor.point[4], first[4], "starting where the grid does")
    check(editor.point[4] + editor.width <= 624, "and inside the page")
    check(editor.point[5] - editor.height >= -(514 - 34), "above the strip at the bottom")
    Clean(w)
end)

panel("your own texture: the tile opens a box that explains itself", function(options)
    options.missingTextures = { [424242] = true }
    local w, ns = Simple(options)
    local view = w:openSettings().view
    w:click(view.tabs.icons)
    local editor, box = view.editor, view.input
    eq(editor:IsShown(), false, "the box stays out of the way until it is asked for")

    eq(view.tiles.custom.art:IsShown(), false, "its tile shows three dots until there is a texture")
    eq(view.tiles.custom.dots:IsShown(), true)

    w:click(view.tiles.custom)
    eq(editor:IsShown(), true)
    eq(box:HasFocus(), true, "ready to type into")
    eq(editor.note:GetText(), "Type a file ID or a path, then press Enter.")
    check(box.point[4] + box:GetWidth() + 8 <= editor.note.point[4], "the sentence stands beside the box, clear of it")
    check(editor.note.point[4] + editor.note.fitRoom <= editor.width + 0.01, "and ends where the row of icons does")

    w:drain()
    w:type(box, "nonsense")
    check(editor.note:GetText():find("That is not a picture the game knows.", 1, true),
        "a bad entry is explained next to the box")
    eq(w:drain(), "", "and not in the chat window")
    eq(ns.db.icons.none, nil, "it changes nothing")
    eq(box:HasFocus(), true, "and the box stays ready for another go")

    w:type(box, "136243")
    eq(ns.db.icons.none, "custom")
    eq(ns.db.custom.none, 136243)
    w:advance(0.2)
    eq(Art(w, "ActionButton1"), 136243, "the button shows the file ID")
    eq(view.tiles.check.ring.shown, false, "no stock icon is framed")
    eq(view.tiles.custom.ring.shown, true, "the tile for your own is")
    eq(view.tiles.custom.art.path, 136243, "and shows the texture")
    eq(view.tiles.custom.art:IsShown(), true)
    eq(view.tiles.custom.dots:IsShown(), false, "in place of the three dots")
    eq(view.current.none.path, 136243, "and so does the result's line")
    eq(box:GetText(), "136243")
    eq(editor.note:GetText(), "This picture is in use. To go back to the usual icon, empty the box and press Enter.",
        "the box says how to undo it")

    w:type(box, " Interface/Icons/Spell_Nature_Slow ")
    eq(Art(w, "ActionButton1"), "Interface\\Icons\\Spell_Nature_Slow", "a path with either kind of slash")

    w:type(box, "424242")
    eq(editor.note:GetText(), "The game has no picture with that ID or path, so no icon is shown.",
        "a texture that does not exist is pointed out")
    w:closeSettings()
    w:openSettings()
    eq(editor:IsShown(), true, "the box stays open while the result uses it")

    -- The box belongs to the result that is picked.
    w:click(view.results.some)
    eq(editor:IsShown(), false, "another result has no texture of its own")
    eq(view.tiles.custom.art:IsShown(), false, "and the tile is back to its dots for it")
    eq(view.tiles.custom.dots:IsShown(), true)
    w:click(view.results.none)
    eq(editor:IsShown(), true)
    eq(box:GetText(), "424242")

    w:type(box, "")
    eq(ns.db.icons.none, nil, "emptying the box goes back to the usual icon")
    eq(editor:IsShown(), false)
    eq(view.tiles.check.ring.shown, true)
    w:advance(0.2)
    eq(w:icon("ActionButton1"), "check")

    w:click(view.results.some)
    w:click(view.tiles.custom)
    eq(editor:IsShown(), true)
    w:escape(box)
    eq(editor:IsShown(), false, "Escape puts away a box that is not in use")
    w:click(view.tiles.custom)
    w:click(view.tiles.ring)
    eq(editor:IsShown(), false, "and so does picking another icon")
    w:click(view.tiles.custom)
    w:type(box, "nonsense")
    w:click(view.results.all)
    eq(editor:IsShown(), false, "or another result")
    eq(box:HasFocus(), false)
    w:click(view.results.some)
    eq(editor:IsShown(), false, "and coming back to the first one does not bring the box back")
    w:click(view.results.all)
    w:click(view.tiles.custom)
    eq(editor.note:GetText(), "Type a file ID or a path, then press Enter.",
        "which starts with a clean box, not the last one's complaint")

    -- Picking a result that has a texture of its own ends the typing for another.
    w:type(box, "136243")
    eq(ns.db.custom.all, 136243)
    w:click(view.results.some)
    w:click(view.tiles.custom)
    box:SetText("half typed")
    eq(box:HasFocus(), true)
    w:click(view.results.all)
    eq(editor:IsShown(), true, "its own box shows")
    eq(box:HasFocus(), false, "what was being typed for the other result is put away")
    eq(box:GetText(), "136243", "and the box holds this result's texture")
    check(editor.note:GetText():find("This picture is in use.", 1, true))
    eq(ns.db.icons.some, "ring", "the other one keeps the icon it had")
    w:click(view.results.some)
    w:click(view.tiles.custom)
    w:type(box, "nonsense")
    check(editor.note:GetText():find("That is not a picture the game knows.", 1, true))
    w:click(view.results.all)
    check(editor.note:GetText():find("This picture is in use.", 1, true),
        "and neither does a complaint about the other one stay up")
    Clean(w)
end)

test("settings: a client that does not say whether a texture exists is asked another way", function()
    local w = Simple({ quietTextures = true, missingTextures = { [424242] = true } })
    local view = w:openSettings().view
    w:click(Swatch(w, view, "none", "custom"))
    w:type(view.input, "136243")
    check(view.editor.note:GetText():find("This picture is in use.", 1, true), "one that exists")
    w:type(view.input, "424242")
    check(view.editor.note:GetText():find("The game has no picture with that ID or path", 1, true), "one that does not")
    Clean(w)
end)

panel("Defaults asks first, and puts back the tab that is open and nothing else", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    w:slash("track heroic strike")
    w:slash("when combat")
    w:slash("usable off")
    w:click(view.zones.CENTER)
    w:slide(view.size.slider.widget, 20)
    w:click(Swatch(w, view, "some", "ring"))
    w:click(Swatch(w, view, "all", "custom"))
    w:type(view.input, "136243")
    local title, lines = w:hover(view.defaults)
    eq(title, "Defaults")
    check(lines[1]:find("every setting on the open tab", 1, true), "the button says how far it goes: " .. tostring(lines[1]))
    w:unhover(view.defaults)

    -- On the Icons tab it is about the three icons.
    w:click(view.defaults)
    eq(view.confirm.frame:IsShown(), true, "it asks first")
    eq(view.question:GetText(), "Put the three icons back to how they started?")
    eq(view.footer:IsShown(), false, "in place of the line at the bottom")
    eq(ns.db.icons.some, "ring", "and has changed nothing yet")
    w:click(view.confirm.no)
    eq(view.confirm.frame:IsShown(), false)
    eq(view.footer:IsShown(), true)
    eq(ns.db.custom.all, 136243, "Cancel leaves everything alone")

    w:click(view.defaults)
    w:click(view.confirm.yes)
    eq(next(ns.db.icons), nil)
    eq(next(ns.db.custom), nil)
    eq(view.editor:IsShown(), false)
    eq(view.confirm.frame:IsShown(), false)
    eq(view.sets.marks.picked, true)
    eq(ns.db.corner, "CENTER", "the Display tab is left alone")
    eq(ns.db.size, 20)
    eq(ns.db.appear, "combat")
    eq(ns.db.usableOnly, false)
    check(ns.db.spells["Heroic Strike"] ~= nil, "and so are the spells")

    -- On the Display tab it is about everything on that tab.
    w:click(view.tabs.advanced)
    w:click(view.plates.buttons.off)
    eq(ns.db.nameplates, "off")
    w:setPlates(false)
    w:click(view.log.frame)
    eq(ns.db.log, true)
    w:click(view.tabs.display)
    w:click(view.early.buttons[2])
    eq(ns.db.early, 2)
    w:click(view.enable.frame)
    eq(ns.db.enabled, false)
    w:click(view.defaults)
    eq(view.question:GetText(), "Put the Display tab back to how it started?")
    w:click(view.confirm.yes)
    eq(ns.db.early, 0, "an effect counts until it has run out again")
    eq(view.early.picked, 0)
    eq(ns.db.nameplates, "off", "the Advanced tab is left alone")
    eq(ns.db.log, true)
    eq(w:platesShown(), false)
    eq(ns.db.corner, "TOPLEFT")
    eq(ns.db.size, 0)
    eq(ns.db.appear, "group")
    eq(ns.db.usableOnly, true)
    eq(ns.db.enabled, true)
    eq(view.size.auto.ticked, true)
    eq(view.enable.ticked, true)
    eq(view.appear.picked, "group")
    eq(view.usable.picked, "usable")
    eq(view.zones.TOPLEFT.picked, true)
    check(ns.db.spells["Heroic Strike"] ~= nil, "spell choices are still left alone")

    -- And on the Advanced tab about that one: its settings, not what the addon has learned.
    w:click(view.zones.CENTER)
    w:click(view.tabs.advanced)
    w:click(view.defaults)
    eq(view.question:GetText(), "Put the Advanced tab back to how it started?")
    eq(ns.db.nameplates, "off", "it has changed nothing yet")
    w:click(view.confirm.yes)
    eq(ns.db.nameplates, "on", "the addon turns the nameplates on again")
    eq(view.plates.picked, "on")
    eq(w:platesShown(), true, "and they are back at once")
    eq(ns.db.log, false, "the log is off again")
    eq(view.log.ticked, false)
    eq(ns.db.plain, false)
    eq(ns.db.corner, "CENTER", "the Display tab is left alone this time")
    check(ns.db.spells["Heroic Strike"] ~= nil, "and so are the skills")
    w:click(view.tabs.display)

    -- A question that is left unanswered goes away.
    w:click(view.zones.RIGHT)
    w:click(view.defaults)
    w:closeSettings()
    w:openSettings()
    eq(view.confirm.frame:IsShown(), false, "closing the panel puts the question away")
    w:click(view.defaults)
    w:click(view.tabs.spells)
    eq(view.confirm.frame:IsShown(), false, "and so does leaving the tab")
    eq(view.footer:IsShown(), true)
    w:click(view.tabs.display)
    eq(view.confirm.frame:IsShown(), false)
    eq(ns.db.corner, "RIGHT", "neither is taken for a yes")
    Clean(w)
end)

test("settings: what Defaults puts back on the Display and Advanced tabs is what a new install starts with", function()
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    local ns = w:install()
    local count = 0
    for key, value in pairs(ns.Options.DEFAULTS) do
        count = count + 1
        eq(ns.db[key], value, "a new install's " .. key)
    end
    eq(count, 9, "whether, when, on which skills, how early, where and how large, and on the Advanced tab the "
        .. "nameplates, the log and the plain controls")
    Clean(w)
end)

panel("Defaults on the Skills tab forgets your own choices for every skill, and nothing the addon learned", function(options)
    local function Copy(value)
        if type(value) ~= "table" then
            return value
        end
        local copy = {}
        for key, inner in pairs(value) do
            copy[key] = Copy(inner)
        end
        return copy
    end
    local function Same(a, b)
        if type(a) ~= "table" or type(b) ~= "table" then
            return a == b
        end
        for key, value in pairs(a) do
            if not Same(value, b[key]) then
                return false
            end
        end
        for key in pairs(b) do
            if a[key] == nil then
                return false
            end
        end
        return true
    end

    local w, ns = Simple(options)
    w:cast(REND)
    w:advance(2)
    check(next(ns.db.learned) ~= nil, "the addon has learned something in play")
    w:slash("track heroic strike")
    w:slash("duration rend 30")
    w:slash("ignore battle shout")
    ns.db.spells["Mortal Strike"] = { track = true } -- a choice kept from when it was on the bars
    w:click(Swatch(w, w:openSettings().view, "all", "skull"))
    local view = w:openSettings().view
    w:click(view.tabs.spells)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "check", "Heroic Strike has an icon because you said so")
    eq(w:icon("ActionButton3"), nil, "and Battle Shout has none")
    local learned = Copy(ns.db.learned)

    w:click(view.defaults)
    eq(view.question:GetText(), "Undo every change you made to your skills?")
    check(ns.db.spells.Rend ~= nil, "it asks first")
    w:click(view.confirm.yes)
    eq(next(ns.db.spells), nil, "every choice of yours is gone, also for a skill no longer on the bars")
    check(Same(ns.db.learned, learned), "what the addon learned in play is kept")
    eq(ns.db.icons.all, "skull", "and the other tabs are left alone")
    eq(view.pane.show.picked, "auto")
    eq(view.pane.resetNote:GetText(), "You have not changed this skill.")
    w:advance(0.5)
    eq(w:icon("ActionButton2"), nil, "Heroic Strike is back to having no icon")
    eq(w:icon("ActionButton3"), "check", "and Battle Shout to having one")
    check(w:icon("ActionButton1") ~= nil, "Rend, which the addon was following, is still followed")
    eq(view.footer:GetText(), "3 skills are on your bars. 2 have an icon.")
    Clean(w)
end)

test("/se options opens a window of its own, on a tab if one is named", function()
    local w = Simple()
    w:slash("options")
    local window = w.env.StatusEfficiencyOptions
    check(window and window:IsShown(), "the window is showing")
    eq(w.env.UISpecialFrames[1], "StatusEfficiencyOptions", "Escape closes it")
    eq(window.view.tab, "display")

    w:slash("options")
    eq(window:IsShown(), false, "the command closes it again")
    w:slash("config")
    eq(window:IsShown(), true, "/se config is the same command")
    w:slash("options spells")
    eq(window:IsShown(), true, "naming a tab never closes it")
    eq(window.view.tab, "spells")
    eq(window.view.pages.spells:IsVisible(), true)
    eq(window.view.pages.display:IsVisible(), false)
    eq(window.view.spells.rows[1].name:GetText(), "Battle Shout", "and the tab is filled in")
    eq(window.view.pane.name:GetText(), "Battle Shout")

    w:click(window.close)
    eq(window:IsShown(), false, "the X closes it")
    w:slash("options icons")
    eq(window:IsShown(), true)
    eq(window.view.tab, "icons")
    eq(window.view.pages.icons:IsVisible(), true)
    eq(window.view.offer:GetText(), "Icon for \"Worth casting\"")
    w:slash("options display")
    eq(window.view.tab, "display")
    w:slash("options skills")
    eq(window.view.tab, "spells", "the third tab by the name on it")
    w:slash("options display")
    w:slash("options spells")
    eq(window.view.tab, "spells", "and by the name it had before")
    w:slash("options icon")
    eq(window.view.tab, "icons", "near enough is good enough")
    w:slash("options appearance")
    eq(window:IsShown(), true)
    eq(window.view.tab, "display", "the name the first tab had before there were three still opens it")
    w:slash("options advanced")
    eq(window.view.tab, "advanced", "the fourth tab by the name on it")
    eq(window.view.pages.advanced:IsVisible(), true)
    eq(window.view.pages.display:IsVisible(), false)
    eq(window.view.platesNote:GetText(), "The addon reads the enemies near you from their nameplates.",
        "and the tab is filled in")
    w:click(window.view.tabs.spells)
    eq(window.view.tabs.spells.picked, true)
    eq(window.view.tabs.display.picked, false)
    eq(window.view.tabs.icons.picked, false)
    Clean(w)
end)

test("the settings window opens where it was last dragged to", function()
    local w, ns = Simple()
    w:slash("options")
    local window = w.env.StatusEfficiencyOptions
    eq(window.point[1], "CENTER", "in the middle to begin with")
    w:drag(window, "TOPLEFT", "TOPLEFT", 120, -80)
    eq(ns.db.window.point, "TOPLEFT")
    eq(ns.db.window.relative, "TOPLEFT")
    eq(ns.db.window.x, 120)
    eq(ns.db.window.y, -80)
    Clean(w)

    -- The next time the game is started.
    local saved = ns.db
    w = World()
    w:addButton("ActionButton1", 1, REND)
    w:load(saved)
    w:slash("options")
    window = w.env.StatusEfficiencyOptions
    local point, relativeTo, relative, x, y = window:GetPoint(1)
    eq(point, "TOPLEFT", "where it was left")
    eq(relativeTo, w.env.UIParent)
    eq(relative, "TOPLEFT")
    eq(x, 120)
    eq(y, -80)

    w:slash("reset")
    eq(window.point[1], "CENTER", "/se reset puts it back in the middle")
    eq(next(w.ns.db.window), nil)
    Clean(w)

    w = World()
    w:load({ window = { point = "SIDEWAYS", relative = "TOP", x = "far", y = 0 } })
    w:slash("options")
    eq(w.env.StatusEfficiencyOptions.point[1], "CENTER", "a saved place that makes no sense is ignored")
    Clean(w)
end)

test("settings: each of the three results says what it means, for an effect that stacks too", function()
    local w = Simple()
    local view = w:openSettings().view
    w:click(view.tabs.icons)
    eq(view.names.none:GetText(), "Worth casting")
    eq(view.details.none:GetText(), "Its effect is missing, or not at full stacks, so the skill is worth using.")
    eq(view.names.some:GetText(), "Partly worth casting")
    eq(view.details.some:GetText(), "Some enemies already have its effect in full and others do not.")
    eq(view.names.all:GetText(), "No need to cast")
    eq(view.details.all:GetText(), "Its effect is already there in full, or the enemy is immune to it.")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- The settings panel: the Skills tab
--------------------------------------------------------------------------------

--- Picks a spell in the list of the Skills tab with a click on its line, and
--- returns the pane beside the list, which then shows it, and the line.
local function Pane(w, view, name)
    if view.tab ~= "spells" then
        w:click(view.tabs.spells)
    end
    for _, row in ipairs(view.spells.rows) do
        if row:IsShown() and row.name:GetText() == name then
            w:click(row)
            eq(view.pane.name:GetText(), name, "the pane shows the spell that was clicked")
            eq(row.selected, true, "and its line is marked")
            return view.pane, row
        end
    end
    error("the Skills tab has no line for " .. name, 2)
end

--- What a control says when the mouse is on it: its title and its sentence.
local function Says(w, widget)
    local title, lines = w:hover(widget)
    w:unhover(widget)
    return title, lines and lines[1] or ""
end

test("/se list gives the same reason for a skill's icon as the Skills tab, in the same words", function()
    local w = World()
    w:addSpell(902, {
        -- Castable on enemies, but its tooltip mentions no duration.
        name = "Gouge Armor", harmful = true,
        description = "Tears at the target's armor until it gives way.",
        effect = { duration = 12 },
    })
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, HEROIC)
    w:addButton("ActionButton3", 3, SHOUT)
    w:addButton("ActionButton4", 4, CLAP)
    w:addButton("ActionButton5", 5, 902)
    w:addButton("ActionButton6", 6, COMMAND)
    w:addButton("ActionButton7", 7, BLOODTHIRST)
    local ns = w:load()
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    -- Two skills earn their icon by what is seen of them out of a fight, and one is given it.
    w:cast(902, { quiet = true })
    w:advance(0.5)
    w:cast(COMMAND)
    w:advance(0.5)
    w:slash("track heroic")
    w:drain()

    w:slash("list")
    local list = w:drain()
    local view = w:openSettings().view
    local reasons = {
        ["Rend"] = "It has an icon because its tooltip describes a debuff that lasts for a while.",
        ["Battle Shout"] = "It has an icon because its tooltip describes a buff that lasts for a while.",
        ["Thunder Clap"] = "It has an icon because it is a well-known debuff that hits every enemy around you.",
        ["Gouge Armor"] = "It has an icon because the addon has seen its debuff on an enemy.",
        ["Commanding Shout"] = "It has an icon because the addon has seen its buff on you.",
        ["Heroic Strike"] = "You chose Always, so it has an icon.",
    }
    for name, reason in pairs(reasons) do
        eq(Pane(w, view, name).why:GetText(), reason, name .. " on the Skills tab")
        local line = list:match("\n  |cff40d040" .. name .. "|r ([^\n]*)")
        check(line and line:find(reason, 1, true), name .. " in /se list gives the reason the Skills tab gives, \""
            .. reason .. "\": " .. tostring(line))
    end
    w:closeSettings()
    Clean(w)
end)

-- Skills whose effect is over at once: a stun of one second and a knockdown
-- of two. A stun of three seconds is long enough for an icon.
local STUN, KNOCK, INTERCEPT = 951, 952, 953
local BRIEF_WHY = " has no icon because its effect only lasts %s, too short for an icon to help."

--- A world with those three and Rend on the first buttons, and a boar targeted.
local function Brief(options)
    local w = World(options)
    w:addSpell(STUN, {
        name = "Charge", harmful = true,
        description = "Charge an enemy, generate 12 rage, and stun it for 1 sec.",
        effect = { duration = 1 },
    })
    w:addSpell(KNOCK, {
        name = "Knockdown", harmful = true,
        description = "Knocks the target down for 2 sec.",
        effect = { duration = 2 },
    })
    w:addSpell(INTERCEPT, {
        name = "Intercept", harmful = true,
        description = "Charge an enemy, causing 65 damage and stunning it for 3 sec.",
        effect = { duration = 3 },
    })
    w:addButton("ActionButton1", 1, STUN)
    w:addButton("ActionButton2", 2, KNOCK)
    w:addButton("ActionButton3", 3, INTERCEPT)
    w:addButton("ActionButton4", 4, REND)
    local ns = w:load(options and options.saved or Proven())
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:drain()
    return w, ns, boar
end

test("brief: a skill whose effect is over at once has no icon", function()
    local w, ns = Brief()
    eq(w:icon("ActionButton1"), nil, "a stun of one second is over before its icon could tell you anything")
    eq(w:icon("ActionButton2"), nil, "two seconds is the most that counts as over at once")
    eq(w:icon("ActionButton3"), "check", "three seconds is long enough for an icon")
    eq(w:icon("ActionButton4"), "check", "and a debuff that lasts has its icon as ever")
    local info = ns.Spells:Get(STUN, ns.Now())
    local tracked, area, duration, source, kind = ns.Spells:Tracking(info)
    eq(tracked, false)
    eq(source, "brief", "the reason is its own, not that the skill leaves nothing behind")
    eq(duration, 1)
    eq(kind, "debuff")
    eq(area, false)

    -- Out of a fight its effect is read off the enemy, and is as short as the tooltip said.
    w:cast(STUN, { quiet = true })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "also while its effect is on the enemy")
    eq(ns.db.learned.Charge.exact, true, "the effect was read off the enemy")
    eq(ns.db.learned.Charge.duration, 1)
    eq(select(4, ns.Spells:Tracking(info)), "brief", "and seeing it there makes it no longer")

    -- In a fight its casts are listened to like those of any skill without an icon, and nothing is said of it.
    w:advance(2)
    w:cast(STUN)
    w:advance(2)
    w:cast(STUN)
    w:advance(2)
    eq(w:icon("ActionButton1"), nil)
    eq(w:drain(), "", "nothing is said in chat: it had no icon to lose")
    eq(ns.db.report.spells.Charge.why, "brief", "the saved report says why it has none")
    Clean(w)
end)

test("brief: Always gives such a skill its icon, and so does a length of your own", function()
    local w, ns = Brief()
    w:slash("track charge")
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "check", "Always is your word for an icon")
    w:cast(STUN)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "and it is followed like any other")
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check")
    w:slash("auto charge")
    w:advance(0.1)
    eq(w:icon("ActionButton1"), nil, "on Auto the addon decides again")

    -- A length you gave the effect is yours: the icon is not taken away over it.
    w:slash("duration knockdown 2")
    w:advance(0.1)
    eq(w:icon("ActionButton2"), "check", "even one as short as the tooltip's")
    eq(select(4, ns.Spells:Tracking(ns.Spells:Get(KNOCK, ns.Now()))), "tooltip")
    w:slash("duration knockdown auto")
    w:advance(0.1)
    eq(w:icon("ActionButton2"), nil, "without it, the addon goes by its own figure again")

    -- Nor does a short length of your own take an icon away.
    w:slash("duration rend 2")
    w:advance(0.1)
    eq(w:icon("ActionButton4"), "check")
    w:drain()
    Clean(w)
end)

test("brief: an effect seen to last longer than its tooltip says has its icon", function()
    local w, ns = Brief()
    w.spells[STUN].effect.duration = 4 -- a talent made it longer than the tooltip says
    eq(w:icon("ActionButton1"), nil, "by its tooltip it is over at once")
    w:cast(STUN, { quiet = true })
    w:advance(0.5)
    eq(ns.db.learned.Charge.duration, 4, "what was read off the enemy counts for more than the tooltip")
    eq(w:icon("ActionButton1"), "cross", "so it has an icon, which shows the effect that is there")
    eq(select(4, ns.Spells:Tracking(ns.Spells:Get(STUN, ns.Now()))), "seen")
    w:advance(4)
    eq(w:icon("ActionButton1"), "check")
    w:drain()
    Clean(w)
end)

test("brief: the effect is kept in the books all the same, so its ending is not taken for another cast landing", function()
    local w, ns = Brief()
    w:cast(STUN) -- the fight starts, and the stun runs out a second from now
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "no icon")
    local booked = Booked(ns, "Charge")
    check(booked ~= nil, "but the stun is on the books")
    w:advance(0.3)
    w:cast(REND, SILENT_MISS) -- still waiting to be judged when the stun runs out
    w:advance(1)
    eq(Booked(ns, "Charge"), nil, "the stun is over")
    eq(w:icon("ActionButton4"), "check", "and the change on the boar was that, not the Rend landing")
    w:advance(3)
    eq(w:icon("ActionButton4"), "check")
    eq(ns.db.learned.Rend.casts, 1)
    eq(ns.db.learned.Rend.hits, 0, "the miss is counted as one")
    eq(ns.db.learned.Charge.casts, 1, "and the stun's own cast was judged like that of any skill with an icon")
    eq(ns.db.learned.Charge.hits, 1)
    Clean(w)
end)

test("brief: such a skill is not said to have lost an icon when its casts leave nothing behind", function()
    local w, ns = Brief()
    w:cast(REND) -- the boar is seen to report what lands on it
    w:advance(1)
    for _ = 1, 4 do
        w:cast(KNOCK, SILENT_MISS)
        w:advance(2.5)
    end
    eq(ns.db.learned.Knockdown.casts, 4)
    eq(ns.db.learned.Knockdown.hits, 0)
    eq(w:drain(), "", "it had no icon to lose, so nothing is said in chat")
    local tracked, _, _, source, _, followed = ns.Spells:Tracking(ns.Spells:Get(KNOCK, ns.Now()))
    eq(tracked, false)
    eq(source, "brief", "the reason it has no icon stays the one it had")
    eq(followed, false, "its casts are no longer entered in the books, as with any skill whose casts leave nothing")
    Clean(w)
end)

test("brief: another player's cast of such a skill is kept in the books as it was", function()
    local w, ns, boar = Brief()
    local warrior = w:addPartyMember("Warrior", { target = boar })
    w:cast(REND)
    w:advance(0.5)
    w:partyCast(warrior, STUN)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "no icon")
    check(Booked(ns, "Charge") ~= nil, "their stun is on the books, as the effect of a skill with an icon would be")
    w:advance(1)
    eq(Booked(ns, "Charge"), nil, "until it is over")
    w:drain()
    Clean(w)
end)

test("brief: /se list and the Skills tab say why such a skill has no icon, in the same words", function()
    local w, ns = Brief()
    w:slash("list")
    local list = w:drain()
    local one, two = BRIEF_WHY:format("1 second"), BRIEF_WHY:format("2 seconds")
    check(list:find("\n  |cff999999Charge|r" .. one, 1, true), "/se list on Charge: " .. list)
    check(list:find("\n  |cff999999Knockdown|r" .. two, 1, true), "/se list on Knockdown: " .. list)
    check(not list:find("does not seem to leave", 1, true),
        "neither is counted among the skills that leave nothing behind: " .. list)
    check(list:find("\n  |cff40d040Intercept|r puts a debuff that lasts 3 seconds on your target.", 1, true),
        "and three seconds is listed like any skill with an icon: " .. list)

    local view = w:openSettings().view
    local pane, row = Pane(w, view, "Charge")
    eq(pane.why:GetText(), "It" .. one, "the Skills tab on Charge")
    eq(row.status:GetText(), "No icon")
    eq(pane.show.picked, "auto")
    eq(pane.resetNote:GetText(), "You have not changed this skill.")
    local title, says = Says(w, pane.whyArea)
    eq(title, "Charge")
    eq(says, "It" .. one .. " Choose Always if you want it to have one anyway.",
        "the mouse on the reason adds what can be done about it")
    eq(Pane(w, view, "Knockdown").why:GetText(), "It" .. two)

    pane = Pane(w, view, "Charge")
    w:click(pane.show.buttons.always)
    eq(pane.why:GetText(), "You chose Always, so it has an icon.")
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "check")
    w:closeSettings()
    w:drain()
    Clean(w)
end)

test("brief: the reason fits its two lines in letters a third wider than the standard font's", function()
    for _, wider in ipairs({ 1.2, 1.35 }) do
        local what = "letters " .. wider .. " times as wide"
        local w = Brief({ fontWidth = wider })
        local view = w:openSettings().view
        -- "2 seconds" is the longest the sentence gets.
        local pane = Pane(w, view, "Knockdown")
        eq(pane.why:GetText(), "It" .. BRIEF_WHY:format("2 seconds"))
        local smaller, which = Fits(w, what)
        eq(smaller, 0, "labels that had to shrink, with " .. what .. ": " .. which)
        w:closeSettings()
        Clean(w)
    end
end)

panel("the Skills tab lists every spell on the bars, and shows the one that is picked beside the list", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    w:click(view.tabs.spells)
    local rows, pane = view.spells.rows, view.pane
    eq(view.tab, "spells")
    eq(view.tabs.spells.picked, true)
    eq(rows[1].name:GetText(), "Battle Shout", "spells with an icon come first")
    eq(rows[2].name:GetText(), "Rend")
    eq(rows[3].name:GetText(), "Heroic Strike", "then the rest")
    eq(rows[4]:IsShown(), false, "and no more lines than spells")
    eq(view.footer:GetText(), "3 skills are on your bars. 2 have an icon.")
    eq(view.spells.bar:IsShown(), false, "nothing to scroll")
    eq(view.spells.intro:GetText(), "Click a skill to see how the addon treats it and to change that. Click a group at "
        .. "the top of the list to change all of its skills at once.", "what the tab is for is said above the list")

    -- Each line: the skill's own picture, its name, and how it is treated in a few words.
    eq(rows[1].icon.path, 130000 + SHOUT, "with the spell's own picture")
    eq(rows[1].status:GetText(), "Buff on you, 2 min")
    eq(rows[2].status:GetText(), "Debuff on your target, 21 s")
    eq(rows[3].status:GetText(), "No icon")
    eq(rows[3].icon.path, 130000 + HEROIC)
    eq(rows[3].icon.desaturated, true, "a spell with no icon is greyed out")
    eq(rows[1].icon.desaturated, false)

    -- The first of the list is picked to begin with, and the pane is about it.
    eq(rows[1].selected, true)
    eq(rows[2].selected, false)
    eq(pane:IsShown(), true)
    eq(pane.name:GetText(), "Battle Shout")
    eq(pane.icon.path, 130000 + SHOUT)
    eq(pane.summary:GetText(), "Defensive: buff on you, 2 min", "which group it falls into, and how it is treated")
    eq(pane.show.picked, "auto")
    eq(pane.why:GetText(), "It has an icon because its tooltip describes a buff that lasts for a while.")
    eq(pane.on.picked, "self", "Battle Shout is judged on you")
    eq(pane.onNote:GetText(), "The icon tells you whether you have the effect, or the friend you have targeted.")
    eq(pane.lasts:GetText(), "2 min")
    eq(pane.lastsNote:GetText(), "The addon read this from the skill's tooltip.")

    w:click(rows[2])
    eq(rows[2].selected, true)
    eq(rows[1].selected, false, "one at a time")
    eq(pane.name:GetText(), "Rend")
    eq(pane.icon.path, 130000 + REND)
    eq(pane.summary:GetText(), "Offensive: debuff on your target, 21 s")
    eq(pane.why:GetText(), "It has an icon because its tooltip describes a debuff that lasts for a while.")
    eq(pane.on.picked, "target", "Rend on your target")
    eq(pane.onNote:GetText(), "The icon tells you whether the enemy you have targeted has the effect.")
    eq(pane.lasts:GetText(), "21 s")

    -- A spell with no icon: the rest of the pane is greyed out, and says why.
    w:click(rows[3])
    eq(pane.name:GetText(), "Heroic Strike")
    eq(pane.summary:GetText(), "Offensive skill with no icon")
    eq(pane.show.picked, "auto")
    eq(pane.why:GetText(), "It has no icon because it does not seem to leave a buff or a debuff behind.")
    eq(pane.on.picked, nil, "a spell with no icon has nobody to be judged on")
    eq(pane.on.enabled, false)
    near(pane.on.frame:GetAlpha(), 0.35, "so the rest is greyed out")
    eq(pane.onNote:GetText(), "This skill has no icon, so the settings below are not used.", "and the pane says why")
    eq(pane.lasts:GetText(), "", "it has no duration")
    eq(pane.lasts:IsEnabled(), false)
    eq(pane.stacks:IsEnabled(), false)
    eq(pane.shared.enabled, false)
    eq(pane.shared.picked, nil)
    near(pane.shared.frame:GetAlpha(), 0.35, "the two buttons for other players are drawn fainter")
    eq(pane.lastsNote:GetText(), "", "and no row has anything to say about a skill with no icon")
    eq(pane.stacksNote:GetText(), "")
    eq(pane.sharedNote:GetText(), "")
    eq(pane.immuneNote:GetText(), "")
    w:click(pane.on.buttons.all)
    w:click(pane.shared.buttons.anyone)
    eq(ns.db.spells["Heroic Strike"], nil, "a click on what is greyed out does nothing")

    local title, says = Says(w, pane.whyArea)
    eq(title, "Heroic Strike")
    eq(says, "It has no icon because it does not seem to leave a buff or a debuff behind. Choose Always if you want "
        .. "it to have one anyway.", "the mouse on the reason adds what can be done about it")
    title, says = Says(w, pane.showArea)
    eq(title, "Show an icon")
    check(says:find("With Auto the addon decides", 1, true), "and the setting itself is explained: " .. says)
    w:click(rows[2])
    eq(Says(w, pane.on.buttons.all), "A debuff on every enemy in the fight")

    -- The spell that is picked stays picked while the tab is away.
    w:click(view.tabs.display)
    w:click(view.tabs.spells)
    eq(pane.name:GetText(), "Rend")
    eq(rows[2].selected, true)
    Clean(w)
end)

test("settings: when the spell that is picked leaves the bars, the first of the list is picked instead", function()
    local w = Simple()
    local view = w:openSettings().view
    local pane = Pane(w, view, "Rend")
    w:addButton("ActionButton1", 1, nil) -- Rend is dragged off the bar
    w:advance(8)
    eq(view.footer:GetText(), "2 skills are on your bars. 1 has an icon.")
    eq(pane.name:GetText(), "Battle Shout")
    eq(view.spells.rows[1].selected, true)
    Clean(w)
end)

panel("Skills tab: Auto, Always and Never", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    w:click(view.tabs.spells)
    w:advance(0.3)
    local rows = view.spells.rows
    eq(w:icon("ActionButton2"), nil, "Heroic Strike has no icon")

    local pane = Pane(w, view, "Heroic Strike")
    w:click(pane.show.buttons.always)
    eq(ns.db.spells["Heroic Strike"].track, true)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "check", "now it has")
    eq(rows[3].name:GetText(), "Heroic Strike", "the line stays where it is while the tab is open")
    check(rows[3].status:GetText():find("^Debuff on your target, "), "and says who it is now judged on: " .. rows[3].status:GetText())
    eq(rows[3].icon.desaturated, false)
    eq(pane.show.picked, "always")
    eq(pane.on.picked, "target")
    eq(pane.on.enabled, true, "the rest of the pane comes to life")
    near(pane.on.frame:GetAlpha(), 1)
    eq(pane.shared.enabled, true)
    near(pane.shared.frame:GetAlpha(), 1, "the two buttons for other players with it")
    eq(pane.why:GetText(), "You chose Always, so it has an icon.")
    local _, says = Says(w, pane.whyArea)
    eq(says, "You chose Always, so it has an icon. Choose Auto to let the addon decide again.")
    eq(view.footer:GetText(), "3 skills are on your bars. 3 have an icon and you have changed 1.",
        "the line at the bottom counts the skills that carry a choice of yours")

    pane = Pane(w, view, "Rend")
    w:click(pane.show.buttons.never)
    eq(ns.db.spells.Rend.track, false)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "Rend lost its icon")
    eq(pane.show.picked, "never")
    eq(pane.why:GetText(), "You chose Never, so it has no icon.")
    eq(pane.on.enabled, false)
    eq(rows[2].status:GetText(), "No icon")

    w:click(pane.show.buttons.auto)
    eq(ns.db.spells.Rend, nil, "back to automatic leaves nothing behind")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")
    w:click(Pane(w, view, "Heroic Strike").show.buttons.auto)
    eq(view.footer:GetText(), "3 skills are on your bars. 2 have an icon.", "and nothing to count")

    pane = Pane(w, view, "Battle Shout")
    w:slash("ignore battle shout")
    eq(pane.show.picked, "never", "/se ignore shows here straight away")
    w:slash("auto battle shout")
    eq(pane.show.picked, "auto")

    -- Opened again, the list is sorted afresh, and the spell that was picked still is.
    pane = Pane(w, view, "Rend")
    w:click(pane.show.buttons.never)
    w:click(view.tabs.display)
    w:click(view.tabs.spells)
    eq(rows[1].name:GetText(), "Battle Shout")
    eq(rows[2].name:GetText(), "Heroic Strike", "the spell that gained an icon moved up")
    eq(rows[3].name:GetText(), "Rend", "and the one that lost its icon moved down")
    eq(rows[3].selected, true, "still picked, in its new place")
    eq(pane.name:GetText(), "Rend")
    Clean(w)
end)

panel("Skills tab: who a spell is judged on, and how long its effect lasts", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    local rend, row = Pane(w, view, "Rend")

    -- A click on the choice a skill is already on is no change of yours.
    eq(rend.on.picked, "target")
    w:click(rend.on.buttons.target)
    eq(ns.db.spells.Rend, nil, "nothing is kept for a click that changes nothing")
    eq(rend.resetNote:GetText(), "You have not changed this skill.")

    w:click(rend.on.buttons.all)
    eq(ns.db.spells.Rend.aoe, true, "every enemy in the fight")
    eq(rend.resetNote:GetText(), "You have changed this skill.")
    eq(rend.on.picked, "all")
    eq(rend.onNote:GetText(), "The icon tells you whether all enemies in the fight have the effect, some, or none.")
    eq(row.status:GetText(), "Debuff on all enemies, 21 s", "the line in the list follows")
    eq(rend.summary:GetText(), "Offensive: debuff on all enemies, 21 s", "and so does the head of the pane")
    w:click(rend.on.buttons.target)
    eq(ns.db.spells.Rend, nil, "your target only, as the addon has it: going back leaves no change of yours")
    eq(rend.on.picked, "target")
    eq(rend.resetNote:GetText(), "You have not changed this skill.")
    eq(row.status:GetText(), "Debuff on your target, 21 s")
    w:click(rend.on.buttons.self)
    eq(ns.db.spells.Rend.kind, "buff", "the same as /se buff")
    eq(ns.db.spells.Rend.track, true)
    eq(rend.on.picked, "self")
    eq(rend.summary:GetText(), "Defensive: buff on you, 21 s", "which makes it a defensive skill")
    w:click(rend.on.buttons.target)
    eq(ns.db.spells.Rend.kind, "debuff", "and as /se debuff")
    eq(rend.on.picked, "target")

    eq(rend.lasts:GetText(), "21 s")
    eq(rend.lastsNote:GetText(), "The addon read this from the skill's tooltip.",
        "where the figure comes from is said under the box")
    rend.lasts:SetFocus()
    eq(rend.lasts:GetText(), "21", "typing starts from the bare number")
    w:type(rend.lasts, "21")
    eq(ns.db.spells.Rend.duration, nil, "Enter on what was there changes nothing: the addon's figure stays the addon's")
    eq(rend.lasts:HasFocus(), false, "and closes the box")
    eq(rend.lasts:GetText(), "21 s")
    w:type(rend.lasts, "30")
    eq(ns.db.spells.Rend.duration, 30)
    eq(rend.lasts:GetText(), "30 s")
    eq(rend.lastsNote:GetText(), "You set this yourself.")
    eq(rend.lasts:HasFocus(), false)
    w:type(rend.lasts, "2 min")
    eq(ns.db.spells.Rend.duration, 120, "minutes are understood")
    eq(rend.lasts:GetText(), "2 min")
    w:type(rend.lasts, "120")
    eq(ns.db.spells.Rend.duration, 120, "Enter on a figure of your own leaves that yours")

    w:type(rend.lasts, "soon")
    eq(rend.lastsNote:GetText(), "Type a number of seconds from 1 to 3600.", "a bad entry is explained under the box")
    eq(ns.db.spells.Rend.duration, 120, "and changes nothing")
    eq(rend.lasts:HasFocus(), true, "the box stays open to put it right")
    w:type(rend.lasts, "99999")
    check(rend.lastsNote:GetText():find("from 1 to 3600", 1, true), "so is one that is out of range")
    w:escape(rend.lasts)
    eq(rend.lastsNote:GetText(), "You set this yourself.", "Escape drops the complaint")
    eq(rend.lasts:GetText(), "2 min", "and the typing")

    w:type(rend.lasts, "")
    eq(ns.db.spells.Rend.duration, nil, "emptying the box lets the addon work it out again")
    eq(rend.lasts:GetText(), "21 s")
    local title, says = Says(w, rend.lasts)
    eq(title, "How long the effect lasts")
    eq(says, "The addon read this from the skill's tooltip. Type a number of seconds to change it, or empty the box "
        .. "to let the addon work it out.", "the box says where the duration comes from, and how to change it")
    title, says = Says(w, rend.lastsLabel)
    eq(title, "Lasts")
    eq(says, "This is how long the skill's effect lasts. The game hides the time left on an effect during a fight, so "
        .. "the addon counts down from this number. Type a number of seconds to change it, or empty the box to let "
        .. "the addon work it out.", "the row's name says what the number is for, and how to change it in the box")
    title, says = Says(w, rend.stacksLabel)
    eq(title, "Stacks up to")
    eq(says, "This is the most stacks the skill's effect can have. The icon shows the skill as worth casting until "
        .. "all of them are there.")

    -- A complaint does not follow you to another spell.
    w:type(rend.lasts, "soon")
    local shout = Pane(w, view, "Battle Shout")
    eq(shout.lastsNote:GetText(), "The addon read this from the skill's tooltip.")
    eq(shout.lasts:HasFocus(), false)
    eq(shout.lasts:GetText(), "2 min")

    -- A buff of your own is already on You: a click there is no change either.
    eq(shout.on.picked, "self")
    w:click(shout.on.buttons.self)
    eq(ns.db.spells["Battle Shout"], nil, "nothing is kept for it")
    eq(shout.resetNote:GetText(), "You have not changed this skill.")
    Clean(w)
end)

panel("Skills tab: Reset this skill forgets your own choices for one skill", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    local pane = Pane(w, view, "Rend")
    eq(pane.reset:IsEnabled(), false, "nothing to forget to begin with")
    eq(pane.resetNote:GetText(), "You have not changed this skill.", "and the pane says why the button is greyed")

    w:click(pane.on.buttons.all)
    w:type(pane.lasts, "30")
    eq(pane.reset:IsEnabled(), true)
    eq(pane.resetNote:GetText(), "You have changed this skill.")
    local title, says = Says(w, pane.reset)
    eq(title, "Reset this skill")
    check(says:find("What the addon has learned about the skill in your fights is kept: once nothing of yours "
        .. "is left, this button can clear that as well.", 1, true), says)
    w:slash("track heroic strike")

    w:click(pane.reset)
    eq(ns.db.spells.Rend, nil)
    check(ns.db.spells["Heroic Strike"] ~= nil, "the other skills keep your choices")
    eq(pane.on.picked, "target")
    eq(pane.lasts:GetText(), "21 s")
    eq(pane.reset:IsEnabled(), false)
    eq(pane.resetNote:GetText(), "You have not changed this skill.")

    -- A choice made with a command shows here as one to reset.
    w:slash("duration rend 40")
    eq(pane.reset:IsEnabled(), true, "/se duration counts as a change of yours")
    w:click(pane.reset)
    eq(ns.db.spells.Rend, nil)

    -- Resetting a spell you had turned on takes its icon away again.
    pane = Pane(w, view, "Heroic Strike")
    eq(pane.show.picked, "always")
    w:click(pane.reset)
    eq(ns.db.spells["Heroic Strike"], nil)
    eq(pane.show.picked, "auto")
    w:advance(0.5)
    eq(w:icon("ActionButton2"), nil)
    Clean(w)
end)

panel("Skills tab: how many times an effect stacks", function(options)
    options.saved = Proven()
    local w, ns = Bar(options, SUNDER, REND, FRENZY, HEROIC)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    local view = w:openSettings().view
    local pane = Pane(w, view, "Sunder Armor")
    local stacks, note = pane.stacks, pane.stacksNote

    eq(stacks:GetText(), "5", "Sunder Armor: as its tooltip says")
    eq(stacks.textColor[1], 1)
    eq(note:GetText(), "The addon read this from the skill's tooltip.", "where the number comes from is said under the box")
    local title, says = Says(w, stacks)
    eq(title, "How many times the effect stacks")
    check(says:find("^The addon read this from the skill's tooltip%. "), "the box says where the number comes from: " .. says)
    check(says:find("The icon shows the skill as worth casting until all of these stacks are there.", 1, true),
        "and what it does to the icon: " .. says)
    Pane(w, view, "Battle Frenzy")
    eq(stacks:GetText(), "3", "a buff that stacks")
    Pane(w, view, "Rend")
    eq(stacks:GetText(), "-", "a dash for an effect that goes on once, as most do")
    eq(stacks.textColor[1], 0.5, "in grey")
    eq(note:GetText(), "This effect does not stack.")
    title, says = Says(w, stacks)
    eq(says, "The addon found nothing that says this effect stacks. If it does, type the most stacks it can have.")
    Pane(w, view, "Heroic Strike")
    eq(stacks:IsEnabled(), false, "a spell with no icon has no stacks to set")
    eq(stacks:GetText(), "")
    eq(note:GetText(), "")
    eq(pane.shared.enabled, false, "and nobody whose effect could count")

    -- Typing a number is the same as /se stacks.
    Pane(w, view, "Rend")
    stacks:SetFocus()
    eq(stacks:GetText(), "", "typing starts from an empty box for an effect that does not stack")
    w:type(stacks, "3")
    eq(ns.db.spells.Rend.stacks, 3)
    eq(stacks:GetText(), "3")
    eq(stacks.textColor[1], 1, "no longer grey")
    eq(stacks:HasFocus(), false)
    eq(note:GetText(), "You set this yourself.")
    title, says = Says(w, stacks)
    check(says:find("^You set this yourself%. The icon shows the skill as worth casting until"), says)
    w:type(stacks, "1")
    eq(ns.db.spells.Rend.stacks, 1, "1 says that it does not stack, whatever the addon makes of it")
    eq(stacks:GetText(), "1", "which shows as your 1, not as the addon's dash")
    eq(note:GetText(), "You set this yourself: the effect does not stack.")
    title, says = Says(w, stacks)
    check(says:find("^You set this yourself: the effect does not stack%. To change it, "), says)
    stacks:SetFocus()
    eq(stacks:GetText(), "1", "typing starts from your own number")
    w:type(stacks, "1")
    eq(ns.db.spells.Rend.stacks, 1, "Enter on what was there changes nothing")
    eq(stacks:HasFocus(), false)
    w:type(stacks, "")
    eq(ns.db.spells.Rend, nil, "emptying the box lets the addon work it out again, and leaves nothing behind")
    eq(stacks:GetText(), "-")
    eq(stacks.textColor[1], 0.5)

    Pane(w, view, "Sunder Armor")
    stacks:SetFocus()
    eq(stacks:GetText(), "5", "typing starts from the bare number")
    w:type(stacks, "5")
    eq(ns.db.spells["Sunder Armor"], nil, "Enter on the addon's own figure does not make it yours")
    eq(stacks:HasFocus(), false, "it only closes the box")

    for _, bad in ipairs({ "many", "0", "101", "2.5", "-3", "1e1" }) do
        w:type(stacks, bad)
        eq(note:GetText(), "Type a number from 1 to 100.", "\"" .. bad .. "\" is explained under the box")
        eq(ns.db.spells["Sunder Armor"], nil, "\"" .. bad .. "\" changes nothing")
        eq(stacks:HasFocus(), true, "and the box stays open to put it right")
    end
    w:escape(stacks)
    eq(note:GetText(), "The addon read this from the skill's tooltip.", "Escape drops the complaint")
    eq(stacks:GetText(), "5", "and the typing")
    w:type(stacks, " 4 ")
    eq(ns.db.spells["Sunder Armor"].stacks, 4, "spaces around the number do not matter")
    for _, auto in ipairs({ "auto", "-" }) do
        w:type(stacks, "4")
        w:type(stacks, auto)
        eq(ns.db.spells["Sunder Armor"], nil, "\"" .. auto .. "\" goes back to the addon's figure, like an empty box")
    end

    -- The number typed here is the one the icons go by, from the next moment on.
    for _ = 1, 2 do
        w:cast(SUNDER)
        w:advance(1.5)
    end
    eq(w:icon("ActionButton1"), "check", "two of five")
    w:type(stacks, "2")
    eq(ns.db.spells["Sunder Armor"].stacks, 2)
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "cross", "two of two: full by the number typed in the panel, with no cast in between")

    w:slash("stacks sunder armor 4")
    eq(stacks:GetText(), "4", "/se stacks shows here straight away")
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "check", "two of four")
    w:slash("stacks sunder armor auto")
    eq(stacks:GetText(), "5")
    eq(ns.db.spells["Sunder Armor"], nil)
    Clean(w)
end)

test("settings: the box for an effect's stacks says where each number comes from", function()
    -- The game's own figure, for a tooltip that does not say.
    local w, ns = World()
    w:addSpell(900, {
        name = "Festering Bite", harmful = true, cumulative = 4,
        description = "Bites the target, festering its wounds for 12 sec.",
        effect = { duration = 12, stacks = 4 },
    })
    w:addSpell(901, {
        name = "Creeping Rot", harmful = true,
        description = "Rots the target for 12 sec.",
        effect = { duration = 12, shared = true, stacks = 3 },
    })
    w:addButton("ActionButton1", 1, 900)
    w:addButton("ActionButton2", 2, 901)
    ns = w:load(Proven())
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    local view = w:openSettings().view
    local pane = Pane(w, view, "Festering Bite")
    eq(pane.stacks:GetText(), "4")
    eq(pane.stacksNote:GetText(), "The game gives this number for the skill.")
    local _, says = Says(w, pane.stacks)
    check(says:find("^The game gives this number for the skill%. "), says)

    -- And what was read off a unit, which the effect may yet outgrow.
    Pane(w, view, "Creeping Rot")
    eq(pane.stacks:GetText(), "-", "nothing says that it stacks")
    -- The game's own data has it as an effect that goes on once, so the
    -- number has to be seen going up before it counts as stacks.
    for _ = 1, 2 do
        w:applyAura(boar, "Creeping Rot", 12, true, nil, nil, { shared = true, stacks = 3 })
        w:advance(0.75)
    end
    eq(ns.db.learned["Creeping Rot"].stacks, 2, "twice over on the boar")
    eq(pane.stacks:GetText(), "2", "what the addon sees shows up in the open panel by itself")
    eq(pane.stacksNote:GetText(), "The addon has seen this many. It may go higher.")
    _, says = Says(w, pane.stacks)
    check(says:find("^The addon has seen this many%. It may go higher%. "), says)
    Clean(w)
end)

panel("Skills tab: whether another player's effect counts", function(options)
    local w, ns, boar = Party(options, SUNDER, REND, RAGING, BLOCK)
    local view = w:openSettings().view
    local pane = Pane(w, view, "Sunder Armor")
    local shared, note = pane.shared, pane.sharedNote
    local anyone, mine = shared.buttons.anyone, shared.buttons.mine

    -- Two buttons, of which one is picked: there is no tick to read the wrong way round.
    eq(anyone.label:GetText(), "Count theirs")
    eq(mine.label:GetText(), "Ignore theirs")
    eq(shared.picked, "anyone", "an enemy carries Sunder Armor once, whoever put it there")
    eq(anyone.picked, true)
    eq(mine.picked, false)
    eq(note:GetText(), "The icon treats another player's Sunder Armor on the enemy like your own. The addon read this "
        .. "from its tooltip.", "what the choice does is said under the buttons in a whole sentence, and who decided")
    local title, says = Says(w, anyone)
    eq(title, "Count another player's effect")
    check(says:find("for an effect that a target can only have once, whoever put it there", 1, true), says)
    title, says = Says(w, mine)
    eq(title, "Only count your own effect")
    check(says:find("for an effect that every player puts on a target separately, such as a bleed", 1, true), says)
    Pane(w, view, "Raging Shout")
    eq(shared.picked, "anyone", "and you one shout, whichever warrior shouted")
    eq(note:GetText(), "The icon treats another player's Raging Shout on you like your own. The addon read this from "
        .. "its tooltip.", "a buff is on you, not on an enemy")
    Pane(w, view, "Rend")
    eq(shared.picked, "mine", "a bleed is its caster's own")
    eq(mine.picked, true)
    eq(note:GetText(), "The icon ignores another player's Rend and only looks for yours. The addon read this from its "
        .. "tooltip.")
    Pane(w, view, "Shield Block")
    eq(shared.enabled, false, "nobody else can put Shield Block on you: nothing to choose")
    eq(shared.picked, nil, "so neither button is picked")
    eq(note:GetText(), "No other player can put Shield Block on you, so there is nothing to choose here.",
        "and the pane says so")
    eq(pane.stacks:IsEnabled(), true, "though it could stack")
    w:click(anyone)
    eq(ns.db.spells["Shield Block"], nil, "a click on the greyed buttons does nothing")
    eq(shared.picked, nil)

    -- Another warrior's Sunder Armor is on the boar, as many times over as it goes.
    Pane(w, view, "Sunder Armor")
    for _ = 1, 5 do
        w:applyAura(boar, "Sunder Armor", 30, false, nil, nil, { shared = true, stacks = 5 })
    end
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "theirs counts: five of five")

    w:drain()
    w:click(mine)
    eq(ns.db.spells["Sunder Armor"].shared, false, "Ignore theirs: the same as /se mine")
    eq(shared.picked, "mine")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "and their effect stops counting at once")
    eq(note:GetText(), "The icon ignores another player's Sunder Armor and only looks for yours. You chose this.")
    w:click(mine)
    eq(ns.db.spells["Sunder Armor"].shared, false, "a second click on the same button changes nothing")

    w:click(anyone)
    eq(ns.db.spells["Sunder Armor"], nil, "back to what the addon made of it: nothing of yours is left behind")
    eq(shared.picked, "anyone")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "and their effect counts again at once")

    Pane(w, view, "Rend")
    w:click(anyone)
    eq(ns.db.spells.Rend.shared, true, "Count theirs: the same as /se anyone")
    w:applyAura(boar, "Rend", 21, false)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross", "now their Rend counts like yours")
    eq(note:GetText(), "The icon treats another player's Rend on the enemy like your own. You chose this.")
    w:click(mine)
    eq(ns.db.spells.Rend, nil)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check", "and theirs is theirs again")
    eq(w:drain(), "", "the panel says nothing of this in chat")

    -- The commands show in the pane at once, and a click undoes them like any other choice.
    Pane(w, view, "Sunder Armor")
    w:slash("mine sunder armor")
    eq(shared.picked, "mine", "/se mine shows here straight away")
    w:slash("anyone sunder armor")
    eq(shared.picked, "anyone", "and so does /se anyone")
    eq(ns.db.spells["Sunder Armor"].shared, true, "which keeps the choice even where the addon agrees")
    check(note:GetText():find(" You chose this.", 1, true), note:GetText())
    w:click(mine)
    eq(ns.db.spells["Sunder Armor"].shared, false)
    w:click(anyone)
    eq(ns.db.spells["Sunder Armor"], nil)
    check(note:GetText():find(" The addon read this from its tooltip.", 1, true), note:GetText())

    -- A skill that loses its icon has nobody whose effect could count.
    w:click(pane.show.buttons.never)
    eq(shared.enabled, false)
    eq(shared.picked, nil)
    eq(pane.stacks:IsEnabled(), false)
    eq(note:GetText(), "")
    w:click(pane.show.buttons.auto)
    eq(shared.enabled, true)
    eq(shared.picked, "anyone")
    Clean(w)
end)

panel("Skills tab: ignoring another player's effect in the middle of a fight drops it at once", function(options)
    local w, ns, _, warrior = Party(options, DEMO, REND)
    local view = w:openSettings().view
    local demo = Pane(w, view, "Demoralizing Shout")
    eq(demo.shared.picked, "anyone")
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "their shout")
    eq(w:icon("ActionButton2"), "cross", "your Rend")

    w:click(demo.shared.buttons.mine)
    eq(ns.db.spells["Demoralizing Shout"].shared, false)
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "check", "theirs no longer counts, and nothing can be read to say so")
    eq(w:icon("ActionButton2"), "cross", "what is yours stays")
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "and their next one is not followed")

    w:click(demo.shared.buttons.anyone)
    eq(ns.db.spells["Demoralizing Shout"], nil, "counted again")
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "and the one after that counts again")
    Clean(w)
end)

panel("Skills tab: a reset drops another player's effect that only a choice of yours made count", function(options)
    local w, ns, _, warrior = Party(options, DEMO, REND)
    local view = w:openSettings().view
    local rend = Pane(w, view, "Rend")
    eq(rend.shared.picked, "mine", "a bleed is its caster's own")
    w:click(rend.shared.buttons.anyone)
    eq(ns.db.spells.Rend.shared, true)
    Open(w)
    w:partyCast(warrior, REND)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross", "their Rend counts, because you said so")

    w:click(rend.reset)
    eq(ns.db.spells.Rend, nil)
    w:advance(0.1)
    eq(w:icon("ActionButton2"), "check", "reset: theirs no longer counts, and nothing can be read to say so")

    -- A skill their copy counts for anyway keeps it through a reset.
    local demo = Pane(w, view, "Demoralizing Shout")
    w:partyCast(warrior, DEMO)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "their shout")
    w:type(demo.lasts, "40")
    eq(ns.db.spells["Demoralizing Shout"].duration, 40)
    w:click(demo.reset)
    eq(ns.db.spells["Demoralizing Shout"], nil)
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "cross", "a reset that changes nothing about whose copy counts leaves theirs alone")

    -- Defaults does the same, also for a skill that has left the bars meanwhile.
    Pane(w, view, "Rend")
    w:click(rend.shared.buttons.anyone)
    w:partyCast(warrior, REND)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross")
    w:addButton("ActionButton2", 2, nil) -- Rend is dragged off the bar, back on, and off again
    w:advance(1.5)
    w:addButton("ActionButton2", 2, REND)
    w:advance(1.5)
    eq(w:icon("ActionButton2"), "cross", "their copy is still counted while the choice stands")
    w:addButton("ActionButton2", 2, nil)
    w:advance(1.5)
    w:click(view.defaults)
    w:click(view.confirm.yes)
    eq(ns.db.spells.Rend, nil)
    w:addButton("ActionButton2", 2, REND)
    w:advance(1.5)
    eq(w:icon("ActionButton2"), "check", "back on the bar after that, their copy from before is not counted")
    Clean(w)
end)

test("settings: a skill whose tooltip could not be read says so in the row for other players", function()
    local w = World()
    w:addSpell(902, { name = "Strange Brand", harmful = true, effect = { duration = 20, shared = true } })
    w:addButton("ActionButton1", 1, 902)
    local ns = w:load()
    w:slash("track strange brand")
    local view = w:openSettings().view
    local pane = Pane(w, view, "Strange Brand")
    eq(pane.shared.picked, "mine", "it counts as your own until you say otherwise")
    eq(pane.sharedNote:GetText(), "The addon could not read this skill's tooltip, so to be safe the icon only looks for "
        .. "your own Strange Brand.")
    w:click(pane.shared.buttons.anyone)
    eq(ns.db.spells["Strange Brand"].shared, true)
    eq(pane.shared.picked, "anyone")
    eq(pane.sharedNote:GetText(), "The icon treats another player's Strange Brand on the enemy like your own. You chose "
        .. "this.")
    w:click(pane.shared.buttons.mine)
    eq(ns.db.spells["Strange Brand"].shared, nil, "back to what the addon does by itself")
    check(pane.sharedNote:GetText():find("^The addon could not read this skill's tooltip"), pane.sharedNote:GetText())
    Clean(w)
end)

test("settings: the list of the Skills tab and the pane beside it keep clear of each other", function()
    for _, wider in ipairs({ 1, 1.35, 2 }) do
        local what = "letters " .. wider .. " times as wide"
        local w = Bar({ fontWidth = wider }, SUNDER, REND, RAGING)
        local view = w:openSettings().view
        local pane, row = Pane(w, view, "Sunder Armor")
        local list = view.spells

        -- Side by side on the page: the list, its scroll bar, the pane.
        local rowLeft, barLeft, paneLeft = row.point[4], list.bar.point[4], pane.point[4]
        check(rowLeft + row.width <= barLeft, "the list ends before its scroll bar, with " .. what)
        check(barLeft + list.bar.width + 4 <= paneLeft, "and the bar well before the pane")
        check(paneLeft + pane.width <= 624.01, "which ends inside the page")
        local offensive, defensive = list.groups.offensive, list.groups.defensive
        eq(pane.point[5], offensive.point[5], "the pane starts level with the first line")
        eq(offensive.point[4], rowLeft, "the two groups' lines start where the skills' lines do")
        eq(offensive.width, row.width, "and are as wide")
        check(offensive.point[5] - offensive.height >= defensive.point[5]
            and defensive.point[5] - defensive.height >= list.rows[1].point[5], "the two groups come first, then the skills")
        check(-list.rows[#list.rows].point[5] + row.height <= 514 - 34, "the last line ends above the strip at the bottom")
        for _, group in ipairs({ offensive, defensive }) do
            local last = group.faces[#group.faces]
            check(last.point[4] + last.width + 4 <= group.title.point[4], "a group's pictures end before its name")
            check(-last.point[5] + last.height <= group.height, "and inside its line")
            eq(group.status.point[4], group.title.point[4])
            check(group.title:GetStringWidth() <= group.title.fitRoom + 0.5
                and group.status:GetStringWidth() <= group.status.fitRoom + 0.5, "a group's words keep to their room, with " .. what)
            check(group.title.point[4] + group.title.fitRoom <= group.width, "which ends inside the line")
        end

        -- In a line: the picture, then the name over the few words about it.
        local textLeft = row.name.point[4]
        check(row.icon.point[4] + row.icon.width + 4 <= textLeft, "the picture ends before the name")
        eq(row.status.point[4], textLeft, "the words about it start under the name")
        check(row.name:GetStringWidth() <= row.name.fitRoom + 0.5 and row.status:GetStringWidth() <= row.status.fitRoom + 0.5,
            "both keep to their room, with " .. what)
        check(textLeft + row.name.fitRoom <= row.width, "which ends inside the line")

        -- In the pane every setting is a row: what it is called at the left, its
        -- control beside that, and under both, across the whole pane, a sentence
        -- of so many lines. No row runs into the one under it.
        local names = pane.showArea.label.fitRoom
        check(pane.showArea.label:GetStringWidth() <= names + 0.5, "what a row is called keeps to its room, with " .. what)
        local parts = {
            { "Show an icon", pane.show.frame, pane.show.width, pane.why, 2 },
            { "Affects", pane.on.frame, pane.on.width, pane.onNote, 2 },
            { "Lasts", pane.lasts, pane.lasts:GetWidth(), pane.lastsNote, 1 },
            { "Stacks up to", pane.stacks, pane.stacks:GetWidth(), pane.stacksNote, 1 },
            { "Other players", pane.shared.frame, pane.shared.width, pane.sharedNote, 3 },
            { "Immune", pane.mark, pane.forget.point[4] + pane.forget.width - pane.mark.point[4], pane.immuneNote, 2 },
        }
        local button = -pane.height + 4 + pane.reset.height -- the top of the button at the bottom of the pane
        -- The last row has its few words beside its button, and the button at the bottom under it.
        local listed, few = pane.listed, pane.sameNote
        check(listed.point[4] >= names + 8, "Other effects starts clear of the names, with " .. what)
        eq(listed.point[4], pane.mark.point[4], "where the buttons of the row above start")
        eq(few.point[1], "LEFT", "its words are beside its button")
        eq(few.point[2], listed)
        check(listed.point[4] + listed.width + few.point[4] + few.fitRoom <= pane.width + 0.01,
            "and end inside the pane, with " .. what)
        check(listed.point[5] - listed.height >= button + 6, "the button at the bottom is clear of it")
        for i, part in ipairs(parts) do
            local name, control, width, note, lines = part[1], part[2], part[3], part[4], part[5]
            local left, top = control.point[4], control.point[5]
            check(left >= names + 8, name .. " starts clear of the names, with " .. what)
            check(left + width <= pane.width + 0.01, name .. " ends inside the pane, with " .. what)
            eq(note.point[4], 0, name .. ": its sentence starts at the pane's left edge")
            check(note.point[5] <= top - 22, name .. ": under its control")
            check(note.fitRoom <= pane.width + 0.01, name .. ": and no wider than the pane, with " .. what)
            eq(note.fitLines or 1, lines, name .. ": the lines its sentence may take")
            local under = parts[i + 1] and parts[i + 1][2].point[5] or listed.point[5]
            check(note.point[5] - lines * 13 >= under + 2, name .. ": its sentence ends above what is under it")
        end
        -- The words at the left of the button at the bottom end before it.
        check(pane.resetNote.fitRoom + 8 <= pane.width - pane.reset.width, "the words at the button's left end before it")
        Clean(w)
    end
end)

--------------------------------------------------------------------------------
-- The settings panel: the Immune row of the Skills tab
--------------------------------------------------------------------------------

--- What an earlier session would have saved of creatures found immune: for
--- Rend two kinds the game said twice or more and one it said once, and one
--- kind for Sunder Armor.
local function FoundImmune()
    local saved = Proven()
    saved.immune = {
        Rend = {
            ["#2001"] = { seen = 2, name = "Fire Elemental" },
            ["#2002"] = { seen = 3, name = "Rock Elemental" },
            ["#2003"] = { seen = 1, name = "Water Elemental" },
        },
        ["Sunder Armor"] = {
            ["#2004"] = { seen = 2, name = "Mud Golem" },
        },
    }
    return saved
end

--- The words on a push button.
local function Words(button)
    if button.native then
        return button:GetText()
    end
    return button.label:GetText()
end

panel("Skills tab: the kinds of enemy found immune to a skill", function(options)
    options.saved = FoundImmune()
    local w, ns = Party(options, REND, SUNDER, SHOUT, HEROIC, DEMO)
    local view = w:openSettings().view
    local pane = Pane(w, view, "Rend")
    local title, says = Says(w, pane.immuneLabel)
    eq(title, "Immune")
    eq(says, "These are the enemies this skill does not work on. When the game says \"Immune\" after one of your casts, "
        .. "the icon stops asking you to cast the skill on that enemy. The addon also remembers what kind of enemy it "
        .. "was. Once it is sure the enemy was not just shielded for a moment, it does the same for every enemy of "
        .. "that kind. Totems count as immune from the start without being listed, because most skills do nothing "
        .. "to a totem. That ends for this skill once the addon sees it work on one.")

    -- The ones the addon counts on come first, then the ones the game said once.
    eq(pane.immuneNote:GetText(), "Immune: Fire Elemental, Rock Elemental. Seen immune once so far: Water Elemental.")
    eq(pane.mark:IsEnabled(), true)
    eq(pane.forget:IsEnabled(), true)
    local head, lines = w:hover(pane.immuneArea)
    eq(head, "Immune to Rend")
    eq(#lines, 3, "one line for each kind")
    eq(lines[1], "Fire Elemental")
    eq(lines[2], "Rock Elemental")
    eq(lines[3], "Water Elemental (seen once so far)")
    w:unhover(pane.immuneArea)

    pane = Pane(w, view, "Sunder Armor")
    eq(pane.immuneNote:GetText(), "Immune: Mud Golem.", "each skill has its own")

    -- Nothing found yet: nothing to clear, and no tooltip with nothing in it.
    pane = Pane(w, view, "Demoralizing Shout")
    eq(pane.immuneNote:GetText(), "The addon has not found an enemy that is immune to this skill.")
    eq(pane.mark:IsEnabled(), true, "a creature can still be added")
    eq(pane.forget:IsEnabled(), false)
    eq((w:hover(pane.immuneArea)), nil, "no tooltip over an empty list")
    w:unhover(pane.immuneArea)

    -- A skill that lands on you or your friends meets nothing immune.
    pane = Pane(w, view, "Battle Shout")
    eq(pane.immuneNote:GetText(), "This skill is not used on enemies, so nothing can be immune to it.")
    eq(pane.mark:IsEnabled(), false)
    eq(pane.forget:IsEnabled(), false)

    -- And a skill without an icon has nothing to say about it.
    pane = Pane(w, view, "Heroic Strike")
    eq(pane.immuneNote:GetText(), "")
    eq(pane.mark:IsEnabled(), false)
    eq(pane.forget:IsEnabled(), false)
    if options.noTemplates then
        near(pane.mark:GetAlpha(), 0.35, "a greyed button of the addon's own drawing looks greyed")
        near(pane.reset:GetAlpha(), 0.35, "Reset this skill too")
        pane = Pane(w, view, "Rend")
        near(pane.mark:GetAlpha(), 1, "and a live one live")
    end
    Clean(w)
end)

panel("Skills tab: a long list of immune enemies is cut short, in the pane and in its tooltip", function(options)
    -- Thirty-two kinds: nine the game said twice, the rest once.
    local kinds = {}
    local first = { "Ashen Colossus", "Bog Lurker", "Cinder Wraith", "Dune Stalker", "Ember Sprite", "Frost Revenant",
        "Gale Fury", "Hollow Shade", "Iron Sentinel" }
    for i, name in ipairs(first) do
        kinds["#" .. (3000 + i)] = { seen = 2, name = name }
    end
    for i = 1, 23 do
        kinds["#" .. (3100 + i)] = { seen = 1, name = string.format("Mist Walker %02d", i) }
    end
    -- For Sunder Armor three of each, with short names for the ones the game said twice.
    local few = {}
    for i, name in ipairs({ "Bat", "Rat", "Cat" }) do
        few["#" .. (3200 + i)] = { seen = 2, name = name }
        few["#" .. (3300 + i)] = { seen = 1, name = string.format("Mist Walker %02d", i) }
    end
    local saved = Proven()
    saved.immune = { Rend = kinds, ["Sunder Armor"] = few }
    options.saved = saved
    local w, ns = Party(options, REND, SUNDER)
    local view = w:openSettings().view
    local pane = Pane(w, view, "Sunder Armor")
    eq(pane.immuneNote:GetText(), "Immune: Bat, Cat, Rat. Seen immune once so far: Mist Walker 01 and 2 more.",
        "the names of the ones seen once give way first")
    pane = Pane(w, view, "Rend")
    eq(pane.immuneNote:GetText(), "Immune: Ashen Colossus and 8 more. 23 others were seen immune once so far.",
        "where one name of each sort is too much already, the ones seen once are only counted")
    check(#pane.immuneNote:GetText() <= 86, "which is what two lines of the pane hold in a font a third wider")
    local head, lines = w:hover(pane.immuneArea)
    eq(head, "Immune to Rend")
    eq(#lines, 31, "thirty kinds and a line for the rest")
    eq(lines[1], "Ashen Colossus")
    eq(lines[10], "Mist Walker 01 (seen once so far)")
    eq(lines[31], "and 2 more")
    w:unhover(pane.immuneArea)
    Clean(w)
end)

panel("Skills tab: Add target says that the enemy you have targeted is immune", function(options)
    options.combatIdentity = false -- in a fight this client will not say what a newcomer is
    local w, ns, boar = Party(options, REND, SUNDER)
    local view = w:openSettings().view
    local pane = Pane(w, view, "Rend")
    local title, says = Says(w, pane.mark)
    eq(title, "Add target")
    check(says:find("/se immune", 1, true), says)
    eq(Words(pane.mark), "Add target")
    local nobody = "The addon has not found an enemy that is immune to this skill."
    eq(pane.immuneNote:GetText(), nobody)

    -- Nothing targeted, then a player: it says why nothing was added.
    w:target(nil)
    w:click(pane.mark)
    eq(pane.immuneNote:GetText(), "Target an enemy first, then click Add target.")
    Meet(w, "Uther", { npc = false, guid = "Player-1-00000777" })
    w:click(pane.mark)
    eq(pane.immuneNote:GetText(), "Your target is a player. Only creatures can be added.")
    eq(pane.forget:IsEnabled(), false, "and nothing was added")
    eq(#ns.Spells:ImmuneKinds("Rend"), 0)

    -- The complaint does not wait for you at another skill and back.
    Pane(w, view, "Sunder Armor")
    pane = Pane(w, view, "Rend")
    eq(pane.immuneNote:GetText(), nobody)

    -- It goes with the next thing that works, too.
    w:target(nil)
    w:click(pane.mark)
    eq(pane.immuneNote:GetText(), "Target an enemy first, then click Add target.")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "Rend is worth casting at the boar")
    w:click(pane.mark)
    eq(pane.immuneNote:GetText(), "Immune: Boar.", "counted on at once, on your say-so")
    local _, lines = w:hover(pane.immuneArea)
    eq(lines[1], "Boar (added by you)")
    w:unhover(pane.immuneArea)
    eq(pane.forget:IsEnabled(), true)
    eq(ns.db.immune.Rend["#" .. boar.kind].told, true, "kept the way /se immune keeps it")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "and no longer at a boar")
    eq(w:icon("ActionButton2"), "check", "the other skill has its own list")
    pane = Pane(w, view, "Sunder Armor")
    eq(pane.immuneNote:GetText(), nobody)

    -- /se immune does the same, and shows here at once.
    w:slash("immune sunder armor")
    w:drain()
    eq(pane.immuneNote:GetText(), "Immune: Boar.")
    eq(pane.forget:IsEnabled(), true)
    w:slash("immune forget sunder armor")
    w:drain()
    eq(pane.immuneNote:GetText(), nobody)
    eq(pane.forget:IsEnabled(), false)

    -- In a fight, a creature that walks in is one the game will not name.
    Open(w)
    Meet(w, "Fire Elemental")
    w:click(pane.mark)
    eq(pane.immuneNote:GetText(),
        "The game is hiding what your target is during this fight. Try again after the fight.")
    eq(pane.forget:IsEnabled(), false)

    -- A reason this panel has no words for gets a plain line.
    ns.MarkImmune = function()
        return nil, "asleep"
    end
    w:click(pane.mark)
    eq(pane.immuneNote:GetText(), "Your target could not be added.")
    Clean(w)
end)

panel("Skills tab: Clear list asks first, and clears the enemies found immune to one skill", function(options)
    options.saved = FoundImmune()
    local w, ns = Party(options, REND, SUNDER)
    -- A fire elemental walks up: one of the kinds Rend is known to do nothing to.
    Meet(w, "Fire Elemental", { kind = 2001 })
    eq(w:icon("ActionButton1"), "cross", "Rend is no use on it")
    eq(w:icon("ActionButton2"), "check")
    local view = w:openSettings().view
    local pane = Pane(w, view, "Rend")
    local title, says = Says(w, pane.forget)
    eq(title, "Clear list")
    eq(Words(pane.forget), "Clear list")
    eq(says, "Empties the list of enemies that are immune to this skill, including the ones you added yourself. If "
        .. "the addon has seen the skill work on a totem, it forgets that as well, so that totems count as immune "
        .. "again. You are asked to confirm first.")

    w:click(pane.forget)
    eq(view.confirm.frame:IsShown(), true, "it asks first")
    eq(view.question:GetText(), "Clear the list of enemies immune to Rend?")
    eq(Words(view.confirm.yes), "Clear", "the button says what a yes does")
    eq(view.footer:IsShown(), false, "in place of the line at the bottom")
    eq(pane.immuneNote:GetText(), "Immune: Fire Elemental, Rock Elemental. Seen immune once so far: Water Elemental.",
        "nothing is gone yet")
    w:click(view.confirm.no)
    eq(view.confirm.frame:IsShown(), false)
    eq(view.footer:IsShown(), true)
    eq(pane.forget:IsEnabled(), true, "Cancel leaves them alone")

    -- The question is about one skill: picking another puts it away.
    w:click(pane.forget)
    pane = Pane(w, view, "Sunder Armor")
    eq(view.confirm.frame:IsShown(), false, "the question went with the skill it was about")
    eq(view.footer:IsShown(), true)
    pane = Pane(w, view, "Rend")
    eq(pane.forget:IsEnabled(), true, "and nothing was forgotten")

    eq(w:icon("ActionButton1"), "cross", "the icons have not moved either")
    w:click(pane.forget)
    w:click(view.confirm.yes)
    eq(view.confirm.frame:IsShown(), false)
    eq(pane.immuneNote:GetText(), "The addon has not found an enemy that is immune to this skill.")
    eq(pane.forget:IsEnabled(), false)
    eq(#ns.Spells:ImmuneKinds("Rend"), 0)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "and Rend is worth a try on the elemental again")
    pane = Pane(w, view, "Sunder Armor")
    eq(pane.immuneNote:GetText(), "Immune: Mud Golem.", "the other skill keeps its own")

    -- Defaults has its own word on the button, and its question stays while
    -- you look at another skill: it is about all of them.
    w:click(view.defaults)
    eq(Words(view.confirm.yes), "Reset")
    Pane(w, view, "Rend")
    eq(view.confirm.frame:IsShown(), true, "the Defaults question is still there")
    w:click(view.confirm.yes)
    pane = Pane(w, view, "Sunder Armor")
    eq(pane.immuneNote:GetText(), "Immune: Mud Golem.", "Defaults leaves the enemies found immune alone")

    -- So does Reset this skill.
    w:type(pane.lasts, "40")
    w:click(pane.reset)
    eq(ns.db.spells["Sunder Armor"], nil)
    eq(pane.immuneNote:GetText(), "Immune: Mud Golem.")
    Clean(w)
end)

-- Totems are on no list: they count as immune to a skill until the addon has
-- seen the skill work on one. Where it has, the row says so.
local NONE_IMMUNE = "The addon has not found an enemy that is immune to this skill."
local NOT_TOTEMS = "Not even totems count as immune to this skill: the addon has seen it work on one."
local WHY_NOT_TOTEMS = "Totems are not immune: the addon has seen the skill work on one."

panel("Skills tab: a skill the addon has seen work on a totem says so under Immune, and Clear list forgets it",
    function(options)
        local saved = Proven()
        saved.immune = {
            Rend = { ["*totems"] = { took = 1, passes = true } },
            ["Sunder Armor"] = { ["#2004"] = { seen = 2, name = "Mud Golem" }, ["*totems"] = { passes = true } },
            -- One cast seen to land on a totem settles nothing.
            ["Demoralizing Shout"] = { ["*totems"] = { took = 1 } },
            -- And nothing is made of it for a skill that is not used on enemies, or has no icon.
            ["Battle Shout"] = { ["*totems"] = { passes = true } },
            ["Heroic Strike"] = { ["*totems"] = { passes = true } },
        }
        options.saved = saved
        local w, ns = Party(options, REND, SUNDER, DEMO, SHOUT, HEROIC)
        Meet(w, "Stoneclaw Totem", { totem = true })
        eq(w:icon("ActionButton1"), "check", "Rend goes on a totem, as far as is known")
        eq(w:icon("ActionButton2"), "check", "and so does Sunder Armor")
        local view = w:openSettings().view
        w:drain()

        -- No enemy is listed for Rend. The line says where totems stand, and that can be forgotten.
        local pane = Pane(w, view, "Rend")
        eq(pane.immuneNote:GetText(), NOT_TOTEMS)
        check(#NOT_TOTEMS <= 86, "which two lines of the pane hold, also in a font a third wider")
        eq(pane.mark:IsEnabled(), true)
        eq(pane.forget:IsEnabled(), true, "there is something to forget")
        eq((w:hover(pane.immuneArea)), nil, "no tooltip with no enemy listed: the line has said it all")
        w:unhover(pane.immuneArea)

        -- There is no list to clear, so the question says what a yes forgets.
        w:click(pane.forget)
        eq(view.confirm.frame:IsShown(), true, "it asks first")
        eq(view.question:GetText(), "Forget that Rend works on totems?")
        eq(Words(view.confirm.yes), "Forget", "the button says what a yes does")
        w:click(view.confirm.no)
        eq(pane.immuneNote:GetText(), NOT_TOTEMS, "Cancel leaves it")
        eq(ns.Spells:TotemsImmune("Rend"), false)
        w:click(pane.forget)
        w:click(view.confirm.yes)
        eq(view.confirm.frame:IsShown(), false)
        eq(pane.immuneNote:GetText(), NONE_IMMUNE)
        eq(pane.forget:IsEnabled(), false, "nothing is left to forget")
        eq(ns.db.immune.Rend, nil)
        eq(ns.Spells:TotemsImmune("Rend"), true, "totems count as immune to Rend again")
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", "so Rend is not worth casting at the totem")
        eq(w:icon("ActionButton2"), "check", "Sunder Armor keeps what was seen of it")
        eq(w:drain(), "", "the panel says nothing in chat")

        -- With an enemy on the list, totems are named after it, and the tooltip says why.
        pane = Pane(w, view, "Sunder Armor")
        eq(pane.immuneNote:GetText(), "Immune: Mud Golem. Not immune: totems.")
        local head, lines = w:hover(pane.immuneArea)
        eq(head, "Immune to Sunder Armor")
        eq(#lines, 2, "the enemy, and a line about totems")
        eq(lines[1], "Mud Golem")
        eq(lines[2], WHY_NOT_TOTEMS)
        w:unhover(pane.immuneArea)
        -- There the question is about the list. A yes forgets both.
        w:click(pane.forget)
        eq(view.question:GetText(), "Clear the list of enemies immune to Sunder Armor?")
        eq(Words(view.confirm.yes), "Clear")
        w:click(view.confirm.yes)
        eq(pane.immuneNote:GetText(), NONE_IMMUNE)
        eq(pane.forget:IsEnabled(), false)
        eq(ns.db.immune["Sunder Armor"], nil)
        w:advance(0.3)
        eq(w:icon("ActionButton2"), "cross", "totems count as immune to Sunder Armor again")

        -- What is seen in play shows in the open pane without a click. (Out
        -- of a fight a totem's effects can be read.)
        local second = Meet(w, "Searing Totem", { totem = true })
        w:applyAura(second, "Sunder Armor", 30, true)
        w:advance(1.2)
        eq(pane.immuneNote:GetText(), NOT_TOTEMS)
        eq(pane.forget:IsEnabled(), true)

        -- A cast seen to land on a totem once settles nothing, so there is nothing to say or to forget.
        pane = Pane(w, view, "Demoralizing Shout")
        eq(pane.immuneNote:GetText(), NONE_IMMUNE)
        eq(pane.forget:IsEnabled(), false)
        eq(ns.db.immune["Demoralizing Shout"]["*totems"].took, 1, "the one time is kept")
        -- A skill that meets no enemy has nothing to forget, whatever the saved file holds.
        pane = Pane(w, view, "Battle Shout")
        eq(pane.immuneNote:GetText(), "This skill is not used on enemies, so nothing can be immune to it.")
        eq(pane.forget:IsEnabled(), false)
        pane = Pane(w, view, "Heroic Strike")
        eq(pane.immuneNote:GetText(), "")
        eq(pane.forget:IsEnabled(), false)
        Clean(w)
    end)

panel("Skills tab: the names of immune enemies make room for the word on totems, as long as the list can still be told",
    function(options)
        local saved = FoundImmune()
        saved.immune.Rend["*totems"] = { passes = true }
        local four, same = { ["*totems"] = { passes = true } }, {}
        for i, name in ipairs({ "Fire Elemental", "Rock Elemental", "Storm Elemental", "Water Elemental" }) do
            four["#" .. (2010 + i)] = { seen = 2, name = name }
            same["#" .. (2010 + i)] = { seen = 2, name = name }
        end
        saved.immune["Sunder Armor"], saved.immune["Demoralizing Shout"] = four, same
        -- Three kinds of each sort, with short names for the ones the game said twice.
        local few = { ["*totems"] = { passes = true } }
        for i, name in ipairs({ "Bat", "Rat", "Cat" }) do
            few["#" .. (3200 + i)] = { seen = 2, name = name }
            few["#" .. (3300 + i)] = { seen = 1, name = string.format("Mist Walker %02d", i) }
        end
        saved.immune["Thunder Clap"] = few
        -- And one kind with a name that leaves the totems no room.
        local long = "Grand Overseer of the Seventh Molten Reach of the Burning Deeps"
        saved.immune["Mortal Strike"] = { ["#2020"] = { seen = 2, name = long }, ["*totems"] = { passes = true } }
        options.saved = saved
        local w = Party(options, REND, SUNDER, DEMO, CLAP, MORTAL)
        local view = w:openSettings().view

        -- Four names fit the two lines by themselves. Two of them make room for the totems.
        local pane = Pane(w, view, "Demoralizing Shout")
        eq(pane.immuneNote:GetText(), "Immune: Fire Elemental, Rock Elemental, Storm Elemental, Water Elemental.")
        pane = Pane(w, view, "Sunder Armor")
        eq(pane.immuneNote:GetText(), "Immune: Fire Elemental, Rock Elemental and 2 more. Not immune: totems.")
        local head, lines = w:hover(pane.immuneArea)
        eq(head, "Immune to Sunder Armor")
        eq(#lines, 5, "the tooltip names all four, and then the totems")
        eq(lines[4], "Water Elemental")
        eq(lines[5], WHY_NOT_TOTEMS)
        w:unhover(pane.immuneArea)

        -- So does the count of the ones seen once, where that is short enough.
        pane = Pane(w, view, "Thunder Clap")
        eq(pane.immuneNote:GetText(), "Immune: Bat and 2 more. 3 others were seen immune once so far. Not immune: totems.")
        check(#pane.immuneNote:GetText() <= 86, "which two lines of the pane hold, also in a font a third wider")

        -- Where even that is too long, the list is told as it would be
        -- without the totems, and they are left to the tooltip.
        pane = Pane(w, view, "Rend")
        eq(pane.immuneNote:GetText(), "Immune: Fire Elemental, Rock Elemental. Seen immune once so far: Water Elemental.")
        head, lines = w:hover(pane.immuneArea)
        eq(head, "Immune to Rend")
        eq(#lines, 4)
        eq(lines[3], "Water Elemental (seen once so far)")
        eq(lines[4], WHY_NOT_TOTEMS)
        w:unhover(pane.immuneArea)
        eq(pane.forget:IsEnabled(), true)
        -- The same for a single name that is too long to share its lines.
        pane = Pane(w, view, "Mortal Strike")
        eq(pane.immuneNote:GetText(), "Immune: " .. long .. ".")
        head, lines = w:hover(pane.immuneArea)
        eq(#lines, 2)
        eq(lines[2], WHY_NOT_TOTEMS)
        w:unhover(pane.immuneArea)
        Clean(w)
    end)

test("settings, Immune: what the row says of totems is drawn at full size, also in letters a third wider", function()
    for _, wider in ipairs({ 1, 1.2, 1.35 }) do
        local what = "letters " .. wider .. " times as wide"
        local saved = Proven()
        local few = { ["*totems"] = { passes = true } }
        for i, name in ipairs({ "Bat", "Rat", "Cat" }) do
            few["#" .. (3200 + i)] = { seen = 2, name = name }
            few["#" .. (3300 + i)] = { seen = 1, name = string.format("Mist Walker %02d", i) }
        end
        saved.immune = { Rend = { ["*totems"] = { passes = true } }, ["Thunder Clap"] = few }
        local w = Bar({ fontWidth = wider, saved = saved }, REND, CLAP)
        local view = w:openSettings().view
        for skill, text in pairs({
            Rend = NOT_TOTEMS,
            ["Thunder Clap"] = "Immune: Bat and 2 more. 3 others were seen immune once so far. Not immune: totems.",
        }) do
            local note = Pane(w, view, skill).immuneNote
            eq(note:GetText(), text)
            eq(note.textScale or 1, 1, "\"" .. text .. "\" is drawn at full size, with " .. what)
            eq(note.fitLines, 2, "in its two lines")
            eq(note.maxLines, 2)
        end
        Clean(w)
    end
end)

--------------------------------------------------------------------------------
-- The settings panel: the offensive and the defensive skills, changed at once
--------------------------------------------------------------------------------

--- A party's bars for the two groups: four skills used on enemies, of which
--- Heroic Strike has no icon, and three used on yourself or on friends, of
--- which Shield Block is the caster's alone.
local function Grouped(options)
    return Party(options, SUNDER, REND, DEMO, HEROIC, RAGING, BLOCK, SHOUT)
end

-- In the order of the list: the skills with an icon by name, then the rest.
local OFFENSIVE = { "Demoralizing Shout", "Rend", "Sunder Armor", "Heroic Strike" }
local DEFENSIVE = { "Battle Shout", "Raging Shout", "Shield Block" }

--- Opens the Skills tab and picks one of the two groups, as a click on its
--- line does. Returns the pane for the group, and the group's line.
local function Group(w, view, key)
    if view.tab ~= "spells" then
        w:click(view.tabs.spells)
    end
    local line = view.spells.groups[key]
    w:click(line)
    eq(view.spells.group, key, "the group is picked")
    eq(line.selected, true, "and its line is marked")
    eq(view.groupPane:IsShown(), true, "the pane for a group shows")
    eq(view.pane:IsShown(), false, "in place of the pane for one skill")
    return view.groupPane, line
end

--- Whether a note is in the colour of a question that is waiting.
local function Waiting(note)
    return note.textColor[1] == 1 and math.abs(note.textColor[2] - 0.6) < 0.01
end

panel("Skills tab: two lines at the head of the list stand for the offensive and the defensive skills", function(options)
    local w, ns = Grouped(options)
    local view = w:openSettings().view
    w:click(view.tabs.spells)
    local list, pane, group = view.spells, view.pane, view.groupPane
    local offensive, defensive = list.groups.offensive, list.groups.defensive

    -- What a group is called, and how many skills a click on it changes.
    eq(offensive.title:GetText(), "All offensive skills")
    eq(offensive.status:GetText(), "Change all 4 at once")
    eq(offensive.count, 4)
    eq(defensive.title:GetText(), "All defensive skills")
    eq(defensive.status:GetText(), "Change all 3 at once")
    local title, says = Says(w, offensive)
    eq(title, "All offensive skills")
    eq(says, "Offensive skills are the ones you use on enemies. Click here to change a setting for all of them at once.",
        "which skills a group holds is said when the mouse is on its line")
    title, says = Says(w, defensive)
    eq(says, "Defensive skills are the ones you use on yourself or on friends. Click here to change a setting for all "
        .. "of them at once.")

    -- A group's picture is made of its skills' own: four of them as one square.
    eq(#list.items, 7)
    for i, id in ipairs({ DEMO, REND, SUNDER, HEROIC }) do
        eq(offensive.faces[i]:IsShown(), true)
        eq(offensive.faces[i].path, 130000 + id, "the offensive skills in the order of the list, picture " .. i)
    end
    for i, id in ipairs({ SHOUT, RAGING, BLOCK }) do
        eq(defensive.faces[i].path, 130000 + id, "the defensive skills, picture " .. i)
    end
    eq(defensive.faces[4]:IsShown(), false, "three skills make three pictures")

    -- To begin with a skill is picked, as before, and neither group.
    eq(list.group, nil)
    eq(offensive.selected, false)
    eq(defensive.selected, false)
    eq(pane:IsShown(), true)
    eq(group:IsShown(), false)
    eq(pane.name:GetText(), "Battle Shout")
    eq(pane.summary:GetText(), "Defensive: buff on you, 2 min", "the pane for a skill says which group it falls into")
    eq(list.rows[1].member, false, "no line is marked as part of a group")

    -- A click on a group's line shows the group in the pane.
    group = Group(w, view, "offensive")
    eq(group.title:GetText(), "All offensive skills")
    eq(group.summary:GetText(), "You use these 4 skills on enemies.")
    eq(defensive.selected, false)
    for i, row in ipairs(list.rows) do
        if row:IsShown() then
            local inGroup = false
            for _, name in ipairs(OFFENSIVE) do
                inGroup = inGroup or row.name:GetText() == name
            end
            eq(row.member, inGroup, "the lines of the group's skills are marked: " .. row.name:GetText())
            eq(row.bar:IsShown(), inGroup, "with a bar at their left edge")
            eq(row.selected, false, "and no skill is the one picked")
            eq(row.chosen:IsShown(), false)
            if inGroup then
                near(row.bar:GetAlpha(), 0.55, "a fainter bar than the one of a line that is picked")
            end
        end
    end
    for i, id in ipairs({ DEMO, REND, SUNDER, HEROIC }) do
        eq(group.faces[i]:IsShown(), true)
        eq(group.faces[i].path, 130000 + id, "the skills of the group by their own pictures, picture " .. i)
    end
    eq(group.faces[5]:IsShown(), false)
    eq(group.more:IsShown(), false, "nothing is left out")
    local head, lines = w:hover(group.strip)
    eq(head, "The 4 offensive skills")
    eq(#lines, 4, "the mouse on the pictures names every skill")
    for i, name in ipairs(OFFENSIVE) do
        eq(lines[i], name)
    end
    w:unhover(group.strip)
    eq(group.rest:GetText(), "How long an effect lasts, how high it stacks and which enemies are immune to it are "
        .. "different for every skill. Click a skill in the list to change those.",
        "what cannot be changed for a group is said, and where to change it")
    eq(group.reset:IsEnabled(), false, "nothing of yours to undo")
    eq(group.resetNote:GetText(), "You have not changed any of them.")
    eq(view.footer:GetText(), "7 skills are on your bars. 6 have an icon.", "the line at the bottom stays about all skills")

    -- A click on a skill goes back to that skill.
    w:click(list.rows[2])
    eq(list.group, nil)
    eq(offensive.selected, false)
    eq(group:IsShown(), false)
    eq(pane:IsShown(), true)
    eq(pane.name:GetText(), "Demoralizing Shout")
    eq(pane.summary:GetText(), "Offensive: debuff on all enemies, 45 s")
    eq(list.rows[2].selected, true)
    eq(list.rows[1].member, false)
    eq(list.rows[1].bar:IsShown(), false)

    -- The defensive skills: their effects go on you or on friends, so there is
    -- no choice between one enemy and all of them.
    group = Group(w, view, "defensive")
    eq(group.title:GetText(), "All defensive skills")
    eq(group.summary:GetText(), "You use these 3 skills on yourself or on friends.")
    eq(group.onRow:IsShown(), false, "no Affects row for the defensive skills")
    eq(group.showRow:IsShown(), true)
    eq(group.sharedRow:IsShown(), true)
    head, lines = w:hover(group.strip)
    eq(head, "The 3 defensive skills")
    for i, name in ipairs(DEFENSIVE) do
        eq(lines[i], name)
    end
    w:unhover(group.strip)
    group = Group(w, view, "offensive")
    eq(group.onRow:IsShown(), true, "the offensive skills have one")

    -- The group that is picked stays picked while the tab is away.
    w:click(view.tabs.display)
    w:click(view.tabs.spells)
    eq(list.group, "offensive")
    eq(group:IsShown(), true)
    eq(offensive.selected, true)
    eq(ns.db.spells and next(ns.db.spells), nil, "looking at a group changes nothing")
    Clean(w)
end)

panel("Skills tab: a group needs two skills to change at once", function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    w:click(view.tabs.spells)
    local list, pane, group = view.spells, view.pane, view.groupPane
    local offensive, defensive = list.groups.offensive, list.groups.defensive

    -- Rend and Heroic Strike are used on enemies, Battle Shout alone on friends.
    eq(offensive.status:GetText(), "Change both at once")
    eq(offensive.enabled, true)
    near(offensive:GetAlpha(), 1)
    eq(defensive.status:GetText(), "Only 1 is on your action bars")
    eq(defensive.enabled, false)
    near(defensive:GetAlpha(), 0.35, "a group of one is greyed out")
    eq(defensive.faces[1]:IsShown(), true)
    eq(defensive.faces[2]:IsShown(), false)
    w:click(defensive)
    eq(list.group, nil, "and a click on it does nothing")
    eq(group:IsShown(), false)
    eq(pane:IsShown(), true)

    group = Group(w, view, "offensive")
    eq(group.summary:GetText(), "You use these 2 skills on enemies.")
    eq(group.showNote:GetText(), "Both are on Auto, so the addon decides which of them get an icon.")

    -- A skill that is told to go on you changes sides.
    local rend = Pane(w, view, "Rend")
    w:click(rend.on.buttons.self)
    eq(ns.db.spells.Rend.kind, "buff")
    eq(rend.summary:GetText(), "Defensive: buff on you, 21 s")
    eq(defensive.status:GetText(), "Change both at once", "which makes two defensive skills")
    eq(defensive.enabled, true)
    eq(offensive.status:GetText(), "Only 1 is on your action bars")
    eq(offensive.enabled, false)
    group = Group(w, view, "defensive")
    local head, lines = w:hover(group.strip)
    eq(head, "The 2 defensive skills")
    eq(lines[1], "Battle Shout")
    eq(lines[2], "Rend")
    w:unhover(group.strip)

    -- A group that is picked and drops below two skills gives way to a skill.
    w:slash("debuff rend")
    eq(list.group, nil, "Rend went back to the enemies: the defensive group is one skill again")
    eq(group:IsShown(), false)
    eq(pane:IsShown(), true)
    eq(pane.name:GetText(), "Rend", "the skill that was picked before the group is shown again")
    group = Group(w, view, "offensive")
    w:click(group.show.buttons.always)
    w:addButton("ActionButton2", 2, nil) -- Heroic Strike is dragged off the bar
    w:advance(8)
    eq(list.group, nil, "one offensive skill is left")
    eq(group:IsShown(), false)
    eq(pane:IsShown(), true)
    eq(offensive.status:GetText(), "Only 1 is on your action bars")
    eq(view.footer:GetText(), "2 skills are on your bars. 2 have an icon and you have changed 1.")
    Clean(w)

    -- Bars with nothing to use on enemies at all.
    w = Bar(options, SHOUT, BLOCK)
    view = w:openSettings().view
    w:click(view.tabs.spells)
    offensive, defensive = view.spells.groups.offensive, view.spells.groups.defensive
    eq(offensive.status:GetText(), "None are on your action bars")
    eq(offensive.enabled, false)
    eq(offensive.faces[1]:IsShown(), false, "no skills, no pictures")
    eq(defensive.status:GetText(), "Change both at once")
    Clean(w)
end)

panel("Skills tab: one click changes whether every skill of a group has an icon", function(options)
    local w, ns = Grouped(options)
    local view = w:openSettings().view
    local group = Group(w, view, "offensive")
    local list = view.spells
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "Sunder Armor has an icon")
    eq(w:icon("ActionButton4"), nil, "Heroic Strike has none")

    local title, says = Says(w, group.showRow.label)
    eq(title, "Show an icon")
    eq(says, "Choose whether these skills get a status icon on their action buttons. With Auto the addon decides that "
        .. "for each of them.")
    eq(group.show.picked, "auto", "all four are on Auto")
    eq(group.showNote:GetText(), "All 4 are on Auto, so the addon decides which of them get an icon.")

    -- They all have the same, so a click changes them at once: a click on
    -- Auto afterwards is all it takes to go back.
    w:click(group.show.buttons.never)
    eq(view.confirm.frame:IsShown(), false, "nothing is asked")
    for _, name in ipairs(OFFENSIVE) do
        eq(ns.db.spells[name].track, false, name .. " is on Never")
    end
    for _, name in ipairs(DEFENSIVE) do
        eq(ns.db.spells[name], nil, name .. " is not of this group, and is left alone")
    end
    eq(group.show.picked, "never")
    eq(group.showNote:GetText(), "All 4 are on Never, so they have no icon.")
    eq(group.reset:IsEnabled(), true)
    eq(group.resetNote:GetText(), "You have changed 4 of these skills.")
    eq(view.footer:GetText(), "7 skills are on your bars. 3 have an icon and you have changed 4.")
    for _, row in ipairs(list.rows) do
        if row.member then
            eq(row.status:GetText(), "No icon", "the list follows: " .. row.name:GetText())
        end
    end
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "the icons are gone from the action buttons")
    eq(w:icon("ActionButton2"), nil)
    eq(w:icon("ActionButton3"), nil)
    eq(w:icon("ActionButton7"), "check", "Battle Shout keeps its own")

    w:click(group.show.buttons.auto)
    eq(next(ns.db.spells), nil, "back on Auto, nothing of yours is left behind")
    eq(group.show.picked, "auto")
    eq(group.reset:IsEnabled(), false)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")
    eq(w:icon("ActionButton4"), nil)

    w:click(group.show.buttons.always)
    for _, name in ipairs(OFFENSIVE) do
        eq(ns.db.spells[name].track, true, name .. " is on Always")
    end
    eq(group.showNote:GetText(), "All 4 are on Always, so each of them has an icon.")
    w:advance(0.5)
    eq(w:icon("ActionButton4"), "check", "Heroic Strike has an icon now")
    eq(view.footer:GetText(), "7 skills are on your bars. 7 have an icon and you have changed 4.")
    w:click(group.show.buttons.always)
    eq(view.confirm.frame:IsShown(), false, "a click on the choice they already have does nothing")

    -- What was changed for the group shows on each skill, and can be changed there.
    local heroic = Pane(w, view, "Heroic Strike")
    eq(heroic.show.picked, "always")
    eq(heroic.why:GetText(), "You chose Always, so it has an icon.")
    w:click(heroic.show.buttons.auto)
    group = Group(w, view, "offensive")
    eq(group.show.picked, nil, "one skill differs now, so no choice is marked for the group")
    eq(group.showNote:GetText(), "1 is on Auto and 3 on Always. Click a choice to set all 4.")

    -- The same from chat shows here at once.
    w:slash("ignore rend")
    eq(group.showNote:GetText(), "1 is on Auto, 2 on Always and 1 on Never. Click a choice to set all 4.")
    eq(w:drain() ~= "", true)
    Clean(w)
end)

panel("Skills tab: a change for a group asks first where its skills differ", function(options)
    local w, ns = Grouped(options)
    w:slash("track heroic strike")
    w:slash("ignore rend")
    w:drain()
    local view = w:openSettings().view
    local group = Group(w, view, "offensive")
    eq(group.show.picked, nil, "they differ, so no choice is marked")
    eq(group.same.show, nil)
    eq(group.showNote:GetText(), "2 are on Auto, 1 on Always and 1 on Never. Click a choice to set all 4.")
    eq(Waiting(group.showNote), false)

    -- A click would wipe out that Rend and Heroic Strike were set by hand, so it asks.
    w:click(group.show.buttons.never)
    eq(view.confirm.frame:IsShown(), true, "it asks first")
    eq(view.question:GetText(), "Set all 4 offensive skills to Never?")
    eq(Words(view.confirm.yes), "Change", "the button says what a yes does")
    eq(view.footer:IsShown(), false, "the question takes the place of the line at the bottom")
    eq(ns.db.spells["Sunder Armor"], nil, "and nothing has changed yet")
    eq(ns.db.spells["Heroic Strike"].track, true)
    eq(group.show.picked, nil)
    eq(group.showNote:GetText(), "These skills differ. Answer the question at the bottom to change all 4.",
        "the row says where to look")
    eq(Waiting(group.showNote), true, "in the colour of something that is waiting")

    w:click(view.confirm.no)
    eq(view.confirm.frame:IsShown(), false)
    eq(view.footer:IsShown(), true)
    eq(ns.db.spells["Sunder Armor"], nil, "Cancel leaves every skill as it was")
    eq(ns.db.spells["Heroic Strike"].track, true)
    eq(ns.db.spells.Rend.track, false)
    eq(group.showNote:GetText(), "2 are on Auto, 1 on Always and 1 on Never. Click a choice to set all 4.")
    eq(Waiting(group.showNote), false)

    w:click(group.show.buttons.never)
    w:click(view.confirm.yes)
    eq(view.confirm.frame:IsShown(), false)
    for _, name in ipairs(OFFENSIVE) do
        eq(ns.db.spells[name].track, false, name .. " is on Never")
    end
    eq(group.show.picked, "never")
    eq(group.showNote:GetText(), "All 4 are on Never, so they have no icon.")
    w:click(group.show.buttons.auto)
    eq(view.confirm.frame:IsShown(), false, "now that they are the same, the next click needs no question")
    eq(next(ns.db.spells), nil)

    -- Who the icons check: Demoralizing Shout hits every enemy, the others one.
    local title, says = Says(w, group.onRow.label)
    eq(title, "Affects")
    eq(says, "Choose whether the icons of these skills check the enemy you have targeted or every enemy in the fight.")
    eq(group.on.buttons.self, nil, "a group of skills used on enemies cannot be told to go on you")
    eq(group.on.picked, nil)
    eq(group.onNote:GetText(), "3 are on Your target and 1 on All enemies. Click a choice to set all 4.")
    w:click(group.on.buttons.all)
    eq(view.question:GetText(), "Check all 4 offensive skills on every enemy?")
    eq(group.onNote:GetText(), "These skills differ. Answer the question at the bottom to change all 4.")
    eq(group.showNote:GetText(), "All 4 are on Auto, so the addon decides which of them get an icon.",
        "the other rows say what they said")
    w:click(view.confirm.yes)
    for _, name in ipairs(OFFENSIVE) do
        local choice = ns.db.spells[name]
        if name == "Demoralizing Shout" then
            eq(choice, nil, "Demoralizing Shout was on every enemy by itself, so nothing is kept for it")
        else
            eq(choice.aoe, true, name .. " is checked on every enemy")
            eq(choice.track, nil, name .. ": which does not decide whether it has an icon")
        end
    end
    eq(group.on.picked, "all")
    eq(group.onNote:GetText(), "For all 4, the icon checks every enemy in the fight.")
    w:click(group.on.buttons.target)
    eq(view.confirm.frame:IsShown(), false)
    for _, name in ipairs(OFFENSIVE) do
        local choice = ns.db.spells[name]
        if name == "Demoralizing Shout" then
            eq(choice.aoe, false, "Demoralizing Shout is checked on your target, which is a change of yours")
        else
            eq(choice, nil, name .. " is back on your target, as the addon has it")
        end
    end
    eq(group.onNote:GetText(), "For all 4, the icon checks the enemy you have targeted.")
    local sunder = Pane(w, view, "Demoralizing Shout")
    eq(sunder.on.picked, "target", "each skill shows what the group was given")
    eq(sunder.summary:GetText(), "Offensive: debuff on your target, 45 s")

    -- A question is about the group it was asked of: it goes away with it.
    w:click(sunder.on.buttons.all)
    eq(next(ns.db.spells), nil, "which is where the addon had it: no skill is changed any more")
    group = Group(w, view, "offensive")
    w:click(group.on.buttons.all)
    eq(view.confirm.frame:IsShown(), true)
    Pane(w, view, "Rend")
    eq(view.confirm.frame:IsShown(), false, "picking a skill puts the question away")
    eq(ns.db.spells.Rend, nil, "and nothing was changed")
    group = Group(w, view, "offensive")
    eq(Waiting(group.onNote), false, "nor is it waiting when the group is picked again")
    w:click(group.on.buttons.all)
    w:click(view.spells.groups.defensive)
    eq(view.confirm.frame:IsShown(), false, "so does picking the other group")
    group = Group(w, view, "offensive")
    w:click(group.on.buttons.all)
    w:click(view.tabs.display)
    w:click(view.tabs.spells)
    eq(view.confirm.frame:IsShown(), false, "and leaving the tab")
    eq(Waiting(group.onNote), false)
    eq(ns.db.spells.Rend, nil)

    -- A click on a row whose skills are the same answers for the question that was up.
    w:click(group.on.buttons.all)
    eq(view.confirm.frame:IsShown(), true)
    w:click(group.show.buttons.always)
    eq(view.confirm.frame:IsShown(), false, "the question about the other row is put away")
    eq(ns.db.spells.Rend.track, true, "and the click did what it says")
    eq(ns.db.spells.Rend.aoe, nil, "without what the question was about")
    eq(Waiting(group.onNote), false)

    -- Defaults asks a question of its own in the same place: the row stops waiting for its answer.
    w:click(group.on.buttons.all)
    eq(Waiting(group.onNote), true)
    w:click(view.defaults)
    eq(view.question:GetText(), "Undo every change you made to your skills?")
    eq(Waiting(group.onNote), false, "the question at the bottom is no longer this row's")
    eq(group.onNote:GetText(), "3 are on Your target and 1 on All enemies. Click a choice to set all 4.")
    w:click(view.confirm.no)
    eq(ns.db.spells.Rend.aoe, nil, "and Cancel there leaves everything alone")

    -- The question was about four skills. When one of them changes sides, it is put away.
    w:click(group.on.buttons.all)
    eq(view.question:GetText(), "Check all 4 offensive skills on every enemy?")
    w:slash("buff rend")
    eq(view.confirm.frame:IsShown(), false, "the group it was asked about is no longer the same")
    eq(view.footer:IsShown(), true)
    eq(group.summary:GetText(), "You use these 3 skills on enemies.")
    eq(ns.db.spells["Sunder Armor"].aoe, nil, "and nothing was changed")
    eq(Waiting(group.onNote), false)
    w:drain()
    eq(w:drain(), "", "the panel says nothing of all this in chat")
    Clean(w)
end)

panel("Skills tab: whether other players' effects count, for a whole group", function(options)
    local w, ns, boar = Grouped(options)
    local view = w:openSettings().view
    local group = Group(w, view, "offensive")

    -- Sunder Armor and Demoralizing Shout are on an enemy once, whoever cast
    -- them, and nothing in Heroic Strike's tooltip says otherwise of it. Rend
    -- is a bleed: its caster's own.
    local title, says = Says(w, group.sharedRow.label)
    eq(title, "Other players")
    eq(says, "Choose whether the icons of these skills take notice when another player has put the same effect on your "
        .. "target.")
    eq(#group.sharable, 4, "another player can put any of the four on an enemy")
    eq(group.shared.picked, nil)
    eq(group.sharedNote:GetText(), "3 are on Count theirs and 1 on Ignore theirs. Click a choice to set all 4.")

    -- Another warrior's Sunder Armor is on the boar, in full.
    for _ = 1, 5 do
        w:applyAura(boar, "Sunder Armor", 30, false, nil, nil, { shared = true, stacks = 5 })
    end
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "theirs counts: five of five")

    w:click(group.shared.buttons.mine)
    eq(view.question:GetText(), "Ignore other players' effects for all 4 skills?")
    eq(Words(view.confirm.yes), "Change")
    eq(group.sharedNote:GetText(), "These skills differ. Answer the question at the bottom to change all 4.")
    eq(ns.db.spells["Sunder Armor"], nil, "nothing has changed yet")
    w:click(view.confirm.yes)
    eq(ns.db.spells["Sunder Armor"].shared, false, "the same as /se mine for each of them")
    eq(ns.db.spells["Demoralizing Shout"].shared, false)
    eq(ns.db.spells["Heroic Strike"].shared, false)
    eq(ns.db.spells.Rend, nil, "a skill that was like that anyway carries no choice of yours")
    eq(group.shared.picked, "mine")
    eq(group.sharedNote:GetText(), "For all 4, the icon only looks for your own effect.")
    eq(group.resetNote:GetText(), "You have changed 3 of these skills.")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "their Sunder Armor stops counting at once")

    w:click(group.shared.buttons.anyone)
    eq(view.confirm.frame:IsShown(), false, "they were the same, so nothing is asked")
    eq(ns.db.spells["Sunder Armor"], nil, "back to what the addon made of Sunder Armor")
    eq(ns.db.spells["Demoralizing Shout"], nil)
    eq(ns.db.spells["Heroic Strike"], nil)
    eq(ns.db.spells.Rend.shared, true, "and a choice of yours for the one it would not have counted")
    eq(group.shared.picked, "anyone")
    eq(group.resetNote:GetText(), "You have changed 1 of these skills.")
    eq(group.sharedNote:GetText(), "For all 4, another player's effect is treated like your own.")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "their Sunder Armor counts again")
    w:applyAura(boar, "Rend", 21, false)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross", "and now their Rend does too")
    w:click(group.reset)
    w:click(view.confirm.yes)
    eq(next(ns.db.spells), nil)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check", "undone, their Rend is theirs again")

    -- Of the defensive skills, Shield Block only ever goes on its caster: no
    -- other player's can reach you, so the row is about the two shouts.
    group = Group(w, view, "defensive")
    eq(#group.members, 3)
    eq(#group.sharable, 2, "the two shouts")
    eq(group.shared.enabled, true)
    eq(group.shared.picked, "anyone", "one shout is on you once, whichever warrior shouted")
    eq(group.sharedNote:GetText(), "For both, another player's effect is treated like your own. The other one can only "
        .. "be cast on yourself.", "the skill that is left out is accounted for")
    w:click(group.shared.buttons.mine)
    eq(view.confirm.frame:IsShown(), false)
    eq(ns.db.spells["Raging Shout"].shared, false)
    eq(ns.db.spells["Battle Shout"].shared, false)
    eq(ns.db.spells["Shield Block"], nil, "Shield Block is left out of it")
    eq(group.sharedNote:GetText(), "For both, the icon only looks for your own effect. The other one can only be cast "
        .. "on yourself.")
    eq(group.resetNote:GetText(), "You have changed 2 of these skills.")
    w:slash("anyone raging shout")
    w:drain()
    eq(group.shared.picked, nil)
    eq(group.sharedNote:GetText(), "1 is on Count theirs and 1 on Ignore theirs. Click a choice to set both. The other "
        .. "one can only be cast on yourself.")
    w:click(group.shared.buttons.anyone)
    eq(view.question:GetText(), "Count other players' effects for both skills?")
    w:click(view.confirm.yes)
    eq(ns.db.spells["Battle Shout"], nil)
    Clean(w)

    -- Skills that are all the caster's alone leave nothing to choose.
    w, ns = Bar(options, BLOCK, FRENZY, WARD)
    view = w:openSettings().view
    group = Group(w, view, "defensive")
    eq(#group.sharable, 0)
    eq(group.shared.enabled, false)
    eq(group.shared.picked, nil)
    near(group.shared.frame:GetAlpha(), 0.35, "the two buttons are greyed out")
    eq(group.sharedNote:GetText(), "No other player can put these effects on you, so there is nothing to choose here.")
    w:click(group.shared.buttons.anyone)
    eq(next(ns.db.spells), nil, "and a click on them does nothing")
    Clean(w)

    -- One skill that another player's effect can reach is named.
    w, ns = Bar(options, BLOCK, FRENZY, SHOUT)
    view = w:openSettings().view
    group = Group(w, view, "defensive")
    eq(#group.sharable, 1)
    eq(group.sharedNote:GetText(), "For Battle Shout, another player's effect is treated like your own. The other 2 can "
        .. "only be cast on yourself.")
    w:click(group.shared.buttons.mine)
    eq(ns.db.spells["Battle Shout"].shared, false)
    eq(ns.db.spells["Shield Block"], nil)
    eq(group.sharedNote:GetText(), "For Battle Shout, the icon only looks for your own effect. The other 2 can only be "
        .. "cast on yourself.")
    Clean(w)
end)

panel("Skills tab: Reset these skills asks first, and undoes your changes to one group", function(options)
    local w, ns = Grouped(options)
    w:cast(REND)
    w:advance(2)
    check(next(ns.db.learned) ~= nil, "the addon has learned something in play")
    w:slash("track heroic strike")
    w:slash("duration rend 30")
    w:slash("ignore battle shout")
    w:drain()
    local view = w:openSettings().view
    local group = Group(w, view, "offensive")
    eq(group.reset:IsEnabled(), true)
    eq(Words(group.reset), "Reset these skills")
    eq(group.resetNote:GetText(), "You have changed 2 of these skills.")
    local title, says = Says(w, group.reset)
    eq(title, "Reset these skills")
    eq(says, "Undoes every change you made to the skills of this group, so that the addon decides everything about "
        .. "them again. What the addon has learned about them in your fights is kept. You are asked to confirm first.")
    local learned = ns.db.learned.Rend

    w:click(group.reset)
    eq(view.confirm.frame:IsShown(), true, "it asks first")
    eq(view.question:GetText(), "Undo your changes to all 4 offensive skills?")
    eq(Words(view.confirm.yes), "Reset")
    eq(group.resetNote:GetText(), "Answer the question below.")
    eq(Waiting(group.resetNote), true)
    eq(ns.db.spells.Rend.duration, 30, "and has changed nothing yet")
    w:click(view.confirm.no)
    eq(view.confirm.frame:IsShown(), false)
    eq(ns.db.spells.Rend.duration, 30, "Cancel leaves everything alone")
    eq(group.resetNote:GetText(), "You have changed 2 of these skills.")
    eq(Waiting(group.resetNote), false)

    w:click(group.reset)
    w:click(view.confirm.yes)
    eq(ns.db.spells.Rend, nil, "your changes to the offensive skills are gone")
    eq(ns.db.spells["Heroic Strike"], nil)
    eq(ns.db.spells["Battle Shout"].track, false, "the defensive skills keep theirs")
    eq(ns.db.learned.Rend, learned, "and so does the addon what it learned in play")
    eq(group.reset:IsEnabled(), false)
    eq(group.resetNote:GetText(), "You have not changed any of them.")
    eq(view.footer:GetText(), "7 skills are on your bars. 5 have an icon and you have changed 1.")
    w:click(group.reset)
    eq(view.confirm.frame:IsShown(), false, "with nothing to undo the button does nothing")

    -- Defaults still goes further: every skill, of either group.
    w:click(view.defaults)
    eq(view.question:GetText(), "Undo every change you made to your skills?")
    w:click(view.confirm.yes)
    eq(next(ns.db.spells), nil)
    eq(view.spells.group, "offensive", "the group stays picked")
    Clean(w)
end)

test("settings: the pane for a group keeps its rows clear of each other, however many skills it holds", function()
    for _, wider in ipairs({ 1, 1.35, 2 }) do
        for _, count in ipairs({ 2, 12, 13, 30 }) do
            local what = count .. " skills, letters " .. wider .. " times as wide"
            local w = World({ fontWidth = wider })
            for i = 1, count do
                w:addSpell(600 + i, {
                    name = string.format("Hex %02d", i), harmful = true,
                    description = "Hexes the target for 10 sec.", effect = { duration = 10 },
                })
                local name = i <= 12 and ("ActionButton" .. i) or (i <= 24 and ("MultiBarBottomLeftButton" .. (i - 12))
                    or ("MultiBarBottomRightButton" .. (i - 24)))
                w:addButton(name, i, 600 + i)
            end
            w:load()
            local view = w:openSettings().view
            local group = Group(w, view, "offensive")
            eq(#group.members, count, what)

            -- The pictures: twelve to a line, two lines at most, and how many more.
            local places = #group.faces
            eq(places, 24)
            local shown = 0
            for i = 1, places do
                if group.faces[i]:IsShown() then
                    shown = shown + 1
                    local face = group.faces[i]
                    check(face.point[4] + face.width <= group.width + 0.01, "a picture ends inside the pane, " .. what)
                end
            end
            eq(shown, count > places and places - 1 or count, "pictures shown, " .. what)
            eq(group.more:IsShown(), count > places)
            if count > places then
                eq(group.more:GetText(), "+" .. (count - places + 1), "the last place says how many it leaves out")
            end
            local lines = count > 12 and 2 or 1
            eq(group.strip.height, lines * 24 + (lines - 1) * 4, "the pictures take " .. lines .. " lines, " .. what)

            -- Under them the rows, each with its sentence, and under those what
            -- a group cannot change; all of it above the button at the bottom.
            local names = group.showRow.label.label.fitRoom
            local under = group.strip.point[5] - group.strip.height
            for _, part in ipairs({ { "Show an icon", group.showRow, 2 }, { "Affects", group.onRow, 2 },
                { "Other players", group.sharedRow, 3 } }) do
                local name, row, noteLines = part[1], part[2], part[3]
                eq(row:IsShown(), true, name)
                check(row.point[5] <= under - 8, name .. " starts under what is above it, " .. what)
                check(row.label.label:GetStringWidth() <= names + 0.5, name .. ": what the row is called keeps to its room")
                check(row.buttons.frame.point[4] >= names + 8, name .. ": the buttons start clear of it")
                check(row.buttons.frame.point[4] + row.buttons.width <= group.width + 0.01, name .. ": and end inside the pane")
                check(row.note.point[5] <= -22, name .. ": the sentence is under the buttons")
                check(row.note.fitRoom <= group.width + 0.01, name .. ": and no wider than the pane")
                eq(row.note.fitLines, noteLines)
                under = row.point[5] + row.note.point[5] - noteLines * 13
            end
            check(group.rest.point[5] <= under - 8, "what a group cannot change comes last, " .. what)
            local button = -group.height + 4 + group.reset.height
            check(group.rest.point[5] - 4 * 13 >= button + 2, "and ends above the button at the bottom, " .. what)
            check(group.resetNote.fitRoom + 8 <= group.width - group.reset.width, "the words at the button's left end before it")
            Clean(w)
        end
    end
end)

test("settings: a change for a group reaches every one of its skills, also the ones scrolled out of sight", function()
    local w = World()
    for i = 1, 20 do
        w:addSpell(500 + i, {
            name = string.format("Curse %02d", i), harmful = true,
            description = "Curses the target for 10 sec.", effect = { duration = 10 },
        })
        local name = i <= 12 and ("ActionButton" .. i) or ("MultiBarBottomLeftButton" .. (i - 12))
        w:addButton(name, i, 500 + i)
    end
    w:addButton("MultiBarBottomLeftButton9", 21, SHOUT)
    w:addButton("MultiBarBottomLeftButton10", 22, RAGING)
    local ns = w:load()
    local view = w:openSettings().view
    local group, line = Group(w, view, "offensive")
    eq(line.status:GetText(), "Change all 20 at once")
    eq(#view.spells.rows, 10, "ten of the twenty are in sight")
    eq(group.summary:GetText(), "You use these 20 skills on enemies.")
    w:click(group.show.buttons.never)
    for i = 1, 20 do
        eq(ns.db.spells[string.format("Curse %02d", i)].track, false, "curse " .. i)
    end
    eq(ns.db.spells["Battle Shout"], nil)
    eq(group.showNote:GetText(), "All 20 are on Never, so they have no icon.")
    eq(view.footer:GetText(), "22 skills are on your bars. 2 have an icon and you have changed 20. Scroll for more.")

    -- The list still scrolls under the two groups, and the group stays picked.
    w:wheel(view.pages.spells, -1)
    eq(view.spells.group, "offensive")
    eq(group:IsShown(), true)
    eq(view.spells.rows[1].member, true)
    w:click(group.show.buttons.auto)
    eq(next(ns.db.spells), nil)
    Clean(w)
end)

panel("Skills tab: a long list scrolls, and the pane stays", function(options)
    local w = World(options)
    for i = 1, 20 do
        w:addSpell(500 + i, {
            name = string.format("Curse %02d", i), harmful = true,
            description = "Curses the target for 10 sec.", effect = { duration = 10 },
        })
        local name = i <= 12 and ("ActionButton" .. i) or ("MultiBarBottomLeftButton" .. (i - 12))
        w:addButton(name, i, 500 + i)
    end
    w:load()
    local view = w:openSettings().view
    w:click(view.tabs.spells)
    local list, page, pane = view.spells, view.pages.spells, view.pane
    eq(#list.items, 20)
    local shown = #list.rows
    eq(shown, 10, "ten skills at a time, under the two lines for the groups")
    eq(list.rows[1].name:GetText(), "Curse 01")
    eq(list.rows[shown].name:GetText(), string.format("Curse %02d", shown), "as many at a time as fit the page")
    eq(list.bar:IsShown(), true, "with a scroll bar once they do not all fit")
    eq(view.footer:GetText(), "20 skills are on your bars. 20 have an icon. Scroll for more.")
    eq(list.groups.offensive.status:GetText(), "Change all 20 at once")
    eq(pane.name:GetText(), "Curse 01", "the first is picked")

    w:wheel(page, -1)
    eq(list.rows[1].name:GetText(), "Curse 04", "the wheel moves three lines")
    eq(list.bar:GetValue(), 3, "and the bar with it")
    eq(list.groups.offensive:IsShown(), true, "the two groups stay at the head of the list while the skills scroll")
    eq(list.groups.defensive:IsShown(), true)
    eq(pane.name:GetText(), "Curse 01", "the pane keeps the spell that is picked, though its line scrolled away")
    eq(list.rows[1].selected, false)
    w:wheel(page, -1)
    w:wheel(page, -1)
    w:wheel(page, -1)
    eq(list.rows[shown].name:GetText(), "Curse 20", "it stops at the end")
    eq(list.rows[1].name:GetText(), string.format("Curse %02d", 21 - shown))
    w:wheel(page, 1)
    eq(list.rows[1].name:GetText(), string.format("Curse %02d", 18 - shown))
    w:slide(list.bar, 0)
    eq(list.rows[1].name:GetText(), "Curse 01", "dragging the bar works too")
    eq(list.rows[1].selected, true)

    -- What is being typed in the pane is not lost to the wheel.
    pane.lasts:SetFocus()
    w:wheel(page, -1)
    eq(pane.lasts:HasFocus(), true, "the pane stays as it is while the list scrolls")
    eq(pane.lasts:GetText(), "10")
    w:escape(pane.lasts)

    w:click(list.rows[2])
    eq(pane.name:GetText(), "Curse 05", "a click lands on the spell the line shows now")
    w:click(pane.show.buttons.never)
    eq(w.ns.db.spells["Curse 05"].track, false)

    -- Opened again, the list comes up with the spell that is picked in sight.
    view.Select("Curse 19")
    w:click(view.tabs.display)
    w:click(view.tabs.spells)
    eq(pane.name:GetText(), "Curse 19")
    local seen = false
    for _, row in ipairs(list.rows) do
        seen = seen or (row.selected == true and row.name:GetText() == "Curse 19")
    end
    check(seen, "the spell that is picked is on screen when the tab opens")
    Clean(w)
end)

test("settings: the Skills tab keeps up with what the addon learns, without a click", function()
    local w = World({ combatAuras = "ids" })
    w:addButton("ActionButton1", 1, STOMP)
    local ns = w:load()
    local mobs = {}
    for i = 1, 2 do
        mobs[i] = w:addMob("Kobold " .. i)
        w:showPlate(mobs[i])
        mobs[i].engaged = true
    end
    w:target(mobs[1])
    w:enterCombat()
    w:applyAura(mobs[1], "Deep Wounds", 600)
    w:slash("options spells")
    local view = w.env.StatusEfficiencyOptions.view
    local row, pane = view.spells.rows[1], view.pane
    w:advance(0.5)
    eq(row.name:GetText(), "Ground Stomp")
    eq(row.status:GetText(), "No icon")
    eq(pane.name:GetText(), "Ground Stomp")
    eq(pane.why:GetText(), "It has no icon because it does not seem to leave a buff or a debuff behind.")
    eq(pane.on.enabled, false)

    for _ = 1, 6 do
        w:cast(STOMP)
        w:advance(8)
    end
    eq(ns.db.learned["Ground Stomp"].hits, 6)
    eq(pane.why:GetText(), "It has an icon because 6 of your 6 casts left an effect behind.",
        "what was learned shows up by itself")
    eq(pane.on.picked, "all", "judged on every enemy in the fight, as the area spell it turned out to be")
    eq(pane.show.picked, "auto")
    check(row.status:GetText():find("^Debuff on all enemies, "), "and the line in the list says so too: " .. row.status:GetText())
    eq(view.footer:GetText(), "1 skill is on your bars. 1 has an icon.")
    local title, lines = w:hover(pane.whyArea)
    eq(title, "Ground Stomp")
    eq(lines[1], "It has an icon because 6 of your 6 casts left an effect behind. Choose Never if you do not want an icon "
        .. "on it.")
    w:unhover(pane.whyArea)
    Clean(w)
end)

test("settings: the line at the bottom of the Skills tab counts in whole sentences", function()
    local w = Bar(nil, HEROIC)
    local view = w:openSettings().view
    w:click(view.tabs.spells)
    eq(view.footer:GetText(), "1 skill is on your bars. None has an icon.")
    w:click(view.pane.show.buttons.always)
    eq(view.footer:GetText(), "1 skill is on your bars. 1 has an icon and you have changed 1.")
    Clean(w)
end)

test("settings: with no spells on the bars the Skills tab says so", function()
    local w, ns = World()
    ns = w:load()
    local view = w:openSettings().view
    w:click(view.tabs.spells)
    eq(view.spells.empty:IsShown(), true)
    eq(view.spells.empty:GetText(), "The addon has not found any skills on your action bars yet.")
    eq(view.spells.rows[1]:IsShown(), false)
    eq(view.spells.groups.offensive:IsShown(), false, "no lines for groups of nothing either")
    eq(view.spells.groups.defensive:IsShown(), false)
    eq(view.pane:IsShown(), false, "and there is no pane without a spell to show")
    eq(view.groupPane:IsShown(), false)
    eq(view.footer:GetText(), "")
    w:click(view.defaults)
    w:click(view.confirm.yes)
    eq(next(ns.db.spells), nil, "Defaults has nothing to forget, and does no harm")
    Clean(w)
end)

-- A client that makes no typing box. None is known to be like that, but the
-- panel is built to do without one: each figure then stands there as plain
-- words, and the sentence with it names the chat command that changes it, in
-- the words that command takes.
panel("without typing boxes the panel shows each figure in words and names the chat command", function(options)
    options.noEditBox = true
    options.missingTextures = { [424242] = true }
    options.saved = Proven()
    local w, ns = Bar(options, SUNDER, REND, HEROIC)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    local view = w:openSettings().view

    -- The Icons tab: a picture of your own, by the word /se icon calls each result.
    w:click(view.tabs.icons)
    local editor = view.editor
    eq(view.input, nil, "there is no box to type a picture into")
    eq(editor.note.point[4], 0, "so the line under the icons starts at the left")
    eq(editor.note.fitRoom, editor.width, "and has the whole width")
    for index, word in ipairs({ "green", "yellow", "red" }) do
        local state = ns.Icons.STATES[index]
        eq(state.word, word, "result " .. index .. " goes by the colour of its usual icon")
        eq(ns.Icons.StateFor(state.word), state.key, "which is a word /se icon takes for it")
        w:click(view.results[state.key])
        w:click(view.tiles.custom)
        eq(editor:IsShown(), true, "the tile still opens the line that explains it")
        eq(editor.note:GetText(), "To use a picture of your own, type /se icon " .. word .. " <file ID or path> in chat.",
            "which names the result as the command does")
    end
    check(Answer(w, "icon"):find("green, yellow or red", 1, true), "the command names the three the same way")

    -- Typed as the sentence says, it works, and the sentence then says how to undo it.
    w:click(view.results.none)
    Replies(w, "icon green 136243", "\"Worth casting\" now shows your own picture, 136243.")
    eq(ns.db.custom.none, 136243)
    eq(editor:IsShown(), true, "the line stays while the result uses a picture of your own")
    eq(editor.note:GetText(), "This picture is in use. To go back to the usual icon, type /se icon green default in chat.")
    Answer(w, "icon green 424242")
    eq(editor.note:GetText(), "The game has no picture with that ID or path, so no icon is shown. To go back to the usual "
        .. "icon, type /se icon green default in chat.", "a picture the game does not have is pointed out")
    Answer(w, "icon green default")
    eq(ns.db.icons.none, nil, "and the command it names puts the usual icon back")

    -- The Skills tab: how long an effect lasts and how high it stacks.
    local pane = Pane(w, view, "Sunder Armor")
    eq(pane.lasts, nil, "no box for how long the effect lasts")
    eq(pane.stacks, nil, "and none for its stacks")
    eq(pane.lastsPlain:GetText(), "30 s", "the figure is there to read all the same")
    eq(pane.lastsNote:GetText(), "To change it, type /se duration Sunder Armor <seconds>.")
    eq(pane.stacksPlain:GetText(), "5")
    eq(pane.stacksNote:GetText(), "To change it, type /se stacks Sunder Armor <number>.")
    -- Each figure stands where its box would: beside the row's name, above the sentence, inside the pane.
    local names = pane.showArea.label.fitRoom
    for _, row in ipairs({ { pane.lastsPlain, pane.lastsNote }, { pane.stacksPlain, pane.stacksNote } }) do
        local figure, sentence = row[1], row[2]
        check(figure.point[4] >= names + 8, "the figure starts clear of the row's name")
        check(figure.point[4] + figure.fitRoom <= pane.width + 0.01, "and its room ends inside the pane")
        check(sentence.point[5] <= figure.point[5] - 13, "its sentence stands under it")
    end
    check(pane.stacksPlain.point[5] <= pane.lastsNote.point[5] - 13, "and the second row under the first row's sentence")
    Answer(w, "duration Sunder Armor 45")
    eq(pane.lastsPlain:GetText(), "45 s", "typed as the sentence says, the figure follows")
    Answer(w, "stacks Sunder Armor 3")
    eq(pane.stacksPlain:GetText(), "3")

    -- There is no box to empty, so each row's tooltip says what else its command takes. It does.
    local title, says = Says(w, pane.lastsLabel)
    eq(title, "Lasts")
    eq(says, "This is how long the skill's effect lasts. The game hides the time left on an effect during a fight, so "
        .. "the addon counts down from this number. The chat command below changes it. Type auto in place of the "
        .. "seconds to let the addon work it out again.", "the tooltip does not speak of a box that is not there")
    title, says = Says(w, pane.stacksLabel)
    eq(title, "Stacks up to")
    eq(says, "This is the most stacks the skill's effect can have. The icon shows the skill as worth casting until all "
        .. "of them are there. The chat command below changes it. Type 1 for the number if the effect does not stack, "
        .. "or auto to let the addon work it out again.")
    Answer(w, "duration Sunder Armor auto")
    eq(pane.lastsPlain:GetText(), "30 s", "auto hands the length back to the addon")
    Answer(w, "stacks Sunder Armor 1")
    eq(pane.stacksPlain:GetText(), "1", "1 says that the effect does not stack")
    Answer(w, "stacks Sunder Armor auto")
    eq(pane.stacksPlain:GetText(), "5", "and auto hands the stacks back as well")

    Pane(w, view, "Rend")
    eq(pane.lastsPlain:GetText(), "21 s")
    eq(pane.stacksPlain:GetText(), "1", "an effect that does not stack goes on once")
    eq(pane.stacksNote:GetText(), "To change it, type /se stacks Rend <number>.")

    Pane(w, view, "Heroic Strike")
    eq(pane.lastsPlain:GetText(), "", "a skill without an icon has no figures to show")
    eq(pane.stacksPlain:GetText(), "")
    eq(pane.lastsNote:GetText(), "")
    eq(pane.stacksNote:GetText(), "")
    w:closeSettings()
    Clean(w)
end)

test("settings: without typing boxes every sentence keeps to its room, and none is cut short in wider letters", function()
    -- The sentences that stand in for a box hold a chat command with the
    -- skill's name in it, so they are the longest of their rows. In the
    -- standard font nothing has to give for them. In wider letters such a
    -- sentence may be drawn smaller, as any label may, and is never cut.
    for _, wider in ipairs({ 1, 1.35 }) do
        local what = "letters " .. wider .. " times as wide"
        local w = Bar({ noEditBox = true, fontWidth = wider, missingTextures = { [424242] = true } }, SUNDER, REND, DEMO)
        local view = w:openSettings().view
        w:click(view.tabs.icons)
        w:click(view.results.some)
        w:slash("icon yellow 424242") -- the longest of the three sentences under the icons
        w:drain()
        check(view.editor.note:GetText():find("type /se icon yellow default in chat", 1, true), view.editor.note:GetText())
        for _, name in ipairs({ "Sunder Armor", "Rend", "Demoralizing Shout" }) do
            local pane = Pane(w, view, name)
            check(pane.lastsNote:GetText():find("/se duration " .. name, 1, true), pane.lastsNote:GetText())
            local smaller, which = Fits(w, what .. ", " .. name)
            if wider == 1 then
                eq(smaller, 0, "labels that had to shrink in the standard font: " .. which)
            end
            for _, label in ipairs(Labels(w)) do
                check(not label.fitCut, "\"" .. tostring(label.text) .. "\" is whole, with " .. what)
            end
        end
        Clean(w)
    end
end)

panel("with the icons turned off the panel still reads the bars", function(options)
    local w = World(options)
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, HEROIC)
    local ns = w:load({ enabled = false })
    w:advance(3)
    eq(#ns.BarSpells(), 0, "switched off and with the panel shut, the addon reads nothing")

    local view = w:openSettings().view
    eq(view.previews.none.face.path, QUESTION, "nothing has been read yet")
    w:advance(1)
    eq(view.previews.none.face.path, 130000 + REND, "the pretend buttons get their pictures a moment after it opens")
    eq(view.enable.ticked, false)
    eq(view.off:GetText(), "The icons are turned off.")
    w:click(view.tabs.spells)
    eq(view.spells.rows[1].name:GetText(), "Rend", "and the Skills tab has its list")
    eq(view.spells.rows[2].name:GetText(), "Heroic Strike")
    eq(view.pane.name:GetText(), "Rend")
    eq(view.spells.empty:IsShown(), false)
    eq(w:icon("ActionButton1"), nil, "still no icons on the bars")

    w:addButton("ActionButton3", 3, SHOUT)
    w:advance(6)
    eq(view.footer:GetText(), "3 skills are on your bars. 2 have an icon.",
        "a spell put on the bars while the panel is open joins the list")

    w:closeSettings()
    w:addButton("ActionButton4", 4, MORTAL)
    w:advance(8)
    eq(#ns.BarSpells(), 3, "shut again, the addon goes back to reading nothing")
    eq(w:icon("ActionButton1"), nil)
    Clean(w)
end)

test("settings: a skill's own picture is shown wherever the panel points at the skill", function()
    local w, ns = Simple()
    local view = w:openSettings().view
    eq(view.previews.none.face.path, 130000 + SHOUT, "on the pretend buttons")
    w:click(view.tabs.spells)
    eq(view.spells.rows[2].icon.path, 130000 + REND, "in the list")
    w:click(view.spells.rows[2])
    eq(view.pane.icon.path, 130000 + REND, "and at the head of the pane")
    eq(next(ns.Options.notes.pictures), nil, "none was missing, so nothing is noted")
    Clean(w)
end)

test("settings: where the client has no picture for a spell, the one on its action button is shown", function()
    local w, ns = Simple()
    w.env.C_Spell.GetSpellTexture = function()
        return nil -- as for a spell the client has not loaded
    end
    w.env.GetActionTexture = function(slot)
        return 990000 + slot
    end
    local view = w:openSettings().view
    eq(view.previews.some.face.path, 990001, "Rend is on the first button, and wears that button's picture")
    w:click(view.tabs.spells)
    eq(view.spells.rows[1].icon.path, 990003, "Battle Shout is on the third")
    eq(view.pane.icon.path, 990003)
    eq(view.spells.rows[3].icon.path, 990002, "a skill with no status icon has its picture all the same")
    eq(next(ns.Options.notes.pictures), nil, "a picture was found, so nothing is noted")
    Clean(w)
end)

test("settings: the question mark stands in only while the client has no picture at all, and that is noted", function()
    local w, ns = Simple()
    local real = w.env.C_Spell.GetSpellTexture
    w.env.C_Spell.GetSpellTexture = function()
        return nil
    end
    w.env.GetActionTexture = function()
        return 0 -- an empty answer
    end
    local view = w:openSettings().view
    eq(view.previews.some.face.path, QUESTION)
    w:click(view.tabs.spells)
    eq(view.spells.rows[2].icon.path, QUESTION)
    eq(view.pane.icon.path, QUESTION)
    eq(ns.Options.notes.pictures.Rend, "none", "which skills had none is noted")

    -- The client has it a moment later: nothing was kept from the failure.
    w.env.C_Spell.GetSpellTexture = real
    w:advance(1.5)
    eq(view.spells.rows[2].icon.path, 130000 + REND, "it shows without a click")
    eq(view.pane.icon.path, 130000 + SHOUT)
    eq(ns.Options.notes.pictures.Rend, "late", "and that it came late is noted too")
    w:click(view.tabs.display)
    eq(view.previews.some.face.path, 130000 + REND)
    w:closeSettings()
    eq(ns.db.panel.pictures.Rend, "late", "the notes are saved with the settings")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- The settings panel, Skills tab: forgetting what the addon learned about one skill
--------------------------------------------------------------------------------

panel("Skills tab: with no change of yours left, the button at the foot forgets what the addon saw of the skill, and asks first",
    function(options)
        options.saved = Proven()
        options.saved.learned = { Rend = { exact = true, casts = 3, hits = 3, duration = 15 },
            ["Battle Shout"] = { buff = true, buffCasts = 2, buffHits = 2 } }
        local w, ns = Simple(options)
        local view = w:openSettings().view
        local seen = "The addon has seen you use this skill."
        local pane = Pane(w, view, "Rend")
        eq(pane.lasts:GetText(), "15 s", "the addon saw Rend last 15 seconds, whatever its tooltip says")
        eq(pane.lastsNote:GetText(), "The addon saw the effect last this long.")

        -- Nothing of yours to undo, but something the addon has learned: the button offers to forget that.
        eq(Words(pane.reset), "Forget what it saw")
        eq(pane.reset:IsEnabled(), true)
        eq(pane.resetNote:GetText(), seen, "the line beside it says what there is to forget")
        local title, says = Says(w, pane.reset)
        eq(title, "Forget what it saw")
        eq(says, "Makes the addon forget what it has learned about this skill from seeing you use it: whether your "
            .. "casts leave an effect, how long the effect lasts, how high it stacks and which other effects take its "
            .. "place. It learns all of that again as you play. You are asked to confirm first.")

        -- A skill the addon has learned nothing about has nothing to forget.
        pane = Pane(w, view, "Heroic Strike")
        eq(ns.db.learned["Heroic Strike"], nil)
        eq(Words(pane.reset), "Reset this skill")
        eq(pane.reset:IsEnabled(), false)
        eq(pane.resetNote:GetText(), "You have not changed this skill.")

        -- With a change of yours, the button undoes that first, and keeps what was learned.
        pane = Pane(w, view, "Rend")
        w:click(pane.on.buttons.all)
        eq(Words(pane.reset), "Reset this skill")
        eq(pane.resetNote:GetText(), "You have changed this skill.")
        title, says = Says(w, pane.reset)
        eq(title, "Reset this skill")
        eq(says, "Undoes every change you made to this skill, so that the addon decides everything about it again. "
            .. "What the addon has learned about the skill in your fights is kept: once nothing of yours is left, "
            .. "this button can clear that as well.")
        w:click(pane.reset)
        eq(ns.db.spells.Rend, nil)
        eq(view.confirm.frame:IsShown(), false, "undoing your own change asks nothing")
        eq(ns.db.learned.Rend.duration, 15, "and what the addon learned is kept")
        eq(Words(pane.reset), "Forget what it saw", "which the button now offers to forget")

        -- It asks first, and Cancel leaves everything alone.
        w:click(pane.reset)
        eq(view.confirm.frame:IsShown(), true, "it asks first")
        eq(view.question:GetText(), "Forget what the addon saw of Rend?")
        eq(Words(view.confirm.yes), "Forget")
        eq(pane.resetNote:GetText(), "Answer the question below.")
        check(Waiting(pane.resetNote), "the line says that it is waiting")
        eq(ns.db.learned.Rend.duration, 15, "and nothing is forgotten yet")
        w:click(view.confirm.no)
        eq(view.confirm.frame:IsShown(), false)
        eq(pane.resetNote:GetText(), seen)
        check(not Waiting(pane.resetNote))
        eq(ns.db.learned.Rend.duration, 15, "Cancel leaves it alone")

        -- The question does not wait at another skill, and not for a skill you have changed since.
        w:click(pane.reset)
        Pane(w, view, "Heroic Strike")
        eq(view.confirm.frame:IsShown(), false, "picking another skill puts the question away")
        pane = Pane(w, view, "Rend")
        eq(pane.resetNote:GetText(), seen)
        w:click(pane.reset)
        pane = Pane(w, view, "Battle Shout")
        eq(view.confirm.frame:IsShown(), false, "also a skill the addon has learned about as well")
        eq(Words(pane.reset), "Forget what it saw")
        eq(pane.resetNote:GetText(), seen, "whose line is not waiting for an answer about Rend")
        eq(ns.db.learned.Rend.duration, 15)
        pane = Pane(w, view, "Rend")
        w:click(pane.reset)
        w:slash("duration rend 40")
        eq(view.confirm.frame:IsShown(), false, "a change of yours puts it away as well")
        eq(Words(pane.reset), "Reset this skill", "since the button now undoes that change")
        eq(pane.resetNote:GetText(), "You have changed this skill.")
        w:click(pane.reset)
        eq(ns.db.spells.Rend, nil)
        eq(ns.db.learned.Rend.duration, 15)
        w:drain()

        -- Yes forgets it: the addon goes by the tooltip again, and the button has nothing left to do.
        w:click(pane.reset)
        w:click(view.confirm.yes)
        eq(ns.db.learned.Rend, nil, "what the addon learned about Rend is gone")
        eq(view.confirm.frame:IsShown(), false)
        eq(pane.lasts:GetText(), "21 s", "so it goes by the tooltip again")
        eq(pane.lastsNote:GetText(), "The addon read this from the skill's tooltip.")
        eq(Words(pane.reset), "Reset this skill")
        eq(pane.reset:IsEnabled(), false)
        eq(pane.resetNote:GetText(), "You have not changed this skill.")
        eq(w:drain(), "", "the panel says nothing in chat")
        Clean(w)
    end)

panel("Skills tab: the two clicks on the button at the foot leave a skill as /se auto does", function(options)
    local function Changed()
        local saved = Proven()
        saved.learned = { Rend = { exact = true, casts = 3, hits = 3, duration = 15 },
            ["Heroic Strike"] = { casts = 2, hits = 0 } }
        saved.spells = { Rend = { duration = 40 } }
        options.saved = saved
        return Simple(options)
    end
    local w, ns = Changed()
    local view = w:openSettings().view
    local pane = Pane(w, view, "Rend")
    eq(pane.lasts:GetText(), "40 s")
    w:click(pane.reset)
    w:click(pane.reset)
    w:click(view.confirm.yes)
    local byPanel = { spells = ns.db.spells.Rend, learned = ns.db.learned.Rend, lasts = pane.lasts:GetText() }
    check(ns.db.learned["Heroic Strike"] ~= nil, "what the addon learned about the other skills is kept")
    Clean(w)

    w, ns = Changed()
    view = w:openSettings().view
    pane = Pane(w, view, "Rend")
    check(Answer(w, "auto rend"):find("Rend is back on Auto", 1, true), "/se auto says what it did")
    eq(ns.db.spells.Rend, byPanel.spells, "your own choices are gone either way")
    eq(ns.db.learned.Rend, byPanel.learned, "and so is what the addon learned")
    eq(byPanel.learned, nil)
    check(ns.db.learned["Heroic Strike"] ~= nil)
    w:advance(0.6)
    Pane(w, view, "Heroic Strike")
    pane = Pane(w, view, "Rend")
    eq(pane.lasts:GetText(), byPanel.lasts, "the pane shows the same")
    eq(pane.lasts:GetText(), "21 s")
    Clean(w)
end)

test("settings, Skills tab: whatever the button at the foot of a skill's pane says fits it, also in wider letters",
    function()
        for _, wider in ipairs({ 1, 1.2, 1.35 }) do
            for _, own in ipairs({ false, true }) do
                local what = "letters " .. wider .. " times as wide" .. (own and ", drawn by the addon" or "")
                local w, ns = Simple({ fontWidth = wider, noTemplates = own })
                local view = w:openSettings().view
                local pane = Pane(w, view, "Rend")
                local function Whole(label, text)
                    eq(label:GetText(), text)
                    eq(label.textScale or 1, 1, "\"" .. text .. "\" is drawn at full size, with " .. what)
                    check(not label.fitCut, "\"" .. text .. "\" is whole, with " .. what)
                    if label.fitLines then
                        eq(label.maxLines, label.fitLines, "lines \"" .. text .. "\" may take, with " .. what)
                    else
                        check(label:GetStringWidth() <= label.fitRoom + 0.5,
                            "\"" .. text .. "\" is inside its room, with " .. what)
                    end
                end
                local states = 0
                for _, says in pairs(ns.Options.RESET_SAYS) do
                    pane.reset.SetLabel(says.label)
                    Whole(pane.reset.label, says.label)
                    pane.resetNote.Tell(says.note)
                    Whole(pane.resetNote, says.note)
                    states = states + 1
                end
                eq(states, 3, "changes of yours, only what the addon learned, and neither")
                pane.resetNote.Tell("Answer the question below.")
                Whole(pane.resetNote, "Answer the question below.")
                view.Refresh()
                Clean(w)
            end
        end
    end)

--------------------------------------------------------------------------------
-- The settings panel, Skills tab: the other effects that count as a skill's own
--------------------------------------------------------------------------------

local SAME_HINT = "Type the effect's name as the game shows it. Capital letters do not matter."

--- Opens a skill's list of other effects with the button of its pane, as the mouse would.
local function Listing(w, view, name)
    local pane = Pane(w, view, name)
    w:click(pane.listed)
    local list = view.samePane
    eq(list:IsShown(), true, "the list shows")
    eq(view.pane:IsShown(), false, "in place of the skill's pane")
    eq(list.name:GetText(), name, "and is about the skill whose button was clicked")
    return list
end

--- The effects a list's pane shows, top to bottom, as "name / who put it there".
local function Listed(list)
    local out = {}
    for _, line in ipairs(list.lines) do
        if line:IsShown() then
            out[#out + 1] = line.effect:GetText() .. " / " .. line.who:GetText()
        end
    end
    return table.concat(out, "; ")
end

--- Whether a note is in the colour of something that went wrong.
local function Wrong(note)
    return note.textColor[1] == 1 and math.abs(note.textColor[2] - 0.35) < 0.01
end

panel("Skills tab: the last row of a skill's pane says how many other effects count as its own, and opens their list",
    function(options)
        options.saved = Proven()
        local w, ns = Simple(options)
        local view = w:openSettings().view
        local pane = Pane(w, view, "Rend")
        eq(pane.sameLabel.label:GetText(), "Other effects")
        local title, says = Says(w, pane.sameLabel)
        eq(title, "Other effects")
        eq(says, "Some effects will not stack with this skill's effect: the new one only takes the place of the old "
            .. "one, or is kept off by it. While such an effect is there, the icon shows what it would show for the "
            .. "skill's own effect. The addon learns of one by itself once it has twice seen the two take each other's "
            .. "place, and you can name one yourself.")
        eq(Words(pane.listed), "Edit list")
        title, says = Says(w, pane.listed)
        eq(title, "Edit list")
        eq(says, "Shows the other effects that count as this skill's own. There you can name another one, and take "
            .. "one off the list again.")
        eq(pane.listed:IsEnabled(), true)
        eq(pane.sameNote:GetText(), "None listed yet.", "beside the button: how many there are")
        eq((w:hover(pane.sameArea)), nil, "with none, the mouse on those words has nothing to add")
        w:unhover(pane.sameArea)

        -- One is named in chat: the words follow, and the mouse on them names it.
        w:slash("same rend = Deep Wounds")
        w:advance(1.1)
        eq(pane.sameNote:GetText(), "1 effect listed.")
        local head, lines = w:hover(pane.sameArea)
        eq(head, "Counts as Rend")
        eq(#lines, 1)
        eq(lines[1], "Deep Wounds (named by you)")
        w:unhover(pane.sameArea)
        w:slash("same rend = Rupture")
        w:advance(1.1)
        eq(pane.sameNote:GetText(), "2 effects listed.")
        eq(pane.resetNote:GetText(), "You have changed this skill.", "naming one is a change of yours to the skill")

        -- A skill with no icon has no use for such a list.
        pane = Pane(w, view, "Heroic Strike")
        eq(pane.listed:IsEnabled(), false)
        eq(pane.sameNote:GetText(), "")
        eq(pane.onNote:GetText(), "This skill has no icon, so the settings below are not used.", "the pane says why")
        if options.noTemplates then
            near(pane.listed:GetAlpha(), 0.35, "a greyed button of the addon's own drawing looks greyed")
        end

        -- The button puts the list in the place of the skill's pane, and Back brings that again.
        local list = Listing(w, view, "Rend")
        eq(list.icon.path, 130000 + REND, "the list has the skill's picture at its head, like the pane")
        eq(list.summary:GetText(), "Other effects that count as its own")
        eq(list.intro:GetText(), "While one of these effects is on the enemy, the icon shows the same as for Rend, "
            .. "because the two will not stack.")
        eq(Listed(list), "Deep Wounds / named by you; Rupture / named by you")
        eq(Words(list.back), "Back")
        title, says = Says(w, list.back)
        eq(title, "Back")
        eq(says, "Goes back to everything else about this skill.")
        w:click(list.back)
        eq(list:IsShown(), false)
        eq(view.pane:IsShown(), true, "Back shows the skill's pane again")
        eq(view.pane.name:GetText(), "Rend")

        -- So does a click on the skill's line in the list of skills, and on another skill's.
        Listing(w, view, "Rend")
        pane = Pane(w, view, "Rend")
        eq(list:IsShown(), false, "a click on the skill's own line goes back to its pane")
        Listing(w, view, "Rend")
        pane = Pane(w, view, "Battle Shout")
        eq(list:IsShown(), false, "another skill shows its pane, and not its list")
        eq(pane.sameNote:GetText(), "None listed yet.", "each skill has its own list")
        list = Listing(w, view, "Battle Shout")
        eq(list.intro:GetText(), "While one of these effects is on you, the icon shows the same as for Battle Shout, "
            .. "because the two will not stack.", "an effect of your own goes on you")
        eq(Listed(list), "")

        -- A skill that loses its icon while its list is open goes back to its pane, which says why.
        list = Listing(w, view, "Rend")
        w:slash("ignore rend")
        w:advance(1.1)
        eq(list:IsShown(), false)
        eq(view.pane:IsShown(), true)
        eq(view.pane.name:GetText(), "Rend")
        eq(view.pane.listed:IsEnabled(), false)
        w:slash("auto rend")
        w:drain()
        Clean(w)
    end)

panel("Skills tab: a group's line puts a skill's list of other effects away", function(options)
    options.saved = Proven()
    local w = Bar(options, REND, SUNDER, DEMO, SHOUT)
    local view = w:openSettings().view
    local list = Listing(w, view, "Rend")
    Group(w, view, "offensive")
    eq(list:IsShown(), false, "the group's pane takes its place")
    local pane = Pane(w, view, "Rend")
    eq(pane:IsShown(), true, "and the skill's line then shows the skill's pane")
    eq(list:IsShown(), false)
    Clean(w)
end)

panel("Skills tab, other effects: an effect is named in the box, taken off with its button, and the list emptied after a question",
    function(options)
        options.saved = Proven()
        local w, ns = Simple(options)
        local view = w:openSettings().view
        w:slash("options spells")
        local window = w.env.StatusEfficiencyOptions.view
        local list = Listing(w, view, "Rend")
        eq(list.addLabel.label:GetText(), "Add an effect")
        local title, says = Says(w, list.addLabel)
        eq(title, "Add an effect")
        local how = "Type the name of an effect that will not stack with this skill's effect, then press Enter or "
            .. "click Add. The name has to be the one the game shows on the effect, though capital letters do not matter."
        eq(says, how)
        title, says = Says(w, list.box)
        eq(title, "The name of an effect")
        eq(says, how, "the box says the same as what its row is called")
        eq(Words(list.add), "Add")
        title, says = Says(w, list.add)
        eq(says, "Puts the effect you typed on the list. Typing /se same, the skill's name, an equals sign and the "
            .. "effect's name does the same.")
        eq(list.addNote:GetText(), SAME_HINT)
        eq(list.empty:IsShown(), true)
        eq(list.empty:GetText(), "The list is empty. The addon adds an effect by itself once the game has shown twice "
            .. "that it will not stack with Rend, and you can name one in the box above.")
        eq(list.clear:IsEnabled(), false, "an empty list cannot be emptied")

        -- Enter in the box names the effect: it is saved as /se same saves it, and the box is ready for the next.
        w:type(list.box, "  Deep Wounds ")
        eq(table.concat(ns.db.spells.Rend.same, ", "), "Deep Wounds", "spaces around the name are not part of it")
        eq(Listed(list), "Deep Wounds / named by you")
        eq(list.empty:IsShown(), false)
        eq(list.box:GetText(), "")
        eq(list.box:HasFocus(), false, "and gives the keys back to the game")
        eq(list.addNote:GetText(), "Deep Wounds now counts as Rend's own effect.")
        check(not Wrong(list.addNote))
        eq(list.clear:IsEnabled(), true)

        -- The Add button does the same as Enter.
        list.box:SetFocus()
        list.box:SetText("Rupture")
        w:click(list.add)
        eq(table.concat(ns.db.spells.Rend.same, ", "), "Deep Wounds, Rupture")
        eq(Listed(list), "Deep Wounds / named by you; Rupture / named by you")
        eq(list.addNote:GetText(), "Rupture now counts as Rend's own effect.")

        -- What cannot be added is said under the box, in red, and nothing changes.
        w:click(list.add)
        eq(list.addNote:GetText(), "Type the name of an effect in the box first.")
        check(Wrong(list.addNote), "in the colour of something that went wrong")
        w:type(list.box, "Rend")
        eq(list.addNote:GetText(), "That is the skill itself. Its own effect always counts.")
        check(Wrong(list.addNote))
        eq(list.box:GetText(), "Rend", "what was typed stays, to be put right")
        eq(list.box:HasFocus(), true, "with the box still taking the keys")
        w:type(list.box, "Rupture")
        eq(list.addNote:GetText(), "Rupture is on the list already.")
        check(not Wrong(list.addNote), "which is no mistake")
        eq(list.box:GetText(), "", "so the box is ready for another name")
        eq(list.box:HasFocus(), false)
        eq(table.concat(ns.db.spells.Rend.same, ", "), "Deep Wounds, Rupture")

        -- What was typed and what was said about it do not wait at another skill's list.
        w:type(list.box, "Rend")
        eq(list.box:GetText(), "Rend")
        Listing(w, view, "Battle Shout")
        eq(list.box:GetText(), "", "the box is empty for another skill")
        eq(list.addNote:GetText(), SAME_HINT, "and the sentence under it starts over")
        check(not Wrong(list.addNote))
        Listing(w, view, "Rend")
        eq(list.addNote:GetText(), SAME_HINT)

        -- The other copy of the panel shows the same list.
        local other = Listing(w, window, "Rend")
        eq(Listed(other), "Deep Wounds / named by you; Rupture / named by you")
        eq(other.addNote:GetText(), SAME_HINT, "and says nothing about what was done in the first")

        -- Remove takes one off at once, and says how to put it back.
        local first = list.lines[1]
        eq(Words(first.remove), "Remove")
        title, says = Says(w, first.remove)
        eq(title, "Remove")
        eq(says, "Takes this effect off the list, so that it no longer counts as the skill's own. One that the game "
            .. "showed then stays off, whatever the game shows next, until you name it.")
        w:click(first.remove)
        eq(table.concat(ns.db.spells.Rend.same, ", "), "Rupture")
        eq(Listed(list), "Rupture / named by you", "the line under it moves up")
        eq(Listed(other), "Rupture / named by you")
        eq(view.confirm.frame:IsShown(), false, "one effect goes without a question")
        eq(list.addNote:GetText(), "Deep Wounds no longer counts. Type its name in the box to put it back.")

        -- A second click that comes at once is the other half of a double click: it is not
        -- meant for the effect that moved up under the mouse.
        w:click(first.remove)
        eq(Listed(list), "Rupture / named by you", "the effect that moved up stays")
        w:advance(0.5)
        w:click(first.remove)
        eq(Listed(list), "", "a click a moment later is meant")
        eq(ns.db.spells.Rend, nil, "and with nothing of yours left the skill is as if untouched")
        eq(list.empty:IsShown(), true)

        -- Clear list asks first.
        w:type(list.box, "Deep Wounds")
        w:type(list.box, "Rupture")
        eq(Words(list.clear), "Clear list")
        title, says = Says(w, list.clear)
        eq(says, "Empties this list, including the effects you named yourself. What the game showed then stays off, "
            .. "whatever the game shows next, until you name it. You are asked to confirm first.")
        w:click(list.clear)
        eq(view.confirm.frame:IsShown(), true, "it asks first")
        eq(view.question:GetText(), "Clear the list of other effects for Rend?")
        eq(Words(view.confirm.yes), "Clear")
        eq(Listed(list), "Deep Wounds / named by you; Rupture / named by you", "and nothing is cleared yet")
        w:click(view.confirm.no)
        eq(view.confirm.frame:IsShown(), false)
        eq(Listed(list), "Deep Wounds / named by you; Rupture / named by you", "Cancel leaves the list alone")

        -- The question does not wait once the list is put away, or shows another skill's.
        w:click(list.clear)
        w:click(list.back)
        eq(view.confirm.frame:IsShown(), false, "Back puts the question away")
        Listing(w, view, "Rend")
        w:click(list.clear)
        Pane(w, view, "Battle Shout")
        eq(view.confirm.frame:IsShown(), false, "and so does another skill")
        Listing(w, view, "Rend")
        w:click(list.clear)
        w:slash("same forget rend")
        w:advance(1.1)
        eq(view.confirm.frame:IsShown(), false, "and a list that was emptied in chat meanwhile")
        eq(Listed(list), "")

        -- Yes empties it.
        w:type(list.box, "Deep Wounds")
        w:type(list.box, "Rupture")
        w:click(list.clear)
        w:click(view.confirm.yes)
        eq(view.confirm.frame:IsShown(), false)
        eq(ns.db.spells.Rend, nil)
        eq(Listed(list), "")
        eq(Listed(other), "")
        eq(list.addNote:GetText(), SAME_HINT)
        eq(list.clear:IsEnabled(), false)
        Clean(w)
    end)

panel("Skills tab, other effects: Reset this skill takes the effects you named away with your other changes", function(options)
    options.saved = Proven()
    local w, ns = Simple(options)
    local view = w:openSettings().view
    local list = Listing(w, view, "Rend")
    w:type(list.box, "Deep Wounds")
    w:click(list.back)
    local pane = view.pane
    eq(pane.sameNote:GetText(), "1 effect listed.")
    eq(Words(pane.reset), "Reset this skill")
    eq(pane.resetNote:GetText(), "You have changed this skill.")
    w:click(pane.reset)
    eq(ns.db.spells.Rend, nil)
    eq(pane.sameNote:GetText(), "None listed yet.")
    eq(pane.resetNote:GetText(), "You have not changed this skill.")
    Clean(w)
end)

panel("Skills tab, other effects: a skill can be given eight, and the ninth is told why not", function(options)
    options.saved = Proven()
    local w, ns = Simple(options)
    local view = w:openSettings().view
    local list = Listing(w, view, "Rend")
    for i = 1, 8 do
        w:type(list.box, "Bleed " .. i)
    end
    eq(#ns.db.spells.Rend.same, 8)
    eq(list.lines[8].effect:GetText(), "Bleed 8")
    w:type(list.box, "Bleed 9")
    eq(#ns.db.spells.Rend.same, 8)
    eq(list.addNote:GetText(), "You have named as many effects as one skill can have. Remove one first.")
    check(Wrong(list.addNote))
    eq(list.box:GetText(), "Bleed 9", "what was typed stays")
    w:advance(0.5)
    w:click(list.lines[1].remove)
    w:type(list.box, "Bleed 9")
    eq(list.lines[8].effect:GetText(), "Bleed 9", "with one taken off there is room again")
    Clean(w)
end)

panel("Skills tab, other effects: what the game showed is listed beside what you named, and once taken off it stays off",
    function(options)
        -- Saved from earlier sessions: Deep Wounds and Rupture were each seen to take Rend's place
        -- often enough to count, Garrote only once, and you named Rupture and Hemorrhage yourself.
        options.saved = Proven()
        options.saved.alike = { ["Deep Wounds"] = { Rend = { swaps = 2 } }, Garrote = { Rend = { swaps = 1 } },
            Rend = { Rupture = { swaps = 3 } } }
        options.saved.spells = { Rend = { same = { "Rupture", "Hemorrhage" } } }
        local w, ns = Simple(options)
        local view = w:openSettings().view
        local pane = Pane(w, view, "Rend")
        eq(pane.sameNote:GetText(), "3 effects listed.", "what was seen only once does not count yet")
        local head, lines = w:hover(pane.sameArea)
        eq(head, "Counts as Rend")
        eq(table.concat(lines, "; "), "Deep Wounds (shown by the game); Hemorrhage (named by you); Rupture (named by you)",
            "every effect and who put it there, in the words /se list has for it")
        w:unhover(pane.sameArea)

        local list = Listing(w, view, "Rend")
        eq(Listed(list), "Deep Wounds / shown by the game; Hemorrhage / named by you; Rupture / named by you",
            "an effect you named is yours, also where the game showed it as well")
        eq(list.empty:IsShown(), false)

        -- One the game showed is taken off: it stays off, whatever the game shows next.
        w:click(list.lines[1].remove)
        eq(Listed(list), "Hemorrhage / named by you; Rupture / named by you")
        eq(list.addNote:GetText(), "Deep Wounds no longer counts. Type its name in the box to put it back.")
        eq(ns.db.alike["Deep Wounds"].Rend.apart, true, "the two are put down as effects that go together")
        ns.Spells:SawSwap("Deep Wounds", "Rend")
        view.Refresh()
        eq(Listed(list), "Hemorrhage / named by you; Rupture / named by you", "so another such sight changes nothing")

        -- Naming it brings it back, as yours.
        w:type(list.box, "Deep Wounds")
        eq(Listed(list), "Deep Wounds / named by you; Hemorrhage / named by you; Rupture / named by you")
        eq(list.addNote:GetText(), "Deep Wounds now counts as Rend's own effect.")

        -- One that is both yours and the game's goes altogether.
        w:advance(0.5)
        w:click(list.lines[3].remove)
        eq(Listed(list), "Deep Wounds / named by you; Hemorrhage / named by you")
        eq(table.concat(ns.db.spells.Rend.same, ", "), "Hemorrhage, Deep Wounds")
        eq(ns.db.alike.Rend.Rupture.apart, true)

        -- Clear list takes off what you named and what the game showed alike.
        ns.db.alike.Rend.Rupture.apart = nil
        ns.Spells:SawSwap("Rend", "Rupture")
        view.Refresh()
        eq(Listed(list), "Deep Wounds / named by you; Hemorrhage / named by you; Rupture / shown by the game")
        w:click(list.clear)
        w:click(view.confirm.yes)
        eq(Listed(list), "")
        eq(ns.db.spells.Rend, nil)
        eq(ns.db.alike.Rend.Rupture.apart, true)
        eq(list.empty:IsShown(), true)
        Clean(w)
    end)

panel("Skills tab, other effects: with more effects than the list has lines, its last line says how many it leaves out",
    function(options)
        options.saved = Proven()
        options.saved.spells = { Rend = { same = {} } }
        options.saved.alike = { Rend = {} }
        for i = 1, 8 do
            options.saved.spells.Rend.same[i] = "Bleed " .. i
        end
        for _, name in ipairs({ "Tear", "Torn Flesh", "Wound", "Wrack" }) do
            options.saved.alike.Rend[name] = { swaps = 2 }
        end
        local w, ns = Simple(options)
        local view = w:openSettings().view
        eq(Pane(w, view, "Rend").sameNote:GetText(), "12 effects listed.")
        local list = Listing(w, view, "Rend")
        local function Lines()
            local shown = 0
            for _, line in ipairs(list.lines) do
                shown = shown + (line:IsShown() and 1 or 0)
            end
            return shown
        end
        eq(Lines(), 9, "nine effects, and the tenth line for the rest")
        eq(list.lines[9].effect:GetText(), "Tear")
        eq(list.more:IsShown(), true)
        eq(list.more:GetText(), "and 3 more. Type /se same to see every one.")
        w:click(list.lines[1].remove)
        eq(Lines(), 9)
        eq(list.lines[9].effect:GetText(), "Torn Flesh", "taking one off lets the next one in")
        eq(list.more:GetText(), "and 2 more. Type /se same to see every one.")
        w:advance(0.5)
        w:click(list.lines[1].remove)
        eq(Lines(), 10, "ten effects have a line each")
        eq(list.lines[10].effect:GetText(), "Wrack")
        eq(list.lines[10].who:GetText(), "shown by the game")
        eq(list.more:IsShown(), false, "and nothing is left out")
        Clean(w)
    end)

panel("Skills tab, other effects: the icon goes by the list as soon as an effect is named in it or taken off it", function(options)
    options.saved = Proven()
    local w, ns, boar = Simple(options)
    w:applyAura(boar, "Garrote", 60, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "Garrote on the boar is nothing to Rend")
    local view = w:openSettings().view
    local list = Listing(w, view, "Rend")
    w:type(list.box, "garrote")
    eq(Listed(list), "Garrote / named by you", "spelled as the game spells it on the boar, whatever was typed")
    eq(list.addNote:GetText(), "Garrote now counts as Rend's own effect.")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "Rend would do no more for a boar that has Garrote")
    w:advance(0.5)
    w:click(list.lines[1].remove)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "taken off the list, Garrote is nothing to Rend again")
    w:type(list.box, "Garrote")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    w:click(list.clear)
    w:click(view.confirm.yes)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "and so it is with the list emptied")
    Clean(w)
end)

panel("Skills tab, other effects: Forget what it saw also forgets which effects were seen to take the skill's place",
    function(options)
        options.saved = Proven()
        options.saved.alike = { ["Deep Wounds"] = { Rend = { swaps = 2 } }, Garrote = { Rend = { swaps = 1 } },
            ["Battle Shout"] = { ["Horn of Might"] = { swaps = 2 } } }
        local w, ns = Simple(options)
        local view = w:openSettings().view
        local pane = Pane(w, view, "Rend")
        eq(ns.db.learned.Rend, nil, "nothing was learned of Rend's own casts")
        eq(pane.sameNote:GetText(), "1 effect listed.")
        eq(Words(pane.reset), "Forget what it saw", "what the game showed of other effects is something to forget")
        eq(pane.reset:IsEnabled(), true)
        w:click(pane.reset)
        eq(view.question:GetText(), "Forget what the addon saw of Rend?")
        w:click(view.confirm.no)
        eq(ns.db.alike["Deep Wounds"].Rend.swaps, 2, "Cancel leaves it alone")
        w:click(pane.reset)
        w:click(view.confirm.yes)
        eq(ns.db.alike["Deep Wounds"], nil, "what counted is forgotten")
        eq(ns.db.alike.Garrote, nil, "and what was seen only once")
        eq(ns.db.alike["Battle Shout"]["Horn of Might"].swaps, 2, "another skill's is kept")
        eq(pane.sameNote:GetText(), "None listed yet.")
        eq(Words(pane.reset), "Reset this skill")
        eq(pane.reset:IsEnabled(), false, "nothing is left to forget")

        -- An effect you took off the list is not something the addon has yet to forget.
        pane = Pane(w, view, "Battle Shout")
        eq(Words(pane.reset), "Forget what it saw")
        local list = Listing(w, view, "Battle Shout")
        eq(Listed(list), "Horn of Might / shown by the game")
        w:click(list.lines[1].remove)
        w:click(list.back)
        eq(Words(view.pane.reset), "Reset this skill")
        eq(view.pane.reset:IsEnabled(), false)
        Clean(w)
    end)

test("settings, drawn without edit boxes: the list of other effects names the chat command in place of the box", function()
    local w, ns = Simple({ noEditBox = true, saved = Proven() })
    local view = w:openSettings().view
    local list = Listing(w, view, "Rend")
    eq(list.box, nil)
    eq(list.add, nil)
    eq(list.addNote:GetText(), "To name one, type /se same Rend = and the effect's name.")
    local title, says = Says(w, list.addLabel)
    eq(title, "Add an effect")
    eq(says, "This client gives the addon no box to type in. The chat command below names an effect that will not "
        .. "stack with this skill's effect.")
    w:slash("same rend = Deep Wounds")
    w:advance(1.1)
    eq(Listed(list), "Deep Wounds / named by you", "what the command names shows in the list")
    w:click(list.lines[1].remove)
    eq(Listed(list), "", "and its button takes it off again")
    Clean(w)
end)

test("settings, other effects: every sentence of the row and of the list fits its room, also in letters a third wider",
    function()
        for _, wider in ipairs({ 1, 1.2, 1.35 }) do
            for _, drawn in ipairs({ false, true }) do
                local what = "letters " .. wider .. " times as wide" .. (drawn and ", drawn by the addon" or "")
                local w, ns = Bar({ fontWidth = wider, noTemplates = drawn, saved = Proven() }, REND, DEMO, SHOUT)
                local view = w:openSettings().view
                local function Whole(label, text)
                    eq(label:GetText(), text)
                    eq(label.textScale or 1, 1, "\"" .. text .. "\" is drawn at full size, with " .. what)
                    check(not label.fitCut, "\"" .. text .. "\" is whole, with " .. what)
                    if label.fitLines then
                        eq(label.maxLines, label.fitLines, "lines \"" .. text .. "\" may take, with " .. what)
                    elseif label.fitRoom then
                        check(label:GetStringWidth() <= label.fitRoom + 0.5,
                            "\"" .. text .. "\" is inside its room, with " .. what)
                    end
                end
                local function Told(note, text)
                    note.Tell(text)
                    Whole(note, text)
                end
                -- The row of the skill's pane.
                local pane = Pane(w, view, "Demoralizing Shout")
                Whole(pane.sameLabel.label, "Other effects")
                Whole(pane.listed.label, "Edit list")
                for _, text in ipairs({ "None listed yet.", "1 effect listed.", "88 effects listed." }) do
                    Told(pane.sameNote, text)
                end
                -- The list, with the longest of the three names on the bar.
                local list = Listing(w, view, "Demoralizing Shout")
                Whole(list.summary, "Other effects that count as its own")
                Whole(list.intro, "While one of these effects is on the enemy, the icon shows the same as for "
                    .. "Demoralizing Shout, because the two will not stack.")
                Whole(list.empty, "The list is empty. The addon adds an effect by itself once the game has shown "
                    .. "twice that it will not stack with Demoralizing Shout, and you can name one in the box above.")
                Whole(list.addLabel.label, "Add an effect")
                Whole(list.add.label, "Add")
                Whole(list.back.label, "Back")
                Whole(list.clear.label, "Clear list")
                Whole(list.addNote, SAME_HINT)
                for _, text in ipairs({
                    "Type the name of an effect in the box first.",
                    "That is the skill itself. Its own effect always counts.",
                    "You have named as many effects as one skill can have. Remove one first.",
                    "That effect could not be added.",
                    "Curse of Recklessness now counts as Demoralizing Shout's own effect.",
                    "Curse of Recklessness is on the list already.",
                    "Curse of Recklessness no longer counts. Type its name in the box to put it back.",
                    "To name one, type /se same Demoralizing Shout = and the effect's name.",
                }) do
                    Told(list.addNote, text)
                end
                Told(list.more, "and 88 more. Type /se same to see every one.")
                -- A line of the list: a name of seventeen letters is whole beside either of the two sources.
                w:type(list.box, "Demoralizing Roar")
                local line = list.lines[1]
                Whole(line.effect, "Demoralizing Roar")
                Whole(line.who, "named by you")
                Whole(line.remove.label, "Remove")
                ns.Spells:SawSwap("Curse of Weakness", "Demoralizing Shout")
                ns.Spells:SawSwap("Curse of Weakness", "Demoralizing Shout")
                view.Refresh()
                Whole(line.effect, "Curse of Weakness")
                Whole(line.who, "shown by the game")
                line = list.lines[2]
                Whole(line.effect, "Demoralizing Roar")
                Whole(line.who, "named by you")
                line = list.lines[1]
                check(line.effect.point[4] + line.effect.fitRoom + 8 <= list.width - line.remove.width - 8 - line.who.fitRoom + 0.01,
                    "the name's room ends before the room of who put it there, with " .. what)
                -- Top to bottom: the sentence about the list, the row an effect is named in with
                -- its own sentence, the lines, the two buttons at the bottom.
                local names = list.addLabel.label.fitRoom
                eq(list.intro.fitLines, 3)
                check(list.intro.point[5] - 3 * 13 >= list.addLabel.point[5] + 2, "the row is under the first sentence")
                eq(list.box.point[5], list.addLabel.point[5], "the box is level with what the row is called")
                check(list.box.point[4] >= names + 8, "and starts clear of it, with " .. what)
                check(list.box.point[4] + list.box:GetWidth() + 4 <= list.add.point[4], "the button is beside the box")
                check(list.add.point[4] + list.add.width <= list.width + 0.01, "and ends inside the pane")
                eq(list.addNote.fitLines, 2)
                check(list.addNote.point[5] <= list.box.point[5] - 22, "the row's sentence is under the box")
                check(list.addNote.point[5] - 2 * 13 >= line.point[5], "and ends above the first effect")
                eq(list.empty.point[5], line.point[5], "an empty list says so where the first effect would be")
                local last = list.lines[#list.lines]
                eq(#list.lines, 10, "ten effects have a line")
                check(last.point[5] - last.height >= -list.height + 4 + list.back.height + 2,
                    "the last line ends above the two buttons at the bottom")
                eq(list.more.point[5] <= last.point[5] and list.more.point[5] - 13 >= last.point[5] - last.height, true,
                    "the words for the effects that have no line take the last line's place")
                eq(list.back.point[1], "BOTTOMLEFT", "Back is at the left, where the skill's pane has only words")
                eq(list.clear.point[1], "BOTTOMRIGHT")
                check(line.remove.point[1] == "RIGHT" and line.who.point[1] == "RIGHT", "who named it and Remove end at the right")
                -- The question about the whole list.
                w:click(list.clear)
                local question = view.question
                eq(question:GetText(), "Clear the list of other effects for Demoralizing Shout?")
                check(question:GetStringWidth() <= question.fitRoom + 0.5, "the question is inside its room, with " .. what)
                w:click(view.confirm.no)
                view.Refresh()
                Clean(w)
            end
        end
    end)

--------------------------------------------------------------------------------
-- The settings panel, Display tab: an effect can count as gone a little early
--------------------------------------------------------------------------------

local EARLY_OFF = "An effect counts until it has run out."

panel("Recast early: Off or a number of seconds, the same setting as /se early, and a line that says what is so now",
    function(options)
    local w, ns = Simple(options)
    local view = w:openSettings().view
    w:slash("options")
    local window = w.env.StatusEfficiencyOptions.view
    eq(ns.db.early, 0, "a new install waits until an effect has run out")
    eq(view.early.picked, 0)
    eq(view.early.buttons[0].picked, true)
    eq(view.earlyNote:GetText(), EARLY_OFF, "under the choices: what is so now")
    local title, says = Says(w, view.earlyLabel)
    eq(title, "Recast early")
    eq(says, "The icon of a skill can tell you to cast the skill again a little before its effect runs out, so that "
        .. "you can renew the effect in time. Choose how long before. For a short effect that is at most its second "
        .. "half: 2 seconds for an effect that lasts 4. An effect whose end the addon does not know counts until it is "
        .. "gone.")

    -- Off, and one choice for every second the addon allows: each says what it does.
    local choices = ns.Options.EARLY_CHOICES
    eq(#choices, ns.EARLY_MAX + 1, "Off and as many seconds as the addon takes")
    eq(choices[1].key, 0)
    eq(view.early.buttons[0].label:GetText(), "Off")
    title, says = Says(w, view.early.buttons[0])
    eq(title, "Off")
    eq(says, "An effect counts until it has run out. Only then does its skill's icon tell you to cast the skill again.")
    for seconds = 1, ns.EARLY_MAX do
        local label = seconds == 1 and "1 second" or (seconds .. " seconds")
        local button = view.early.buttons[seconds]
        eq(choices[seconds + 1].key, seconds, "choice " .. seconds + 1)
        check(ns.EarlyFits(seconds), "the addon takes " .. label)
        eq(button.label:GetText(), label)
        title, says = Says(w, button)
        eq(title, label)
        eq(says, "An effect counts as gone " .. label .. " before it runs out, so its skill's icon tells you that "
            .. "much sooner to cast the skill again.")
        w:click(button)
        eq(ns.db.early, seconds, "a click on \"" .. label .. "\" sets it")
        eq(view.early.picked, seconds)
        eq(view.early.buttons[0].picked, false)
        eq(window.early.picked, seconds, "the other copy follows")
        eq(view.earlyNote:GetText(), "An effect counts as gone " .. label .. " before it runs out.")
        eq(window.earlyNote:GetText(), view.earlyNote:GetText())
    end
    check(not ns.EarlyFits(ns.EARLY_MAX + 1), "and no more than that")
    w:click(window.early.buttons[0])
    eq(ns.db.early, 0)
    eq(view.early.picked, 0, "Off, clicked in the window, shows in the game's settings too")
    eq(view.earlyNote:GetText(), EARLY_OFF)

    -- The row stands in the column of the other settings, its line under it, all inside the page.
    local row, note = view.early.frame, view.earlyNote
    eq(row.point[4], view.appear.frame.point[4], "the choices start where the lists above them do")
    check(row.point[4] + row:GetWidth() <= 624.01, "and end inside the page")
    eq(note.point[4], row.point[4], "the line starts under the choices")
    check(note.point[5] <= row.point[5] - 20, "below them")
    check(note.point[4] + note.fitRoom <= 624.01, "and ends inside the page")
    check(row.point[5] <= view.usableNote.point[5] - 26 - 6, "the row stands clear of the two lines above it")

    -- The tab is full. From the row down nothing lies on what stands above it, and the
    -- pretend buttons, which close the tab, end above its foot.
    local heading, grid, slider = view.sizeHeading, view.grid.frame, view.size.slider.frame
    local slot, page = view.previews.none.slot, view.pages.display
    eq(heading:GetText(), "Position and size")
    check(heading.point[5] <= note.point[5] - 13 - 6, "the next heading stands clear of the line")
    check(grid.point[5] <= heading.point[5] - 16 - 6, "the nine squares stand clear of the heading")
    check(slider.point[5] <= grid.point[5] - grid:GetHeight() - 6, "the slider stands clear of the squares")
    check(view.sizeNote.point[5] <= slider.point[5] - 20, "its line is under the slider")
    check(slot.point[5] <= view.sizeNote.point[5] - 13 - 6, "the pretend buttons stand clear of that line")
    check(slot.point[5] - slot:GetHeight() >= -page:GetHeight() + 6, "and end above the foot of the tab")

    -- The chat command and the row are one setting.
    for _, seconds in ipairs({ 2, 0, 3, 1 }) do
        local word = seconds == 0 and "off" or tostring(seconds)
        Answer(w, "early " .. word)
        eq(ns.db.early, seconds)
        eq(view.early.picked, seconds, "/se early " .. word .. " moves the row")
        eq(window.early.picked, seconds, "in both copies")
        eq(view.earlyNote:GetText(), seconds == 0 and EARLY_OFF or ("An effect counts as gone " .. seconds
            .. (seconds == 1 and " second" or " seconds") .. " before it runs out."), "and the line under it")
    end
    w:click(view.early.buttons[0])
    check(Answer(w, "early"):find("An effect counts until it has run out.", 1, true),
        "and /se early alone says what a click on the row set")

    -- With the icons turned off no icon says anything, so the row is greyed like the two above it.
    w:click(view.early.buttons[2])
    w:click(view.enable.frame)
    eq(ns.db.enabled, false)
    eq(view.early.enabled, false, "greyed while the icons are off")
    eq(view.early.picked, 2, "and still showing what is set")
    w:click(view.early.buttons[0])
    eq(ns.db.early, 2, "it takes no clicks")
    w:click(view.enable.frame)
    eq(view.early.enabled, true)
    w:click(view.early.buttons[0])
    eq(ns.db.early, 0)

    -- A click does what the row says. Rend lasts 21 seconds: with less than two of them left, "2 seconds"
    -- has the icon ask for the skill again, and "1 second" and "Off" do not yet.
    w:cast(REND)
    w:advance(19.2)
    eq(w:icon("ActionButton1"), "cross", "Rend is on the boar for nearly two seconds more, and nothing is asked for")
    w:click(view.early.buttons[2])
    w:advance(0.2)
    eq(w:icon("ActionButton1"), "check", "two seconds early: it is time to cast Rend again")
    w:click(view.early.buttons[1])
    w:advance(0.2)
    eq(w:icon("ActionButton1"), "cross", "one second early: not yet")
    w:click(window.early.buttons[3])
    w:advance(0.2)
    eq(w:icon("ActionButton1"), "check", "three seconds early, clicked in the window")
    w:click(view.early.buttons[0])
    w:advance(0.2)
    eq(w:icon("ActionButton1"), "cross", "and Off waits until Rend has run out")
    w:drain()
    Clean(w)
end)

--------------------------------------------------------------------------------
-- The settings panel, Advanced tab: finding a problem, and starting over
--------------------------------------------------------------------------------

--- A world with Rend and Sunder Armor on the bar and a boar targeted, the
--- panel open on the Advanced tab in the game's settings and in the window.
local function Advanced(options)
    local w = World(options)
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, SUNDER)
    local ns = w:load(options and options.saved)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    local view = w:openSettings().view
    w:slash("options")
    local window = w.env.StatusEfficiencyOptions.view
    w:click(view.tabs.advanced)
    w:click(window.tabs.advanced)
    w:drain()
    return w, ns, view, window, boar
end

panel("Advanced tab: three headings, and every setting that used to be a chat command only", function(options)
    local w, ns, view = Advanced(options)
    eq(view.tabs.advanced.label:GetText(), "Advanced")
    eq(view.footer:GetText(), "Each of these also has a chat command. Type /se for the list.")
    eq(view.problemHeading:GetText(), "Finding a problem")
    eq(view.overHeading:GetText(), "Starting over")

    -- Every row starts in the column of the other tabs and ends inside the page,
    -- and no row lies on the one above it.
    local left = view.plates.frame.point[4]
    local page = view.pages.advanced
    local rows = {
        { view.platesLabel, view.plates.frame, view.platesNote, 13 },
        { view.logLabel, view.log.frame, view.logNote, 0 },
        { view.plainLabel, view.plain.frame, view.plainNote, 0 },
        { view.immuneLabel, view.immuneAll, view.immuneAllNote, 13 },
        { view.wipeLabel, view.wipe, view.wipeNote, 13 },
    }
    local floor
    for i, row in ipairs(rows) do
        local label, control, note, lines = row[1], row[2], row[3], row[4]
        local what = "\"" .. label.label:GetText() .. "\""
        eq(control.point[4], left, what .. " starts in the column of the controls")
        check(note.point[4] + note.fitRoom <= 624.01, what .. ": its line ends inside the page")
        local top = control.point[1] == "LEFT" and control.point[5] + 10 or control.point[5]
        if floor then
            check(top <= floor - 6, what .. " stands clear of the row above it")
        end
        if lines > 0 then
            eq(note.point[4], left, what .. ": its line starts under the control")
            check(note.point[5] <= top - 20, "below it")
            floor = note.point[5] - lines
        else
            check(note.point[4] >= left + 26, what .. ": its line stands beside the tick box")
            floor = top - 20
        end
    end
    check(floor >= -page:GetHeight() + 6, "the last line ends above the foot of the tab")
    check(view.problemHeading.point[5] <= view.platesNote.point[5] - 13 - 6, "the second heading stands clear")
    check(view.log.frame.point[5] + 10 <= view.problemHeading.point[5] - 16 - 6, "and so does the row under it")
    check(view.overHeading.point[5] <= view.plain.frame.point[5] + 10 - 20 - 6, "the third heading stands clear")
    check(view.immuneAll.point[5] <= view.overHeading.point[5] - 16 - 6, "and so does the row under it")
    Clean(w)
end)

panel("Advanced tab, Log in chat: a tick box for the same setting as /se log", function(options)
    local w, ns, view, window = Advanced(options)
    local title, says = Says(w, view.logLabel)
    eq(title, "Log in chat")
    eq(says, "For tracking down a problem. While this is ticked, the addon says in chat what it notices as it "
        .. "happens: your casts, the effects it sees come and go, and what it makes of them.")
    eq(view.log.ticked, false, "a new install keeps quiet")
    eq(view.logNote:GetText(), "The log is off.")

    w:click(view.log.frame)
    eq(ns.db.log, true)
    eq(view.log.ticked, true)
    eq(window.log.ticked, true, "the other copy follows")
    eq(view.logNote:GetText(), "The addon says in chat what it notices.")
    eq(w:drain(), "", "the tick itself says nothing in chat")
    ns.Log("a line of the %s", "log")
    check(w:drain():find("a line of the log", 1, true), "and from now on the log is written to chat")

    -- /se log is the same setting, and the tick box follows it within a moment.
    check(Answer(w, "log"):find("The log is off.", 1, true), "/se log turns it off again")
    eq(ns.db.log, false)
    w:advance(0.6)
    eq(view.log.ticked, false, "the tick box follows the chat command")
    eq(window.log.ticked, false, "in both copies")
    eq(view.logNote:GetText(), "The log is off.")
    ns.Log("a line of the %s", "log")
    eq(w:drain(), "", "nothing is written any more")
    w:slash("log")
    w:advance(0.6)
    eq(view.log.ticked, true)
    w:click(window.log.frame)
    eq(ns.db.log, false, "and a click in the window unticks it")
    eq(view.log.ticked, false)
    w:drain()
    Clean(w)
end)

test("settings, Advanced tab, Plain controls: a tick box for the same setting as /se plain, and it says when to reload",
    function()
        local w, ns, view, window = Advanced()
        local title, says = Says(w, view.plainLabel)
        eq(title, "Plain controls")
        eq(says, "This window uses the game's own buttons, tick boxes and sliders. Tick this to have it draw its own "
            .. "instead, which it also does by itself where the game's are missing or do not work. A change shows "
            .. "after you type /reload.")
        eq(view.plain.ticked, false)
        eq(view.plain.native, true, "this panel was built from the game's own controls")
        eq(view.plainNote:GetText(), "This window uses the game's own buttons and sliders.")

        -- Ticked: the setting is kept, and the window says that it shows after a reload.
        w:click(view.plain.frame)
        eq(ns.db.plain, true)
        eq(view.plain.ticked, true)
        eq(window.plain.ticked, true, "the other copy follows")
        eq(view.plainNote:GetText(), "Type /reload to get this window's own controls.")
        check(Waiting(view.plainNote), "in the colour of something that waits for you")
        w:click(view.plain.frame)
        eq(ns.db.plain, false)
        eq(view.plainNote:GetText(), "This window uses the game's own buttons and sliders.")
        check(not Waiting(view.plainNote))

        -- /se plain is the same setting.
        check(Answer(w, "plain"):find("/reload", 1, true), "/se plain says that a reload is needed")
        eq(ns.db.plain, true)
        w:advance(0.6)
        eq(view.plain.ticked, true, "the tick box follows the chat command")
        eq(window.plainNote:GetText(), "Type /reload to get this window's own controls.")
        Clean(w)

        -- After the reload the window draws its own, and the row says so.
        w, ns, view = Advanced({ saved = { plain = true } })
        eq(view.plain.ticked, true)
        eq(view.plain.native, nil, "the tick box is one of the window's own")
        eq(view.plainNote:GetText(), "This window draws its own buttons and sliders.")
        check(not Waiting(view.plainNote))
        w:click(view.plain.frame)
        eq(ns.db.plain, false)
        eq(view.plainNote:GetText(), "Type /reload to get the game's own controls back.")
        check(Waiting(view.plainNote))
        w:click(view.plain.frame)
        eq(view.plainNote:GetText(), "This window draws its own buttons and sliders.")
        Clean(w)

        -- Where the game's controls are missing, the window draws its own without being asked.
        w, ns, view = Advanced({ noTemplates = true })
        eq(view.plain.ticked, false)
        eq(view.plain.native, nil)
        eq(view.plainNote:GetText(), "The game's controls fail here, so it draws its own.")
        w:click(view.plain.frame)
        eq(ns.db.plain, true)
        eq(view.plainNote:GetText(), "This window draws its own buttons and sliders.")
        Clean(w)
    end)

panel("Advanced tab, Immune enemies: one button clears the list of every skill, like /se immune forget, and asks first",
    function(options)
        local w, ns, view, window, boar = Advanced(options)
        local nobody = "No kind of enemy is listed as immune to a skill."
        local title, says = Says(w, view.immuneLabel)
        eq(title, "Immune enemies")
        eq(says, "The addon keeps a list of the kinds of enemy each skill does nothing to, so that an icon never "
            .. "tells you to use the skill on one of them. This clears the list of every skill at once. The Skills tab "
            .. "shows the list of one skill and can clear only that. Totems count as immune without being listed, "
            .. "until the addon sees a skill work on one. This also forgets which skills it has seen work on a totem.")
        eq(Words(view.immuneAll), "Clear every list")
        title, says = Says(w, view.immuneAll)
        eq(title, "Clear every list")
        eq(says, "Empties the list of immune enemies for every skill, including the enemies you added yourself. "
            .. "Totems then count as immune to every skill again. You are asked to confirm first.")

        -- With nothing listed there is nothing to clear: the button is greyed and the line says why.
        eq(view.immuneAllNote:GetText(), nobody)
        eq(view.immuneAll:IsEnabled(), false)
        w:click(view.immuneAll)
        eq(view.confirm.frame:IsShown(), false, "a greyed button asks nothing")

        -- The line counts what is listed, and follows /se immune within a moment.
        w:slash("immune rend")
        w:advance(0.6)
        eq(view.immuneAllNote:GetText(), "1 kind of enemy is listed as immune, for 1 skill.")
        eq(window.immuneAllNote:GetText(), "1 kind of enemy is listed as immune, for 1 skill.")
        eq(view.immuneAll:IsEnabled(), true)
        w:slash("immune sunder armor")
        w:advance(0.6)
        eq(view.immuneAllNote:GetText(), "2 kinds of enemy are listed as immune, for 2 skills.")
        -- It counts kinds of enemy, each once for every skill that lists it.
        local wolf = w:addMob("Wolf")
        w:showPlate(wolf)
        w:target(wolf)
        w:advance(0.3)
        w:slash("immune rend")
        w:advance(0.6)
        eq(view.immuneAllNote:GetText(), "3 kinds of enemy are listed as immune, for 2 skills.")
        eq(#ns.Spells:ImmuneKinds("Rend"), 2, "a boar and a wolf for Rend")
        w:target(boar)
        w:advance(0.3)
        w:drain()

        -- A click asks first, and Cancel leaves the lists alone.
        w:click(view.immuneAll)
        eq(view.confirm.frame:IsShown(), true, "it asks first")
        eq(view.question:GetText(), "Clear the list of immune enemies for every skill?")
        eq(Words(view.confirm.yes), "Clear")
        eq(view.footer:IsShown(), false, "in place of the line at the bottom")
        eq(view.immuneAllNote:GetText(), "Answer the question below.")
        check(Waiting(view.immuneAllNote), "the row says that it is waiting")
        eq(#ns.Spells:ImmuneKinds("Rend"), 2, "and has cleared nothing yet")
        w:click(view.confirm.no)
        eq(view.confirm.frame:IsShown(), false)
        eq(view.footer:IsShown(), true)
        eq(view.immuneAllNote:GetText(), "3 kinds of enemy are listed as immune, for 2 skills.")
        eq(#ns.Spells:ImmuneKinds("Rend"), 2, "Cancel leaves the lists alone")
        eq(#ns.Spells:ImmuneKinds("Sunder Armor"), 1)

        -- Yes clears them all, and the icons count on the boar again.
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", "Rend is not worth casting at an immune boar")
        w:click(view.immuneAll)
        w:click(view.confirm.yes)
        eq(view.confirm.frame:IsShown(), false)
        eq(next(ns.db.immune), nil, "every list is empty")
        eq(#ns.Spells:ImmuneKinds("Rend"), 0)
        eq(#ns.Spells:ImmuneKinds("Sunder Armor"), 0)
        eq(view.immuneAllNote:GetText(), nobody)
        eq(window.immuneAllNote:GetText(), nobody, "in both copies")
        eq(view.immuneAll:IsEnabled(), false)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "check", "and Rend is worth casting at the boar again")
        eq(w:drain(), "", "the panel says nothing in chat")

        -- The Skills tab shows the same lists, one skill at a time.
        w:slash("immune rend")
        w:drain()
        local pane = Pane(w, view, "Rend")
        eq(pane.immuneNote:GetText(), "Immune: Boar.")
        w:click(view.tabs.advanced)
        eq(view.immuneAllNote:GetText(), "1 kind of enemy is listed as immune, for 1 skill.")
        w:click(view.immuneAll)
        w:click(view.confirm.yes)
        w:click(view.tabs.spells)
        eq(view.pane.immuneNote:GetText(), "The addon has not found an enemy that is immune to this skill.")
        Clean(w)
    end)

panel("Advanced tab, Immune enemies: the skills seen to work on a totem are counted, and forgotten with the lists",
    function(options)
        local saved = Proven()
        saved.immune = { Rend = { ["*totems"] = { took = 2, passes = true } } }
        options.saved = saved
        local w, ns, view, window, boar = Advanced(options)
        local nobody = "No kind of enemy is listed as immune to a skill."

        -- No enemy is listed, and still there is something to forget.
        eq(view.immuneAllNote:GetText(), "No kind of enemy is listed, but 1 skill works on totems.")
        eq(view.immuneAll:IsEnabled(), true)

        -- The line follows what is seen in play within a moment. (Out of a
        -- fight a totem's effects can be read.)
        local totem = w:addMob("Searing Totem", { totem = true })
        w:showPlate(totem)
        w:target(totem)
        w:advance(0.3)
        w:applyAura(totem, "Sunder Armor", 30, true)
        w:advance(0.6)
        eq(view.immuneAllNote:GetText(), "No kind of enemy is listed, but 2 skills work on totems.")
        eq(window.immuneAllNote:GetText(), "No kind of enemy is listed, but 2 skills work on totems.", "in both copies")
        w:target(boar)
        w:advance(0.3)
        w:slash("immune rend")
        w:advance(0.6)
        eq(view.immuneAllNote:GetText(), "1 kind of enemy is listed. 2 skills work on totems.")
        w:drain()

        -- One yes forgets all of it. (The totem that showed it is gone: with
        -- the effect still in sight, it would be learned again at once.)
        w:kill(totem)
        w:advance(0.3)
        w:click(view.immuneAll)
        eq(view.question:GetText(), "Clear the list of immune enemies for every skill?")
        eq(view.immuneAllNote:GetText(), "Answer the question below.")
        w:click(view.confirm.yes)
        eq(next(ns.db.immune), nil, "nothing is kept")
        eq(ns.Spells:TotemsImmune("Rend"), true, "totems count as immune to Rend again")
        eq(ns.Spells:TotemsImmune("Sunder Armor"), true)
        eq(view.immuneAllNote:GetText(), nobody)
        eq(window.immuneAllNote:GetText(), nobody, "in both copies")
        eq(view.immuneAll:IsEnabled(), false)
        eq(w:drain(), "", "the panel says nothing in chat")
        Clean(w)

        -- Without an enemy on any list: the button is live for the totems alone.
        saved = Proven()
        saved.immune = { Rend = { ["*totems"] = { passes = true } }, ["Sunder Armor"] = { ["*totems"] = { took = 1 } } }
        options.saved = saved
        w, ns, view = Advanced(options)
        eq(view.immuneAllNote:GetText(), "No kind of enemy is listed, but 1 skill works on totems.",
            "one time on a totem settles nothing, and is not counted")
        w:click(view.immuneAll)
        eq(view.confirm.frame:IsShown(), true)
        w:click(view.confirm.yes)
        eq(next(ns.db.immune), nil)
        eq(view.immuneAllNote:GetText(), nobody)
        eq(view.immuneAll:IsEnabled(), false)
        Clean(w)
    end)

panel("Advanced tab, The whole addon: one button does what /se reset does, and asks first", function(options)
    local w, ns, view, window = Advanced(options)
    local says = "Clears every setting and everything the addon has learned."
    local title, body = Says(w, view.wipeLabel)
    eq(title, "The whole addon")
    eq(body, "Puts every setting on every tab back to how it started, and clears everything the addon has learned "
        .. "about your skills and about immune enemies.")
    eq(Words(view.wipe), "Reset everything")
    title, body = Says(w, view.wipe)
    eq(title, "Reset everything")
    eq(body, "Puts every setting back to how it started and clears everything the addon has learned. You are asked "
        .. "to confirm first.")
    eq(view.wipeNote:GetText(), says)

    -- Something of every kind: settings of three tabs, a skill of your own, an immune enemy, the window moved.
    w:slash("when combat")
    w:slash("corner center")
    w:slash("ignore rend")
    w:slash("track rend")
    w:slash("immune sunder armor")
    w:slash("nameplates off")
    w:click(view.log.frame)
    w:drain()
    eq(ns.db.appear, "combat")
    eq(ns.db.log, true)
    check(next(ns.db.spells) ~= nil, "a skill is set by hand")
    check(next(ns.db.immune) ~= nil, "an enemy is listed as immune")

    -- A click asks first, and Cancel leaves everything alone.
    w:click(view.wipe)
    eq(view.confirm.frame:IsShown(), true, "it asks first")
    eq(view.question:GetText(), "Reset every setting and all the addon has learned?")
    eq(Words(view.confirm.yes), "Reset")
    eq(view.wipeNote:GetText(), "Answer the question below.")
    check(Waiting(view.wipeNote), "the row says that it is waiting")
    eq(ns.db.appear, "combat", "and has changed nothing yet")
    w:click(view.confirm.no)
    eq(view.confirm.frame:IsShown(), false)
    eq(view.wipeNote:GetText(), says)
    check(not Waiting(view.wipeNote))
    eq(ns.db.appear, "combat", "Cancel leaves everything alone")
    eq(ns.db.log, true)
    check(next(ns.db.immune) ~= nil)

    -- One question at a time: the other button's question takes this one's place.
    w:click(view.wipe)
    w:click(view.immuneAll)
    eq(view.question:GetText(), "Clear the list of immune enemies for every skill?")
    eq(view.wipeNote:GetText(), says, "the row that was waiting no longer is")
    eq(view.immuneAllNote:GetText(), "Answer the question below.")
    w:click(view.defaults)
    eq(view.question:GetText(), "Put the Advanced tab back to how it started?")
    check(view.immuneAllNote:GetText() ~= "Answer the question below.", "and the same for Defaults")
    w:click(view.confirm.no)

    -- Yes puts everything back, on every tab.
    w:click(view.wipe)
    w:click(view.confirm.yes)
    eq(view.confirm.frame:IsShown(), false)
    eq(ns.db.appear, "group")
    eq(ns.db.corner, "TOPLEFT")
    eq(ns.db.nameplates, "on")
    eq(ns.db.log, false)
    eq(next(ns.db.spells), nil, "no skill is set by hand any more")
    eq(next(ns.db.immune), nil, "and no enemy is listed as immune")
    eq(view.log.ticked, false, "the tab shows it")
    eq(window.log.ticked, false, "in both copies")
    eq(view.plates.picked, "on")
    eq(view.immuneAllNote:GetText(), "No kind of enemy is listed as immune to a skill.")
    eq(view.wipeNote:GetText(), says)
    eq(w:drain(), "", "the panel says nothing in chat")
    w:click(view.tabs.display)
    eq(view.appear.picked, "group")
    eq(view.zones.TOPLEFT.picked, true)
    Clean(w)
end)

test("settings, Advanced tab: every sentence a row can say fits its room, also in letters a third wider", function()
    for _, wider in ipairs({ 1, 1.2, 1.35 }) do
        local what = "letters " .. wider .. " times as wide"
        local w, ns, view = Advanced({ fontWidth = wider })
        local function Whole(note, text)
            note.Tell(text)
            eq(note.textScale or 1, 1, "\"" .. text .. "\" is drawn at full size, with " .. what)
            check(not note.fitCut, "\"" .. text .. "\" is whole, with " .. what)
            if note.fitLines then
                eq(note.maxLines, note.fitLines, "lines \"" .. text .. "\" may take, with " .. what)
            else
                check(note:GetStringWidth() <= note.fitRoom + 0.5, "\"" .. text .. "\" is inside its room, with " .. what)
            end
        end
        for _, text in ipairs({
            "While the icons are off, the addon leaves nameplates alone.",
            "The addon turns enemy nameplates on when your fight ends.",
            "The addon turns enemy nameplates on in a moment.",
            "The game did not let the addon turn enemy nameplates on.",
            "Enemy nameplates are off, so the icons see fewer enemies.",
            "The addon reads the enemies near you from their nameplates.",
            "Without enemy nameplates, the icons see fewer enemies.",
        }) do
            Whole(view.platesNote, text)
        end
        Whole(view.logNote, "The addon says in chat what it notices.")
        Whole(view.logNote, "The log is off.")
        for _, text in ipairs({
            "This window draws its own buttons and sliders.",
            "Type /reload to get this window's own controls.",
            "This window uses the game's own buttons and sliders.",
            "Type /reload to get the game's own controls back.",
            "The game's controls fail here, so it draws its own.",
        }) do
            Whole(view.plainNote, text)
        end
        for _, text in ipairs({
            "Answer the question below.",
            "No kind of enemy is listed as immune to a skill.",
            "1 kind of enemy is listed as immune, for 1 skill.",
            "888 kinds of enemy are listed as immune, for 88 skills.",
            "No kind of enemy is listed, but 1 skill works on totems.",
            "No kind of enemy is listed, but 88 skills work on totems.",
            "1 kind of enemy is listed. 1 skill works on totems.",
            "888 kinds of enemy are listed. 88 skills work on totems.",
        }) do
            Whole(view.immuneAllNote, text)
        end
        Whole(view.wipeNote, "Clears every setting and everything the addon has learned.")
        for _, choice in ipairs(ns.Options.EARLY_CHOICES) do
            w:click(view.tabs.display)
            Whole(view.earlyNote, choice.key == 0 and "An effect counts until it has run out."
                or ("An effect counts as gone " .. choice.label .. " before it runs out."))
        end
        view.Refresh()
        Clean(w)
    end
end)

test("settings: every question about a whole tab, a whole list or the whole addon fits its room, also in wider letters",
    function()
        for _, wider in ipairs({ 1, 1.2, 1.35 }) do
            local what = "letters " .. wider .. " times as wide"
            local w, _, view = Advanced({ fontWidth = wider })
            w:slash("immune rend")
            w:advance(0.6)
            w:drain()
            local asked = 0
            local function Asked(button)
                w:click(button)
                eq(view.confirm.frame:IsShown(), true, "a question is up")
                local question = view.question
                local text = "\"" .. question:GetText() .. "\""
                eq(question.textScale or 1, 1, text .. " is drawn at full size, with " .. what)
                check(not question.fitCut, text .. " is whole, with " .. what)
                check(question:GetStringWidth() <= question.fitRoom + 0.5, text .. " is inside its room, with " .. what)
                w:click(view.confirm.no)
                asked = asked + 1
            end
            Asked(view.immuneAll)
            Asked(view.wipe)
            for _, tab in ipairs({ "advanced", "display", "icons", "spells" }) do
                w:click(view.tabs[tab])
                Asked(view.defaults)
            end
            eq(asked, 6, "two buttons of the Advanced tab, and Defaults on each of the four tabs")
            Clean(w)
        end
    end)


--------------------------------------------------------------------------------
-- The settings panel: commands, saved choices and things going wrong
--------------------------------------------------------------------------------

test("/se icon, /se icons and /se corner do the same from the chat box", function()
    local w, ns = Simple()
    w:slash("icon red skull")
    eq(ns.db.icons.all, "skull")
    w:slash("icon green 136243")
    eq(ns.db.icons.none, "custom")
    eq(Art(w, "ActionButton1"), 136243)
    w:slash("icon yellow Interface\\Icons\\INV_Misc_QuestionMark")
    eq(ns.db.custom.some, "Interface\\Icons\\INV_Misc_QuestionMark")
    w:slash("icon green default")
    eq(ns.db.icons.none, nil)
    eq(w:icon("ActionButton1"), "check")

    w:drain()
    w:slash("icon purple skull")
    check(w:drain():find("Type which result, green, yellow or red, and then the icon for it.", 1, true),
        "an unknown result is told how to say it")
    w:slash("icon red nonsense")
    check(w:drain():find("is not an icon name", 1, true), "an unknown icon is explained")
    eq(ns.db.icons.all, "skull", "and changes nothing")

    w:slash("icons")
    local listing = w:drain()
    check(listing:find("skull", 1, true) and listing:find("greendot", 1, true), "the names are listed: " .. listing)
    check(listing:find("No need to cast: skull", 1, true), "with what each result uses now: " .. listing)

    w:slash("corner bottom right")
    eq(ns.db.corner, "BOTTOMRIGHT")
    eq(w:overlay("ActionButton1").point[1], "BOTTOMRIGHT")
    w:slash("corner top")
    eq(ns.db.corner, "TOP")
    w:slash("corner sideways")
    eq(ns.db.corner, "TOP", "a bad position changes nothing")
    eq(#w.errors, 0)
    eq(ns.lastError, nil)
end)

test("saved icon choices are used after a reload, and broken ones fall back", function()
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, MARK)
    local ns = w:load({
        corner = "BOTTOM",
        icons = { none = "skull", some = "no-such-icon", all = "hidden" },
        custom = { all = 136243 },
    })
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    eq(Art(w, "ActionButton1"), SKULL, "saved choice")
    eq(w:overlay("ActionButton1").point[1], "BOTTOM", "saved position")
    check(ns.Icons.Texture("some"):find("Partial.tga", 1, true), "unknown name falls back to the default")
    eq(ns.Icons.Texture("all"), nil, "a result saved with no icon has none")
    w:cast(MARK, { quiet = true })
    w:advance(0.3)
    eq(w:icon("ActionButton2"), nil, "so nothing shows once the mark is on")
    Clean(w)

    w = World()
    w:addButton("ActionButton1", 1, REND)
    ns = w:load({ icons = { all = "custom" }, custom = { all = 136243 } })
    eq(ns.Icons.Texture("all"), 136243, "saved texture of your own")
    Clean(w)
end)

test("an icon size saved when sizes went further is kept as large as it can be", function()
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    local ns = w:load({ size = 100 })
    eq(ns.db.size, 48)
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    eq(w:overlay("ActionButton1").width, 48)
    Clean(w)
end)

test("a client without the Options window API still gets /se options", function()
    local w = Simple({ noSettings = true })
    eq(#w.settings.addons, 0)
    w:slash("options")
    check(w.env.StatusEfficiencyOptions:IsShown(), "the window opens")
    w:click(w.env.StatusEfficiencyOptions.view.zones.RIGHT)
    eq(w.ns.db.corner, "RIGHT")
    Clean(w)
end)

test("if the settings window cannot be built, the commands still work", function()
    local w, ns = Simple()
    local real = w.env.CreateFrame
    w.env.CreateFrame = function(kind, name, parent, template)
        local frame = real(kind, name, parent, template)
        frame.CreateFontString = function()
            error("fonts are not available")
        end
        return frame
    end
    w:drain()
    w:slash("options")
    local said = w:drain()
    check(said:find("could not be built", 1, true), "the failure is explained: " .. said)
    check(said:find("type /se help to see them", 1, true), "with where to find the commands that do the same")
    w:slash("corner br")
    eq(ns.db.corner, "BOTTOMRIGHT")
    w:slash("when combat")
    eq(ns.db.appear, "combat")
    w:slash("off")
    eq(ns.db.enabled, false)
    eq(#w.errors, 0, "nothing reaches the client's error handler")
end)

test("if the panel cannot be drawn in the Options window, it says so once and does not try again", function()
    local w, ns = Simple()
    local real = w.env.CreateFrame
    w.env.CreateFrame = function(kind, name, parent, template)
        local frame = real(kind, name, parent, template)
        frame.CreateFontString = function()
            error("fonts are not available")
        end
        return frame
    end
    w:drain()
    local canvas = w:openSettings()
    check(w:drain():find("could not be drawn here", 1, true), "the failure is explained")
    eq(canvas.view, nil)

    local frames = #w.frames
    w:closeSettings()
    w:openSettings()
    eq(w:drain(), "", "nothing more is said the second time")
    eq(#w.frames, frames, "and nothing more is built")

    w:slash("debug")
    check(w:drain():find("fonts are not available", 1, true), "/se debug keeps the reason")
    w:slash("corner br")
    eq(ns.db.corner, "BOTTOMRIGHT", "the commands still work")
    eq(#w.errors, 0, "nothing reaches the client's error handler")
end)

test("a failure while clicking in the panel is reported by the addon, not thrown at the game", function()
    local w, ns = Simple()
    local view = w:openSettings().view
    ns.Relayout = function()
        error("simulated bug")
    end
    w:drain()
    w:click(view.zones.RIGHT)
    eq(#w.errors, 0, "nothing reaches the client's error handler")
    check(w:drain():find("hit a problem", 1, true), "the addon reports it in chat")
    check(tostring(ns.lastError):find("simulated bug", 1, true), "and keeps it for /se debug")
    local kept = ns.db.report.problems
    check(kept and #kept == 1 and kept[1]:find("simulated bug", 1, true), "and in the saved report, for reading afterwards")
end)

--------------------------------------------------------------------------------
-- Things going wrong around the addon
--------------------------------------------------------------------------------

test("events this client does not have do not stop the addon loading", function()
    local w = World({ unknownEvents = { PLAYER_SOFT_ENEMY_CHANGED = true, UNIT_SPELLCAST_FAILED_QUIET = true } })
    w:addButton("ActionButton1", 1, REND)
    w:load()
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("if icons cannot be created the addon stays quiet", function()
    local w = World({ failCreateFrameWithParent = true })
    w:addButton("ActionButton1", 1, REND)
    w:load()
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(3)
    eq(w:icon("ActionButton1"), nil)
    Clean(w)
end)

test("a broken game function is reported once and does not spam", function()
    local w = Simple()
    w.env.C_NamePlate.GetNamePlateForUnit = function()
        error("boom")
    end
    w.env.UnitGUID = function()
        error("boom")
    end
    w:advance(5)
    eq(#w.errors, 0, "nothing reaches the client's error handler")
    Clean(w)
end)

test("an internal failure is caught, reported a few times, then the addon stops itself", function()
    local w = Simple()
    w.ns.Tracker.Update = function()
        error("simulated bug")
    end
    w:drain()
    w:advance(10)
    eq(#w.errors, 0, "nothing reaches the client's error handler")
    local text = w:drain()
    local _, reports = text:gsub("hit a problem", "")
    eq(reports, 1, "one report for one distinct problem")
    -- Both lines are whole sentences that say what to type next, with the game's own words for the problem
    -- in brackets after the first.
    check(text:find(SAID .. "The addon hit a problem and skipped an update. Type /se debug to see the details. (", 1,
        true), "the report says what happened and where to look: " .. text)
    check(text:find("simulated bug)\n", 1, true), "and gives the problem in the game's words: " .. text)
    check(text:find(SAID .. "The addon has stopped after repeated problems. Type /se on to start it again, or /se "
        .. "debug to see the last problem.", 1, true), "it says it stopped, and how to start it again: " .. text)
    eq(w.ns.halted, true)
    -- And /se on does start it again.
    w.ns.Tracker.Update = function() end
    Answer(w, "on")
    eq(w.ns.halted, false, "/se on starts it again")
end)

test("idle costs next to nothing", function()
    -- With no buff spell on the bars your buffs are only read now and then, to
    -- see whether a spell that is on them leaves one.
    local w = World()
    w:addButton("ActionButton1", 1, REND)
    w:load()
    w.sampleCalls = 0
    w:advance(30)
    check(w.sampleCalls >= 10 and w.sampleCalls <= 16, "aura queries in 30s with no enemy around: " .. w.sampleCalls)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w.sampleCalls = 0
    w:advance(10)
    check(w.sampleCalls <= 60, "aura queries with one target for 10s: " .. w.sampleCalls)
    Clean(w)

    -- Nothing on the bars, nothing asked.
    w = World()
    w:load()
    w.sampleCalls = 0
    w:advance(30)
    eq(w.sampleCalls, 0, "aura queries with empty bars")
    Clean(w)

    -- A spell known to leave a buff has your buffs looked at every pass.
    w = Bar(nil, BLOCK)
    w.sampleCalls = 0
    w:advance(10)
    check(w.sampleCalls >= 40 and w.sampleCalls <= 60, "looks at you in 10s for a buff spell: " .. w.sampleCalls)
    Clean(w)
end)

test("the addon keeps its hands off the global namespace", function()
    -- Every scenario that ends in Clean checks this. This one walks through as
    -- much of the addon as it can first.
    local w = World({ combatAuras = "count", secretFlags = true })
    w:addButton("ActionButton1", 1, REND)
    w:addButton("ActionButton2", 2, FORT)
    w:addButton("ActionButton3", 3, COMMAND)
    w:addButton("ActionButton4", 4, CLAP)
    w:load()
    local guard = w:addMob("Guard", { hostile = false })
    w:target(guard)
    w:cast(FORT)
    w:advance(1)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    w:cast(COMMAND)
    w:cast(CLAP)
    w:advance(3)
    w:target(w.player)
    w:advance(0.3)
    w:target(boar)
    for _, command in ipairs({ "debug", "list", "log", "log", "buff commanding", "debuff commanding", "track fort",
        "aoe rend", "single rend", "duration rend 20", "duration rend auto", "ignore thunder", "auto thunder",
        "icons", "icon red skull", "icon yellow none", "corner top", "size 20", "when combat", "when", "plain", "plain",
        "options" }) do
        w:slash(command)
    end
    local window = w.env.StatusEfficiencyOptions
    local view = window.view
    w:click(Swatch(w, view, "none", "plus"))
    w:click(view.sets.dots)
    w:click(Swatch(w, view, "some", "custom"))
    w:type(view.input, "136243")
    w:hover(view.tiles.hidden)
    w:hover(view.results.all)
    w:click(view.defaults)
    w:click(view.confirm.yes)
    w:click(view.tabs.display)
    w:slide(view.size.slider.widget, 22)
    w:click(view.size.auto.frame)
    w:click(view.enable.frame)
    w:click(view.enable.frame)
    w:click(view.appear.buttons.always)
    w:click(view.usable.buttons.always)
    w:click(view.zones.BOTTOM)
    w:hover(view.previews.all.slot)
    w:click(view.defaults)
    w:click(view.confirm.yes)
    w:drag(window, "TOP", "TOP", 0, -40)
    w:click(view.tabs.spells)
    w:click(view.spells.rows[2])
    w:click(view.pane.show.buttons.always)
    w:type(view.pane.lasts, "45")
    w:type(view.pane.stacks, "3")
    w:click(view.pane.shared.buttons.mine)
    w:click(view.pane.shared.buttons.anyone)
    w:hover(view.pane.whyArea)
    w:hover(view.pane.immuneArea)
    w:click(view.pane.reset)
    w:wheel(view.pages.spells, -1)
    -- The two groups: changes at once, changes that ask first, and a reset.
    local group, confirm = view.groupPane, view.confirm
    local function Answer(button)
        if confirm.frame:IsShown() then
            w:click(button)
        end
    end
    w:click(view.spells.groups.offensive)
    eq(view.spells.group, "offensive", "Rend, Thunder Clap and what was called a debuff by hand")
    w:hover(view.spells.groups.offensive)
    w:hover(group.strip)
    w:click(group.on.buttons.target)
    Answer(confirm.no)
    w:click(group.on.buttons.all)
    Answer(confirm.yes)
    w:click(group.show.buttons.always)
    Answer(confirm.yes)
    w:click(group.shared.buttons.mine)
    Answer(confirm.yes)
    w:click(group.reset)
    Answer(confirm.yes)
    w:slash("buff commanding")
    w:click(view.spells.groups.defensive)
    eq(view.spells.group, "defensive", "Fortitude and Commanding Shout")
    w:click(group.show.buttons.never)
    Answer(confirm.yes)
    w:click(group.shared.buttons.mine)
    Answer(confirm.yes)
    w:click(view.defaults)
    w:click(view.confirm.yes)
    w:click(window.close)
    view = w:openSettings().view
    w:click(view.tabs.spells)
    w:advance(1.5)
    w:closeSettings()
    w:advance(1)
    w:die()
    w:kill(boar)
    w:advance(3)
    w:slash("debug")
    w:slash("reset")
    w:advance(1)
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Immune enemies: a lasting immunity and a passing shield
--
-- The game says "immune" both of a creature that never takes an effect and of
-- one behind a shield that turns everything away for a few seconds. What tells
-- them apart is what else the game says of the enemy around that moment: a
-- shield turns your swings away too, and an enemy that only refuses the one
-- skill goes on taking your hits.
--------------------------------------------------------------------------------

--- The lines of the saved report on what was learned of immune enemies.
local function Learned(ns)
    return ns.db.report.combat.learned
end

test("immune: fighting alone, hits that land right before and right after the game's word make it the enemy's kind at once", function()
    local w, ns, elemental = Elemental()
    w:said(elemental, "WOUND") -- your swing lands
    w:advance(1.5)
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(Kept(ns, "Rend", elemental).seen, 1)
    eq(Kept(ns, "Rend", elemental).proven, nil, "no hit has landed since the word")
    w:advance(1.2)
    w:said(elemental, "WOUND") -- and so does the next one
    w:advance(0.3)
    eq(Kept(ns, "Rend", elemental).proven, true)
    eq(Kept(ns, "Rend", elemental).seen, 1, "it is still the one occasion")
    check(Last(Learned(ns)):find("Rend on Fire Elemental: your hits landed on it right before and right after, so it "
        .. "is behind no shield: its kind is counted on as immune from now on", 1, true), Last(Learned(ns)))
    eq(#Learned(ns), 2)

    -- The next one of its kind is known for it at first sight.
    Meet(w, "Fire Elemental", { immune = { Rend = true } })
    eq(w:icon("ActionButton1"), "cross", "another fire elemental, before any cast at it")
    eq(w:icon("ActionButton2"), "check", "which says nothing of Sunder Armor")
    Meet(w, "Boar")
    eq(w:icon("ActionButton1"), "check", "a boar is another kind of creature")
    Clean(w)

    -- And in the next session.
    local w2 = Elemental({ saved = w.env.StatusEfficiencyDB })
    eq(w2:icon("ActionButton1"), "cross", "kept over a reload")
    Clean(w2)
end)

test("immune: a hit that lands in the very moment of the game's word settles it at once", function()
    -- A skill that does damage and leaves an effect: the damage lands and the effect is turned away.
    local w, ns, elemental = Elemental()
    w:said(elemental, "WOUND")
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(Kept(ns, "Rend", elemental).proven, true)
    check(Last(Learned(ns)):find("Rend on Fire Elemental: a hit landed on it in that very moment, so it is behind no "
        .. "shield: its kind is counted on as immune from now on", 1, true), Last(Learned(ns)))
    Meet(w, "Fire Elemental", { immune = { Rend = true } })
    eq(w:icon("ActionButton1"), "cross", "the next one of its kind")
    Clean(w)
end)

test("immune: hits that land too long before or after the game's word, or on one side of it only, prove nothing", function()
    local w, ns, first = Elemental()
    -- The last hit landed more than four seconds before the word.
    w:said(first, "WOUND")
    w:advance(4.5)
    w:cast(REND)
    w:advance(1)
    w:said(first, "WOUND")
    w:advance(0.3)
    eq(Kept(ns, "Rend", first).proven, nil, "four and a half seconds before")
    eq(w:icon("ActionButton1"), "cross", "that one enemy is left out all the same")

    -- The next hit lands more than four seconds after it.
    local second = Meet(w, "Water Elemental", { immune = { Rend = true } })
    w:said(second, "WOUND")
    w:advance(1)
    w:cast(REND)
    w:advance(4.5)
    w:said(second, "WOUND")
    w:advance(0.3)
    eq(Kept(ns, "Rend", second).proven, nil, "four and a half seconds after")
    eq(Kept(ns, "Rend", second).seen, 1)

    -- No hit landed before the word at all.
    local third = Meet(w, "Air Elemental", { immune = { Rend = true } })
    w:cast(REND)
    w:advance(1)
    w:said(third, "WOUND")
    w:advance(0.3)
    eq(Kept(ns, "Rend", third).proven, nil, "nothing before it")

    -- A hit on one enemy says nothing of another.
    local fourth = Meet(w, "Earth Elemental", { immune = { Rend = true } })
    w:said(third, "WOUND")
    w:advance(1)
    w:cast(REND)
    w:advance(1)
    w:said(third, "WOUND")
    w:advance(0.3)
    eq(Kept(ns, "Rend", fourth).proven, nil, "the hits landed on somebody else")
    eq(w:icon("ActionButton1"), "cross")
    Meet(w, "Earth Elemental", { immune = { Rend = true } })
    eq(w:icon("ActionButton1"), "check", "the next one of that kind is not known for it yet")
    Clean(w)
end)

test("immune: in a group, hits around the game's word prove nothing, and it takes the word twice", function()
    -- Somebody else's hit may be the one that landed.
    local w, ns = Party(nil, REND, SUNDER)
    local elemental = Meet(w, "Fire Elemental", { immune = { Rend = true } })
    w:said(elemental, "WOUND")
    w:advance(1.5)
    w:cast(REND)
    w:advance(1.5)
    w:said(elemental, "WOUND")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "that one enemy is left out")
    eq(Kept(ns, "Rend", elemental).seen, 1)
    eq(Kept(ns, "Rend", elemental).proven, nil)
    local second = Meet(w, "Fire Elemental", { immune = { Rend = true } })
    eq(w:icon("ActionButton1"), "check", "its kind is not counted on as immune yet")
    w:cast(REND)
    w:advance(0.3)
    eq(Kept(ns, "Rend", second).seen, 2)
    Meet(w, "Fire Elemental", { immune = { Rend = true } })
    eq(w:icon("ActionButton1"), "cross", "said of two of them: that is their kind")
    Clean(w)
end)

test("immune: an enemy that turns your swings away as well is behind a shield, which is gone when a hit lands", function()
    local w, ns = Bar({ saved = Proven() }, REND, SUNDER, DEMO)
    local guard = Meet(w, "Shield Guard")
    guard.immune = true -- its shield is up
    w:said(guard, "IMMUNE") -- a swing of yours is turned away
    w:advance(1)
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "turned away: nothing to gain while the shield holds")
    eq(next(ns.db.immune), nil, "nothing is held against its kind")
    check(Last(Learned(ns)):find("Rend on Shield Guard: other attacks were turned away there too with no hit landing "
        .. "in between, so this may be a shield: that enemy is left out until a hit lands on it again, and nothing is "
        .. "held against its kind", 1, true), Last(Learned(ns)))
    w:slash("debug")
    local debug = w:drain()
    check(debug:find("Rend: Shield Guard is taken to be immune, behind a shield: until a hit lands on it, or 1%ds more "
        .. "unless the game says so again"), debug)

    -- Swings go on being turned away: the X holds past twelve seconds.
    for _ = 1, 5 do
        w:advance(3)
        w:said(guard, "IMMUNE")
    end
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "sixteen seconds on, with the shield still up")

    guard.immune = nil -- the shield drops
    w:said(guard, "WOUND")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "a hit landed: the shield is gone")
    check(Last(Learned(ns)):find("Rend on Shield Guard: a hit landed on it again, so the shield is gone: no longer "
        .. "left out", 1, true), Last(Learned(ns)))
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    check(Booked(ns, "Rend"), "Rend is on it now")
    eq(next(ns.db.immune), nil)
    Clean(w)
end)

test("immune: a shield that nothing more is heard of is forgotten twelve seconds after the last word", function()
    local w, ns = Bar({ saved = Proven() }, REND, SUNDER, DEMO)
    local guard = Meet(w, "Shield Guard")
    guard.immune = true
    w:cast(REND)
    w:advance(1)
    w:said(guard, "IMMUNE") -- a swing is turned away as well, before any hit landed
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(11)
    eq(w:icon("ActionButton1"), "cross", "eleven seconds after the last word")
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "and after twelve: it may be down by now")
    eq(next(ns.db.immune), nil)
    Clean(w)
end)

test("immune: the skill turned away once more keeps the red X of a shield for another twelve seconds", function()
    local w, ns = Bar({ saved = Proven() }, REND, SUNDER, DEMO)
    local guard = Meet(w, "Shield Guard", { immune = true })
    w:said(guard, "IMMUNE") -- a swing
    w:advance(1)
    w:cast(REND)
    w:advance(9)
    w:cast(REND) -- through the red X, ten seconds after the swing
    w:advance(5)
    eq(w:icon("ActionButton1"), "cross", "fifteen seconds after the swing, five after the last word")
    check(Last(Learned(ns)):find("Rend on Shield Guard: said again of the same enemy", 1, true), Last(Learned(ns)))
    w:advance(7.5)
    eq(w:icon("ActionButton1"), "check", "twelve seconds after the last word")
    eq(next(ns.db.immune), nil)
    Clean(w)
end)

test("immune: a swing turned away after the game's word and before any hit takes the occasion back from the kind", function()
    local w, ns, elemental = Elemental()
    w:cast(REND)
    w:advance(0.3)
    eq(Kept(ns, "Rend", elemental).seen, 1, "counted for its kind at first")
    w:advance(1)
    w:said(elemental, "IMMUNE") -- and then a swing is turned away too
    w:advance(0.3)
    eq(Kept(ns, "Rend", elemental), nil, "taken back: it looks like a shield")
    check(Last(Learned(ns)):find("Rend on Fire Elemental: something else was turned away there before a hit landed, "
        .. "so this may be a shield: left out until a hit lands on it again, and not held against its kind", 1, true),
        Last(Learned(ns)))
    eq(w:icon("ActionButton1"), "cross", "left out while the shield may hold")

    -- Said of it again on another occasion, with hits landing around the word: now it counts.
    w:advance(2)
    w:said(elemental, "WOUND")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the shield is gone")
    w:advance(1)
    w:cast(REND)
    w:advance(1)
    w:said(elemental, "WOUND")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(Kept(ns, "Rend", elemental).seen, 1)
    eq(Kept(ns, "Rend", elemental).proven, true, "refused with hits landing right before and right after")
    Clean(w)
end)

test("immune: something else turned away once a hit has landed since the game's word changes nothing", function()
    local w, ns, elemental = Elemental()
    w:cast(REND)
    w:advance(1)
    w:said(elemental, "WOUND") -- it takes your hits
    w:advance(1)
    w:said(elemental, "IMMUNE") -- and turns something else away later
    w:advance(0.3)
    eq(Kept(ns, "Rend", elemental).seen, 1, "the occasion stands")
    eq(w:icon("ActionButton1"), "cross")
    w:advance(30)
    eq(w:icon("ActionButton1"), "cross", "and the X stays")
    eq(#Learned(ns), 1, "nothing more was made of it")

    -- Something turned away before the word, with a hit landing in between, is no sign of a shield either.
    local second = Meet(w, "Water Elemental", { immune = { Rend = true } })
    w:said(second, "IMMUNE")
    w:advance(1)
    w:said(second, "WOUND")
    w:advance(1)
    w:cast(REND)
    w:advance(0.3)
    eq(Kept(ns, "Rend", second).seen, 1, "counted for its kind")
    w:advance(13)
    eq(w:icon("ActionButton1"), "cross", "and left out for good")

    -- Nor is something turned away in the very moment a hit lands: it took that hit.
    local third = Meet(w, "Air Elemental", { immune = { Rend = true } })
    w:cast(REND)
    w:advance(1)
    w:said(third, "WOUND")
    w:said(third, "IMMUNE")
    w:advance(0.3)
    eq(Kept(ns, "Rend", third).seen, 1, "the occasion stands")
    w:advance(13)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("immune: a skill without an icon that is turned away counts like a swing", function()
    local w, ns = Bar({ saved = Proven() }, REND, HEROIC, SUNDER)
    local guard = Meet(w, "Shield Guard", { immune = true })
    w:cast(REND)
    w:advance(0.5)
    eq(Kept(ns, "Rend", guard).seen, 1)
    w:cast(HEROIC)
    w:said(guard, "IMMUNE")
    w:advance(0.5)
    eq(Kept(ns, "Rend", guard), nil, "Heroic Strike was turned away too: a shield")
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("immune: two skills with icons turned away one after the other are two immunities, and no shield", function()
    local w, ns = Bar({ saved = Proven() }, REND, SUNDER)
    local golem = Meet(w, "Stone Golem", { immune = { Rend = true, ["Sunder Armor"] = true } })
    w:cast(REND)
    w:advance(1.5)
    w:cast(SUNDER)
    w:advance(0.5)
    eq(Kept(ns, "Rend", golem).seen, 1)
    eq(Kept(ns, "Sunder Armor", golem).seen, 1)
    eq(w:icon("ActionButton1"), "cross")
    eq(w:icon("ActionButton2"), "cross")
    w:advance(60)
    eq(w:icon("ActionButton1"), "cross", "and both stay")
    eq(w:icon("ActionButton2"), "cross")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- No enemy targeted in the middle of a fight
--------------------------------------------------------------------------------

test("with no enemy targeted in a fight, a skill for one enemy is judged on the enemies of the fight", function()
    local saved = Seasoned()
    saved.immune = { Rend = { ["#77"] = { name = "Fire Elemental", seen = 2 } } }
    local w = Bar({ saved = saved }, REND, SUNDER)
    local first, second = w:addMob("Boar"), w:addMob("Boar")
    w:showPlate(first)
    w:showPlate(second)
    w:target(first)
    first.engaged, second.engaged = true, true
    w:advance(0.3)
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "Rend is on your target")

    w:target(nil)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "nobody targeted: the other boar could do with it")
    w:advance(9)
    w:target(second)
    w:advance(0.3)
    w:cast(REND)
    w:advance(0.5)
    w:target(nil)
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "cross", "both boars carry it: nobody to use it for, and no check in between")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    eq(w:icon("ActionButton2"), "check", "Sunder Armor is on neither")

    -- An enemy that is immune to it is nobody to use it for either.
    local elemental = w:addMob("Fire Elemental", { kind = 77, immune = { Rend = true }, engaged = true })
    w:showPlate(elemental)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "two that carry it and one that never will")
    w:advance(10)
    eq(w:icon("ActionButton1"), "check", "it ran out on the first boar")

    -- With none of them in sight there is nothing to go by, which is the green check.
    w:hidePlate(first)
    w:hidePlate(second)
    w:hidePlate(elemental)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "nobody in sight")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Enemies out of reach
--
-- A skill that hits every enemy around you is judged on the ones it can
-- reach. How far off an enemy stands is not told; whether it is within the
-- range of each skill on the bars is, and that is put together.
--------------------------------------------------------------------------------

local CHARGE, INTIMIDATE, HEX, DUST, SLAM = 6178, 5246, 150, 151, 152

--- A warrior's bars: Thunder Clap (reaches 8 yards around you) and
--- Demoralizing Shout (10) on the first two buttons, then the skills whose
--- ranges tell how far off an enemy stands: Rend (5 yards), Charge (8 to 25)
--- and Intimidating Shout (10). Reports are known to arrive and the skills
--- have long been seen to work.
local function Warband(options)
    options = options or {}
    local w = World(options)
    w.spells[REND].melee = true
    w.spells[CLAP].effect.radius = 8
    w.spells[DEMO].effect.radius = 10
    w:addSpell(CHARGE, {
        name = "Charge", harmful = true, range = 25, minRange = 8,
        description = "Charge an enemy, generate 9 rage, and stun it for 1 sec. Cannot be used in combat.",
        effect = { duration = 1 },
    })
    w:addSpell(INTIMIDATE, {
        name = "Intimidating Shout", harmful = true, range = 10,
        description = "The warrior shouts, causing the targeted enemy to cower in fear for 8 sec.",
        effect = { duration = 8 },
    })
    w:addSpell(HEX, {
        name = "Hex", harmful = true, range = 30,
        description = "Curses the target, slowing its attacks by 10% for 20 sec.",
        effect = { duration = 20 },
    })
    w:addSpell(DUST, {
        -- It hits all around you, and nothing says how far.
        name = "Dust Cloud", harmful = false, helpful = false,
        description = "Blinds every enemy around you, reducing their chance to hit by 10% for 12 sec.",
        effect = { area = true, duration = 12 },
    })
    w:addSpell(SLAM, {
        -- It hits all within ten yards, and nothing says yet that it leaves a status effect.
        name = "Ground Slam", harmful = false, helpful = false,
        description = "Slams the ground. Enemies within 10 yards are slowed by 20% for 6 sec.",
        effect = { area = true, duration = 6, radius = 10 },
    })
    local bar = options.bar or { CLAP, DEMO, REND, CHARGE, INTIMIDATE }
    for i = 1, #bar do
        w:addButton("ActionButton" .. i, i, bar[i])
    end
    local ns = w:load(options.saved or Seasoned())
    return w, ns
end

--- An enemy joins the fight, so many yards off, with its nameplate showing.
local function Foe(w, name, distance)
    local mob = w:addMob(name, { distance = distance, engaged = true })
    w:showPlate(mob)
    return mob
end

--- A bandit three yards off, targeted, and a mage twenty yards off, both in
--- the fight.
local function Skirmish(options)
    local w, ns = Warband(options)
    local bandit = Foe(w, "Bandit", 3)
    local mage = Foe(w, "Bandit Mage", 20)
    w:target(bandit)
    w:enterCombat()
    w:advance(0.5)
    return w, ns, bandit, mage
end

test("reach: an enemy that stands further off than a skill reaches is left out when the skill is judged", function()
    local w, ns, bandit, mage = Skirmish()
    eq(w:icon("ActionButton1"), "check", "nobody has Thunder Clap")
    w:cast(CLAP) -- it reaches eight yards: the mage is not hit
    w:advance(0.5)
    eq(#mage.auras, 0, "the mage is too far off for it")
    eq(w:icon("ActionButton1"), "cross", "the only enemy within reach has it: casting again changes nothing")
    eq(w:icon("ActionButton2"), "check", "Demoralizing Shout is on nobody")
    w:cast(DEMO)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross", "ten yards do not get to the mage either")
    local report = ns.db.report
    eq(report.reach.left["Thunder Clap"], 1)
    eq(report.reach.left["Demoralizing Shout"], 1)
    eq(report.reach.proven["0-5"], true, "Rend reaches the bandit and not the mage: the game heeds whom it is asked about")
    eq(report.reach.proven["8-25"], true)
    eq(report.reach.proven["0-10"], true)
    check(report.reach.plate.no > 0 and report.reach.plate.yes > 0 and report.reach.target.yes > 0)
    eq(report.spells["Thunder Clap"].reach, 8)
    eq(report.spells["Demoralizing Shout"].reach, 10)
    eq(report.spells["Demoralizing Shout"].around, "within 10 yards")
    w:slash("debug")
    local debug = w:drain()
    check(debug:find("Enemies out of reach: told by skills that reach 0 to 5 yards, 8 to 25 yards, 0 to 10 yards. "
        .. "Asked about your target, the game answered %d+ times and said nothing 0 times; about other enemies, %d+ "
        .. "and 0 times."), debug)
    check(debug:find("Began leaving an enemy out, by skill and how often: Demoralizing Shout (1), Intimidating Shout "
        .. "(1), Thunder Clap (1).", 1, true), debug)

    -- The mage walks up: now it counts.
    mage.distance = 4
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "partial", "one of two within reach has it")
    eq(w:icon("ActionButton2"), "partial")
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "both have it")

    -- And backs off again, to where Charge would reach it and nothing else would.
    w:removeAura(mage, "Thunder Clap")
    mage.distance = 15
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "out of reach once more")
    eq(report.reach.left["Thunder Clap"], 2)
    Clean(w)
end)

test("reach: an enemy too far for Rend and too close for Charge is still within Thunder Clap's reach", function()
    -- With no skill of ten yards on the bars, two skills say "out of range" of an enemy six yards off.
    local w, ns = Warband({ bar = { CLAP, DEMO, REND, CHARGE } })
    local bandit = Foe(w, "Bandit", 6)
    local mage = Foe(w, "Bandit Mage", 30) -- too far for both as well, and told apart by nothing
    w:target(bandit)
    w:enterCombat()
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "the bandit is taken to be at least five yards off, which Thunder Clap reaches")
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "partial", "the mage could be as near as the bandit for all that is known")
    eq(#mage.auras, 0)
    eq(ns.db.report.reach.left["Thunder Clap"], nil, "nobody was left out")

    -- Charge reaching the mage tells the two apart.
    mage.distance = 20
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "now the mage is known to be out of reach")
    Clean(w)
end)

test("reach: a range that has told two enemies apart is believed for the rest of the session", function()
    local w, _, bandit = Skirmish()
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "the mage is left out")
    w:kill(bandit)
    w:advance(3) -- long enough for the bars to be read again
    eq(w:icon("ActionButton1"), nil, "the mage alone, not targeted, is still known to be out of reach")
    w:slash("usable off")
    w:drain()
    w:advance(3)
    eq(w:icon("ActionButton1"), "check", "shown on every skill: judged as if it were within reach")
    Clean(w)
end)

test("reach: an enemy whose distance cannot be told counts as it always did", function()
    local w, _, _, mage = Skirmish()
    local archer = w:addMob("Bandit Archer", { engaged = true }) -- the game says nothing of range for this one
    w:showPlate(archer)
    w:advance(0.5)
    w:cast(CLAP, { hits = { w.tokens.target } })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "partial", "the archer may be within reach, and lacks it")
    w:applyAura(archer, "Thunder Clap", 30, true)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "everyone who may be within reach has it")
    eq(#mage.auras, 0)
    Clean(w)
end)

test("reach: between eight and ten yards off, an enemy is out of Thunder Clap's reach and within Demoralizing Shout's", function()
    local w, _, bandit = Skirmish()
    local scout = Foe(w, "Bandit Scout", 9) -- Charge reaches it, and so does Intimidating Shout
    w:advance(0.5)
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "only the bandit is within eight yards, and has it")
    eq(#scout.auras, 0)
    eq(w:icon("ActionButton2"), "check", "Demoralizing Shout is on neither of the two within ten yards")
    w:cast(DEMO, { hits = { bandit } }) -- the scout shrugs it off
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "partial", "the scout is within ten yards, and could do with it")
    w:cast(DEMO)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross", "the bandit and the scout have it, and the mage is out of reach")
    Clean(w)
end)

test("reach: with every enemy out of reach the icon is hidden, or judged on all of them where icons show on every skill", function()
    local w, ns = Warband()
    local mage = Foe(w, "Bandit Mage", 20)
    w:target(mage)
    w:enterCombat()
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "nobody within reach: Thunder Clap can do nothing right now")
    eq(w:icon("ActionButton2"), nil)
    mage.distance = 6
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "within reach now")
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "and it has Thunder Clap")
    mage.distance = 20
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "out of reach again")

    w:slash("usable off")
    w:drain()
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "shown on every skill: judged as if it were within reach")
    eq(w:icon("ActionButton2"), "check")
    w:advance(31)
    eq(w:icon("ActionButton1"), "check", "it ran out")
    eq(ns.db.report.reach.left["Thunder Clap"], 2)
    Clean(w)
end)

test("reach: a cast with nobody within reach is not held against the skill", function()
    -- Thunder Clap has only its tooltip to speak for it: three casts that leave nothing would cost it its icon.
    local w, ns = Warband({ saved = Proven() })
    local mage = Foe(w, "Bandit Mage", 20)
    w:target(mage)
    w:enterCombat()
    w:slash("usable off")
    w:drain()
    w:advance(0.5)
    for _ = 1, 4 do
        w:cast(CLAP)
        w:advance(3)
    end
    local report = ns.db.report
    check(Last(report.casts):find("Thunder Clap (debuff, hidden, waited for a report): out of reach", 1, true),
        Last(report.casts))
    eq(report.verdicts["out of reach"], 4)
    eq(w:icon("ActionButton1"), "check", "it still has its icon")
    local learned = ns.db.learned["Thunder Clap"]
    eq(learned and learned.casts or 0, 0, "nothing was learned of it from those casts")
    Clean(w)
end)

test("reach: a skill seen to land on an enemy taken to be out of its reach is given a longer reach the second time", function()
    local w, ns, bandit = Skirmish()
    w.spells[CLAP].effect.radius = 12 -- it reaches further than the well known eight yards
    local scout = Foe(w, "Bandit Scout", 9)
    w:advance(0.5)
    w:cast(CLAP)
    w:advance(3) -- the cast is judged once the mage, who is out of reach, has had its time to show it
    check(#scout.auras > 0, "the scout was hit")
    local report = ns.db.report
    check(Last(report.reach.notes):find("Thunder Clap showed on an enemy taken to be at least 8 yards away: noted, in "
        .. "case it happens again", 1, true), Last(report.reach.notes))
    eq(ns.db.learned["Thunder Clap"].reach, nil, "once could be a coincidence")
    eq(w:icon("ActionButton1"), "cross")

    w:advance(31)
    eq(w:icon("ActionButton1"), "check", "it ran out")
    w:cast(CLAP)
    w:advance(3)
    check(Last(report.reach.notes):find("Thunder Clap showed on an enemy taken to be at least 8 yards away: it is "
        .. "taken to reach 9 yards from now on", 1, true), Last(report.reach.notes))
    eq(ns.db.learned["Thunder Clap"].reach, 9)
    eq(#report.reach.notes, 2)

    -- The scout counts from now on.
    w:advance(31)
    w:cast(CLAP, { hits = { bandit } }) -- this time the scout shrugs it off
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "partial", "the scout is taken to be within reach, and lacks it")
    eq(report.spells["Thunder Clap"].reach, 9)
    eq(#report.reach.notes, 2)
    Clean(w)

    -- Kept for the next session.
    local w2 = Skirmish({ saved = w.env.StatusEfficiencyDB })
    local scout2 = Foe(w2, "Bandit Scout", 9)
    w2:advance(0.5)
    w2:cast(CLAP, { hits = { w2.tokens.target } })
    w2:advance(0.5)
    eq(w2:icon("ActionButton1"), "partial", "nine yards are within its reach from the start")
    check(scout2 ~= nil)
    Clean(w2)
end)

test("reach: where casts are taken to land for want of reports, one is not taken to land on an enemy out of reach", function()
    -- A client that never reports a unit's effects changing: every cast is taken to have landed.
    local quiet = { doubt = { player = BUILD, target = BUILD, softenemy = BUILD, plate = BUILD } }
    local w, _, _, mage = Skirmish({ auraEvents = false, saved = quiet })
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "taken to be on the bandit, the only one within reach")
    mage.distance = 4
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "partial", "the mage walked up, and was never taken to carry it")
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "cast with both within reach: taken to be on both")
    mage.distance = 20
    w:advance(31)
    eq(w:icon("ActionButton1"), "check", "it ran out on the bandit")
    w:cast(CLAP)
    w:advance(0.5)
    mage.distance = 4
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "partial", "and the cast that followed did not start it over on the mage")
    Clean(w)
end)

test("reach: a game that answers about your target whoever it is asked about leaves nobody out", function()
    -- An older client: its range call takes no unit, and tells of your target.
    local w, ns, bandit = Skirmish({ usableAPI = "globals" })
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "partial", "the mage is counted: nothing is known of how far off it is")
    eq(next(ns.db.report.reach.proven), nil, "every enemy got the same answers")
    w:slash("debug")
    local debug = w:drain()
    check(debug:find("Enemies out of reach: told by skills that reach 0 to 5 yards (believed of your target only so "
        .. "far), 8 to 25 yards (believed of your target only so far), 0 to 10 yards (believed of your target only so "
        .. "far).", 1, true), debug)
    check(bandit ~= nil)
    Clean(w)
end)

test("reach: where the action bar takes no unit, the skill itself is asked", function()
    local w, ns = Skirmish({ usableAPI = "no unit" })
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "the mage is out of reach")
    eq(ns.db.report.reach.proven["0-5"], true)
    Clean(w)
end)

test("reach: a game that keeps range to itself, or has no call for it, leaves nobody out", function()
    for _, mode in ipairs({ "secret", "none" }) do
        local w, ns = Skirmish({ usableAPI = mode })
        w:cast(CLAP)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial", mode)
        local reach = ns.db.report.reach
        eq(next(reach.proven), nil, mode)
        eq(reach.target.yes + reach.target.no + reach.plate.yes + reach.plate.no, 0, mode .. ": nothing was taken for an answer")
        check(reach.target.silent > 0 and reach.plate.silent > 0, mode .. ": asked, and counted as saying nothing")
        Clean(w)
    end
end)

test("reach: what a range says of enemies other than your target is not believed until it has told two of them apart", function()
    local w, ns = Warband()
    local mage = Foe(w, "Bandit Mage", 20)
    local archer = Foe(w, "Bandit Archer", 22)
    w:enterCombat()
    w:advance(0.5)
    -- Nobody targeted, and both get the same answers: that could be a game that heeds nobody's name.
    w:slash("usable off")
    w:drain()
    w:cast(CLAP, { hits = { mage } })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "partial", "both are counted")
    eq(next(ns.db.report.reach.proven), nil)
    eq(ns.db.report.reach.left["Thunder Clap"], nil, "nobody is left out")

    -- A third one close by gets other answers: now they are believed.
    local bandit = Foe(w, "Bandit", 3)
    w:advance(0.5)
    eq(ns.db.report.reach.proven["0-5"], true)
    eq(w:icon("ActionButton1"), "check", "the bandit is the only one within reach, and lacks it")
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "and now has it")
    eq(#archer.auras, 0, "the archer was never hit, and is not counted")
    check(bandit ~= nil)
    Clean(w)
end)

test("reach: a skill that says out of range of an enemy the others put inside its range is not asked again", function()
    local w, ns, bandit, mage = Skirmish({ bar = { CLAP, DEMO, REND, CHARGE, INTIMIDATE, HEX } })
    w:setRange(6, false) -- Hex cannot be used on the bandit at all, and the game calls that out of range
    w:advance(0.5)
    local notes = ns.db.report.reach.notes
    check(Last(notes):find("Hex said an enemy was out of its range that your other skills put inside it: not asked "
        .. "again", 1, true), Last(notes))
    eq(#notes, 1)
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "the bandit is within reach all the same, and the mage is not")
    w:advance(5)
    eq(#notes, 1, "said once")
    check(mage ~= nil and bandit ~= nil)
    Clean(w)
end)

test("reach: a skill that says nothing of range does not stand in the way of one that does", function()
    -- Two skills of Rend's range that never answer come before it on the bars.
    local w, ns = Skirmish({ bar = { CLAP, DEMO, HEROIC, BLOODTHIRST, REND, CHARGE, INTIMIDATE } })
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "Rend was asked, and the mage is out of reach")
    eq(ns.db.report.reach.proven["0-5"], true)
    Clean(w)
end)

test("reach: a skill whose reach is not known leaves nobody out", function()
    local saved = Seasoned()
    saved.learned["Dust Cloud"] = { casts = 12, hits = 12 }
    local w, _, bandit = Skirmish({ bar = { DUST, DEMO, REND, CHARGE, INTIMIDATE }, saved = saved })
    eq(w:icon("ActionButton1"), "check")
    w:cast(DUST, { hits = { bandit } })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "partial", "Dust Cloud may well get to the mage")
    Clean(w)
end)

test("reach: how far a skill reaches is read out of its description", function()
    local w, ns = Bar(nil, SHOUT)
    w:slash("debug")
    check(w:drain():find("Enemies out of reach: no skill on your bars has a range to ask the game about, so every "
        .. "enemy counts as within reach.", 1, true), "said in /se debug")
    local Read = ns.Spells.ParseReach
    eq(Read("Reduces the melee attack power of all enemies within 10 yards by 86 for 45 sec."), 10)
    eq(select(2, Read("Reduces the melee attack power of all enemies within 10 yards by 86 for 45 sec.")), "within 10 yards")
    eq(Read("Blasts enemies within 8 yds, slowing their attacks."), 8)
    eq(Read("Stuns all enemies within 5 yd for 2 sec."), 5)
    eq(Read("Roots every enemy within 12.5 yards."), 12.5)
    eq(Read("Burns the target and all enemies within 8 yards of the target."), nil, "around somebody else")
    eq(Read("Burns the target and all enemies within 8 yards of it for 6 sec."), nil)
    eq(Read("Explodes within 3 sec, burning enemies within 10 yards of the impact."), nil)
    eq(Read("Explodes within 3 sec, burning enemies within 10 yards."), 10, "the first figure is a time")
    eq(Read("Blasts nearby enemies, slowing their attacks by 10% for 30 sec."), nil)
    eq(Read(""), nil)
    eq(Read(nil), nil)
end)

--------------------------------------------------------------------------------
-- Enemy nameplates: turned back on, and what is done without them
--------------------------------------------------------------------------------

-- What the icons go by while there are no nameplates, as the addon says it.
local BLIND = "a skill that hits every enemy around you is only checked on your target, your focus, the enemy "
    .. "under your mouse, the enemy the game picks for you and your party's targets"
-- The one sentence the addon says about nameplates without being asked, each
-- time it has turned them back on. And the same sentence for where they stay
-- off: it is only to tell, or the game did not let it.
local PLATES_BACK = "Enemy nameplates have been re-enabled, they are required for Status Efficiency to accurately "
    .. "detect the statuses on enemies around you."
local PLATES_OFF = "Enemy nameplates are disabled, they are required for Status Efficiency to accurately detect the "
    .. "statuses on enemies around you."
local TO_CHANGE = " It reads the enemies around you from them. To change what it does, type /se nameplates on (it "
    .. "turns them back on and says so), /se nameplates tell (it only says so) or /se nameplates off (it does nothing)."

test("nameplates: switched off, the addon turns them back on and says so", function()
    local w, ns = Warband()
    local bandit = Foe(w, "Bandit", 3)
    w:target(bandit)
    w:advance(0.5)
    eq(w:drain(), "", "nothing to say while they are on")
    eq(ns.db.nameplates, "on", "turned back on unless you say otherwise")
    eq(ns.KeepsNameplates(), "on")

    w:setPlates(false) -- the key that hides them, pressed by mistake
    eq(w:platesShown(), true, "back on in the same moment")
    eq(w:drain(), SAID .. PLATES_BACK)
    eq(ns.PLATES_BACK, "Enemy nameplates have been re-enabled, they are required for Status Efficiency to accurately "
        .. "detect the statuses on enemies around you.", "the sentence that was asked for, word for word")
    eq(bandit.plate ~= nil, true, "and the enemy has its nameplate again")
    w:advance(3)
    eq(w:drain(), "", "said once")

    w:setPlates(false)
    eq(w:platesShown(), true)
    eq(w:drain(), SAID .. PLATES_BACK, "the same one sentence every time")
    eq(w.platesAsked, 2, "the game was asked twice in all")
    eq(w.platesBlocked, 0)
    local sight = ns.db.report.sight
    eq(sight.switched, 2)
    eq(sight.refused, 0)
    eq(sight.secure, true, "what the game says of the setting is kept")
    check(Last(sight.notes):find("the game's setting for enemy nameplates reads on", 1, true), Last(sight.notes))
    w:slash("")
    check(w:drain():find("/se nameplates <on | tell | off> - when enemy nameplates are off, turns them back on and "
        .. "says so, only", 1, true), "and /se lists the command")
    Clean(w)
end)

test("nameplates: off when you log in, they are turned on and that is said", function()
    local w, ns = Warband({ plates = false })
    w:advance(0.5)
    eq(w:platesShown(), true)
    eq(w:drain(), SAID .. PLATES_BACK)
    eq(w.platesAsked, 1)
    eq(ns.KeepsNameplates(), "on")
    Clean(w)
end)

test("nameplates: in a fight the game refuses, so nothing is said until they are turned on when the fight ends", function()
    local w, ns, bandit = Skirmish()
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    w:drain()

    w:setPlates(false)
    eq(w:drain(), "", "nothing is said while they cannot be turned on: the one sentence comes when they are back")
    eq(w:platesShown(), false)
    eq(w.platesAsked, 0)
    eq(w.platesBlocked, 0, "not tried in a fight: the game would show you an error")
    eq(ns.KeepsNameplates(), "later")
    eq(ns.ShowEnemyPlates(), false, "the call that turns them on does not try either")
    eq(w.platesBlocked, 0)
    eq(bandit.plate, nil, "no enemy has a nameplate now")
    eq((ns.SightProbe()), true, "the addon knows at once that it has no nameplates to go by")
    w:advance(5)
    eq(w:drain(), "", "nor later in the fight")
    eq(w.platesAsked, 0)
    eq(w.platesBlocked, 0)

    -- Meanwhile the few enemies the game names in another way are counted.
    local thug = Foe(w, "Thug", 4)
    w:advance(0.5)
    eq(thug.plate, nil)
    eq(w:icon("ActionButton1"), "cross", "an enemy the game gives no name to cannot be seen")
    w:mouseover(thug)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "under the mouse, it is counted")

    w:leaveCombat()
    eq(w:platesShown(), true, "turned on in the moment the fight ends")
    eq(w:drain(), SAID .. PLATES_BACK)
    eq(w.platesBlocked, 0)
    eq(ns.KeepsNameplates(), "on")
    check(bandit.plate ~= nil and thug.plate ~= nil, "the enemies have their nameplates again")
    w:advance(0.5)

    -- Off again in the next fight, and a second time in it: still nothing
    -- until the fight is over, and then the one sentence, once.
    w:cast(REND)
    w:advance(0.5)
    eq((ns.SightProbe()), false, "the addon sees them")
    w:drain()
    w:setPlates(false)
    eq(w:drain(), "")
    w:setPlates(true)
    eq(w:drain(), "", "you turned them on yourself: nothing to say")
    w:setPlates(false)
    w:advance(5)
    eq(w:drain(), "")
    w:leaveCombat()
    eq(w:drain(), SAID .. PLATES_BACK)
    w:advance(5)
    eq(w:drain(), "", "once")
    local sight = ns.db.report.sight
    eq(sight.switched, 2)
    eq(sight.blind.off, 3, "three times the setting went off")
    eq(w.platesBlocked, 0)
    Clean(w)
end)

test("nameplates: a game that does not say what kind of setting it is, is not asked to change it in a fight", function()
    local w, ns = Skirmish({ noCVarInfo = true })
    w:drain()
    w:setPlates(false)
    eq(w:drain(), "")
    eq(ns.KeepsNameplates(), "later")
    eq(w.platesAsked, 0)
    eq(w.platesBlocked, 0)
    eq(ns.db.report.sight.secure, nil)
    w:leaveCombat()
    eq(w:platesShown(), true)
    eq(w:drain(), SAID .. PLATES_BACK)
    Clean(w)
end)

test("nameplates: a game that calls the setting an ordinary one has it changed in a fight as well", function()
    local w, ns = Skirmish({ platesSecure = false })
    w:drain()
    w:setPlates(false)
    eq(w:platesShown(), true, "turned back on at once")
    eq(w:drain(), SAID .. PLATES_BACK)
    eq(w.platesBlocked, 0)
    eq(ns.db.report.sight.secure, false)
    Clean(w)
end)

test("nameplates: a game that will not let the addon turn them on is asked once a minute, and it is said once", function()
    local w, ns = Warband({ platesLocked = true })
    w:advance(0.5)
    w:setPlates(false)
    eq(w:platesShown(), false)
    eq(w:drain(), SAID .. PLATES_OFF, "not re-enabled, so the sentence says disabled")
    eq(ns.KeepsNameplates(), "refused")
    eq(w.platesAsked, 1)
    w:advance(50)
    eq(w.platesAsked, 1, "not asked again within the minute")
    w:advance(15)
    eq(w.platesAsked, 2, "asked again after it")
    w:advance(130)
    eq(w.platesAsked, 4)
    eq(w:drain(), "", "and nothing more is said")
    eq(ns.db.report.sight.refused, 4)
    Replies(w, "nameplates", "When enemy nameplates are off, the addon turns them back on and says so in chat. They "
        .. "are off right now, and the game did not let the addon turn them on. Press V to show them." .. TO_CHANGE)
    -- Asking for it tries at once, whatever was refused a moment ago.
    Replies(w, "nameplates on", "When enemy nameplates are off, the addon now turns them back on and says so in chat. "
        .. "They are off right now, and the game did not let the addon turn them on. Press V to show them.")
    eq(w.platesAsked, 5)
    w:setPlates(true) -- you press the key yourself
    eq(ns.KeepsNameplates(), "on")
    Clean(w)

    -- With no key bound to it, the sentence is the same, and the answer to
    -- /se nameplates names the game's Options instead of a key.
    w = Warband({ platesLocked = true, platesKey = false })
    w:advance(0.5)
    w:setPlates(false)
    eq(w:drain(), SAID .. PLATES_OFF)
    Replies(w, "nameplates", "When enemy nameplates are off, the addon turns them back on and says so in chat. They "
        .. "are off right now, and the game did not let the addon turn them on. You can show them in the game's "
        .. "Options, under Nameplates." .. TO_CHANGE)
    Clean(w)
end)

test("nameplates: told only to say so, the addon leaves them off and says so when they go off", function()
    local w, ns = Warband()
    w:advance(0.5)
    Replies(w, "nameplates tell", "When enemy nameplates are off, the addon now only says so in chat. They are on "
        .. "right now.")
    eq(ns.db.nameplates, "tell")
    eq(ns.KeepsNameplates(), "off")
    Replies(w, "nameplates", "When enemy nameplates are off, the addon only says so in chat. They are on right now."
        .. TO_CHANGE)
    -- A word it does not know changes nothing, and is told the three there are.
    Replies(w, "nameplates quietly", "When enemy nameplates are off, the addon only says so in chat. They are on right "
        .. "now." .. TO_CHANGE)
    eq(ns.db.nameplates, "tell")

    w:setPlates(false)
    eq(w:platesShown(), false, "left off")
    eq(w:drain(), SAID .. PLATES_OFF)
    w:advance(10)
    w:enterCombat()
    w:advance(3)
    eq(w:drain(), "", "said once")
    eq(w.platesAsked, 0)
    w:leaveCombat()
    Replies(w, "nameplates", "When enemy nameplates are off, the addon only says so in chat. They are off right now, "
        .. "so " .. BLIND .. "." .. TO_CHANGE)

    -- Said each time they go off.
    w:setPlates(true)
    eq(w:drain(), "")
    w:setPlates(false)
    eq(w:drain(), SAID .. PLATES_OFF, "said again")

    -- Choosing to have them turned on turns them on.
    Replies(w, "nameplates on", "When enemy nameplates are off, the addon now turns them back on and says so in chat. "
        .. "They were off, so it turned them on.")
    eq(w:platesShown(), true)
    eq(ns.db.nameplates, "on")
    Replies(w, "nameplates on", "When enemy nameplates are off, the addon now turns them back on and says so in chat. "
        .. "They are on right now.")
    Replies(w, "nameplates", "When enemy nameplates are off, the addon turns them back on and says so in chat. They "
        .. "are on right now." .. TO_CHANGE)
    Clean(w)

    -- With no key bound to it, the sentence is the same.
    local saved = Seasoned()
    saved.nameplates = "tell"
    w = Warband({ platesKey = false, saved = saved })
    w:advance(0.5)
    w:setPlates(false)
    eq(w:drain(), SAID .. PLATES_OFF)
    Clean(w)
end)

test("nameplates: off already when you log in, the addon that only tells says so when a fight begins, not for loading", function()
    local saved = Seasoned()
    saved.nameplates = "tell"
    local w = Warband({ plates = false, saved = saved })
    w:advance(5)
    eq(w:drain(), "", "nothing is said for loading")
    eq(w:platesShown(), false)
    local bandit = Foe(w, "Bandit", 3)
    w:target(bandit)
    w:enterCombat()
    eq(w:drain(), SAID .. PLATES_OFF)
    w:advance(3)
    w:leaveCombat()
    w:enterCombat()
    w:advance(3)
    eq(w:drain(), "", "once")
    eq(w.platesAsked, 0)
    Clean(w)
end)

test("nameplates: told to do nothing, the addon neither turns them on nor says a word", function()
    local w, ns = Warband()
    local bandit = Foe(w, "Bandit", 3)
    w:target(bandit)
    w:advance(0.5)
    Replies(w, "nameplates off", "When enemy nameplates are off, the addon now does nothing. They are on right now.")
    eq(ns.db.nameplates, "off")
    eq(ns.KeepsNameplates(), "off")
    w:setPlates(false)
    w:advance(3)
    w:enterCombat()
    w:advance(3)
    w:leaveCombat()
    w:advance(3)
    eq(w:drain(), "")
    eq(w:platesShown(), false)
    eq(w.platesAsked, 0)
    eq(w.platesBlocked, 0)
    Replies(w, "nameplates", "When enemy nameplates are off, the addon does nothing. They are off right now, so "
        .. BLIND .. "." .. TO_CHANGE)
    Replies(w, "plates off", "When enemy nameplates are off, the addon now does nothing. They are off right now, so "
        .. BLIND .. ".")
    -- Choosing never turns them off.
    w:setPlates(true)
    w:slash("nameplates tell")
    w:slash("nameplates off")
    eq(w:platesShown(), true)
    w:drain()

    w:slash("reset")
    w:drain()
    eq(ns.db.nameplates, "on", "/se reset has the addon turn them back on again")
    Clean(w)

    -- Off when you log in: nothing is done, nothing said, in a fight or out of one.
    local saved = Seasoned()
    saved.nameplates = "off"
    w = Warband({ plates = false, saved = saved })
    w:advance(5)
    w:enterCombat()
    w:advance(3)
    eq(w:drain(), "")
    eq(w:platesShown(), false)
    eq(w.platesAsked, 0)
    Clean(w)

    -- A word that was saved and is not one of the three is taken for the usual choice.
    saved = Seasoned()
    saved.nameplates = "quiet"
    w, ns = Warband({ saved = saved })
    eq(ns.db.nameplates, "on")
    eq(ns.SetNameplates("sideways"), false)
    eq(ns.db.nameplates, "on")
    Clean(w)
end)

test("nameplates: chosen in a fight, turning them on is promised for when the fight ends", function()
    local saved = Seasoned()
    saved.nameplates = "off"
    local w, ns = Skirmish({ saved = saved })
    w:setPlates(false)
    eq(w:drain(), "")
    Replies(w, "nameplates on", "When enemy nameplates are off, the addon now turns them back on and says so in chat. "
        .. "They are off right now, and the game does not let an addon turn them on during a fight, so the addon "
        .. "does that when your fight ends.")
    eq(w.platesAsked, 0)
    eq(w.platesBlocked, 0)
    Replies(w, "nameplates", "When enemy nameplates are off, the addon turns them back on and says so in chat. They "
        .. "are off right now, and the game does not let an addon turn them on during a fight, so the addon does that "
        .. "when your fight ends." .. TO_CHANGE)
    w:advance(3)
    eq(w:drain(), "", "nothing more is said while the fight lasts")
    w:leaveCombat()
    eq(w:platesShown(), true)
    eq(ns.KeepsNameplates(), "on")
    eq(w:drain(), SAID .. PLATES_BACK)
    Clean(w)
end)

test("nameplates: a game that does not announce the change is caught up with in two seconds", function()
    local w = Warband({ settingEvents = false })
    w:advance(0.5)
    w:setPlates(false)
    eq(w:platesShown(), false, "nothing told the addon")
    w:advance(2.3)
    eq(w:platesShown(), true)
    eq(w:drain(), SAID .. PLATES_BACK)
    Clean(w)

    -- One that announces it without saying which setting changed is taken at its word.
    w = Warband({ settingEvents = "secret" })
    w:advance(0.5)
    w:setPlates(false)
    eq(w:platesShown(), true)
    eq(w:drain(), SAID .. PLATES_BACK)
    Clean(w)
end)

test("nameplates: where the game's settings cannot be read or changed, nothing is done and nothing said", function()
    for _, options in ipairs({ { noCVars = true }, { cvars = "secret" }, { onlyCCVar = true } }) do
        local plain = options.onlyCCVar
        local w, ns = Skirmish(options)
        w:setPlates(false)
        w:advance(3)
        if plain then
            -- The newer calls alone are enough.
            eq(ns.KeepsNameplates(), "later")
            w:leaveCombat()
            eq(w:platesShown(), true)
        else
            eq(ns.EnemyPlates(), nil)
            eq(w:drain(), "")
            eq(w.platesAsked, 0)
            w:leaveCombat()
            w:advance(3)
            eq(w:platesShown(), false)
            eq(w:drain(), "")
            eq(ns.KeepsNameplates(), "on", "nothing says they are off")
            Replies(w, "nameplates", "When enemy nameplates are off, the addon turns them back on and says so in "
                .. "chat." .. TO_CHANGE)
        end
        Clean(w)
    end
end)

test("nameplates: with the icons turned off, the addon leaves nameplates alone", function()
    local w = Warband()
    w:advance(0.5)
    w:slash("off")
    w:drain()
    w:setPlates(false)
    w:advance(5)
    eq(w:platesShown(), false)
    eq(w:drain(), "")
    eq(w.platesAsked, 0)
    w:slash("on")
    w:drain()
    w:advance(2.5)
    eq(w:platesShown(), true, "turned on once the icons are back")
    eq(w:drain(), SAID .. PLATES_BACK)
    Clean(w)
end)

test("nameplates: enemies with nameplates long after the setting read off are believed, and the setting is not", function()
    local saved = Seasoned()
    saved.nameplates = "off"
    local w, ns, bandit, mage = Skirmish({ saved = saved })
    w:setPlates(false)
    eq((ns.SightProbe()), true)
    -- A game whose setting says one thing while it does another.
    w.cvars.nameplateShowEnemies = "1"
    w:showPlate(bandit)
    w:showPlate(mage)
    w.cvars.nameplateShowEnemies = "0"
    w:advance(0.5)
    eq((ns.SightProbe()), true, "for a moment they may just not have gone yet")
    w:advance(2)
    eq((ns.SightProbe()), false, "they are seen, and that is what counts")
    w:advance(5)
    eq((ns.SightProbe()), false, "for good")
    check(Last(ns.db.report.sight.notes):find("enemies have nameplates though the setting reads off", 1, true))
    Clean(w)
end)

--- A world in which enemy nameplates are off and the addon is to do nothing
--- about it: all it has are the enemies the game names in another way.
local function Unplated(options)
    options = options or {}
    options.plates = false
    local saved = options.saved or Seasoned()
    saved.nameplates = "off"
    options.saved = saved
    return Warband(options)
end

test("no nameplates: an area skill is not hidden for having nobody in its reach, since nobody near you can be seen", function()
    local w, ns = Unplated()
    local mage = Foe(w, "Bandit Mage", 20)
    w:target(mage)
    w:enterCombat()
    w:advance(0.5)
    eq(mage.plate, nil, "no nameplates")
    local blind, why, setting = ns.SightProbe()
    eq(blind, true)
    eq(why, "off")
    eq(setting, false)
    eq(w:icon("ActionButton1"), "check", "your target is too far off, but who stands next to you is not known")
    eq(w:icon("ActionButton2"), "check")
    eq(w:icon("ActionButton3"), nil, "a skill for your target is out of range as ever")
    w:slash("debug")
    check(w:drain():find("Enemy nameplates: the game's setting reads off. When they are off: off (off). Enemies seen "
        .. "by them: no (off).", 1, true), "said in /se debug")

    w:setPlates(true) -- you show them again
    w:advance(0.5)
    check(mage.plate ~= nil, "the mage has its nameplate")
    eq((ns.SightProbe()), false)
    eq(w:icon("ActionButton1"), nil, "the enemies are seen now, and none is within reach")
    eq(w:icon("ActionButton2"), nil)
    local sight = ns.db.report.sight
    eq(sight.blind.off, 1)
    eq(sight.blind.back, 1)
    eq(sight.most, 1)
    w:slash("debug")
    check(w:drain():find("Enemy nameplates: the game's setting reads on. When they are off: off (off). Enemies seen "
        .. "by them: yes.", 1, true), "said in /se debug")
    eq(w:drain(), "")
    Clean(w)
end)

test("no nameplates: the enemy under the mouse, your focus, the one the game picks and your party's targets are counted", function()
    local w, ns = Unplated()
    local bandit = Foe(w, "Bandit", 3)
    w:target(bandit)
    w:enterCombat()
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "the one enemy the addon knows of has it")

    local thug = Foe(w, "Thug", 4)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "an enemy the game gives no name to cannot be seen")

    w:mouseover(thug)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "under the mouse")
    eq(w:icon("ActionButton2"), "check", "Demoralizing Shout is on neither")
    w:mouseover(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the mouse has left it")

    w:focus(thug)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "your focus")
    w:focus(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")

    w:softTarget(thug)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "the enemy the game picks for you")
    w:softTarget(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")

    local ally = w:addPartyMember("Ally", { engaged = true })
    w:memberTarget(ally, thug)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "what someone in your party has targeted")

    -- The same enemy under two names is one enemy.
    w:mouseover(thug)
    w:focus(bandit)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial")
    local handles = ns.db.report.sight.handles
    check(handles.focus.same > 0, "your focus is your target")
    check(handles.party.same > 0, "the thug is counted once")
    w:mouseover(nil)
    w:focus(nil)

    -- A cast is taken to land on the enemies that are counted.
    w:cast(CLAP)
    w:advance(0.5)
    eq(#thug.auras, 1)
    eq(w:icon("ActionButton1"), "cross", "both have it")
    w:memberTarget(ally, nil)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    w:memberTarget(ally, thug)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the thug is known by the game's own name for it, whoever points at it")
    check(handles.mouseover.added > 0 and handles.focus.added > 0 and handles.softenemy.added > 0
        and handles.party.added > 0, "each kind is kept count of")
    Clean(w)
end)

test("no nameplates: an enemy named in another way that is out of reach, not in the fight or dead is left out", function()
    local w, ns = Unplated()
    local bandit = Foe(w, "Bandit", 3)
    w:target(bandit)
    w:enterCombat()
    w:advance(0.5)
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")

    local mage = Foe(w, "Bandit Mage", 20)
    w:mouseover(mage)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "twenty yards off: Thunder Clap does nothing for it")
    eq(ns.db.report.reach.left["Thunder Clap"], 1)

    local sheep = w:addMob("Sheep", { distance = 4 }) -- it stands about and fights nobody
    w:mouseover(sheep)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "not in the fight")

    local thug = Foe(w, "Thug", 4)
    w:mouseover(thug)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "partial")
    w:kill(thug)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "dead")

    -- Someone of your party in the thick of it, within Thunder Clap's reach.
    local ally = w:addPartyMember("Ally", { engaged = true, distance = 3 })
    w:mouseover(ally)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "a friend is no enemy")
    Clean(w)
end)

test("no nameplates: an enemy that cannot be told from one already counted is not counted", function()
    -- The game hides who is who in a fight, and whether two names mean one unit.
    local w, ns = Unplated({ combatIdentity = false, secretFlags = true })
    local bandit = Foe(w, "Bandit", 3)
    w:target(bandit)
    w:enterCombat()
    w:advance(0.5)
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    local thug = Foe(w, "Thug", 4)
    w:mouseover(thug)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "it might be your target under another name: no half circle on a guess")
    local handles = ns.db.report.sight.handles
    check(handles.mouseover.untold > 0, "kept count of")
    eq(handles.mouseover.added, 0)
    Clean(w)
end)

test("no nameplates: what was learned through the mouse is not put down to the next enemy under it", function()
    -- The game hides who is who in a fight: an enemy is known by the name it was reached through.
    local w = Unplated({ combatIdentity = false })
    local bandit = Foe(w, "Bandit", 3)
    w:target(bandit)
    w:enterCombat()
    w:advance(0.5)
    local thug = Foe(w, "Thug", 4)
    w:mouseover(thug)
    w:advance(0.3)
    w:cast(CLAP)
    w:advance(0.5)
    eq(#thug.auras, 1)
    eq(w:icon("ActionButton1"), "cross", "your target and the enemy under the mouse have it")

    local brute = Foe(w, "Brute", 4)
    w:mouseover(brute)
    w:advance(0.3)
    eq(#brute.auras, 0)
    eq(w:icon("ActionButton1"), "partial", "another enemy under the mouse: it has nothing")
    w:mouseover(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")

    -- The same for your focus and for what your party has targeted.
    w:focus(thug)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "the thug under a new name is not known to have it")
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    local late = Foe(w, "Latecomer", 4)
    w:focus(late)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "a new focus that has nothing")
    w:focus(nil)
    local ally = w:addPartyMember("Ally", { engaged = true })
    w:memberTarget(ally, thug)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "the thug under yet another name")
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    local last = Foe(w, "Straggler", 4)
    w:memberTarget(ally, last)
    w:advance(0.3)
    eq(#last.auras, 0)
    eq(w:icon("ActionButton1"), "partial", "your party member's new target has nothing")
    Clean(w)
end)

test("no nameplates: a name the game does not tell the moves of is not used", function()
    local w = Unplated({ unknownEvents = { UPDATE_MOUSEOVER_UNIT = true, UNIT_TARGET = true } })
    local bandit = Foe(w, "Bandit", 3)
    w:target(bandit)
    w:enterCombat()
    w:advance(0.5)
    w:cast(CLAP)
    w:advance(0.5)
    local thug = Foe(w, "Thug", 4)
    w:addPartyMember("Ally", { engaged = true, target = thug })
    w.tokens.mouseover = thug
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "neither the mouse nor your party's target is gone by")
    w:focus(thug)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "your focus is, as the game tells when it changes")
    Clean(w)
end)

test("no nameplates: with no enemy targeted in a fight, a skill for one enemy is judged on the ones the game names", function()
    local w = Unplated()
    local thug = Foe(w, "Thug", 4)
    w:target(thug)
    w:enterCombat()
    w:advance(0.5)
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton3"), "cross")
    w:target(nil)
    w:advance(0.5)
    eq(w:icon("ActionButton3"), "check", "nobody in sight")
    w:mouseover(thug)
    w:advance(0.5)
    eq(w:icon("ActionButton3"), "cross", "the one enemy the addon knows of has Rend")
    Clean(w)
end)

test("no nameplates: next to your target in a fight with not one nameplate, none are taken to be shown", function()
    -- The setting reads on, and all the same no enemy has a nameplate.
    local w, ns = Warband()
    local bandit = w:addMob("Bandit", { distance = 3, engaged = true })
    local mage = w:addMob("Bandit Mage", { distance = 20, engaged = true })
    local sheep = w:addMob("Sheep", { distance = 3 })
    w:target(bandit)
    w:advance(4)
    eq((ns.SightProbe()), nil, "out of a fight the game may just not be showing nameplates")
    w:target(mage)
    w:enterCombat()
    w:advance(6)
    eq((ns.SightProbe()), nil, "an enemy twenty yards off without a nameplate shows nothing")
    eq(w:icon("ActionButton1"), nil, "so Thunder Clap is hidden, with nobody in reach as far as is seen")
    w:mouseover(bandit)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "the enemy under the mouse is not gone by while nothing says nameplates are missing")
    w:mouseover(nil)
    w:target(sheep)
    w:advance(4)
    eq((ns.SightProbe()), nil, "nor does a creature that is not in the fight")

    w:target(bandit)
    w:advance(1.5)
    eq((ns.SightProbe()), nil, "three yards off, for a moment")
    w:advance(1)
    local blind, why = ns.SightProbe()
    eq(blind, true, "for two seconds")
    eq(why, "unseen")
    eq(w:drain(), "", "nothing is said of it in chat")
    eq(w.platesAsked, 0, "the setting reads on: there is nothing to turn on")

    w:target(mage)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "not hidden any more")
    local thug = w:addMob("Thug", { distance = 4, engaged = true })
    w:mouseover(thug)
    w:advance(0.3)
    w:cast(CLAP, { hits = { thug } })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "the enemy under the mouse is counted, the mage is left out")
    w:mouseover(nil)
    w:leaveCombat()
    w:advance(0.5)
    eq((ns.SightProbe()), true, "it holds until a nameplate is seen")

    w:showPlate(mage)
    mage.engaged = true
    w:enterCombat()
    w:advance(0.5)
    eq((ns.SightProbe()), false, "one is")
    eq(w:icon("ActionButton1"), nil, "and the enemies are seen: none within reach")
    local sight = ns.db.report.sight
    eq(sight.blind.unseen, 1)
    eq(sight.blind.back, 1)
    check(Last(sight.notes):find("no enemy has a nameplate, though your target is within 10 yards and the setting "
        .. "reads on", 1, true), Last(sight.notes))
    w:slash("debug")
    check(w:drain():find("When they are off: on (on). Enemies seen by them: yes.", 1, true))
    Clean(w)
end)

test("the saved report says what was seen of nameplates in each kind of place", function()
    local w, ns = Warband()
    local bandit = Foe(w, "Bandit", 3)
    w:target(bandit)
    w:enterCombat()
    w:advance(1)
    w:leaveCombat()
    local sight = ns.db.report.sight
    local world = sight.fights.none
    eq(world.n, 1)
    eq(world.plates, 1, "an enemy's nameplate was seen in it")
    eq(world.off, 0)
    w:kill(bandit)
    w:hidePlate(bandit)

    w:enterInstance("party")
    local guard = w:addMob("Guard", { distance = 3, engaged = true })
    w:target(guard)
    w:enterCombat()
    w:advance(1)
    w:fire("FORBIDDEN_NAME_PLATE_UNIT_ADDED", "nameplate9")
    w:leaveCombat()
    local dungeon = sight.fights.party
    eq(dungeon.n, 1)
    eq(dungeon.plates, 0, "none in the dungeon")
    eq(dungeon.events, 0)
    eq(sight.forbidden, 1, "and one the addon may not touch")
    guard.engaged = true
    w:enterCombat()
    w:showPlate(guard)
    w:advance(1)
    w:leaveCombat()
    eq(dungeon.n, 2)
    eq(dungeon.plates, 1)
    eq(dungeon.events, 1)
    eq(world.n, 1)

    -- A fight that began with the setting off.
    w:slash("nameplates off")
    w:setPlates(false)
    w:drain()
    w:enterCombat()
    w:advance(1)
    w:leaveCombat()
    eq(dungeon.n, 3)
    eq(dungeon.off, 1)
    Clean(w)
end)

test("/se help says that the icon shows the likelier answer where the game's signs contradict each other", function()
    local w = Talkative()
    local text = Answer(w, "help")
    check(text:find("Where the game's signs about your last cast contradict each other, the icon shows the likelier "
        .. "answer,\n    and is put right as soon as the game settles it.", 1, true), text)
    check(not text:lower():find("question mark", 1, true), "no mark for not knowing is spoken of: " .. text)
    check(not text:find("shows no icon while", 1, true), "nor a button left bare for it: " .. text)
    Clean(w)
end)

test("the game's Cooldown Manager is none of the addon's business: nothing of it is read, changed or spoken of", function()
    -- What 0.5.19 and 0.5.20 saved for it is dropped.
    local saved = Seasoned()
    saved.manager = "on"
    saved.borrowed = { ["Player-1-0001"] = false }
    local w, ns, boar = Talkative({ saved = saved })
    eq(ns.db.manager, nil)
    eq(ns.db.borrowed, nil)
    -- A game that has one, switched off: it stays as it is through a fight,
    -- and none of its frames is looked for (Clean fails a scenario that reads
    -- a global the game does not have, and this one has no such frames).
    w.cvars.cooldownViewerEnabled = "0"
    w:cast(REND)
    w:advance(3)
    w:leaveCombat()
    w:advance(3)
    eq(w.cvars.cooldownViewerEnabled, "0", "the game's switch for it is left alone")
    eq(w.platesAsked, 0, "no setting of the game's was asked to be changed")
    eq(ns.db.report.tracker, nil, "and the saved report has nothing on it")
    w:drain()
    -- There is no command for it, and nothing speaks of it.
    Replies(w, "tracker", "There is no command \"/se tracker\". Type /se to list the commands.")
    Replies(w, "tracker on", "There is no command \"/se tracker\". Type /se to list the commands.")
    Replies(w, "cooldowns", "There is no command \"/se cooldowns\". Type /se to list the commands.")
    for _, command in ipairs({ "help", "debug", "list" }) do
        local text = Answer(w, command)
        check(not text:find("Cooldown Manager", 1, true), "/se " .. command .. " speaks of it: " .. text)
        check(not text:find("/se tracker", 1, true), "/se " .. command .. " names /se tracker: " .. text)
    end
    eq(ns.SetManager, nil)
    eq(ns.KeepManager, nil)
    eq(ns.AskTracker, nil)
    Clean(w)
end)

--------------------------------------------------------------------------------
-- The best guess: the game said two things about one cast
--------------------------------------------------------------------------------

--- A cast of Rend (or of `spell`) at the boar that the game says two things
--- about, so that the best guess is `guess`. For "landed", somebody's attack
--- is dodged in the very frame the cast lands. For "missed", the cast is
--- dodged, and somebody else's effect lands on the boar a frame later. Both
--- go by the skill being known to show in the frame of its cast.
local function Doubtful(w, boar, guess, spell)
    if guess == "landed" then
        w:said(boar, "DODGE")
        w:cast(spell or REND)
    else
        w:cast(spell or REND, { miss = true, word = "DODGE" })
        w:advance(0.05)
        w:applyAura(boar, "Mortal Wounds", 10, false)
    end
end

test("best guess: a change in the very frame of the cast is taken for the landing", function()
    for _, first in ipairs({ "word", "cast" }) do
        local w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
        eq(w:icon("ActionButton1"), "check")
        -- Somebody's attack on the boar is dodged in the very frame your Rend
        -- lands. The game does not say whose attack was dodged.
        if first == "word" then
            w:said(boar, "DODGE")
        end
        w:cast(REND)
        if first == "cast" then
            w:said(boar, "DODGE")
        end
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", "the " .. first .. " first: the frame of the cast is where a landing shows")
        eq(w:overlay("ActionButton1"):IsVisible(), true, "the button is not left bare for it")
        eq(w:icon("ActionButton2"), "check", "Sunder Armor has nothing to do with it")
        Guessed(ns, "Rend", "landed", "and /se debug says that it is a guess")
        local landed, nothing, frame = Guesses(ns, "frame")
        eq(landed, 1)
        eq(nothing, 0)
        eq(frame, 1)
        check(Last(ns.db.report.guesses.last):find("Rend: taken to have landed (the change came in the very frame of "
            .. "the cast)", 1, true), Last(ns.db.report.guesses.last))
        check(Last(ns.db.report.casts):find("Rend (debuff, hidden, waited for a report): unsure, 0.00s after the cast; "
            .. "the game said DODGE", 1, true), Last(ns.db.report.casts))
        eq(ns.db.report.verdicts.unsure, 1, "the cast itself stays one the game gave two answers about")
        eq(ns.db.report.verdicts.changed, nil)
        eq(ns.db.report.verdicts.missed, nil)
        eq(ns.db.learned.Rend.casts, 12, "it is counted neither against Rend, the " .. first .. " first")
        eq(ns.db.learned.Rend.hits, 12, "nor for it")
        w:slash("debug")
        local text = w:drain()
        check(text:find("holding a spell: 2, showing an icon: 2. Enabled:", 1, true), text)
        check(text:find("Best guesses about a cast the game said two things of: 1 taken to have landed, 0 to have left "
            .. "nothing.", 1, true), text)
        w:advance(20)
        eq(w:icon("ActionButton1"), "cross", "for the 21 seconds of that Rend")
        w:advance(1.5)
        eq(w:icon("ActionButton1"), "check", "and no longer")
        Clean(w)
    end
end)

test("best guess: a change in another frame than the cast is taken for something else", function()
    -- Your Rend is dodged, and a frame later somebody else's effect lands on
    -- the boar. A Rend that lands shows in the frame of its cast.
    local w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
    w:cast(REND, { miss = true, word = "DODGE" })
    w:advance(0.05)
    w:applyAura(boar, "Mortal Wounds", 10, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the word was the cast's answer, by the best guess")
    eq(w:overlay("ActionButton1"):IsVisible(), true, "the button is not left bare for it")
    Guessed(ns, "Rend", "missed")
    local landed, nothing, late = Guesses(ns, "late")
    eq(landed, 0)
    eq(nothing, 1)
    eq(late, 1)
    check(Last(ns.db.report.guesses.last):find("Rend: taken to have left nothing (the change came in another frame "
        .. "than the cast)", 1, true), Last(ns.db.report.guesses.last))
    eq(ns.db.report.verdicts.unsure, 1)
    eq(ns.db.report.verdicts.missed, nil, "no plain miss either: nothing is learned from the cast")
    eq(ns.db.learned.Rend.casts, 12)
    eq(ns.db.learned.Rend.hits, 12)
    w:slash("debug")
    local text = w:drain()
    check(text:find("Best guesses about a cast the game said two things of: 0 taken to have landed, 1 to have left "
        .. "nothing.", 1, true), text)
    w:advance(20)
    eq(w:icon("ActionButton1"), "check")
    Guessed(ns, "Rend", "missed", "a guess for as long as the Rend would run")
    w:advance(1.5)
    eq(Booked(ns, "Rend"), nil, "and after that there is none either way")
    eq(w:icon("ActionButton1"), "check")
    Clean(w)

    -- The landing itself can come a frame late, once in a long while, and
    -- then the guess is the wrong one. It is put right by what settles it:
    -- here the next cast, which plainly lands on top.
    w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
    w:said(boar, "DODGE")
    w:cast(REND, { travel = 0.05 })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    Guessed(ns, "Rend", "missed")
    w:advance(1.5)
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    check(not Booked(ns, "Rend").how:find("guess", 1, true), Booked(ns, "Rend").how)
    Clean(w)

    -- Two frames after the cast its moment is over: the word was its
    -- answer, plainly, and there is nothing to guess.
    w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
    w:cast(REND, { miss = true })
    w:advance(0.1)
    w:applyAura(boar, "Mortal Wounds", 10, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "by the game's word")
    eq(Booked(ns, "Rend"), nil, "no Rend in the books")
    eq(ns.db.report.verdicts.missed, 1)
    eq(ns.db.report.guesses, nil, "and no guess was made")
    Clean(w)
end)

test("best guess: a later cast that lands with nothing said against it is believed over the guess", function()
    for _, guess in ipairs({ "landed", "missed" }) do
        local w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
        Doubtful(w, boar, guess)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), guess == "landed" and "cross" or "check", "taken to have " .. guess)
        Guessed(ns, "Rend", guess)
        w:advance(3)
        w:cast(REND)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", "this one is plain, whichever way the guess went: " .. guess)
        check(not Booked(ns, "Rend").how:find("guess", 1, true), "and no guess any more: " .. Booked(ns, "Rend").how)
        w:advance(20)
        eq(w:icon("ActionButton1"), "cross", "and its own 21 seconds are known")
        w:advance(1.5)
        eq(w:icon("ActionButton1"), "check")
        eq(ns.db.report.verdicts.unsure, 1)
        eq(ns.db.report.verdicts.changed, 1)
        Clean(w)
    end
end)

test("best guess: a later cast the game calls a miss leaves the guess where it was", function()
    for _, guess in ipairs({ "landed", "missed" }) do
        local w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
        local icon = guess == "landed" and "cross" or "check"
        Doubtful(w, boar, guess)
        w:advance(3)
        eq(w:icon("ActionButton1"), icon)
        w:cast(REND, { miss = true })
        w:advance(0.3)
        eq(w:icon("ActionButton1"), icon, "a miss says nothing of the cast before it")
        Guessed(ns, "Rend", guess, "the guess stands as it was")
        eq(ns.db.report.verdicts.missed, 1)
        w:advance(17.5)
        eq(w:icon("ActionButton1"), icon, "for as long as the first Rend would run")
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "check", "and no longer: the cast that missed started no timer")
        eq(Booked(ns, "Rend"), nil)
        Clean(w)
    end
end)

test("best guess: a doubtful cast on top of a running effect keeps the red X for as long as the old one lasts, whatever the guess", function()
    for _, guess in ipairs({ "landed", "missed" }) do
        local w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
        local icon = guess == "landed" and "cross" or "check"
        w:cast(REND)
        w:advance(10)
        eq(w:icon("ActionButton1"), "cross")
        Doubtful(w, boar, guess)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", "renewed or not, Rend is on the boar for another 11 seconds")
        Guessed(ns, "Rend", guess)
        w:advance(10)
        eq(w:icon("ActionButton1"), "cross", "to the end of the first one's time")
        w:advance(1)
        eq(w:icon("ActionButton1"), icon, "from here on it is only there if the second cast landed: taken to have " .. guess)
        w:advance(9.3)
        eq(w:icon("ActionButton1"), icon)
        w:advance(0.7)
        eq(w:icon("ActionButton1"), "check", "and after the second one's time it is gone either way")
        Clean(w)
    end
end)

test("best guess: with an effect that stacks, the guess says how many times over it is on", function()
    for _, guess in ipairs({ "landed", "missed" }) do
        local w, ns, boar = Party(nil, SUNDER, REND)
        w:applyAura(boar, "Mortal Wounds", 60, false) -- somebody else's, renewed further down
        -- Three casts that show in the frame they are announced in: from
        -- here on that is where a Sunder Armor is known to show.
        for _ = 1, 3 do
            w:cast(SUNDER)
            w:advance(1.5)
        end
        eq(Stacks(ns, "Sunder Armor"), 3)
        -- The fourth cast is in doubt: three or four, and another cast still
        -- adds one either way.
        Doubtful(w, boar, guess, SUNDER)
        w:advance(1.5)
        eq(w:icon("ActionButton1"), "check", "three stacks or four: the answer is the same")
        Guessed(ns, "Sunder Armor", guess)
        -- The next is plain. Four or five now, and the guess decides it.
        w:cast(SUNDER)
        w:advance(1.5)
        eq(Stacks(ns, "Sunder Armor"), 5, "the books hold the greater count")
        eq(w:icon("ActionButton1"), guess == "landed" and "cross" or "check",
            "five stacks if the cast in doubt landed and four if not: it is taken to have " .. guess)
        Guessed(ns, "Sunder Armor", guess, "the count is still a guess, and the same one")
        -- And one more: five either way.
        w:cast(SUNDER)
        w:advance(1.5)
        eq(w:icon("ActionButton1"), "cross", "five stacks whichever it was")
        check(not Booked(ns, "Sunder Armor").how:find("guess", 1, true), Booked(ns, "Sunder Armor").how)
        w:advance(27)
        eq(w:icon("ActionButton1"), "cross", "for the 30 seconds of the last cast")
        w:advance(2)
        eq(w:icon("ActionButton1"), "check")
        Clean(w)
    end

    -- The cast is dodged, and the change a frame later is an effect of
    -- somebody else's that was not on the boar before. Where the game shows
    -- that an effect was added, that would be a first stack if it were the
    -- cast landing: one stack then, or the three there were. It is taken
    -- for something else, so the three stand, and the next casts add to them.
    local w, ns, boar = Party(nil, SUNDER, REND)
    for _ = 1, 3 do
        w:cast(SUNDER)
        w:advance(1.5)
    end
    Doubtful(w, boar, "missed", SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "three of five")
    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "four of five")
    Guessed(ns, "Sunder Armor", "missed")
    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross", "five of five, by the guess that the three were still there")
    Clean(w)
end)

test("best guess: the first stack in doubt leaves the count a guess until the last stack is on either way", function()
    local w, ns, boar = Party(nil, SUNDER, REND)
    -- Nothing is known yet of when a Sunder Armor shows: the cast is taken
    -- to have landed, as casts do more often than not.
    w:said(boar, "DODGE")
    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "none or one of five: another cast does something either way")
    Guessed(ns, "Sunder Armor", "landed")
    eq(select(3, Guesses(ns, "untimed")), 1)
    for cast = 2, 4 do
        w:cast(SUNDER)
        w:advance(1.5)
        eq(w:icon("ActionButton1"), "check", (cast - 1) .. " or " .. cast .. " of five")
    end
    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross", "four or five of five: the first is taken to have landed, which makes five")
    Guessed(ns, "Sunder Armor", "landed")
    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross", "five either way")
    check(not Booked(ns, "Sunder Armor").how:find("guess", 1, true), Booked(ns, "Sunder Armor").how)
    Clean(w)
end)

test("best guess: out of the fight the enemy's effects are read, and that is believed over the guess", function()
    for _, case in ipairs({
        { truth = "landed", guess = "landed" }, -- it landed, as somebody's attack was dodged in that frame
        { truth = "missed", guess = "landed" }, -- it was dodged, and somebody's effect landed in that very frame
        { truth = "landed", guess = "missed" }, -- it showed a frame late, as somebody's attack was dodged
        { truth = "missed", guess = "missed" }, -- it was dodged, and somebody's effect landed a frame later
    }) do
        local what = "it " .. case.truth .. ", and was taken to have " .. case.guess
        local w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
        if case.truth == "landed" then
            w:said(boar, "DODGE")
            w:cast(REND, { travel = case.guess == "missed" and 0.05 or nil })
        else
            w:cast(REND, { miss = true, word = "DODGE" })
            if case.guess == "missed" then
                w:advance(0.05)
            end
            w:applyAura(boar, "Mortal Wounds", 10, false)
        end
        w:advance(1)
        eq(w:icon("ActionButton1"), case.guess == "landed" and "cross" or "check", what)
        Guessed(ns, "Rend", case.guess, what)
        w:leaveCombat()
        w:advance(1)
        eq(w:icon("ActionButton1"), case.truth == "landed" and "cross" or "check", "read off the boar: " .. what)
        local booked = Booked(ns, "Rend")
        check(not (booked and booked.how:find("guess", 1, true)), "no guess any more: " .. what)
        Clean(w)
    end
end)

test("best guess, area: an enemy in doubt counts as the guess has it", function()
    -- The clap lands on all three, and in that moment someone's attack on
    -- the first kobold is dodged.
    local w, ns, mobs = Pack({ saved = Framed() })
    w:addPartyMember("Warrior", { target = mobs[1] })
    w:advance(0.3)
    w:said(mobs[1], "DODGE")
    w:cast(CLAP, { hits = mobs })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "two carry it, and the third is taken to: nobody is left to use it on")
    -- One of the others loses it: the half circle.
    w:kill(mobs[2])
    local fresh = w:addMob("Kobold 4")
    fresh.engaged = true
    w:showPlate(fresh)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "partial", "two carry it and one does not")
    Clean(w)

    -- The clap misses the first kobold, on which somebody else's effect
    -- lands a frame later: that one is taken to be without it.
    w, ns, mobs = Pack({ saved = Framed() })
    w:addPartyMember("Warrior", { target = mobs[1] })
    w:advance(0.3)
    w:cast(CLAP, { hits = { mobs[2], mobs[3] } })
    w:said(mobs[1], "MISS")
    w:advance(0.05)
    w:applyAura(mobs[1], "Mortal Wounds", 10, false)
    w:advance(0.5)
    eq(ns.db.report.verdicts.unsure, 1)
    eq(w:icon("ActionButton1"), "partial", "two carry it, and the first is taken not to")
    Clean(w)
end)

test("best guess: with no enemy targeted, an enemy in doubt counts as the guess has it", function()
    for _, guess in ipairs({ "landed", "missed" }) do
        local w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
        Doubtful(w, boar, guess)
        w:advance(0.5)
        w:target(nil)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), guess == "landed" and "cross" or "check",
            "the one enemy of the fight is taken to " .. (guess == "landed" and "carry Rend" or "be without Rend"))
        local wolf = w:addMob("Wolf")
        wolf.engaged = true
        w:showPlate(wolf)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "check", "the wolf has none: there is somebody to use it on")
        Clean(w)
    end
end)

test("best guess: the button keeps one of the three icons that were picked, and is never left bare", function()
    --- The button's entry, and the picture drawn on it.
    local function Drawn(w, ns)
        local frame = w:overlay("ActionButton1")
        for i = 1, #ns.buttons do
            if ns.buttons[i].frame == ActionButton1 or ns.buttons[i].overlay == frame then
                return ns.buttons[i], frame.textures[1].path
            end
        end
    end
    for _, guess in ipairs({ "landed", "missed" }) do
        local w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
        w:slash("icon green ring")
        w:slash("icon red stop")
        w:drain()
        eq(ns.db.icons.none, "ring")
        eq(ns.db.icons.all, "stop")
        Doubtful(w, boar, guess)
        w:advance(0.5)
        local state = guess == "landed" and "all" or "none"
        local entry, path = Drawn(w, ns)
        eq(entry.state, state, "one of the three results, taken to have " .. guess)
        eq(w:overlay("ActionButton1"):IsVisible(), true, "and its icon is drawn")
        eq(path, ns.Icons.Texture(state), "the one that was picked for it")
        -- And after a change to how the icons look.
        ns.Relayout()
        w:advance(0.1)
        eq(w:overlay("ActionButton1"):IsVisible(), true, "still drawn after the icons were laid out again")
        for _, result in ipairs(ns.Icons.STATES) do
            check(result.key ~= "unsure", "there is no fourth result to pick an icon for")
        end
        Clean(w)
    end
end)

test("best guess: where your effects can be counted, the count says which it was, and nothing is guessed", function()
    for _, truth in ipairs({ "landed", "landed first", "missed" }) do
        local w, ns, boar = Simple({ combatAuras = "ids" })
        w:cast(REND) -- the count is seen to go up, and is believed from here on
        w:advance(22)
        eq(w:icon("ActionButton1"), "check")
        if truth == "landed first" then
            -- Counted already when the word comes, a frame after the cast.
            w:cast(REND)
            w:advance(0.05)
            w:said(boar, "DODGE")
            truth = "landed"
        else
            w:said(boar, "DODGE")
        end
        if truth == "landed" then
            if not Booked(ns, "Rend") then
                w:cast(REND)
            end
        else
            w:cast(REND, SILENT_MISS)
            w:applyAura(boar, "Mortal Wounds", 10, false)
        end
        w:advance(0.3)
        eq(w:icon("ActionButton1"), truth == "landed" and "cross" or "check", "counted: it " .. truth)
        w:advance(3.2)
        eq(w:icon("ActionButton1"), truth == "landed" and "cross" or "check")
        eq(ns.db.report.verdicts.unsure, nil, "the count is an answer of its own")
        local booked = Booked(ns, "Rend")
        check(not (booked and booked.how:find("best guess", 1, true)), "counted, so not in the books as a guess: "
            .. tostring(booked and booked.how))
        Clean(w)
    end

    -- A skill known to show in the frame of its cast, a landing that shows a
    -- frame late, and the game's word for a dodge in between: the best guess
    -- would be that the cast left nothing. The count says it landed, whether
    -- it is made before the word comes or after.
    for _, order in ipairs({ "the word first", "the count first" }) do
        local w, ns, boar = Simple({ combatAuras = "ids", saved = Framed() })
        w:cast(REND)
        w:advance(22)
        eq(w:icon("ActionButton1"), "check")
        w:cast(REND, { travel = 0.05 })
        if order == "the word first" then
            w:said(boar, "DODGE")
            w:advance(0.05)
        else
            w:advance(0.05)
            w:said(boar, "DODGE")
        end
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", order .. ": counted, so it is there")
        w:advance(3)
        eq(w:icon("ActionButton1"), "cross", order .. ": and stays")
        Clean(w)
    end
end)

test("best guess: another player's cast of a shared skill that is seen to land is believed over the guess", function()
    local w, ns, boar, warrior = Party({ saved = Framed() }, REND, SUNDER)
    w:slash("anyone Rend")
    w:drain()
    w:cast(REND, { miss = true, word = "DODGE" })
    w:advance(0.05)
    w:applyAura(boar, "Mortal Wounds", 10, false)
    w:advance(1)
    eq(w:icon("ActionButton1"), "check")
    Guessed(ns, "Rend", "missed")
    w:partyCast(warrior, REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "theirs is on the boar now, whatever became of yours")
    eq(Booked(ns, "Rend").how, "another player's")
    Clean(w)
end)

test("best guess: a cast the game said two things about teaches nothing of how soon the skill shows", function()
    for _, how in ipairs({ "the word first", "the cast first", "a frame apart", "the word a frame after",
        "the change and the word a frame after" }) do
        local w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
        local learned = ns.db.learned["Rend"]
        local prompt, tardy, instant = learned.prompt, learned.tardy, learned.instant
        local guess = "landed"
        if how == "the word first" then
            Doubtful(w, boar, "landed")
        elseif how == "the cast first" then
            w:cast(REND)
            w:said(boar, "DODGE")
        elseif how == "a frame apart" then
            Doubtful(w, boar, "missed")
            guess = "missed"
        elseif how == "the word a frame after" then
            -- The change was taken for the landing, and counted as one that
            -- showed in the frame of its cast, before the word came: that is
            -- taken back.
            w:cast(REND)
            w:advance(0.05)
            eq(ns.db.learned["Rend"].instant, instant + 1, "counted until the word comes")
            w:said(boar, "DODGE")
        else
            -- And one that showed a frame after its cast is taken back as
            -- that: not out of the ones that showed in the frame itself.
            w:cast(REND, { travel = 0.05 })
            w:advance(0.05)
            eq(ns.db.learned["Rend"].prompt, prompt + 1, "counted until the word comes")
            eq(ns.db.learned["Rend"].instant, instant)
            w:said(boar, "DODGE")
            guess = "missed"
        end
        w:advance(0.5)
        Guessed(ns, "Rend", guess, how)
        learned = ns.db.learned["Rend"]
        eq(learned.prompt, prompt, how .. ": the change is not known to be the cast, so it is no landing that showed at once")
        eq(learned.tardy, tardy, how .. ": nor one that showed late")
        eq(learned.instant, instant, how .. ": nor one in the very frame of the cast")
        -- A cast that plainly lands counts as it always did.
        w:advance(25)
        w:cast(REND)
        w:advance(0.5)
        learned = ns.db.learned["Rend"]
        eq(learned.prompt, prompt + 1, how .. ": the next plain landing is counted")
        eq(learned.instant, instant + 1, how .. ": as one in the frame of its cast")
        eq(learned.tardy, tardy)
        Clean(w)
    end
end)

test("best guess: a cast in doubt on top of every stack keeps the red X for as long as the stacks last, whatever the guess", function()
    for _, guess in ipairs({ "landed", "missed" }) do
        local w, ns, boar = Party({ saved = Framed() }, SUNDER, REND)
        w:applyAura(boar, "Mortal Wounds", 60, false) -- somebody else's, renewed further down
        for _ = 1, 5 do
            w:cast(SUNDER)
            w:advance(1.5)
        end
        eq(w:icon("ActionButton1"), "cross", "five of five")
        -- 7.5 seconds in: the five run to 36, and a sixth cast would have
        -- them run to 37.5.
        Doubtful(w, boar, guess, SUNDER)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", guess .. ": five either way, for as long as the five were going to last")
        Guessed(ns, "Sunder Armor", guess)
        w:advance(27.5)
        eq(w:icon("ActionButton1"), "cross", guess .. ": to the end of their time")
        w:advance(1)
        eq(w:icon("ActionButton1"), guess == "landed" and "cross" or "check",
            guess .. ": past it, the guess says whether the cast gave them more time")
        w:advance(1.5)
        eq(w:icon("ActionButton1"), "check", guess .. ": and past that there is nothing either way")
        Clean(w)
    end
end)

test("best guess: of two casts in doubt one after the other, the second goes by the guess about the first", function()
    -- The first is taken to have landed, and the second, three seconds on,
    -- to have left nothing: the Rend of the first is taken to run its time.
    local w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
    Doubtful(w, boar, "landed")
    w:advance(3)
    eq(w:icon("ActionButton1"), "cross")
    Doubtful(w, boar, "missed")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "the first one's Rend is taken to be there still")
    Guessed(ns, "Rend", "missed", "it is the second cast that the books are in doubt about now")
    w:advance(17)
    eq(w:icon("ActionButton1"), "cross", "to the end of the first one's time")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "and the second is taken to have added nothing to that")
    Clean(w)

    -- The other way round: nothing from the first, and 21 seconds from the second.
    w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
    Doubtful(w, boar, "missed")
    w:advance(3)
    eq(w:icon("ActionButton1"), "check")
    Doubtful(w, boar, "landed")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(20)
    eq(w:icon("ActionButton1"), "cross", "past the first one's time, for as long as the second runs")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)

    -- Neither: nothing all along.
    w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
    Doubtful(w, boar, "missed")
    w:advance(3)
    Doubtful(w, boar, "missed")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")
    Guessed(ns, "Rend", "missed")
    Clean(w)

    -- The same with stacks: three for sure, and then two casts in doubt.
    for _, guess in ipairs({ "landed", "missed" }) do
        w, ns, boar = Party(nil, SUNDER, REND)
        w:applyAura(boar, "Mortal Wounds", 60, false) -- somebody else's, renewed further down
        for _ = 1, 3 do
            w:cast(SUNDER)
            w:advance(1.5)
        end
        for _ = 1, 2 do
            Doubtful(w, boar, guess, SUNDER)
            w:advance(1.5)
        end
        eq(w:icon("ActionButton1"), guess == "landed" and "cross" or "check",
            "three, four or five of five: both are taken to have " .. guess)
        w:cast(SUNDER)
        w:advance(1.5)
        eq(w:icon("ActionButton1"), guess == "landed" and "cross" or "check",
            "this one landed: " .. (guess == "landed" and "five either way now" or "four, by the guess"))
        w:cast(SUNDER)
        w:advance(1.5)
        eq(w:icon("ActionButton1"), "cross", "five whichever it was")
        Clean(w)
    end
end)

test("best guess, area: a cast in doubt on one enemy is not held against the skill for the silence of the others", function()
    local w, ns, mobs = Pack({ saved = Seasoned() })
    local learned = ns.db.learned["Thunder Clap"]
    local casts, hits = learned.casts, learned.hits
    -- Something changes on the first kobold as you clap, the game calls an
    -- attack on it dodged, and nothing shows on the other two.
    w:said(mobs[1], "DODGE")
    w:cast(CLAP, { hits = { mobs[1] } })
    w:advance(4)
    eq(ns.db.report.verdicts.unsure, 1)
    eq(learned.casts, casts, "it may have landed on the first: the cast says nothing of the skill")
    eq(learned.hits, hits)
    Clean(w)
end)

test("best guess, area: an enemy in doubt that is immune to the skill is no reason to cast", function()
    local w, ns, mobs = Pack({ saved = Seasoned() })
    w:slash("immune thunder clap") -- the first kobold's kind, on your say-so
    w:drain()
    w:advance(0.3)
    w:said(mobs[1], "DODGE")
    w:cast(CLAP, { hits = mobs })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "the other two carry it, and the first never will or does already")
    Clean(w)
end)

test("best guess, area: an enemy in doubt that is out of reach counts as the guess has it where icons show on every skill", function()
    local w, ns = Warband()
    local mage = Foe(w, "Bandit Mage", 6)
    w:target(mage)
    w:enterCombat()
    w:advance(0.5)
    w:said(mage, "DODGE")
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "within reach, and taken to carry it")
    eq(select(1, Guesses(ns, "untimed")), 1)
    mage.distance = 20
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "out of reach: Thunder Clap can do nothing right now")
    w:slash("usable off")
    w:drain()
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "shown on every skill: judged as if it were within reach, by the same guess")
    Clean(w)
end)

test("best guess: a skill that is taken to land on your say-so is not put in doubt by a word", function()
    local w, ns, boar = Simple({ saved = Proven() })
    w:slash("track heroic strike")
    w:drain()
    w:cast(REND) -- the boar is heard from
    w:advance(0.5)
    for _ = 1, 2 do
        w:cast(HEROIC)
        w:advance(3.8)
    end
    -- From here on Heroic Strike is taken to land. Something changes on the
    -- boar as it is cast, and the game calls an attack on the boar dodged.
    w:said(boar, "DODGE")
    w:cast(HEROIC)
    w:applyAura(boar, "Mortal Wounds", 10, false)
    w:advance(4)
    eq(w:icon("ActionButton2"), "cross", "as you asked: it is there whatever is seen")
    check(Last(ns.db.report.casts):find("taken to land on your say-so): changed", 1, true), Last(ns.db.report.casts))
    eq(ns.db.report.verdicts.unsure, nil)
    Clean(w)
end)

test("immune: a change in the moment of the word is no proof that the enemy takes a skill that lands on your say-so", function()
    local w, ns, boar = Simple({ saved = Proven() })
    w:slash("track heroic strike")
    w:drain()
    w:cast(REND) -- the boar is heard from
    w:advance(0.5)
    for _ = 1, 2 do
        w:cast(HEROIC)
        w:advance(3.8)
    end
    -- From here on Heroic Strike is taken to land. The game calls the boar
    -- immune as it is cast, and something else changes on the boar in that
    -- moment. The cast stands, as you asked, but the change is not counted
    -- as the boar having been seen to carry the effect.
    w:said(boar, "IMMUNE")
    w:cast(HEROIC)
    w:applyAura(boar, "Mortal Wounds", 10, false)
    w:advance(4)
    check(Last(ns.db.report.casts):find("taken to land on your say-so): changed", 1, true), Last(ns.db.report.casts))
    eq(Kept(ns, "Heroic Strike", boar), nil)
    -- So the next time the game calls it immune, that counts against its
    -- kind like any first time.
    w:advance(30)
    w:said(boar, "IMMUNE")
    w:cast(HEROIC)
    w:advance(4)
    local kept = Kept(ns, "Heroic Strike", boar)
    check(kept, "kept of its kind")
    eq(kept.seen, 1)
    eq(kept.passes, nil, "not as an immunity that comes and goes")
    eq(w:icon("ActionButton2"), "cross", "immune: casting it again does nothing")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Charges are not stacks
--------------------------------------------------------------------------------

local RETALIATION, SHIELD, ROT = 20230, 324, 905

--- A world with Retaliation on the first button: a buff on you with thirty
--- charges, which shows how many of them are left where an effect that stacks
--- shows how many times over it is on. Lightning Shield, three charges that
--- casting it again fills up, is on the second, and Creeping Rot, which goes
--- on a target up to three times though nothing says so, on the third. The
--- game's own data has all three as effects that go on once.
local function Retaliating(options, saved)
    local w = World(options)
    w:addSpell(RETALIATION, {
        name = "Retaliation", selfOnly = true,
        description = "Instantly counterattack any enemy that strikes you in melee for 15 sec. A maximum of 30 "
            .. "attacks will cause retaliation.",
        effect = { buff = true, duration = 15, charges = 30 },
    })
    w:addSpell(SHIELD, {
        name = "Lightning Shield", selfOnly = true,
        description = "The caster is surrounded by 3 balls of lightning. Lasts 10 min.",
        effect = { buff = true, duration = 600, charges = 3 },
    })
    w:addSpell(ROT, {
        name = "Creeping Rot", harmful = true,
        description = "Rots the target for 12 sec.",
        effect = { duration = 12, stacks = 3 },
    })
    w:addButton("ActionButton1", 1, RETALIATION)
    w:addButton("ActionButton2", 2, SHIELD)
    w:addButton("ActionButton3", 3, ROT)
    local ns = w:load(saved or Proven())
    w:advance(0.3)
    return w, ns
end

--- The most times over the addon takes a spell's effect to go.
local function Most(ns, spellID)
    return ns.Spells:Stacking(ns.Spells:Get(spellID, ns.Now()))
end

test("charges: a buff with charges is there or not, however many of them are left", function()
    for _, game in ipairs({ "the game says it goes on once", "the game says nothing" }) do
        local w, ns = Retaliating(game == "the game says nothing" and { maxStacks = "none" } or nil)
        eq(w:icon("ActionButton1"), "check", "not on yet")
        w:cast(RETALIATION)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", game .. ": on, with all thirty")
        w:spendCharge(w.player, "Retaliation")
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", game .. ": on, with twenty-nine left")
        w:spendCharge(w.player, "Retaliation", 10)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", game .. ": and with nineteen")
        local learned = ns.db.learned.Retaliation
        eq(learned.charges, true, game .. ": the number went down while the buff stayed, so it counts charges")
        eq(learned.stacks, nil, game .. ": and is no number of stacks")
        eq(Most(ns, RETALIATION), nil, game .. ": the effect does not stack")
        w:advance(15)
        eq(w:icon("ActionButton1"), "check", game .. ": run out")
        -- The next time, with three blows answered before the buff is read.
        w:cast(RETALIATION)
        w:spendCharge(w.player, "Retaliation", 3)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", game .. ": first read with twenty-seven left")
        eq(ns.db.learned.Retaliation.stacks, nil, game .. ": no number read is taken for stacks again")
        Clean(w)
    end
end)

test("charges: the game's own word that an effect goes on once is enough, before any charge is seen to go", function()
    -- An earlier session read thirty on it and never saw the number go down.
    local function Before()
        local saved = Proven()
        saved.version = 3
        saved.learned = { Retaliation = { buff = true, duration = 15, stacks = 30 } }
        return saved
    end
    local w, ns = Retaliating(nil, Before())
    eq(Most(ns, RETALIATION), nil, "the game has it as an effect that goes on once")
    w:cast(RETALIATION)
    w:spendCharge(w.player, "Retaliation", 3)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "twenty-seven of thirty is no three stacks short")
    eq(ns.db.report.spells.Retaliation.gameOnce, true, "and the saved report says that the game said so")
    Clean(w)

    -- A game with nothing to say of it: the thirty stand until the number is
    -- seen to go down, and that settles it.
    w, ns = Retaliating({ maxStacks = "none" }, Before())
    eq(Most(ns, RETALIATION), 30, "all there is to go by")
    w:cast(RETALIATION)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "thirty of thirty")
    eq(ns.db.report.spells.Retaliation.gameOnce, nil, "the saved report has no such word from the game")
    eq(ns.db.report.spells.Retaliation.gameStacks, false, "only that it gave no number")
    w:spendCharge(w.player, "Retaliation")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "one fewer on the same buff: charges")
    eq(Most(ns, RETALIATION), nil)
    Clean(w)

    -- A game that can be asked and names no number for it has it as going on
    -- once just the same.
    w, ns = Retaliating({ maxStacks = "words" }, Before())
    eq(Most(ns, RETALIATION), nil, "asked, and no stacks named")
    w:cast(RETALIATION)
    w:spendCharge(w.player, "Retaliation", 3)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "twenty-seven of thirty is no three stacks short here either")
    eq(ns.db.report.spells.Retaliation.gameOnce, true)
    eq(ns.db.report.spells.Retaliation.gameStacks, false)
    Clean(w)
end)

test("charges: an effect the game has as going on once counts as stacking once it is seen to gain a stack", function()
    local w, ns = Retaliating()
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    -- Twice over when it is first read: that could be two charges.
    for _ = 1, 2 do
        w:applyAura(boar, "Creeping Rot", 12, true, nil, nil, { stacks = 3 })
    end
    w:advance(0.5)
    eq(ns.db.learned["Creeping Rot"].stacks, 2, "read twice over")
    eq(Most(ns, ROT), nil, "which the game's data does not bear out")
    eq(w:icon("ActionButton3"), "cross", "so it is there, and that is that")
    -- A third goes on while it is watched: the number went up, so it stacks.
    w:applyAura(boar, "Creeping Rot", 12, true, nil, nil, { stacks = 3 })
    w:advance(0.5)
    eq(ns.db.learned["Creeping Rot"].stacked, true)
    eq(Most(ns, ROT), 3, "three times over, seen to get there")
    eq(w:icon("ActionButton3"), "cross", "three of three")
    w:advance(13)
    w:cast(ROT)
    w:advance(0.5)
    eq(w:icon("ActionButton3"), "check", "one of three: another cast adds to it")
    Clean(w)
end)

test("charges: a number on another effect of the same name says nothing of the one before it", function()
    local w, ns = Retaliating()
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    for _ = 1, 3 do
        w:applyAura(boar, "Creeping Rot", 12, true, nil, nil, { stacks = 3 })
        w:advance(0.5)
    end
    eq(Most(ns, ROT), 3, "seen to go up to three")
    -- Taken off the boar and put on afresh within one frame: once over, but
    -- that is no three stacks running down to one.
    w:removeAura(boar, "Creeping Rot")
    w:applyAura(boar, "Creeping Rot", 12, true, nil, nil, { stacks = 3 })
    w:advance(0.5)
    eq(ns.db.learned["Creeping Rot"].charges, nil, "another effect: nothing went down")
    eq(Most(ns, ROT), 3)
    eq(w:icon("ActionButton3"), "check", "one of three")

    -- Retaliation first read with twenty-seven left, then gone and cast again
    -- within one frame: thirty on a new buff is no stack added to the old one.
    w:cast(RETALIATION)
    w:spendCharge(w.player, "Retaliation", 3)
    w:advance(0.5)
    w:removeAura(w.player, "Retaliation")
    w:cast(RETALIATION)
    w:advance(0.5)
    eq(ns.db.learned.Retaliation.stacked, nil, "another effect: nothing went up")
    eq(Most(ns, RETALIATION), nil)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("charges: a number that is filled up by casting again and then runs down counts charges all the same", function()
    local w, ns = Retaliating({ maxStacks = "none" })
    -- Two of the three are gone before the shield is first read.
    w:cast(SHIELD)
    w:spendCharge(w.player, "Lightning Shield", 2)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross", "on, with one ball left")
    -- Cast again, it has three: the number went up on the same buff.
    w:cast(SHIELD)
    w:advance(0.5)
    eq(ns.db.learned["Lightning Shield"].stacked, true, "which looks like stacks")
    eq(Most(ns, SHIELD), 3)
    eq(w:icon("ActionButton2"), "cross", "three of three: right either way")
    -- One goes: stacks do not do that.
    w:spendCharge(w.player, "Lightning Shield")
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross", "still on")
    eq(ns.db.learned["Lightning Shield"].charges, true)
    eq(ns.db.learned["Lightning Shield"].stacked, nil)
    eq(Most(ns, SHIELD), nil)
    -- And from then on a number going up says nothing.
    w:cast(SHIELD)
    w:advance(0.5)
    eq(Most(ns, SHIELD), nil)
    eq(w:icon("ActionButton2"), "cross")
    Clean(w)
end)

test("charges: the numbers an earlier version took for stacks are dropped when its settings are loaded", function()
    local function Saved(version)
        local saved = Proven()
        saved.version = version
        saved.learned = {
            Retaliation = { buff = true, duration = 15, stacks = 29, casts = 0, hits = 0 },
            ["Creeping Rot"] = { stacks = 3, casts = 5, hits = 5 },
        }
        return saved
    end
    -- Saved by 0.5.19: Retaliation read with twenty-nine charges left.
    local w, ns = Retaliating({ maxStacks = "none" }, Saved(2))
    eq(ns.db.version, 3)
    eq(ns.db.learned.Retaliation.stacks, nil, "dropped")
    eq(ns.db.learned.Retaliation.duration, 15, "what else was learned of the skill stays")
    eq(ns.db.learned["Creeping Rot"].stacks, nil, "and so is every other number read: it is read again")
    eq(ns.db.learned["Creeping Rot"].hits, 5)
    eq(Most(ns, RETALIATION), nil)
    w:cast(RETALIATION)
    w:spendCharge(w.player, "Retaliation")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "on with twenty-nine left: the red X, not the green check it used to show")
    Clean(w)

    -- What this version saved is kept.
    w, ns = Retaliating({ maxStacks = "none" }, Saved(3))
    eq(ns.db.learned["Creeping Rot"].stacks, 3)
    eq(Most(ns, ROT), 3)
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Told early: an effect that is about to run out
--------------------------------------------------------------------------------

--- What a session finds saved with the icons set to show an effect as gone
--- `seconds` before it runs out: on top of `saved`, or of reports that are
--- known to arrive.
local function Early(seconds, saved)
    saved = saved or Proven()
    saved.early = seconds
    return saved
end

test("early: unless it is asked for, the red X stays until the effect has run out", function()
    local w, ns = Simple()
    eq(ns.db.early, 0, "a new install waits for the end")
    w:cast(REND)
    w:advance(20.5)
    eq(w:icon("ActionButton1"), "cross", "half a second before Rend runs out")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "and once it has")
    Clean(w)
end)

test("early: set to a number of seconds, the green check shows that long before the effect runs out", function()
    for seconds = 1, 3 do
        local w, ns = Simple({ saved = Early(seconds) })
        eq(ns.db.early, seconds)
        w:cast(REND)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", "Rend is on the boar")
        w:advance(20 - seconds)
        eq(w:icon("ActionButton1"), "cross", "half a second more than " .. seconds .. " before it runs out")
        w:advance(0.8)
        eq(w:icon("ActionButton1"), "check", "less than " .. seconds .. " before it runs out: time to renew it")
        w:advance(seconds)
        eq(w:icon("ActionButton1"), "check", "and it stays as the effect runs out")
        Clean(w)
    end
end)

test("early: a cast in that time starts the effect over, and the red X is back until the next end is near", function()
    local w = Simple({ saved = Early(2) })
    w:cast(REND)
    w:advance(19.5)
    eq(w:icon("ActionButton1"), "check", "a second and a half before the end")
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "renewed in time")
    w:advance(18)
    eq(w:icon("ActionButton1"), "cross", "two and a half seconds before the new end")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("early: out of a fight the end is the one the game gives for the effect", function()
    local w = World()
    w:addButton("ActionButton1", 1, MARK)
    w:load(Early(3))
    local boar = w:addMob("Boar")
    w:target(boar)
    w:advance(0.3)
    w:cast(MARK, { quiet = true })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "after the mark")
    -- Put on again by hand, with a minute less to run than a cast gives it.
    w:applyAura(boar, "Hunter's Mark", 60, true)
    w:advance(56.5)
    eq(w:icon("ActionButton1"), "cross", "three and a half seconds before the end that was read")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "two and a half before it")
    Clean(w)
end)

test("early: a buff on you is told of early as well", function()
    local w = Bar({ saved = Early(2) }, BLOCK)
    eq(w:icon("ActionButton1"), "check")
    w:cast(BLOCK)
    w:advance(7.5)
    eq(w:icon("ActionButton1"), "cross", "two and a half seconds before Shield Block runs out")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "a second and a half before")
    Clean(w)
end)

test("early: an effect that stacks shows the green check again when the full stack is about to run out", function()
    local w = Sundering({ saved = Early(3) })
    for _ = 1, 5 do
        w:cast(SUNDER)
        w:advance(1.5)
    end
    eq(w:icon("ActionButton1"), "cross", "five of five")
    w:advance(25)
    eq(w:icon("ActionButton1"), "cross", "three and a half seconds before they run out")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "two and a half before: another cast keeps all five")
    Clean(w)
end)

test("early: a skill that hits every enemy counts an enemy whose effect is about to run out as one without it", function()
    local w, _, mobs = Pack({ saved = Early(2, Seasoned()) })
    w:cast(CLAP, { hits = mobs })
    w:advance(10)
    eq(w:icon("ActionButton1"), "cross", "all three slowed")
    -- The second one only reaches the third kobold.
    w:cast(CLAP, { hits = { mobs[3] }, word = false })
    w:advance(18.5)
    eq(w:icon("ActionButton1"), "partial", "the first two have a second and a half left, the third has more than eleven")
    w:advance(2)
    eq(w:icon("ActionButton1"), "partial", "run out on two of them")
    w:advance(8)
    eq(w:icon("ActionButton1"), "check", "and a second and a half before it runs out on the third")
    Clean(w)
end)

test("early: never for more than the second half of the time an effect lasts", function()
    local w, ns = Brief({ saved = Early(3) })
    eq(w:icon("ActionButton3"), "check", "a stun of three seconds has its icon")
    w:cast(INTERCEPT)
    w:advance(1.2)
    eq(w:icon("ActionButton3"), "cross", "1.8 seconds before it runs out: the setting says three, and half its time is 1.5")
    w:advance(0.6)
    eq(w:icon("ActionButton3"), "check", "1.2 seconds before")
    Clean(w)

    -- A stun of one second, given its icon by hand.
    w, ns = Brief({ saved = Early(3) })
    w:slash("track charge")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    w:cast(STUN)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "0.7 seconds before it runs out")
    w:advance(0.4)
    eq(w:icon("ActionButton1"), "check", "0.3 seconds before")
    check(ns.db.early == 3)
    Clean(w)
end)

test("early: an effect with no end is never about to run out", function()
    local w = Bar({ saved = Early(3) }, HAWK)
    w:cast(HAWK)
    w:advance(1)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(3600)
    eq(w:icon("ActionButton1"), "cross", "an hour on")
    Clean(w)
end)

test("early: an effect that outlasts its timer and is still seen is not about to run out", function()
    -- Where the effects of a unit can be counted, so that it is seen to stay.
    local w = Simple({ combatAuras = "ids", saved = Early(2) })
    w.spells[REND].effect.duration = 40 -- talents made it longer than the tooltip says
    w:cast(REND)
    w:advance(18.5)
    eq(w:icon("ActionButton1"), "cross", "two and a half seconds before the 21 the tooltip gives it")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "a second and a half before: as far as is known, it is about to run out")
    w:advance(3)
    eq(w:icon("ActionButton1"), "cross", "still there after its time: when it ends is not known any more")
    w:advance(15)
    eq(w:icon("ActionButton1"), "cross", "and it is not about to run out for as long as it is seen")
    w:advance(3)
    eq(w:icon("ActionButton1"), "check", "gone after its 40 seconds")
    Clean(w)
end)

test("early: where a cast in doubt is taken to have left nothing, what it came on top of is told of early", function()
    for _, guess in ipairs({ "landed", "missed" }) do
        local w, ns, boar = Party({ saved = Early(2, Framed()) }, REND, SUNDER)
        w:cast(REND)
        w:advance(10)
        Doubtful(w, boar, guess)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", "renewed or not, Rend is on the boar for another 11 seconds")
        Guessed(ns, "Rend", guess)
        w:advance(8.4)
        eq(w:icon("ActionButton1"), "cross", "2.3 seconds before the first one's time is up")
        w:advance(0.8)
        eq(w:icon("ActionButton1"), guess == "landed" and "cross" or "check",
            "a second and a half before: taken to have " .. guess)
        if guess == "landed" then
            w:advance(9.2)
            eq(w:icon("ActionButton1"), "cross", "2.3 seconds before the second one's time is up")
            w:advance(0.8)
            eq(w:icon("ActionButton1"), "check", "and a second and a half before")
        end
        Clean(w)
    end
end)

test("early: another player's copy of an effect a unit carries once is told of early as well", function()
    local w, _, _, warrior = Party({ saved = Early(3, Seasoned()) }, SUNDER, DEMO)
    w:cast(SUNDER, { miss = true }) -- into the fight
    w:advance(1)
    eq(w:icon("ActionButton2"), "check", "no Demoralizing Shout on the boar")
    w:partyCast(warrior, DEMO) -- theirs is given 30 seconds, two thirds of what yours lasts
    w:advance(26.5)
    eq(w:icon("ActionButton2"), "cross", "three and a half seconds before that time is up")
    w:advance(1)
    eq(w:icon("ActionButton2"), "check", "two and a half before it")
    Clean(w)
end)

test("early: only a whole number of seconds up to three is kept, and /se reset puts the setting back", function()
    for _, kept in ipairs({ 0, 1, 2, 3 }) do
        local _, ns = Simple({ saved = Early(kept) })
        eq(ns.db.early, kept)
    end
    for _, bad in ipairs({ 4, -1, 1.5, "2", true, 1 / 0, -(1 / 0), 0 / 0 }) do
        local w, ns = Simple({ saved = Early(bad) })
        eq(ns.db.early, 0, "saved as " .. tostring(bad))
        Clean(w)
    end
    local w, ns = Simple({ saved = Early(2) })
    eq(ns.SetEarly(3), true)
    eq(ns.db.early, 3)
    for _, bad in ipairs({ 4, -1, 2.5, "2", 0 / 0 }) do
        eq(ns.SetEarly(bad), false, tostring(bad) .. " is refused")
        eq(ns.db.early, 3, "and nothing is changed")
    end
    eq(ns.SetEarly(nil), false)
    eq(ns.EARLY_MAX, 3)
    w:slash("reset")
    eq(ns.db.early, 0, "/se reset")
    Clean(w)
end)

test("early: the setting takes hold at once, in the middle of an effect", function()
    local w, ns = Simple()
    w:cast(REND)
    w:advance(19.5)
    eq(w:icon("ActionButton1"), "cross", "a second and a half before Rend runs out, with nothing asked for")
    ns.SetEarly(2)
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "check", "asked for two seconds")
    ns.SetEarly(1)
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "cross", "and for one")
    Clean(w)
end)

test("early: /se early says how things stand, sets it, and says how to undo it", function()
    local w, ns = Talkative()
    local ways = "/se early 1, /se early 2 or /se early 3"
    local off = "An effect counts until it has run out. To have the icon tell you sooner, so that you can renew the "
        .. "effect in time, type " .. ways .. ", for that many seconds before it runs out."
    local function Now(time)
        return "An effect now counts as gone " .. time .. " before it runs out, so that the icon tells you in time to "
            .. "renew it. Type /se early off to undo that."
    end
    local function Stands(time)
        return "An effect counts as gone " .. time .. " before it runs out, so that the icon tells you in time to "
            .. "renew it. To change that, type " .. ways .. ", or type /se early off to have it count until it has "
            .. "run out."
    end
    local undone = "An effect now counts until it has run out. Type /se early 2 to have the icon tell you 2 seconds "
        .. "sooner."
    Replies(w, "early", off)
    Replies(w, "early soon", off)
    Replies(w, "early 4", off)
    Replies(w, "early 1.5", off)
    Replies(w, "early -1", off)
    eq(ns.db.early, 0, "nothing is changed by a word that is no number of seconds the setting can have")
    Replies(w, "early 2", Now("2 seconds"))
    eq(ns.db.early, 2)
    Replies(w, "early", Stands("2 seconds"))
    Replies(w, "early 7", Stands("2 seconds"))
    eq(ns.db.early, 2)
    Replies(w, "early 1", Now("1 second"))
    eq(ns.db.early, 1)
    Replies(w, "early", Stands("1 second"))
    Replies(w, "EARLY 3 Seconds", Now("3 seconds"))
    eq(ns.db.early, 3)
    Replies(w, "early 2s", Now("2 seconds"))
    eq(ns.db.early, 2)
    Replies(w, "early off", undone)
    eq(ns.db.early, 0)
    Replies(w, "early 1 sec", Now("1 second"))
    Replies(w, "early 0", undone)
    eq(ns.db.early, 0)
    Clean(w)
end)

test("early: /se early changes the icons in the same moment", function()
    local w = Simple()
    w:cast(REND)
    w:advance(19.5)
    eq(w:icon("ActionButton1"), "cross")
    w:slash("early 2")
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "check")
    w:slash("early off")
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("early: /se help names /se early", function()
    local w = Talkative()
    local text = Answer(w, "help")
    check(text:find("\n  /se early <1 | 2 | 3 | off> - counts an effect as gone that many seconds before it runs out, "
        .. "so that the\n    icon tells you in time to renew it, or counts it until it has run out\n", 1, true), text)
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Landing late
--
-- A skill held to the frame of its cast used to lose a landing the game
-- showed a moment later: nothing in its frame was a miss. Where the game is
-- heard to say what attacks do, a miss has its word, and a cast with neither
-- word nor change has not been answered yet (see "Landing late" in
-- Tracker.lua).
--------------------------------------------------------------------------------

--- Rend, Sunder Armor and Thunder Clap on the first three buttons, each known
--- to show in the frame of its cast, a boar targeted with its nameplate
--- showing, a fight on in which the client has reported a change (somebody
--- else's curse arriving on the boar: where it tells the kinds of change
--- apart, it has now been seen to), and the game heard to say what an attack
--- did (a hit on the boar).
local function Spoken(options, ...)
    options = options or {}
    options.saved = options.saved or Framed()
    local w, ns
    if select("#", ...) > 0 then
        w, ns = Bar(options, ...)
    else
        w, ns = Bar(options, REND, SUNDER, CLAP)
    end
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    if options.told ~= false then
        w:enterCombat()
        w:applyAura(boar, "Curse of Weakness", 600, false)
        w:advance(0.3)
    else
        -- The one change it has reported in the fight took an effect away:
        -- of that it is never told whether anything was added or renewed.
        w:applyAura(boar, "Curse of Weakness", 600, false)
        w:advance(0.3)
        w:enterCombat()
        w:removeAura(boar, "Curse of Weakness")
        w:advance(0.3)
    end
    if options.words ~= false then
        w:said(boar, "WOUND")
        w:advance(0.3)
    end
    return w, ns, boar
end

test("late: a cast the game says nothing of, that shows a moment after its frame, has landed", function()
    for _, delay in ipairs({ 0.1, 0.3, 0.5 }) do
        local w, ns = Spoken()
        check(Sharp(ns, REND), "Rend is held to the frame of its cast")
        w:cast(REND, { travel = delay })
        w:advance(0.06)
        eq(w:icon("ActionButton1"), "check", "nothing has shown yet")
        w:advance(delay + 0.3)
        eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check", delay .. "s after the cast")
        local late = ns.db.report.late
        eq(#late, 1)
        -- (The pretend client shows it in the frame after the delay is over.)
        local shown = late[1]:match("Rend: nothing in the moment of the cast, then a change (%d%.%d%d)s after it")
        check(shown and tonumber(shown) >= delay and tonumber(shown) <= delay + 0.06, late[1])
        if KindsTold() then
            check(late[1]:find("(an effect added): taken for the cast landing late", 1, true), late[1])
            check(Last(ns.db.report.casts):find("changed, " .. shown .. "s after the cast", 1, true),
                Last(ns.db.report.casts))
            eq(ns.db.report.verdicts.changed, 1)
            eq(ns.db.report.verdicts.silent, nil)
            eq(ns.db.learned.Rend.casts, 13)
            eq(ns.db.learned.Rend.hits, 13, "it counts for the skill like any landing")
            -- And it lasts as long as a Rend does, 21 seconds, from when it
            -- showed.
            w:advance(20.5 + tonumber(shown) - (delay + 0.36))
            eq(w:icon("ActionButton1"), "cross", "20.5 seconds after it showed")
            w:advance(0.8)
            eq(w:icon("ActionButton1"), "check", "21.3 seconds after it showed")
        else
            -- A client that does not tell an effect arriving from one going
            -- says too little of the change for it to be taken for the cast.
            -- There the cast is not given the time either: it was judged
            -- when its frame was over, as it always was.
            check(not late[1]:find("taken for", 1, true), late[1])
            eq(ns.db.report.verdicts.silent, 1)
        end
        Clean(w)
    end
end)

test("late: after the echo of the cast is over, a change is something else", function()
    local w, ns = Spoken()
    w:cast(REND, { travel = 0.7 })
    w:advance(1.2)
    eq(w:icon("ActionButton1"), "check", "seven tenths of a second after the cast")
    eq(#ns.db.report.late, 0)
    eq(ns.db.report.verdicts.silent, 1)
    eq(Booked(ns, "Rend"), nil)
    Clean(w)
end)

test("late: where the game has never been heard to say what an attack did, nothing in the frame is a miss as before", function()
    local w, ns, boar = Spoken({ words = false })
    w:cast(REND, { travel = 0.1 })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "a miss has no word here, so silence is one")
    eq(ns.db.report.verdicts.silent, 1)
    check(not ns.db.report.late[1]:find("taken for", 1, true), ns.db.report.late[1])
    Clean(w)

    -- A word that an attack was turned away tells as much as a hit does.
    w, ns, boar = Spoken({ words = false })
    w:said(boar, "DODGE")
    w:advance(2)
    w:cast(REND, { travel = 0.1 })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check")
    Clean(w)

    -- And what it has said is forgotten with everything else.
    w, ns, boar = Spoken()
    w:slash("reset")
    w:advance(0.3)
    ns.db.appear = "always"
    ns.db.learned = Framed().learned
    ns.db.proof = Framed().proof
    w:applyAura(boar, "Thorns", 30, false) -- (the client is seen to tell the kind of a change again)
    w:advance(0.3)
    w:cast(REND, { travel = 0.1 })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "after /se reset the game has yet to be heard")
    Clean(w)
end)

test("late: a client that has yet to tell what kind of change it reported gives no cast the time", function()
    local w, ns = Spoken({ told = false })
    w:cast(REND, SILENT_MISS)
    w:advance(0.3)
    eq(ns.db.report.verdicts.silent, 1, "judged when its frame was over, as before")
    eq(w:icon("ActionButton1"), "check")
    Clean(w)

    -- One that has been seen to tell keeps the cast until its echo is over.
    w, ns = Spoken()
    w:cast(REND, SILENT_MISS)
    w:advance(0.3)
    if KindsTold() then
        eq(ns.db.report.verdicts.silent, nil, "not judged yet")
    else
        eq(ns.db.report.verdicts.silent, 1)
    end
    eq(w:icon("ActionButton1"), "check", "and the icon says what it said before the cast meanwhile")
    w:advance(0.6)
    eq(ns.db.report.verdicts.silent, 1, "nothing came: it left nothing")
    eq(w:icon("ActionButton1"), "check")
    Clean(w)

    -- That it tells is forgotten with everything else.
    local boar
    w, ns, boar = Spoken()
    w:slash("reset")
    w:advance(0.3)
    ns.db.appear = "always"
    ns.db.learned = Framed().learned
    ns.db.proof = Framed().proof
    w:said(boar, "WOUND")
    w:advance(0.3)
    w:cast(REND, SILENT_MISS)
    w:advance(0.3)
    eq(ns.db.report.verdicts.silent, 1, "after /se reset the client has yet to be seen to tell")
    Clean(w)
end)

test("late: a cast the game called a miss stays a miss, whatever changes afterwards", function()
    for _, word in ipairs({ "MISS", "DODGE", "PARRY" }) do
        local w, ns, boar = Spoken()
        w:cast(REND, { miss = true, word = word })
        w:advance(0.2)
        w:applyAura(boar, "Thorns", 30, false)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "check", word)
        eq(ns.db.report.verdicts.missed, 1, word)
        check(not ns.db.report.late[1]:find("taken for", 1, true), ns.db.report.late[1])
        Clean(w)
    end
    -- The same for an enemy the game called immune.
    local w, ns, boar = Spoken()
    boar.immune = { Rend = true }
    w:cast(REND)
    w:advance(0.2)
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "immune: the X, as for every enemy that cannot take the effect")
    eq(Booked(ns, "Rend"), nil, "and not because a Rend is in the books")
    eq(ns.db.report.verdicts.immune, 1)
    Clean(w)
end)

test("late: something turned away on the enemy in the meantime may be the cast's answer, so the cast is not given the change", function()
    local w, ns, boar = Spoken()
    w:cast(REND, SILENT_MISS)
    w:advance(0.1)
    w:said(boar, "PARRY") -- the game's word, as late as the change will be
    w:advance(0.1)
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(0.6)
    eq(w:icon("ActionButton1"), "check")
    eq(Booked(ns, "Rend"), nil)
    eq(ns.db.report.verdicts.silent, 1)
    check(not ns.db.report.late[1]:find("taken for", 1, true), ns.db.report.late[1])
    Clean(w)

    -- A hit that lands in the meantime turns nothing away.
    w, ns, boar = Spoken()
    w:cast(REND, { travel = 0.2 })
    w:advance(0.1)
    w:said(boar, "WOUND")
    w:advance(0.6)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check")
    Clean(w)
end)

test("late: a renewal that shows late starts the effect's time over", function()
    local w, ns = Spoken()
    w:cast(REND)
    w:advance(15)
    eq(w:icon("ActionButton1"), "cross")
    w:cast(REND, { travel = 0.2 })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    if KindsTold() then
        check(ns.db.report.late[1]:find("s after it (an effect renewed): taken for the cast landing late", 1, true),
            ns.db.report.late[1])
    end
    w:advance(6.5) -- the first Rend would have run out a second ago
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check", "22 seconds after the first cast")
    w:advance(14)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check", "20.8 seconds after the second showed")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "and it has run out")
    Clean(w)
end)

test("late: on an enemy that carries the effect, something new that is added afterwards is not the cast", function()
    local w, ns, boar = Spoken()
    w:cast(REND)
    w:advance(15)
    w:cast(REND, SILENT_MISS)
    w:advance(0.2)
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(0.2)
    w:applyAura(boar, "Faerie Fire", 30, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the first Rend is still running")
    eq(#ns.db.report.late, 1, "one line for the cast, about the first of the two")
    check(not ns.db.report.late[1]:find("taken for", 1, true), ns.db.report.late[1])
    w:advance(5.5)
    eq(w:icon("ActionButton1"), "check", "and runs out when it was going to: the second cast renewed nothing")
    Clean(w)
end)

test("late: only the first change after the cast is its landing, and a second cast is judged by itself", function()
    local w, ns, boar = Spoken()
    w:cast(REND, { travel = 0.1 })
    w:advance(0.2)
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check")
    eq(#ns.db.report.late, 1, "one line for one cast")
    eq(ns.db.report.verdicts[KindsTold() and "changed" or "silent"], 1)
    -- A cast of another skill a second and a half later has its own frame.
    w:advance(1)
    w:cast(SUNDER)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "check", "one Sunder Armor of five")
    eq(Stacks(ns, "Sunder Armor"), 1)
    eq(#ns.db.report.late, 1)
    Clean(w)
end)

test("late: a landing that shows late is not counted as a stack, so the count never runs ahead", function()
    local w, ns = Spoken()
    w:cast(SUNDER)
    w:advance(2)
    w:cast(SUNDER)
    w:advance(2)
    eq(Stacks(ns, "Sunder Armor"), 2)
    w:cast(SUNDER, { travel = 0.2 })
    w:advance(0.6)
    eq(w:icon("ActionButton2"), "check")
    eq(Stacks(ns, "Sunder Armor"), 2, "a third may be on the boar: the count is what is sure")
    if KindsTold() then
        check(ns.db.report.late[1]:find("taken for the cast landing late", 1, true), ns.db.report.late[1])
        -- Its time did start over.
        w:advance(27)
        eq(Stacks(ns, "Sunder Armor"), 2, "30 seconds after the second cast, kept by the third")
    end
    Clean(w)
end)

test("late: alone, a skill for every enemy near you lands late on each enemy that shows it", function()
    local w, ns, boar = Spoken()
    local wolf = w:addMob("Wolf")
    w:showPlate(wolf)
    wolf.engaged = true
    w:advance(0.3)
    w:cast(CLAP, { travel = 0.15 })
    w:advance(0.1)
    eq(w:icon("ActionButton3"), "check", "nothing has shown yet")
    w:advance(0.6)
    eq(w:icon("ActionButton3"), KindsTold() and "cross" or "check", "both carry it")
    if KindsTold() then
        eq(#ns.db.report.late, 2, "a line for each enemy")
        eq(ns.db.report.verdicts.changed, 2)
    end
    Clean(w)

    -- One it did not reach shows nothing, and is not taken to carry it: the
    -- cast went past it, so it is out of reach (see "passed over:").
    w, ns, boar = Spoken()
    wolf = w:addMob("Wolf")
    w:showPlate(wolf)
    wolf.engaged = true
    w:advance(0.3)
    w:cast(CLAP, { travel = 0.15, hits = { boar } })
    w:advance(0.7)
    eq(w:icon("ActionButton3"), KindsTold() and "cross" or "check", "the boar carries it, and the wolf was passed over")
    if KindsTold() then
        eq(ns.db.report.verdicts["passed over"], 1)
        eq(ns.db.report.verdicts.changed, 1, "the wolf is not taken to carry it")
    end
    Clean(w)
end)

test("late: once the cast showed in its frame on one enemy, a later change on another is not its landing", function()
    local w, ns, boar = Spoken()
    local wolf = w:addMob("Wolf")
    w:showPlate(wolf)
    wolf.engaged = true
    w:advance(0.3)
    w:cast(CLAP, { hits = { boar } })
    w:advance(0.2)
    w:applyAura(wolf, "Thorns", 30, false)
    w:advance(0.6)
    eq(w:icon("ActionButton3"), "cross", "the game's answer was on time: the cast went past the wolf")
    eq(ns.db.report.verdicts["passed over"], 1, "the wolf is not taken to carry it")
    eq(ns.db.report.verdicts.changed, 1)
    eq(#ns.db.report.late, 0, "and nothing came too late for a cast that showed")
    Clean(w)
end)

test("late: in a group, a skill for every enemy near you is not given the time, and a skill for one enemy is", function()
    local w, ns, boar = Party({ saved = Framed() }, REND, SUNDER, CLAP)
    w:said(boar, "WOUND")
    w:advance(0.3)
    check(Sharp(ns, CLAP))
    -- Thunder Clap that reaches nobody, and then somebody else's curse.
    w:cast(CLAP, { hits = {} })
    w:advance(0.2)
    w:applyAura(boar, "Curse of Recklessness", 120, false)
    w:advance(0.6)
    eq(w:icon("ActionButton3"), "check", "in a group an enemy's effects change for reasons that are not yours")
    eq(Booked(ns, "Thunder Clap"), nil)
    check(not Last(ns.db.report.late):find("taken for", 1, true), Last(ns.db.report.late))
    -- Rend went off within reach of the boar, and the game said nothing against it.
    w:advance(2)
    w:cast(REND, { travel = 0.2 })
    w:advance(0.6)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check")
    Clean(w)
end)

test("late: a skill that keeps landing late is no longer held to its frame", function()
    local w, ns = Spoken()
    if not KindsTold() then
        Clean(w)
        return
    end
    for _ = 1, 2 do
        w:cast(REND, { travel = 0.1 })
        w:advance(22)
    end
    check(not Sharp(ns, REND), "twelve landings of fourteen in the frame: fewer than nine in ten")
    eq(Wait(ns, REND), 0.25, "it is given a quarter of a second, as a skill that shows at once is")
    Clean(w)
end)

test("late: a change within the wait of a newer cast is that cast's, and no older one's landing", function()
    -- Sunder Armor has not been seen to show in the frame of its cast: it is
    -- waited for a second and a half.
    local saved = Framed()
    saved.learned["Sunder Armor"] = { casts = 12, hits = 12 }
    local w, ns = Spoken({ saved = saved })
    check(Sharp(ns, REND) and not Sharp(ns, SUNDER))
    w:cast(REND, SILENT_MISS)
    w:advance(0.2)
    w:cast(SUNDER, { travel = 0.1 })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "the change came for Sunder Armor")
    eq(Booked(ns, "Rend"), nil)
    check(Booked(ns, "Sunder Armor"), "and Sunder Armor has it")
    if KindsTold() then
        eq(#ns.db.report.late, 1)
        check(not ns.db.report.late[1]:find("taken for", 1, true), ns.db.report.late[1])
    end
    Clean(w)
end)

test("late: one change is the landing of one cast, the newest that is still given the time", function()
    local w, ns, boar = Spoken()
    w:cast(REND, SILENT_MISS)
    w:advance(0.2)
    w:cast(CLAP, SILENT_MISS)
    w:advance(0.2)
    w:applyAura(boar, "Thorns", 30, false)
    w:advance(0.6)
    eq(w:icon("ActionButton1"), "check", "Rend is not taken to have landed as well")
    eq(Booked(ns, "Rend"), nil)
    eq(w:icon("ActionButton3"), KindsTold() and "cross" or "check", "Thunder Clap, the newer cast")
    Clean(w)
end)

test("late: a change that is not the landing leaves the cast its time, and the landing can still come", function()
    local w, ns, boar = Spoken()
    w:cast(REND)
    w:advance(15)
    w:cast(REND, { travel = 0.4 })
    w:advance(0.2)
    w:applyAura(boar, "Thorns", 30, false) -- something added on an enemy that carries Rend: not the cast
    w:advance(0.6)
    if KindsTold() then
        eq(#ns.db.report.late, 2, "a line for the change that was not the cast, and one for the landing")
        check(ns.db.report.late[1]:find("(an effect added)", 1, true) and not ns.db.report.late[1]:find("taken for", 1, true),
            ns.db.report.late[1])
        check(ns.db.report.late[2]:find("(an effect renewed): taken for the cast landing late", 1, true),
            ns.db.report.late[2])
    end
    w:advance(5.8) -- the first Rend would have run out six tenths of a second ago
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check", "21.6 seconds after the first cast")
    Clean(w)
end)

test("late: a cast that was judged before the game was first heard is not judged again", function()
    local w, ns, boar = Spoken({ words = false })
    w:cast(REND, { travel = 0.4 })
    w:advance(0.3)
    eq(ns.db.report.verdicts.silent, 1, "nothing in its frame, where a miss has no word as far as is known")
    w:said(boar, "WOUND") -- only now is the game heard to say what an attack did
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the change that follows is not put down to a cast that is over")
    eq(#ns.db.report.late, 1)
    check(not ns.db.report.late[1]:find("taken for", 1, true), ns.db.report.late[1])
    eq(ns.db.report.verdicts.silent, 1)
    eq(ns.db.report.verdicts.changed, nil)
    Clean(w)
end)

test("late: an enemy that goes out of sight while the cast is given the time is owed no more than before", function()
    local w, ns, boar = Spoken()
    w:cast(REND, SILENT_MISS)
    w:advance(0.3)
    w:hidePlate(boar)
    w:target(nil)
    w:advance(0.2)
    -- Nobody is left who could show it, so the cast is not kept any longer.
    -- What it did is not known: the game's answer was still awaited. (Where
    -- no cast is given the time, it was judged when its frame was over.)
    eq(ns.db.report.verdicts[KindsTold() and "unknown" or "silent"], 1)
    w:advance(0.5)
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "nothing had shown when its frame was over, with the boar in sight")
    eq(Booked(ns, "Rend"), nil)
    Clean(w)
end)

test("late: an enemy beyond the reach of a skill for every enemy near you cannot show it landing late", function()
    local w, ns, bandit, mage = Skirmish({ saved = Framed() })
    w:applyAura(bandit, "Curse of Weakness", 600, false)
    w:said(bandit, "WOUND")
    w:advance(0.3)
    check(Sharp(ns, CLAP), "Thunder Clap is held to the frame of its cast")
    w:cast(CLAP, SILENT_MISS)
    w:advance(0.2)
    w:applyAura(mage, "Thorns", 30, false) -- twenty yards off
    w:advance(0.6)
    eq(w:icon("ActionButton1"), "check", "Thunder Clap is on nobody")
    eq(Booked(ns, "Thunder Clap"), nil, "not on the mage either")
    Clean(w)

    -- The same change on the bandit, three yards off, is the cast landing.
    w, ns, bandit, mage = Skirmish({ saved = Framed() })
    w:applyAura(bandit, "Curse of Weakness", 600, false)
    w:said(bandit, "WOUND")
    w:advance(0.3)
    w:cast(CLAP, SILENT_MISS)
    w:advance(0.2)
    w:applyAura(bandit, "Thorns", 30, false)
    w:advance(0.6)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check")
    Clean(w)
end)

test("late: a report that both added and renewed effects tells too little to be the landing", function()
    local w, ns, boar = Spoken()
    w:cast(REND, SILENT_MISS)
    w:advance(0.2)
    w:auraChanged(boar, { "added", "updated" })
    w:advance(0.6)
    eq(w:icon("ActionButton1"), "check")
    eq(Booked(ns, "Rend"), nil)
    eq(#ns.db.report.late, 1)
    check(not ns.db.report.late[1]:find("taken for", 1, true) and not ns.db.report.late[1]:find("(an effect", 1, true),
        ns.db.report.late[1])
    eq(ns.db.report.verdicts.silent, 1)
    Clean(w)
end)

test("late: a landing that shows late is not put down to a skill that is only being learned about as well", function()
    local w, ns = Spoken(nil, REND, HEROIC)
    w:cast(REND, { travel = 0.4 })
    w:advance(0.2)
    w:cast(HEROIC) -- it leaves nothing, and takes the changes nobody else is waiting for
    w:advance(0.6)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check")
    w:advance(3)
    local learned = ns.db.learned["Heroic Strike"]
    eq(learned.casts, 1, "its wait is over")
    if KindsTold() then
        eq(learned.hits, 0, "the change was Rend landing")
    end
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Effects that take each other's place (0.5.26)
--------------------------------------------------------------------------------

-- Skills nobody has on a bar in these scenarios unless it says so: a bleed
-- that takes the place of Rend, a roar that takes the place of Demoralizing
-- Shout, and two curses of which an enemy carries one.
local GARROTE, BELLOW, FRAILTY, SLOTH, HOWL, HORN = 9101, 9102, 9103, 9104, 9105, 9106

--- Adds them to a world's spellbook.
local function Rivals(w)
    w:addSpell(GARROTE, {
        name = "Garrote", harmful = true,
        description = "Garrotes the target, causing 300 damage over 18 sec.",
        effect = { duration = 18, replaces = "Rend" },
    })
    w:addSpell(BELLOW, {
        name = "Bellow", harmful = false, helpful = false,
        description = "Reduces the melee attack power of all enemies within 10 yards by 80 for 30 sec.",
        effect = { area = true, duration = 30, replaces = "Demoralizing Shout" },
    })
    w:addSpell(FRAILTY, {
        name = "Curse of Frailty", harmful = true,
        description = "Curses the target, reducing its strength by 20 for 2 min.",
        effect = { duration = 120, replaces = "Curse of Sloth" },
    })
    w:addSpell(SLOTH, {
        name = "Curse of Sloth", harmful = true,
        description = "Curses the target, slowing its attacks by 10% for 1 min.",
        effect = { duration = 60, replaces = "Curse of Frailty" },
    })
    w:addSpell(HOWL, {
        -- Its tooltip does not say how long its effect lasts.
        name = "Howl", harmful = true,
        description = "Howls at the target, sapping its strength.",
        effect = { duration = 40 },
    })
    w:addSpell(HORN, {
        name = "Horn of Might", helpful = true,
        description = "Sounds the horn, increasing the attack power of all party members by 150 for 1 min.",
        effect = { buff = true, duration = 60, party = true },
    })
end

--- One effect takes another's place on a unit, in one moment: the old one
--- goes and the new one comes, put there by you or by someone else.
local function Swap(w, mob, old, new, lasts, mine, helpful)
    w:removeAura(mob, old)
    w:applyAura(mob, new, lasts, mine == true, nil, helpful)
    w:advance(0.3)
end

--- Takes an effect off a unit without the client saying so: its next report
--- tells of that as well, or the scenario sends one.
local function Lose(mob, name)
    for i = #mob.auras, 1, -1 do
        if mob.auras[i].name == name then
            table.remove(mob.auras, i)
        end
    end
end

--- What is kept of two effects taking each other's place, or nil.
local function Pair(ns, a, b)
    if b < a then
        a, b = b, a
    end
    local row = ns.db.alike and ns.db.alike[a]
    return row and row[b] or nil
end

test("place: an effect you named for a skill counts as that skill's effect on an enemy", function()
    local w, ns, boar = Simple()
    Replies(w, "same rend = Garrote", "From now on, an enemy that has Garrote counts as having the debuff of Rend, "
        .. "whoever put it there. The name has to be the one the game shows on the effect, though capital letters do "
        .. "not matter. To take this back, type /se same forget Rend = Garrote.")
    eq(ns.db.spells.Rend.same[1], "Garrote")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "nothing on the boar")
    w:applyAura(boar, "Garrote", 18, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "Rend would do no more for a boar that has Garrote")
    eq(w:icon("ActionButton2"), nil, "a skill with no icon gets none by it")
    w:advance(17.5)
    eq(w:icon("ActionButton1"), "cross", "for as long as it is there")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "and no longer")

    -- Your own counts the same as somebody else's.
    w:applyAura(boar, "Garrote", 18, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    w:removeAura(boar, "Garrote")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")

    -- An effect by another name is nothing to Rend.
    w:applyAura(boar, "Rupture", 18, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(next(ns.db.alike), nil, "naming is not learning: nothing was seen to take anything's place")
    Clean(w)
end)

test("place: what was read on an enemy before a fight is counted on through it, until it would have run out", function()
    local w, ns, boar = Simple({ saved = Proven() })
    w:slash("same rend = Garrote")
    w:applyAura(boar, "Garrote", 18, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    w:cast(HEROIC) -- the fight starts, and nothing on the boar can be read from here
    w:advance(10)
    eq(w:icon("ActionButton1"), "cross", "ten seconds in, Garrote has eight left")
    w:advance(7.2)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(0.8)
    eq(w:icon("ActionButton1"), "check", "it has run out by now")
    eq(Booked(ns, "Rend"), nil, "Rend itself was never in the books")
    Clean(w)
end)

test("place: a skill for every enemy near you shows the half circle while some of them carry an effect named for it", function()
    local w, ns, mobs = Pack()
    w:slash("same thunder clap = Frost Chill")
    w:applyAura(mobs[1], "Frost Chill", 60, false)
    w:applyAura(mobs[2], "Frost Chill", 60, false)
    w:advance(0.5)
    w:cast(REND, { hits = { mobs[1], mobs[2], mobs[3] } }) -- all three are in the fight now
    w:advance(1)
    eq(w:icon("ActionButton1"), "partial", "two of the three have an effect that Thunder Clap would not go over")
    w:kill(mobs[3])
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "and now every one that is left has")
    Clean(w)
end)

test("place: a buff from someone else counts as the buff of a skill you named it for", function()
    local w, ns = Bar(nil, SHOUT, BLOCK)
    w:advance(0.3)
    Replies(w, "same battle shout = Horn of Might", "From now on, whoever has Horn of Might counts as having the "
        .. "buff of Battle Shout. The name has to be the one the game shows on the effect, though capital letters do "
        .. "not matter. To take this back, type /se same forget Battle Shout = Horn of Might.")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    w:applyBuff("Horn of Might", 120, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "Battle Shout would add nothing to it")
    eq(w:icon("ActionButton2"), "check", "Shield Block has nothing to do with it")
    w:removeAura(w.player, "Horn of Might")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")

    -- One with no end is there for as long as it is read there.
    w:applyBuff("Horn of Might", 0, false)
    w:advance(300)
    eq(w:icon("ActionButton1"), "cross")
    w:removeAura(w.player, "Horn of Might")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("place: for a skill whose effect stacks, the other effect counts as all of its stacks", function()
    local w, ns = Bar(nil, SUNDER, REND)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:slash("same sunder armor = Expose Armor")
    w:applyAura(boar, "Sunder Armor", 30, true, nil, nil, { shared = true, stacks = 5 })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "one stack of five, and nothing in its way")
    w:removeAura(boar, "Sunder Armor")
    w:applyAura(boar, "Expose Armor", 30, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "Sunder Armor will not go on with Expose Armor there")
    eq(Stacks(ns, "Sunder Armor"), 0, "though none of its own is")
    Clean(w)
end)

test("place: an effect that counts as a skill's own is told of early like the skill's own", function()
    local w, ns, boar = Simple({ saved = { early = 3 } })
    w:slash("same rend = Garrote")
    w:applyAura(boar, "Garrote", 18, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(14.5)
    eq(w:icon("ActionButton1"), "cross", "more than three seconds left")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "three seconds before it runs out: time to put Rend on")

    -- Never for more than the second half of the time it lasts, as for the skill's own.
    w:advance(5)
    w:applyAura(boar, "Garrote", 4, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "cross", "2.2 of its 4 seconds left")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "1.7 left")

    -- Rend itself about to run out, with Garrote there for a good while yet: nothing to renew.
    w:advance(5)
    w:applyAura(boar, "Rend", 21, true)
    w:applyAura(boar, "Garrote", 60, false)
    w:advance(19)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)

    -- Another skill of your own that counts, followed through a fight by its cast.
    local saved = Framed()
    saved.early = 3
    w, ns, boar = Party({ saved = saved }, REND, SUNDER)
    w:slash("same sunder armor = Rend")
    w:cast(REND)
    w:advance(17.5)
    eq(w:icon("ActionButton2"), "cross", "Rend has more than three seconds left")
    w:advance(1)
    eq(w:icon("ActionButton2"), "check", "and now it has not")
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("place: a skill of your own can be named for another of your skills", function()
    local w, ns = World()
    Rivals(w)
    w:addButton("ActionButton1", 1, FRAILTY)
    w:addButton("ActionButton2", 2, SLOTH)
    ns = w:load(Proven())
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:slash("same curse of frailty = Curse of Sloth")
    w:slash("same curse of sloth = Curse of Frailty")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(w:icon("ActionButton2"), "check")
    w:cast(SLOTH)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross", "its own curse is on the boar")
    eq(w:icon("ActionButton1"), "cross", "and the other would only take its place")
    w:cast(FRAILTY) -- you do it all the same
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    eq(w:icon("ActionButton2"), "cross")
    eq(Booked(ns, "Curse of Sloth"), nil, "the curse that landed last is the one that is there")
    w:advance(60)
    eq(w:icon("ActionButton2"), "cross", "a minute later Frailty still has a minute, where Sloth would have run out")
    w:advance(60)
    eq(w:icon("ActionButton1"), "check")
    eq(w:icon("ActionButton2"), "check")
    eq(next(ns.db.alike), nil, "two effects of your own are not learned about from the game")
    Clean(w)
end)

test("place: two effects of your own that push each other out are not learned, only named", function()
    local w, ns = Bar(nil, HAWK, MONKEY)
    w:advance(0.3)
    for _ = 1, 3 do
        w:cast(HAWK)
        w:advance(0.5)
        w:cast(MONKEY)
        w:advance(0.5)
    end
    eq(#w.player.auras, 1, "one aspect at a time")
    eq(next(ns.db.alike), nil, "a choice between two things is not the same thing twice")
    eq(w:icon("ActionButton1"), "check", "the hawk is worth taking on while the monkey is up")
    eq(w:icon("ActionButton2"), "cross")
    eq(ns.db.report.places, nil)
    Clean(w)
end)

test("place: another player's effect that is twice seen to take the place of yours counts as yours from then on", function()
    local w, ns, boar = Simple()
    w:applyAura(boar, "Hamstring", 600, false) -- on the boar all along, and nothing to do with it
    w:applyAura(boar, "Rend", 21, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    Swap(w, boar, "Rend", "Garrote", 18) -- somebody's Garrote, and your Rend is gone with 20 seconds left
    eq(Pair(ns, "Rend", "Garrote").swaps, 1)
    eq(w:icon("ActionButton1"), "check", "once may be chance: Rend still counts as worth using")
    Swap(w, boar, "Garrote", "Rend", 21, true) -- you do, and their Garrote is gone
    eq(Pair(ns, "Rend", "Garrote").swaps, 2)
    eq(w:icon("ActionButton1"), "cross", "your own Rend")
    Swap(w, boar, "Rend", "Garrote", 18)
    eq(w:icon("ActionButton1"), "cross", "Garrote counts as Rend now: a Rend would only take its place")
    eq(Pair(ns, "Rend", "Garrote").swaps, 3)
    w:advance(18)
    eq(w:icon("ActionButton1"), "check", "until it has run out")

    local places = ns.db.report.places
    eq(places.swaps, 3)
    eq(places.counted, 1)
    eq(places.together, 0)
    eq(#places.lines, 3)
    check(places.lines[1]:find("^%d:%d%d%.%d Garrote came on Boar as Rend went before its time: seen once so far$"),
        places.lines[1])
    check(places.lines[2]:find(" Rend came on Boar as Garrote went before its time: the two are counted for each "
        .. "other from now on$"), places.lines[2])
    check(places.lines[3]:find(" Garrote came on Boar as Rend went before its time: nothing new$"), places.lines[3])

    -- It is kept for the next time you log in, and holds for every enemy.
    local sow = w:addMob("Sow")
    w:showPlate(sow)
    w:target(sow)
    w:applyAura(sow, "Garrote", 18, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("place: both effects can be another player's, as long as one of them is that of a skill on your bars", function()
    local w, ns, boar = Simple()
    for _ = 1, 2 do
        w:applyAura(boar, "Rend", 21, false) -- another warrior's
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "check", "theirs is theirs: every warrior's Rend is their own")
        Swap(w, boar, "Rend", "Garrote", 18)
        w:removeAura(boar, "Garrote")
        w:advance(2)
    end
    eq(Pair(ns, "Garrote", "Rend").swaps, 2)
    w:applyAura(boar, "Garrote", 18, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "what took the place of their Rend twice would take the place of yours")

    -- Two effects that are neither of them a skill of yours are nobody's business.
    for _ = 1, 2 do
        w:applyAura(boar, "Rupture", 21, false)
        w:advance(0.3)
        Swap(w, boar, "Rupture", "Deep Cut", 18)
        w:removeAura(boar, "Deep Cut")
        w:advance(2)
    end
    eq(Pair(ns, "Rupture", "Deep Cut"), nil)
    Clean(w)
end)
test("place: what you named and what the addon learned are there again the next time you log in", function()
    local saved = {
        spells = { Rend = { same = { "Garrote" } } },
        alike = { ["Battle Shout"] = { ["Horn of Might"] = { swaps = 2 } }, Rend = { Rupture = { swaps = 1 } } },
    }
    local w, ns, boar = Simple({ saved = saved })
    w:applyAura(boar, "Garrote", 18, false)
    w:applyBuff("Horn of Might", 60, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(w:icon("ActionButton3"), "cross")
    Swap(w, boar, "Garrote", "Rend", 21, true)
    Swap(w, boar, "Rend", "Rupture", 18)
    eq(Pair(ns, "Rend", "Rupture").swaps, 2, "the one sighting that was saved, and this one")
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)

    -- The settings window puts a skill back on Auto by clearing its choices as a whole.
    ns.db.spells.Rend = nil
    ns.MarkBarsDirty()
    Swap(w, boar, "Rupture", "Garrote", 18)
    eq(w:icon("ActionButton1"), "check", "the name went with them")
    Clean(w)
end)

test("place: saved choices that are not what the addon wrote are passed over", function()
    local w, ns, boar = Simple({ saved = {
        spells = { Rend = { same = "Garrote" }, ["Battle Shout"] = { same = { 5, false, "Horn of Might" } } },
        alike = { Rend = "Garrote", Garrote = { Rend = "often", Rupture = { swaps = "twice" } }, [3] = { [4] = {} } },
    } })
    w:applyAura(boar, "Garrote", 18, false)
    w:applyBuff("Horn of Might", 60, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(w:icon("ActionButton3"), "cross", "the one name in the list that is a name")
    Answer(w, "same")
    Answer(w, "list")
    w:slash("same rend = Rupture")
    w:advance(0.3)
    eq(#ns.Spells:SameAs("Rend"), 1)
    -- Learning goes on as if nothing had been saved of the two.
    w:removeAura(boar, "Garrote")
    w:advance(2)
    for _ = 1, 2 do
        w:applyAura(boar, "Rend", 21, true)
        w:advance(0.3)
        Swap(w, boar, "Rend", "Garrote", 18)
        w:removeAura(boar, "Garrote")
        w:advance(2)
    end
    eq(Pair(ns, "Rend", "Garrote").swaps, 2)
    w:slash("auto rend")
    w:slash("reset")
    w:advance(0.5)
    w:drain()
    Clean(w)

    -- Nothing saved under the name at all.
    w, ns, boar = Simple({ saved = { alike = "nonsense" } })
    eq(type(ns.db.alike), "table")
    Clean(w)
end)


test("place: nothing is learned where it is not plain which effect made way for which", function()
    local w, ns = Bar({ alwaysSecret = { ["Sealed Curse"] = true } }, REND, SUNDER)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    for _ = 1, 2 do
        -- Two came as one went.
        w:applyAura(boar, "Garrote", 18, false)
        w:advance(0.3)
        w:removeAura(boar, "Garrote")
        w:applyAura(boar, "Rend", 21, true)
        w:applyAura(boar, "Sunder Armor", 30, true)
        w:advance(0.3)
        -- One came as two went.
        w:removeAura(boar, "Rend")
        w:removeAura(boar, "Sunder Armor")
        w:applyAura(boar, "Garrote", 18, false)
        w:advance(0.3)
        -- The one that went was about to run out anyway.
        w:advance(16.5)
        w:removeAura(boar, "Garrote")
        w:applyAura(boar, "Rend", 21, true)
        w:advance(0.3)
        -- One went, and nothing came. One came, and nothing went.
        w:removeAura(boar, "Rend")
        w:advance(0.3)
        w:applyAura(boar, "Garrote", 18, false)
        w:advance(0.3)
        w:applyAura(boar, "Rend", 21, true)
        w:advance(0.3)
        w:removeAura(boar, "Rend")
        -- The boar was not looked at when it happened.
        w:target(nil)
        w:advance(0.3)
        w:removeAura(boar, "Garrote")
        w:applyAura(boar, "Rend", 21, true)
        w:advance(3)
        w:target(boar)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross")
        -- An effect that will not give its name was there: what came and went is not known in full.
        w:applyAura(boar, "Sealed Curse", 600, false)
        w:advance(0.3)
        Swap(w, boar, "Rend", "Garrote", 18)
        w:removeAura(boar, "Sealed Curse")
        w:removeAura(boar, "Garrote")
        w:advance(2)
    end
    eq(next(ns.db.alike), nil)
    eq(ns.db.report.places, nil)
    Clean(w)
end)

test("place: with more effects on a unit than the addon walks, nothing is learned from what comes and goes", function()
    local w, ns = Bar(nil, SHOUT, BLOCK)
    for i = 1, 59 do
        w:applyBuff("Trinket " .. i, 3600, false)
    end
    for _ = 1, 2 do
        -- Your shout is the sixtieth effect on you, the last one that is walked, and somebody's charm the next.
        w:applyBuff("Battle Shout", 120, true)
        w:applyBuff("Lucky Charm", 3600, false)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross")
        w:removeAura(w.player, "Battle Shout") -- you click it off, and the charm moves into view
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "check")
        w:removeAura(w.player, "Lucky Charm")
        w:advance(2)
    end
    eq(next(ns.db.alike), nil, "the charm did not come when the shout went: it was there all along")
    Clean(w)
end)

test("place: two effects that are read on a unit together are not counted for each other, then or later", function()
    local w, ns, boar = Simple()
    for _ = 1, 2 do
        w:applyAura(boar, "Rend", 21, true)
        w:advance(0.3)
        Swap(w, boar, "Rend", "Garrote", 18)
        w:removeAura(boar, "Garrote")
        w:advance(2)
    end
    w:applyAura(boar, "Garrote", 18, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "counted for each other")
    w:applyAura(boar, "Rend", 21, true) -- and here they are, side by side
    w:advance(0.3)
    eq(Pair(ns, "Rend", "Garrote").apart, true)
    w:removeAura(boar, "Rend")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "Garrote does not keep Rend off after all")
    for _ = 1, 3 do
        w:applyAura(boar, "Rend", 21, true)
        w:advance(0.3)
        Swap(w, boar, "Rend", "Garrote", 18)
        eq(w:icon("ActionButton1"), "check", "and whatever comes and goes from here on is chance")
        w:removeAura(boar, "Garrote")
        w:advance(2)
    end
    local places = ns.db.report.places
    eq(places.together, 1)
    eq(places.swaps, 2, "nothing is made of the later ones")
    check(Last(places.lines):find(" Garrote and Rend were read on Boar together: they are no longer counted for each "
        .. "other$"), Last(places.lines))

    -- A pair seen once, and then together.
    w:applyAura(boar, "Rend", 21, true)
    w:advance(0.3)
    Swap(w, boar, "Rend", "Rupture", 18)
    eq(Pair(ns, "Rend", "Rupture").swaps, 1)
    w:applyAura(boar, "Rend", 21, true)
    w:advance(0.3)
    eq(Pair(ns, "Rend", "Rupture").apart, true)
    check(Last(places.lines):find(" Rend and Rupture were read on Boar together: they will not be counted for each "
        .. "other$"), Last(places.lines))
    Clean(w)
end)

test("place: another player's buff that takes the place of yours is learned from what is read on you", function()
    local w, ns = Bar(nil, SHOUT, BLOCK)
    w:advance(0.3)
    for _ = 1, 2 do
        w:applyBuff("Horn of Might", 0, false) -- theirs, and one that has no end
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "check")
        Swap(w, w.player, "Horn of Might", "Battle Shout", 120, true, true)
        w:removeAura(w.player, "Battle Shout")
        w:advance(2)
    end
    eq(Pair(ns, "Battle Shout", "Horn of Might").swaps, 2)
    w:applyBuff("Horn of Might", 0, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the horn would only be shouted over")
    eq(w:icon("ActionButton2"), "check")
    check(Last(ns.db.report.places.lines):find(" Battle Shout came on you as Horn of Might went before its time: the two "
        .. "are counted for each other from now on$"), Last(ns.db.report.places.lines))
    w:removeAura(w.player, "Horn of Might")

    -- On a friend you have targeted it is seen as well, and no name is written down.
    local guard = w:addMob("Guard", { hostile = false })
    w:target(guard)
    w:applyBuff("Battle Shout", 120, true, guard)
    w:advance(0.3)
    Swap(w, guard, "Battle Shout", "Horn of Might", 120, false, true)
    eq(Pair(ns, "Battle Shout", "Horn of Might").swaps, 3)
    check(Last(ns.db.report.places.lines):find(" Horn of Might came on a friend as Battle Shout went before its time: "
        .. "nothing new$"), Last(ns.db.report.places.lines))
    Clean(w)
end)

test("place: /se same forget turns off what the addon learned, for good, and naming the effect brings it back", function()
    local w, ns, boar = Simple()
    local function Twice()
        for _ = 1, 2 do
            w:applyAura(boar, "Rend", 21, true)
            w:advance(0.3)
            Swap(w, boar, "Rend", "Garrote", 18)
            w:removeAura(boar, "Garrote")
            w:advance(2)
        end
        w:applyAura(boar, "Garrote", 18, false)
        w:advance(0.3)
    end
    Twice()
    eq(w:icon("ActionButton1"), "cross")
    -- Taking back an effect you named leaves what the addon learned.
    w:slash("same rend = Deep Cut")
    w:drain()
    Replies(w, "same forget rend = deep cut", "The icon for Rend no longer treats Deep Cut like the skill's own "
        .. "effect.")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(Pair(ns, "Rend", "Garrote").apart, nil)
    Replies(w, "same forget rend", "The icon for Rend no longer treats Garrote like the skill's own effect. What the "
        .. "addon had learned of this by itself stays off, whatever the game shows next. To bring an effect back, name "
        .. "it with /se same Rend = <effect>.")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    w:removeAura(boar, "Garrote")
    w:advance(2)
    Twice()
    eq(w:icon("ActionButton1"), "check", "seen twice more, and still off")
    w:slash("same rend = garrote")
    w:advance(0.3)
    w:drain()
    eq(w:icon("ActionButton1"), "cross", "what you say holds over what the game showed")
    eq(ns.db.spells.Rend.same[1], "Garrote", "spelled as the game was seen to spell it")
    Replies(w, "same forget rend = garrote", "The icon for Rend no longer treats Garrote like the skill's own effect.")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    eq(ns.db.spells.Rend, nil, "and nothing is left of the choice")
    Clean(w)
end)

test("place: /se auto forgets what was learned about one skill's effect, and /se reset all of it", function()
    local w, ns, boar = Simple()
    local function Twice(other)
        for _ = 1, 2 do
            w:applyAura(boar, "Rend", 21, true)
            w:advance(0.3)
            Swap(w, boar, "Rend", other, 18)
            w:removeAura(boar, other)
            w:advance(2)
        end
    end
    Twice("Garrote")
    for _ = 1, 2 do
        w:applyBuff("Battle Shout", 120, true)
        w:advance(0.3)
        Swap(w, w.player, "Battle Shout", "Horn of Might", 120, false, true)
        w:removeAura(w.player, "Horn of Might")
        w:advance(2)
    end
    w:slash("same rend = Rupture")
    w:slash("same battle shout = War Cry")
    eq(#ns.Spells:SameAs("Rend"), 2)
    eq(#ns.Spells:SameAs("Battle Shout"), 2)
    w:slash("auto rend")
    eq(#ns.Spells:SameAs("Rend"), 0, "the effect you named and the one the addon learned")
    eq(Pair(ns, "Rend", "Garrote"), nil)
    eq(#ns.Spells:SameAs("Battle Shout"), 2, "another skill's are left alone, named and learned")
    w:applyAura(boar, "Garrote", 18, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    w:removeAura(boar, "Garrote")
    w:advance(2)

    Twice("Garrote")
    eq(#ns.Spells:SameAs("Rend"), 1, "learned afresh")
    w:slash("reset")
    w:advance(0.5)
    eq(#ns.Spells:SameAs("Rend"), 0)
    eq(#ns.Spells:SameAs("Battle Shout"), 0)
    eq(next(ns.db.alike or {}), nil)
    Clean(w)
end)

test("place: a name typed in small letters is put right the first time the game shows the effect", function()
    local w, ns, boar = Simple()
    w:slash("same rend = garrote")
    eq(ns.db.spells.Rend.same[1], "garrote", "nothing by that name has been seen yet")
    w:advance(0.3)
    w:drain()
    eq(w:icon("ActionButton1"), "check")
    w:applyAura(boar, "Garrote", 18, false)
    w:advance(0.3)
    eq(ns.db.spells.Rend.same[1], "Garrote")
    eq(w:icon("ActionButton1"), "cross", "and it is found on the boar at once")
    -- From here on the name is known, however it is typed.
    Replies(w, "same battle shout = GARROTE", "From now on, whoever has Garrote counts as having the buff of Battle "
        .. "Shout. The name has to be the one the game shows on the effect, though capital letters do not matter. To "
        .. "take this back, type /se same forget Battle Shout = Garrote.")
    eq(ns.db.spells["Battle Shout"].same[1], "Garrote")
    -- A skill the game knows by that name gives its spelling too.
    w:slash("same rend = mortal strike")
    eq(ns.db.spells.Rend.same[2], "Mortal Strike")
    Clean(w)
end)

test("place: when your skill is seen to land, what was kept of the other effect on that enemy is dropped", function()
    local w, ns, boar = Simple({ saved = Framed() })
    w:slash("same rend = Garrote")
    w:applyAura(boar, "Garrote", 60, false)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    w:cast(REND) -- you use it all the same, and it is seen to land
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "Rend is on the boar")
    w:advance(21)
    eq(w:icon("ActionButton1"), "check", "Rend took the place of Garrote, which is not counted on for the rest of its "
        .. "minute")
    Clean(w)
end)

test("place: a group member's cast of an effect that counts for your skill is followed in a fight", function()
    local w, ns, boar, warrior = Party(nil, DEMO, REND)
    Rivals(w)
    Open(w)
    eq(w:icon("ActionButton1"), "check")
    w:partyCast(warrior, BELLOW)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "nobody has said that Bellow counts for anything")
    eq((ns.db.report.others or { followed = 0 }).followed, 0)
    Lose(boar, "Bellow")
    w:slash("same demoralizing shout = Bellow")
    w:partyCast(warrior, BELLOW, { miss = true })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "nothing changed on the boar, so theirs left nothing")
    w:partyCast(warrior, BELLOW)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "their Bellow landed on the boar, and a shout would add nothing to it")
    eq(w:icon("ActionButton2"), "check", "Rend has nothing to do with it")
    w:advance(29.4)
    eq(w:icon("ActionButton1"), "cross", "for the 30 seconds their skill's tooltip gives it")
    w:advance(0.6)
    eq(w:icon("ActionButton1"), "check")
    local others = ns.db.report.others
    eq(others.followed, 2)
    eq(others.landed, 1)

    -- Theirs landing where yours was: the one that landed last is the one that is there.
    w:cast(DEMO)
    w:advance(10)
    eq(w:icon("ActionButton1"), "cross")
    w:partyCast(warrior, BELLOW)
    w:advance(0.3)
    eq(Booked(ns, "Demoralizing Shout"), nil, "your shout has made way for it")
    eq(w:icon("ActionButton1"), "cross")
    w:advance(30)
    eq(w:icon("ActionButton1"), "check", "your shout would have had five seconds left, had it stayed")
    Clean(w)
end)

test("place: where the game keeps a group member's spell secret in a fight, their cast cannot be followed", function()
    local w, ns, boar, warrior = Party({ groupCasts = "secret" }, DEMO, REND)
    Rivals(w)
    w:slash("same demoralizing shout = Bellow")
    Open(w)
    w:partyCast(warrior, BELLOW)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "nothing says what they cast, or what came on the boar")
    Clean(w)
end)

--- Rend, Sunder Armor and Thunder Clap on the bars, each known to show in
--- the frame of its cast, a boar targeted, and a client that tells what kind
--- of change it reports.
local function Telling()
    local w, ns = Bar({ saved = Framed(), auraPayload = "lists" }, REND, SUNDER, CLAP)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    return w, ns, boar
end

--- Another enemy joins the fight carrying somebody's curse, and is targeted.
local function Cursed(w, name)
    local mob = w:addMob(name)
    w:showPlate(mob)
    w:target(mob)
    w:applyAura(mob, "Curse of Weakness", 600, false)
    w:advance(1)
    return mob
end

test("place: in a fight, a landing as another effect goes is written down, and nothing is made of it", function()
    local w, ns, boar = Telling()
    w:applyAura(boar, "Garrote", 60, false)
    w:applyAura(boar, "Hamstring", 3, false)
    w:applyAura(boar, "Sunder Armor", 30, true, nil, nil, SUNDERED)
    w:advance(0.3)
    w:cast(SUNDER) -- the fight starts
    w:advance(2)
    w:cast(CLAP)
    w:advance(2)
    -- Garrote goes in the moment Rend lands: one report tells of both.
    Lose(boar, "Garrote")
    boar.owed = "removed"
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    local places = ns.db.report.places
    eq(places.fights, 1)
    eq(places.swaps, 0)
    eq(#places.lines, 1)
    check(Last(places.lines):find("^%d:%d%d%.%d Rend landed on Boar as another effect went in the same moment, and was "
        .. "not there before: the books held Garrote, Sunder Armor, Thunder Clap there$"), Last(places.lines))
    eq(next(ns.db.alike), nil, "the game does not say in a fight which effect went")

    -- A renewal that is reported that way says nothing: Rend was there before.
    w:advance(5)
    boar.owed = "removed"
    w:cast(REND)
    w:advance(0.5)
    eq(places.fights, 1)

    -- On an enemy the books hold nothing of.
    local sow = Cursed(w, "Sow")
    Lose(sow, "Curse of Weakness")
    sow.owed = "removed"
    w:cast(REND)
    w:advance(0.5)
    eq(places.fights, 2)
    check(Last(places.lines):find(" Rend landed on Sow as another effect went in the same moment, and was not there "
        .. "before: the books held nothing else there$"), Last(places.lines))

    -- Told in two reports of one moment: the one that went first, or the one that came.
    local bear = Cursed(w, "Bear")
    Lose(bear, "Curse of Weakness")
    w:auraChanged(bear, "removed")
    w:cast(REND)
    w:advance(0.5)
    eq(places.fights, 3)
    check(Last(places.lines):find(" Rend landed on Bear as ", 1, true), Last(places.lines))

    local stag = Cursed(w, "Stag")
    Lose(stag, "Curse of Weakness")
    w:cast(REND)
    w:auraChanged(stag, "removed")
    w:advance(0.5)
    eq(places.fights, 4)
    check(Last(places.lines):find(" Rend landed on Stag as ", 1, true), Last(places.lines))

    -- A landing with nothing going is not written down.
    local wolf = Cursed(w, "Wolf")
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    eq(places.fights, 4)
    Clean(w)
end)

test("place: a renewal that the game reports as one effect going and one coming is not written down", function()
    local w, ns = Bar({ saved = Framed(), auraPayload = "lists", refreshReplaces = true }, REND, SUNDER, CLAP)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.3)
    w:cast(REND)
    w:advance(5)
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    check((ns.db.report.reports.kinds.both or 0) > 0, "the renewal came as an effect going and one coming, in one report")
    eq((ns.db.report.places or { fights = 0 }).fights, 0, "Rend was there before: it took nothing's place")
    Clean(w)
end)

test("place: a cast the game also called a miss, or the enemy immune to, is not written down as a landing", function()
    local w, ns, boar = Telling()
    w:cast(SUNDER)
    w:advance(2)
    local sow = Cursed(w, "Sow")
    w:cast(REND, { miss = true, word = "DODGE" })
    w:auraChanged(sow, { "added", "removed" }) -- somebody's effect took the place of the curse in that moment
    w:advance(3)
    local elemental = Cursed(w, "Elemental")
    elemental.immune = true
    w:cast(REND)
    w:auraChanged(elemental, { "added", "removed" })
    w:advance(3)
    eq((ns.db.report.places or { fights = 0 }).fights, 0)
    Clean(w)
end)

test("place: a mistake in that note does not get in the way of the cast being judged", function()
    local w, ns, boar = Simple({ saved = Framed(), auraPayload = "lists" })
    w:cast(HEROIC)
    w:advance(1)
    ns.NoteSwapped = function()
        error("the note went wrong")
    end
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    check(ns.db.report.refusals["a note of an effect making way"]:find("the note went wrong", 1, true),
        ns.db.report.refusals["a note of an effect making way"])
    Clean(w)
end)

local SAME_HOW = "Type the skill, an equals sign, and the name of the effect that counts as the skill's own. For example: "
    .. "/se same Demoralizing Shout = Demoralizing Roar. Type /se same by itself to list what counts for each skill."
local SAME_SPELLING = " The name has to be the one the game shows on the effect, though capital letters do not matter."

test("place: /se same says what it did, what is missing, and how to take it back", function()
    local w, ns, boar = Talkative()
    Replies(w, "same", "No other effect counts as the effect of one of your skills yet. Some effects will not go on an "
        .. "enemy together: the new one only takes the place of the old one, or is kept off by it. Where an enemy "
        .. "already has such an effect, your skill's icon shows what it would show for the skill's own effect. The "
        .. "addon learns two such effects by itself once it has seen one take the other's place twice outside a "
        .. "fight, with one of the two another player's. If you know of two, type /se same <skill> = <effect>, with "
        .. "the effect's name as the game shows it. For example: /se same Demoralizing Shout = Demoralizing Roar.")
    Replies(w, "same rend", SAME_HOW)
    Replies(w, "same rend =", SAME_HOW)
    Replies(w, "same = garrote", SAME_HOW)
    Replies(w, "same rend = |", SAME_HOW)
    eq(ns.db.spells.Rend, nil, "nothing is kept of a command with a part missing")
    Replies(w, "same nonsense = garrote", "No skill called \"nonsense\" is on your action bars.")
    Replies(w, "same rend = rend", "That is the name of the skill itself. The icon for Rend looks for its own effect "
        .. "anyway.")
    Replies(w, "same rend = Garrote", "From now on, an enemy that has Garrote counts as having the debuff of Rend, "
        .. "whoever put it there." .. SAME_SPELLING .. " To take this back, type /se same forget Rend = Garrote.")
    Replies(w, "same rend = garrote", "That effect already counts as the effect of Rend, because you named it before.")
    eq(#ns.db.spells.Rend.same, 1)
    -- A link to the effect, as a shift-click puts one into the chat line, gives its name.
    Replies(w, "SAME rend = |cff71d5ff|Hspell:703:0|h[Deep Cut]|h|r", "From now on, an enemy that has Deep Cut counts "
        .. "as having the debuff of Rend, whoever put it there." .. SAME_SPELLING .. " To take this back, type /se same "
        .. "forget Rend = Deep Cut.")
    Replies(w, "same heroic = Garrote", "From now on, an enemy that has Garrote counts as having the debuff of Heroic "
        .. "Strike, whoever put it there. Heroic Strike has no icon right now, so this only matters once it has one."
        .. SAME_SPELLING .. " To take this back, type /se same forget Heroic Strike = Garrote.")
    Replies(w, "same mortal strike = Garrote", "From now on, Garrote counts as the effect of Mortal Strike, whoever it "
        .. "comes from. Mortal Strike is not on your action bars right now, so this only matters once it is."
        .. SAME_SPELLING .. " To take this back, type /se same forget Mortal Strike = Garrote.")
    Replies(w, "same battle = Horn of Might", "From now on, whoever has Horn of Might counts as having the buff of "
        .. "Battle Shout." .. SAME_SPELLING .. " To take this back, type /se same forget Battle Shout = Horn of Might.")

    eq(Answer(w, "same"), SAID .. "These effects count as the effect of one of your skills. Where an enemy, or you, "
        .. "already have one of them, the skill's icon shows what it would show for the skill's own effect:\n"
        .. "  Battle Shout: Horn of Might (named by you)\n"
        .. "  Heroic Strike: Garrote (named by you)\n"
        .. "  Mortal Strike: Garrote (named by you)\n"
        .. "  Rend: Deep Cut (named by you), Garrote (named by you)\n"
        .. "  Type /se same <skill> = <effect> to name another one, or /se same forget <skill> to clear them for a "
        .. "skill. In a fight the game hides the effects on enemies, so the addon goes by what it read on them before "
        .. "the fight and by the casts of your group that it can follow.")

    Replies(w, "same forget", "Type the skill's name after it. /se same forget <skill> clears every effect that counts "
        .. "as that skill's own, and /se same forget <skill> = <effect> clears one of them.")
    Replies(w, "same forget = garrote", "Type the skill's name after it. /se same forget <skill> clears every effect "
        .. "that counts as that skill's own, and /se same forget <skill> = <effect> clears one of them.")
    Replies(w, "same forget rend =", "Type the effect's name after the equals sign, or leave the equals sign out to "
        .. "clear every effect that counts as the skill's own. For example: /se same forget Demoralizing Shout.")
    Replies(w, "same forget rend = nothing", "No effect called \"nothing\" counted as the effect of Rend.")
    eq(#ns.db.spells.Rend.same, 2, "and the others are left")
    Replies(w, "same forget thunder", "No other effect counted as the effect of Thunder Clap.")
    Replies(w, "same forget rend = garrote", "The icon for Rend no longer treats Garrote like the skill's own effect.")
    eq(#ns.db.spells.Rend.same, 1)
    w:slash("same rend = Rupture")
    w:drain()
    Replies(w, "same forget rend", "The icon for Rend no longer treats Deep Cut and Rupture like the skill's own "
        .. "effect.")
    eq(ns.db.spells.Rend, nil)

    -- No more than eight for one skill.
    for i = 1, 8 do
        w:slash("same rend = Bleed " .. i)
    end
    w:drain()
    Replies(w, "same rend = Bleed 9", "You have named as many effects for Rend as the addon keeps for one skill. Take "
        .. "one back first with /se same forget Rend = <effect>.")
    eq(#ns.db.spells.Rend.same, 8)
    local help = Answer(w, "help")
    check(help:find("\n  /se same <skill> = <effect> - counts another effect like the skill's own, where the two will "
        .. "not go on an\n    enemy together. /se same lists these effects, and /se same forget <skill> clears them for "
        .. "a skill\n", 1, true), help)
    Clean(w)
end)

test("place: /se same and /se list name the effects that count for a skill, and who said so", function()
    local w, ns, boar = Talkative()
    for _ = 1, 2 do
        w:applyAura(boar, "Rend", 21, true)
        w:advance(0.3)
        Swap(w, boar, "Rend", "Garrote", 18)
        w:removeAura(boar, "Garrote")
        w:advance(2)
    end
    w:slash("same rend = Deep Cut")
    w:slash("same shield = Barkskin")
    w:drain()
    local same = Answer(w, "same")
    check(same:find("\n  Rend: Deep Cut (named by you), Garrote (shown by the game)\n", 1, true), same)
    check(same:find("\n  Shield Block: Barkskin (named by you)\n", 1, true), same)
    local list = Answer(w, "list")
    check(list:find("Rend|r puts a debuff that lasts 21 seconds on your target. It has an icon because the addon has "
        .. "seen its debuff on an enemy. The icon treats Deep Cut (named by you) and Garrote (shown by the game) like "
        .. "the skill's own effect.\n", 1, true), list)
    check(list:find("lasts 10 seconds. It has an icon because its tooltip describes a buff that lasts for a while. The "
        .. "icon treats Barkskin (named by you) like the skill's own effect.\n", 1, true), list)
    check(not list:find("Thunder Clap|r[^\n]*like the skill's own effect"), "a skill with none says nothing of it: " .. list)
    -- One you named that the game showed as well is yours.
    w:slash("same rend = Garrote")
    w:drain()
    check(Answer(w, "same"):find("\n  Rend: Deep Cut (named by you), Garrote (named by you)\n", 1, true))
    Clean(w)
end)

test("place: their cast goes to the enemies their own skill goes to, for as long as theirs lasts", function()
    local w, ns, boar, warrior = Party(nil, CLAP, REND, SHOUT, HEROIC)
    Rivals(w)
    local sow = w:addMob("Sow")
    w:showPlate(sow)
    w:slash("same thunder clap = Garrote")
    w:slash("same rend = Howl")
    w:slash("same rend = Bellow")
    w:slash("same battle shout = Horn of Might")
    w:slash("same battle shout = Shield Block")
    w:slash("same heroic strike = Curse of Frailty")
    w:cast(REND, { miss = true, hits = { boar, sow } }) -- both are in the fight, and nothing is on either
    w:advance(2)
    eq(w:icon("ActionButton1"), "check")

    w:partyCast(warrior, GARROTE) -- on the boar, which they have targeted
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "one of the two enemies has what Thunder Clap would not go over")
    w:partyCast(warrior, BELLOW) -- on every enemy in the fight
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "Bellow is nothing to Thunder Clap")
    eq(w:icon("ActionButton2"), "cross", "the boar has their Bellow, which you said Rend would not go over")
    w:target(sow)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross", "and so has the sow: theirs goes to every enemy, though Rend goes to one")
    w:target(boar)
    w:advance(17)
    eq(w:icon("ActionButton1"), "partial", "17.9 seconds after their Garrote")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "it has run out, after the 18 seconds their skill's tooltip gives it")
    eq(w:icon("ActionButton2"), "cross", "Bellow has twelve seconds left")
    w:advance(11.5)
    eq(w:icon("ActionButton2"), "cross")
    w:advance(0.8)
    eq(w:icon("ActionButton2"), "check")

    -- A skill of theirs whose tooltip gives no time is given no longer than
    -- another player's copy of your own skill would be.
    eq(w:icon("ActionButton2"), "check")
    w:partyCast(warrior, HOWL)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross")
    w:advance(13.4)
    eq(w:icon("ActionButton2"), "cross", "two thirds of Rend's 21 seconds")
    w:advance(0.6)
    eq(w:icon("ActionButton2"), "check")

    -- A buff of theirs that comes on you.
    eq(w:icon("ActionButton3"), "check")
    w:partyCast(warrior, HORN)
    w:advance(0.3)
    eq(w:icon("ActionButton3"), "cross", "their horn is on you, and a shout would add nothing to it")
    w:advance(59.4)
    eq(w:icon("ActionButton3"), "cross")
    w:advance(0.6)
    eq(w:icon("ActionButton3"), "check")

    -- A buff of theirs that only ever goes on its caster is not taken to be on you.
    local followed = ns.db.report.others.followed
    w:partyCast(warrior, BLOCK)
    w:applyBuff("Rejuvenation", 12, false) -- something else comes on you in that moment
    w:advance(0.3)
    eq(w:icon("ActionButton3"), "check")
    -- And a cast is not followed for a skill that has no icon.
    w:partyCast(warrior, FRAILTY)
    w:advance(0.3)
    eq(ns.db.report.others.followed, followed)
    Clean(w)
end)

test("place: once the fight is over, what is read on the enemy is what counts again", function()
    local w, ns, boar, warrior = Party(nil, DEMO, REND)
    Rivals(w)
    w:slash("same demoralizing shout = Bellow")
    w:slash("same rend = Garrote")
    w:applyAura(boar, "Garrote", 18, false)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross")
    Open(w)
    w:partyCast(warrior, BELLOW)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    -- Both are taken off the boar, which nothing tells an addon of in a fight.
    boar.auras = {}
    w:advance(5)
    eq(w:icon("ActionButton1"), "cross", "still counted on")
    eq(w:icon("ActionButton2"), "cross")
    w:leaveCombat()
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "the boar was read, and has neither")
    eq(w:icon("ActionButton2"), "check")

    -- And one that was renewed in the fight is there for as long as it says.
    w:applyAura(boar, "Garrote", 18, false)
    w:advance(0.3)
    Open(w)
    w:advance(10)
    boar.auras[1].expirationTime = w.clock + 18 -- somebody put it on again
    w:advance(8)
    eq(w:icon("ActionButton2"), "check", "by the books it has run out")
    w:leaveCombat()
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross", "and here it is, with ten seconds left")
    w:advance(10)
    eq(w:icon("ActionButton2"), "check")
    Clean(w)
end)

test("place: a buff named for a skill counts on the friend you have targeted as well", function()
    local w, ns = Bar(nil, SHOUT, BLOCK)
    local guard = w:addMob("Guard", { hostile = false })
    w:slash("same battle shout = Horn of Might")
    w:slash("same shield block = Barkskin")
    w:applyBuff("Horn of Might", 60, false, guard)
    w:applyBuff("Barkskin", 60, false, guard)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "nothing on you")
    w:target(guard)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the guard has the horn, and the shout would go to the guard")
    eq(w:icon("ActionButton2"), "check", "Shield Block only ever goes on you, and you have nothing")
    w:target(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("place: a skill of yours that is only guessed to have left nothing does not count for another", function()
    local w, ns, boar = Party({ saved = Framed() }, REND, SUNDER)
    w:slash("same sunder armor = Rend")
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross", "Rend is on the boar, and you said Sunder Armor would not go over it")
    w:advance(10)
    -- Your next Rend is dodged, and a frame later somebody else's effect lands on the boar.
    w:cast(REND, { miss = true, word = "DODGE" })
    w:advance(0.05)
    w:applyAura(boar, "Mortal Wounds", 10, false)
    w:advance(0.3)
    Guessed(ns, "Rend", "missed")
    eq(w:icon("ActionButton2"), "cross", "the Rend it came on top of is there until it would have run out")
    w:advance(10)
    eq(w:icon("ActionButton2"), "cross")
    w:advance(1)
    eq(w:icon("ActionButton2"), "check", "and no Rend after that, by the best guess")
    Guessed(ns, "Rend", "missed", "though the books still hold the cast")
    Clean(w)
end)

test("place: with a long time between looks, one look after the other still shows what took whose place", function()
    local w, ns = Simple()
    local bars = { Rend = true }
    local function Read(key, at, name, theirs)
        ns.Tracker:Listed(key, { [name] = { duration = 30, expires = at + 30, theirs = theirs } }, bars, at, true)
    end
    local now = ns.Now()
    Read("one", now, "Rend")
    Read("one", now + 1.9, "Garrote", true)
    eq(Pair(ns, "Rend", "Garrote"), nil, "looking five times a second, 1.9 seconds is not one look after the other")
    ns.db.interval = 2
    Read("two", now, "Rend")
    Read("two", now + 1.9, "Garrote", true)
    eq(Pair(ns, "Rend", "Garrote").swaps, 1, "looking every two seconds, it is")
    Read("three", now, "Rend")
    Read("three", now + 2.2, "Garrote", true)
    eq(Pair(ns, "Rend", "Garrote").swaps, 1)
    check(Last(ns.db.report.places.lines):find(" Garrote came on an enemy the game does not name as Rend went before "
        .. "its time: seen once so far$"), Last(ns.db.report.places.lines))
    Clean(w)
end)

test("place: an effect that was only heard of in a fight teaches nothing when it is not there afterwards", function()
    local w, ns, boar, warrior = Party(nil, DEMO, REND)
    Rivals(w)
    w:slash("same demoralizing shout = Bellow")
    w:applyAura(boar, "Hamstring", 60, false) -- something to read on the boar
    w:advance(0.3)
    boar.engaged = true
    w:enterCombat()
    w:advance(0.1)
    w:partyCast(warrior, BELLOW)
    w:advance(0.1)
    eq(w:icon("ActionButton1"), "cross", "their Bellow was heard to land")
    -- The fight is over in a moment. Bellow is gone, and your shout is on the boar.
    Lose(boar, "Bellow")
    w:leaveCombat()
    w:applyAura(boar, "Demoralizing Shout", 45, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(next(ns.db.alike), nil, "whether Bellow was ever read there is not known, so nothing is made of its going")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Totems
--------------------------------------------------------------------------------

--- An enemy's totem, put down in the middle of the fight: in the fight, with
--- its nameplate showing. `takes` names the effects that land on it all the
--- same (true for every one).
local function Totem(w, name, takes)
    local totem = w:addMob(name or "Searing Totem", { totem = true, takes = takes, engaged = true })
    w:showPlate(totem)
    return totem
end

--- What the addon has on its books for an effect by this name on one
--- creature, as Booked has it for any.
local function BookedOn(ns, mob, name)
    for _, effect in ipairs(ns.Tracker:Describe(ns.Now())) do
        if effect.name == name and effect.key == mob.guid then
            return effect
        end
    end
    return nil
end

--- What the addon keeps of totems for a spell.
local function OfTotems(ns, spell)
    local kinds = ns.db.immune[spell]
    return kinds and kinds["*totems"] or nil
end

test("totem: a skill that hits every enemy around you leaves a totem out from the start", function()
    local w, ns = Bar({ saved = Framed() }, CLAP, REND)
    local kobolds = { w:addMob("Kobold"), w:addMob("Kobold") }
    w:showPlate(kobolds[1])
    w:showPlate(kobolds[2])
    w:target(kobolds[1])
    local totem = Totem(w)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")
    w:cast(CLAP, { hits = { kobolds[1], kobolds[2], totem } })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "both kobolds have it, and the totem never will")
    local report = ns.db.report
    check(Last(report.casts):find("Thunder Clap (debuff, hidden, waited for a report): changed x2, taken as immune, "
        .. "0.00s after the cast", 1, true), Last(report.casts))
    eq(report.verdicts["taken as immune"], 1)
    eq(report.verdicts.silent, nil, "the totem's silence is no cast that left nothing")
    eq(#report.combat.learned, 0, "nothing was said, and nothing learned")
    eq(ns.db.immune["Thunder Clap"], nil, "nothing is kept of it either")

    -- A kobold without it is a reason to cast, as ever.
    kobolds[3] = w:addMob("Kobold", { engaged = true })
    w:showPlate(kobolds[3])
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "a third kobold has joined the fight without it")
    w:cast(CLAP, { hits = { kobolds[1], kobolds[2], kobolds[3], totem } })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(29)
    eq(w:icon("ActionButton1"), "cross", "for as long as the kobolds carry it")
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "it has run out on the kobolds: worth casting for them")

    -- With only the totem left, there is nobody to cast it for.
    w:kill(kobolds[3])
    w:kill(kobolds[2])
    w:kill(kobolds[1])
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "only the totem is left")
    Clean(w)
end)

test("totem: a skill for one enemy shows the red X on a totem before the first cast", function()
    local w, ns = Bar({ saved = Framed() }, REND, SUNDER, HEROIC)
    local kobold = Meet(w, "Kobold")
    eq(w:icon("ActionButton1"), "check")
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    local totem = Totem(w)
    w:target(totem)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "a totem does not bleed")
    eq(w:icon("ActionButton2"), "cross", "and no stack of Sunder Armor will ever be on it")
    eq(w:icon("ActionButton3"), nil, "a skill without an effect has no icon, as on any enemy")
    eq(Booked(ns, "Sunder Armor"), nil)
    w:target(kobold)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check", "the kobold is another matter")

    -- Cast through the red X: the game says what the icon said.
    w:target(totem)
    w:advance(0.3)
    w:cast(SUNDER)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross")
    local report = ns.db.report
    check(Last(report.casts):find("Sunder Armor (debuff, hidden, waited for a report): immune; the game said IMMUNE",
        1, true), Last(report.casts))
    eq(OfTotems(ns, "Sunder Armor"), nil)

    -- With no enemy targeted in the fight, a totem is nobody to use it for.
    w:kill(kobold)
    w:target(nil)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "only the totem is in sight, and Rend does nothing for it")
    local second = w:addMob("Kobold")
    second.engaged = true
    w:showPlate(second)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "another kobold has come: Rend may go to it next")
    Clean(w)
end)

test("totem: casting at a totem again and again costs a skill nothing", function()
    local w, ns = Bar({ saved = Proven() }, CLAP, REND)
    local totem = Totem(w, "Stoneclaw Totem")
    w:target(totem)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    for _ = 1, 8 do
        w:cast(CLAP, { hits = { totem } })
        w:advance(3)
        w:cast(REND, { word = false })
        w:advance(3)
    end
    eq(w:icon("ActionButton1"), "cross", "Thunder Clap has its icon still")
    eq(w:icon("ActionButton2"), "cross", "and so has Rend")
    local report = ns.db.report
    eq(report.verdicts["taken as immune"], 16, "nothing was expected of any of them")
    eq(report.verdicts.silent, nil)
    local learned = ns.db.learned
    eq(learned["Thunder Clap"] and learned["Thunder Clap"].casts, nil, "and nothing was held against the skills")
    eq(learned.Rend and learned.Rend.casts, nil)
    eq(Booked(ns, "Thunder Clap"), nil, "nor was anything taken to have landed")
    eq(Booked(ns, "Rend"), nil)
    Clean(w)
end)

test("totem: a skill seen to land on totems twice is judged on a totem like on any enemy from then on", function()
    local takes = { ["Thunder Clap"] = true }
    local w, ns = Bar({ saved = Framed() }, CLAP, REND)
    local kobold = Meet(w, "Kobold")
    local first = Totem(w, "Earthbind Totem", takes)
    w:advance(0.3)
    w:cast(CLAP, { hits = { kobold, first } })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    local report = ns.db.report
    check(Last(report.casts):find("Thunder Clap (debuff, hidden, waited for a report): changed x2, 0.00s after the "
        .. "cast", 1, true), Last(report.casts))
    eq(OfTotems(ns, "Thunder Clap").took, 1)
    eq(OfTotems(ns, "Thunder Clap").passes, nil)
    check(Last(report.combat.learned):find("Thunder Clap on Earthbind Totem: seen to land on a totem once, which may "
        .. "have been something else: totems stay left out until it is seen again", 1, true),
        Last(report.combat.learned))
    w:drain()
    local list = Answer(w, "immune")
    check(list:find("That ends for a skill once the addon sees its effect on a totem.", 1, true), list)
    Replies(w, "immune forget rend", "No enemy was on the list as immune to Rend.")

    -- The next totem is left out still: one change in the moment of a cast
    -- may have been something else.
    local second = Totem(w, "Earthbind Totem", takes)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the kobold has it, and a totem counts as immune still")
    w:cast(CLAP, { hits = { kobold, first, second } })
    w:advance(0.3)
    eq(OfTotems(ns, "Thunder Clap").took, 2, "it landed on another totem, on another occasion")
    eq(OfTotems(ns, "Thunder Clap").passes, true)
    check(Last(report.combat.learned):find("Thunder Clap on Earthbind Totem: seen to land on a totem for the second "
        .. "time, so totems are judged like any other enemy for it from now on", 1, true),
        Last(report.combat.learned))
    eq(#report.combat.learned, 2)

    -- From now on a totem without it is a reason to cast.
    local third = Totem(w, "Stoneskin Totem", takes)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "the third totem does not have it yet")
    w:cast(CLAP, { hits = { kobold, first, second, third } })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(OfTotems(ns, "Thunder Clap").took, 2, "nothing is left to learn")
    eq(#report.combat.learned, 2)
    w:target(third)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross", "which says nothing of Rend: a totem counts as immune to that still")
    eq(OfTotems(ns, "Rend"), nil)
    Clean(w)

    -- It is kept with the settings.
    local w2, ns2 = Bar({ saved = w.env.StatusEfficiencyDB }, CLAP, REND)
    local boar = Meet(w2, "Boar")
    local totem = Totem(w2, "Stoneskin Totem", takes)
    w2:advance(0.3)
    w2:cast(CLAP, { hits = { boar } })
    w2:advance(0.3)
    eq(w2:icon("ActionButton1"), "partial", "known from the first moment of the next session")
    eq(OfTotems(ns2, "Thunder Clap").passes, true)
    w2:target(totem)
    w2:advance(0.3)
    eq(w2:icon("ActionButton2"), "cross")
    Clean(w2)
end)

test("totem: several totems that change in the moment of one cast are one occasion", function()
    local takes = { ["Thunder Clap"] = true }
    local w, ns = Bar({ saved = Framed() }, CLAP, REND)
    local kobold = Meet(w, "Kobold")
    local totems = { Totem(w, "Searing Totem", takes), Totem(w, "Stoneskin Totem", takes) }
    w:advance(0.3)
    w:cast(CLAP, { hits = { kobold, totems[1], totems[2] } })
    w:advance(0.3)
    eq(OfTotems(ns, "Thunder Clap").took, 1, "whatever else it may have been, it was the same for both")
    eq(OfTotems(ns, "Thunder Clap").passes, nil)
    eq(#ns.db.report.combat.learned, 1)
    local third = Totem(w, "Healing Ward", takes)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "a totem counts as immune still")
    w:cast(CLAP, { hits = { kobold, totems[1], totems[2], third } })
    w:advance(0.3)
    eq(OfTotems(ns, "Thunder Clap").took, 2)
    eq(OfTotems(ns, "Thunder Clap").passes, true)
    Clean(w)
end)

test("totem: a skill's effect read off a totem settles it at once", function()
    local w, ns = Bar({ saved = Framed() }, REND, SUNDER)
    local totem = w:addMob("Searing Totem", { totem = true })
    w:showPlate(totem)
    w:target(totem)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "a totem counts as immune")
    -- Out of a fight everything on it can be read, and there is a Rend.
    w:applyAura(totem, "Rend", 21, true)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "it has Rend")
    eq(OfTotems(ns, "Rend").passes, true)
    check(Last(ns.db.report.combat.learned):find("Rend on Searing Totem: its effect was read off a totem, so totems are "
        .. "judged like any other enemy for it from now on", 1, true), Last(ns.db.report.combat.learned))
    local second = w:addMob("Stoneclaw Totem", { totem = true })
    w:showPlate(second)
    w:target(second)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the next totem can take a Rend, as far as is known now")
    eq(w:icon("ActionButton2"), "cross", "and no Sunder Armor, as far as is known")
    Clean(w)

    -- A cast seen to land on a totem in a fight is one occasion. The effect
    -- read off that totem when the fight is over settles it.
    w, ns = Bar({ saved = Framed() }, REND, SUNDER)
    local kobold = Meet(w, "Kobold")
    w:cast(SUNDER)
    w:advance(0.3)
    totem = Totem(w, "Searing Totem", true)
    w:target(totem)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    w:cast(REND) -- through the red X
    w:advance(0.3)
    eq(OfTotems(ns, "Rend").took, 1)
    eq(OfTotems(ns, "Rend").passes, nil)
    w:kill(kobold)
    w:leaveCombat()
    w:advance(0.5)
    eq(OfTotems(ns, "Rend").passes, true, "now it can be read there")
    eq(OfTotems(ns, "Rend").took, 1)
    eq(#ns.db.report.combat.learned, 2)
    Clean(w)
end)

test("totem: with enemy nameplates off, a totem the game names in another way is left out as well", function()
    local w, ns = Unplated()
    local bandit = Foe(w, "Bandit", 3)
    local totem = w:addMob("Searing Totem", { totem = true, distance = 3, engaged = true })
    w:target(bandit)
    w:focus(totem)
    w:enterCombat()
    w:advance(0.5)
    eq(totem.plate, nil, "no nameplates")
    eq(w:icon("ActionButton1"), "check")
    w:cast(CLAP)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "the bandit has it, and your focus is a totem")
    w:advance(3)
    check(Last(ns.db.report.casts):find("Thunder Clap (debuff, hidden, waited for a report): changed, taken as immune",
        1, true), Last(ns.db.report.casts))
    eq(w:icon("ActionButton2"), "check", "Demoralizing Shout is not on the bandit")
    Clean(w)
end)

test("totem: where casts are taken to land for want of reports, none is taken to land on a totem", function()
    -- A client that never reports a unit's effects changing: every cast is taken to have landed.
    local quiet = { doubt = { player = BUILD, target = BUILD, softenemy = BUILD, plate = BUILD } }
    local w, ns = Bar({ auraEvents = false, saved = quiet }, CLAP, REND)
    local kobold = Meet(w, "Kobold")
    local totem = Totem(w)
    w:cast(REND) -- the fight is on
    w:advance(0.3)
    w:cast(CLAP, { hits = { kobold, totem } })
    w:advance(0.05)
    check(BookedOn(ns, kobold, "Thunder Clap"), "taken to be on the kobold from the moment of the cast")
    eq(BookedOn(ns, totem, "Thunder Clap"), nil, "and not on the totem")
    w:advance(3)
    eq(BookedOn(ns, totem, "Thunder Clap"), nil)
    eq(w:icon("ActionButton1"), "cross")
    w:target(totem)
    w:advance(0.3)
    w:cast(REND, { word = false })
    w:advance(0.05)
    eq(BookedOn(ns, totem, "Rend"), nil, "nor is a Rend aimed at it")
    w:advance(3)
    eq(BookedOn(ns, totem, "Rend"), nil)
    eq(w:icon("ActionButton2"), "cross")
    Clean(w)
end)

test("totem: when the list of remembered enemies starts over, a totem still about is asked about again", function()
    local w, ns = Bar({ saved = Framed() }, CLAP, REND)
    local totem = w:addMob("Searing Totem", { totem = true })
    w:showPlate(totem)
    w:target(totem)
    w:advance(0.3)
    eq(w.sortsAsked, 1)
    for i = 1, 210 do
        local mob = w:addMob("Critter " .. i)
        w:target(mob)
        w:advance(0.1)
        w:kill(mob)
    end
    w:target(totem)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross", "known for a totem still")
    eq(w.sortsAsked, 212, "each critter once, and the totem a second time: nothing is kept for good")
    Clean(w)
end)

test("totem: a change on a totem a moment after a cast is not the cast landing late", function()
    local w, ns = Spoken()
    local totem = Totem(w)
    w:target(totem)
    w:advance(0.3)
    w:cast(REND, SILENT_MISS)
    w:advance(0.2)
    w:applyAura(totem, "Thorns", 30, false)
    w:advance(0.6)
    eq(w:icon("ActionButton1"), "cross")
    eq(Booked(ns, "Rend"), nil, "no Rend is taken to be on the totem")
    eq(OfTotems(ns, "Rend"), nil, "and nothing was seen to land on a totem")
    eq(ns.db.report.verdicts["taken as immune"], 1)
    Clean(w)
end)

test("totem: a totem that goes out of sight with a cast waiting is not taken to carry the effect", function()
    local w, ns = Bar({ saved = Proven() }, CLAP, REND)
    local kobold = Meet(w, "Kobold")
    local totem = Totem(w)
    w:advance(0.3)
    w:cast(CLAP, { hits = { kobold, totem } })
    w:advance(0.05)
    w:hidePlate(totem)
    w:advance(3)
    check(BookedOn(ns, kobold, "Thunder Clap"), "it is on the kobold")
    eq(BookedOn(ns, totem, "Thunder Clap"), nil, "and nothing is in the books for the totem")
    w:showPlate(totem)
    w:target(totem)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(OfTotems(ns, "Thunder Clap"), nil)
    Clean(w)
end)

test("totem: where the game keeps back in a fight what sort of creature an enemy is, a totem is known once the fight is over", function()
    local w, ns = Bar({ saved = Framed(), creatureTypes = "calm" }, CLAP, REND)
    local kobold = Meet(w, "Kobold")
    -- A totem that stood there before the fight is known in it.
    local early = w:addMob("Searing Totem", { totem = true, engaged = true })
    w:showPlate(early)
    w:advance(0.3)
    w:cast(CLAP, { hits = { kobold, early } })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "the kobold has it, and the totem was known for one before the fight")
    -- One that is put down in the fight is not: it is judged like any enemy.
    local late = Totem(w, "Stoneskin Totem")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial", "nothing says that the newcomer is a totem")
    local sorts = ns.db.report.combat.sorts
    eq(sorts.calm.told, 2)
    eq(sorts.calm.totems, 1)
    eq(sorts.hidden.unsaid, 1)
    eq(sorts.hidden.told, 0)
    w:target(late)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "check", "nor for Rend")
    local asked = w.sortsAsked
    w:advance(5)
    eq(w.sortsAsked, asked, "while the game keeps it back, it is not asked again")
    -- After the fight the game says so, and it is asked once more.
    w:target(kobold)
    w:leaveCombat()
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "both totems are left out now")
    eq(w.sortsAsked, asked + 1)
    w:target(late)
    w:advance(0.3)
    eq(w:icon("ActionButton2"), "cross")
    eq(sorts.hidden.unsaid, 1, "an enemy is counted when it is first met, and not again")
    eq(sorts.calm.told, 2)
    eq(sorts.calm.totems, 1)
    Clean(w)

    -- The same where the game keeps a creature's own name for it back in a
    -- fight as well: under the name it has afterwards, the totem is an enemy
    -- met anew.
    w, ns = Bar({ saved = Framed(), combatIdentity = false }, CLAP, REND)
    kobold = Meet(w, "Kobold")
    w:cast(CLAP, { hits = { kobold } })
    w:advance(0.3)
    late = Totem(w, "Stoneskin Totem")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial")
    eq(ns.db.report.combat.sorts.hidden.unsaid, 1)
    w:leaveCombat()
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    eq(ns.db.report.combat.sorts.calm.totems, 1)
    Clean(w)
end)

test("totem: a client that does not say what sort of creature an enemy is judges a totem like any enemy", function()
    for _, how in ipairs({ "none", "secret" }) do
        local w, ns = Bar({ saved = Framed(), creatureTypes = how }, CLAP, REND)
        local kobold = Meet(w, "Kobold")
        local totem = Totem(w)
        w:advance(0.3)
        w:cast(CLAP, { hits = { kobold, totem } })
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "partial", how .. ": the totem is an enemy without the effect")
        w:target(totem)
        w:advance(0.3)
        eq(w:icon("ActionButton2"), "check", how)
        local sorts = ns.db.report.combat.sorts
        eq(sorts.calm.unsaid, 2, how)
        eq(sorts.calm.told, 0, how)
        local asked = w.sortsAsked
        eq(asked, how == "secret" and 2 or nil, how .. ": each enemy was asked about once")
        w:advance(10)
        eq(w.sortsAsked, asked, how .. ": and not again while it was in sight")
        Clean(w)
    end
end)

test("totem: a client that names the sort of creature in a word only has the word compared with its own for a totem", function()
    for _, word in ipairs({ "Totem", "Tótem" }) do
        local w, ns = Bar({ saved = Framed(), creatureTypes = "words", totemWord = word }, CLAP, REND)
        local kobold = Meet(w, "Kobold")
        local totems = { Totem(w), Totem(w, "Stoneskin Totem") }
        w:advance(0.3)
        w:cast(CLAP, { hits = { kobold, totems[1], totems[2] } })
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", word .. ": both totems are left out")
        eq(w.sortWordsAsked, 1, word .. ": the game's word for a totem was asked for once")
        eq(ns.db.report.combat.sorts.calm.totems, 2, word)
        Clean(w)
    end
    -- Without the game's own word to compare with, nothing is made of it.
    local w, ns = Bar({ saved = Framed(), creatureTypes = "words", noCreatureInfo = true }, CLAP, REND)
    local kobold = Meet(w, "Kobold")
    local totem = Totem(w)
    w:advance(0.3)
    w:cast(CLAP, { hits = { kobold, totem } })
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "partial")
    eq(ns.db.report.combat.sorts.calm.unsaid, 2)
    Clean(w)
end)

test("totem: the game is asked once what sort of creature an enemy is", function()
    local w, ns = Bar({ saved = Framed() }, CLAP, REND)
    local kobold = Meet(w, "Kobold")
    local totem = Totem(w)
    w:advance(0.3)
    eq(w.sortsAsked, 2, "the kobold and the totem")
    w:cast(CLAP, { hits = { kobold, totem } })
    w:advance(10)
    w:target(totem)
    w:advance(10)
    eq(w.sortsAsked, 2, "whatever names they go by, and however long they stay")
    eq(w.sortWordsAsked, nil, "told by its number, a totem needs no word compared")
    local sorts = ns.db.report.combat.sorts
    eq(sorts.calm.told, 2)
    eq(sorts.calm.totems, 1)
    eq(sorts.calm.unsaid, 0)
    eq(sorts.hidden.told + sorts.hidden.unsaid + sorts.hidden.totems, 0)
    Clean(w)
end)

test("totem: an enemy that already counts as immune to a skill is expected nothing of either", function()
    local w, ns = Bar({ saved = Proven() }, CLAP, REND)
    local elemental = Meet(w, "Stone Elemental", { immune = { ["Thunder Clap"] = true } })
    w:slash("immune thunder clap")
    w:drain()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "its kind is on the list")
    for _ = 1, 8 do
        w:cast(CLAP, { hits = { elemental }, word = false }) -- and the game says nothing of it
        w:advance(3)
    end
    eq(w:icon("ActionButton1"), "cross", "Thunder Clap has its icon still")
    eq(ns.db.report.verdicts["taken as immune"], 8)
    eq(ns.db.report.verdicts.silent, nil)
    local learned = ns.db.learned["Thunder Clap"]
    eq(learned and learned.casts, nil, "nothing was held against the skill")
    Clean(w)
end)

test("/se immune says how totems are treated, and forgetting what was learned makes them count as immune again", function()
    local TOTEMS = "Totems count as immune to every skill without being listed, because most skills do nothing to "
        .. "a totem. "
    local w, ns = Bar({ saved = Framed() }, REND, SUNDER, CLAP)
    w:drain()
    local list = Answer(w, "immune")
    check(list:find(TOTEMS .. "That ends for a skill once the addon sees its effect on a totem.", 1, true), list)

    local totem = w:addMob("Searing Totem", { totem = true })
    w:showPlate(totem)
    w:target(totem)
    w:applyAura(totem, "Rend", 21, true)
    w:advance(0.3)
    list = Answer(w, "immune")
    check(list:find(TOTEMS .. "That has ended for Rend, whose effect the addon has seen on a totem.", 1, true), list)
    w:applyAura(totem, "Sunder Armor", 30, true)
    w:advance(0.3)
    list = Answer(w, "immune")
    check(list:find(TOTEMS .. "That has ended for Rend and Sunder Armor, whose effect the addon has seen on a totem.",
        1, true), list)

    -- With enemies on the list, it is said after them.
    local elemental = Meet(w, "Fire Elemental")
    w:slash("immune rend")
    w:drain()
    w:slash("immune")
    list = w:drain()
    check(list:find("  Rend: Fire Elemental (added by you)", 1, true), list)
    check(list:find("\n  " .. TOTEMS .. "That has ended for Rend and Sunder Armor, whose effect the addon has seen on a "
        .. "totem.", 1, true), list)

    -- Forgetting for one skill. (The totem that showed it is gone: with the
    -- effect still in sight, it would be learned again at once.)
    w:kill(totem)
    w:advance(0.3)
    Replies(w, "immune forget sunder armor", "No enemy was on the list as immune to Sunder Armor. Totems count as "
        .. "immune to Sunder Armor again.")
    local second = Meet(w, "Stoneclaw Totem", { totem = true })
    eq(w:icon("ActionButton2"), "cross", "a totem counts as immune to Sunder Armor again")
    eq(w:icon("ActionButton1"), "check", "and Rend still goes on one")
    Replies(w, "immune forget rend", "The list of enemies immune to Rend is cleared. It held 1 kind of enemy. Totems "
        .. "count as immune to Rend again.")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    Replies(w, "immune forget rend", "No enemy was on the list as immune to Rend.")

    -- And for all of them.
    w:applyAura(second, "Rend", 21, true)
    w:advance(0.3)
    eq(OfTotems(ns, "Rend").passes, true)
    Replies(w, "immune forget", "The list of immune enemies was already empty. Totems count as immune to every skill "
        .. "again.")
    eq(next(ns.db.immune), nil)
    Replies(w, "immune forget", "The list of immune enemies was already empty.")
    w:target(elemental)
    w:advance(0.3)
    w:slash("immune rend")
    w:drain()
    w:target(second)
    w:removeAura(second, "Rend")
    w:advance(0.3)
    w:applyAura(second, "Rend", 21, true)
    w:advance(0.3)
    Replies(w, "immune forget", "The list of immune enemies is cleared for every skill. It held 1 kind of enemy. "
        .. "Totems count as immune to every skill again.")

    -- Nothing is said of totems where nothing was known of them. (The
    -- totem with the Rend on it is gone.)
    w:kill(second)
    w:target(elemental)
    w:advance(0.3)
    w:slash("immune sunder armor")
    w:slash("immune rend")
    w:drain()
    Replies(w, "immune forget sunder armor", "The list of enemies immune to Sunder Armor is cleared. It held 1 kind "
        .. "of enemy.")
    Replies(w, "immune forget", "The list of immune enemies is cleared for every skill. It held 1 kind of enemy.")
    Clean(w)

    -- Nor where a cast was seen to land on a totem once, which settles nothing.
    w, ns = Bar({ saved = Framed() }, REND, SUNDER)
    local kobold = Meet(w, "Kobold")
    w:cast(SUNDER)
    w:advance(0.3)
    totem = Totem(w, "Searing Totem", true)
    w:target(totem)
    w:advance(0.3)
    w:cast(REND)
    w:advance(0.3)
    eq(OfTotems(ns, "Rend").took, 1)
    w:drain()
    Replies(w, "immune forget rend", "No enemy was on the list as immune to Rend.")
    eq(OfTotems(ns, "Rend"), nil, "though the one time is forgotten")
    w:target(kobold)
    w:advance(0.3)
    Clean(w)
end)

test("totem: /se reset forgets what was seen on totems, and saved settings that are not the addon's do no harm", function()
    local w, ns = Bar({ saved = Framed() }, REND, SUNDER)
    local totem = w:addMob("Searing Totem", { totem = true })
    w:showPlate(totem)
    w:target(totem)
    w:applyAura(totem, "Rend", 21, true)
    w:advance(0.3)
    eq(OfTotems(ns, "Rend").passes, true)
    w:removeAura(totem, "Rend")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    w:slash("reset")
    w:drain()
    ns.SetAppear("always") -- as these scenarios have it
    w:advance(0.5)
    eq(next(ns.db.immune), nil)
    eq(w:icon("ActionButton1"), "cross", "a totem counts as immune again")
    Clean(w)

    local broken = {
        { Rend = { ["*totems"] = "yes" } },
        { Rend = { ["*totems"] = { passes = "yes", took = "often" } } },
        { Rend = { ["*totems"] = { took = -4 } } },
        { Rend = { ["*totems"] = { took = 9 } } },
    }
    for i = 1, #broken do
        local saved = Framed()
        saved.immune = broken[i]
        local w2, ns2 = Bar({ saved = saved }, REND, SUNDER)
        local kobold = Meet(w2, "Kobold")
        local mine = Totem(w2, "Searing Totem", true)
        w2:target(mine)
        w2:advance(0.3)
        eq(w2:icon("ActionButton1"), "cross", "case " .. i .. ": nothing sound was kept, so a totem counts as immune")
        w2:slash("immune")
        w2:drain()
        w2:cast(REND)
        w2:advance(0.3)
        eq(OfTotems(ns2, "Rend").passes == true, i == 4, "case " .. i)
        eq(OfTotems(ns2, "Rend").took, i == 4 and 10 or 1, "case " .. i)
        w2:target(kobold)
        w2:advance(0.3)
        Clean(w2)
    end
end)

--------------------------------------------------------------------------------
-- Someone else's effect taking the place of yours (0.5.31)
--
-- In a fight the game hides what is on an enemy, and on build 71139 it hides
-- which skill someone in your group used as well. What it does show: a new
-- effect coming on a unit as another one goes, which is how another caster's
-- copy takes the place of yours, and an effect of yours that never reports
-- running out, because it was gone before its time.
--------------------------------------------------------------------------------

--- A party's fight: Demoralizing Shout and Rend on the bars, the boar in the
--- fight, and a client that keeps a group member's casts secret in a fight.
local function Rivalry(options)
    options = options or {}
    options.groupCasts = options.groupCasts or "secret"
    local w, ns, boar, warrior = Party(options, DEMO, REND)
    Open(w)
    return w, ns, boar, warrior
end

--- Puts an effect of nobody in your group on a unit, by someone else each
--- time: from the second time on, the new one comes as the old one goes.
local function Stranger(w, mob, n)
    w:applyAura(mob, "Faerie Fire", 40, false, nil, nil, { shared = true, caster = "druid " .. n })
end

--- How often an effect of yours was taken to have made way for someone else's.
local function Taken(ns)
    local others = ns.db.report.others
    return others and others.taken
end

--- How often the skill's endings went unreported when they were due.
local function Unreported(ns, name)
    local learned = ns.db.learned[name]
    return learned and learned.late or 0
end

test("taken over: someone else's cast takes the place of yours, and the X stays for as long as theirs is taken to last", function()
    local w, ns, boar, warrior = Rivalry()
    w:cast(DEMO)
    w:advance(1)
    eq(w:icon("ActionButton1"), "cross", "your shout is on the boar")
    w:advance(19)
    w:partyCast(warrior, DEMO) -- 20 seconds after yours: theirs takes its place, and the game does not say what they cast
    w:advance(1)
    eq(w:icon("ActionButton1"), "cross")
    eq(#boar.auras > 0 and boar.auras[#boar.auras].fromPlayer, false, "the shout on the boar is theirs now")
    w:advance(23.5)
    eq(w:icon("ActionButton1"), "cross", "44.5 seconds after yours")
    -- Yours was due to run out 45 seconds after your cast, and the boar
    -- reports nothing then: it went 25 seconds before.
    w:advance(0.8)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check", "no gap where yours would have run out")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check", "45.8 seconds: theirs is taken to be there")
    if KindsTold() then
        local booked = Booked(ns, "Demoralizing Shout")
        eq(booked and booked.how, "another player's", "in the books as someone else's")
        -- Theirs is counted on for two thirds of the time yours lasts, from
        -- the moment it came: until 50 seconds after your cast.
        local before = Unreported(ns, "Demoralizing Shout")
        w:advance(3.7)
        eq(w:icon("ActionButton1"), "cross", "49.5 seconds")
        w:advance(1)
        eq(w:icon("ActionButton1"), "check", "50.5 seconds: no longer counted on")
        w:advance(1)
        eq(Unreported(ns, "Demoralizing Shout"), before, "nothing is waited for at the end of theirs")
        eq(Taken(ns), 1)
    end
    Clean(w)
end)

test("taken over: what their copy was read to last before the fight is what it is counted on for", function()
    local w, ns, boar, warrior = Party({ groupCasts = "secret" }, DEMO, REND)
    warrior.lasts = { ["Demoralizing Shout"] = 20 }
    w:partyCast(warrior, DEMO) -- before the fight: theirs is read off the boar
    w:advance(0.3)
    eq(ns.db.report.others.read, 1)
    w:removeAura(boar, "Demoralizing Shout")
    w:advance(0.3)
    Open(w)
    local wolf = w:addMob("Wolf", { engaged = true })
    w:showPlate(wolf)
    w:advance(0.3)
    w:cast(DEMO, { hits = { boar } })
    w:advance(10)
    -- Theirs takes the place of yours, and runs out 30 seconds after your
    -- cast. It reaches the wolf as well.
    w:partyCast(warrior, DEMO, { hits = { boar, wolf } })
    w:advance(34.7)
    eq(w:icon("ActionButton1"), "partial", "44.7 seconds after yours: nothing says otherwise yet")
    local before = Unreported(ns, "Demoralizing Shout")
    w:advance(0.6)
    eq(w:icon("ActionButton1"), "check", "theirs was over 15 seconds ago: nothing holds the X")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")
    if KindsTold() then
        eq(ns.db.report.others.taken, 1, "yours did make way for theirs")
        eq(ns.db.report.others.spread, 0, "nor is theirs put on the wolf: it would be over there too")
        check(Last(ns.db.report.others.lines):find("and for over by now", 1, true), Last(ns.db.report.others.lines))
        eq(Unreported(ns, "Demoralizing Shout"), before, "an ending that was not there to report is not held against the skill")
    end
    Clean(w)
end)

test("taken over: an effect of yours that went early with nothing coming in its place is not taken for someone else's", function()
    local w, ns, boar = Rivalry()
    w:cast(DEMO)
    w:advance(10)
    w:removeAura(boar, "Demoralizing Shout") -- taken off the boar, and nothing comes in its place
    w:advance(10)
    Stranger(w, boar, 1) -- an effect of nobody in your group comes, and nothing goes with it
    w:advance(24.5)
    eq(w:icon("ActionButton1"), "cross", "as before: the game does not say what went")
    local before = Unreported(ns, "Demoralizing Shout")
    w:advance(0.8)
    eq(w:icon("ActionButton1"), "check", "45.3 seconds: due, and not held")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")
    eq(Taken(ns), nil)
    if KindsTold() then
        eq(Unreported(ns, "Demoralizing Shout"), before + 1, "its ending went unreported, and that counts as before")
    end
    Clean(w)
end)

test("taken over: an effect coming in place of another while yours ends on time takes nothing over", function()
    local w, ns, boar = Rivalry()
    w:cast(DEMO)
    w:advance(20)
    Stranger(w, boar, 1)
    w:advance(1)
    Stranger(w, boar, 2) -- an effect of nobody in your group comes as another goes
    w:advance(23.5)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(0.8)
    eq(w:icon("ActionButton1"), "check", "yours ran out on time and said so")
    eq(Taken(ns), nil)

    -- Nor does that moment answer for an effect of yours put there after it.
    w:cast(DEMO)
    w:advance(10)
    w:removeAura(boar, "Demoralizing Shout")
    w:advance(34.5)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(0.8)
    eq(w:icon("ActionButton1"), "check", "that moment came before this shout")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")
    eq(Taken(ns), nil)
    Clean(w)
end)

test("taken over: an effect going in the moment a cast of yours lands made way for that cast", function()
    local w, ns, boar = Rivalry()
    w:cast(DEMO)
    w:advance(20)
    -- Yours goes in the very moment your Rend lands: what came is your Rend,
    -- not someone else's shout.
    w:removeAura(boar, "Demoralizing Shout")
    w:cast(REND)
    w:advance(24.5)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(0.8)
    eq(w:icon("ActionButton1"), "check", "45.3 seconds: due, and nothing stands in for it")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")
    eq(Taken(ns), nil)
    Clean(w)
end)

test("taken over: one new effect coming answers for one of yours going, the first to come due", function()
    local saved = Proven()
    saved.spells = { ["Thunder Clap"] = { shared = true } }
    local w, ns, boar, warrior = Party({ groupCasts = "secret", saved = saved }, DEMO, CLAP, REND)
    Open(w)
    w:cast(DEMO) -- lasts 45 seconds
    w:advance(16)
    w:cast(CLAP) -- lasts 30: due a second after the shout
    w:advance(14)
    w:partyCast(warrior, DEMO) -- theirs takes the place of your shout
    w:advance(1)
    w:removeAura(boar, "Thunder Clap") -- and your Thunder Clap is taken off, with nothing in its place
    w:advance(14.8)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check", "45.8 seconds after your shout: theirs took its place")
    w:advance(1)
    eq(w:icon("ActionButton2"), "check", "Thunder Clap is due as well, and no such moment is left for it")
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "check")
    if KindsTold() then
        eq(Taken(ns), 1)
        eq(Booked(ns, "Thunder Clap"), nil)
    end
    Clean(w)
end)

test("taken over: theirs is taken to be on the other enemies that reported an effect coming in that moment", function()
    local w, ns, boar, warrior = Rivalry()
    local wolf = w:addMob("Wolf", { engaged = true })
    w:showPlate(wolf)
    w:advance(0.3)
    w:cast(DEMO, { hits = { boar } }) -- the wolf was too far off for yours
    w:advance(1)
    eq(w:icon("ActionButton1"), "partial", "the wolf does not have it")
    w:advance(19)
    w:partyCast(warrior, DEMO, { hits = { boar, wolf } })
    w:applyBuff("Renew", 15, false) -- and in that moment a buff comes on you
    w:advance(1)
    eq(w:icon("ActionButton1"), "partial", "nothing says yet that theirs reached the wolf")
    w:advance(24.3)
    eq(w:icon("ActionButton1"), KindsTold() and "partial" or "check",
        "45.3 seconds: the boar's is held, and nothing is known of the wolf")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check",
        "45.8 seconds: theirs came on both, and is counted on until 50 seconds after yours")
    local theirs = 0
    for _, effect in ipairs(ns.Tracker:Describe(ns.Now())) do
        if effect.name == "Demoralizing Shout" and effect.how == "another player's" then
            theirs = theirs + 1
        end
    end
    eq(theirs, KindsTold() and 2 or 0, "the boar's and the wolf's, and none on you: you are no enemy of yours")
    w:advance(4)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check", "49.8 seconds")
    w:advance(1)
    eq(w:icon("ActionButton1"), "check", "50.8 seconds")
    if KindsTold() then
        eq(ns.db.report.others.taken, 1)
        eq(ns.db.report.others.spread, 1, "on one more enemy")
        check(Last(ns.db.report.others.lines):find("also on 1 more of the enemies", 1, true),
            Last(ns.db.report.others.lines))
        w:slash("debug")
        check(w:drain():find("An effect of yours found to have made way for someone else's: 1, and theirs taken to "
            .. "be on 1 more enemies with it.", 1, true), "/se debug says so")
    end
    Clean(w)
end)

test("taken over: an enemy whose report in that moment was your own cast landing does not carry theirs", function()
    local w, ns, boar, warrior = Rivalry()
    local wolf = w:addMob("Wolf", { engaged = true })
    w:showPlate(wolf)
    w:advance(0.3)
    w:cast(DEMO, { hits = { boar } })
    w:advance(20)
    w:target(wolf)
    w:advance(0.3)
    -- In one moment: theirs takes the place of yours on the boar, and your
    -- Rend lands on the wolf.
    w:partyCast(warrior, DEMO, { hits = { boar } })
    w:cast(REND)
    w:advance(25.5)
    eq(w:icon("ActionButton1"), KindsTold() and "partial" or "check",
        "theirs is on the boar, and nothing of it on the wolf")
    if KindsTold() then
        eq(ns.db.report.others.spread, 0)
    end
    Clean(w)
end)

test("taken over: an effect each caster has their own of, or one that stacks, is never taken for someone else's", function()
    local w, ns, boar = Party({ groupCasts = "secret" }, REND, SUNDER, DEMO, BLOCK)
    Open(w)
    w:cast(REND) -- lasts 21 seconds
    w:advance(15)
    Stranger(w, boar, 1)
    w:advance(0.5)
    Stranger(w, boar, 2)
    w:advance(0.5)
    w:removeAura(boar, "Rend")
    w:advance(4.5)
    eq(w:icon("ActionButton1"), "cross", "20.5 seconds")
    w:advance(0.8)
    eq(w:icon("ActionButton1"), "check", "21.3 seconds: another's Rend never takes the place of yours")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")
    eq(Taken(ns), nil)
    eq(ns.Heir("Rend"), nil)
    eq(ns.Heir("Sunder Armor"), nil, "every caster adds to the one that is there")
    eq(ns.Heir("Shield Block"), nil, "nobody else's is ever on you")
    local lasts, wide = ns.Heir("Demoralizing Shout")
    eq(lasts, 30)
    eq(wide, true)
    Clean(w)
end)

test("taken over: a buff of yours on you that another warrior's took the place of", function()
    local w, ns, boar, warrior = Party({ groupCasts = "secret" }, RAGING, REND)
    Open(w)
    w:cast(RAGING) -- lasts 3 minutes
    w:advance(1)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(88)
    Stranger(w, boar, 1)
    w:advance(1)
    w:partyCast(warrior, RAGING) -- theirs takes the place of yours, and is counted on for 2 minutes
    Stranger(w, boar, 2) -- and in that moment an effect comes on the boar as another goes
    w:advance(90.3)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check", "180.3 seconds after yours")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check", "180.8 seconds")
    local shouts = 0
    for _, effect in ipairs(ns.Tracker:Describe(ns.Now())) do
        if effect.name == "Raging Shout" then
            shouts = shouts + 1
        end
    end
    eq(shouts, KindsTold() and 1 or 0, "theirs on you, and nothing of it on the boar")
    if KindsTold() then
        w:advance(29)
        eq(w:icon("ActionButton1"), "cross", "209.8 seconds")
        w:advance(1)
        eq(w:icon("ActionButton1"), "check", "210.8 seconds")
        check(Last(ns.db.report.others.lines):find("Raging Shout on you", 1, true), Last(ns.db.report.others.lines))
    end
    Clean(w)
end)

test("taken over: when more such moments came than are kept, none is taken for someone else's", function()
    for _, count in ipairs({ 7, 8 }) do
        local w, ns, boar, warrior = Rivalry()
        w:cast(DEMO)
        w:advance(19.5)
        Stranger(w, boar, 0)
        w:advance(0.5)
        for i = 1, count do
            Stranger(w, boar, i)
            w:advance(0.5)
        end
        w:partyCast(warrior, DEMO)
        w:advance(45.8 - 20 - 0.5 * count)
        eq(w:icon("ActionButton1"), (count == 7 and KindsTold()) and "cross" or "check",
            count .. " other moments: the first one since yours " .. (count == 7 and "is still kept" or "was dropped"))
        Clean(w)
    end
end)

test("taken over: an effect held while it is settled whether theirs took its place does not count as about to run out", function()
    local saved = Proven()
    saved.early = 2
    local w, ns, boar, warrior = Rivalry({ saved = saved })
    w:cast(DEMO)
    w:advance(20)
    w:partyCast(warrior, DEMO)
    w:advance(22)
    eq(w:icon("ActionButton1"), "cross", "42 seconds")
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "43.5 seconds: yours is about to run out, and you asked to be told early")
    w:advance(1.8)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check", "45.3 seconds: held, and not about to run out")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check", "45.8 seconds: theirs, until 50")
    w:advance(2.5)
    eq(w:icon("ActionButton1"), "check", "48.3 seconds: theirs is about to run out")
    Clean(w)
end)


test("taken over: a new effect coming after yours was due did not take its place", function()
    local w, ns, boar = Rivalry()
    w:cast(DEMO)
    w:advance(10)
    w:removeAura(boar, "Demoralizing Shout") -- taken off the boar, and nothing comes in its place
    w:advance(20)
    Stranger(w, boar, 1)
    w:advance(15.35)
    -- 45.35 seconds: an effect comes as another goes, after yours was due,
    -- and too late to be taken for its ending
    Stranger(w, boar, 2)
    w:advance(0.45)
    eq(w:icon("ActionButton1"), "check", "45.8 seconds")
    eq(Taken(ns), nil)
    Clean(w)
end)

test("taken over: a cast of someone in your group that the game names answers for what went in its moment", function()
    local saved = Proven()
    saved.spells = { ["Thunder Clap"] = { shared = true } }
    local w, ns, boar, warrior = Party({ saved = saved }, DEMO, CLAP, REND)
    Open(w)
    w:cast(CLAP) -- lasts 30 seconds
    w:advance(1)
    w:cast(DEMO)
    w:advance(14)
    w:partyCast(warrior, DEMO) -- named: theirs is followed, and it took the place of your shout
    w:advance(1)
    w:removeAura(boar, "Thunder Clap") -- your Thunder Clap is taken off, with nothing in its place
    w:advance(14.3)
    eq(w:icon("ActionButton2"), "check", "30.3 seconds: that moment was their shout's, and is no one else's")
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "check")
    eq(w:icon("ActionButton1"), "cross", "their shout, followed as before")
    eq(Taken(ns), nil)
    Clean(w)
end)
test("taken over: an enemy whose books hold the skill keeps what they hold", function()
    local w, ns, boar, warrior = Rivalry()
    local wolf = w:addMob("Wolf", { engaged = true })
    w:showPlate(wolf)
    w:advance(0.3)
    w:cast(DEMO, { hits = { boar } })
    w:advance(20)
    w:partyCast(warrior, DEMO, { hits = { boar, wolf } }) -- theirs on both
    w:advance(5)
    w:cast(DEMO, { hits = { wolf } }) -- yours on the wolf again, 25 seconds after the first
    w:advance(20.8)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "partial", "45.8 seconds: theirs on the boar, yours on the wolf")
    w:advance(5)
    eq(w:icon("ActionButton1"), "partial",
        "50.8 seconds: theirs is over on the boar, and yours is on the wolf until 70")
    Clean(w)
end)

test("taken over: a cast of yours landing just as yours is due does not stand for its ending", function()
    local w, ns, boar, warrior = Rivalry()
    w:cast(DEMO)
    w:advance(20)
    w:partyCast(warrior, DEMO)
    w:advance(25)
    -- Your Rend lands just as your shout is due. The report says an effect
    -- was added, and nothing went: it is the Rend, and no ending.
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check", "45.3 seconds")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), KindsTold() and "cross" or "check", "45.8 seconds: theirs")
    if KindsTold() then
        eq(Taken(ns), 1)
    end
    Clean(w)
end)

--------------------------------------------------------------------------------
-- The game decides (since 0.5.33)
--------------------------------------------------------------------------------

--- What the addon kept of its pairs of marks this session.
local function Game(ns)
    return ns.db.report.game
end

--- What an earlier session leaves once it has read Rend's effect on an enemy
--- under Rend's own spell id: from then on the game judges Rend alone.
local function RendRead()
    local saved = Proven()
    saved.learned = { Rend = { casts = 12, hits = 12, exact = true, ids = { [REND] = true } } }
    return saved
end

--- Rend, Heroic Strike and Battle Shout on the bars, a boar targeted, and the
--- game's own display as `how` has it ("works", "blind", or nil for none).
local function Decided(how, options)
    options = options or {}
    options.auraDisplay = how
    options.saved = options.saved or Proven()
    local w, ns, boar = Simple(options)
    w:advance(1.2) -- the bars are looked over for skills once a second
    return w, ns, boar
end

--- Whether the books hold a spell's effect on your target.
local function Held(ns, name)
    return ns.Tracker:Has(ns.KeyOf("target", "debuff"), name, ns.Now())
end

--- The game's display that hangs from a button's icon, for the nth skill the
--- button was given one for.
local function PairOf(w, button, n)
    local place, found = w:overlay(button), 0
    for _, display in ipairs(w.displays) do
        if display.parent and display.parent.parent == place then
            found = found + 1
            if found == (n or 1) then
                return display
            end
        end
    end
    return nil
end

test("game: where the client has no display of its own the icons are drawn as ever, and the saved report says why", function()
    local w, ns = Bar({ saved = Proven() }, REND, MARK, FROSTBOLT, WITHER)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(3.5)
    eq(#w.displays, 0)
    local game = Game(ns)
    eq(game.pairs, 0)
    eq(game.refused, 3, "three tries, and then no more")
    check(game.why:find("^the game has no such display"), game.why)
    check(game.off, "given up for this session")
    w:applyAura(boar, "Rend", 21, true, REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "read off the boar")
    eq(w:icon("ActionButton2"), "check")
    w:advance(21.5)
    eq(w:icon("ActionButton1"), "check", "and gone again")
    eq(w:drain(), "", "nothing is said of it in chat")
    Clean(w)
end)

test("game: a skill that leaves its effect on one enemy gets a pair of marks at its icon's place, out of a fight", function()
    local w, ns = Decided("works")
    eq(#w.displays, 1, "one for Rend, and none for Heroic Strike or Battle Shout")
    local display = PairOf(w, "ActionButton1")
    local place = w:overlay("ActionButton1")
    check(display, "it hangs from a frame of ours at the icon's place")
    eq(display.unit, "target")
    eq(display.preview, false, "no made-up effects in Edit Mode")
    eq(display.mouse, false, "the button under it stays what the mouse meets")
    local slot = display.slots.mark
    eq(slot.filter, "HARMFUL|PLAYER", "your own Rend")
    eq(slot.ids[REND], true)
    eq(slot.frame.mouse, false)
    eq(rawget(slot.frame, "collapses"), true, "hidden, the slot gives up its room")
    eq(slot.frame.width, place.width, "as large as the icon")
    eq(slot.frame.points[1][1], "TOPLEFT")
    eq(slot.frame.points[1][2], place)
    local game = Game(ns)
    eq(game.pairs, 1)
    eq(game.refused, 0)
    eq(game.skills.Rend, "the game adds", "its effect was never read under its own spell id")
    eq(w:icon("ActionButton1"), "check", "nothing on the boar")
    eq(w:drain(), "")
    Clean(w)
end)

test("game: until a skill's effect was read under its own spell id, the game can add an X and takes none away", function()
    local w, ns, boar = Decided("works")
    w:enterCombat()
    w:advance(0.3)
    -- A Rend of yours that no cast was seen to leave, in a fight: the books
    -- know nothing of it, and the game shows it.
    w:applyAura(boar, "Rend", 21, true, REND)
    w:advance(0.3)
    eq(Held(ns, "Rend"), false, "not in the books")
    eq(w:icon("ActionButton1"), "cross", "the game's X")
    Lose(boar, "Rend")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "and the check again when it is gone")
    -- A cast the books have as landed, and its effect gone without a word:
    -- the X stays the addon's own, as it always was.
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    Lose(boar, "Rend")
    w:advance(0.5)
    eq(Held(ns, "Rend"), true, "still in the books")
    eq(w:icon("ActionButton1"), "cross", "the game is not asked to take an X away yet")
    eq(w.displayTouched, 0, "nothing was asked of a slot in the fight")
    Clean(w)
end)

test("game: once its effect was read under the button's own spell id, the game judges a skill alone", function()
    local w, ns, boar = Decided("works", { saved = RendRead(), auraPayload = "lists" })
    eq(Game(ns).skills.Rend, "the game decides")
    eq(w:icon("ActionButton1"), "check")
    -- A miss of which the game says no word, and something else arriving on
    -- the boar in that moment: the books take the cast to have landed.
    w:cast(REND, SILENT_MISS)
    w:advance(0.1)
    w:applyAura(boar, "Curse of Agony", 24, false)
    w:advance(0.3)
    eq(Held(ns, "Rend"), true, "by the books it landed")
    eq(w:icon("ActionButton1"), "check", "the game knows it did not")
    -- This one lands.
    w:cast(REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    -- Taken off the boar early, and nothing said of it.
    Lose(boar, "Rend")
    w:advance(0.3)
    eq(Held(ns, "Rend"), true, "the books still have it")
    eq(w:icon("ActionButton1"), "check", "the game does not")
    -- And one that no cast was seen to leave.
    w:advance(30)
    eq(Held(ns, "Rend"), false)
    w:applyAura(boar, "Rend", 21, true, REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(w.displayTouched, 0, "nothing was asked of a slot in the fight")
    Clean(w)
end)

test("game: where casts are taken to land for want of reports, one still on its way keeps the addon's own X", function()
    -- A client that reports no changes on an enemy: each cast is taken to
    -- land, and is waited for first. While it is, the effect is not there
    -- yet, and another cast would still be for nothing.
    local saved = {
        doubt = { player = BUILD, target = BUILD, softenemy = BUILD, plate = BUILD },
        learned = { Frostbolt = { casts = 12, hits = 12, exact = true, ids = { [FROSTBOLT] = true } } },
    }
    local w, ns = Bar({ auraDisplay = "works", saved = saved, auraEvents = false }, FROSTBOLT)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(1.5)
    eq(Game(ns).skills.Frostbolt, "the game decides, out of a group", "a slow is on an enemy only once")
    eq(w:icon("ActionButton1"), "check")
    w:cast(FROSTBOLT, { travel = 1.5 }) -- from across the field
    w:advance(0.5)
    eq(#boar.auras, 0, "not there yet")
    eq(w:icon("ActionButton1"), "cross", "on its way")
    w:advance(3)
    eq(#boar.auras, 1, "landed")
    eq(w:icon("ActionButton1"), "cross")
    eq(PairOf(w, "ActionButton1").parent.shown, true, "and the game's X from here on")
    Lose(boar, "Frostbolt")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "gone early, and the game shows it")
    w:advance(8)
    -- One that never arrives: the X while it is waited for, and the game's
    -- check once the wait is over, where the books would keep their X.
    w:cast(FROSTBOLT, { travel = 1.5, miss = true, word = false })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "waited for")
    w:advance(3)
    eq(Held(ns, "Frostbolt"), true, "taken to have landed")
    eq(w:icon("ActionButton1"), "check", "it left nothing, and the game shows that")
    Clean(w)
end)

test("game: the spell id is read in the moment a fight is begun with the skill, and kept for good", function()
    -- Out of a fight a report lists the effects that came, as build 71139
    -- was seen to.
    local w, ns, boar = Decided("works", { auraPayload = "lists" })
    eq(ns.db.learned.Rend and ns.db.learned.Rend.ids, nil)
    w:cast(REND, { open = true })
    check(ns.InCombat(), "the fight began with it")
    eq(ns.db.learned.Rend.ids[REND], true, "read out of the report of its arriving")
    w:advance(1.2)
    eq(Game(ns).skills.Rend, "the game decides")
    eq(w:icon("ActionButton1"), "cross")
    Lose(boar, "Rend")
    w:advance(0.3)
    eq(Held(ns, "Rend"), true)
    eq(w:icon("ActionButton1"), "check", "from now on the game is believed over the books")
    Clean(w)

    -- A report whose entries give a spell id and no name: the game is asked
    -- what that spell is called.
    w, ns = Decided("works", { auraPayload = "lists", noAddedNames = "ids" })
    w:cast(REND, { open = true })
    eq(ns.db.learned.Rend.ids[REND], true)
    Clean(w)
end)

test("game: a report that names no effect teaches no spell id, and a read of the enemy out of a fight does", function()
    local w, ns, boar = Decided("works", { noAddedNames = true, auraPayload = "lists" })
    w:cast(REND, { open = true })
    eq(ns.db.learned.Rend and ns.db.learned.Rend.ids, nil, "the list held a bare entry")
    w:advance(1)
    w:leaveCombat()
    w:advance(0.5)
    eq(ns.db.learned.Rend.ids[REND], true, "read off the boar once the fight was over")
    Clean(w)
end)

test("game: somebody else's effect of the same name teaches nothing about your skill", function()
    local w, ns, boar = Decided("works")
    w:applyAura(boar, "Rend", 21, false, REND)
    w:advance(1)
    eq(ns.db.learned.Rend and ns.db.learned.Rend.ids, nil)
    eq(Game(ns).skills.Rend, "the game adds")
    eq(w:icon("ActionButton1"), "check", "theirs is no reason not to use yours")
    Clean(w)
end)

test("game: only an effect of yours that hurts an enemy, of a skill on your bars, teaches a spell id", function()
    local w, ns, boar = Decided("works", { auraPayload = "lists" })
    -- One you carry yourself.
    w:applyAura(w.player, "Rend", 21, true, REND)
    w:advance(0.5)
    eq(ns.db.learned.Rend and ns.db.learned.Rend.ids, nil, "on you")
    -- One that does the enemy good.
    w:applyAura(boar, "Rend", 21, true, REND, true)
    w:advance(0.5)
    eq(ns.db.learned.Rend and ns.db.learned.Rend.ids, nil, "helpful")
    -- One of a skill that is on no bar.
    w:applyAura(boar, "Deep Wound", 12, true, 4321)
    w:advance(0.7)
    eq(ns.db.learned["Deep Wound"], nil, "nothing is kept for a skill you do not have out")
    eq(Game(ns).skills.Rend, "the game adds")
    Clean(w)
end)

test("game: an effect the client still shows by name in a fight teaches its spell id, if it is yours", function()
    local w, ns = Bar({ auraDisplay = "works", saved = Proven(), byName = { ["Hunter's Mark"] = true } }, MARK)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(1.5)
    w:enterCombat()
    w:advance(0.3)
    w:applyAura(boar, "Hunter's Mark", 120, false, 7777)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "another hunter's, read by name")
    local learned = ns.db.learned["Hunter's Mark"]
    eq(learned and learned.ids, nil, "theirs teaches nothing of yours")
    w:removeAura(boar, "Hunter's Mark")
    w:advance(0.5)
    w:cast(MARK)
    w:advance(0.5)
    eq(ns.db.learned["Hunter's Mark"].ids[MARK], true, "your own does")
    eq(ns.db.learned["Hunter's Mark"].ids[7777], nil)
    Clean(w)
end)

local VENOM, VENOM_EFFECT = 9301, 9302

--- A skill whose effect is on the enemy under another spell id than its own.
local function Venomous(options)
    options = options or {}
    options.auraDisplay = "works"
    options.auraPayload = "lists"
    local w = World(options)
    w:addSpell(VENOM, {
        name = "Venom", harmful = true,
        description = "Poisons the target, causing 90 damage over 12 sec.",
        effect = { duration = 12, spellId = VENOM_EFFECT },
    })
    w:addButton("ActionButton1", 1, VENOM)
    local ns = w:load(options.saved or Proven())
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(1.5)
    return w, ns, boar
end

test("game: an effect read under another spell id than the skill's own adds that id, and leaves the skill with the books", function()
    local w, ns, boar = Venomous()
    eq(PairOf(w, "ActionButton1").slots.mark.ids[VENOM_EFFECT], nil, "not known yet")
    w:cast(VENOM, { open = true })
    eq(ns.db.learned.Venom.ids[VENOM_EFFECT], true)
    eq(ns.db.learned.Venom.ids[VENOM], nil)
    w:advance(1.2)
    local ids = PairOf(w, "ActionButton1").slots.mark.ids
    check(ids[VENOM] and ids[VENOM_EFFECT], "the X goes by both ids now")
    eq(Game(ns).skills.Venom, "the game adds", "the button's own id was never seen on an enemy")
    eq(w:icon("ActionButton1"), "cross")
    Lose(boar, "Venom")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross", "by the books, as before")
    w:advance(13)
    eq(w:icon("ActionButton1"), "check")
    -- And the game adds its X for an effect the books have nothing of.
    w:applyAura(boar, "Venom", 12, true, VENOM_EFFECT)
    w:advance(0.3)
    eq(Held(ns, "Venom"), false)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("game: a display that takes no new spell ids keeps its skill with the books", function()
    local w, ns, boar = Decided("works", { saved = RendRead(), deafToIds = true })
    eq(Game(ns).skills.Rend, "the game decides")
    -- A Rend of yours under one more id (another rank): the slot is to go by
    -- that one too, and will not take it.
    w:applyAura(boar, "Rend", 21, true, 777)
    w:advance(1.5)
    eq(ns.db.learned.Rend.ids[777], true)
    eq(PairOf(w, "ActionButton1").slots.mark.ids[777], nil, "refused")
    eq(w:icon("ActionButton1"), "cross", "read off the boar, and drawn by the addon")
    Lose(boar, "Rend")
    w:enterCombat()
    w:advance(0.5)
    eq(Held(ns, "Rend"), true)
    eq(w:icon("ActionButton1"), "cross", "the books decide while the slot does not know every id")
    Clean(w)
end)

test("game: an enemy that is immune keeps the addon's own X", function()
    local w, ns, elemental = Elemental({ auraDisplay = "works", saved = RendRead() })
    w:advance(1.2)
    eq(w:icon("ActionButton1"), "check", "nothing is known of it yet")
    w:cast(REND)
    w:advance(0.5)
    eq(#elemental.auras, 0, "nothing landed")
    eq(w:icon("ActionButton1"), "cross", "immune: casting again changes nothing, which the game cannot see")
    w:advance(30)
    eq(w:icon("ActionButton1"), "cross", "and it stays")
    Clean(w)
end)

test("game: another effect standing in the skill's place keeps the addon's own X", function()
    local w, ns, boar = Decided("works", { saved = RendRead() })
    check(ns.Spells:NameSame("Rend", "Garrote"))
    w:applyAura(boar, "Garrote", 18, false, GARROTE)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "Garrote counts as Rend, and the game's slot knows nothing of that")
    w:advance(18)
    eq(w:icon("ActionButton1"), "check", "until it has run out")
    Clean(w)
end)

test("game: a new target is passed on to the pairs on the screen, in a fight as well", function()
    for _, deaf in ipairs({ false, true, "refuses" }) do
        local how = (deaf == "refuses" and "a display that refuses the word")
            or (deaf and "a display that takes the word and does nothing") or "a display that does as told"
        local w, ns, boar = Decided("works", { saved = RendRead(), displayDeaf = deaf })
        w:cast(REND)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", how)
        local wolf = w:addMob("Wolf", { engaged = true })
        w:showPlate(wolf)
        w:target(wolf)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "check", how .. ": nothing on the wolf")
        w:target(boar)
        w:advance(0.3)
        eq(w:icon("ActionButton1"), "cross", how .. ": and the boar still has it")
        -- Taken off the screen and put back, a pair reads its unit afresh
        -- whatever became of the word: both are done each time.
        local retarget = Game(ns).retarget
        if deaf == "refuses" then
            eq(retarget.took, 0, how)
            check(retarget.refused >= 2, how .. ": counted as refused")
        else
            eq(retarget.refused, 0, how)
            check(retarget.took >= 2, how .. ": told each time")
        end
        eq(w.displayTouched, 0, how .. ": nothing was asked of a slot in the fight")
        Clean(w)
    end
end)

test("game: an effect that stacks, a skill for every enemy around and a buff are left to the addon", function()
    local w, ns = Bar({ auraDisplay = "works", saved = Proven() }, SUNDER, CLAP, SHOUT, REND)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(1.5)
    eq(#w.displays, 1, "one pair, for Rend")
    check(PairOf(w, "ActionButton4"), "on Rend's button")
    eq(Game(ns).skills["Sunder Armor"], nil)
    eq(Game(ns).skills["Thunder Clap"], nil)
    eq(Game(ns).skills["Battle Shout"], nil)
    w:cast(SUNDER)
    w:advance(1.5)
    eq(w:icon("ActionButton1"), "check", "one of five, by the books")
    Clean(w)
end)

test("game: a skill that is found to stack only after its pair was made goes back to the addon", function()
    local w, ns, boar = Decided("works", { saved = RendRead() })
    eq(Game(ns).pairs, 1)
    -- Its tooltip says nothing of it, and then it is read twice over on an enemy.
    local twice = { stacks = 3 }
    w:applyAura(boar, "Rend", 21, true, REND, false, twice)
    w:advance(0.5)
    w:applyAura(boar, "Rend", 21, true, REND, false, twice)
    w:advance(0.5)
    check(ns.Spells:Stacking(ns.Spells:Get(REND, ns.Now())), "seen to stack")
    w:removeAura(boar, "Rend")
    w:advance(0.5)
    w:applyAura(boar, "Rend", 21, true, REND, false, twice)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "once over is not in full, which the game's X could not tell")
    eq(PairOf(w, "ActionButton1").parent.shown, false)
    Clean(w)
end)

test("game: with the icons told to turn early, every icon is drawn by the addon", function()
    local w, ns, boar = Decided("works", { saved = RendRead() })
    check(ns.SetEarly(3))
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    eq(PairOf(w, "ActionButton1").parent.shown, false, "the pair is off the screen")
    Lose(boar, "Rend")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "by the books")
    w:advance(17.5)
    eq(w:icon("ActionButton1"), "check", "three seconds before the books have it run out")
    check(ns.SetEarly(0))
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check", "and with that off, the game is asked again")
    eq(PairOf(w, "ActionButton1").parent.shown, true)
    Clean(w)

    -- Set that way from the start, no pair is made at all.
    local saved = RendRead()
    saved.early = 3
    w, ns = Decided("works", { saved = saved })
    w:advance(2)
    eq(#w.displays, 0)
    eq(Game(ns), nil, "and nothing is put in the saved report")
    Clean(w)
end)

test("game: where no icon is to show, nothing of the pair is seen either", function()
    local w, ns, boar = Decided("works", { saved = RendRead() })
    w:applyAura(boar, "Rend", 21, true, REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    -- A skill that cannot be used right now says nothing.
    w:setUsable(1, false)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "not usable")
    w:setUsable(1, true)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    -- Icons only in a fight, and there is none.
    check(ns.SetAppear("combat"))
    w:advance(0.5)
    eq(w:icon("ActionButton1"), nil, "no fight")
    check(ns.SetAppear("always"))
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    -- Turned off altogether.
    ns.SetEnabled(false)
    eq(w:icon("ActionButton1"), nil, "off")
    eq(PairOf(w, "ActionButton1").parent.shown, false)
    ns.SetEnabled(true)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    -- And no target, or a dead one: the game's slot would have nothing to
    -- show, and the check would stand there by itself.
    w:kill(boar)
    w:advance(0.5)
    eq(PairOf(w, "ActionButton1").parent.shown, false, "nobody to judge it on")
    Clean(w)
end)

test("game: a skill that comes onto a button in the middle of a fight is drawn by the addon until the fight is over", function()
    local w, ns, boar = Decided("works", { saved = RendRead() })
    w:cast(REND)
    w:advance(0.5)
    w:addButton("ActionButton4", 4, MARK)
    ns.MarkBarsDirty()
    w:advance(5.5) -- new buttons are looked for every five seconds
    eq(#w.displays, 1, "no pair can be made in a fight")
    eq(w:icon("ActionButton4"), "check", "drawn by the addon")
    w:cast(MARK)
    w:advance(0.5)
    eq(w:icon("ActionButton4"), "cross")
    w:leaveCombat()
    w:advance(1.5)
    eq(#w.displays, 2, "made once there is quiet")
    eq(w:icon("ActionButton4"), "cross")
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("game: the size, corner and art chosen for the icons reach the pair as well", function()
    local w, ns, boar = Decided("works", { saved = RendRead() })
    local place = w:overlay("ActionButton1")
    local slot = PairOf(w, "ActionButton1").slots.mark.frame
    w:slash("size 24")
    w:advance(0.3)
    eq(place.width, 24)
    eq(slot.width, 24, "the game's X is as large as the icon")
    eq(w:icon("ActionButton1"), "check")
    w:slash("corner br")
    w:advance(0.3)
    eq(place.point[1], "BOTTOMRIGHT")
    w:drain()
    eq(w:icon("ActionButton1"), "check", "the pair is held by the icon's place, and moved with it")
    -- Other art for both results.
    w:slash("icon worth greendot")
    w:slash("icon noneed stop")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "unknown:Interface\\AddOns\\StatusEfficiency\\Media\\DotGreen.tga")
    w:applyAura(boar, "Rend", 21, true, REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "unknown:Interface\\AddOns\\StatusEfficiency\\Media\\Stop.tga")
    -- No icon for the check: the X still comes and goes by the game.
    w:slash("icon worth none")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "unknown:Interface\\AddOns\\StatusEfficiency\\Media\\Stop.tga")
    Lose(boar, "Rend")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil, "nothing for the green check, as chosen")
    -- No icon for either: nothing to switch between.
    w:slash("icon noneed none")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), nil)
    eq(PairOf(w, "ActionButton1").parent.shown, false)
    w:drain()
    Clean(w)
end)

test("game: a change the game will not take in a fight leaves the icon to the addon until the fight is over", function()
    local w, ns, boar = Decided("works", { saved = RendRead(), closedSlotArt = true })
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    -- A larger icon, chosen in the middle of the fight: the slot is closed.
    w:slash("size 24")
    w:advance(0.5)
    eq(PairOf(w, "ActionButton1").parent.shown, false, "the pair is taken off the screen")
    eq(w:icon("ActionButton1"), "cross", "and the addon draws the icon, by the books")
    eq(w:overlay("ActionButton1").width, 24)
    Lose(boar, "Rend")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "by the books still")
    w:leaveCombat()
    w:advance(0.5)
    eq(PairOf(w, "ActionButton1").slots.mark.frame.width, 24, "resized once the fight is over")
    eq(PairOf(w, "ActionButton1").parent.shown, true)
    eq(w:icon("ActionButton1"), "check", "and the game is asked again")
    -- Other art for the X in a fight, on a client that closes the art too.
    w:enterCombat()
    w:advance(0.3)
    w:slash("icon noneed stop")
    w:applyAura(boar, "Rend", 21, true, REND)
    w:advance(0.5)
    eq(PairOf(w, "ActionButton1").parent.shown, false)
    eq(w:icon("ActionButton1"), "check", "by the books, which know nothing of this Rend")
    w:drain()
    Clean(w)
end)

test("game: a client that lacks a piece of it makes no pair, and the icons are drawn as ever", function()
    local lacks = {
        { { collapse = "none" }, "the slot would not give up its room" },
        { { noQuietTemplates = true }, "no frame could be made that may follow the game's" },
        { { stuckMouse = true }, "the slot could not be kept out of the mouse's way" },
    }
    for _, lack in ipairs(lacks) do
        local options = lack[1]
        options.saved = RendRead()
        local w, ns, boar = Decided("works", options)
        local game = Game(ns)
        eq(game.pairs, 0, lack[2])
        eq(game.refused, 1, lack[2])
        check(game.why:find(lack[2], 1, true), game.why)
        for _, display in ipairs(w.displays) do
            eq(display.parent.shown, false, lack[2] .. ": what was half made stays off the screen")
        end
        w:cast(REND)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", lack[2])
        Lose(boar, "Rend")
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", lack[2] .. ": by the books")
        w:advance(1.5)
        eq(#w.displays <= 1, true, lack[2] .. ": not tried again for that button")
        Clean(w)
    end
end)

test("game: a display that never matches a spell id leaves a skill that was not read exactly as the books have it", function()
    local w, ns, boar = Decided("blind")
    eq(Game(ns).pairs, 1)
    w:cast(REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    w:advance(21)
    eq(w:icon("ActionButton1"), "check")
    Clean(w)
end)

test("game: a skill another player's copy counts for goes by anyone's effect, and is left to the game only out of a group", function()
    local saved = Proven()
    saved.learned = { ["Hunter's Mark"] = { casts = 12, hits = 12, exact = true, ids = { [MARK] = true } } }
    local w, ns = Bar({ auraDisplay = "works", saved = saved }, MARK)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(0.5)
    w:slash("anyone Hunter's Mark")
    w:advance(1.5)
    local slot = PairOf(w, "ActionButton1").slots.mark
    eq(slot.filter, "HARMFUL", "whoever put it there")
    eq(Game(ns).skills["Hunter's Mark"], "the game decides, out of a group")
    -- Another hunter's mark of another rank, read out of a fight: the slot
    -- knows nothing of that spell id, and the books do.
    w:applyAura(boar, "Hunter's Mark", 120, false, 7777)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "theirs, by the books")
    eq(ns.db.learned["Hunter's Mark"].ids[7777], nil, "and theirs teaches nothing of the id yours goes by")
    w:removeAura(boar, "Hunter's Mark")
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "check")
    w:enterCombat()
    w:advance(0.3)
    -- One of your own rank arrives in the fight, where nothing can be read.
    w:applyAura(boar, "Hunter's Mark", 120, false, MARK)
    w:advance(0.3)
    eq(Held(ns, "Hunter's Mark"), false, "the books know nothing of it")
    eq(w:icon("ActionButton1"), "cross", "the game shows it")
    Lose(boar, "Hunter's Mark")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    -- Your own, which the books keep after it is gone.
    w:cast(MARK)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    Lose(boar, "Hunter's Mark")
    w:advance(0.5)
    eq(Held(ns, "Hunter's Mark"), true)
    eq(w:icon("ActionButton1"), "check", "alone, the game is believed over the books")
    -- In a group somebody else's may be there under a spell id of its own,
    -- which the slot would not show: there the game only adds its X.
    w:addPartyMember("Hunter", { target = boar })
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "in a group the books keep their X")
    w:drain()
    Clean(w)
end)

test("game: a skill told to go by your own effect only gets a pair of its own for that", function()
    local saved = Proven()
    saved.learned = { ["Hunter's Mark"] = { casts = 12, hits = 12, exact = true, ids = { [MARK] = true } } }
    local w, ns = Bar({ auraDisplay = "works", saved = saved }, MARK)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(1.5)
    eq(PairOf(w, "ActionButton1").slots.mark.filter, "HARMFUL", "as its tooltip has it: once on an enemy, whoever's")
    w:slash("mine Hunter's Mark")
    w:advance(1.5)
    eq(#w.displays, 2)
    eq(PairOf(w, "ActionButton1", 2).slots.mark.filter, "HARMFUL|PLAYER")
    eq(Game(ns).skills["Hunter's Mark"], "the game decides")
    w:enterCombat()
    w:advance(0.3)
    w:applyAura(boar, "Hunter's Mark", 120, false, MARK)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "another hunter's is no reason not to use yours now")
    w:drain()
    Clean(w)
end)

test("game: a skill used at arm's length lands as it is cast or not at all, and the game is believed at once", function()
    -- A client that reports no changes on an enemy: each cast is taken to land.
    local saved = RendRead()
    saved.proof = nil
    saved.doubt = { player = BUILD, target = BUILD, softenemy = BUILD, plate = BUILD }
    local w, ns = Decided("works", { saved = saved, auraEvents = false })
    w:cast(REND, SILENT_MISS)
    w:advance(0.2)
    eq(Held(ns, "Rend"), true, "taken to have landed, for want of a report")
    eq(w:icon("ActionButton1"), "check", "the game shows that it did not")
    Clean(w)
end)

test("game: the sample icons shown while the settings are open are the addon's own", function()
    local w, ns, boar = Decided("works", { saved = RendRead() })
    w:applyAura(boar, "Rend", 21, true, REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross")
    w:openSettings()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check", "the first of the three samples, whatever the boar carries")
    eq(PairOf(w, "ActionButton1").parent.shown, false)
    w:closeSettings()
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    Clean(w)
end)

test("game: moving the icons to another corner in a fight does not put the books' answer up for a moment", function()
    local w, ns, boar = Decided("works", { saved = RendRead() })
    w:cast(REND)
    w:advance(0.5)
    Lose(boar, "Rend")
    w:advance(0.3)
    eq(Held(ns, "Rend"), true)
    eq(w:icon("ActionButton1"), "check")
    w:slash("corner br")
    eq(w:icon("ActionButton1"), "check", "in the very moment of the change")
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "check")
    w:drain()
    Clean(w)
end)

test("game: the X of one skill does not go by the effect of another", function()
    local w, ns = Bar({ auraDisplay = "works", saved = Proven() }, REND, WITHER)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    w:advance(1.5)
    eq(#w.displays, 2)
    w:cast(WITHER)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross")
    eq(w:icon("ActionButton1"), "check", "Wither on the boar says nothing of Rend")
    Clean(w)
end)

test("game: an enemy the game picked for you, with nothing targeted, is judged by the books", function()
    local w, ns = Bar({ auraDisplay = "works", saved = RendRead() }, REND)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:softTarget(boar)
    w:advance(1.5)
    eq(#w.displays, 1)
    w:applyAura(boar, "Rend", 21, true, REND)
    w:advance(0.5)
    eq(w:icon("ActionButton1"), "cross", "the game's display only ever looks at your target")
    eq(PairOf(w, "ActionButton1").parent.shown, false)
    Clean(w)
end)

test("game: another rank of a skill put on the bars later adds its spell id to the X of the first", function()
    local w, ns = Decided("works")
    local RANK_TWO = 9401
    w:addSpell(RANK_TWO, {
        name = "Rend", harmful = true,
        description = "Wounds the target, causing 210 damage over 21 sec.",
        effect = { duration = 21 },
    })
    eq(PairOf(w, "ActionButton1").slots.mark.ids[RANK_TWO], nil)
    w:addButton("ActionButton4", 4, RANK_TWO)
    ns.MarkBarsDirty()
    w:advance(6.5) -- new buttons are looked for every five seconds
    check(PairOf(w, "ActionButton1").slots.mark.ids[RANK_TWO], "either rank on the enemy is the X on both")
    check(PairOf(w, "ActionButton4").slots.mark.ids[REND])
    Clean(w)
end)

test("game: no more than sixty pairs are made in one session", function()
    local w, ns = Bar({ auraDisplay = "works", saved = Proven() }, REND)
    local boar = w:addMob("Boar")
    w:showPlate(boar)
    w:target(boar)
    for i = 1, 70 do
        w:addSpell(9500 + i, {
            name = "Curse " .. i, harmful = true,
            description = "Curses the target, causing 90 damage over 12 sec.",
            effect = { duration = 12 },
        })
        w:addButton("ActionButton2", 2, 9500 + i)
        ns.MarkBarsDirty()
        w:advance(1.1)
    end
    eq(#w.displays, 60)
    eq(Game(ns).pairs, 60)
    check(Game(ns).off:find("as many as are made", 1, true), Game(ns).off)
    eq(w:icon("ActionButton2"), "check", "the skill that got none is drawn by the addon")
    w:cast(9570)
    w:advance(0.5)
    eq(w:icon("ActionButton2"), "cross")
    -- And the pairs there are go on working.
    w:applyAura(boar, "Rend", 21, true, REND)
    w:advance(0.3)
    eq(w:icon("ActionButton1"), "cross")
    eq(PairOf(w, "ActionButton1").parent.shown, true)
    Clean(w)
end)

test("game: what a test build kept in the saved settings is cleared away", function()
    local saved = Proven()
    saved.look = { count = 3, taken = { live = true } }
    local w, ns = Decided("works", { saved = saved })
    eq(ns.db.look, nil)
    Clean(w)
end)

test("game: spell ids that were saved wrongly are not gone by", function()
    local saved = Proven()
    saved.learned = { Rend = { casts = 12, hits = 12, ids = "all of them" } }
    local w, ns, boar = Decided("works", { saved = saved, auraPayload = "lists" })
    eq(Game(ns).skills.Rend, "the game adds")
    w:cast(REND, { open = true })
    eq(ns.db.learned.Rend.ids[REND], true, "and are begun again")
    eq(ns.Spells:LearnId("Rend", -1), false)
    eq(ns.Spells:LearnId("Rend", "100"), false)
    for id = 1000, 1040 do
        ns.Spells:LearnId("Rend", id)
    end
    local count = 0
    for _ in pairs(ns.db.learned.Rend.ids) do
        count = count + 1
    end
    eq(count, 24, "and no more of them are kept than a skill has ranks")
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Notices of an enemy's stats changing, only looked at (since 0.5.32)
--------------------------------------------------------------------------------

local function Stats(ns)
    return ns.db.report.stats
end

test("stats: a client that sends no notices leaves nothing of them in the report", function()
    local w, ns = Sundering()
    w:cast(SUNDER)
    w:advance(1)
    eq(Stats(ns).casts["Sunder Armor"], 1, "your casts in a fight are counted, to set the notices against")
    eq(next(Stats(ns).armor.fight), nil, "and there were none")
    eq(#Stats(ns).lines, 0)
    Clean(w)
end)

test("stats: an enemy's armor going down in a fight is counted, with the cast of that moment", function()
    local w, ns = Sundering({ statNotices = "secret" })
    w:cast(SUNDER)
    w:advance(1)
    local armor = Stats(ns).armor
    eq(armor.fight.target, 1, "heard through your target's name")
    eq(armor.mine["Sunder Armor"], 1, "in the moment of your Sunder Armor")
    eq(armor.values.secret, 1, "the value kept secret in a fight")
    eq(armor.with[KindsTold() and "added" or "unsaid"], 1)
    check(Last(Stats(ns).lines):find("armor of .* changed in a fight, as .*in the moment of your Sunder Armor; the value "
        .. "was kept secret"), Last(Stats(ns).lines))
    eq(Stats(ns).restricted.fight.yes, 2, "the game said stats were kept secret then, for each name the boar goes by")
    eq(w:icon("ActionButton1"), "check", "one of five: nothing about the icon changes")
    Clean(w)
end)

test("stats: where the values can be read, which way they went is kept", function()
    local w, ns = Sundering({ statNotices = "plain" })
    w:cast(SUNDER)
    w:advance(1)
    w:cast(SUNDER)
    w:advance(1)
    local armor = Stats(ns).armor
    eq(armor.values.plain, 2)
    eq(armor.moves.down, 1, "the first has nothing to go by, the second went down")
    check(Last(Stats(ns).lines):find("the value went from 820 to 640", 1, true), Last(Stats(ns).lines))
    Clean(w)
end)

test("stats: a notice that comes before the enemy's own report of that moment is still put with it", function()
    local w, ns, mobs = Pack({ statNotices = "secret", statFirst = true, saved = Proven() })
    w:cast(CLAP, { hits = mobs })
    w:advance(1)
    local speed = Stats(ns).speed
    eq(speed.fight.plate, 3, "through each kobold's nameplate")
    eq(speed.with[KindsTold() and "added" or "unsaid"], 3, "one for each kobold, each counted once")
    eq(speed.mine["Thunder Clap"], 3)
    Clean(w)
end)

test("stats: a notice heard a frame before the enemy's own report of that moment waits for it", function()
    local w, ns, boar = Sundering({ statNotices = "secret" })
    Open(w)
    w:fire("UNIT_RESISTANCES", "target")
    w:step(0) -- a frame goes by, and the moment is not over yet
    w:applyAura(boar, "Faerie Fire", 40, false, nil, nil, { shared = true, caster = "a druid" })
    w:advance(1)
    local armor = Stats(ns).armor
    eq(armor.with[KindsTold() and "added" or "unsaid"], 1, "put with the report that came after it")
    eq(armor.with.none, nil)
    Clean(w)
end)

test("stats: someone in your group shouting is told apart from your own cast", function()
    local w, ns, boar, warrior = Party({ statNotices = "secret", groupCasts = "secret" }, DEMO, REND)
    Open(w)
    w:partyCast(warrior, DEMO)
    w:advance(1)
    local power = Stats(ns).power
    eq(power.group, 1, "in the moment of a cast by someone in your group")
    eq(next(power.mine), nil, "none of yours")
    check(Last(Stats(ns).lines):find("in the moment of a cast by someone in your group", 1, true), Last(Stats(ns).lines))
    Clean(w)
end)

--------------------------------------------------------------------------------
-- Whose fight it is (since 0.5.34)
--
-- An enemy near you that is in a fight need not be in yours: another
-- player's, a few yards off, is in a fight too. The game says plainly
-- whether you, your pet or someone in your party is on an enemy's list of
-- foes, and one that has none of you on it is left out.
--------------------------------------------------------------------------------

do
    --- A bear's bars: Demoralizing Shout, which reaches ten yards around you,
    --- and one skill that reaches as far as your paws. Nothing on them can
    --- tell that an enemy stands further off than ten yards.
    local function Bear(options)
        options = options or {}
        options.bar = options.bar or { DEMO, REND }
        return Warband(options)
    end

    --- A bandit three yards off, targeted and in your fight, and a wolf with
    --- its nameplate showing that is fighting somebody else (`busy`: true for
    --- a stranger), so many yards off.
    local function Crowded(options, busy, distance)
        local w, ns = Bear(options)
        local bandit = Foe(w, "Bandit", 3)
        local wolf = w:addMob("Wolf", { distance = distance or 15, busy = busy == nil and true or busy })
        w:showPlate(wolf)
        w:target(bandit)
        w:enterCombat()
        w:advance(0.5)
        return w, ns, bandit, wolf
    end

    test("your fight: an enemy near you that is fighting somebody else is not counted for a skill that hits all "
        .. "around you", function()
        local w, ns, bandit, wolf = Crowded()
        eq(w:icon("ActionButton1"), "check", "the bandit does not have Demoralizing Shout")
        w:cast(DEMO)
        w:advance(0.5)
        eq(#bandit.auras, 1)
        eq(#wolf.auras, 0, "fifteen yards off: the shout does not get there")
        eq(w:icon("ActionButton1"), "cross", "the one enemy you are fighting has it")
        eq(ns.db.report.fight.theirs, 1, "the wolf, once")
        eq(ns.db.report.fight.yours, 1, "the bandit, once")
        check(Last(ns.db.report.fight.notes):find("an enemy near you is in a fight with somebody else", 1, true),
            Last(ns.db.report.fight.notes))

        -- The wolf turns on you: now it is yours.
        wolf.busy, wolf.engaged, wolf.distance = nil, true, 3
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial", "one of two has it")
        eq(ns.db.report.fight.yours, 2)
        Clean(w)
    end)

    test("your fight: a shout that lands on somebody else's enemy makes it yours", function()
        local w, ns, bandit, wolf = Crowded(nil, true, 4)
        eq(w:icon("ActionButton1"), "check")
        w:cast(DEMO)
        w:advance(0.5)
        eq(#wolf.auras, 1, "four yards off: it is hit as well")
        eq(w:icon("ActionButton1"), "cross", "both have it")
        eq(ns.db.report.fight.theirs, 1, "it was somebody else's until then")
        eq(ns.db.report.fight.yours, 2, "the bandit, and now the wolf: it has you on its list")
        Clean(w)
    end)

    test("your fight: one that is fighting somebody else is no reason for the green check either", function()
        local w = Crowded()
        w:target(nil)
        w:advance(0.5)
        w:cast(DEMO)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", "with nobody targeted too: the bandit has it, and the wolf is not yours")
        Clean(w)
    end)

    test("your fight: on a client that never says who is on an enemy's list, every enemy in a fight counts as "
        .. "before", function()
        local w, ns, _, wolf = Crowded({ threat = "never" })
        w:cast(DEMO)
        w:advance(0.5)
        eq(#wolf.auras, 0)
        eq(w:icon("ActionButton1"), "partial", "nothing says the wolf is not yours")
        eq(ns.db.report.fight.theirs, 0)
        eq(ns.db.report.fight.yours, 2)
        eq(#ns.db.report.fight.notes, 0, "nothing to note")
        Clean(w)
    end)

    test("your fight: where the game keeps the answer secret, every enemy in a fight counts as before", function()
        local w = Crowded({ threat = "secret" })
        w:cast(DEMO)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial")
        Clean(w)
    end)

    test("your fight: a \"no\" is only believed once the game has said \"yes\" through that kind of unit", function()
        -- The bandit has no nameplate: the only "yes" comes through your target.
        local w, ns = Bear()
        local bandit = w:addMob("Bandit", { distance = 3, engaged = true })
        local wolf = w:addMob("Wolf", { distance = 15, busy = true })
        w:showPlate(wolf)
        w:target(bandit)
        w:enterCombat()
        w:advance(0.5)
        w:cast(DEMO)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial", "not proven of nameplates yet: the wolf counts")
        -- A nameplate enemy of yours answers: from then on the wolf's "no" is believed.
        w:showPlate(bandit)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross")
        eq(ns.db.report.fight.theirs, 1)
        Clean(w)
    end)

    test("your fight: an enemy that someone in your party is fighting is in your fight", function()
        local w, ns = Bear()
        local ally = w:addPartyMember("Ally", { engaged = true, distance = 5 })
        local bandit = Foe(w, "Bandit", 3)
        local wolf = w:addMob("Wolf", { distance = 15, busy = ally })
        local boar = w:addMob("Boar", { distance = 15, busy = true }) -- and one that a stranger is fighting
        w:showPlate(wolf)
        w:showPlate(boar)
        w:target(bandit)
        w:enterCombat()
        w:advance(0.5)
        w:cast(DEMO)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial", "the wolf is your party's, and does not have it")
        eq(ns.db.report.fight.theirs, 1, "the boar alone")
        w:kill(wolf)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", "the boar is nobody's of yours")
        Clean(w)
    end)

    test("your fight: an enemy that your pet is fighting is in your fight", function()
        local w, _, _, wolf = Crowded()
        local cat = { guid = "Pet-0-1-2-3-417-0000000001", name = "Cat", hostile = false, npc = true, owned = true,
            auras = {} }
        w.tokens.pet = cat
        wolf.busy = cat
        w:cast(DEMO)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial")
        Clean(w)
    end)

    test("your fight: in a raid every enemy in a fight counts, as before", function()
        local w, ns = Bear({ raid = true })
        w:addPartyMember("Ally", { engaged = true, distance = 5 })
        local bandit = Foe(w, "Bandit", 3)
        local wolf = w:addMob("Wolf", { distance = 15, busy = true })
        w:showPlate(wolf)
        w:target(bandit)
        w:enterCombat()
        w:advance(0.5)
        w:cast(DEMO)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial", "too many to ask about: nothing is left out")
        eq(ns.db.report.fight.theirs, 0)
        Clean(w)
    end)

    test("your fight: another player you are fighting has no such list, and counts", function()
        local w = Bear()
        local bandit = Foe(w, "Bandit", 3)
        local rogue = w:addMob("Rogue", { distance = 3, npc = false, busy = true }) -- in a fight: the game says no more
        w:showPlate(rogue)
        w:target(bandit)
        w:enterCombat()
        w:advance(0.5)
        w:cast(DEMO, { hits = { bandit } })
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial", "a player keeps no list of foes: being in a fight is all there is to go by")
        Clean(w)
    end)

    test("your fight: a creature that keeps no list and has turned on you counts", function()
        local w = Bear()
        local bandit = Foe(w, "Bandit", 3)
        local turret = w:addMob("Turret", { distance = 3, busy = true, listless = true })
        turret.target = w.player
        w:showPlate(turret)
        w:target(bandit)
        w:enterCombat()
        w:advance(0.5)
        w:cast(DEMO, { hits = { bandit } })
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial", "it has you targeted: that is a fight with you")
        Clean(w)
    end)

    test("your fight: where the game keeps back whom an enemy has turned on, every enemy in a fight counts as before",
        function()
        local w, ns, _, wolf = Crowded({ compare = "secret" })
        w:cast(DEMO)
        w:advance(0.5)
        eq(#wolf.auras, 0)
        eq(w:icon("ActionButton1"), "partial", "the wolf may have turned on you: nothing says it has not")
        eq(ns.db.report.fight.theirs, 0)
        Clean(w)
    end)

    test("your fight: where that is kept back, an enemy that has turned on a stranger the game names is left out "
        .. "all the same", function()
        local w, ns, _, wolf = Crowded({ compare = "secret" })
        wolf.target = { guid = "Player-1-0999", name = "Stranger", hostile = false, auras = {} }
        w:advance(0.5)
        w:cast(DEMO)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", "it has turned on somebody who is not you, and you have no pet and no party")
        eq(ns.db.report.fight.theirs, 1)
        Clean(w)
    end)

    test("your fight: when the game stops saying who is on an enemy's list, every enemy in a fight counts again",
        function()
        local w = Crowded()
        w:cast(DEMO)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross")
        w.options.threat = "hidden" -- a secret value from now on, whatever the answer
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial", "nothing says the wolf is not yours any more")
        Clean(w)
    end)

    test("your fight: where the game will not say whether someone in your party is on an enemy's list, the enemy "
        .. "counts", function()
        local w, ns = Bear({ threat = "group" })
        w:addPartyMember("Ally", { engaged = true, distance = 5 })
        local bandit = Foe(w, "Bandit", 3)
        local wolf = w:addMob("Wolf", { distance = 15, busy = true })
        w:showPlate(wolf)
        w:target(bandit)
        w:enterCombat()
        w:advance(0.5)
        w:cast(DEMO)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial", "it may be your party's")
        eq(ns.db.report.fight.theirs, 0)
        Clean(w)
    end)

    test("your fight: an enemy that the pet of someone in your party is fighting is in your fight", function()
        local w = Bear()
        w:addPartyMember("Ally", { engaged = true, distance = 5 })
        local bandit = Foe(w, "Bandit", 3)
        local imp = { guid = "Pet-0-1-2-3-416-0000000002", name = "Imp", hostile = false, npc = true, owned = true,
            auras = {} }
        w.tokens.partypet1 = imp
        local wolf = w:addMob("Wolf", { distance = 15, busy = imp })
        w:showPlate(wolf)
        w:target(bandit)
        w:enterCombat()
        w:advance(0.5)
        w:cast(DEMO)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial")
        Clean(w)
    end)

    test("your fight: a creature that keeps no list and has turned on someone in your party counts", function()
        local w = Bear()
        local ally = w:addPartyMember("Ally", { engaged = true, distance = 5 })
        local bandit = Foe(w, "Bandit", 3)
        local turret = w:addMob("Turret", { distance = 15, busy = true, listless = true })
        turret.target = ally
        w:showPlate(turret)
        w:target(bandit)
        w:enterCombat()
        w:advance(0.5)
        w:cast(DEMO)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial", "it has someone of yours targeted: that is a fight with your party")
        Clean(w)
    end)

    test("your fight: each enemy is counted once in a fight, and one line is kept for a fight in which one was "
        .. "left out", function()
        local w, ns, bandit = Crowded()
        local boar = w:addMob("Boar", { distance = 15, busy = true })
        w:showPlate(boar)
        w:advance(0.5)
        local tally = ns.db.report.fight
        eq(tally.theirs, 2, "the wolf and the boar")
        eq(tally.yours, 1)
        eq(#tally.notes, 1, "one line for the fight")
        w:advance(5)
        eq(tally.theirs, 2, "not counted again in every pass")
        w:leaveCombat()
        w:advance(5)
        eq(tally.theirs, 2, "nor between your fights")
        bandit.engaged = true
        w:enterCombat()
        w:advance(0.5)
        eq(tally.theirs, 4, "counted anew in the next fight")
        eq(tally.yours, 2)
        eq(#tally.notes, 2, "and a line for that one")
        Clean(w)
    end)
end

--------------------------------------------------------------------------------
-- Passed over by your own cast (since 0.5.34)
--
-- A skill that hits every enemy around you tells, each time it is cast, who
-- stands within its reach: it shows on those, or the game says it missed
-- them. An enemy in plain sight that it left untouched without a word was
-- too far off, and stays left out until something puts it within reach.
--------------------------------------------------------------------------------

do
    --- A bear's bars (Demoralizing Shout, ten yards around you, and one skill
    --- that reaches as far as your paws), a bandit three yards off, targeted,
    --- and a mage twenty yards off, both in your fight. You have hit the
    --- bandit: the game has been heard to say what attacks do. Not with
    --- options.wordless.
    local function Standoff(options)
        options = options or {}
        options.bar = options.bar or { DEMO, REND }
        local w, ns = Warband(options)
        if options.ally then
            w:addPartyMember("Ally", { engaged = true, distance = 5 })
        end
        local bandit = Foe(w, "Bandit", 3)
        local mage = Foe(w, "Bandit Mage", 20)
        w:target(bandit)
        w:enterCombat()
        w:advance(0.5)
        if not options.wordless then
            w:said(bandit, "WOUND")
        end
        w:advance(0.5)
        return w, ns, bandit, mage
    end

    test("passed over: an enemy your shout went past without touching is taken to be out of its reach", function()
        local w, ns, bandit, mage = Standoff()
        eq(w:icon("ActionButton1"), "check", "nobody has Demoralizing Shout, and nothing says how far off the mage is")
        w:cast(DEMO)
        w:advance(3)
        eq(#bandit.auras, 1)
        eq(#mage.auras, 0, "twenty yards off: the shout does not get there")
        eq(w:icon("ActionButton1"), "cross", "it landed on the bandit and went past the mage without a word")
        local report = ns.db.report
        eq(report.reach.passed, 1)
        eq(report.reach.left["Demoralizing Shout"], 1)
        check(Last(report.casts):find("Demoralizing Shout (debuff, hidden, waited for a report): changed, passed over",
            1, true), Last(report.casts))
        eq(report.verdicts["passed over"], 1)
        eq(report.verdicts.silent, nil)

        -- The mage walks up to you: your paws reach it, and so does the shout.
        mage.distance = 4
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial", "one of two within reach has it")
        eq(report.reach.back, 1)
        w:cast(DEMO)
        w:advance(3)
        eq(w:icon("ActionButton1"), "cross", "both have it")
        Clean(w)
    end)

    test("passed over: the next cast finds it out of reach again, and that is not held against the skill", function()
        local w, ns, _, mage = Standoff({ saved = Proven() })
        for _ = 1, 4 do
            w:cast(DEMO)
            w:advance(46) -- it runs out on the bandit
            eq(w:icon("ActionButton1"), "check")
        end
        eq(#mage.auras, 0)
        local report = ns.db.report
        eq(report.reach.passed, 1, "marked once")
        eq(report.verdicts["passed over"], 1)
        eq(report.verdicts["out of reach"], 3, "and found out of reach three more times")
        check(Last(report.casts):find("changed, out of reach", 1, true), Last(report.casts))
        Clean(w)
    end)

    test("passed over: a cast that lands on it later puts it within reach again, and teaches nothing of how far "
        .. "the skill reaches", function()
        local w, ns, _, mage = Standoff()
        w:cast(DEMO)
        w:advance(3)
        eq(w:icon("ActionButton1"), "cross")
        mage.distance = 8 -- nearer, and nothing on the bars can tell
        w:advance(46)
        eq(w:icon("ActionButton1"), "check", "it ran out on the bandit")
        w:cast(DEMO)
        w:advance(3)
        eq(#mage.auras, 1, "eight yards off: this time it is hit")
        eq(w:icon("ActionButton1"), "cross", "both have it")
        local report = ns.db.report
        eq(report.reach.back, 1)
        eq(#report.reach.notes, 0, "it was never measured to be far off: nothing is noted about the skill's reach")
        eq((ns.db.learned["Demoralizing Shout"] or {}).reach, nil)
        w:advance(46)
        w:cast(DEMO, { hits = { w.tokens.target } }) -- and now the game says nothing of it, eight yards off
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "cross", "passed over again")
        eq(report.reach.passed, 2)
        Clean(w)
    end)

    test("passed over: the game's word that the cast missed an enemy puts that enemy within reach", function()
        local w, ns, bandit, mage = Standoff()
        w:cast(DEMO)
        w:advance(3)
        eq(w:icon("ActionButton1"), "cross")
        mage.distance = 8
        w:advance(46)
        w:cast(DEMO, { hits = { bandit } })
        w:said(mage, "MISS") -- the game says the shout missed the mage: it was tried on it
        w:advance(3)
        eq(w:icon("ActionButton1"), "partial", "the mage is within reach, and the shout missed it")
        eq(ns.db.report.reach.back, 1)
        Clean(w)
    end)

    test("passed over: a miss the game names on one enemy is proof enough that the cast went by the other", function()
        local w, ns, bandit, mage = Standoff()
        mage.distance = 4
        w:advance(0.5)
        w:cast(DEMO) -- on both: the game is heard to report what changes on them
        w:advance(46)
        eq(ns.db.report.reach.passed, nil)
        mage.distance = 20
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "check", "it ran out on both")
        w:cast(DEMO, { miss = true })
        w:advance(3)
        eq(#bandit.auras, 0)
        check(Last(ns.db.report.casts):find("missed, passed over; the game said MISS", 1, true),
            Last(ns.db.report.casts))
        eq(ns.db.report.reach.passed, 1, "the mage")
        eq(w:icon("ActionButton1"), "check", "the bandit lacks it")
        w:cast(DEMO)
        w:advance(3)
        eq(#mage.auras, 0)
        eq(w:icon("ActionButton1"), "cross", "now the bandit has it, and the mage is out of reach")
        local learned = ns.db.learned["Demoralizing Shout"]
        eq(learned.casts, 2, "the cast that missed is not held against the skill, nor is the mage's silence")
        eq(learned.hits, 2)
        Clean(w)
    end)

    test("passed over: an enemy your skills put within reach is not taken to be out of it", function()
        local w, ns, bandit, mage = Standoff()
        mage.distance = 4
        w:advance(0.5)
        w:cast(DEMO, { hits = { bandit } }) -- nothing lands on the mage, and the game says nothing of it
        w:advance(3)
        eq(w:icon("ActionButton1"), "partial", "your paws reach it: it is not too far off for the shout")
        eq(ns.db.report.reach.passed, nil)
        check(Last(ns.db.report.casts):find("changed, silent", 1, true), Last(ns.db.report.casts))
        Clean(w)
    end)

    test("passed over: not gone by where the game has not been heard to say what attacks do", function()
        local w, ns = Standoff({ wordless = true })
        w:cast(DEMO)
        w:advance(3)
        eq(w:icon("ActionButton1"), "partial", "silence may be a miss there: the mage counts as before")
        eq(ns.db.report.reach.passed, nil)
        Clean(w)
    end)

    test("passed over: not gone by in a group, where someone else's effect may have kept yours off", function()
        local w, ns = Standoff({ ally = true })
        w:cast(DEMO)
        w:advance(3)
        eq(w:icon("ActionButton1"), "partial")
        eq(ns.db.report.reach.passed, nil)
        Clean(w)
    end)

    test("passed over: not gone by when the cast showed on nobody and the game said nothing", function()
        local w, ns, _, mage = Standoff()
        mage.distance = 4
        w:advance(0.5)
        w:cast(DEMO) -- on both: the game is heard to report what changes on them
        w:advance(46)
        mage.distance = 20
        w:advance(0.5)
        w:cast(DEMO, SILENT_MISS)
        w:advance(3)
        eq(ns.db.report.verdicts.silent, 2)
        eq(ns.db.report.reach.passed, nil, "nothing shows that the game speaks of this cast at all")
        eq(w:icon("ActionButton1"), "check")
        Clean(w)
    end)

    test("passed over: forgotten when the fight ends", function()
        local w, ns, bandit, mage = Standoff()
        w:cast(DEMO)
        w:advance(3)
        eq(w:icon("ActionButton1"), "cross")
        w:leaveCombat()
        w:advance(1)
        bandit.engaged, mage.engaged = true, true
        w:enterCombat()
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "partial", "a new fight: nothing says how far off the mage is")
        eq(ns.db.report.reach.back, nil, "it was not found within reach either")
        Clean(w)
    end)

    test("passed over: with every enemy passed over the icon is hidden, like with every enemy out of reach",
        function()
        local w, ns, bandit = Standoff()
        w:cast(DEMO)
        w:advance(3)
        eq(w:icon("ActionButton1"), "cross")
        w:kill(bandit)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), nil, "nobody within reach: the shout can do nothing right now")
        w:slash("usable off")
        w:drain()
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "check", "shown on every skill: judged as if the mage were within reach")
        Clean(w)
    end)

    test("passed over: a skill that reaches further still counts the enemy a shorter one went past", function()
        -- Thunder Clap reaches eight yards and Demoralizing Shout ten: a mage nine yards off.
        local w, ns, bandit, mage = Standoff({ bar = { DEMO, REND, CLAP } })
        mage.distance = 9
        w:advance(0.5)
        w:cast(CLAP)
        w:advance(3)
        eq(#mage.auras, 0)
        eq(w:icon("ActionButton3"), "cross", "Thunder Clap went past the mage")
        eq(w:icon("ActionButton1"), "check", "that says nothing of Demoralizing Shout, which reaches further")
        eq(ns.db.report.reach.left["Demoralizing Shout"], nil, "the mage is not left out of that one")
        w:cast(DEMO)
        w:advance(3)
        eq(#mage.auras, 1)
        eq(w:icon("ActionButton1"), "cross")
        eq(w:icon("ActionButton3"), "cross", "ten yards reached it: eight still need not")
        eq(ns.db.report.reach.back, nil)
        check(bandit ~= nil)
        Clean(w)
    end)

    test("passed over: your target is expected to stay silent as well, once a cast has gone past it", function()
        local w, ns, bandit, mage = Standoff()
        w:cast(DEMO)
        w:advance(46)
        local report = ns.db.report
        eq(report.reach.passed, 1)
        w:target(mage)
        w:advance(0.5)
        eq(w:icon("ActionButton1"), "check", "it ran out on the bandit")
        w:cast(DEMO)
        w:advance(3)
        eq(#bandit.auras, 1)
        eq(#mage.auras, 0)
        eq(report.reach.passed, 1, "not marked a second time")
        eq(report.verdicts["out of reach"], 1)
        eq(w:icon("ActionButton1"), "cross")
        Clean(w)
    end)

    test("passed over: your target within reach is not taken to be out of it", function()
        local w, ns, bandit, mage = Standoff()
        mage.distance = 4
        w:advance(0.5)
        w:cast(DEMO)
        w:advance(46)
        w:target(mage)
        w:advance(0.5)
        w:cast(DEMO, { hits = { bandit } }) -- nothing lands on the mage, and the game says nothing of it
        w:advance(3)
        local report = ns.db.report
        eq(report.reach.passed, nil)
        eq(report.verdicts.silent, 1)
        eq(w:icon("ActionButton1"), "partial", "your paws reach it")
        Clean(w)
    end)

    test("passed over: an enemy known as the one the game picks for you, where no nameplates are shown", function()
        local saved = Seasoned()
        saved.nameplates = "off"
        local w, ns = Warband({ bar = { DEMO, REND }, plates = false, saved = saved })
        local bandit = Foe(w, "Bandit", 3)
        local mage = Foe(w, "Bandit Mage", 4)
        w:target(bandit)
        w:softTarget(mage)
        w:enterCombat()
        w:advance(0.5)
        w:said(bandit, "WOUND")
        w:advance(0.5)
        w:cast(DEMO) -- on both: the game is heard to report what changes on the enemy it picks for you
        w:advance(46)
        local report = ns.db.report
        eq(#mage.auras, 0)

        -- Twenty yards off: passed over.
        mage.distance = 20
        w:advance(0.5)
        w:cast(DEMO)
        w:advance(3)
        eq(report.reach.passed, 1)
        eq(w:icon("ActionButton1"), "cross")
        w:advance(46)

        -- And expected to stay silent the next time.
        w:cast(DEMO)
        w:advance(3)
        eq(report.reach.passed, 1)
        eq(report.verdicts["out of reach"], 1)
        eq(w:icon("ActionButton1"), "cross")
        w:advance(46)

        -- Back within your paws' reach, and silent: a miss the game did not name.
        mage.distance = 4
        w:advance(0.5)
        eq(report.reach.back, 1)
        w:cast(DEMO, { hits = { bandit } })
        w:advance(3)
        eq(report.reach.passed, 1, "not taken to be out of reach again")
        eq(report.verdicts.silent, 1)
        eq(w:icon("ActionButton1"), "partial")
        Clean(w)
    end)

    test("passed over: a skill whose reach is not known goes past nobody", function()
        local saved = Proven()
        saved.learned = { ["Dust Cloud"] = { casts = 12, hits = 12 } }
        local w, ns, bandit = Standoff({ bar = { DUST, REND }, saved = saved })
        w:cast(DUST, { hits = { bandit } })
        w:advance(3)
        eq((ns.db.report.reach or {}).passed, nil)
        eq(w:icon("ActionButton1"), "partial", "Dust Cloud may well get to the mage")
        Clean(w)
    end)

    test("passed over: a skill whose reach is not known says nothing of how far off an enemy is when it shows on it",
        function()
        local saved = Proven()
        saved.learned = { ["Dust Cloud"] = { casts = 12, hits = 12 } }
        local w, ns, bandit, mage = Standoff({ bar = { DEMO, REND, DUST }, saved = saved })
        w:cast(DEMO)
        w:advance(3)
        eq(ns.db.report.reach.passed, 1)
        w:cast(DUST, { hits = { bandit, mage } })
        w:advance(3)
        eq(#mage.auras, 1, "Dust Cloud got there")
        eq(ns.db.report.reach.back, nil, "which does not put the mage within ten yards")
        eq(w:icon("ActionButton1"), "cross")
        Clean(w)
    end)

    test("passed over: a skill that has no icon yet goes past nobody", function()
        -- Nothing says yet that Ground Slam leaves an effect on every enemy it reaches.
        local w, ns = Warband({ bar = { DEMO, REND, SLAM }, saved = Proven() })
        local bandit = Foe(w, "Bandit", 3)
        local mage = Foe(w, "Bandit Mage", 4)
        w:target(bandit)
        w:enterCombat()
        w:advance(0.5)
        w:said(bandit, "WOUND")
        w:advance(0.5)
        w:cast(DEMO) -- on both: the game is heard to report what changes on them
        w:advance(3)
        mage.distance = 20
        w:advance(0.5)
        eq(w:icon("ActionButton3"), nil, "no icon yet")
        w:cast(SLAM)
        w:advance(3)
        eq(#bandit.auras, 2)
        eq(#mage.auras, 1, "twenty yards off: Ground Slam does not get there")
        eq(ns.db.report.learning["Ground Slam"].casts, 1, "the cast was followed, to learn from")
        eq(ns.db.report.reach.passed, nil, "nothing is made of the mage's silence")
        Clean(w)
    end)

    test("passed over: the game's word that an enemy is immune is proof enough that the cast went by the other",
        function()
        local w, ns, bandit, mage = Standoff()
        mage.distance = 4
        w:advance(0.5)
        w:cast(DEMO) -- on both: the game is heard to report what changes on them
        w:advance(46)
        mage.distance = 20
        bandit.immune = { ["Demoralizing Shout"] = true }
        w:advance(0.5)
        w:cast(DEMO)
        w:advance(3)
        check(Last(ns.db.report.casts):find("immune, passed over", 1, true), Last(ns.db.report.casts))
        eq(ns.db.report.reach.passed, 1, "the mage")
        Clean(w)
    end)

    test("passed over: the game's word that it is immune puts an enemy within reach", function()
        local w, ns, _, mage = Standoff()
        w:cast(DEMO)
        w:advance(3)
        eq(ns.db.report.reach.passed, 1)
        mage.distance = 8
        mage.immune = { ["Demoralizing Shout"] = true }
        w:advance(46)
        w:cast(DEMO)
        w:advance(3)
        eq(ns.db.report.reach.back, 1, "the shout was tried on it")
        check(Last(ns.db.report.casts):find("immune", 1, true), Last(ns.db.report.casts))
        Clean(w)
    end)

    test("passed over: a cast that showed on nobody, with nobody known to be within reach, is held against the "
        .. "skill as before", function()
        local w, ns, bandit, mage = Standoff()
        mage.distance = 4
        w:advance(0.5)
        w:cast(DEMO) -- on both: the game is heard to report what changes on them
        w:advance(46)
        bandit.distance, mage.distance = 7, 20 -- both further off than your paws reach
        w:advance(0.5)
        w:cast(DEMO, SILENT_MISS)
        w:advance(3)
        eq(ns.db.report.reach.passed, nil)
        eq(ns.db.report.verdicts.silent, 2)
        local learned = ns.db.learned["Demoralizing Shout"]
        eq(learned.casts, 2)
        eq(learned.hits, 1, "the second one showed nowhere")
        Clean(w)
    end)

    test("passed over: one cast can show on one enemy, miss another without a word and go past a third", function()
        local w, ns, bandit = Standoff()
        local thug = Foe(w, "Thug", 4)
        w:advance(0.5)
        w:cast(DEMO)
        w:advance(46) -- (on the bandit and the thug; the mage is passed over)
        local report = ns.db.report
        eq(report.reach.passed, 1)
        eq(report.verdicts.silent, nil)
        w:leaveCombat() -- a new fight: nothing is known of how far off the mage is
        w:advance(1)
        for _, mob in pairs(w.mobs) do
            mob.engaged = true
        end
        w:enterCombat()
        w:advance(0.5)
        w:cast(DEMO, { hits = { bandit } })
        w:advance(3)
        eq(#thug.auras, 0)
        check(Last(report.casts):find("changed, silent, passed over", 1, true), Last(report.casts))
        eq(report.reach.passed, 2)
        eq(report.verdicts.silent, 1, "the thug: your paws reach it")
        eq(report.verdicts["passed over"], 2)
        eq(w:icon("ActionButton1"), "partial", "the thug lacks it")
        Clean(w)
    end)

    test("passed over: an enemy a cast went past is not taken to have it when it goes out of sight during the "
        .. "next cast", function()
        local w, ns, _, mage = Standoff({ saved = Proven() })
        w:cast(DEMO)
        w:advance(46)
        eq(ns.db.report.reach.passed, 1)
        w:cast(DEMO)
        w:advance(0.1)
        w:hidePlate(mage) -- before the cast is judged
        w:advance(3)
        w:showPlate(mage)
        mage.distance = 4
        w:advance(0.5)
        eq(#mage.auras, 0)
        eq(w:icon("ActionButton1"), "partial", "the mage does not have it: the shout never got there")
        Clean(w)
    end)
end

return tests
