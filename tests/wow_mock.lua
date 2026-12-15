-- A pretend WoW Forever client, just big enough to run the addon outside the game.
--
-- It imitates the parts of the 12.1.5 addon API the addon touches, including the
-- awkward part: "secret values". A secret here is a userdata that throws when it
-- is indexed, called, measured, concatenated, turned into a string, used in
-- arithmetic or ordered, which is most of what the real client forbids.
-- (Lua 5.1 cannot trap `secret == x` or `if secret then`; the addon keeps those
-- out by never letting a secret past Compat.lua.)
--
-- Mock.new(options) returns a world. Options:
--   secrets        true (default): the client has secret values and hides aura
--                  details in combat. false: an older client with neither.
--   combatAuras    what counting the player's debuffs gives in combat:
--                  "none" (default, and what the 12.1.5 documentation says) a
--                  Lua error, "ids" plain instance ids, "count" a list of
--                  secret ids, "empty" an empty list whatever the enemy
--                  really carries.
--   combatBuffs    the same choice for counting the player's buffs, when the
--                  client treats them differently. Defaults to combatAuras.
--   auraEvents     when UNIT_AURA is sent as a unit's effects change: true
--                  (default) always, with unreadable arguments while details
--                  are hidden; "calm" only while they are not hidden; false
--                  never.
--   auraTokens     set of the kinds of unit token UNIT_AURA is sent for
--                  ("player", "target", "softenemy", "plate"). Default: all.
--   auraPayload    what UNIT_AURA carries as its details while they are
--                  hidden: "lists" (default) what build 71139 was seen to
--                  send: an ordinary table in which each of the three lists
--                  (added, updated, removed) is there when it has something
--                  in it and reads as a secret value, and is missing
--                  otherwise; while nothing is hidden the lists are there
--                  too, readable. "sealed" (what the 12.1.5 documentation
--                  says) a table whose every field reads as a secret value,
--                  "secret" one secret value, "none" nothing, "forbidden" a
--                  table that may not be indexed at all, "open" a table an
--                  addon can read, with a secret field or two inside and a
--                  list both of effects added and of effects renewed, "full"
--                  a readable table that only says everything may have
--                  changed. Only "lists" tells one kind of change from
--                  another. Where a scenario does not choose, the global
--                  DEFAULT_AURA_PAYLOAD is used when it is set: the runner
--                  sets it to play every scenario both ways.
--   handover       "same": UNIT_AURA is also sent for a token in the frame it
--                  is handed to another unit; "late": a frame after that.
--   noSelfBuffAPI  true: C_Spell.IsSelfBuff does not exist.
--   combatIdentity true (default): NPC GUIDs stay readable in combat.
--                  false: an NPC's GUID, its name and its creature number
--                  are secret values in combat. "names": its GUID and its
--                  creature number are, and its name stays readable. "ids":
--                  only its GUID is, and its creature number and its name
--                  stay readable.
--   secretFlags    true: UnitExists, UnitCanAttack and friends answer with
--                  secret booleans in combat.
--   threat         what the client answers when asked whether you, your
--                  pet or someone in your party is on an enemy's list of
--                  foes (UnitThreatSituation): by default plainly, a number
--                  for "yes" and nil for "no", as the 12.1.5 documentation
--                  has it for such a pair of units. "secret": a secret
--                  value for every "yes". "never": nil whoever is asked
--                  about, as on a client that keeps no such lists. "hidden":
--                  a secret value whatever the answer. "group": that, for
--                  everyone but you. (world.options.threat may be set in
--                  the middle of a scenario.)
--   compare        "secret": whether two unit tokens mean the same unit
--                  (UnitIsUnit) is answered with a secret boolean when one
--                  of them is a compound one, like "nameplate1target", as
--                  the 12.1.5 documentation has it for a map on which
--                  addons are restricted.
--   raid           true: you are in a raid, not a party. world:addPartyMember
--                  then gives out the names raid2, raid3, ... and raid1 is you.
--   groupFlags     "secret": whether someone in your group is in combat, and
--                  whether the client shows them to you, are answered with
--                  secret booleans at all times. "combat": only the first of
--                  the two is. Default: plainly, as the 12.1.5 documentation
--                  has it.
--   noVisible      true: UnitIsVisible does not exist. What is left for telling
--                  how near a group member is, is UnitInRange, which answers
--                  with secret values while details are hidden.
--   groupCasts     what the client sends when someone in your group casts a
--                  spell. Default: UNIT_SPELLCAST_SUCCEEDED under each of their
--                  unit tokens, with the spell readable at all times. "secret":
--                  the spell and the cast are secret values while details are
--                  hidden (which is what the 12.1.5 documentation allows for).
--                  "sealed": they are secret at all times. "none": nothing is
--                  sent for anyone but you.
--   combatWords    what the client says an attack or a spell did to a unit
--                  (UNIT_COMBAT, see world:said). Default: the game's word for
--                  it ("IMMUNE", "MISS" and so on) under each of the unit's
--                  tokens, readable at all times, with only the amount a
--                  secret value while details are hidden (which is what the
--                  12.1.5 documentation says). "secret": the word is a secret
--                  value too while details are hidden. "none": nothing is
--                  sent. For a client that does not know the event at all,
--                  name UNIT_COMBAT in unknownEvents.
--   plates         false: the game starts with enemy nameplates switched off
--                  (see world:setPlates).
--   platesLocked   true: the game refuses an addon's change of that setting
--                  at all times. In a fight it always does, unless
--                  platesSecure is false: then the game says the setting is
--                  not a secure one, and takes the change in a fight too.
--   platesKey      the key that shows and hides enemy nameplates. Default
--                  "V"; false for none.
--   noCVars        true: the game has no functions for reading or changing
--                  its settings. noCVarInfo: only the one that tells what
--                  kind of setting one is, is missing. onlyCCVar: only the
--                  C_CVar ones exist. cvars = "secret": reading a setting
--                  gives a secret value.
--   settingEvents  false: CVAR_UPDATE is not sent when a setting changes.
--                  "secret": it is sent with the setting's name unreadable.
--   noCreatureID   true: UnitCreatureID does not exist.
--   creatureTypes  what the client says of the sort of creature a unit is
--                  (UnitCreatureType: a word for it and the game's number for
--                  it; a totem is "Totem", 11, see world:addMob). Default: both
--                  plainly, and both as secret values where a creature's
--                  number is one (see combatIdentity). "words": the word
--                  only, as older clients do. "secret": secret values at all
--                  times. "calm": secret values while details are hidden,
--                  whatever is told of a creature's number then. "none": the
--                  function does not exist.
--   totemWord      the game's word for a totem in the player's language
--                  (default "Totem"), which C_CreatureInfo.GetCreatureTypeInfo
--                  gives as well; noCreatureInfo = true: C_CreatureInfo does
--                  not exist.
--   sortWords      the game's words for other sorts of creature in the
--                  player's language, by the game's number for each
--                  ({ [1] = "Wildtier" }): English where none is given.
--   noApplications true: an aura does not say how many times over it is on
--                  the unit.
--   maxStacks      how the client answers when asked how many times over a
--                  spell's effect can stack. Default: plainly at all times.
--                  "secret": with a secret value while details are hidden
--                  (which is what the 12.1.5 documentation allows for).
--                  "none": the call does not exist. "words": it answers
--                  with the number written out as text.
--   refreshReplaces true: renewing an effect puts a new one in its place, and
--                  the one report of it shows an effect going and one coming.
--                  "twice": two reports of one moment, the old effect going
--                  and then the new one coming. "new first": the same two the
--                  other way round.
--   othersHidden   true: only the effects you applied yourself can be listed
--                  or asked after by name. Asking for everyone's is refused.
--   noSource       true: an aura does not say which unit put it there. By
--                  default it names you for one of yours, and the party or
--                  raid name of the group member whose cast left it.
--   byName         set of aura names the client still shows by name in combat.
--   alwaysSecret   set of aura names whose details are secret at all times.
--   noCSecrets     true: C_Secrets does not exist.
--   statNotices    whether the client sends UNIT_ATTACK_SPEED, UNIT_ATTACK_POWER
--                  and UNIT_RESISTANCES when an effect changes a unit's attack
--                  speed, attack power or armor (an effect with `stat`).
--                  Default: never. "plain": it does, and the values can be
--                  read at all times. "secret": it does, and in a fight the
--                  values are secret, as C_Secrets.ShouldUnitStatsBeSecret
--                  then says.
--   statFirst      true: such a notice comes before the change report of the
--                  same moment, not after it.
--   auraDisplay    the game's own aura display (AuraContainer, 12.1). Default:
--                  the client has none, and CreateFrame refuses the frame type.
--                  "works": its slots show by spell id, as the game's do, and
--                  are closed to addon code while effects are secret.
--                  "blind": it takes the slots, and never matches a spell id.
--   displayDeaf    true: told to look again (UpdateAllAuras), the game's display
--                  does not, and goes on showing the unit it read last.
--                  "refuses": it does not take the call at all.
--   stuckMouse     true: a slot of the game's display stays in the mouse's way
--                  whatever it is told (EnableMouse is taken and changes
--                  nothing).
--   displayLag     seconds the game's display takes to show a change. Default:
--                  it shows it in the next frame.
--   noQuietTemplates true: the client has neither DisableUntrustedScriptsTemplate
--                  nor DisableUntrustedLayoutScriptsTemplate.
--   collapse       nil: a hidden region told to give up its room has none.
--                  "none": regions have no SetCollapsesLayout. "ignored": the
--                  call is taken and changes nothing.
--   noAddedNames   true: a report of an effect added names no effect, even out
--                  of a fight: its list holds a bare entry. "ids": it holds
--                  the effect's entry with everything but its name.
--   closedSlotArt  true: art an addon put on an aura frame cannot be changed
--                  while effects are secret, like the aura frame itself.
--   deafToIds      true: a slot of the game's display takes no new spell ids
--                  once it is made (SetAuraSlotCandidateFilters is refused).
--   noAuraAPI      true: C_UnitAuras does not exist.
--   macroStyle     "index" (default) GetActionInfo gives the macro index,
--                  "spell" it gives the macro's spell id with subType "spell".
--   noTemplates    true: CreateFrame knows none of the game's own templates.
--                  A set of template names: it does not know those.
--   noEditBox      true: CreateFrame makes no edit box, so there is nowhere to
--                  type in a panel.
--   brokenTemplates template name -> what is wrong with it. True: its methods
--                  fail (the slider's Init). Or, by template:
--                    slider      "stuck" does not move when sent somewhere,
--                                "hollow" has no slider inside, "no notice" cannot
--                                be asked to tell of a move its own way, "no hook"
--                                cannot have its script hooked, "mute" neither
--                    tick box    "forgets" does not keep its tick, "huge" is far
--                                larger than a tick box
--                    button      "wordless" does not keep its words, "late"
--                                is made without complaint and fails when it is
--                                given something to do on a click
--   missingFonts   set of font objects this client does not have.
--   fontWidth      how many times wider than usual every letter is drawn (1).
--   noTextScale    true: labels have no SetTextScale.
--   missingTextures set of textures (paths or file ids) that do not exist.
--   quietTextures  true: Texture:SetTexture does not say whether it worked.
--   noAtlas        true: textures have no SetAtlas.
--   missingAtlases set of named pieces of art this client does not have.
--   noAtlasQuery   true: C_Texture does not exist, so art cannot be asked after.
--   settingsPage   { width, height } of the page the Options window gives an
--                  addon's panel. Default 665 by 601.
--   noLines        true: frames have no CreateLine.
--   noSounds       true: PlaySound and SOUNDKIT do not exist.
--   noSpellTexture true: C_Spell.GetSpellTexture does not exist.
--   noActionTexture true: GetActionTexture does not exist.
--   usableAPI      how the client says whether an action can be used: nil for
--                  C_ActionBar.IsUsableAction and IsActionInRange, "globals" for
--                  the old plain functions that answer 1 and nil, "secret" when
--                  the answers are secret values, "reason secret" when only the
--                  reason (short of rage or not) is, "none" when there is no such
--                  call, "no unit" when the range call fails if told whose range,
--                  "combat secret" when the answers are secret only in a fight.
--   spellAPI       how it answers the same about a spell (C_Spell.IsSpellUsable
--                  and IsSpellInRange). Nil: as usableAPI has it for an action,
--                  and not at all on a "globals" client. "plain": openly, whatever
--                  usableAPI says. "none": no such calls. "strange": every spell
--                  "cannot be used", as for a spell the client does not know.
--   buttonLook     how an action button shows it. Nil: as the game's own bars do,
--                  the picture white, blue (short of rage) or grey, and the key's
--                  name red out of reach. "none": nothing an addon can read.
--                  "secret": the colours come back secret. "dim": every picture
--                  is drawn grey whatever the skill. "red icon": out of reach
--                  turns the picture red, as some bar addons have it.
--   interact       how the client answers whether a unit stands near enough
--                  to trade with (CheckInteractDistance). Nil: 1 for one
--                  within 8 yards and nothing at all for anyone else, and
--                  in a fight only of a unit you can attack: asked of
--                  anyone else there it refuses, which is an event that
--                  names the addon (ADDON_ACTION_BLOCKED) and no answer.
--                  "none": there is no such call. "blocked": in a fight it
--                  refuses whoever is asked about. "secret": in a fight the
--                  answer is a secret value. "flat": nothing, whoever is
--                  asked about, as on a client that quietly keeps the
--                  answer to itself. "target": that, of everyone but your
--                  target. "true": true and false in place of 1 and
--                  nothing. (world.options.interact may be set in the
--                  middle of a scenario.) A unit whose distance a scenario
--                  never said stands next to you; `girth` on a unit is how
--                  many yards further off its middle is than its side,
--                  which is what this question goes by.
--   spellData      the game's own data the addon is given (ns.SpellData, from
--                  Data.lua): spell id -> code. Nil: none, so that made-up
--                  skills with real ids are judged as before. "real": the
--                  addon's own Data.lua as it is.

local Mock = {}

local REPO = REPO_ROOT or "."

local function Shallow(tbl)
    local copy = {}
    for key, value in pairs(tbl) do
        copy[key] = value
    end
    return copy
end

function Mock.new(options)
    options = options or {}
    if options.secrets == nil then
        options.secrets = true
    end
    options.combatAuras = options.combatAuras or "none"
    if options.auraEvents == nil then
        options.auraEvents = true
    end
    if options.combatIdentity == nil then
        options.combatIdentity = true
    end
    options.byName = options.byName or {}

    local world = {
        options = options,
        clock = 1000,
        combat = false,
        output = {},
        frames = {},
        tokens = {}, -- unit token -> mob
        mobs = {},
        spells = {}, -- id -> { name, description, harmful, helpful, passive, override, range, effect }
        actions = {}, -- slot -> { kind = "spell" | "macro", id = n }
        macros = {}, -- macro index -> spell id
        effects = {}, -- delayed aura applications
        nextAura = 100,
        nextMob = 1,
        nextKind = 1,
        kinds = {}, -- creature name -> the game's number for that kind of creature
        nextMember = 1,
        nextCast = 1,
        errors = {},
    }

    ----------------------------------------------------------------------------
    -- Secret values
    ----------------------------------------------------------------------------

    local secretValues = setmetatable({}, { __mode = "k" })
    local sealedTables = setmetatable({}, { __mode = "k" })
    local forbiddenTables = setmetatable({}, { __mode = "k" })

    local function Forbidden(what)
        return function()
            error("attempt to " .. what .. " a secret value", 2)
        end
    end

    local function Secret(value)
        local proxy = newproxy(true)
        local meta = getmetatable(proxy)
        meta.__index = Forbidden("index")
        meta.__newindex = Forbidden("index")
        meta.__call = Forbidden("call")
        meta.__len = Forbidden("take the length of")
        meta.__concat = Forbidden("concatenate")
        meta.__tostring = Forbidden("convert")
        meta.__add = Forbidden("perform arithmetic on")
        meta.__sub = meta.__add
        meta.__mul = meta.__add
        meta.__div = meta.__add
        meta.__mod = meta.__add
        meta.__pow = meta.__add
        meta.__unm = meta.__add
        meta.__lt = Forbidden("compare")
        meta.__le = meta.__lt
        secretValues[proxy] = { value = value }
        return proxy
    end

    world.Secret = Secret

    --- A table flagged so that reading any field of it gives a secret value.
    local function Sealed(fields)
        local tbl = setmetatable({}, {
            __index = function(_, key)
                return Secret(fields[key])
            end,
            __newindex = function()
                error("attempt to write to a secret table", 2)
            end,
        })
        sealedTables[tbl] = true
        return tbl
    end

    --- A table an addon may not look into at all.
    local function Locked()
        local tbl = setmetatable({}, {
            __index = function()
                world.lockedTouched = (world.lockedTouched or 0) + 1
                error("attempt to index a forbidden table", 2)
            end,
            __newindex = function()
                error("attempt to index a forbidden table", 2)
            end,
        })
        forbiddenTables[tbl] = true
        return tbl
    end
    world.Sealed, world.Locked = Sealed, Locked

    local function AurasHidden()
        return options.secrets and world.combat
    end

    local function IdentityHidden(mob)
        return options.secrets and world.combat and options.combatIdentity ~= true and mob.npc
    end

    local function NameHidden(mob)
        return options.secrets and world.combat and not options.combatIdentity and mob.npc
    end

    local function FlagsHidden(unit)
        return options.secrets and world.combat and options.secretFlags and unit ~= "player"
    end

    ----------------------------------------------------------------------------
    -- The sandbox the addon runs in
    ----------------------------------------------------------------------------

    local env = {
        pairs = pairs, ipairs = ipairs, next = next, type = type, select = select,
        tostring = tostring, tonumber = tonumber, pcall = pcall, error = error,
        unpack = unpack, setmetatable = setmetatable, getmetatable = getmetatable,
        rawget = rawget, rawset = rawset, assert = assert,
        string = string, table = table, math = math,
    }
    env._G = env
    world.env = env

    function env.print(...)
        local parts = {}
        for i = 1, select("#", ...) do
            parts[i] = tostring((select(i, ...)))
        end
        world.output[#world.output + 1] = table.concat(parts, " ")
    end

    if options.secrets then
        function env.issecretvalue(value)
            return secretValues[value] ~= nil
        end

        function env.issecrettable(value)
            return sealedTables[value] == true
        end

        function env.canaccesstable(value)
            return forbiddenTables[value] == nil
        end
    end

    function env.GetTime()
        return world.clock
    end

    function env.GetBuildInfo()
        return options.clientVersion or "1.60.1", options.clientBuild or "70888", "Nov 11 2026", 16001
    end

    function env.date()
        return "2026-11-26 20:15:00"
    end

    function env.InCombatLockdown()
        return world.combat
    end

    ----------------------------------------------------------------------------
    -- The game's own settings
    ----------------------------------------------------------------------------

    -- Console variables, of which the addon cares for one: whether enemy
    -- nameplates are shown. The game calls it secure: an addon's change is
    -- refused in a fight (and the player is shown an error, which is counted
    -- in world.platesBlocked so that a scenario can hold the addon to never
    -- trying).
    world.cvars = { nameplateShowEnemies = options.plates == false and "0" or "1" }
    world.platesBlocked = 0
    world.platesAsked = 0 -- how often an addon asked for that setting to be changed, out of a fight

    if not options.noCVars then
        local function Get(name)
            if type(name) ~= "string" then
                error("GetCVar: bad name", 2)
            end
            local value = world.cvars[name]
            if options.cvars == "secret" and value ~= nil then
                return Secret(value)
            end
            return value
        end

        local function Set(name, value)
            if type(name) ~= "string" or world.cvars[name] == nil then
                return false
            end
            if world.combat and options.platesSecure ~= false then
                world.platesBlocked = world.platesBlocked + 1
                return nil
            end
            world.platesAsked = world.platesAsked + 1
            if options.platesLocked then
                return false
            end
            world:setPlates(tostring(value) == "1")
            return true
        end

        env.C_CVar = { GetCVar = Get, SetCVar = Set }
        if not options.noCVarInfo then
            function env.C_CVar.GetCVarInfo(name)
                local value = world.cvars[name]
                if value == nil then
                    return nil
                end
                -- value, default, kept for the account, kept for the character, locked, secure, read-only
                return value, "1", false, true, false, options.platesSecure ~= false, false
            end
        end
        if not options.onlyCCVar then
            env.GetCVar, env.SetCVar = Get, Set
        end
    end

    --- The key an action is bound to. The one that shows and hides enemy
    --- nameplates is V unless options.platesKey names another, or false for
    --- none.
    function env.GetBindingKey(action)
        if action == "NAMEPLATES" and options.platesKey ~= false then
            return options.platesKey or "V"
        end
        return nil
    end

    --- Whether you are in a dungeon or the like, and which kind: see
    --- world:enterInstance.
    function env.IsInInstance()
        local kind = world.instance or "none"
        return kind ~= "none", kind
    end

    ----------------------------------------------------------------------------
    -- Units
    ----------------------------------------------------------------------------

    local function Resolve(unit)
        if type(unit) ~= "string" then
            error("bad unit token", 3)
        end
        if unit == "player" then
            return world.player
        end
        local direct = world.tokens[unit]
        if direct then
            return direct
        end
        -- "party2target": whoever that unit has targeted.
        local owner = unit:match("^(.+)target$")
        if owner then
            if owner == "player" then
                return world.tokens.target
            end
            local mob = world.tokens[owner]
            return mob and mob.target or nil
        end
        return nil
    end

    world.player = { guid = "Player-1-0001", name = "Tester", hostile = false, auras = {} }
    if options.raid then
        world.tokens.raid1 = world.player -- in a raid you have a raid name of your own
    end

    local function Answer(value, unit)
        if FlagsHidden(unit) then
            return Secret(value)
        end
        return value
    end

    function env.UnitExists(unit)
        return Answer(Resolve(unit) ~= nil, unit)
    end

    function env.UnitGUID(unit)
        local mob = Resolve(unit)
        if not mob then
            return nil
        end
        if IdentityHidden(mob) then
            return Secret(mob.guid)
        end
        return mob.guid
    end

    function env.UnitName(unit)
        local mob = Resolve(unit)
        if not mob then
            return nil
        end
        if NameHidden(mob) then
            return Secret(mob.name)
        end
        return mob.name
    end

    if not options.noCreatureID then
        --- The game's number for the kind of creature a unit is. A player has none.
        function env.UnitCreatureID(unit)
            local mob = Resolve(unit)
            if not mob or not mob.npc then
                return nil
            end
            if IdentityHidden(mob) and options.combatIdentity ~= "ids" then
                return Secret(mob.kind)
            end
            return mob.kind
        end
    end

    -- The sorts of creature the game knows, by its number for each.
    local SORTS = {
        "Beast", "Dragonkin", "Demon", "Elemental", "Giant", "Undead", "Humanoid", "Critter", "Mechanical",
        "Not specified", options.totemWord or "Totem",
    }
    local TOTEM_SORT = 11
    if type(options.sortWords) == "table" then
        for number, word in pairs(options.sortWords) do
            SORTS[number] = word
        end
    end

    --- The game's number for the sort of creature a mob is. A totem is one
    --- sort, a player is a humanoid, and any other creature is a beast
    --- unless the mob says otherwise (sort = the number).
    function world.sortOf(mob)
        return mob.sort or (mob.totem and TOTEM_SORT) or (mob.npc and 1) or 7
    end

    if options.creatureTypes ~= "none" then
        --- What sort of creature a unit is: the game's word for it and its
        --- number.
        function env.UnitCreatureType(unit)
            local mob = Resolve(unit)
            if not mob then
                return nil
            end
            local sort = world.sortOf(mob)
            local word, number = SORTS[sort], sort
            if options.creatureTypes == "words" then
                number = nil
            end
            world.sortsAsked = (world.sortsAsked or 0) + 1
            if options.creatureTypes == "secret" or (options.creatureTypes == "calm" and AurasHidden())
                or (mob.npc and IdentityHidden(mob) and options.combatIdentity ~= "ids") then
                return Secret(word), number and Secret(number) or nil
            end
            return word, number
        end
    end

    if not options.noCreatureInfo then
        env.C_CreatureInfo = {
            GetCreatureTypeInfo = function(sort)
                world.sortWordsAsked = (world.sortWordsAsked or 0) + 1
                return SORTS[sort] and { id = sort, name = SORTS[sort] } or nil
            end,
        }
    end

    function env.UnitIsPlayer(unit)
        local mob = Resolve(unit)
        return Answer(mob ~= nil and not mob.npc, unit)
    end

    function env.UnitCanAttack(_, unit)
        local mob = Resolve(unit)
        return Answer(mob ~= nil and mob.hostile == true, unit)
    end

    -- Whether a unit stands near enough to look over (1), to trade with (2),
    -- to duel (3) or to follow (4): so many yards. See `interact` above.
    local INTERACT = { 28, 8, 7, 28, 7 }
    if options.interact ~= "none" then
        function env.CheckInteractDistance(unit, index)
            if type(unit) ~= "string" or not INTERACT[index] then
                error("CheckInteractDistance: bad argument", 2)
            end
            local asked = world.nearAsked
            if not asked then
                asked = {}
                world.nearAsked = asked
            end
            asked[unit] = (asked[unit] or 0) + 1
            local mob = Resolve(unit)
            local mode = world.options.interact
            if world.combat and (mode == "blocked" or not (mob and mob.hostile == true)) then
                world.nearRefused = (world.nearRefused or 0) + 1
                world:fire("ADDON_ACTION_BLOCKED", "StatusEfficiency", "CheckInteractDistance()")
                return nil
            end
            if mode == "flat" or (mode == "target" and mob ~= world.tokens.target) then
                return nil
            end
            local near = mob ~= nil and (mob.distance or 0) + (mob.girth or 0) <= INTERACT[index]
            if mode == "secret" and world.combat then
                return Secret(near and 1 or nil)
            end
            if mode == "true" then
                return near
            end
            return near and 1 or nil
        end
    end

    -- A unit's attack speed, attack power and armor, with what its effects
    -- do to them: each effect with `stat` "speed" makes its attacks a tenth
    -- slower, one with "power" takes 86 from its attack power, one with
    -- "armor" 180 from its armor for each time over it is there.
    local function StatsHidden()
        return options.statNotices == "secret" and world.combat
    end

    function world:statValue(mob, what)
        local value = (what == "speed" and (mob.attackSpeed or 2)) or (what == "power" and (mob.attackPower or 100))
            or (mob.armor or 1000)
        for _, aura in ipairs(mob.auras) do
            if aura.stat == what then
                if what == "speed" then
                    value = value * 1.1
                elseif what == "power" then
                    value = value - 86
                else
                    value = value - 180 * (aura.stacks or 1)
                end
            end
        end
        return value
    end

    local function Stat(value)
        if StatsHidden() then
            return Secret(value)
        end
        return value
    end

    function env.UnitAttackSpeed(unit)
        local mob = Resolve(unit)
        if not mob then
            return 0
        end
        return Stat(world:statValue(mob, "speed"))
    end

    function env.UnitAttackPower(unit)
        local mob = Resolve(unit)
        if not mob then
            return 0, 0, 0
        end
        local base = mob.attackPower or 100
        return Stat(base), Stat(0), Stat(world:statValue(mob, "power") - base)
    end

    function env.UnitArmor(unit)
        local mob = Resolve(unit)
        if not mob then
            return 0, 0, 0, 0
        end
        local armor = world:statValue(mob, "armor")
        return Stat(mob.armor or 1000), Stat(armor), Stat(armor), Stat(0)
    end

    function env.UnitIsEnemy(_, unit)
        local mob = Resolve(unit)
        return Answer(mob ~= nil and mob.hostile == true, unit)
    end

    function env.UnitIsFriend(_, unit)
        local mob = Resolve(unit)
        return Answer(mob ~= nil and not mob.hostile, unit)
    end

    function env.UnitCanAssist(_, unit)
        local mob = Resolve(unit)
        return Answer(mob ~= nil and not mob.hostile, unit)
    end

    local function Compound(unit)
        return unit ~= "target" and unit:find("target$") ~= nil
    end

    function env.UnitIsUnit(unit, other)
        local mob = Resolve(unit)
        local same = mob ~= nil and mob == Resolve(other)
        if options.compare == "secret" and (Compound(unit) or Compound(other)) then
            return Secret(same)
        end
        return Answer(same, unit)
    end

    function env.UnitReaction(unit)
        local mob = Resolve(unit)
        if not mob then
            return nil
        end
        local reaction = mob.hostile and 2 or 5
        if FlagsHidden(unit) then
            return Secret(reaction)
        end
        return reaction
    end

    function env.UnitIsDeadOrGhost(unit)
        local mob = Resolve(unit)
        return Answer(mob ~= nil and mob.dead == true, unit)
    end

    -- An enemy keeps a list of whom it has a quarrel with. mob.engaged puts
    -- you on it. mob.busy is an enemy in a fight with somebody else: true
    -- for a stranger, or whom it is fighting, someone in your group or your
    -- pet (world.tokens.pet). mob.listless is a creature that keeps no such
    -- list at all.
    function env.UnitThreatSituation(who, unit)
        local mob = Resolve(unit)
        if not mob or mob.listless or options.threat == "never" then
            return nil
        end
        local listed
        if who == "player" then
            listed = mob.engaged == true
        else
            local whom = Resolve(who)
            listed = whom ~= nil and whom ~= world.player and mob.busy == whom
        end
        if options.threat == "hidden" or (options.threat == "group" and who ~= "player") then
            return Secret(listed and 1 or 0)
        end
        if not listed then
            return nil
        end
        if FlagsHidden(unit) or options.threat == "secret" then
            return Secret(1)
        end
        return 1
    end

    -- A player, or a creature a player commands (mob.owned).
    function env.UnitPlayerControlled(unit)
        local mob = Resolve(unit)
        return Answer(mob ~= nil and (not mob.npc or mob.owned == true), unit)
    end

    --- Whether a question about someone in your group is one this client
    --- answers with a secret value.
    local function GroupHidden(mob, what)
        local hidden = options.groupFlags
        return (hidden == "secret" or (hidden ~= nil and hidden == what)) and mob ~= nil and mob.grouped == true
    end

    function env.UnitAffectingCombat(unit)
        local mob = Resolve(unit)
        local fighting = mob ~= nil and (mob.engaged == true or (mob.busy and true) or false)
        if mob == world.player then
            fighting = world.combat == true
        end
        if GroupHidden(mob, "combat") then
            return Secret(fighting)
        end
        return Answer(fighting, unit)
    end

    -- How near someone in your group is. The client shows a unit to you up to
    -- about a hundred yards away, and says so plainly. Its test for a group
    -- member being in range, forty yards, answers with secret values while
    -- details are hidden.
    if not options.noVisible then
        function env.UnitIsVisible(unit)
            local mob = Resolve(unit)
            local visible = mob ~= nil and (mob.distance or 0) <= 100
            if GroupHidden(mob) then
                return Secret(visible)
            end
            return Answer(visible, unit)
        end
    end

    function env.UnitInRange(unit)
        local mob = Resolve(unit)
        -- The second answer says whether the test was made at all. It is not
        -- for someone outside your group, nor for a member marked `unchecked`.
        local grouped = mob ~= nil and mob.grouped == true and not mob.unchecked
        local inRange = grouped and (mob.distance or 0) <= 40
        if GroupHidden(mob) or (options.secrets and world.combat) then
            return Secret(inRange), Secret(grouped)
        end
        return inRange, grouped
    end

    function env.IsInRaid()
        return options.raid == true
    end

    ----------------------------------------------------------------------------
    -- Auras
    ----------------------------------------------------------------------------

    local function Matching(mob, filter)
        local list = {}
        local mine = filter and filter:find("PLAYER", 1, true)
        local harmful = filter and filter:find("HARMFUL", 1, true)
        local helpful = filter and filter:find("HELPFUL", 1, true)
        for i = 1, #mob.auras do
            local aura = mob.auras[i]
            if (not mine or aura.fromPlayer) and (not harmful or aura.harmful) and (not helpful or not aura.harmful) then
                list[#list + 1] = aura
            end
        end
        return list
    end

    local function Public(aura)
        if options.alwaysSecret and options.alwaysSecret[aura.name] then
            return {
                name = Secret(aura.name),
                spellId = Secret(aura.spellId),
                duration = Secret(aura.duration),
                expirationTime = Secret(aura.expirationTime),
                auraInstanceID = aura.auraInstanceID,
                isHarmful = aura.harmful,
                isHelpful = not aura.harmful,
                isFromPlayerOrPlayerPet = aura.fromPlayer,
            }
        end
        local applications = aura.stacks or 0 -- 0 for an effect that does not stack
        if options.noApplications then
            applications = nil
        end
        -- Who put it there, by the first name the game has for them: a party
        -- name before a raid name. Nothing for someone outside your group.
        local source = nil
        if aura.fromPlayer then
            source = "player"
        elseif aura.source and world.tokens[aura.source.token] == aura.source then
            source = aura.source.partyToken or aura.source.token
        end
        if options.noSource then
            source = nil
        end
        return {
            name = aura.name,
            spellId = aura.spellId,
            duration = aura.duration,
            expirationTime = aura.expirationTime,
            auraInstanceID = aura.auraInstanceID,
            isHarmful = aura.harmful,
            isHelpful = not aura.harmful,
            isFromPlayerOrPlayerPet = aura.fromPlayer,
            applications = applications,
            sourceUnit = source,
        }
    end

    if not options.noAuraAPI then
        env.C_UnitAuras = {}

        function env.C_UnitAuras.GetUnitAuraInstanceIDs(unit, filter)
            local mob = Resolve(unit)
            if not mob then
                return nil
            end
            local mode = options.combatAuras
            if options.combatBuffs and filter and filter:find("HELPFUL", 1, true) then
                mode = options.combatBuffs
            end
            if AurasHidden() and mode == "none" then
                error("C_UnitAuras.GetUnitAuraInstanceIDs requires unit aura access", 2)
            end
            world.sampleCalls = (world.sampleCalls or 0) + 1
            if AurasHidden() and mode == "empty" then
                return {} -- no error, no secrets, and no information either
            end
            local ids = {}
            for _, aura in ipairs(Matching(mob, filter)) do
                if AurasHidden() and mode == "count" then
                    ids[#ids + 1] = Secret(aura.auraInstanceID)
                else
                    ids[#ids + 1] = aura.auraInstanceID
                end
            end
            return ids
        end

        function env.C_UnitAuras.GetUnitAuras(unit, filter)
            local mob = Resolve(unit)
            if not mob then
                return nil
            end
            if AurasHidden() then
                error("C_UnitAuras.GetUnitAuras requires unit aura access", 2)
            end
            local list = {}
            for _, aura in ipairs(Matching(mob, filter)) do
                list[#list + 1] = Public(aura)
            end
            return list
        end

        function env.C_UnitAuras.GetAuraDataByIndex(unit, index, filter)
            local mob = Resolve(unit)
            if not mob then
                return nil
            end
            if AurasHidden() then
                error("C_UnitAuras.GetAuraDataByIndex requires unit aura access", 2)
            end
            if options.othersHidden and not (filter and filter:find("PLAYER", 1, true)) then
                error("C_UnitAuras.GetAuraDataByIndex: other players' auras are not available", 2)
            end
            local aura = Matching(mob, filter)[index]
            return aura and Public(aura) or nil
        end

        function env.C_UnitAuras.GetAuraDataBySpellName(unit, name, filter)
            local mob = Resolve(unit)
            if not mob then
                return nil
            end
            if AurasHidden() and not options.byName[name] then
                return nil -- hidden auras simply are not found
            end
            if options.alwaysSecret and options.alwaysSecret[name] then
                return nil
            end
            if options.othersHidden and not (filter and filter:find("PLAYER", 1, true)) then
                error("C_UnitAuras.GetAuraDataBySpellName: other players' auras are not available", 2)
            end
            for _, aura in ipairs(Matching(mob, filter)) do
                if aura.name == name then
                    return Public(aura)
                end
            end
            return nil
        end
    end

    if options.secrets and not options.noCSecrets then
        env.C_Secrets = {
            ShouldAurasBeSecret = function()
                return world.combat
            end,
        }
    end

    ----------------------------------------------------------------------------
    -- Nameplates
    ----------------------------------------------------------------------------

    local plateFrames = {}

    --- The frame the game shows for a nameplate.
    local function PlateFrame(token)
        return { unitToken = token }
    end

    env.C_NamePlate = {
        GetNamePlateForUnit = function(unit)
            local mob = Resolve(unit)
            if not mob or not mob.plate then
                return nil
            end
            return plateFrames[mob.plate]
        end,
    }

    ----------------------------------------------------------------------------
    -- Spells and action slots
    ----------------------------------------------------------------------------

    local function FindSpell(spell)
        if type(spell) == "number" then
            return world.spells[spell]
        elseif type(spell) == "string" then
            for _, data in pairs(world.spells) do
                if data.name:lower() == spell:lower() then
                    return data
                end
            end
        end
        return nil
    end

    env.C_Spell = {
        GetSpellName = function(spell)
            local data = FindSpell(spell)
            if not data or data.unloaded then
                return nil
            end
            return data.name
        end,
        GetSpellInfo = function(spell)
            local data = FindSpell(spell)
            if not data or data.unloaded then
                return nil
            end
            return { name = data.name, spellID = data.id, iconID = 1, castTime = 0, minRange = data.minRange or 0,
                maxRange = data.range or 0 }
        end,
        GetSpellDescription = function(spell)
            local data = FindSpell(spell)
            if not data then
                return nil
            end
            if data.textPending and data.textPending > 0 then
                data.textPending = data.textPending - 1
                return ""
            end
            return data.description or ""
        end,
        IsSpellHarmful = function(spell)
            local data = FindSpell(spell)
            return data ~= nil and data.harmful == true
        end,
        IsSpellHelpful = function(spell)
            local data = FindSpell(spell)
            return data ~= nil and data.helpful == true
        end,
        IsSpellPassive = function(spell)
            local data = FindSpell(spell)
            return data ~= nil and data.passive == true
        end,
        IsSelfBuff = not options.noSelfBuffAPI and function(spell)
            local data = FindSpell(spell)
            return data ~= nil and data.selfOnly == true
        end or nil,
        -- How many times over the spell's effect can be on one unit, from the
        -- spell's own data (`cumulative` of world:addSpell): 0 for a spell
        -- that says nothing of it, which is every spell that does not ask
        -- for more.
        GetSpellMaxCumulativeAuraApplications = options.maxStacks ~= "none" and function(spell)
            local data = FindSpell(spell)
            world.maxStackCalls = (world.maxStackCalls or 0) + 1
            local most = data and data.cumulative or 0
            if options.maxStacks == "secret" and AurasHidden() then
                return Secret(most)
            elseif options.maxStacks == "words" then
                return tostring(most)
            end
            return most
        end or nil,
        RequestLoadSpellData = function(spell)
            local data = FindSpell(spell)
            if data then
                data.unloaded = nil
            end
        end,
        GetOverrideSpell = function(spell)
            local data = FindSpell(spell)
            return data and data.override or spell
        end,
        GetSpellTexture = not options.noSpellTexture and function(spell)
            local data = FindSpell(spell)
            if not data or data.unloaded then
                return nil
            end
            return data.icon or (130000 + data.id)
        end or nil,
    }

    if env.C_Secrets then
        function env.C_Secrets.ShouldUnitStatsBeSecret()
            return StatsHidden() and true or false
        end

        function env.C_Secrets.GetSpellAuraSecrecy(spell)
            local data = FindSpell(spell)
            local name = data and ((data.effect and data.effect.name) or data.name)
            if name and options.alwaysSecret and options.alwaysSecret[name] then
                return 1
            end
            if name and options.byName[name] then
                return 0
            end
            return 2
        end
    end

    function env.GetActionInfo(slot)
        local action = world.actions[slot]
        if not action then
            return nil
        end
        if action.kind == "macro" then
            if options.macroStyle == "spell" then
                return "macro", world.macros[action.id], "spell"
            end
            return "macro", action.id, nil
        end
        return action.kind, action.id, action.subType or "spell"
    end

    --- The picture an action slot shows: that of the spell it casts.
    if not options.noActionTexture then
        function env.GetActionTexture(slot)
            local action = world.actions[slot]
            local id = action and (action.kind == "macro" and world.macros[slot] or action.id)
            local data = id and world.spells[id]
            if not data then
                return nil
            end
            return data.icon or (130000 + data.id)
        end
    end

    function env.GetMacroSpell(index)
        return world.macros[index]
    end

    env.C_ActionBar = {
        GetSpell = function(slot)
            local action = world.actions[slot]
            if action and action.kind == "spell" then
                return action.id
            end
            return nil
        end,
    }

    -- Whether an action can be used right now, and whether its target is in
    -- reach. Tests set `unusable`, `lacking` and `inRange` on world.actions[slot]
    -- through world:setUsable and world:setRange, which tell the spell in the
    -- slot the same, so that the action bar, the spell and the look of the
    -- button agree as they do in the game.

    --- Whether a spell reaches someone, going by how far off they stand
    --- (mob.distance, in yards). A spell with a range reaches from its
    --- shortest (data.minRange) to its longest (data.range); one marked
    --- `melee` has no range of its own and reaches five yards. Any other
    --- spell hits where you stand, and range does not come into it: nil. Nil
    --- as well for someone whose distance was never said.
    local function ByDistance(data, mob)
        local far = mob and mob.distance
        if not data or type(far) ~= "number" then
            return nil
        end
        local least, most = data.minRange or 0, data.range or 0
        if most <= 0 then
            if not data.melee then
                return nil
            end
            most = 5
        end
        return far >= least and far <= most
    end

    --- The reach of an action or a spell to a unit: `inRange` to your target,
    --- `rangeTo[unit]` to anyone else, as world:setRange said. Where a test
    --- said nothing of the kind, it follows from how far off the unit stands
    --- (see ByDistance), with `data` the spell it is about. Nil when there is
    --- nothing to judge it on.
    local function Reach(subject, unit, data)
        if unit ~= nil and type(unit) ~= "string" then
            error("bad unit", 3)
        end
        if unit ~= nil and unit ~= "target" then
            local mob = world.tokens[unit]
            if mob == nil then
                return nil
            end
            if mob ~= world.tokens.target then
                local to = subject.rangeTo
                local said = to and to[unit]
                if said == nil then
                    said = ByDistance(data, mob)
                end
                return said
            end
        end
        if subject.inRange == nil then
            return ByDistance(data, world.tokens.target)
        end
        return subject.inRange
    end

    --- How openly the client answers right now.
    local function Candour(mode)
        if mode == "combat secret" then
            return world.combat and "secret" or nil
        end
        return mode
    end

    local function IsUsableAction(slot)
        if type(slot) ~= "number" then
            error("IsUsableAction: bad slot", 2)
        end
        world.usableAsked = (world.usableAsked or 0) + 1
        local action = world.actions[slot]
        if not action then
            return false, false
        end
        local mode = Candour(options.usableAPI)
        if mode == "secret" then
            return Secret(not action.unusable), Secret(action.lacking == true)
        end
        if mode == "reason secret" then
            -- Says whether, and keeps to itself whether rage is what is missing.
            return not action.unusable, Secret(action.lacking == true)
        end
        return not action.unusable, action.lacking == true
    end
    local function IsActionInRange(slot, unit)
        if type(slot) ~= "number" then
            error("IsActionInRange: bad slot", 2)
        end
        if unit ~= nil and options.usableAPI == "no unit" then
            error("IsActionInRange: takes a slot and nothing else", 2)
        end
        local asked = world.rangeAsked
        if not asked then
            asked = {}
            world.rangeAsked = asked
        end
        asked[unit or "nobody named"] = (asked[unit or "nobody named"] or 0) + 1
        local action = world.actions[slot]
        local inRange = nil
        if action then
            inRange = Reach(action, unit, world.spells[action.kind == "macro" and world.macros[action.id] or action.id])
        end
        if inRange == nil then
            return nil -- no target, or range does not come into it
        end
        if Candour(options.usableAPI) == "secret" then
            return Secret(inRange)
        end
        return inRange
    end
    if options.usableAPI == "globals" then
        -- An older client: plain functions that answer 1 and nil, or 1 and 0.
        function env.IsUsableAction(slot)
            local usable, lacking = IsUsableAction(slot)
            return usable and 1 or nil, lacking and 1 or nil
        end
        function env.IsActionInRange(slot)
            local inRange = IsActionInRange(slot)
            if inRange == nil then
                return nil
            end
            return inRange and 1 or 0
        end
    elseif options.usableAPI ~= "none" then
        env.C_ActionBar.IsUsableAction = IsUsableAction
        env.C_ActionBar.IsActionInRange = IsActionInRange
    end

    -- The same two questions about a spell instead of an action.
    local spellMode = options.spellAPI
    if spellMode == nil then
        spellMode = options.usableAPI
        if spellMode == "globals" then
            spellMode = "none" -- so old a client has no such calls about a spell
        elseif spellMode == "no unit" then
            spellMode = nil
        end
    elseif spellMode == "plain" then
        spellMode = nil
    end
    if spellMode ~= "none" then
        function env.C_Spell.IsSpellUsable(spell)
            world.spellAsked = (world.spellAsked or 0) + 1
            local data = FindSpell(spell)
            if not data or data.strange or spellMode == "strange" then
                return false, false -- `strange` marks one spell the client does not know by this number
            end
            local usable, lacking = not data.unusable, data.lacking == true
            local mode = Candour(spellMode)
            if mode == "secret" then
                return Secret(usable), Secret(lacking)
            end
            if mode == "reason secret" then
                return usable, Secret(lacking)
            end
            return usable, lacking
        end
        function env.C_Spell.IsSpellInRange(spell, unit)
            local data = FindSpell(spell)
            local inRange = nil
            if data and not data.strange and spellMode ~= "strange" then
                inRange = Reach(data, unit, data)
            end
            if inRange == nil then
                return nil
            end
            if Candour(spellMode) == "secret" then
                return Secret(inRange)
            end
            return inRange
        end
    end

    -- How the game's own bars paint a button. Read off the world each time it
    -- is looked at, as the game repaints its buttons the moment a thing changes.
    local function IconColour(slot)
        world.lookAsked = (world.lookAsked or 0) + 1
        local action = world.actions[slot]
        if options.buttonLook == "dim" then
            return 0.4, 0.4, 0.4, 1
        end
        if options.buttonLook == "red icon" and action and action.inRange == false then
            return 0.8, 0.1, 0.1, 1
        end
        if not action or (action.unusable and not action.lacking) then
            return 0.4, 0.4, 0.4, 1
        end
        if action.unusable then
            return 0.5, 0.5, 1.0, 1
        end
        return 1, 1, 1, 1
    end
    local function KeyColour(slot)
        local action = world.actions[slot]
        if action and action.inRange == false and options.buttonLook ~= "red icon" then
            return 1.0, 0.1, 0.1, 1
        end
        return 0.6, 0.6, 0.6, 1
    end

    -- Named art. Whether a piece exists can be asked; one that does not shows nothing.
    local function HasAtlas(atlas)
        return not (options.missingAtlases and options.missingAtlases[atlas])
    end
    if not options.noAtlasQuery then
        env.C_Texture = {
            GetAtlasExists = function(atlas)
                if type(atlas) ~= "string" then
                    error("GetAtlasExists: bad atlas", 2)
                end
                return HasAtlas(atlas)
            end,
        }
    end

    env.SlashCmdList = {}

    ----------------------------------------------------------------------------
    -- Frames
    ----------------------------------------------------------------------------

    local KNOWN_EVENTS = {
        ADDON_LOADED = true, PLAYER_LOGIN = true, PLAYER_ENTERING_WORLD = true,
        PLAYER_TARGET_CHANGED = true, PLAYER_SOFT_ENEMY_CHANGED = true,
        PLAYER_REGEN_DISABLED = true, PLAYER_REGEN_ENABLED = true, PLAYER_DEAD = true,
        NAME_PLATE_UNIT_ADDED = true, NAME_PLATE_UNIT_REMOVED = true,
        ACTIONBAR_SLOT_CHANGED = true, ACTIONBAR_PAGE_CHANGED = true,
        UPDATE_BONUS_ACTIONBAR = true, UPDATE_SHAPESHIFT_FORM = true, UPDATE_MACROS = true,
        SPELLS_CHANGED = true, UNIT_AURA = true,
        UNIT_SPELLCAST_SENT = true, UNIT_SPELLCAST_SUCCEEDED = true,
        UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_FAILED = true,
        UNIT_SPELLCAST_FAILED_QUIET = true, UNIT_SPELLCAST_INTERRUPTED = true,
        GROUP_ROSTER_UPDATE = true, UNIT_COMBAT = true,
        CVAR_UPDATE = true, UPDATE_MOUSEOVER_UNIT = true, PLAYER_FOCUS_CHANGED = true, UNIT_TARGET = true,
        FORBIDDEN_NAME_PLATE_UNIT_ADDED = true,
        UNIT_ATTACK_SPEED = true, UNIT_ATTACK_POWER = true, UNIT_RESISTANCES = true,
        ADDON_ACTION_BLOCKED = true, ADDON_ACTION_FORBIDDEN = true,
    }
    if options.unknownEvents then
        for event in pairs(options.unknownEvents) do
            KNOWN_EVENTS[event] = nil
        end
    end

    -- Only methods the real widgets have are defined here, so a call to
    -- something that does not exist fails in the tests as it would in the game.

    -- Font objects, with their height in points.
    local FONTS = {
        GameFontNormal = 12, GameFontNormalLarge = 16, GameFontNormalSmall = 10,
        GameFontHighlight = 12, GameFontHighlightSmall = 10, GameFontHighlightHuge = 20, GameFontHighlightLarge = 16,
        GameFontDisable = 12, GameFontDisableSmall = 10,
    }
    if options.missingFonts then
        for font in pairs(options.missingFonts) do
            FONTS[font] = nil
        end
    end
    for font in pairs(FONTS) do
        env[font] = { fontObject = font }
    end

    local POINTS = {
        TOPLEFT = true, TOP = true, TOPRIGHT = true, LEFT = true, CENTER = true, RIGHT = true,
        BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
    }

    --- Runs a widget's script the way the client does: a failure in it goes to
    --- the error handler, not to whoever caused the script to run.
    local function Run(widget, kind, ...)
        local handler = widget.scripts[kind]
        if not handler then
            return false
        end
        local ok, err = pcall(handler, widget, ...)
        if not ok then
            world.errors[#world.errors + 1] = tostring(err)
        end
        return true
    end

    --- Whether a frame is on screen, for the pretend game itself.
    local function Seen(frame)
        while frame do
            if not rawget(frame, "shown") then
                return false
            end
            frame = rawget(frame, "parent")
        end
        return true
    end

    --- True for a region the game shows and hides by values it keeps secret:
    --- an aura frame of its own display.
    local function Placed(region)
        return rawget(region, "aura") == true
    end

    --- True for a region that may be anchored to such a one: part of the
    --- aura frame itself, or of a frame that runs no script about its place
    --- (see DisableUntrustedLayoutScriptsTemplate below).
    local function Quiet(region)
        local frame = rawget(region, "owner") or region
        return rawget(frame, "aura") == true or rawget(frame, "noLayoutScripts") == true
    end

    local Region = {}
    Region.__index = Region
    function Region:SetPoint(point, ...)
        if type(point) ~= "string" or not POINTS[point] then
            error("SetPoint: bad point", 2)
        end
        local anchor = { point, ... }
        if type(anchor[2]) == "table" and Placed(anchor[2]) and not Quiet(self) then
            error("SetPoint: a region that may run scripts about its place cannot follow one the game places in secret", 2)
        end
        self.points = self.points or {}
        local at = #self.points + 1
        for i = 1, #self.points do
            if self.points[i][1] == point then
                at = i -- setting a point a second time moves it
            end
        end
        self.points[at] = anchor
        self.point = anchor
    end
    --- point, relativeTo, relativePoint, x, y of an anchor, however it was given.
    function Region:GetPoint(index)
        local anchor = self.points and self.points[index or 1]
        if not anchor then
            return nil
        end
        local point, a, b, c, d = anchor[1], anchor[2], anchor[3], anchor[4], anchor[5]
        if type(a) == "number" then
            return point, self.parent or self.owner, point, a, b or 0
        elseif type(b) == "string" then
            return point, a, b, c or 0, d or 0
        end
        return point, a or self.parent or self.owner, point, b or 0, c or 0
    end
    function Region:ClearAllPoints()
        self.points, self.point, self.allPoints = nil, nil, nil
    end
    function Region:SetAllPoints(target)
        if type(target) == "table" and Placed(target) and not Quiet(self) then
            error("SetAllPoints: a region that may run scripts about its place cannot follow one the game places in secret", 2)
        end
        self.allPoints = target or true
    end
    function Region:SetSize(width, height)
        if type(width) ~= "number" or type(height) ~= "number" then
            error("SetSize: bad size", 2)
        end
        self.width, self.height = width, height
    end
    function Region:SetWidth(width)
        if type(width) ~= "number" then
            error("SetWidth: bad width", 2)
        end
        self.width = width
    end
    function Region:SetHeight(height)
        if type(height) ~= "number" then
            error("SetHeight: bad height", 2)
        end
        self.height = height
    end
    -- A region stretched over another with SetAllPoints is as large as that one.
    function Region:GetWidth()
        if self.width == nil and type(self.allPoints) == "table" then
            return self.allPoints:GetWidth()
        end
        return self.width or 0
    end
    function Region:GetHeight()
        if self.height == nil and type(self.allPoints) == "table" then
            return self.allPoints:GetHeight()
        end
        return self.height or 0
    end
    function Region:GetSize()
        return self:GetWidth(), self:GetHeight()
    end
    function Region:SetAlpha(alpha)
        if type(alpha) ~= "number" then
            error("SetAlpha: bad alpha", 2)
        end
        self.alpha = alpha
    end
    function Region:GetAlpha()
        return self.alpha or 1
    end
    function Region:Show()
        self.shown = true
    end
    function Region:Hide()
        self.shown = false
    end
    function Region:IsShown()
        return self.shown
    end
    if options.collapse ~= "none" then
        --- A hidden region that gives up its room has no size for anything
        --- placed by it: only the corner it is held by.
        function Region:SetCollapsesLayout(collapses)
            if type(collapses) ~= "boolean" then
                error("SetCollapsesLayout: bad argument", 2)
            end
            self.collapses = collapses and options.collapse ~= "ignored"
        end
    end

    local Texture = setmetatable({}, { __index = Region })
    Texture.__index = Texture
    --- Answers whether the texture exists, as the client does. With the option
    --- quietTextures it answers nothing, as older clients do.
    function Texture:SetTexture(path)
        if options.closedSlotArt and AurasHidden() and rawget(self.owner, "aura") then
            world.displayTouched = world.displayTouched + 1
            error("Attempt to access forbidden object from code tainted by an AddOn", 2)
        end
        self.color, self.atlas = nil, nil
        local missing = path ~= nil and options.missingTextures and options.missingTextures[path]
        self.path = not missing and path or nil
        if options.quietTextures then
            return
        end
        return not missing
    end
    function Texture:GetTexture()
        return self.path
    end
    function Texture:IsVisible()
        return self.shown ~= false and Seen(self.owner)
    end
    function Texture:SetColorTexture(r, g, b, a)
        if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
            error("SetColorTexture: bad colour", 2)
        end
        self.color = { r, g, b, a }
        self.path, self.atlas = nil, nil
    end
    if not options.noAtlas then
        --- Art the client does not have shows nothing, without complaint.
        function Texture:SetAtlas(atlas, useAtlasSize)
            if type(atlas) ~= "string" then
                error("SetAtlas: bad atlas", 2)
            end
            self.atlas, self.atlasSize = HasAtlas(atlas) and atlas or nil, useAtlasSize
            self.wantedAtlas = atlas
            self.path, self.color = nil, nil
        end
        --- The name it was given, whether or not there is such art.
        function Texture:GetAtlas()
            return self.wantedAtlas
        end
    end
    function Texture:SetTexCoord(...)
        self.texCoord = { ... }
    end
    function Texture:SetVertexColor(r, g, b, a)
        if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
            error("SetVertexColor: bad colour", 2)
        end
        self.vertex = { r, g, b, a or 1 }
    end
    --- Secret once a secret has been put into it, as the client has it. A
    --- region the game paints by itself (a button's picture) has a `paint`
    --- that says what colour it is in at this moment.
    function Texture:GetVertexColor()
        local r, g, b, a
        if self.paint then
            r, g, b, a = self.paint()
        else
            local vertex = self.vertex or { 1, 1, 1, 1 }
            r, g, b, a = vertex[1], vertex[2], vertex[3], vertex[4]
        end
        if self.vertexSecret then
            return Secret(r), Secret(g), Secret(b), Secret(a)
        end
        return r, g, b, a
    end
    function Texture:SetDesaturated(desaturated)
        self.desaturated = desaturated and true or false
    end

    local Line = setmetatable({}, { __index = Region })
    Line.__index = Line
    function Line:SetStartPoint(point, relativeTo, x, y)
        if not POINTS[point] then
            error("SetStartPoint: bad point", 2)
        end
        self.from = { point, relativeTo, x, y }
    end
    function Line:SetEndPoint(point, relativeTo, x, y)
        if not POINTS[point] then
            error("SetEndPoint: bad point", 2)
        end
        self.to = { point, relativeTo, x, y }
    end
    function Line:SetThickness(thickness)
        self.thickness = thickness
    end
    Line.SetColorTexture = Texture.SetColorTexture

    local FontString = setmetatable({}, { __index = Region })
    FontString.__index = FontString
    function FontString:SetText(text)
        if not self.font and not self.fontFile then
            error("FontString:SetText(): Font not set", 2)
        end
        self.text = text
    end
    function FontString:GetText()
        return self.text
    end
    function FontString:SetFont(file, height, flags)
        if type(file) ~= "string" or type(height) ~= "number" then
            error("SetFont: bad font", 2)
        end
        self.fontFile, self.fontHeight, self.fontFlags = file, height, flags
        return true
    end
    function FontString:GetFont()
        return self.fontFile, self.fontHeight or FONTS[self.font], self.fontFlags
    end
    --- Roughly how wide the text would be drawn with all the room in the world,
    --- in the panel's units. `fontWidth` stands for a wider font than usual.
    function FontString:GetUnboundedStringWidth()
        local height = self.fontHeight or FONTS[self.font] or 12
        return #tostring(self.text or "") * height * 0.5 * (options.fontWidth or 1) * (self.textScale or 1)
    end
    --- And how wide it is drawn: no wider than the label, when that has a width.
    function FontString:GetStringWidth()
        local width = self:GetUnboundedStringWidth()
        if self.width and self.width > 0 then
            return math.min(width, self.width)
        end
        return width
    end
    if not options.noTextScale then
        function FontString:SetTextScale(scale)
            if type(scale) ~= "number" or scale <= 0 then
                error("SetTextScale: bad scale", 2)
            end
            self.textScale = scale
        end
        function FontString:GetTextScale()
            return self.textScale or 1
        end
    end
    FontString.SetVertexColor, FontString.GetVertexColor = Texture.SetVertexColor, Texture.GetVertexColor
    function FontString:SetJustifyH(justify)
        self.justifyH = justify
    end
    function FontString:SetJustifyV(justify)
        self.justifyV = justify
    end
    function FontString:SetTextColor(r, g, b, a)
        if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
            error("SetTextColor: bad colour", 2)
        end
        self.textColor = { r, g, b, a }
    end
    FontString.SetVertexColor = Texture.SetVertexColor
    FontString.GetVertexColor = Texture.GetVertexColor
    function FontString:SetWordWrap(wrap)
        self.wordWrap = wrap
    end
    function FontString:SetMaxLines(lines)
        if type(lines) ~= "number" then
            error("SetMaxLines: bad number", 2)
        end
        self.maxLines = lines
    end

    local Frame = setmetatable({}, { __index = Region })
    Frame.__index = Frame

    -- The scripts each kind of widget has. Setting any other is an error, as it
    -- is in the game.
    local FRAME_SCRIPTS = {
        OnEvent = true, OnUpdate = true, OnShow = true, OnHide = true, OnEnter = true, OnLeave = true,
        OnMouseDown = true, OnMouseUp = true, OnMouseWheel = true, OnDragStart = true, OnDragStop = true,
        OnSizeChanged = true,
    }
    local EXTRA_SCRIPTS = {
        Button = { OnClick = true, OnDoubleClick = true, PreClick = true, PostClick = true },
        CheckButton = { OnClick = true, OnDoubleClick = true, PreClick = true, PostClick = true },
        EditBox = {
            OnEnterPressed = true, OnEscapePressed = true, OnTextChanged = true, OnEditFocusGained = true,
            OnEditFocusLost = true, OnTabPressed = true, OnChar = true,
        },
        Slider = { OnValueChanged = true, OnMinMaxChanged = true },
    }

    world.updaters = {} -- frames with an OnUpdate script

    function Frame:RegisterEvent(event)
        if not KNOWN_EVENTS[event] then
            error("Frame:RegisterEvent(): Attempt to register unknown event \"" .. tostring(event) .. "\"", 2)
        end
        self.events[event] = true
        return true
    end
    function Frame:RegisterUnitEvent(event, unit)
        if not KNOWN_EVENTS[event] then
            error("Frame:RegisterUnitEvent(): Attempt to register unknown event \"" .. tostring(event) .. "\"", 2)
        end
        self.unitEvents[event] = unit
        return true
    end
    function Frame:UnregisterEvent(event)
        self.events[event] = nil
        self.unitEvents[event] = nil
    end
    function Frame:SetScript(kind, fn)
        if fn ~= nil and type(fn) ~= "function" then
            error("SetScript: handler is not a function", 2)
        end
        local extra = EXTRA_SCRIPTS[self.frameType]
        if not FRAME_SCRIPTS[kind] and not (extra and extra[kind]) then
            error(tostring(self.frameType) .. " doesn't have a \"" .. tostring(kind) .. "\" script", 2)
        end
        if kind == "OnUpdate" and fn and not self.scripts.OnUpdate then
            world.updaters[#world.updaters + 1] = self
        end
        self.scripts[kind] = fn
    end
    function Frame:GetScript(kind)
        return self.scripts[kind]
    end
    --- Adds a handler that runs after whatever the script already does.
    function Frame:HookScript(kind, fn)
        if type(fn) ~= "function" then
            error("HookScript: handler is not a function", 2)
        end
        local extra = EXTRA_SCRIPTS[self.frameType]
        if not FRAME_SCRIPTS[kind] and not (extra and extra[kind]) then
            error(tostring(self.frameType) .. " doesn't have a \"" .. tostring(kind) .. "\" script", 2)
        end
        local before = self.scripts[kind]
        self:SetScript(kind, function(...)
            if before then
                before(...)
            end
            fn(...)
        end)
        return true
    end
    function Frame:SetFrameLevel(level)
        if type(level) ~= "number" then
            error("SetFrameLevel: bad level", 2)
        end
        self.level = level
    end
    function Frame:GetFrameLevel()
        return self.level or 1
    end
    function Frame:SetFrameStrata(strata)
        self.strata = strata
    end
    function Frame:EnableMouse(enabled)
        self.mouse = enabled and true or false
    end
    function Frame:EnableMouseWheel(enabled)
        self.mouseWheel = enabled and true or false
    end
    function Frame:SetMovable() end
    function Frame:SetClampedToScreen() end
    function Frame:RegisterForDrag() end
    function Frame:StartMoving()
        self.moving = true
    end
    function Frame:StopMovingOrSizing()
        self.moving = false
    end
    function Frame:SetClipsChildren(clips)
        self.clips = clips and true or false
    end
    function Frame:SetHitRectInsets(left, right, top, bottom)
        self.hitInsets = { left, right, top, bottom }
    end
    function Frame:SetScale(scale)
        if type(scale) ~= "number" or scale <= 0 then
            error("SetScale: bad scale", 2)
        end
        self.scale = scale
    end
    function Frame:GetScale()
        return self.scale or 1
    end
    --- How large the frame is drawn next to the screen. Tests may also set
    --- `scale` on a frame directly.
    function Frame:GetEffectiveScale()
        local scale, frame = 1, self
        while frame do
            scale = scale * (frame.scale or 1)
            frame = frame.parent
        end
        return scale
    end
    function Frame:GetName()
        return self.name
    end
    function Frame:GetParent()
        return self.parent
    end
    function Frame:IsVisible()
        return Seen(self)
    end

    -- A frame that comes on screen, or leaves it, takes the frames inside it
    -- along: each of them that is shown gets its OnShow or OnHide too.
    local function Appeared(frame)
        Run(frame, "OnShow")
        local i = 1
        while i <= #frame.children do
            if frame.children[i].shown then
                Appeared(frame.children[i])
            end
            i = i + 1
        end
    end

    local function Vanished(frame)
        if rawget(frame, "focus") then
            frame:ClearFocus() -- an edit box nobody can see cannot be typed into
        end
        local i = 1
        while i <= #frame.children do
            if frame.children[i].shown then
                Vanished(frame.children[i])
            end
            i = i + 1
        end
        Run(frame, "OnHide")
    end

    function Frame:Show()
        if self.shown then
            return
        end
        self.shown = true
        if Seen(self) then
            Appeared(self)
        end
    end
    function Frame:Hide()
        if not self.shown then
            return
        end
        local was = Seen(self)
        self.shown = false
        if was then
            Vanished(self)
        end
    end
    function Frame:SetParent(parent)
        local was = self:IsVisible()
        local old = self.parent
        if old and old.children then
            for i = #old.children, 1, -1 do
                if old.children[i] == self then
                    table.remove(old.children, i)
                end
            end
        end
        self.parent = parent
        if parent and parent.children then
            parent.children[#parent.children + 1] = self
        end
        local now = self:IsVisible()
        if was and not now then
            Vanished(self)
        elseif now and not was then
            Appeared(self)
        end
    end
    function Frame:GetAttribute(name)
        return self.attributes and self.attributes[name]
    end
    function Frame:CreateTexture(_, layer)
        local texture = setmetatable({ owner = self, layer = layer, shown = true }, Texture)
        self.textures[#self.textures + 1] = texture
        return texture
    end
    function Frame:CreateFontString(_, layer, font)
        if font ~= nil and not FONTS[font] then
            error("CreateFontString: no font object called " .. tostring(font), 2)
        end
        local text = setmetatable({ owner = self, layer = layer, font = font, shown = true }, FontString)
        self.strings[#self.strings + 1] = text
        return text
    end
    if not options.noLines then
        function Frame:CreateLine(_, layer)
            local line = setmetatable({ owner = self, layer = layer, shown = true }, Line)
            self.lines[#self.lines + 1] = line
            return line
        end
    end

    local Button = setmetatable({}, { __index = Frame })
    Button.__index = Button
    function Button:RegisterForClicks() end
    function Button:Enable()
        self.enabled = true
    end
    function Button:Disable()
        self.enabled = false
    end
    function Button:SetEnabled(enabled)
        self.enabled = enabled and true or false
    end
    function Button:IsEnabled()
        return self.enabled ~= false
    end
    --- A button's words are a label of its own, once it has one.
    function Button:SetText(text)
        self.text = text
        if self.fontString then
            self.fontString.text = text
        end
    end
    function Button:GetText()
        return self.text
    end
    function Button:GetFontString()
        return self.fontString
    end
    function Button:GetNormalTexture()
        return self.normalTexture
    end

    local CheckButton = setmetatable({}, { __index = Button })
    CheckButton.__index = CheckButton
    function CheckButton:SetChecked(checked)
        self.checked = checked and true or false
    end
    function CheckButton:GetChecked()
        return self.checked == true
    end
    function CheckButton:GetCheckedTexture()
        return self.checkedTexture
    end

    local Slider = setmetatable({}, { __index = Frame })
    Slider.__index = Slider
    local function Within(slider, value)
        return math.max(slider.low or 0, math.min(slider.high or 0, value))
    end
    function Slider:SetMinMaxValues(low, high)
        if type(low) ~= "number" or type(high) ~= "number" or low > high then
            error("SetMinMaxValues: bad range", 2)
        end
        self.low, self.high = low, high
        if self.value ~= nil and Within(self, self.value) ~= self.value then
            self:SetValue(self.value) -- pulled back inside the new range
        end
    end
    function Slider:GetMinMaxValues()
        return self.low or 0, self.high or 0
    end
    function Slider:SetValueStep(step)
        if type(step) ~= "number" then
            error("SetValueStep: bad step", 2)
        end
        self.step = step
    end
    function Slider:GetValueStep()
        return self.step or 0
    end
    function Slider:SetObeyStepOnDrag(obey)
        self.obeyStep = obey and true or false
    end
    function Slider:SetOrientation(orientation)
        if orientation ~= "HORIZONTAL" and orientation ~= "VERTICAL" then
            error("SetOrientation: bad orientation", 2)
        end
        self.orientation = orientation
    end
    function Slider:SetThumbTexture(texture)
        self.thumb = texture
    end
    function Slider:GetThumbTexture()
        return self.thumb
    end
    function Slider:GetValue()
        return self.value or self.low or 0
    end
    --- Tells the script only when the value really changes, as the client does.
    function Slider:SetValue(value)
        if type(value) ~= "number" then
            error("SetValue: bad value", 2)
        end
        value = Within(self, value)
        if self.value ~= value then
            self.value = value
            Run(self, "OnValueChanged", value, false)
        end
    end
    Slider.Enable, Slider.Disable = Button.Enable, Button.Disable
    Slider.SetEnabled, Slider.IsEnabled = Button.SetEnabled, Button.IsEnabled

    local EditBox = setmetatable({}, { __index = Frame })
    EditBox.__index = EditBox
    function EditBox:SetAutoFocus() end
    function EditBox:SetEnabled(enabled)
        self.disabled = not enabled
        if self.disabled and self.focus then
            self:ClearFocus()
        end
    end
    function EditBox:IsEnabled()
        return not self.disabled
    end
    function EditBox:SetFontObject(font)
        if type(font) ~= "table" then
            error("SetFontObject: not a font object", 2)
        end
        self.font = font.fontObject
    end
    function EditBox:SetFont(file, height, flags)
        if type(file) ~= "string" or type(height) ~= "number" then
            error("SetFont: bad font", 2)
        end
        self.fontFile, self.fontHeight, self.fontFlags = file, height, flags
        return true
    end
    function EditBox:SetTextInsets() end
    function EditBox:SetMaxLetters() end
    function EditBox:SetJustifyH(justify)
        self.justifyH = justify
    end
    function EditBox:SetTextColor(r, g, b, a)
        if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then
            error("SetTextColor: bad colour", 2)
        end
        self.textColor = { r, g, b, a }
    end
    function EditBox:HighlightText(first, last)
        self.highlight = { first, last }
    end
    function EditBox:SetText(text)
        self.text = tostring(text)
    end
    function EditBox:GetText()
        return self.text or ""
    end
    -- One box has the keyboard at a time, and each is told when it gets or loses it.
    function EditBox:SetFocus()
        if self.focus then
            return
        end
        if world.focused then
            world.focused:ClearFocus()
        end
        self.focus = true
        world.focused = self
        Run(self, "OnEditFocusGained")
    end
    function EditBox:ClearFocus()
        if not self.focus then
            return
        end
        self.focus = false
        if world.focused == self then
            world.focused = nil
        end
        Run(self, "OnEditFocusLost")
    end
    function EditBox:HasFocus()
        return self.focus == true
    end

    local StatusBar = setmetatable({}, { __index = Frame })
    StatusBar.__index = StatusBar
    function StatusBar:SetMinMaxValues(low, high)
        self.low, self.high = low, high
    end
    function StatusBar:SetValue(value)
        self.value = value
    end
    function StatusBar:GetValue()
        return self.value or 0
    end

    local CLASSES = {
        Frame = Frame, Button = Button, CheckButton = CheckButton, EditBox = EditBox, Slider = Slider,
        StatusBar = StatusBar,
    }

    ----------------------------------------------------------------------------
    -- The game's own aura display (12.1), as Blizzard_AuraContainer has it
    ----------------------------------------------------------------------------

    -- A slot's frame is closed to addon code while effects are secret: every
    -- method on it raises an error then, and each try is counted in
    -- world.displayTouched.
    world.displayTouched = 0
    world.displays = {}

    local function Closed(class)
        return {
            __index = function(_, key)
                if AurasHidden() then
                    world.displayTouched = world.displayTouched + 1
                    error("Attempt to access forbidden object from code tainted by an AddOn", 2)
                end
                return class[key]
            end,
        }
    end

    local AuraContainer = setmetatable({}, { __index = Frame })
    AuraContainer.__index = AuraContainer

    function AuraContainer:SetUnit(unit)
        if type(unit) ~= "string" then
            error("SetUnit: bad unit", 2)
        end
        self.unit = unit
        self.stale = true
    end
    function AuraContainer:UpdateAllAuras()
        if options.displayDeaf == "refuses" then
            error("UpdateAllAuras is not allowed right now", 2)
        end
        self.retargets = (self.retargets or 0) + 1
        -- With `displayDeaf`, a display takes the word and does not look
        -- again: it goes on showing the unit it read last.
        if not options.displayDeaf then
            self.stale = true
        end
    end
    function AuraContainer:SetEditModePreviewEnabled(enabled)
        self.preview = enabled == true
    end
    local function Spells(ids)
        if type(ids) ~= "table" then
            error("includeSpellIDs must be a table or nil", 3)
        end
        local copy = {}
        for id, yes in pairs(ids) do
            copy[id] = yes
        end
        return copy
    end
    function AuraContainer:AddAuraSlot(key, filter, opts)
        if type(key) ~= "string" or key == "" then
            error("slotKey must be a non-empty string.", 2)
        end
        if self.slots[key] then
            error("aura slot '" .. key .. "' already exists with this key.", 2)
        end
        if filter ~= "HARMFUL" and filter ~= "HARMFUL|PLAYER" and filter ~= "HELPFUL" and filter ~= "HELPFUL|PLAYER" then
            error("bad filter string", 2)
        end
        local frame = env.CreateFrame("Button", nil, self)
        frame.shown = false
        frame.aura = true
        if options.stuckMouse then
            frame.EnableMouse = function() end
        end
        setmetatable(frame, Closed(Button))
        local filters = opts and opts.candidateFilters
        self.slots[key] = {
            filter = filter, frame = frame,
            ids = filters and filters.includeSpellIDs and Spells(filters.includeSpellIDs) or nil,
        }
        self.stale = true
        return frame
    end
    function AuraContainer:SetAuraSlotCandidateFilters(key, filters)
        local slot = self.slots[key]
        if not slot then
            error("aura slot '" .. tostring(key) .. "' was not found with this key.", 2)
        end
        if options.deafToIds then
            error("SetAuraSlotCandidateFilters is not allowed right now", 2)
        end
        slot.ids = filters and filters.includeSpellIDs and Spells(filters.includeSpellIDs) or nil
        self.stale = true
    end

    --- What the game does each frame for a display on screen: once told to
    --- look again (a new unit, new slots, UpdateAllAuras), it reads whoever
    --- has the unit's name now, and from then on follows that one's effects.
    --- It does not follow the name to someone else by itself.
    local function Redraw(container)
        if container.stale then
            container.stale = false
            container.mob = container.unit and Resolve(container.unit) or nil
        end
        local mob = container.mob
        for _, slot in pairs(container.slots) do
            local shown, stacks = false, 0
            -- Spell ids are only matched for an effect that hurts a unit you
            -- cannot help; with a list given, nothing else ever shows.
            if mob and not mob.dead and mob.hostile and options.auraDisplay ~= "blind" then
                for _, aura in ipairs(Matching(mob, slot.filter)) do
                    if not slot.ids or slot.ids[aura.spellId] then
                        shown = true
                        stacks = math.max(stacks, aura.stacks or 0)
                    end
                end
            end
            -- With `displayLag`, what changed shows that many seconds late.
            local lag = options.displayLag
            local want = shown and stacks or false
            if lag and want ~= slot.want then
                slot.want, slot.wanted = want, world.clock
            end
            if not lag or world.clock - slot.wanted >= lag then
                slot.frame.shown = shown
                local bar = slot.bar
                if bar then
                    bar.value = stacks
                    bar.shown = shown and stacks >= slot.least
                end
            end
        end
    end

    if options.auraDisplay then
        CLASSES.AuraContainer = AuraContainer
        -- The slot's own methods, beyond a button's.
        function Button:SetApplicationBar(bar, opts)
            if type(bar) ~= "table" or bar.frameType ~= "StatusBar" or bar.parent ~= self then
                error("bad object in function call (must be the owner or a direct or indirect descendant of owner)", 2)
            end
            for _, container in ipairs(world.displays) do
                for _, slot in pairs(container.slots) do
                    if slot.frame == self then
                        slot.bar = bar
                        slot.least = opts and opts.minApplications or 1
                        bar.shown = false
                    end
                end
            end
        end
        function Button:ClearApplicationBar()
            for _, container in ipairs(world.displays) do
                for _, slot in pairs(container.slots) do
                    if slot.frame == self then
                        slot.bar = nil
                    end
                end
            end
        end
        function Button:IsMouseEnabled()
            return self.mouse ~= false
        end
    end

    world.sounds = {}
    if not options.noSounds then
        env.SOUNDKIT = {
            IG_MAINMENU_OPTION_CHECKBOX_ON = 856, IG_MAINMENU_OPTION_CHECKBOX_OFF = 857,
            IG_CHARACTER_INFO_TAB = 841,
        }
        function env.PlaySound(id)
            if type(id) ~= "number" then
                error("PlaySound: bad sound", 2)
            end
            world.sounds[#world.sounds + 1] = id
        end
    end

    -- The few of the game's own templates the addon uses, as far as it uses
    -- them. `kind` is the widget each one is for; `build` adds what it brings.
    local function Broken(template)
        return options.brokenTemplates and options.brokenTemplates[template] or nil
    end

    local function Atlas(frame, layer, atlas)
        local texture = frame:CreateTexture(nil, layer)
        texture:SetAtlas(atlas, true)
        return texture
    end

    local TEMPLATES = {
        UIPanelButtonTemplate = { kind = "Button" },
        UIPanelCloseButtonNoScripts = { kind = "Button" },
        MinimalCheckboxTemplate = { kind = "CheckButton" },
        MinimalSliderWithSteppersTemplate = { kind = "Frame" },
    }

    if options.auraDisplay then
        TEMPLATES.CustomAuraContainerTemplate = {
            kind = "AuraContainer",
            build = function(frame)
                frame.slots = {}
                frame.unit = "none"
                frame.scripts.OnUpdate = Redraw
                -- Shown again (itself, or a frame it hangs from), it reads
                -- whoever has the unit's name now: OnShow_Intrinsic.
                frame.scripts.OnShow = function(container)
                    container.stale = true
                    container.shows = (container.shows or 0) + 1
                end
                world.updaters[#world.updaters + 1] = frame
                world.displays[#world.displays + 1] = frame
            end,
        }
    end

    -- Blizzard_SharedXMLBase/ForbiddenAspectTemplates.xml: for frames of an
    -- addon that are to run no scripts, or none about their place.
    if not options.noQuietTemplates then
        TEMPLATES.DisableUntrustedScriptsTemplate = { kind = "Frame", build = function(frame)
            frame.noScripts = true
        end }
        TEMPLATES.DisableUntrustedLayoutScriptsTemplate = { kind = "Frame", build = function(frame)
            frame.noLayoutScripts = true
        end }
    end

    -- Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml, in outline: a
    -- three-part face out of an old texture file, and a label for the words.
    function TEMPLATES.UIPanelButtonTemplate.build(frame)
        frame.width, frame.height = 40, 22
        for _, key in ipairs({ "Left", "Middle", "Right" }) do
            local part = frame:CreateTexture(nil, "BACKGROUND")
            part:SetTexture("Interface\\Buttons\\UI-Panel-Button-Up")
            frame[key] = part
        end
        frame.Text = frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
        frame.fontString = frame.Text
        local broken = Broken("UIPanelButtonTemplate")
        if broken == "wordless" then
            function frame:GetText()
                return nil
            end
        elseif broken == "late" then
            local set = frame.SetScript
            function frame:SetScript(kind, fn)
                if kind == "OnClick" then
                    error("this button takes no click script", 2)
                end
                return set(self, kind, fn)
            end
        end
    end

    function TEMPLATES.UIPanelCloseButtonNoScripts.build(frame)
        frame.width, frame.height, frame.level = 24, 24, 510
        if not options.noAtlas then
            frame.normalTexture = Atlas(frame, "ARTWORK", "RedButton-Exit")
        end
    end

    -- Blizzard_SharedXML/Shared/Button/CheckButtonTemplates.xml, in outline.
    function TEMPLATES.MinimalCheckboxTemplate.build(frame)
        local broken = Broken("MinimalCheckboxTemplate")
        frame.width, frame.height = 30, 29
        if broken == "huge" then
            frame.width, frame.height = 64, 64
        end
        if not options.noAtlas then
            frame.normalTexture = Atlas(frame, "ARTWORK", "checkbox-minimal")
            frame.checkedTexture = Atlas(frame, "OVERLAY", "checkmark-minimal")
        end
        if broken == "forgets" then
            function frame:GetChecked()
                return false
            end
        end
    end

    -- Blizzard_SharedXML/Shared/Slider/MinimalSlider.lua and .xml, in outline.
    function TEMPLATES.MinimalSliderWithSteppersTemplate.build(frame)
        local broken = Broken("MinimalSliderWithSteppersTemplate")
        frame.width, frame.height = 250, 40
        local slider = env.CreateFrame("Slider", nil, frame)
        slider:SetPoint("TOPLEFT", 19, 0)
        slider:SetPoint("BOTTOMRIGHT", -19, 0)
        if not options.noAtlas then
            slider.Left = Atlas(slider, "ARTWORK", "Minimal_SliderBar_Left")
            slider.Right = Atlas(slider, "ARTWORK", "Minimal_SliderBar_Right")
            slider.Middle = Atlas(slider, "ARTWORK", "_Minimal_SliderBar_Middle")
            slider.Thumb = Atlas(slider, "OVERLAY", "Minimal_SliderBar_Button")
            slider:SetThumbTexture(slider.Thumb)
        end
        local back = env.CreateFrame("Button", nil, frame)
        back:SetSize(11, 19)
        back:SetPoint("RIGHT", slider, "LEFT", -4, 0)
        local forward = env.CreateFrame("Button", nil, frame)
        forward:SetSize(9, 18)
        forward:SetPoint("LEFT", slider, "RIGHT", 4, 0)
        frame.Slider, frame.Back, frame.Forward = slider, back, forward
        if broken == "hollow" then
            frame.Slider = nil
        end
        frame.Event = { OnValueChanged = "OnValueChanged", OnInteractStart = "OnInteractStart",
            OnInteractEnd = "OnInteractEnd" }

        local callbacks = {}
        function frame:RegisterCallback(event, func, owner)
            if broken == "no notice" or broken == "mute" then
                error("CallbackRegistryMixin: no such event")
            end
            if type(event) ~= "string" then
                error("CallbackRegistryMixin::RegisterCallback 'event' requires string type.")
            elseif type(func) ~= "function" then
                error("CallbackRegistryMixin::RegisterCallback 'func' requires function type.")
            elseif type(owner) == "number" then
                error("CallbackRegistryMixin:RegisterCallback 'owner' as number is reserved internally.")
            end
            callbacks[event] = callbacks[event] or {}
            callbacks[event][owner or {}] = func
        end
        if broken == "no hook" or broken == "mute" then
            slider.HookScript = false -- not a function: this slider's scripts cannot be hooked
        end
        local function Trigger(event, ...)
            for owner, func in pairs(callbacks[event] or {}) do
                local ok, err = pcall(func, owner, ...)
                if not ok then
                    world.errors[#world.errors + 1] = tostring(err)
                end
            end
        end

        local function UpdateSteppers()
            local value, step = slider:GetValue(), slider:GetValueStep()
            local low, high = slider:GetMinMaxValues()
            back:SetEnabled(value > low + step * 0.5)
            forward:SetEnabled(value < high - step * 0.5)
        end
        function frame:Init(value, minValue, maxValue, steps)
            if broken == true then
                error("attempt to call method 'Init' (a nil value)", 2)
            end
            slider:SetMinMaxValues(minValue, maxValue)
            slider:SetValueStep((maxValue - minValue) / steps)
            slider:SetValue(value)
            UpdateSteppers()
            slider:SetScript("OnValueChanged", function(_, now)
                UpdateSteppers()
                Trigger("OnValueChanged", now)
            end)
        end
        function frame:SetValue(value)
            if broken == "stuck" then
                return
            end
            slider:SetValue(value)
        end
        function frame:SetEnabled(enabled)
            slider:SetEnabled(enabled)
            if enabled then
                UpdateSteppers()
            else
                back:SetEnabled(false)
                forward:SetEnabled(false)
            end
        end
        back:SetScript("OnClick", function()
            slider:SetValue(slider:GetValue() - slider:GetValueStep())
            env.PlaySound(env.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        end)
        forward:SetScript("OnClick", function()
            slider:SetValue(slider:GetValue() + slider:GetValueStep())
            env.PlaySound(env.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        end)
    end

    function env.CreateFrame(frameType, name, parent, template)
        local class = CLASSES[frameType]
        if not class then
            error("CreateFrame: unknown frame type " .. tostring(frameType), 2)
        end
        if frameType == "EditBox" and options.noEditBox then
            error("CreateFrame: this client makes no edit boxes", 2)
        end
        -- One template, or several with commas between them.
        local inherited = {}
        if template ~= nil then
            for one in tostring(template):gmatch("[^,%s]+") do
                local inherits = TEMPLATES[one]
                local without = options.noTemplates
                if not inherits or without == true or (type(without) == "table" and without[one]) then
                    error("CreateFrame: Couldn't find inherited node: " .. tostring(one), 2)
                end
                if inherits.kind ~= frameType then
                    error("CreateFrame: " .. tostring(one) .. " is a template for a " .. inherits.kind, 2)
                end
                inherited[#inherited + 1] = inherits
            end
        end
        if options.failCreateFrameWithParent and parent then
            error("CreateFrame is not allowed right now", 2)
        end
        local frame = setmetatable({
            events = {}, unitEvents = {}, scripts = {}, textures = {}, strings = {}, lines = {}, children = {},
            shown = true, parent = parent, name = name, frameType = frameType, template = template,
        }, class)
        world.frames[#world.frames + 1] = frame
        if parent and parent.children then
            parent.children[#parent.children + 1] = frame
        end
        if name then
            rawset(env, name, frame)
        end
        for i = 1, #inherited do
            if inherited[i].build then
                inherited[i].build(frame)
            end
        end
        return frame
    end

    env.UIParent = env.CreateFrame("Frame", "UIParent", nil)
    env.UISpecialFrames = {}
    world.tooltipLines = {}
    env.GameTooltip = {
        SetOwner = function(_, owner)
            world.tooltipOwner = owner
        end,
        SetText = function(_, text)
            world.tooltip = text
            world.tooltipLines = {}
        end,
        AddLine = function(_, text)
            world.tooltipLines[#world.tooltipLines + 1] = text
        end,
        Show = function() end,
        Hide = function()
            world.tooltip, world.tooltipOwner = nil, nil
            world.tooltipLines = {}
        end,
    }

    -- The game's Options window, as far as registering an addon panel goes.
    world.settings = { categories = {}, addons = {} }
    if not options.noSettings then
        env.Settings = {
            RegisterCanvasLayoutCategory = function(frame, name)
                if type(frame) ~= "table" or type(name) ~= "string" then
                    error("RegisterCanvasLayoutCategory: bad arguments", 2)
                end
                local category = { frame = frame, name = name, ID = #world.settings.categories + 1 }
                function category:GetID()
                    return self.ID
                end
                world.settings.categories[#world.settings.categories + 1] = category
                return category, {}
            end,
            RegisterAddOnCategory = function(category)
                world.settings.addons[#world.settings.addons + 1] = category
            end,
        }
    end


    ----------------------------------------------------------------------------
    -- Driving the world
    ----------------------------------------------------------------------------

    function world:fire(event, ...)
        for i = 1, #self.frames do
            local frame = self.frames[i]
            local unit = frame.unitEvents[event]
            local first = ...
            if frame.events[event] or (unit ~= nil and unit == first) then
                local handler = frame.scripts.OnEvent
                if handler then
                    local ok, err = pcall(handler, frame, event, ...)
                    if not ok then
                        self.errors[#self.errors + 1] = tostring(err)
                    end
                end
            end
        end
    end

    local function TokenKind(token)
        if token == "player" or token == "target" or token == "softenemy" then
            return token
        end
        return "plate"
    end

    --- The kinds of change one report speaks of, as a set. `what` is a word
    --- or a list of them: "added", "updated", "removed", "replaced" (one
    --- effect went and another came in its place) or "full" (everything may
    --- have changed).
    local function Kinds(what, into)
        into = into or {}
        if type(what) == "table" then
            for _, word in ipairs(what) do
                Kinds(word, into)
            end
        elseif what == "replaced" then
            into.added, into.removed = true, true
        elseif what then
            into[what] = true
        end
        return into
    end

    --- The details build 71139 was seen to send: a list for each kind of
    --- change there was, each a secret value while details are hidden, and
    --- nothing in a list's place when it would be empty.
    local function Lists(kinds, hidden)
        local function Wrap(value)
            if hidden then
                return Secret(value)
            end
            return value
        end
        if kinds.full then
            return { isFullUpdate = Wrap(true) }
        end
        local details = { isFullUpdate = Wrap(false) }
        if kinds.added then
            -- Out of a fight the effect that came is there to be read, as
            -- the game hands it over; `noAddedNames` leaves a bare entry.
            local came = not hidden and options.noAddedNames ~= true and world.justAdded
            local entry = came and Public(came)
                or { auraInstanceID = 1, isFromPlayerOrPlayerPet = true, isHarmful = true, spellId = 1 }
            if options.noAddedNames == "ids" then
                entry.name = nil
            end
            details.addedAuras = Wrap({ entry })
        end
        if kinds.updated then
            details.updatedAuraInstanceIDs = Wrap({ 5 })
        end
        if kinds.removed then
            details.removedAuraInstanceIDs = Wrap({ 4 })
        end
        return details
    end

    --- Sends UNIT_AURA for one unit token. While aura details are hidden the
    --- arguments are secret, the unit included, so a frame only learns whose
    --- effects changed from having registered for that one unit. `what` is
    --- the kind of change, which only the "lists" payload passes on.
    local function SendAuraEvent(token, what)
        if options.auraTokens and not options.auraTokens[TokenKind(token)] then
            return
        end
        local hidden = AurasHidden()
        local unit = hidden and Secret(token) or token
        local details = { isFullUpdate = false }
        local payload = options.auraPayload or DEFAULT_AURA_PAYLOAD or "lists"
        if type(what) == "table" and what.details ~= nil then
            details = what.details -- the scenario's own, sent as they are
        elseif payload == "lists" then
            details = Lists(Kinds(what or "added"), hidden)
        elseif hidden then
            if payload == "secret" then
                details = Secret({})
            elseif payload == "none" then
                details = nil
            elseif payload == "forbidden" then
                details = Locked()
            elseif payload == "open" then
                details = {
                    isFullUpdate = false,
                    addedAuras = {
                        { auraInstanceID = 1, isFromPlayerOrPlayerPet = true, isHarmful = true, spellId = Secret(1) },
                    },
                    updatedAuraInstanceIDs = { 5 },
                }
            elseif payload == "full" then
                details = { isFullUpdate = true }
            else
                details = Sealed({ isFullUpdate = false, addedAuras = {} })
            end
        end
        world.auraEventsSent = (world.auraEventsSent or 0) + 1
        for i = 1, #world.frames do
            local frame = world.frames[i]
            if frame.events.UNIT_AURA or frame.unitEvents.UNIT_AURA == token then
                local handler = frame.scripts.OnEvent
                if handler then
                    local ok, err = pcall(handler, frame, "UNIT_AURA", unit, details)
                    if not ok then
                        world.errors[#world.errors + 1] = tostring(err)
                    end
                end
            end
        end
    end

    --- The effects on a unit changed: the client says so once for every unit
    --- token that points at it. `what` is the kind of change: "added" (the
    --- default: an effect that was not there before), "updated", "removed",
    --- "replaced", or a list of those. { details = ... } sends those details
    --- as they are, whatever the payload option says: world.Secret, world.Sealed
    --- and world.Locked make the values a client hides. A scenario that changes
    --- a unit's effects by hand, with no report, can name the kind in
    --- `mob.owed`: the unit's next report then speaks of that change as well,
    --- the way a client puts everything that happened in one frame into one
    --- report.
    local STAT_EVENTS = { speed = "UNIT_ATTACK_SPEED", power = "UNIT_ATTACK_POWER", armor = "UNIT_RESISTANCES" }
    local STAT_ORDER = { "speed", "power", "armor" }

    --- Sends a notice for each of the unit's stats that its effects changed
    --- since the last look, under every token it goes by.
    function world:statsMayChange(mob)
        if not options.statNotices then
            return
        end
        local seen = mob.statsSeen
        if not seen then
            seen = { speed = mob.attackSpeed or 2, power = mob.attackPower or 100, armor = mob.armor or 1000 }
        end
        local now = {}
        for _, what in ipairs(STAT_ORDER) do
            now[what] = self:statValue(mob, what)
        end
        mob.statsSeen = now
        local tokens = {}
        if mob == self.player then
            tokens[#tokens + 1] = "player"
        end
        for token, other in pairs(self.tokens) do
            if other == mob then
                tokens[#tokens + 1] = token
            end
        end
        table.sort(tokens)
        for _, what in ipairs(STAT_ORDER) do
            if now[what] ~= seen[what] then
                for _, token in ipairs(tokens) do
                    self:fire(STAT_EVENTS[what], token)
                end
            end
        end
    end

    function world:auraChanged(mob, what)
        if options.statFirst then
            self:statsMayChange(mob)
        end
        self:reportChange(mob, what)
        if not options.statFirst then
            self:statsMayChange(mob)
        end
    end

    function world:reportChange(mob, what)
        local mode = options.auraEvents
        if mode == false or (mode == "calm" and AurasHidden()) then
            return
        end
        if mob.owed then
            what = { what or "added", mob.owed }
            mob.owed = nil
        end
        local tokens = {}
        if mob == self.player then
            tokens[#tokens + 1] = "player"
        end
        for token, other in pairs(self.tokens) do
            if other == mob then
                tokens[#tokens + 1] = token
            end
        end
        table.sort(tokens)
        for _, token in ipairs(tokens) do
            SendAuraEvent(token, what)
        end
    end

    --- A unit token was handed to another unit. Some clients follow that with
    --- a UNIT_AURA for the token although no effect changed.
    local function Handover(token)
        if options.auraEvents == false then
            return
        end
        if options.handover == "same" then
            SendAuraEvent(token, "full")
        elseif options.handover == "late" then
            world.effects[#world.effects + 1] = {
                at = world.clock + 0.01,
                run = function()
                    if world.tokens[token] then
                        SendAuraEvent(token, "full")
                    end
                end,
            }
        end
    end

    local function Expire(mob, now)
        local expired = false
        for i = #mob.auras, 1, -1 do
            local aura = mob.auras[i]
            if aura.expirationTime > 0 and aura.expirationTime <= now then
                table.remove(mob.auras, i)
                expired = true
            end
        end
        if expired then
            world:auraChanged(mob, "removed")
        end
    end

    function world:step(dt)
        self.clock = self.clock + dt
        for i = #self.effects, 1, -1 do
            local effect = self.effects[i]
            if effect.at <= self.clock then
                table.remove(self.effects, i)
                effect.run()
            end
        end
        for _, mob in pairs(self.mobs) do
            Expire(mob, self.clock)
        end
        Expire(self.player, self.clock)
        -- Only frames that are on screen get their OnUpdate.
        for i = 1, #self.updaters do
            local frame = self.updaters[i]
            if frame.scripts.OnUpdate and frame:IsVisible() then
                Run(frame, "OnUpdate", dt)
            end
        end
    end

    --- Lets time pass, a frame at a time.
    function world:advance(seconds, dt)
        dt = dt or 0.05
        local steps = math.floor(seconds / dt + 0.5)
        for _ = 1, steps do
            self:step(dt)
        end
    end

    function world:addSpell(id, data)
        data = Shallow(data)
        data.id = id
        self.spells[id] = data
        return data
    end

    --- Puts a spell (or a macro casting one) on a default action button.
    function world:addButton(name, slot, spellID, kind)
        local frame = env[name]
        if not frame then
            frame = env.CreateFrame("CheckButton", name, nil)
            frame.width, frame.height = 45, 45
        end
        frame.action = slot
        if options.buttonLook ~= "none" and not frame.icon then
            -- The picture and the key's name, as the game's buttons have them.
            -- They are the game's, so they are kept out of what the addon made.
            local icon = setmetatable({ owner = frame, layer = "BACKGROUND", shown = true }, Texture)
            local key = setmetatable({ owner = frame, layer = "ARTWORK", shown = true }, FontString)
            icon.paint = function()
                return IconColour(frame.action)
            end
            key.paint = function()
                return KeyColour(frame.action)
            end
            if options.buttonLook == "secret" then
                icon.vertexSecret, key.vertexSecret = true, true
            end
            frame.icon, frame.HotKey = icon, key
        end
        if kind == "macro" then
            self.macros[slot] = spellID
            self.actions[slot] = { kind = "macro", id = slot }
        elseif spellID then
            self.actions[slot] = { kind = kind or "spell", id = spellID }
        else
            self.actions[slot] = nil
        end
        return frame
    end

    --- The spell an action casts, and the spell that one is swapped for.
    local function SpellsOf(self, action)
        local data = self.spells[action.kind == "macro" and self.macros[action.id] or action.id]
        return data, data and data.override and self.spells[data.override] or nil
    end

    --- Says whether the skill in a slot can be used (enough rage, the right
    --- stance and so on). `lacking` marks it as short of rage, mana or energy.
    function world:setUsable(slot, usable, lacking)
        local action = assert(self.actions[slot], "no action in that slot")
        local spell, swapped = SpellsOf(self, action)
        for _, subject in pairs({ action, spell, swapped }) do
            subject.unusable = not usable
            subject.lacking = lacking and true or nil
        end
    end

    --- Says whether a unit is in the skill's reach: true, false (too far or
    --- too close), or nil when range does not come into it. With no unit named
    --- it is your target. `only` makes the two ways of asking differ: "bar"
    --- says it of the action bar's answer alone, "spell" of the answer the
    --- game gives when the skill itself is asked.
    function world:setRange(slot, inRange, unit, only)
        local action = assert(self.actions[slot], "no action in that slot")
        local spell, swapped = SpellsOf(self, action)
        local subjects = { action, spell, swapped }
        if only == "bar" then
            subjects = { action }
        elseif only == "spell" then
            subjects = { spell, swapped }
        end
        for _, subject in pairs(subjects) do
            if unit == nil or unit == "target" then
                subject.inRange = inRange
            else
                subject.rangeTo = subject.rangeTo or {}
                subject.rangeTo[unit] = inRange
            end
        end
    end

    --- Adds an enemy. Creatures of one name are one kind of creature: they
    --- share the game's number for it, which is part of each one's GUID.
    --- `fields` can say otherwise (kind = number), and what the creature is
    --- immune to: immune = true for everything, or a set of effect names.
    --- distance = how many yards off it stands, which decides whether your
    --- skills reach it (see ByDistance); left out, nothing is said of range
    --- but what world:setRange says.
    ---
    --- totem = true makes it a totem: the game says so when asked what sort of
    --- creature it is, a skill that hits every enemy passes it by without a
    --- word, and one aimed at it is turned away with "IMMUNE". takes = true,
    --- or a set of effect names, are the effects that land on it all the
    --- same, like on any enemy.
    function world:addMob(name, fields)
        local kind = (fields and fields.kind) or self.kinds[name]
        if not kind then
            kind = 1000 + self.nextKind
            self.nextKind = self.nextKind + 1
            self.kinds[name] = kind
        end
        local mob = {
            name = name,
            kind = kind,
            guid = string.format("Creature-0-1-2-3-%d-%010d", kind, self.nextMob),
            hostile = true, npc = true, auras = {}, engaged = false,
        }
        self.nextMob = self.nextMob + 1
        if fields then
            for key, value in pairs(fields) do
                mob[key] = value
            end
        end
        self.mobs[#self.mobs + 1] = mob
        return mob
    end

    --- Puts someone in your party, or in your raid with options.raid: a
    --- friendly player ten yards away who is not fighting. `fields` can say
    --- otherwise: engaged = true (in combat), distance = how many yards away,
    --- unchecked = true (the game's range test is not made for them), target =
    --- the mob they have targeted, subgroup = true (in a raid, they are in your
    --- own party of five and so go by a party name as well as a raid name).
    --- A member is not one of world.mobs: nothing you cast lands on them by
    --- itself, and they stay in their fight when you leave yours.
    function world:addPartyMember(name, fields)
        local member = {
            name = name, guid = string.format("Player-1-%08d", 100 + self.nextMember),
            hostile = false, npc = false, grouped = true, auras = {}, engaged = false, distance = 10,
        }
        self.nextMember = self.nextMember + 1
        if fields then
            for key, value in pairs(fields) do
                member[key] = value
            end
        end
        local prefix, first, last = "party", 1, 4
        if self.options.raid then
            prefix, first, last = "raid", 2, 40
        end
        if self.options.raid and member.subgroup then
            for i = 1, 4 do
                if not self.tokens["party" .. i] then
                    self.tokens["party" .. i] = member
                    member.partyToken = "party" .. i
                    break
                end
            end
        end
        for i = first, last do
            local token = prefix .. i
            if not self.tokens[token] then
                self.tokens[token] = member
                member.token = token
                self:fire("GROUP_ROSTER_UPDATE")
                return member
            end
        end
        error("the group is full")
    end

    --- Someone leaves your group. The names they went by are free for the
    --- next one to join.
    function world:removePartyMember(member)
        if self.tokens[member.token] == member then
            self.tokens[member.token] = nil
        end
        if member.partyToken and self.tokens[member.partyToken] == member then
            self.tokens[member.partyToken] = nil
        end
        member.grouped = false
        self:fire("GROUP_ROSTER_UPDATE")
    end

    function world:target(mob)
        self.tokens.target = mob
        self:fire("PLAYER_TARGET_CHANGED")
        if mob then
            Handover("target")
        end
    end

    --- The enemy the game picks by itself while nothing is targeted.
    function world:softTarget(mob)
        self.tokens.softenemy = mob
        self:fire("PLAYER_SOFT_ENEMY_CHANGED")
        if mob then
            Handover("softenemy")
        end
    end

    --- Gives a unit a nameplate. An enemy only gets one while the game is
    --- set to show enemy nameplates: with that off the wish is kept, and the
    --- nameplate comes when it is turned on.
    function world:showPlate(mob)
        if mob.plate then
            return mob.plate
        end
        mob.plated = true
        if mob.hostile and self.cvars.nameplateShowEnemies ~= "1" then
            return nil
        end
        for i = 1, 40 do
            local token = "nameplate" .. i
            if not self.tokens[token] then
                self.tokens[token] = mob
                mob.plate = token
                plateFrames[token] = plateFrames[token] or PlateFrame(token)
                self:fire("NAME_PLATE_UNIT_ADDED", token)
                Handover(token)
                return token
            end
        end
        error("out of nameplates")
    end

    function world:hidePlate(mob)
        local token = mob.plate
        mob.plated = nil
        if token then
            self.tokens[token] = nil
            mob.plate = nil
            self:fire("NAME_PLATE_UNIT_REMOVED", token)
        end
    end

    --- Turns the game's setting for enemy nameplates on or off, as the key
    --- for it does, in a fight or out of one. Off, every enemy's nameplate
    --- goes; on, the ones that were asked for (world:showPlate) come back.
    function world:setPlates(on)
        local value = on and "1" or "0"
        if self.cvars.nameplateShowEnemies == value then
            return
        end
        self.cvars.nameplateShowEnemies = value
        for _, mob in ipairs(self.mobs) do
            if mob.hostile then
                if not on and mob.plate then
                    local token = mob.plate
                    self.tokens[token] = nil
                    mob.plate = nil
                    self:fire("NAME_PLATE_UNIT_REMOVED", token)
                elseif on and mob.plated and not mob.plate and not mob.dead then
                    self:showPlate(mob)
                end
            end
        end
        if self.options.settingEvents ~= false then
            self:fire("CVAR_UPDATE", self.options.settingEvents == "secret" and Secret("nameplateShowEnemies")
                or "nameplateShowEnemies", value)
        end
    end

    --- Whether the game is set to show enemy nameplates.
    function world:platesShown()
        return self.cvars.nameplateShowEnemies == "1"
    end

    --- Puts the mouse over a unit, or with nil takes it off: the game tells
    --- when it comes over one, and says nothing when it leaves.
    function world:mouseover(mob)
        self.tokens.mouseover = mob
        if mob then
            self:fire("UPDATE_MOUSEOVER_UNIT")
        end
    end

    --- Makes a unit your focus, or with nil clears it.
    function world:focus(mob)
        self.tokens.focus = mob
        self:fire("PLAYER_FOCUS_CHANGED")
    end

    --- Someone in your group (from world:addPartyMember) targets a unit, or
    --- with nil nothing.
    function world:memberTarget(member, mob)
        member.target = mob
        self:fire("UNIT_TARGET", member.token)
        if member.partyToken then
            self:fire("UNIT_TARGET", member.partyToken)
        end
    end

    --- You walk into a dungeon ("party"), a raid ("raid") or back out into
    --- the open world ("none").
    function world:enterInstance(kind)
        self.instance = kind
        self:fire("PLAYER_ENTERING_WORLD")
    end

    function world:enterCombat()
        if not self.combat then
            self.combat = true
            self:fire("PLAYER_REGEN_DISABLED")
        end
    end

    function world:leaveCombat()
        if self.combat then
            self.combat = false
            for _, mob in pairs(self.mobs) do
                mob.engaged = false
            end
            self:fire("PLAYER_REGEN_ENABLED")
        end
    end

    --- Puts a debuff on a unit, or a buff when `helpful` is true. The unit is a
    --- mob, or world.player. `how` says how the effect behaves:
    ---   shared = true   a unit carries it once, whoever put it there: the
    ---                   next caster's takes the place of the last one's, as
    ---                   a new effect where it is another caster's and
    ---                   does not stack.
    ---                   Without it every caster has an effect of their own.
    ---   stacks = n      it can be on the unit up to n times over, and each
    ---                   application adds one
    ---   charges = n     it does not stack, and shows n where an effect that
    ---                   stacks shows how many times over it is there: what
    ---                   is left of it (see world:spendCharge). Applied
    ---                   again it has all n anew.
    ---   caster = name   which of the other players put it there, for an
    ---                   effect that is not yours: two of them each have one
    ---                   of their own
    ---   source = member the group member (from world:addPartyMember) who put
    ---                   it there, which the aura then says
    function world:applyAura(mob, name, duration, fromPlayer, spellId, helpful, how)
        local harmful = not helpful
        local mine = fromPlayer ~= false
        local shared = how and how.shared
        local most = how and how.stacks
        local caster = how and how.caster or nil
        local source = not mine and how and how.source or nil
        -- Recasting refreshes the same instance unless asked otherwise.
        for _, aura in ipairs(mob.auras) do
            if aura.name == name and (shared or (aura.fromPlayer == mine and aura.caster == caster))
                and aura.harmful == harmful then
                local replaced = self.options.refreshReplaces
                if not replaced and shared and not most and not (how and how.charges)
                    and not (aura.fromPlayer == mine and aura.caster == caster and aura.source == source) then
                    -- Another caster's takes the place of the one that is
                    -- there: a new effect, not the old one renewed. That is
                    -- how build 71139 reports it (one effect went and one
                    -- came), and an effect that stacks is renewed instead.
                    replaced = true
                end
                if replaced then
                    aura.auraInstanceID = self.nextAura
                    self.nextAura = self.nextAura + 1
                end
                aura.duration = duration
                aura.expirationTime = duration > 0 and self.clock + duration or 0
                aura.fromPlayer = mine -- it is the last caster's now
                aura.caster = caster
                aura.source = source
                aura.stat = how and how.stat or nil
                if most then
                    aura.stacks = math.min(most, (aura.stacks or 1) + 1)
                elseif how and how.charges then
                    aura.stacks = how.charges -- cast again: all its charges anew
                end
                if replaced == "twice" then
                    -- Two reports of one moment: the old effect going, the new one coming.
                    self:auraChanged(mob, "removed")
                    self:auraChanged(mob, "added")
                elseif replaced == "new first" then
                    self:auraChanged(mob, "added")
                    self:auraChanged(mob, "removed")
                else
                    self:auraChanged(mob, replaced and "replaced" or "updated")
                end
                return aura
            end
        end
        local aura = {
            name = name, spellId = spellId or 0, duration = duration,
            expirationTime = duration > 0 and self.clock + duration or 0,
            auraInstanceID = self.nextAura, harmful = harmful, fromPlayer = mine,
            -- An effect with charges shows how many are left where one
            -- that stacks shows how many times over it is there.
            stacks = (most and 1) or (how and how.charges) or nil, caster = caster, source = source,
            stat = how and how.stat or nil, -- what it changes besides (see world:statValue)
        }
        self.nextAura = self.nextAura + 1
        mob.auras[#mob.auras + 1] = aura
        self.justAdded = aura
        self:auraChanged(mob, "added")
        self.justAdded = nil
        return aura
    end

    --- One charge of an effect is used up (or `by` of them): the number on
    --- it goes down, and nothing else about it changes.
    function world:spendCharge(mob, name, by)
        for _, aura in ipairs(mob.auras) do
            if aura.name == name and aura.stacks then
                aura.stacks = aura.stacks - (by or 1)
                self:auraChanged(mob, "updated")
                return aura
            end
        end
        error("no effect with charges called " .. tostring(name), 2)
    end

    --- Puts a buff on a unit: world.player unless one is given.
    function world:applyBuff(name, duration, fromPlayer, mob)
        return self:applyAura(mob or self.player, name, duration, fromPlayer, nil, true)
    end

    function world:removeAura(mob, name)
        local removed = false
        for i = #mob.auras, 1, -1 do
            if mob.auras[i].name == name then
                table.remove(mob.auras, i)
                removed = true
            end
        end
        if removed then
            self:auraChanged(mob, "removed")
        end
    end

    function world:kill(mob)
        local had = #mob.auras > 0
        mob.dead = true
        mob.engaged = false
        mob.auras = {}
        if had then
            self:auraChanged(mob, "removed")
        end
    end

    --- The player dies, losing every aura, and comes back to life.
    function world:die()
        local had = #self.player.auras > 0
        self.player.auras = {}
        if had then
            self:auraChanged(self.player, "removed")
        end
        self:fire("PLAYER_DEAD")
        self:leaveCombat()
    end

    --- True for a unit that is immune to an effect by this name.
    local function Immune(mob, name)
        local immune = mob.immune
        if immune == true or (type(immune) == "table" and immune[name] == true) then
            return true
        end
        if mob.totem then
            local takes = mob.takes
            return not (takes == true or (type(takes) == "table" and takes[name] == true))
        end
        return false
    end

    --- True for a unit that turns an effect by this name away by itself while
    --- it takes the hit of the skill that leaves it (mob.shrugs = true for
    --- every effect, or a set of effect names): a creature immune to bleeding
    --- that a skill both strikes and makes bleed. The game turns away only
    --- that part of the skill, and says nothing of it.
    local function Shrugs(mob, name)
        local shrugs = mob.shrugs
        return shrugs == true or (type(shrugs) == "table" and shrugs[name] == true)
    end

    --- The game says what an attack or a spell just did to a unit: "IMMUNE",
    --- "MISS", "DODGE", "WOUND" and so on, with a `flag` for some of them
    --- ("CRITICAL"). It says so once for every unit token that points at
    --- the unit, and never whose attack it was. What an addon may read of it
    --- is options.combatWords.
    function world:said(mob, word, flag)
        local mode = options.combatWords
        if mode == "none" then
            return
        end
        local hidden = AurasHidden()
        local secret = hidden and mode == "secret"
        local tokens = {}
        if mob == self.player then
            tokens[#tokens + 1] = "player"
        end
        for token, other in pairs(self.tokens) do
            if other == mob then
                tokens[#tokens + 1] = token
            end
        end
        table.sort(tokens)
        world.wordsSent = (world.wordsSent or 0) + #tokens
        for _, token in ipairs(tokens) do
            for i = 1, #world.frames do
                local frame = world.frames[i]
                if frame.events.UNIT_COMBAT or frame.unitEvents.UNIT_COMBAT == token then
                    local handler = frame.scripts.OnEvent
                    if handler then
                        local ok, err = pcall(handler, frame, "UNIT_COMBAT", secret and Secret(token) or token,
                            secret and Secret(word) or word, secret and Secret(flag or "") or (flag or ""),
                            hidden and Secret(0) or 0, 1)
                        if not ok then
                            world.errors[#world.errors + 1] = tostring(err)
                        end
                    end
                end
            end
        end
    end

    --- The player casts a spell.
    --- opts: miss = true (nothing lands), travel = seconds before the effect
    --- lands, early = seconds the effect shows on the unit before the cast is
    --- announced, castTime = seconds between sent and success, noSent = true,
    --- fail = true (the cast is sent and then fails), hits = list of mobs an
    --- area spell reaches (default: every mob in a fight, yours or somebody
    --- else's, plus the target, short of the ones standing further off than
    --- the effect's `radius`),
    --- quiet = true (does not start combat).
    ---
    --- A debuff that leaves nothing on an enemy has the game say why (see
    --- world:said): "IMMUNE" for one that is immune to it (mob.immune), and
    --- for a miss "MISS", or opts.word ("DODGE", "PARRY", "RESIST"; false for
    --- no word at all). It says so in the frame of the cast, after the cast
    --- is announced; opts.said = "first" has it say so before that, and
    --- opts.said = seconds that much later.
    ---
    --- opts.open = true is the cast that begins a fight as build 71139 was
    --- seen to show it now and then: the cast is announced and its effect
    --- reported while effects can still be read, and the fight begins right
    --- after, in the same frame.
    ---
    --- A spell's effect = { duration, name, area, radius, extra, fromPlayer, buff,
    --- replaces, toggle, shared, stacks, party, sorts, strikes }. `strikes`
    --- marks a skill that hits the enemy as it leaves its effect there: the
    --- game says "WOUND" of each enemy the hit lands on, in the frame of the
    --- cast, whether or not the effect goes on too (see Shrugs). `sorts` holds the
    --- game's numbers, as keys, for the sorts of creature a skill works on
    --- that does not work on every sort (see world.sortOf): cast at any other
    --- it returns false and nothing happens. `radius` is how many yards
    --- around you an area effect reaches (mob.distance says how far off a mob is). `shared` and `stacks` are as
    --- world:applyAura has them, and `party` marks a buff that someone else's
    --- cast puts on you too (see world:partyCast). With buff = true it lands on the player, or on a
    --- friendly target when the spell is helpful and not selfOnly, and removes
    --- the buff named by `replaces` (two stances cannot be up together). With
    --- toggle = true, casting it while its effect is up takes the effect away.
    function world:cast(spellID, opts)
        opts = opts or {}
        local data = assert(self.spells[spellID], "unknown spell " .. tostring(spellID))
        local castID = "Cast-3-0-0-0-" .. spellID .. "-" .. self.nextCast
        self.nextCast = self.nextCast + 1
        local target = self.tokens.target
        local shownID = spellID

        -- A skill that only works on some sorts of creature (effect.sorts:
        -- the game's number for each as a key) cannot be cast at one of
        -- another sort: the game says "Invalid target", and nothing at all
        -- is cast.
        local sorts = data.effect and not data.effect.buff and data.effect.sorts
        if sorts and not data.effect.area then
            local aim = opts.on or target
            if aim and not sorts[self.sortOf(aim)] then
                self.invalid = (self.invalid or 0) + 1
                return false
            end
        end

        if not opts.noSent then
            self:fire("UNIT_SPELLCAST_SENT", "player", target and target.name or "", castID, shownID)
        end
        if opts.castTime then
            self:advance(opts.castTime)
        end
        if opts.fail then
            self:fire("UNIT_SPELLCAST_FAILED", "player", castID, shownID)
            return
        end

        local effect = data.effect
        local function Victims()
            local victims
            if effect.buff then
                local friend = target and not target.hostile and not target.dead
                    and data.helpful and not data.selfOnly
                victims = { opts.on or (friend and target) or self.player }
            elseif effect.area then
                victims = opts.hits
                if not victims then
                    victims = {}
                    for _, mob in pairs(self.mobs) do
                        -- One that stands further off than the effect reaches is not hit.
                        local near = not (effect.radius and type(mob.distance) == "number"
                            and mob.distance > effect.radius)
                        if not mob.dead and (mob.engaged or mob.busy or mob == target) and near then
                            victims[#victims + 1] = mob
                        end
                    end
                end
            else
                victims = { opts.on or target }
            end
            if effect.area and not effect.buff then
                -- A totem is passed by: not hit, and nothing is said of it.
                local reached = {}
                for i = 1, #victims do
                    local mob = victims[i]
                    -- So is a creature of a sort the skill does not work on.
                    if not (mob.totem and Immune(mob, effect.name or data.name))
                        and not (sorts and not sorts[self.sortOf(mob)]) then
                        reached[#reached + 1] = mob
                    end
                end
                victims = reached
            end
            return victims
        end
        --- What the game says of the cast, for each enemy it left nothing on.
        local function Words()
            if not effect or effect.buff or opts.word == false then
                return
            end
            local name = effect.name or data.name
            local victims = Victims()
            for i = 1, #victims do
                local mob = victims[i]
                if mob and not mob.dead and mob.hostile then
                    if Immune(mob, name) then
                        self:said(mob, "IMMUNE")
                    elseif opts.miss then
                        self:said(mob, opts.word or "MISS")
                    elseif effect.strikes then
                        self:said(mob, "WOUND") -- its hit lands, whether or not its effect goes on as well
                    end
                end
            end
        end
        local function Land()
            if not effect or opts.miss then
                return
            end
            local victims = Victims()
            for _, mob in ipairs(victims) do
                local name = effect.name or data.name
                if mob and not mob.dead and not (not effect.buff and (Immune(mob, name) or Shrugs(mob, name))) then
                    if effect.replaces then
                        self:removeAura(mob, effect.replaces)
                    end
                    if mob.busy and mob.hostile and not effect.buff then
                        mob.engaged = true -- it was fighting somebody else: now it has a quarrel with you as well
                    end
                    local up = false
                    for _, aura in ipairs(mob.auras) do
                        up = up or aura.name == name
                    end
                    if effect.toggle and up then
                        self:removeAura(mob, name)
                    else
                        self:applyAura(mob, name, effect.duration, effect.fromPlayer, effect.spellId or spellID,
                            effect.buff, effect)
                    end
                    if effect.extra then
                        self:applyAura(mob, effect.extra, effect.duration, nil, nil, effect.buff)
                    end
                end
            end
        end

        if not opts.quiet and (data.harmful or (effect and effect.area)) then
            if target and target.hostile and not target.dead then
                target.engaged = true
            end
            if opts.hits then
                for _, mob in ipairs(opts.hits) do
                    mob.engaged = true
                end
            end
            if not opts.open then
                self:enterCombat()
            end
        end

        if opts.early then
            Land()
            self:advance(opts.early)
        end

        if opts.said == "first" then
            Words()
        end
        self:fire("UNIT_SPELLCAST_SUCCEEDED", "player", castID, shownID)
        if type(opts.said) == "number" then
            self.effects[#self.effects + 1] = { at = self.clock + opts.said, run = Words }
        elseif opts.said ~= "first" then
            Words()
        end

        if opts.early then
            return
        end
        if opts.travel and opts.travel > 0 then
            self.effects[#self.effects + 1] = { at = self.clock + opts.travel, run = Land }
        else
            Land()
        end
        if opts.open and not opts.quiet and (data.harmful or (effect and effect.area)) then
            self:enterCombat()
        end
    end

    --- Sends UNIT_SPELLCAST_SUCCEEDED for someone in your group, once for each
    --- unit token they go by. What the client lets an addon read of it is
    --- options.groupCasts.
    local function SendCastEvent(member, castID, spellID)
        local mode = options.groupCasts
        if mode == "none" then
            return
        end
        local hidden = mode == "sealed" or (mode == "secret" and AurasHidden())
        local tokens = {}
        for token, other in pairs(world.tokens) do
            if other == member then
                tokens[#tokens + 1] = token
            end
        end
        table.sort(tokens)
        world.groupCastsSent = (world.groupCastsSent or 0) + #tokens
        for _, token in ipairs(tokens) do
            for i = 1, #world.frames do
                local frame = world.frames[i]
                if frame.events.UNIT_SPELLCAST_SUCCEEDED or frame.unitEvents.UNIT_SPELLCAST_SUCCEEDED == token then
                    local handler = frame.scripts.OnEvent
                    if handler then
                        local ok, err
                        if hidden then
                            ok, err = pcall(handler, frame, "UNIT_SPELLCAST_SUCCEEDED", Secret(token), Secret(castID),
                                Secret(spellID))
                        else
                            ok, err = pcall(handler, frame, "UNIT_SPELLCAST_SUCCEEDED", token, castID, spellID)
                        end
                        if not ok then
                            world.errors[#world.errors + 1] = tostring(err)
                        end
                    end
                end
            end
        end
    end

    --- Someone in your group (from world:addPartyMember) casts a spell. Whatever
    --- it leaves is theirs, not yours.
    --- opts: miss = true (nothing lands), on = the mob it goes to (default: the
    --- one they have targeted, member.target), hits = the mobs an area spell
    --- reaches, or the units a buff reaches (default for an area spell: their
    --- target and every mob in the fight; for a buff marked `party`: you; for
    --- any other buff: only they themselves), first = "effect" (the effect
    --- shows on the unit before the cast is announced, in the same frame),
    --- travel = seconds before the effect lands, lasts = how long the effect
    --- lasts (default: member.lasts[its name], for a member whose effects
    --- last longer or less long than yours, and else as long as yours).
    function world:partyCast(member, spellID, opts)
        opts = opts or {}
        local data = assert(self.spells[spellID], "unknown spell " .. tostring(spellID))
        local castID = "Cast-3-0-0-0-" .. spellID .. "-" .. self.nextCast
        self.nextCast = self.nextCast + 1
        local effect = data.effect
        local target = opts.on or member.target

        local function Land()
            if not effect or opts.miss then
                return
            end
            local victims = opts.hits
            if not victims then
                if effect.buff then
                    victims = { effect.party and self.player or member }
                elseif effect.area then
                    victims = {}
                    for _, mob in pairs(self.mobs) do
                        if not mob.dead and (mob.engaged or mob == target) then
                            victims[#victims + 1] = mob
                        end
                    end
                else
                    victims = { target }
                end
            end
            local name = effect.name or data.name
            local lasts = opts.lasts or (member.lasts and member.lasts[name]) or effect.duration
            local how = { shared = effect.shared, stacks = effect.stacks, caster = effect.caster, source = member,
                stat = effect.stat }
            for _, mob in ipairs(victims) do
                if mob and not mob.dead then
                    if not effect.buff and Immune(mob, name) then
                        self:said(mob, "IMMUNE") -- the game does not say whose cast that was
                    else
                        if effect.replaces then
                            self:removeAura(mob, effect.replaces) -- the two will not go on a unit together
                        end
                        self:applyAura(mob, name, lasts, false, effect.spellId or spellID, effect.buff, how)
                    end
                end
            end
        end

        if opts.first == "effect" then
            Land()
        end
        SendCastEvent(member, castID, spellID)
        if opts.miss and effect and not effect.buff and target and target.hostile and not target.dead then
            self:said(target, opts.word or "MISS") -- the game's word for it, as for a miss of yours
        end
        if opts.first == "effect" then
            return
        end
        if opts.travel and opts.travel > 0 then
            self.effects[#self.effects + 1] = { at = self.clock + opts.travel, run = Land }
        else
            Land()
        end
    end

    ----------------------------------------------------------------------------
    -- Looking at the result
    ----------------------------------------------------------------------------

    local CORNERS = {
        TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 },
        RIGHT = { 1, 0.5 }, BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 },
    }

    --- One side of a region from what holds it: the places of up to three
    --- of its lines (near edge, middle, far edge) and its size.
    local function Span(held, size)
        local first, second
        for _, share in ipairs({ 0, 0.5, 1 }) do
            if held[share] then
                if not first then
                    first = share
                elseif not second then
                    second = share
                end
            end
        end
        if not first then
            return nil
        end
        if second then
            size = (held[second] - held[first]) / (second - first)
        elseif not size then
            return nil
        end
        local near = held[first] - first * size
        return near, near + size
    end

    -- Regions whose place is given, while one is being looked at.
    local given = {}

    --- Where a region is on the pretend screen: left, bottom, right, top; nil
    --- when its anchors and size do not say. A hidden region that gives up
    --- its room is only the corner it is held by.
    local function Rect(region, depth)
        depth = depth or 0
        if depth > 40 then
            return nil
        end
        local fixed = given[region]
        if fixed then
            return fixed[1], fixed[2], fixed[3], fixed[4]
        end
        local base = rawget(region, "parent") or rawget(region, "owner")
        local over = rawget(region, "allPoints")
        local left, bottom, right, top
        local points = rawget(region, "points")
        if over then
            local target = type(over) == "table" and over or base
            if not target then
                return nil
            end
            left, bottom, right, top = Rect(target, depth + 1)
        elseif not points or #points == 0 then
            if base then
                return nil
            end
            return 0, 0, env.GetScreenWidth(), env.GetScreenHeight()
        else
            local across, up = {}, {}
            for i = 1, #points do
                local anchor = points[i]
                local point, a, b, c, d = anchor[1], anchor[2], anchor[3], anchor[4], anchor[5]
                local target, to, x, y
                if type(a) == "number" then
                    target, to, x, y = base, point, a, b or 0
                elseif type(b) == "string" then
                    target, to, x, y = a, b, c or 0, d or 0
                else
                    target, to, x, y = a or base, point, b or 0, c or 0
                end
                if not target then
                    return nil
                end
                local l, b2, r, t = Rect(target, depth + 1)
                if not l then
                    return nil
                end
                across[CORNERS[point][1]] = l + (r - l) * CORNERS[to][1] + x
                up[CORNERS[point][2]] = b2 + (t - b2) * CORNERS[to][2] + y
            end
            left, right = Span(across, rawget(region, "width"))
            bottom, top = Span(up, rawget(region, "height"))
        end
        if not left or not bottom then
            return nil
        end
        if rawget(region, "collapses") and rawget(region, "shown") == false then
            local corner = CORNERS[points and points[1] and points[1][1] or "TOPLEFT"]
            local x, y = left + (right - left) * corner[1], bottom + (top - bottom) * corner[2]
            return x, y, x, y
        end
        return left, bottom, right, top
    end

    local ICONS = { Check = "check", Partial = "partial", Cross = "cross" }

    --- What is to be seen at the icon's place on a button: "check", "partial",
    --- "cross", or nil for nothing. That is the addon's own icon, or what the
    --- game's own display draws there in its stead, or the art the addon has
    --- under it for the game to uncover. Art is not to be seen while it or a
    --- frame it is on is hidden, or while it has no room. Two things to be
    --- seen at once read as both, as in "check+cross".
    function world:icon(buttonName)
        local place = self:overlay(buttonName)
        if not place or not Seen(place) then
            return nil
        end
        given = { [place] = { 0, 0, rawget(place, "width") or 1, rawget(place, "height") or 1 } }
        local found, names = {}, {}
        local function Walk(frame)
            if not rawget(frame, "shown") then
                return
            end
            for _, texture in ipairs(rawget(frame, "textures") or {}) do
                if texture.shown ~= false and texture.path then
                    local left, bottom, right, top = Rect(texture)
                    if not left or (right - left > 0.01 and top - bottom > 0.01) then
                        local path = tostring(texture.path)
                        local art = ICONS[path:match("([^\\]+)%.tga$")] or ("unknown:" .. path)
                        if not found[art] then
                            found[art] = true
                            names[#names + 1] = art
                        end
                    end
                end
            end
            for _, child in ipairs(rawget(frame, "children") or {}) do
                Walk(child)
            end
        end
        Walk(place)
        given = {}
        table.sort(names)
        return #names > 0 and table.concat(names, "+") or nil
    end

    function world:overlay(buttonName)
        local button = env[buttonName]
        for i = 1, #self.frames do
            local frame = self.frames[i]
            if frame.parent == button and #frame.textures > 0 then
                return frame
            end
        end
        return nil
    end

    function world:slash(text)
        env.SlashCmdList["STATUSEFFICIENCY"](text)
    end

    --- Clicks a button the way the mouse would. A widget that is not on screen
    --- cannot be clicked, and a disabled one ignores the click.
    function world:click(button)
        assert(type(button) == "table" and button.scripts, "that is not a widget")
        if not button:IsVisible() then
            error("that widget is not on screen", 2)
        end
        if button.IsEnabled and not button:IsEnabled() then
            return
        end
        Run(button, "OnMouseDown", "LeftButton")
        Run(button, "OnMouseUp", "LeftButton")
        if button.frameType == "CheckButton" then
            button.checked = not button.checked -- the game flips the box before the script runs
        end
        assert(button.scripts.OnClick, "that widget has no click handler")
        Run(button, "OnClick", "LeftButton")
    end

    --- Puts the mouse over a widget. Returns the tooltip's title and its lines.
    function world:hover(widget)
        if not widget:IsVisible() then
            error("that widget is not on screen", 2)
        end
        Run(widget, "OnEnter")
        return self.tooltip, self.tooltipLines
    end

    function world:unhover(widget)
        Run(widget, "OnLeave")
    end

    --- Types into an edit box and presses Enter.
    function world:type(box, text)
        if not box:IsVisible() then
            error("that edit box is not on screen", 2)
        end
        box:SetFocus()
        box:SetText(text)
        Run(box, "OnEnterPressed")
    end

    --- Presses Escape in an edit box.
    function world:escape(box)
        Run(box, "OnEscapePressed")
    end

    --- Drags a slider's thumb to a value.
    function world:slide(slider, value)
        if not slider:IsVisible() then
            error("that slider is not on screen", 2)
        end
        value = math.max(slider.low or 0, math.min(slider.high or 0, value))
        if slider.value ~= value then
            slider.value = value
            Run(slider, "OnValueChanged", value, true)
        end
    end

    --- Turns the mouse wheel over a frame: 1 is one notch up, -1 one down.
    function world:wheel(frame, delta)
        if not frame:IsVisible() then
            error("that frame is not on screen", 2)
        end
        assert(frame.mouseWheel, "that frame does not take the mouse wheel")
        Run(frame, "OnMouseWheel", delta)
    end

    --- Drags a movable frame, leaving it anchored the way the client leaves it.
    function world:drag(frame, point, relativePoint, x, y)
        Run(frame, "OnDragStart", "LeftButton")
        frame.points = { { point, env.UIParent, relativePoint, x, y } }
        frame.point = frame.points[1]
        Run(frame, "OnDragStop")
    end

    --- Opens the game's Options window on the addon's panel, the way
    --- SettingsPanelMixin:DisplayLayout does.
    function world:openSettings()
        local category = assert(self.settings.addons[1], "the addon registered no settings panel")
        if not self.settingsPanel then
            self.settingsPanel = env.CreateFrame("Frame", nil, env.UIParent)
            self.settingsPanel:Hide()
            self.settingsCanvas = env.CreateFrame("Frame", nil, self.settingsPanel)
            local page = options.settingsPage or { 665, 601 }
            self.settingsCanvas:SetSize(page[1], page[2])
            self.settingsCanvas:Hide()
        end
        self.settingsPanel:Show()
        local frame = category.frame
        frame:SetParent(self.settingsCanvas)
        frame:ClearAllPoints()
        frame:SetAllPoints(self.settingsCanvas)
        frame:Show()
        if frame.OnRefresh then
            frame:OnRefresh()
        end
        self.settingsCanvas:Show()
        return frame
    end

    --- Moves the Options window on to another page.
    function world:leaveSettings()
        local frame = self.settings.addons[1].frame
        frame:SetParent(nil)
        frame:ClearAllPoints()
        frame:Hide()
        self.settingsCanvas:Hide()
    end

    --- Closes the Options window with whatever page it was on.
    function world:closeSettings()
        self.settingsPanel:Hide()
    end

    --- Everything printed so far, as one string; clears the buffer.
    function world:drain()
        local text = table.concat(self.output, "\n")
        self.output = {}
        return text
    end

    --- Loads the addon the way the client would: the files in the TOC, in order.
    function world:load(saved)
        local folder = REPO .. "/StatusEfficiency/"
        local ns = {}
        self.ns = ns
        rawset(env, "StatusEfficiencyDB", saved)

        -- From here on, note every global the addon creates and every global it
        -- reads that does not exist.
        self.globalWrites, self.globalMisses = {}, {}
        setmetatable(env, {
            __index = function(_, key)
                self.globalMisses[key] = true
                return nil
            end,
            __newindex = function(tbl, key, value)
                self.globalWrites[key] = true
                rawset(tbl, key, value)
            end,
        })
        self.leaks = {}
        local function Scan(value, where, depth)
            if secretValues[value] then
                self.leaks[#self.leaks + 1] = where
            elseif type(value) == "table" and depth < 3 and getmetatable(value) == nil then
                for key, inner in pairs(value) do
                    Scan(key, where, depth + 1)
                    Scan(inner, where, depth + 1)
                end
            end
        end
        local function Pack(...)
            return { n = select("#", ...), ... }
        end
        local function Watch(name, fn)
            return function(...)
                local results = Pack(fn(...))
                for i = 1, results.n do
                    Scan(results[i], "ns." .. name, 0)
                end
                return unpack(results, 1, results.n)
            end
        end

        for line in io.lines(folder .. "StatusEfficiency.toc") do
            line = line:gsub("%s+$", "")
            if line ~= "" and line:sub(1, 2) ~= "##" then
                local chunk = assert(loadfile(folder .. line))
                setfenv(chunk, env)
                chunk("StatusEfficiency", ns)
                if line == "Data.lua" and options.spellData ~= "real" then
                    -- The game's own data knows real skills by their ids,
                    -- which scenarios give their own made-up skills too: a
                    -- scenario has the data it brings (`spellData`), or none.
                    ns.SpellData = options.spellData or {}
                end
                if line == "Compat.lua" then
                    -- Nothing secret may leave the guarded layer.
                    for name, value in pairs(ns) do
                        if type(value) == "function" and name ~= "Log" and name ~= "MarkDirty" then
                            ns[name] = Watch(name, value)
                        end
                    end
                end
            end
        end
        self:fire("ADDON_LOADED", "StatusEfficiency")
        self:fire("PLAYER_LOGIN")
        self:fire("PLAYER_ENTERING_WORLD", true, false)
        self:fire("SPELLS_CHANGED")
        self:advance(0.5)
        return ns
    end

    return world
end

return Mock
