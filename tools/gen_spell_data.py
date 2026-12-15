"""Builds StatusEfficiency/Data.lua: what WoW Forever's own spell tables say each
player skill leaves behind, for the addon to start from instead of learning it
all in play.

  python3 -I tools/gen_spell_data.py <folder of tables> [--report <file>] [--out <file>]

The tables are the game client's own (DB2) files, as wago.tools publishes them
for each build of the game: https://wago.tools/db2/<Table>/csv?build=<build>,
saved as <Table>.csv. Product "wowf" is WoW Forever; its newest build is in
https://wago.tools/api/builds. Needed: SpellName, SpellEffect, SpellMisc,
SpellDuration, SpellAuraOptions, SpellRadius, SpellTargetRestrictions,
SpellCategories, SkillLineAbility, SkillLine, Talent, and builds.json (the
build list, for the build number) if there is one.

Each skill gets one short code (see "The game's own data" in Spells.lua):

  N    nothing: every effect is over at once (damage, healing, power, an
       interrupt and the like). The addon never gives it an icon by itself.
  E    a debuff on the enemy it is cast at
  A    a debuff on the enemies around you or where it lands
  S    a buff on you
  F    a buff on the friend it is cast at (or on you)
  P    a buff on you and your group around you

then the effect's length in seconds (none: not known), and "i" for one that
lasts until it is taken off, "x<n>" for one that stacks n times, "r<yards>" for
how far an area effect reaches, "t" where the effect is put on by a second
spell the skill sets off (its name may differ from the skill's), and
"k<number>" for a debuff that only goes on some sorts of creature: the
table's own figure (SpellTargetRestrictions.TargetCreatureType), which is 1
for beasts, 2 for dragonkin, 4 for demons, 8 for elementals, 16 for giants,
32 for undead, 64 for humanoids, 128 for critters and so on (two to the power
of the sort's number in CreatureType, less one), added up. Hibernate has 3.
It is only written for a debuff on an enemy: of a skill for your pet the
figure says what the pet must be, which is nothing the addon judges.

"w" marks a debuff on the enemy a skill is cast at, where the same skill
strikes that enemy for damage (SpellEffect.Effect 2, 17, 31, 58 or 121) and
the effect has a nature of its own (SpellEffect.EffectMechanic: bleeding,
being slowed and so on) while the skill as a whole has none
(SpellCategories.Mechanic 0). A creature immune to that nature takes the hit
and turns the effect away by itself, and the game says nothing of it: it says
"immune" only of a whole skill turned away. A druid's Rake is one; a warrior's
Rend, which is a bleeding as a whole, is not. It comes before "k".

"r" is the radius the tables give the effect, measured from where it starts:
from you for a shout, from where it lands for a skill that is thrown or aimed
at an enemy. The tables read here do not tell the two apart, so the addon
does: it takes the figure as a reach around you only for a skill whose own
range is no longer than that (Spells:Reach in Spells.lua).

A skill that does something the tables cannot say for sure (a "dummy" or
"script" effect, which the server works out itself, a summon, a pet's effect,
an area on the ground) and leaves no effect the tables do show is left out,
and the addon judges it as before. So is a passive skill, and one that is
channelled: its effect lasts only while you keep casting it.

The run stops with an error when a skill whose answer is certain (KNOWN below)
comes out differently: then the tables have changed shape, or this reading of
them is wrong. Needs nothing but Python 3.
"""
import argparse
import csv
import json
import os
import re
import sys

csv.field_size_limit(1 << 24)

# Spell effect kinds (SpellEffect.Effect) as the client's tables number them.
APPLY_AURA = 6
PERSISTENT_AREA_AURA = 27  # an area on the ground that puts its effect on whoever stands in it
AREA_AURA_PARTY = 35  # an aura around the caster for the group (paladin auras)
AREA_AURA_RAID = 65
AREA_AURA_PET = 119
AREA_AURA_FRIEND = 128
AREA_AURA_ENEMY = 129
AREA_AURA_OWNER = 143
AURA_EFFECTS = {
    APPLY_AURA,
    PERSISTENT_AREA_AURA,
    AREA_AURA_PARTY,
    AREA_AURA_RAID,
    AREA_AURA_PET,
    AREA_AURA_FRIEND,
    AREA_AURA_ENEMY,
    AREA_AURA_OWNER,
}
# Effects that only set off another spell, whose own effects then count.
TRIGGER_EFFECTS = {32, 64, 142}  # trigger missile, trigger spell, trigger spell with value
# Effects that strike the unit for damage.
DAMAGE_EFFECTS = {2, 17, 31, 58, 121}  # school damage, weapon damage (no school, percent, plain, normalized)
# Effects that are over the moment they happen and leave nothing on anyone.
INSTANT_EFFECTS = {
    2,  # school damage
    7,  # environmental damage
    8,  # power drain
    9,  # health leech
    10,  # heal
    17,  # weapon damage, no school
    19,  # extra attacks
    29,  # leap (Blink)
    30,  # energize (power gained)
    31,  # weapon damage, percent
    38,  # dispel
    58,  # weapon damage
    62,  # power burn
    63,  # threat
    67,  # heal max health
    68,  # interrupt cast
    96,  # charge
    121,  # normalized weapon damage
    136,  # heal a share of the most health
}

# Who an effect lands on (SpellEffect.ImplicitTarget), as the tables number them.
TARGET_SELF = {1}  # the caster
TARGET_PET = {5}
TARGET_ENEMY = {6}  # the enemy the skill is cast at
TARGET_ENEMIES = {15, 16, 24, 28, 54, 104}  # enemies around the caster, where it lands, in a cone
TARGET_FRIEND = {21, 25, 35, 57, 153}  # the friend (or any unit) it is cast at, a party member, a class of the raid
TARGET_GROUP = {20, 30, 31, 33, 34, 37, 45, 56, 61}  # the caster's group or raid, friends around

ATTR0_PASSIVE = 0x40
ATTR0_HIDDEN = 0x80  # never shown: not in the spellbook, no aura icon
ATTR1_CHANNELLED = 0x04 | 0x40  # its effects last only while you keep casting it

# Kinds of aura (SpellEffect.EffectAura) that are the workings of a spell, not
# an effect anyone would want an icon for: the "periodic dummy" a ground spell
# such as Blizzard or Consecration keeps on its caster while it burns, and a
# mount. A spell that has one is not known for sure.
WORKINGS_AURAS = {
    78,  # mounted
    226,  # periodic dummy
}

CLASS_SKILLS = 7  # SkillLine.CategoryID of the class skill lines

# Skills whose answer is certain from play (its player's saved files, 2026-11-26 to
# 2026-12-09) or plainly from what the skill is. Name -> the letter it must
# get, or None for one that must be left out. Checked against every rank
# found under that name.
KNOWN = {
    "Wrath": "N",
    "Heroic Strike": "N",
    "Cleave": "N",
    "Overpower": "N",
    "Maul": "N",
    "Pummel": "N",
    "Moonfire": "E",
    "Rend": "E",
    "Sunder Armor": "E",
    "Hamstring": "E",
    "Mocking Blow": "E",
    "Charge": "E",
    "Entangling Roots": "E",
    "Thunder Clap": "A",
    "Demoralizing Shout": "A",
    "Demoralizing Roar": "A",
    "Intimidating Shout": "A",
    "Challenging Shout": "A",
    "Battle Shout": "P",
    "Bloodrage": "S",
    "Retaliation": "S",
    "Death Wish": "S",
    "Rejuvenation": "F",
    "Mark of the Wild": "F",
}

# Skills that are certain to strike the enemy as they leave their effect,
# where the effect alone can be turned away ("w" above), or not. Name -> True
# or False, checked against every rank found under that name that gets an E.
KNOWN_WORDLESS = {
    "Rake": True,  # bleeding: a water elemental was seen to take the hit and not the effect (2026-12-15)
    "Hamstring": True,  # being slowed
    "Rend": False,  # a bleeding as a whole: the game says "immune"
    "Moonfire": False,  # its effect has no nature of its own
    "Mortal Strike": False,
    "Sunder Armor": False,  # strikes for nothing
}

# And the sorts of creature a skill is certain to work on alone, as the tables
# figure them (see "k" above): 0 for a skill that works on every sort.
KNOWN_SORTS = {
    "Hibernate": 3,  # beasts and dragonkin
    "Sap": 64,  # humanoids
    "Shackle Undead": 32,
    "Rend": 0,
    "Moonfire": 0,
    "Sunder Armor": 0,
    "Thunder Clap": 0,
    "Demoralizing Roar": 0,
}

CODE_KIND = {"E": "debuff", "A": "debuff", "S": "buff", "F": "buff", "P": "buff"}


def rows(folder, name):
    path = os.path.join(folder, name + ".csv")
    with open(path, newline="", encoding="utf-8") as handle:
        return list(csv.DictReader(handle))


def num(value, default=0):
    if value is None or value == "":
        return default
    try:
        return int(value)
    except ValueError:
        return float(value)


def build_of(folder):
    path = os.path.join(folder, "builds.json")
    if not os.path.exists(path):
        return None
    with open(path, encoding="utf-8") as handle:
        builds = json.load(handle)
    found = []
    for entry in builds.get("wowf", []) if isinstance(builds, dict) else []:
        version = entry.get("version") if isinstance(entry, dict) else None
        if isinstance(version, str) and version.startswith("1.60."):
            found.append(version)
    if not found:
        return None
    return max(found, key=lambda v: tuple(int(p) for p in v.split(".")))


class Tables:
    def __init__(self, folder):
        self.names = {num(r["ID"]): r["Name_lang"] for r in rows(folder, "SpellName")}
        self.effects = {}
        for r in rows(folder, "SpellEffect"):
            if num(r.get("DifficultyID")) != 0:
                continue
            self.effects.setdefault(num(r["SpellID"]), []).append(r)
        for effects in self.effects.values():
            effects.sort(key=lambda r: num(r["EffectIndex"]))
        self.misc = {}
        for r in rows(folder, "SpellMisc"):
            if num(r.get("DifficultyID")) == 0:
                self.misc[num(r["SpellID"])] = r
        self.durations = {num(r["ID"]): num(r["Duration"]) for r in rows(folder, "SpellDuration")}
        self.stacks = {}
        for r in rows(folder, "SpellAuraOptions"):
            if num(r.get("DifficultyID")) == 0:
                self.stacks[num(r["SpellID"])] = num(r["CumulativeAura"])
        self.radii = {num(r["ID"]): num(r["Radius"]) for r in rows(folder, "SpellRadius")}
        self.sorts = {}
        for r in rows(folder, "SpellTargetRestrictions"):
            if num(r.get("DifficultyID")) == 0 and num(r["TargetCreatureType"]) > 0:
                self.sorts[num(r["SpellID"])] = num(r["TargetCreatureType"])
        self.mechanics = {}
        for r in rows(folder, "SpellCategories"):
            if num(r.get("DifficultyID")) == 0:
                self.mechanics[num(r["SpellID"])] = num(r["Mechanic"])
        self.skill_lines = {num(r["ID"]): r for r in rows(folder, "SkillLine")}
        self.abilities = rows(folder, "SkillLineAbility")
        self.talents = rows(folder, "Talent")

    def attributes(self, spell):
        misc = self.misc.get(spell)
        return num(misc["Attributes_0"]) if misc else 0

    def seconds(self, spell):
        """How long the spell's effect lasts: seconds, "i" for until taken off, None when not said."""
        misc = self.misc.get(spell)
        index = num(misc["DurationIndex"]) if misc else 0
        if index == 0 or index not in self.durations:
            return None
        ms = self.durations[index]
        if ms < 0:
            return "i"
        if ms == 0:
            return None
        return ms / 1000

    def player_spells(self):
        """Every skill a player of any class can have: those on a class's skill lines, and talents."""
        spells = set()
        for r in self.abilities:
            line = self.skill_lines.get(num(r["SkillLine"]))
            if line and num(line["CategoryID"]) == CLASS_SKILLS:
                spells.add(num(r["Spell"]))
        for r in self.talents:
            for i in range(9):
                spell = num(r.get("SpellRank_%d" % i))
                if spell:
                    spells.add(spell)
        return spells


def landing(effect):
    """Who an aura effect lands on: "enemy", "enemies", "self", "friend", "group", or None when unsure."""
    kind = num(effect["Effect"])
    targets = {num(effect.get("ImplicitTarget_0")), num(effect.get("ImplicitTarget_1"))} - {0}
    if kind in (PERSISTENT_AREA_AURA, AREA_AURA_ENEMY) or targets & TARGET_ENEMIES:
        return "enemies"
    if kind in (AREA_AURA_PET, AREA_AURA_OWNER) or targets & TARGET_PET:
        return None
    if targets & TARGET_ENEMY:
        return "enemy"
    if kind in (AREA_AURA_PARTY, AREA_AURA_RAID, AREA_AURA_FRIEND) or targets & TARGET_GROUP:
        return "group"
    if targets & TARGET_FRIEND:
        return "friend"
    if targets & TARGET_SELF:
        return "self"
    return None


def reach(tables, effect):
    yards = [tables.radii.get(num(effect.get("EffectRadiusIndex_%d" % i)), 0) for i in (0, 1)]
    yards = [y for y in yards if y and y > 0]
    return max(yards) if yards else None


def read_spell(tables, spell, depth=0, seen=None):
    """What one spell leaves: a list of auras (where, seconds, stacks, reach, triggered) and
    whether every other effect is over at once. None for a spell the tables cannot answer for."""
    seen = seen or set()
    if spell in seen or depth > 2:
        return None
    seen = seen | {spell}
    effects = tables.effects.get(spell)
    if not effects:
        return None
    hidden = tables.attributes(spell) & ATTR0_HIDDEN
    auras, sure = [], True
    for effect in effects:
        kind = num(effect["Effect"])
        if kind in AURA_EFFECTS:
            where = landing(effect)
            if where is None or hidden or num(effect.get("EffectAura")) in WORKINGS_AURAS:
                sure = False
                continue
            auras.append({
                "where": where,
                "seconds": tables.seconds(spell),
                "stacks": tables.stacks.get(spell, 0),
                "reach": reach(tables, effect) if where == "enemies" else None,
                "triggered": depth > 0,
            })
        elif kind in TRIGGER_EFFECTS:
            inner = read_spell(tables, num(effect["EffectTriggerSpell"]), depth + 1, seen)
            if inner is None:
                sure = False
                continue
            inner_auras, inner_sure = inner
            auras.extend(inner_auras)
            sure = sure and inner_sure
        elif kind not in INSTANT_EFFECTS:
            sure = False
    return auras, sure


def wordless(tables, spell):
    """True for a skill that strikes the enemy it is cast at and leaves an effect there whose own nature
    (and not the skill's as a whole) a creature can be immune to: see "w" above."""
    if tables.mechanics.get(spell, 0) != 0:
        return False
    strikes, apart = False, False
    for effect in tables.effects.get(spell, []):
        kind = num(effect["Effect"])
        targets = {num(effect.get("ImplicitTarget_0")), num(effect.get("ImplicitTarget_1"))}
        if kind in DAMAGE_EFFECTS and targets & TARGET_ENEMY:
            strikes = True
        elif kind in AURA_EFFECTS and landing(effect) == "enemy" and num(effect.get("EffectMechanic")) != 0:
            apart = True
    return strikes and apart


def code_for(tables, spell):
    """The code of one skill, or None to leave it out."""
    if tables.attributes(spell) & ATTR0_PASSIVE:
        return None
    misc = tables.misc.get(spell)
    if misc and num(misc.get("Attributes_1")) & ATTR1_CHANNELLED:
        return None
    read = read_spell(tables, spell)
    if read is None:
        return None
    auras, sure = read
    if not auras:
        return "N" if sure else None
    for letter, places in (("A", {"enemies"}), ("E", {"enemy"}), ("F", {"friend"}), ("P", {"group"}), ("S", {"self"})):
        chosen = [a for a in auras if a["where"] in places]
        if not chosen:
            continue
        code = letter
        times = [a["seconds"] for a in chosen]
        if "i" in times:
            code += "i"
        else:
            numbers = [t for t in times if isinstance(t, (int, float))]
            if numbers:
                code += ("%g" % max(numbers))
        most = max(a["stacks"] for a in chosen)
        if most > 1:
            code += "x%d" % most
        yards = [a["reach"] for a in chosen if a["reach"]]
        if yards:
            code += "r%g" % max(yards)
        if all(a["triggered"] for a in chosen):
            code += "t"
        if letter == "E" and wordless(tables, spell):
            code += "w"
        if letter in "AE" and tables.sorts.get(spell):
            code += "k%d" % tables.sorts[spell]
        return code
    return None


def generate(folder):
    tables = Tables(folder)
    codes = {}
    left_out = []
    for spell in sorted(tables.player_spells()):
        if spell not in tables.names:
            continue
        code = code_for(tables, spell)
        if code is None:
            left_out.append(spell)
        else:
            codes[spell] = code
    return tables, codes, left_out


def check_known(tables, codes):
    problems = []
    for name, letter in KNOWN.items():
        ranks = [s for s, n in tables.names.items() if n == name]
        ids = [s for s in ranks if s in codes]
        if letter is None:
            # One that must be left out: no rank of it may have a code.
            if not ranks:
                problems.append("%s: no rank of it was found" % name)
            for spell in ids:
                problems.append("%s (%d): %s, should be left out" % (name, spell, codes[spell]))
            continue
        if not ids:
            problems.append("%s: no rank of it was found" % name)
            continue
        for spell in ids:
            got = codes[spell][0]
            if got != letter:
                problems.append("%s (%d): %s, should be %s" % (name, spell, codes[spell], letter))
    for name, apart in KNOWN_WORDLESS.items():
        ids = [s for s, n in tables.names.items() if n == name and s in codes and codes[s].startswith("E")]
        if not ids:
            problems.append("%s: no rank of it was found" % name)
        for spell in ids:
            got = "w" in codes[spell]
            if got != apart:
                problems.append("%s (%d): %s, %s" % (name, spell, codes[spell],
                                                    "should be marked w" if apart else "should not be marked w"))
    for name, sorts in KNOWN_SORTS.items():
        ids = [s for s, n in tables.names.items() if n == name and s in codes]
        if not ids:
            problems.append("%s: no rank of it was found" % name)
        for spell in ids:
            found = re.search(r"k(\d+)$", codes[spell])
            got = int(found.group(1)) if found else 0
            if got != sorts:
                problems.append("%s (%d): %s, should work on the sorts %d" % (name, spell, codes[spell], sorts))
    return problems


def lua_file(codes, build):
    lines = [
        "-- Generated by tools/gen_spell_data.py from WoW Forever's own spell tables, build %s," % (build or "unknown"),
        "-- as wago.tools publishes them. Do not edit by hand: run the tool again on a newer build.",
        "-- What each code says: \"The game's own data\" in Spells.lua.",
        "",
        "local _, ns = ...",
        "",
        "ns.SPELL_DATA_BUILD = %s" % json.dumps(build or "unknown"),
        "",
        "ns.SpellData = {",
    ]
    row = []
    for spell in sorted(codes):
        row.append("[%d]=%s," % (spell, json.dumps(codes[spell])))
        if len(row) == 8:
            lines.append("    " + " ".join(row))
            row = []
    if row:
        lines.append("    " + " ".join(row))
    lines.append("}")
    return "\n".join(lines) + "\n"


def report(tables, codes, left_out):
    out = []
    by_name = {}
    for spell, code in codes.items():
        by_name.setdefault(tables.names[spell], []).append((spell, code))
    for name in sorted(by_name):
        ranks = sorted(by_name[name])
        out.append("%-32s %s" % (name, " ".join("%d=%s" % r for r in ranks)))
    out.append("")
    out.append("Left out (the tables cannot say for sure):")
    for spell in left_out:
        kinds = [num(e["Effect"]) for e in tables.effects.get(spell, [])]
        out.append("  %d %s effects %s" % (spell, tables.names.get(spell, "?"), kinds))
    return "\n".join(out) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("folder")
    parser.add_argument("--out", default=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                                                      "StatusEfficiency", "Data.lua"))
    parser.add_argument("--report")
    parser.add_argument("--build", help="the build the tables are from, when there is no builds.json")
    args = parser.parse_args()
    build = args.build or build_of(args.folder)
    tables, codes, left_out = generate(args.folder)
    problems = check_known(tables, codes)
    if args.report:
        with open(args.report, "w", encoding="utf-8") as handle:
            handle.write(report(tables, codes, left_out))
    if problems:
        print("Not written: these skills came out wrong:\n  " + "\n  ".join(problems), file=sys.stderr)
        return 1
    with open(args.out, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(lua_file(codes, build))
    letters = {}
    for code in codes.values():
        letters[code[0]] = letters.get(code[0], 0) + 1
    print("%d skills written (%s), %d left out, build %s" % (
        len(codes), ", ".join("%s %d" % kv for kv in sorted(letters.items())), len(left_out), build))
    return 0


if __name__ == "__main__":
    sys.exit(main())
