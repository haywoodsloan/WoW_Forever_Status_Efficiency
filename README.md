# Status Efficiency

A World of Warcraft addon for **WoW Forever**. It puts a small icon on each action
button that tells you whether casting that spell again would do anything for its
status effect: the debuff it leaves on enemies, or the buff it leaves on you.

| Icon | A spell that leaves a debuff on enemies | A spell that leaves a buff on you |
| --- | --- | --- |
| Green check | None of the enemies it would hit has the debuff in full. Casting puts it on all of them, or adds a stack on all of them. | You do not have the buff, or it stacks and is not yet on you as many times over as it goes. |
| Yellow half circle | Some of them have it in full and some do not. | Not used: a buff is judged on one person. |
| Red X | All of them already have it, at full stacks. Casting again changes nothing. | You already have it, at full stacks. Casting again changes nothing. |

An enemy that is immune to a debuff is left out: it never will have it, and is
no reason to cast. So is one that stands further off than the spell reaches.

Where the game's signs about your last cast contradict each other, the button
shows the **likelier** of the two answers, and is put right as soon as the
game settles it
(see [When the game says two things at once](#when-the-game-says-two-things-at-once)).
There is no extra mark to learn, and a button is never left bare for it.

No icon means there is nothing to say: the spell applies no
status effect, or it is a debuff and there is no enemy to judge and no fight
going on. Out of the
box the icons also stay away until a fight starts, yours or one that someone in
your group is in close by, and from a skill you cannot use right now (too
close, too far, the wrong stance). Both can be changed in the settings.

Version 0.5.52 is an early draft. It loads and draws its icons in the real
client, but most of its testing has been against a simulated one (see
[Development](#development)), and what the client reports in combat is still
being confirmed: the addon keeps a short record of it (see
[Checking it against your client](#checking-it-against-your-client)). Expect a
few rough edges.

## Install

1. Copy the `StatusEfficiency` folder into the game's AddOns folder:

   ```
   World of Warcraft\_forever_\Interface\AddOns\
   ```

   On a default Windows install that is
   `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\`.
   When it is in the right place this file exists:
   `...\Interface\AddOns\StatusEfficiency\StatusEfficiency.toc`.
2. Fully close the game and start it again. A `/reload` does not pick up a newly
   added addon.
3. On the character screen, open **AddOns** and make sure **Status Efficiency** is
   ticked. If it is listed as out of date, tick "Load out of date AddOns" and
   type `/dump select(4, GetBuildInfo())` in game: the number it prints belongs
   on the `## Interface:` line of `StatusEfficiency.toc` (it ships as `16001`,
   for client 1.60.1).

It loads without a word in chat. To see that it is there, type `/se`: the
first line of the reply gives the version, "Status Efficiency: Version 0.5.52."

To update, replace the files in the `StatusEfficiency` folder and type `/reload`.
A full restart is only needed when a new version adds files.

## Using it

Attack an enemy. Every spell on your bars that leaves a debuff gets a green
check. Cast one and, once it lands, its button turns to a red X until the effect
ends. A cast that misses, or is dodged, parried or resisted, leaves the green
check where it is. Spells that hit every enemy around you go yellow when only
some of the enemies in the fight have the effect. Only the ones the spell can
reach are counted: with Thunder Clap on the enemy next to you and a second one
shooting at you from twenty yards off, the icon is the red X, because casting
again would do nothing for either (see
[Enemies out of reach](#enemies-out-of-reach)).

Spells that put a buff on you work the same way: a green check while you do
not have the buff, a red X while you do. A buff you can also put on other
people (a heal over time, a stamina buff) is judged on the friend you have
targeted, and on you when your target is an enemy or nobody.

A skill whose effect stacks, like Sunder Armor, keeps the green check until
the last stack is on: casting again still adds to it. The red X comes with the
last stack. A skill that stacks and hits every enemy shows the yellow half
circle when some of them carry every stack and others do not.

During a fight the game hides an enemy's effects from addons, so the addon
works them out from signs (see [How it knows what is there](#how-it-knows-what-is-there)).

An enemy that is immune to a skill does not count for it. Use Rend on an
elemental that cannot bleed and the game says "Immune". From then on Rend
shows the red X on that elemental for as long as it is about. Every creature
of its kind gets the same, in later sessions too, once the addon is sure that
this was no passing shield: at once when you fight on your own and your other
hits land on the elemental, and otherwise when the game says "Immune" of its
kind a second time. A skill that hits every enemy is judged on the ones that
can take its effect. An enemy's totem counts as immune to every skill from the
start, because most skills do nothing to a totem. `/se immune` lists what was
learned (see [Immune enemies](#immune-enemies)).

A skill that only works on some sorts of creature, like Hibernate on beasts
and dragonkin, has no icon while any other sort of creature is your target:
the game would not let you cast it there (since 0.5.47, see
[Skills for some sorts of creature](#skills-for-some-sorts-of-creature)).

An effect that a unit carries only once, whoever put it there, counts when it
is another player's. With another warrior's Demoralizing Shout on the enemy
your own shows the red X, and so does your Battle Shout while theirs is on
you: casting yours would change nothing. Their Sunder Armor adds to the same
stacks as yours. An effect that every caster has one of, like a bleed or a
heal over time, only counts when it is yours.

The icons appear when a fight starts, buff icons included, and stay on until it
ends. A fight is your own, or one that someone in your party or raid is in
close by. A skill for one enemy needs an enemy to use it on: while you have no
enemy targeted, for instance once your target has died, its icon is hidden, and
it comes back when you target the next one (since 0.5.40). With **Every skill**
chosen (see below) it stays, and is judged on the enemies of the fight whose
nameplates show: the green check when one of them could do with it or none is
in sight, and the red X when every one of them carries it or is immune to it.
Out of a fight your buttons stay bare. If you
would rather see the icons all the time (buffs at any time, debuffs whenever
there is an enemy to check), or only during fights of your own, change **when
the icons appear** in the settings or with `/se when`.

The addon reads the enemies around you from their nameplates, so it keeps
enemy nameplates on. If it finds them off, it turns them back on and says so
in chat, in one sentence. The game does not let an addon do that during a
fight: there the addon waits, and turns them on and says so when the fight
ends. You can have it leave them off instead, and keep it from saying anything
about them in chat, on the Advanced tab or with `/se nameplates`
(see [Without enemy nameplates](#without-enemy-nameplates)).

A skill you cannot use right now shows no icon either, whatever the icon would
have said: the target is too close or too far, you are in the wrong stance, the
skill cannot be used during a fight, and so on. It is the test the game uses to
grey a button out or turn its key red. A skill for one enemy shows no icon
while you have no enemy targeted, also during a fight. A skill that hits every
enemy around you shows no icon while no enemy is near enough for it to hit,
also during a fight and with an enemy targeted (see
[Enemies out of reach](#enemies-out-of-reach)).

Two things do not hide an icon. Being short of rage, mana or energy is one:
rage comes and goes all through a fight, and an icon that left each time a
skill had just been paid for would be gone at the very moment it has something
new to say. A cooldown is the other: the short pause after every cast would
make all the icons blink, and the game can keep cooldowns from addons during a
fight. To see the icon on every skill regardless, pick **Every skill** in the
settings or type `/se usable off`.

Reach is judged to whoever the skill would go to. A buff that goes on you is
never held back by how far away your target is.

The addon gets all this from the game, and has three ways of asking. It asks
about the action on the button. If the game will not answer that (a fight is
when it holds things back), it asks the same about the spell. Failing that it
reads the button itself, which the game has already painted for you: white for
a skill you can use, blue for one you are short of rage for, grey for one you
cannot use, and the key's name in red when the target is out of reach. Nothing
needs to be switched on for this. If none of the three says anything, the icons
show on every skill, and `/se usable` says so.

A buff spell the game does not label as one gets its icon the first time the
addon sees its buff on you out of combat. `/se buff <skill>` does the same by
hand.

An icon goes back to the green check when its effect has run out. To be told a
little sooner, so that you can renew the effect before it lapses, choose 1, 2
or 3 seconds under **Recast early** on the Display tab of the settings, or type
`/se early 1`, `/se early 2` or `/se early 3` (since 0.5.22): an effect then
counts as gone that many seconds before it runs out. **Off** there, or
`/se early off`, puts that back, and off is how the addon starts. See
[An effect that is about to run out](#an-effect-that-is-about-to-run-out).

### Settings

Open **Options > AddOns > Status Efficiency**, or type `/se options` for the same
panel in a window of its own. The window can be dragged by its title bar and
opens where you left it. Changes apply straight away and are saved per account.

The panel has four tabs. Every setting is a row of its own: what it is called
on the left, its control on the right, and under them a sentence in plain words
that says what the setting is doing now. Hover a row's name or its control for
more. **Defaults**, at the top right, puts the tab that is open back to how it
started, and asks first. Whatever a chat command can change has a place in the
panel as well.

The **Display** tab is about whether the icons show, and where:

- **Show status icons** turns the icons on and off, like `/se on` and `/se off`.
  While they are off the next three rows are greyed out, since none of them
  changes anything then.
- **When to show them**:
  - **Always**: whenever there is something to judge, which is a buff at any
    time and a debuff whenever there is an enemy to check, and all through a
    fight.
  - **When you are in combat**: only while you are in combat yourself. A fight
    that only others in your group are in does not count.
  - **When you or your group are in combat** (the default): while you are in
    combat, and while someone in your party or raid is in combat close by.
    [Known limitations](#known-limitations) says what close by means.

  Versions up to 0.3.8 had **When targeting an enemy** where the last choice is
  now. A setting saved as that becomes **When you or your group are in combat**:
  an enemy you target before a fight no longer brings the icons up.
- **On which skills**: **Every skill**, or **Only skills you can use right now**
  (the default), which leaves a skill bare while you cannot use it: too close
  or too far, in the wrong stance, no enemy targeted for a skill that goes to
  one, no enemy near enough for a skill that hits every enemy around you, and
  the like. Being short of rage, mana or energy does not count, and neither
  does a cooldown. The tooltips of the row and of the choice say the same.
- **Recast early**: an effect can count as gone a little before it runs out,
  so that the icon tells you in time to cast the skill again. **Off** (the
  default) waits until the effect has run out; the other choices are 1, 2 and
  3 seconds. For a short effect that is at most its second half: 2 seconds for
  an effect that lasts 4. An effect whose end the addon does not know counts
  until it is gone. The same setting as `/se early`.
- **Position.** Nine squares laid out like a button: the four corners, the four
  edges and the middle. Click one to put the icon there.
- **Size.** A slider from 8 to 48. **Auto** sizes the icon from the button it
  sits on, at about a third of the button's width, which is 16 on a standard
  button.
- **Three pretend buttons** close the tab, one for each result, wearing skills
  from your own bars and drawn as large as your action buttons, with the icon
  where and as big as it is on the bars. While this tab or the Icons tab is open and
  you are out of combat, your real action buttons show sample icons as well.

The **Icons** tab is about which icon stands for which result:

- **Icon set.** Four ready-made sets that change all three icons in one click.
  The set in use is framed, and named beside the four.
- **One icon for each result.** The three results (worth casting, partly worth
  casting, no need to cast) are listed with the icon each uses now and what it
  means. Click a result, then one of the 21 icons under the three: the addon's
  own ten on the first line, the game's ready check marks and raid markers on
  the second. The tile with a stroke through it means no icon at all for that
  result. A result says so when it ends up with the same icon as an earlier
  one. Buffs and debuffs share the icons.
- **Your own picture.** The tile marked `...` opens a box under the icons. Type
  a file ID such as `136243`, or a path such as
  `Interface\Icons\Spell_Nature_Slow`, and press Enter. Empty the box and press
  Enter to go back.

The **Skills** tab lists every skill on your action bars, those with an icon
first, each with its own picture and a few words on how it is treated. Click
one, and the pane beside the list shows everything about it. Every row has a
sentence under it that says what the setting is doing now and who decided: the
skill's tooltip, the game, what the addon saw in your fights, or you.

- **Show an icon**: Auto (the addon decides), Always, or Never. The sentence
  under it says why the skill has an icon or has none. For a skill without an
  icon the rest of the pane is greyed out.
- **Affects**: your target, all enemies in the fight, or you (a buff).
- **Lasts**: how long the effect lasts. Type a number of seconds to change it,
  or empty the box to let the addon work it out again.
- **Stacks up to**: the most stacks the effect can have, with a dash for an
  effect that does not stack. Until all of them are there the icon stays the
  green check. Type a number to change it, `1` for an effect that does not
  stack, or empty the box to let the addon work it out again. The same as
  `/se stacks`.
- **Other players**: **Count theirs** treats another player's effect like your
  own, which is right for an effect a target can only have once, whoever put it
  there. **Ignore theirs** only looks for your own, which is right for an
  effect that every player applies separately, like a bleed. The same as
  `/se anyone` and `/se mine`. Both are greyed out for a buff that only ever
  goes on its caster.
- **Immune**: the kinds of enemy the skill does nothing to, as far as the addon
  has found (see [Immune enemies](#immune-enemies)): first the kinds the icon
  leaves out, then the ones seen immune only once. Hover the list for all of
  them and for which ones you added yourself. **Add target** marks the kind of
  enemy you have targeted as immune to the skill, like `/se immune <skill>`,
  and says so when there is nothing it can add. **Clear list** empties the list
  for this skill, like `/se immune forget <skill>`, and asks first. Totems are
  on no list: they count as immune until the addon sees the skill work on one.
  Once it has, the row says that totems do not count as immune to the skill,
  and **Clear list** forgets that as well, also when no enemy is listed.
- **Other effects**: how many other effects count as the skill's own, because
  they will not stack with it (see
  [Effects that take each other's place](#effects-that-take-each-others-place)).
  Hover the words for their names. **Edit list** shows the list in place of
  the pane, each effect with who put it there: you, or the game by showing
  that the two take each other's place. To name one yourself, type its name
  in the box and press Enter or click **Add**, like
  `/se same <skill> = <effect>`. **Remove** takes one off the list, like
  `/se same forget <skill> = <effect>`, and **Clear list** takes all of them
  off after asking, like `/se same forget <skill>`. One that the game showed
  then stays off until you name it. **Back** shows the skill again.
- **Reset this skill** undoes your own changes to the skill, so that the addon
  works it out by itself again. What it learned about the skill in your fights
  stays, and so do the enemies found immune to it. **Defaults** on this tab
  does the same for every skill at once.
- **Forget what it saw** is what the same button reads once none of your
  changes are left, for a skill the addon has learned something about. It
  makes the addon forget that (whether your casts leave an effect, how long
  the effect lasts, how high it stacks, which other effects take its place)
  and learn it again as you play, and it asks first. The two clicks together
  are what `/se auto <skill>` does.

Pressing Enter in a box you did not change leaves the addon's figure the
addon's own.

Two lines at the head of the list change a setting for many skills at once:
**All offensive skills**, which are the ones you use on enemies, and **All
defensive skills**, which are the ones you use on yourself or on friends. A
group takes in every skill on your bars that falls into it, with or without an
icon, and needs at least two of them. Click a group, and the pane shows its
skills by their pictures, with three rows under them:

- **Show an icon**: Auto, Always or Never, for every skill of the group.
- **Affects**, for the offensive skills only: your target or all enemies.
- **Other players**: Count theirs or Ignore theirs. Skills that only ever go on
  their caster are left out of this one, and the row says how many.

Where all skills of the group have the same setting, a click changes them at
once, and a click on the choice they had puts them back. Where they differ, the
row says how ("9 are on Auto, 4 on Always and 1 on Never."), and a click asks
first in the strip at the bottom, since it wipes those differences out.
**Reset these skills** undoes your own changes to the skills of the group, and
always asks first. How long an effect lasts, how high it stacks and which
enemies are immune stay with each skill: click the skill for those.

A skill is shown with its own picture, the one on its action button. Where the
game gives none for the skill, the panel takes the picture of the action slot
the skill sits in, and shows a question mark only while the game has neither.

The **Advanced** tab holds what is seldom needed. Each of its rows used to be
a chat command only, and still is one as well:

- **If nameplates are off**: what the addon does when it finds enemy nameplates
  switched off, the same setting as `/se nameplates`. It reads the enemies
  around you from them
  (see [Without enemy nameplates](#without-enemy-nameplates)).
  - **Turn them back on** (the default): the addon switches them back on
    whenever it finds them off. The game does not allow that during a fight,
    so then the addon does it when the fight ends.
  - **Leave them off**: the addon leaves them off, and the icons see fewer of
    the enemies around you.

  The line under the two says what is so right now: that the addon reads the
  enemies near you from their nameplates, that it turns them on when your
  fight ends, that the game did not let it, or that they are off and the icons
  see fewer enemies. While the icons are turned off the row is greyed out,
  since the addon then leaves nameplates alone.
- **No chat warnings**: tick this to have the addon say nothing in chat about
  enemy nameplates, the same as `/se nameplates quiet` (`/se nameplates
  announce` undoes it). Unticked (the default), it tells you in chat each time
  it turns them back on, or each time it finds them off where it leaves them
  off. The line beside the box says which.
- **Log in chat**: while this is ticked, the addon says in chat what it
  notices as it happens, for tracking down a problem. The same as `/se log`.
- **Plain controls**: tick this to have the panel draw its own buttons, tick
  boxes and sliders in place of the game's. The same as `/se plain`. The
  change shows after you type `/reload`, and the row says so until then.
- **Immune enemies**: **Clear every list** empties the list of immune enemies
  for every skill at once, like `/se immune forget`. The line under it says
  how many kinds of enemy are listed, and for how many skills. Where the addon
  has seen a skill work on a totem, the line counts those skills too, and the
  button forgets that with the lists. It asks first.
- **The whole addon**: **Reset everything** puts every setting on every tab
  back to how it started and clears everything the addon has learned, like
  `/se reset`. It asks first.

The panel uses the game's own buttons, tick boxes and slider where they work.
It looks after the rest by itself:

- Each of the game's controls is tried out as the panel is built. One that is
  missing in this client, has no art to show, or does not do what it is told
  is replaced by a plainer control the addon draws itself.
- If the panel cannot be built with the game's controls in it at all, it is
  built again with the addon's own.
- A font this client does not have is replaced by the nearest one it does have.
- A label that would not fit in this client's font is drawn smaller, and cut
  short only if that is not enough.
- If the Options window gives the page less room than the panel needs, the
  whole page is drawn smaller.
- If this client cannot make a box to type in, the panel shows the number as
  plain words and says which chat command changes it.

To have the plainer controls anyway, tick **Plain controls** on the Advanced
tab or type `/se plain`, and then type `/reload`.

### Commands

`/se` and `/statusefficiency` are the same command. A skill's name can be typed
in any case, shortened to the start of it, or shift-clicked from the spellbook.
Every command answers in chat with a sentence that says what it did, and what
to type if that was not what you meant. A word that is not a command gets one
line saying so (since 0.5.17; it used to print the whole list of commands).

| Command | What it does |
| --- | --- |
| `/se` | Lists the commands. The first line gives the version of the addon. |
| `/se options` | Opens or closes the settings window. `/se options display`, `/se options icons`, `/se options skills` and `/se options advanced` open it on that tab. |
| `/se on`, `/se off` | Turns the icons on or off. |
| `/se when <always\|combat\|group>` | When the icons appear: always, only while you are in combat, or while you or someone in your group close by is in combat (the default). `party` and `raid` work for `group`. |
| `/se usable <on\|off>` | `on` (the default) shows an icon only on a skill you can use right now. `off` shows it on every skill. |
| `/se early <1\|2\|3\|off>` | Counts an effect as gone that many seconds before it runs out, so that the icon tells you in time to renew it. `off` (the default) counts it until it has run out. Without a word it says which is set (see [An effect that is about to run out](#an-effect-that-is-about-to-run-out)). |
| `/se nameplates <on\|off>` | What the addon does when enemy nameplates are off: `on` (the default) turns them back on, `off` leaves them off. Without a word it says what is set and whether nameplates are on right now. |
| `/se nameplates <quiet\|announce>` | Whether the addon says so in chat: `quiet` has it say nothing in chat about enemy nameplates, `announce` (the default) has it tell you each time it turns them back on, or finds them off where it leaves them off. |
| `/se list` | Lists the skills on your action bars and says of each what its icon checks and why it has one, or why it has none. |
| `/se track <skill>` | Puts the skill on Always, so it has an icon. The answer says what the icon will check. |
| `/se buff <skill>` | Puts the skill on Always, and treats its effect as a buff on you. |
| `/se debuff <skill>` | Puts the skill on Always, and treats its effect as a debuff on enemies. |
| `/se ignore <skill>` | Puts the skill on Never, so it has no icon. |
| `/se auto <skill>` | Puts the skill back on Auto: the addon decides everything about it by itself again. Your own choices for it are cleared, and so is what the addon had learned about it. |
| `/se aoe <skill>` | Makes the icon check every enemy in the fight. |
| `/se single <skill>` | Makes the icon check only the enemy you have targeted. |
| `/se duration <skill> <seconds>` | Sets how long the skill's effect lasts. `auto` lets the addon work it out again. |
| `/se stacks <skill> <number>` | Sets the most stacks the skill's effect can have: the green check stays until all of them are there. `1` is an effect that does not stack, and `auto` goes back to what the game and the tooltip say. |
| `/se anyone <skill>` | The icon treats another player's effect of this skill like your own. |
| `/se mine <skill>` | The icon only looks for your own effect. Another player's is ignored. |
| `/se same <skill> = <effect>` | Counts another effect like the skill's own, because the two will not go on an enemy together (see [Effects that take each other's place](#effects-that-take-each-others-place)). The effect's name is typed as the game shows it; capital letters do not matter. |
| `/se same` | Lists the effects that count as a skill's own, and says of each whether you named it or the addon learned it from the game. |
| `/se same forget <skill>` | Clears those effects for a skill. `/se same forget <skill> = <effect>` clears one of them. One the addon had learned stays off after that, until you name it. |
| `/se immune` | Lists the enemies that are immune to a skill. `/se immune <skill>` adds the kind of enemy you have targeted to that list yourself. |
| `/se immune forget [skill]` | Clears the list, for one skill or for all of them. |
| `/se corner <where>` | Moves the icon: `tl`, `top`, `tr`, `left`, `center`, `right`, `bl`, `bottom`, `br`. |
| `/se size <pixels>` | Icon size from 8 to 48. `auto` sizes it from the button again. |
| `/se icons` | Lists the icon names and what each result uses now. |
| `/se icon <green\|yellow\|red> <icon>` | Sets the icon for one result: an icon name, the file ID or the path of a picture in the game's files, `none` for no icon, or `default`. |
| `/se debug` | Shows what the game lets the addon see right now. Paste this into a bug report. |
| `/se log` | Shows or hides a running log of what the addon notices. |
| `/se plain` | Has the settings panel draw its own plainer controls instead of the game's, or the game's again. Takes effect after `/reload`. The panel changes over by itself wherever the game's controls are missing or do not work. |
| `/se reset` | Clears every setting and everything the addon has learned. |

## How it decides

### Which spells get an icon

A spell on your bars is treated as a status effect when, strongest first:

1. you said so with `/se track`, `/se buff` or `/se debuff` (or said the
   opposite with `/se ignore`);
2. the addon has read an effect of yours with the spell's own name: a debuff
   off an enemy, or a buff off you;
3. WoW Forever's own spell data says it leaves an effect behind (since
   0.5.38, see [The game's own spell data](#the-games-own-spell-data)). Such a
   skill has its icon from the start, before its first cast. Where the data
   says a skill leaves nothing behind (Wrath, Heroic Strike, Cleave, Overpower,
   Maul), it gets no icon, whatever its tooltip says or its casts seem to do.
   Casting a skill the data gives an icon must not have kept leaving nothing
   behind, as in point 4. Skills the data does not know are judged by points
   4 and 5;
4. its tooltip says how long an effect lasts and the game says where it can
   land: on enemies (a debuff), or on friends or only on yourself (a buff). A
   time that is something else does not count: how soon the skill has to be
   used ("can only be used within 20 sec after you kill an enemy"), how often
   an effect ticks, a cooldown, how long an interrupted spell stays locked. A
   few well known area debuffs (Thunder Clap, Frost Nova and the like) count
   too. Casting it must not have kept leaving nothing behind;
5. casting it has repeatedly been followed by a new effect of yours: six
   casts or more, and at least four in five of them. In combat, where the
   addon cannot see whose effect it was, a change the enemy reports right
   after the cast counts, as long as the enemy is still there afterwards. One
   that died or went out of sight in that moment says nothing about the
   skill: a dying enemy's effects all go, and that is a change too. So a
   finishing move does not earn an icon one kill at a time. Every spell on
   your bars is watched for this, icon or not, unless you set it to **Never**.

   Versions before 0.3.6 did count those kills. What they saved is taken down
   once, when 0.3.6 first loads it: a skill that nothing else speaks for (no
   tooltip, no effect read by name) has to be seen leaving something a few
   more times before it gets an icon.

   While someone in your party or raid is fighting near you, their effects
   come and go on your enemies all through the fight, and a report does not
   say whose effect it was. In a party a druid's Wrath, which leaves no
   effect, was followed by one of theirs in two casts of three, and that
   once earned it an icon (0.5.35). But your own effect shows in the very
   frame your cast is announced, for every skill used at arm's length and
   for a spell that does not fly, and theirs fall in that one frame only now
   and then (about three times in a hundred in that party). So for a skill
   that has no icon, or earned its icon this way (since 0.5.37):

   - one that shows the moment it lands is judged in a group's fight by that
     frame alone: a change there counts for it, none counts against it, and
     what comes after says nothing. A spell cast from afar is taken for one
     once its first casts have shown in their frame;
   - any other, such as one that flies to its target, is counted neither for
     nor against in such a fight (0.5.36 did this for every skill).

   A skill with an icon for any other reason is judged as before. What
   0.5.35 and earlier counted is taken down once, the same way as above.

   Your pet counts as someone else here (since 0.5.42). A hunter's cat or a
   warlock's imp puts effects of its own on your enemies, a poison, a howl,
   a taunt, at moments of its own choosing, so while it fights beside you
   your skills are judged as they are beside a group member.

   And a cast that is kept off says nothing against the skill (since
   0.5.42). Of two effects that will not go on an enemy together, the one
   that is there can keep the other off without the game saying a word:
   another warrior's stronger Demoralizing Shout keeps yours off. So an
   enemy that carried someone else's copy of the effect when you cast, or
   an effect that counts as the skill's own (see
   [Effects that take each other's place](#effects-that-take-each-others-place)),
   and showed nothing, is left out of what the cast tells of the skill.
   Three such casts in a row used to cost a skill its icon. The other
   enemies the cast went to still count as always. The record calls such
   an enemy "kept off".

Whether a spell is a debuff or a buff follows from the same facts. The game's
spell data comes first where it knows the skill: it says where the effect
goes, so an attack that leaves its effect on you rather than on its target is
a buff from the start. Otherwise seeing wins: a spell whose buff has been read
off you is a buff. Failing that, a spell you can cast on enemies is a debuff,
and one you cast on friends or only on yourself is a buff. `/se buff` and
`/se debuff` overrule all of it.

Passive spells never get an icon. `/se list` shows the verdict for every spell
on your bars.

A spell whose effect is over at once gets no icon either (since 0.5.17): one
that lasts 2 seconds or less, such as a stun of one second. You can hardly use
the skill again before the effect is gone, so its icon would show the green
check nearly all the time and tell you nothing. How long the effect lasts is
what was read off a unit, or else what the tooltip says, or else what the
game's spell data says (Charge's stun, for one). `/se list` and the
Skills tab say "It has no icon because its effect only lasts 1 second, too
short for an icon to help." **Always** (`/se track`) gives such a spell its icon
all the same, and a spell whose effect you gave a length of your own (the
**Lasts** box, `/se duration`) is never left out for this. The effect itself
is still followed, as it was before: when it ends, the addon knows that change
on the enemy for what it is and does not take it for another skill landing.

### The game's own spell data

Since 0.5.38 the addon carries what WoW Forever's own spell tables say about
each skill a player can learn: `Data.lua`, about 1,600 skills of every class.
The tables are the game client's own, of build 1.60.1.71346, as
[wago.tools](https://wago.tools) publishes them for each build of WoW Forever
(not those of Classic, whose skills differ). So the addon knows from the first
moment what it used to learn over several casts: that Rend leaves a debuff on
the enemy for 18 seconds, that Thunder Clap leaves one on every enemy within 8
yards, that Battle Shout is a buff on you and your party, that Sunder Armor
stacks up to five times, and that Wrath, Heroic Strike and Maul leave nothing.

For each skill the data says:

- whether a cast leaves an effect behind at all, or everything it does is over
  at once (damage, healing, rage, an interrupt);
- where the effect goes: on the enemy you cast it at, on the enemies around
  you, on you, on a friend, or on you and your group;
- how long it lasts, or that it lasts until it is taken off (a stance, a form,
  an aura);
- how often it stacks, and how far an area effect reaches;
- for a debuff, which sorts of creature it can be put on, where that is not
  every sort (since 0.5.49, see
  [Skills for some sorts of creature](#skills-for-some-sorts-of-creature));
- for a debuff on the enemy you cast it at, whether the same skill also
  strikes that enemy while the effect has a nature of its own that a creature
  can be immune to by itself, such as bleeding or being slowed: a druid's Rake
  or a warrior's Hamstring (since 0.5.50, see
  [Immune enemies](#immune-enemies)).

Where the addon has better word, that comes first. A length read off a unit
wins, and so does the tooltip's, because talents can change a length and the
tooltip shows the one you have. A stack count the game gives while you play
wins over the data's, and so does the reach the tooltip gives. `/se list` and
the Skills tab say when a skill has its icon, or has none, because of the
data, and the **Lasts** box says when its length came from there.

How far an area effect reaches is measured in the tables from where the
effect starts. For a shout, a stomp or a clap that is you. For a skill that is
thrown or cast at an enemy further off than it spreads (a rogue's Distract:
thrown 30 yards, spreading 10) it is the place where it lands, which says
nothing of how near to you an enemy has to be. So since 0.5.45 the data's
figure is only taken as a reach around you for a skill with no range of its
own, or none longer than that figure. Any other leaves no enemy out, like a
skill whose reach is not known.

What the data cannot say for sure is left out, and such a skill is judged in
play as before: a skill whose effect the game's server works out by itself,
one that summons something or works through a pet, an area left on the ground,
a passive skill, and a channelled spell (its effect lasts only while you keep
casting it). Victory Rush and Execute are among those. Live learning stays for
all of them, and for every skill the data does know: a skill the data gives an
icon still loses it if its casts keep leaving nothing behind, and an effect
read by its own name always counts.

The data is of one build of the game. A skill that a later build changes is
put right in play as above, and `tools/gen_spell_data.py` makes `Data.lua`
again from the tables of a newer build (see [Development](#development)).

### An effect that is about to run out

As the addon starts, an effect counts for as long as it is there: the red X
stays until the effect has run out, and the green check comes back after that.
A skill you want to keep up all through a fight is then always renewed a
moment late.

`/se early 2` (since 0.5.22) makes an effect count as gone 2 seconds before it
runs out, and `/se early 1` and `/se early 3` do the same for 1 and 3 seconds.
The icon then says what it would say once the effect is gone, that much
sooner: the green check for a debuff on your target or a buff on you, and the
yellow half circle or the green check for a skill that hits every enemy,
depending on how many of them are about to lose it. An effect that stacks
shows the green check again when its full stack is about to run out. Cast in
that time and the effect starts over, and so does the red X. `/se early off`
puts it back, and `/se early` alone says which is set.

It only does this where the addon knows when the effect ends:

- Out of a fight that is the end the game gives for the effect, to the moment.
- In a fight the game keeps that from addons, so the addon counts from your
  cast, with the length it has read for the effect out of a fight, or else
  the length in the tooltip. The check is as early as that count is right.
- An effect with no end, and one that is still seen on the unit after its time
  was up, are left alone: of those it is only known that they are there. They
  count until they are gone.
- Another player's copy of an effect goes by the time the addon gives it (see
  [Other players' effects](#other-players-effects)).

It is never for more than the second half of the time an effect lasts. With 3
seconds set, a stun of 4 seconds counts as gone 2 seconds before its end, not
3: otherwise a short effect would count as gone for most of its time.

### Effects that stack

How many times over an effect can be on one unit comes from three places, and
the largest of them counts:

- the game's own data for the spell, where the client gives it out. It may
  keep it back during a fight, and is then asked again afterwards;
- the spell's tooltip: "Can be applied up to 5 times", "Stacks up to 5 times",
  "up to 5 stacks";
- what has been read off a unit: an effect seen there three times over stacks
  at least that far. This is the weakest of the three, because the effect may
  go higher than it has been seen to. Where the game's data has the effect as
  going on once, a number read only counts once it was seen to go up while the
  effect stayed on the unit.

`/se stacks` overrules all of them. `/se list` shows the number for each spell
and where it comes from.

Not every number on an effect is a number of stacks. A buff with charges, like
Retaliation, which answers the next 30 blows, shows how many charges it has
left in the same place. Such a number is not taken for stacks: the game's data
has these effects as going on once, and a number that goes down while the
effect stays on the unit counts charges, whatever else is known. A buff with
charges is there or it is not, so its skill shows the red X for as long as the
buff is on.

Before 0.5.20 this went wrong. Retaliation read with 29 charges left was taken
for an effect that stacks 29 times, and its button kept the green check while
the buff was on. The numbers that earlier versions read off units are dropped
once, when 0.5.20 first loads your saved settings, and real stacks are read
again the next time they are seen.

Out of a fight the stacks are read off the unit. In a fight the game hides
them, so they are counted: one for each cast that is seen to land, yours or
that of someone in your group (see the next section), up to the most the spell
allows. What is read once the fight is over replaces the count.

The count is kept on the low side on purpose, because a count that runs ahead
shows the red X on a skill that still has a stack to add:

- A cast only adds a stack when the enemy reports a change in the very moment
  the cast is announced, which is when the game shows a landing. A change that
  comes later, within the time the skill is still being waited for, passes for
  the landing where nothing better is known, and the effect is taken to be
  there. It adds no stack: it is as likely something else that changed on the
  enemy after a miss.
- Where the client shows that a report only added effects, the effect was not
  there before, so the count starts at one whatever it was. Where it shows the
  report only renewed effects and the addon had nothing for the enemy, someone
  else put the first stack there: the count goes to two.
- When the effect runs out, the count starts over.

### Other players' effects

Whether another player's copy counts is also read from the tooltip. An effect
that does its work bit by bit ("damage over 21 sec", "every 3 sec") is each
caster's own, and so is one that makes the enemy attack its caster. Anything
else that lasts is taken to be on a unit only once, whoever cast it. A spell
with no tooltip to read counts as your own. `/se anyone` and `/se mine` say
otherwise for a spell, and `/se list` shows which it is.

Out of a fight their copy is read off the unit like your own, with how long it
has left. In a fight nothing on a unit can be read, and what is left is this:
someone in your party or raid is heard casting a spell that is on your bars
too (any rank of it), and in that very moment a unit it could land on reports
a change. Then theirs is taken to have landed there. Nothing is taken on trust
for a cast that is not yours: no change in that moment, no effect.

Build 71139 does not say during a fight which spell someone in your group
cast, so there their casts cannot be followed. Since 0.5.31 one case is still
found out: their copy taking the place of yours. When another player's copy
comes on a unit that carries yours, the unit reports a new effect coming as
another one goes, in one moment. Yours, which went before its time, then
reports nothing when it was due to run out. So when an effect of yours that a
unit carries only once comes due, the unit is there to report it going, and
it reports nothing, the addon looks back. If a new effect came there as
another went at some moment since yours landed, and no cast of yours (or of
your group that could be followed) landed there in that moment, yours is
taken to have made way for theirs then. Theirs counts from that moment, for
as long as their casts are given (below), and the red X stays on without a
green flash in between. If there were several such moments, the first is
taken, which gives theirs the least time left, and each moment answers for
one effect only. For a skill that hits every enemy around its caster, theirs
is also taken to be on every other enemy that reported an effect coming or
being renewed in that same moment and had none of that skill counted on it.
None of this is done for an effect each caster has their own of (Rend), for
one that stacks, or for a buff that is only ever on you, and it needs a
client that shows what kind of change a report is. The record counts how
often it happened (`others.taken`, `others.spread`, `others.lines`).

If you and they cast the same spell in the same moment, your cast is judged
first and the effect is put down as yours. Which of the two is on the unit is
not told then, so it is given the shorter time of the two.

How long theirs lasts is not how long yours does. A talent can make your
shouts last half again as long as another warrior's, and a lower rank of a
spell can leave a shorter effect. So their cast is given:

- what that member's own copy was read to last, once it has been read off a
  unit out of a fight with the game saying who put it there. This is kept
  until the group changes;
- otherwise two thirds of the time yours lasts (or of the time their rank of
  the spell lasts, where that is less), and no more than the shortest copy of
  anyone else's that was read. That is on the safe side: the red X can go a
  little before their effect does, and does not stay on after it;
- the whole time for an effect that stacks, which is one effect that every
  caster renews.

### Effects that take each other's place

Some effects will not go on a unit together. The one that comes takes the
place of the one that was there, or is kept off by it. Using your skill on an
enemy that already has such an effect does no more than using it on one that
has the skill's own. So since 0.5.26 such an effect counts as the skill's own
for as long as it is on the unit, whoever put it there: the same red X, the
same yellow half circle for a skill that hits every enemy, and for an effect
that stacks it counts as all of the stacks.

The game gives an addon no list of the effects that do this, and the game's
spell data the addon carries does not say it either. It knows of two such
effects in two ways:

- **You name them.** `/se same Demoralizing Shout = Demoralizing Roar` says
  that an enemy with Demoralizing Roar is as good as one with Demoralizing
  Shout. That holds until you take it back with `/se same forget`. It works
  one way: to have each skill's icon count the other's effect, name both.
  The other effect can be another player's or that of another skill of your
  own.
- **The addon learns them.** Where the effects on a unit can be read, which
  is outside a fight, two looks at a unit one right after the other show what
  came and what went in between. An effect that is gone well before its time
  at the very look that finds a new one there has made way for it. Seen once,
  that is kept. Seen twice, the two count for each other from then on. Only
  where exactly one effect came and exactly one went, where one of the two is
  the effect of a skill on your bars, and where one of the two was another
  player's. Two effects of your own that push each other out are as often a
  choice between two things (two stances) as the same thing twice, so those
  are yours to name. And two effects that are ever read on one unit side by
  side do go together: they stop counting for each other, for good.

`/se same` and `/se list` show what counts for each skill and who said so.
So does the row **Other effects** of a skill on the Skills tab of the
settings, where you can also name an effect and take one off the list.

Whether the other effect is on a unit is known the way everything else is.
Outside a fight it is read off the unit. That reading is counted on through
the fight, until the effect would have run out. In a fight, someone in your
party or raid casting a skill whose effect counts for one of yours is followed
like a cast of your own skill would be (see [Other players'
effects](#other-players-effects)): a unit it could land on has to report a
change in that very moment, and then the effect is taken to be there for as
long as their skill's tooltip says it lasts, on the enemies their skill goes
to. And another skill of your own that you named is followed by its casts,
like any skill with an icon.

Of the effects that will not go together, the one that was seen to land last
is the one that is there. When your skill is seen to land on an enemy, what
was kept of the other effect on that enemy is dropped, so the red X does not
stay on after your own effect has run out. When the fight is over the enemy is
read again, and what is read is what counts.

### Immune enemies

Nothing an addon may read says beforehand what a creature is immune to. What
the game does say, in a fight too, is a word for what an attack or a spell
just did to a unit, the same word it floats over that unit's portrait: "Miss",
"Dodge", "Resist", "Immune". It does not say whose attack the word is about.

So an enemy is taken to be immune to a skill only when the game says "Immune"
of it in the very moment a cast of yours with that skill went to it, with
nothing to show for the cast there. Then:

- **That enemy** gets the red X on the skill, and keeps it for as long as it
  is about. (Up to 0.5.3 the X went again after twelve seconds, and the green
  check then asked for a cast that the enemy turned away once more.)
- **A passing shield is told by what else the game says of that enemy.** A
  shield or a banishment turns everything away, your swings too. So when the
  game also calls the enemy immune to something else, a swing or a skill
  without an icon, with no hit landing on it in between, the enemy is taken
  to be behind a shield. It gets the red X until a hit lands on it again, or
  until twelve seconds after the game last said "Immune" of it, and nothing
  is held against its kind of creature. A second skill with an icon that is
  turned away is no such sign: an elemental can be immune to two of your
  skills.
- **Its kind of creature** is kept with your settings, and counted on once it
  is sure that no shield was in the way. Fighting on your own, that is when a
  hit landed on the enemy within four seconds before the game's word and
  another within four seconds after it, with nothing else turned away in
  between, or when a hit landed in the very moment of the word. In a party or
  raid the game's word may be about somebody else's attack, so there it takes
  the word on two occasions: the same creature twice, twelve seconds or more
  apart, or two of a kind once each. The same goes while your pet fights
  (since 0.5.42): the word may be about one of its attacks. From then on
  every creature of that kind is left out for that skill before the first
  cast, in later sessions too.
- **An enemy seen to carry the effect** is not immune, whatever was said
  before: what was kept of it is dropped at once. Its kind is then known for
  an immunity that comes and goes, and is never counted on as immune again.
  Nor is anything kept when the game calls an enemy immune that has carried
  the effect before: that will pass, and the skill stays worth a try.
  "Seen" is the effect read off the enemy, or a cast that shows on it. Since
  0.5.42 a cast that only shows by a change in its moment does not count for
  this where someone in your group or your pet fights beside you, nor a
  change that comes after the very frame of a skill that lands the moment it
  is used: that change may as well have been somebody else's effect, and
  what it would take back is kept for good.

In a group somebody else's attack can be called immune in the moment of your
cast. The word is not taken for your cast's answer, and nothing is learned
from it, when anything else in that moment could be the answer instead:

- the enemy's effects changed in that moment, as they do when a cast lands.
  The cast is then taken to have landed, as the likelier of the two (see
  [When the game says two things at once](#when-the-game-says-two-things-at-once));
- the game also said "Miss", "Dodge", "Parry", "Resist" or the like of that
  enemy in that moment: one of the two words was for another attack;
- two casts of yours went to that enemy in that moment.

**Turned away without a word** (since 0.5.50). The game says "Immune" only
when it turns a whole skill away. A skill that strikes an enemy and leaves an
effect on it in one cast can land its hit while the creature turns the effect
away by itself: a water elemental takes a druid's Rake and does not bleed. Of
that the game says nothing but that the hit landed. The game's own spell data
names the skills this can happen to: those that strike the enemy as they
leave their effect, where the effect has a nature of its own (bleeding, being
slowed) and the skill as a whole has none. A warrior's Rend, which is a
bleeding as a whole, is not one of them: the game says "Immune" of it. For such
a skill, cast at one enemy and reaching it the moment it is cast, it counts as
the game's word that the enemy is immune when:

- a hit landed on the enemy in the very moment of the cast (a miss, a dodge or
  a parry has a word of its own, and stops this);
- nothing else was said of the enemy in that moment, and no other cast of
  yours went to it then;
- the game is known to report changes on that enemy in this session, and no
  change came there from the cast until six tenths of a second after it. A
  change that comes even then may be the effect arriving late, so nothing is
  learned from that cast.

Then the cast is judged as if the game had said "Immune", with a hit landing in
that moment: that enemy gets the red X, and its kind follows the rules above.
A spell that flies to its target is never judged this way, since its hit only
lands when it arrives.

Nothing else passes for immunity. A cast that showed nothing may as well have
missed, and several in a row may as well have missed in a row, so silence
alone never turns an icon red.

What kind of creature an enemy is comes from the game's own number for it,
which is part of the name the game gives the enemy. Where a client hides that
during a fight, an enemy met before the fight is still known, one that joins
later goes by its name if the client tells that, and otherwise only that one
enemy is learned about and not its kind. A player is never a kind of creature.

**Totems** are the one sort of enemy that is taken to be immune without the
game's word. Most of what a skill leaves on an enemy will not go on a totem,
and a skill that hits every enemy around you passes a totem by without the
game saying anything: by the rules above a totem would never be found immune
to such a skill, and its icon would stay on the yellow half circle for as long
as the totem stood. So from the moment a totem is seen:

- a skill that hits every enemy is judged without it, and a skill for one
  enemy shows the red X while the totem is your target;
- nothing is expected of a cast there. That nothing shows on the totem is not
  held against the skill, and the skill is not taken to have landed on it.

"Most" is not "all", and nothing in the game says which skills do work on a
totem. That is learned the other way round: once a skill's effect is seen on a
totem, totems are judged like any other enemy for that skill, in later
sessions too. The effect read off a totem (out of a fight, where an enemy's
effects can be read) settles it at once. A cast seen to land on a totem in a
fight settles it the second time: a single change in the moment of a cast may
have been something else, and several totems that change in one moment are
one such time. As above, a change in a fight beside your group or your pet
does not count for this. The game says which enemies are totems: it sorts every
creature into beasts, undead, totems and so on. Where a client keeps that back
during a fight, a totem put down in the fight is judged like any enemy until
the fight is over, and on a client that never tells, always.

Not every totem is filed under the game's sort for totems (since 0.5.51): a
totem some enemy puts down can be filed as "not specified", and such a totem
used to keep a skill's icon on the yellow half circle however often the skill
was used. Two more things tell a totem, then:

- its name, where the game's own word for a totem is one of its words
  ("Earthgrab Totem", but not "Grimtotem Brute" and not a player or a pet);
- how it behaves. A skill that hits every enemy around you landed on the
  others and showed nothing on it, while the ranges of your skills put it
  within reach, with no word from the game about it (a miss, a dodge or
  "Immune" would have had one), and the game says it has no list of foes
  with you on it, which every creature that fights you has. That enemy is
  taken for a totem from then on, and so is every other creature of its kind
  for the rest of the session. Only for an enemy in your fight, where you
  fight alone, and once the game has been heard saying what attacks do.

The record (`combat`, see
[Checking it against your client](#checking-it-against-your-client)) names the
creatures taken for totems that way under `sorts`, as `like`, with the sort
the game files each one under. `/se immune forget` and `/se reset` forget
which kinds of creature were taken for totems that way.

`/se immune` lists the kinds of enemy that are immune to each skill, and the
ones seen immune only once so far. `/se immune <skill>` adds the kind of enemy
you have targeted to that list yourself. It is then shown as "(added by you)",
and it stays until you clear the list: `/se immune forget <skill>` clears it
for one skill, and `/se immune forget` for all of them. Totems are not
listed. The list says under it for which skills they no longer count as
immune, and clearing the list for a skill makes them count as immune to it
again. Under that it names the skills that only work on certain types of
enemy, if you have any (see
[Skills for some sorts of creature](#skills-for-some-sorts-of-creature)).

### Skills for some sorts of creature

Some skills only work on creatures of certain sorts: Hibernate on beasts and
dragonkin, a banishing spell on demons and elementals. The game does not let
such a skill be cast at a creature of any other sort. Yet it calls the skill
usable whatever you have targeted, so up to 0.5.46 Hibernate kept its icon on
a humanoid, and the green check told you to cast what could not be cast.

Since 0.5.47 the addon goes by two things the game does tell:

- **Which sorts a skill works on.** Since 0.5.49 that comes from the game's
  own spell tables first (see
  [The game's own spell data](#the-games-own-spell-data)): they name the
  sorts each spell can be cast at, in every language and however the
  description words it. They have Hibernate for beasts and dragonkin, Sap,
  Repentance and Mind Soothe for humanoids, Polymorph for beasts, humanoids
  and critters, Banish for demons and elementals, Subjugate Demon for demons,
  Shackle Undead and Turn Undead for undead, and Scare Beast and Soothe
  Animal for beasts. For a skill the tables do not have, or name no sort
  for, it is read from the skill's description, where
  that says so in so many words: "Only works on Beasts and Dragonkin.", and
  likewise "Only works against", "Only usable on", "Only usable against",
  "Only affects" and "Can only be used on", "Can only be used against", "Can
  only be cast on"; "Usable against" or "Usable on" at the start of a
  sentence; and a sentence that is nothing but the sorts and "only" ("Beasts
  and Dragonkin only."). A sort that a description names in passing ("Scares
  a beast") is not read as a rule, and a sentence that holds anything the
  addon does not understand is left alone.
- **What sort each creature is** the game says of every enemy: the same
  answer that tells of totems (see [Immune enemies](#immune-enemies)).

A creature of a sort the skill does not work on is nobody to use it on:

- a skill for one enemy has no icon while such a creature is your target, as
  with a target out of range. With **Every skill** chosen it shows the red X:
  casting changes nothing;
- a skill that hits every enemy around you is judged without such creatures,
  and has no icon while no other enemy is within its reach;
- nothing is expected of a cast there, as with a totem.

A player is judged as before, because a druid's shape changes what sort the
game counts them as. So is a creature whose sort the game keeps back, until it
says.

If the effect of such a skill is seen on a creature of another sort after
all, its description was read wrongly, or the tables are of another version
of the game, and that ends the rule for the skill,
in later sessions too: at once when the effect is read off the creature (out
of a fight), and otherwise the second time a cast is seen to land on one. That
is kept with what else the addon learned of the skill, so **Forget what it
saw** on the Skills tab, or `/se auto <skill>`, makes the skill go by the
tables or its description again. `/se immune` names the skills the rule holds
for, each with the sorts the tables give, or with the words that were read
from its description, in quotes.

### Misses the game names

"Miss", "Dodge", "Parry", "Resist", "Evade", "Deflect" and "Reflect" are words
of the same kind as "Immune": the attack did not reach the enemy at all. When
the game says one of them of an enemy in the very moment a cast of yours went
to it, and nothing changed on that enemy in that moment, the word is taken as
the cast's answer (since 0.5.8):

- **The cast left nothing**, and the button stays green. Whatever changes on
  that enemy later on is something else: another player's effect arriving
  half a second after your miss no longer passes for your cast landing.
- **Where a cast is taken to land because nothing better is known** (an enemy
  nobody reports on, a client that sends no reports, a skill you set to
  Always), the game's word takes that back: no red X for a cast the game
  called a miss. A cast that would have renewed an effect leaves the effect
  with the time and the stacks it had before.
- **The miss is not held against the skill.** A skill loses its icon when its
  casts keep leaving nothing. A cast the game called a miss says nothing about
  the skill, so it is not counted there.

The word does not say whose attack it is about, so it is believed only as far
as that is safe:

- **If the enemy's effects did change in that moment, neither is known to be
  about your cast.** Either your cast landed and the word was for somebody
  else's attack, or your cast missed and the change was something else. In a
  group both happen: in a record of about 320 casts made in a dungeon, eleven
  came with a change and a "Miss" or a "Dodge" in the same moment. The button
  shows the likelier of the two (see
  [When the game says two things at once](#when-the-game-says-two-things-at-once)).
- "Block" and "Absorb" are not among these words: such a blow did reach the
  enemy and can leave its effect there.
- Two casts of yours at one enemy in the same moment share the word, and
  neither is judged by it.
- A skill that has to fly to its target, or one whose landings are known to
  show a while after the cast, is answered when it arrives. A word said as it
  sets off is about something else and is not used. A skill cast from a
  distance is judged by the word once three of its landings, and nine in ten,
  have shown in the very moment of the cast.

The record writes such a cast down as "missed", with the word the game used.
On a client that sends no such words to addons, or keeps them secret during a
fight, all of this is as it was before 0.5.8.

### When the game says two things at once

Sometimes the game's signs about a cast contradict each other: the enemy's
effects changed in the moment of your cast, and in that same moment the game
said "Miss", "Dodge", "Parry" or the like of that enemy, or called it immune.
One of the two was not about your cast, and the game does not say which.

The button then shows the **best guess**: the likelier of the two answers, as
the check, the half circle or the X. There is no mark for "not sure", and a
button is never left bare for it. (Up to 0.5.8 such a cast was always taken to
have landed. 0.5.9 to 0.5.11 showed a grey question mark there, and 0.5.12 to
0.5.17 no icon at all. Neither was easier to read than an icon that is right
most of the time.)

What the guess goes by:

- **When the change came.** A cast that lands shows on the enemy in the very
  frame the game announces the cast: in one evening's record from a group, 35
  landings of 36 did. So a change in that very frame is taken for the landing,
  and the word for somebody else's attack. A change that came a frame or more
  apart is taken for something else, and the word for your cast: the cast
  left nothing. This is used for a skill whose landings are known to show in
  the frame of the cast (three of them seen, and nine in ten). For any other
  skill the cast is taken to have landed, as most casts do.
- **An effect of yours that was due to run out.** If one of your own effects
  on that enemy was due to end in that very moment, the change is put down to
  that, and the cast is taken to have left nothing.
- **"Immune" and no other word.** The cast is taken to have landed. The icon
  is the red X either way.

Going by that evening's record, the game says two things about one cast in
thirty in a group, and the guess should be right about nine times in ten.

The guess only shows where the two answers differ:

- A cast on top of an effect that was still running leaves the red X for as
  long as the old one lasts either way. Only after that does the guess decide.
- For an effect that stacks, three stacks or four both mean the green check.
  The guess decides when it is four or five of five.
- For a skill that hits every enemy, one enemy the guess is about does not
  matter while another is known to lack the effect and another to carry it:
  that is the yellow half circle whichever way the guess goes.

What settles it, and is believed over the guess: the next cast of the skill
that plainly lands (for an effect that stacks, the count stays a guess until
both counts would be full), the effects being read once the fight is over, and
the end of the time the effect could have lasted. A second cast the game says two things
about goes by the guess about the first.

A cast the game said two things about is counted neither for nor against its
skill, and teaches nothing about how soon the skill shows. The record writes
it down as "unsure", and keeps the guess and what it went by under "guesses".
`/se debug` says how many such casts the session has had and which way the
guesses went.

### Who is looked at

- A debuff aimed at one enemy is judged against your target (or the enemy the
  game's soft targeting has picked).
- A debuff that hits everything around you is judged against the enemies that
  are already fighting you or your party and have a nameplate showing, and
  against the enemy you have selected, whether that one is fighting yet or
  not. Nobody else counts: an enemy near you that is not fighting yet is
  left out until you select it or it joins the fight. The enemy the game's
  soft targeting picks for you is not one you selected, so since 0.5.46 it
  counts like any other enemy, once it is in the fight. While no enemy has a
  nameplate, the few enemies the game names in another way take their place
  (see [Without enemy nameplates](#without-enemy-nameplates)).
- An enemy near you that is fighting somebody else is not in your fight (see
  [Whose fight it is](#whose-fight-it-is)).
- A debuff that hits everything around you leaves out the enemies that stand
  further off than it reaches (see
  [Enemies out of reach](#enemies-out-of-reach)).
- No such enemy: the icon is hidden. With **Every skill** chosen, during a
  fight a debuff aimed at one enemy is judged on the enemies of the fight
  whose nameplates show instead: the red X when every one of them carries the
  effect or is immune to it, and the green check otherwise, also when none of
  them is in sight.
- A buff is judged on you. One that can be cast on other people is judged on
  your target instead while that target is a living friend.

### Whose fight it is

An enemy near you that is in a fight need not be in yours. Another player's
enemy a few yards off is in a fight too, and it is no reason to use a skill
of yours that hits every enemy around you. Before 0.5.34 it was counted, so
such a skill could show the yellow half circle while the one enemy you were
fighting carried its effect.

The game keeps, for every creature, a list of whom it has a quarrel with, and
says plainly whether you, your pet or someone in your party is on it. A
creature in a fight that has none of you on its list, and has not turned on
any of you, is fighting somebody else and is left out. Once your skill lands
on it, it has you on its list and is yours.

That is only gone by where it is safe to:

- **A "no" is believed through a nameplate once the game has said "yes"
  through one** in this session, and the same for your target. A game that
  never answers the question would empty every fight otherwise.
- **A player keeps no such list**, and neither does a creature a player
  commands. For those, being in a fight is all there is to go by, as before.
- **In a raid** there are too many to ask about each time, so an enemy in a
  fight counts, as before. So it does wherever the game keeps one of the
  answers to itself: who is on the list, or whom the enemy has turned on.

The record's `fight` part says how many enemies were found in your fight and
how many in somebody else's (see
[Checking it against your client](#checking-it-against-your-client)).

### Enemies out of reach

A skill that hits every enemy around you does nothing for one that stands
further off than it reaches. Such an enemy is left out when the skill is
judged: it is no reason to cast, and none not to. With every enemy out of
reach there is nobody to judge the skill on, and its icon is hidden like that
of any skill that can do nothing right now. The same goes for a fight with no
enemy in sight at all, for instance once your last target has died (since
0.5.39; before, the icon showed the green check there). (With **Every skill**
chosen it shows what it would with all of them within reach.)

The game does not tell an addon how far away an enemy is. It does say whether
an enemy is within the range of each of your skills, which is what turns the
key on a button red. The addon asks that about every enemy in the fight, for
every skill on your bars that goes to an enemy, and puts the answers together.
For a warrior: Rend reaches the enemy, so it is within 5 yards. Charge does, so
it is 8 to 25 yards off. Neither does and Intimidating Shout does not either,
so it is more than 25 yards off.

An enemy is left out when that proves it to be further off than the skill
reaches. Since 0.5.39 it is also left out when the ranges only narrow it down,
and not far enough: it counts when the skill's reach covers at least half of
the distances still open. A bear with Maul and Moonfire on the bars that hears
"Maul cannot reach it, Moonfire can" knows the enemy is 5 to 30 yards off.
Demoralizing Roar reaches 10 of those yards, well under half, so the enemy is
left out, and with nobody else near, the roar has no icon. A warrior whose
Rend cannot reach an enemy and whose Intimidating Shout can knows it is 5 to
10 yards off, and Thunder Clap's 8 yards cover more than half of that: it
counts. An enemy that no skill reaching as short a distance as the skill
itself has said anything about counts as it always did: on bars whose
shortest range is 30 yards, nothing tells whether an enemy is within 10.

Since 0.5.45 that only holds while nothing puts the enemy any way off. A skill
that cannot be used up close says more than how far it gets: Charge and Feral
Charge reach from 8 to 25 yards, so an enemy they reach is at least 8 yards
off. A roar of 10 yards covers 2 of the 17 yards that leaves open, so the
enemy is left out, whatever else is silent about it. When it comes nearer
than 8 yards the charge no longer reaches it, and it counts again.

The price is that an enemy just beyond melee range and well inside the
skill's reach (6 yards off, for a roar of 10) is left out when nothing on the
bars tells it apart from one 25 yards off. That seldom lasts: an enemy so near
is usually on its way to you or away from you.

**Within trading distance (since 0.5.46).** The ranges of your skills only
tell apart the distances they happen to have, and a skill that reaches as far
as your arm says "within range" of every enemy but your target (see the
druid below). The game has one more question of this kind, and it names the
enemy it is asked about: whether you stand near enough to trade with
somebody, which is 8 yards. It answers that for an enemy too. The addon asks
it about every enemy in the fight and treats the answer as one more range,
from 0 to 8 yards. An enemy the game puts out of trading distance is left
out of a skill that reaches 8 or 10 yards around you, your target or not,
and with nobody else near, that skill has no icon. An enemy within trading
distance is within such a skill's reach.

It is believed with more care than a skill's range, because the game answers
this question with nothing at all for "no", and nothing at all is also what
a game would answer that keeps the answer to itself:

- It is only asked in a fight, and only about an enemy you can attack. About
  anybody else the game does not let an addon ask it in a fight.
- Nothing it says is believed until the game has said both yes and no in a
  fight.
- What it says of an enemy that is not your target is believed once it has
  said "no" of such an enemy in the same moment as "yes" of another enemy,
  and has also said "yes" of an enemy that was not your target. A game that
  only answered for your target would never do the last.
- All of that is kept with your settings for the version of the game, so the
  next session believes it from the first answer.
- Should the game refuse the question, the addon hears the refusal and does
  not ask again on that version of the game. The game may show its one line
  about an addon's action having failed when that happens.
- A very large creature can be within reach of your arm while its middle is
  out of trading distance. Where a skill that reaches no further than your
  arm says "within range" and the question says "not near", the skill is
  believed, and the answer is counted in the record (`large`).
- "Not near" never shows that an enemy is too far off for a skill that
  cannot be used up close, like a charge (since 0.5.52). Such a creature
  can stand beside you, too close to charge and out of trading distance,
  and up to 0.5.51 that was taken for an enemy beyond the charge's 25
  yards. A druid's Demoralizing Roar that landed on it twice was then taken
  to reach 26 yards, and the half circle came back for every enemy that
  far off, totems standing back among them.

The price: an enemy between 8 and 10 yards off is left out of a skill that
reaches 10 yards, and so is a large creature that you have not targeted and
whose middle is more than 8 yards off. This is the one part of the addon
that could not be tried in the real game before it was released: whether the
game answers the question in a fight on this client shows in the record
(`near`, under `ranges`).

**A proof is kept (since 0.5.46).** That a skill has told two enemies apart
(see the first of the three things below) is kept with your settings for
the version of the game. The next session believes what that skill says of
every enemy from its first answer.

How far a skill reaches is read out of its description ("all enemies within
10 yards"), from the game's spell data, and for the well known ones that say it
nowhere from a list (Thunder Clap: 8 yards). A skill whose reach is not known
leaves nobody out, and an enemy of whom the game says nothing counts as it
always did.

Three things could make such a proof wrong, and each is watched for:

- **A game that answers about your target whoever it is asked about, or
  that calls every other enemy within range.** What a range says of anybody
  but your target is only believed once it has said "out of range" of such
  an enemy in the same moment as "within range" of another enemy. Since
  0.5.48 a skill that calls every other enemy within range is also found
  out and no longer asked, so that the next skill of its range can speak
  (see the druid below). Before
  0.5.44 any two different answers in one moment were enough, a "no" of your
  target and a "yes" of somebody else among them. The notes of a druid
  showed that this proves nothing: asked of the action bar, Maul was within
  range of every enemy but the target, 186 times in an evening and never
  once out of range, while enemies in plain sight stood further off than a
  roar of 10 yards reaches. So a "no" of your target no longer counts as
  proof, and neither does any number of "yes" of the others.
- **A skill that cannot be used on some enemy at all** and says "out of
  range" of it. One that says so of an enemy the other skills put inside its
  range is not asked again.
- **A skill that reaches further than thought**, through a talent or in
  another version of the game. A cast that shows on an enemy taken to be out
  of reach is noted, and from the second such cast on the skill is taken to
  reach a yard past where that enemy stood. That is kept with your settings.
  Since 0.5.42 only a change in the very frame of the cast counts (a skill
  that hits all around you does not fly), and none while someone in your
  group or your pet fights beside you: their effects come and go on enemies
  out of your reach as well, and twice in a session was enough to give
  Thunder Clap a reach it does not have, and the half circle for every enemy
  that far off. A reach learned by an earlier version is forgotten once,
  when 0.5.42 first loads its settings, and found out again by two casts if
  it was right. The same is done once more when 0.5.52 first loads them
  (see trading distance above).

A cast with an enemy out of reach is not expected to show on that enemy, and
that it does not is never held against the skill. Since 0.5.45 the same goes
for an enemy that is left out without proof (5 to 30 yards off, for a roar of
10). Before, a roar used while its icon was hidden for want of anybody near
was counted as a roar that left nothing, and three of those in a row cost it
its icon. Such a cast is not taken to land on that enemy either. Its line in
the record says "out of reach" of both. The record's `reach` part
says what your game answered (see
[Checking it against your client](#checking-it-against-your-client)).

**Bars with no attack that tells how near an enemy is (since 0.5.35).** Some
bars hold nothing the game calls an attack that has a range, and yet a skill
on them goes no further than your arm. So where no attack on the bars has a
range, the skills the game calls neither an attack nor a help are asked in
its place. Most of them hit all around you and say
nothing. One that does answer is not known to answer about distance, so it
is only believed once the game has said both yes and no for it: a skill that
always gets the same answer tells nothing. Since 0.5.39 that is kept with
your settings for the version of the game it was heard on, so the next
session believes it from its first answer.

**A druid in bear form (0.5.44 to 0.5.48).** The game does call Maul an
attack, and answers for it. Of your target the answer is right. Of every
other enemy the action bar says "within range", however far off it stands,
so that range is never believed of them, and nothing else on a bear's bars
reaches so short a way. With 0.5.44 an enemy you had not targeted therefore
counted for a roar however far off it stood, and the roar kept its icon with
nobody within its reach. Since 0.5.46 the question whether an enemy stands
within trading distance tells of such an enemy (see above). The notes still
keep what each of the first four skills of a range says of enemies other
than your target, asked in both ways the game offers: of the button on the
action bar, and of the skill itself.

The notes of the evening of 2026-12-09 show one skill on a bear's bars that
does tell them apart. Feral Charge said "out of range" of enemies other than
the target 211 times and "within range" 18 times. It reaches from 8 to 25
yards, so since 0.5.45 an enemy it reaches is left out of a roar of 10 yards
(see above). Of an enemy it does not reach it tells nothing, too near or too
far: before 0.5.46 that one counted, and since then the question about
trading distance speaks of it. What Feral Charge has proven is now kept for
the next session, which believes it from its first answer.

The notes of the evening of 2026-12-10 show more. Asked about enemies other
than the target, Maul said "within range" 1,124 times and never "out of
range", through the action bar and through the skill itself alike. Bash and
Swipe, on the same bars and with the same range, said "out of range" 247
times and "within range" 877 times. They tell such enemies apart, and were
never asked for the range's answer, because Maul came first and always had
one.

Since 0.5.48 a skill that says yes of everybody gives itself away. It does
so where it calls an enemy within range that a skill which is believed puts
beyond its range: one that Feral Charge reaches is at least 8 yards off, and
so is one that a skill with a longer range does not reach. Once that has
happened with two different enemies, and the skill has never said "out of
range" of anybody but your target, it is not asked again in that session.
The next skill of its range is asked in its place (Bash, on those bars), and
is believed once it has told two enemies apart, like any other. A skill that
has done so is asked first for its range in every later session on that
version of the game, so those start with the one that tells. Whether an
enemy stands within trading distance never counts against a skill here: that
question goes by the middle of a creature, and your arm by its side. The
record keeps a line for each skill that is no longer asked. Bars with
nothing else that puts an enemy some way off (no charge, no longer range)
are not helped by this: there, only the question about trading distance
tells.

**What a cast of the skill itself tells (since 0.5.34).** The ranges of your
skills only tell apart the distances they happen to have. A druid in bear
form has nothing on the bars that reaches further than its paws, so nothing
there says that an enemy is more than 10 yards off, which is how far
Demoralizing Roar gets. A cast of the skill itself does say it. It shows on
every enemy within its reach, or the game says that it missed them. An enemy
in plain sight that the cast left untouched without a word was too far off,
and from then on it is left out of that skill, and of every skill that
reaches no further, like one proven to be out of reach. It counts again when
something puts it within reach: one of your skills reaches it, a later cast
shows on it, or the game says that a cast missed it or that it is immune. It
is forgotten when the fight ends.

An enemy walks. So since 0.5.35 it is only left out while one of your skills
would say when it has come that near: a skill that reaches no further than
the cast did, that the game answers about for this very enemy, and whose
answer is believed (of anybody but your target, only once it has said
"out of range" of such an enemy and "within range" of another at once). Where there is none, the enemy counts as it always did. With
0.5.34 it stayed left out to the end of the fight: on a druid, with nothing
on the bars to tell, an enemy that a Roar had gone past was twice in half an
hour found within reach later in the same fight.

This is only gone by where nothing else could have kept that enemy silent:
the game has been heard, in this session, to say what attacks do; it showed
or said something of that very cast on another enemy; your other skills do
not put the enemy within the skill's reach; and you are in no group, where
someone else's stronger effect of the same kind keeps yours off without a
word. It is also only gone by for a skill that has its icon and whose reach
the addon knows. The cast's line in the record calls such an enemy "passed
over".

### Without enemy nameplates

A nameplate is the one handle the game gives an addon on an enemy you have
not targeted: through it the addon can ask whether the enemy is in the fight
and how far off it stands, and hears when its effects change. So the addon
wants enemy nameplates on. What it does when it finds them off is one setting
with two choices:

- `/se nameplates on` (the default): it turns them back on.
- `/se nameplates off`: it leaves them off.

Whether it says so in chat is a second setting: `/se nameplates quiet` has it
say nothing about them, and `/se nameplates announce` (the default) has it
speak again. On the Advanced tab these are the row **If nameplates are off**
and the tick box **No chat warnings**. Up to version 0.5.42 they were one
setting with three choices: "Only tell me" is now "Leave them off" with the
box unticked, and "Do nothing" is "Leave them off" with the box ticked.

All it ever says about them without being asked is one sentence. After
turning them back on: "Enemy nameplates have been re-enabled, they are
required for Status Efficiency to accurately detect the statuses on enemies
around you." Where they stay off, because the addon is to leave them off or
the game did not let it turn them on, the same sentence with "are disabled"
in place of "have been re-enabled".

`/se nameplates` alone says what is set. The setting it looks at is the
game's own for enemy nameplates, the one the V key switches. The addon never
turns nameplates off, and leaves the setting alone while its icons are
turned off.

This happens every time nameplates go off, not only when you log in. The game
does not let an addon change this setting during a fight. Found off in a
fight, the addon says nothing yet: it turns nameplates on when the fight
ends, and says its sentence then. Should the game refuse out of a fight as
well, the addon says once that they are disabled and tries again every
minute. Nameplates that were off when you logged in are turned on then, with
the same sentence. Where the addon leaves them off, it says nothing for
logging in and waits for your next fight to begin.

While no enemy has a nameplate, a skill that hits every enemy around you is
judged on the enemies the game still names: your target, your focus, the
enemy under your mouse, the enemy the game's soft targeting picks, and the
targets of the people in your party. Each counts once, and only while it is
in the fight. The skill's icon is also no longer hidden for having nobody
within its reach, because the enemy standing next to you may be one that
nothing names.

The addon knows in two ways that there are no nameplates to go by. The game's
setting reads off. Or, whatever the setting says, you are in a fight within
10 yards of the enemy you have targeted and for two seconds not one enemy has
had a nameplate: where nameplates are shown, that enemy's own would be there.
The second way covers a client that does not let the setting be read and a
place where the game shows none, and nothing is said in chat for it. Both end
the moment an enemy's nameplate is seen. Nameplates that show while the
setting reads off are believed, and the setting is not for the rest of the
session.

What cannot be made up for is under
[Known limitations](#known-limitations). The record's `sight` part says what
your game showed (see
[Checking it against your client](#checking-it-against-your-client)).

### What the game decides itself

Since 0.5.33 the red X and the green check for your target are, wherever
that can be done, switched by the game and not by the addon.

In a fight the game hides the effects on an enemy from addons, so the addon
keeps books: what was cast, what the enemy reported, what the game said (see
[How it knows what is there](#how-it-knows-what-is-there)). Books can be
wrong. The game's own display of a unit's effects is not kept in the dark.
Since 12.1 an addon may ask the game to show a frame while a unit carries an
effect with one of a list of spell ids. The game shows and hides that frame
itself, in a fight as well, and never tells the addon which of the two it
did.

So for a skill this works for, the icon on the button is two marks in the
icon's place. The red X is on a frame of the game's, which the game shows
exactly while your target carries the skill's effect. The green check is
beside it, on a frame that begins where the game's frame ends: it has the
whole place while the effect is not there, and no room at all while it is.
The icons look and sit exactly as they did, and follow the size, the corner
and the pictures you chose. What changes is who decides. A cast that missed
without the game saying so leaves the check. An effect that is dispelled or
used up early brings the check back in that moment. The addon does not
learn what the game shows, and does not try to.

**Which skills.** Those that leave an effect on one enemy that goes on once,
judged on your target. Skills that hit every enemy around you, effects that
stack, your own buffs, and an enemy that is not your target (the one the
game picks for you with nothing targeted, or the enemies of a fight while
you have no target) are judged by the addon's books as before. So is every
skill while **Recast early** is above 0, because the game cannot say that an
effect is about to end.

**How far the game is trusted with a skill.** The game goes by spell ids,
and the id an effect is on an enemy under need not be the id of the skill
that put it there. So the addon waits until it has seen for itself.

- **Once a skill's effect has been read on an enemy under the skill's own
  spell id, the game decides alone.** That reading can only be done out of a
  fight, and most often happens in the very moment a fight is begun with the
  skill. It is kept with your settings, so it is needed once for a skill and
  not once a session.
- **Until then the game can only add an X.** Where the books have the green
  check, the two marks stand there and the game may show its X. Where the
  books have the X, the addon draws it as before. A frame that goes by the
  wrong spell id only never shows, so the icon is never worse off than by
  the books alone. A skill whose effect is on the enemy under another spell
  id than the skill's own stays this way: the other id is added to the ones
  its X goes by.
- **A skill another player's copy counts for** (see
  [Other players' effects](#other-players-effects)) goes by anyone's effect
  with those spell ids. Somebody else's copy may be of another rank, under a
  spell id of its own, which the game's frame would not show. So in a party
  or raid the game only ever adds its X for such a skill, and it decides
  alone only while you are in no group.

**What stays the addon's own X.** The game sees what is on your target and
nothing else. An enemy that is immune to the skill, another effect standing
in the skill's place, another player's copy that the books know of, and a
cast that is still on its way to the enemy are reasons for the red X that
the game's frame cannot show. For those the addon draws the X itself.

**When your target changes** the game's display does not follow by itself.
The addon tells it to look again, and takes the marks off the screen and
puts them back in the same moment, which has the game read the new target
afresh.

The frames can only be made out of a fight, so the addon makes them while
there is quiet, for each button that holds such a skill, and at most sixty
in one session. A skill that comes onto a button in the middle of a fight is
judged by the books until that fight is over. Whatever the game refuses, on
a client that has no such display for instance, leaves that button to be
drawn by the addon as it always was, and after three refusals the addon
stops asking for the session. Nothing is said in chat about any of this, and
there is nothing to set up or switch on. What was made and what was refused
is kept in the record (see
[Checking it against your client](#checking-it-against-your-client)).

### How it knows what is there

The game hides auras from addons during combat, your own buffs as much as an
enemy's debuffs, and addons get no combat log. So the addon uses whatever the
client still allows, best first:

1. **Reading the effects outright.** Out of combat this works and is exact. The
   addon also learns from it which spells leave which effects and for how long.
2. **Asking for one effect by name**, for effects the client leaves visible in
   combat.
3. **Counting your effects on the unit** without looking at what they are. A
   cast that adds one landed, a cast that adds none missed, and an effect that
   disappears early is noticed. This is only believed after the same fight has
   shown at least one effect this way, so an empty answer from a client that is
   simply hiding everything is never mistaken for "nothing there".
4. **Watching for the unit's effects to change.** In combat the game still
   tells an addon the moment a unit gains, renews or loses an effect, without
   saying which effect or whose. So a cast counts for nothing until the unit it
   was aimed at reports such a change right after it, and that goes for the
   first cast as much as for any other. A cast that misses changes nothing on
   the enemy, nothing is reported, and the button stays green. (Where the
   game also says "Miss" or "Dodge" of that enemy, the cast is settled there
   and then: see [Misses the game names](#misses-the-game-names).) The addon waits
   up to three seconds for the report: the full three for a spell cast from a
   distance, and a second and a half for a skill used at arm's length, which
   comes down as that skill's landings are timed. A skill used at arm's length
   is then held to what its landings have been seen to do:

   - once five of them, and four in five, have shown within 0.15 seconds of
     the cast, it is given a quarter of a second;
   - once three of them, and nine in ten, have shown in the very moment the
     cast was announced, it is held to that moment, give or take a twentieth
     of a second. That is how build 71139 reported every skill used at arm's
     length: 36 of the 40 casts in its record showed with no gap at all.

   The shorter the wait, the less often something else that changes on the
   enemy after a miss is taken for the cast landing. A landing that shows
   later than the skill is held to counts against the hold, so a skill that
   stops showing that fast gets its time back. What comes too late for a cast
   held to its moment is not taken for that cast, and a line about it is kept
   in the record (see below), so that it can be checked afterwards that no
   landing was turned away.

   Since 0.5.24 there is one case in which a later change is the cast after
   all. Now and then the game shows a landing a split second late: in the
   fights this was read from, a tenth of a second to half a second after the
   cast, about once in four hundred casts, and far more often while the game
   lagged. Such a cast used to be taken for a miss, and the button stayed
   green over an effect that was there. A game that says "Miss", "Dodge" or
   "Parry" of an enemy says so when it turns a cast away. So where it has
   been heard to say what attacks do, a cast that got no such word and showed
   nothing in its moment has not been answered yet. It is given 0.6 seconds,
   and the first change on the enemy in that time that could be its effect
   arriving is the cast landing: a report that only renewed effects, or one
   that only added effects on an enemy that did not carry the effect yet. The
   effect's time runs from that change. This is not done

   - once the game has turned something away on that enemy in the meantime
     (that word may be the cast's answer, as late as the change);
   - for a skill that hits every enemy around you while you are in a group,
     where the effects on an enemy change all the time for reasons that are
     not yours (it is done for such a skill while you fight alone);
   - once the cast showed in its moment on another enemy;
   - on a client that does not say what kind of change it reported, or sends
     no words about what attacks did.

   A stack is not counted for a landing that showed late, as before: the
   count is what is sure.

   Only a change that could be the cast's effect arriving counts. The client
   this was checked against (build 71139) hides what is in a report but not
   what kind of change it was: an effect added, one renewed, or one taken
   away. A report that only took effects away is never a cast landing,
   whatever went: the enemy died, an effect of its own or of another player's
   ran out, or one of yours did. On a client that does not show the kind, one
   change is still known for what it is: the one that comes just when an
   effect of your own on that unit was due to run out. That is put down to
   the effect ending, by its timing, and is not counted for a cast.
5. **Your own casts and a timer.** As a last resort a cast is assumed to land on
   the unit it was aimed at and to last as long as its tooltip says. That is
   only done for a unit the game reports nothing about, and on a client that
   has been found not to send those reports in combat (see below).

Debuffs on enemies and buffs on you are handled separately, so a client that
allows one and not the other is still used as far as it goes. `/se debug` shows
which of these the client allowed the last time the addon looked, for each of
the two, out of combat and in it.

The small icons the game's own nameplate draws over an enemy are not one of
these. The game keeps the list it draws them from closed to addons: from
0.5.25 to 0.5.29 the addon looked at it after each cast in a fight, only to
write down what it was shown, and on build 71139 the game refused every one
of 69 looks. So that look was taken out again in 0.5.30, and the icons go by
the five ways above.

### Checking it against your client

What a client allows in combat differs from one version to the next. The addon
listens for reports about you, your target, your soft target and the
nameplates, and judges a cast by them from the first one on. It does not wait
to hear a report before it counts on them, because until then every miss would
show a red X.

A client that does not send them is found out by its silence. After three
casts in a row with nothing at all reported through one of those four (six
where an earlier session on the same client version did hear reports there),
the addon stops waiting for them there, and a cast is assumed to land, as in
step 5. It says so in chat, once, remembers it for that client version, and
goes back to judging by reports the moment one arrives.

It also keeps a short record of what your client really sent: how many changes
were reported and through what, what came with them (described in words, such
as "sealed table"; nothing is read out of it), what kind of change each said
it was (an effect arriving, one going, both, or nothing said, and of the ones
arriving how many only added effects and how many only renewed them), how many were
put down to an effect of yours running out, how many only took effects away
and how many of those came while a cast was waiting to be judged, which
requests the game refused, how each of the last 40 casts was judged
("changed", "silent", "missed" and so on), how the casts of spells without an icon came
out, and for each spell you cast which words of its tooltip were read as an
effect's length and which time was passed over, which words say how often its
effect stacks (`stacks`), what the game's own data gave for that (`gameStacks`:
a number, `false` for an effect that goes on once, and nothing where the game
would not say; `gameOnce` is there where a game that can be asked had the
effect as going on once), and which words show the effect to be each caster's
own (`own`). It also holds what was heard of the casts of the people in your
group (`others`): how many, for how many of those made in a fight the game
said which spell it was and for how many it kept that back, how many were of a
spell of yours that another player's copy counts for, how many of those were
seen to land, how often another player's copy was read for how long it lasts,
and how often the game said with it who had put it there. With them, how often
an effect of yours was found to have made way for someone else's (`taken`),
on how many more enemies theirs was taken to be with it (`spread`), and a line
for each of the last 20 times (`lines`). And the last 20
changes that came too late for a cast held to its moment (`late`), each with
whether it was taken for the cast landing late after all. And what
the game said attacks did to enemies (`combat`): through how many unit names
the addon could listen for it, how often it heard something and how often the
word was kept from it, each word with how often it came, a line for each of
the last 20 times the game said "Immune" with what that was taken for, a line
for each thing learned from it, how the game named the kinds of the
enemies you met (by number, by name only, or not at all), and how often it
said what sort of creature an enemy is, with how many of them were totems
(and of those, how many were known by their name alone: `named`), the
creatures taken for totems by how they behaved, with the sort the game files
each under (`like`), and how many came with the game's number for the sort,
the words by which a
skill on your bars was read to work on some sorts only (`only`), and how often
such a skill began having a creature before it that it does not work on
(`unfit`), all under `sorts`. And a line for each of the last 20 times a skill
that hits every enemy around you kept its icon on the half circle in a fight
for two seconds or more (`halves`): the enemies within its reach counted as
lacking its effect, with the sort of creature the game files each under, how
far off the ranges of your skills put it, and whether the game lists no
fight between it and you. A cast's own line
ends with the words the game said of its targets in that moment. And what the
game said when asked whether an enemy is within the range of a skill
(`reach`): how often it said yes, no or nothing, of your target, your soft
target and the nameplates, which ranges said no of an enemy other than your
target and yes of another enemy at once, and so are believed of enemies other
than your target (`proven`), how
often each skill began leaving an enemy out of its count (`left`), how often
a cast went past an enemy that was then taken to be out of reach (`passed`),
how often such an enemy was found within reach again (`back`) and how often
it counted again because no skill would have said so (`untold`), and a line
for everything out of the ordinary (`notes`). For each range that was asked
(`ranges`, named like `0-5`) it keeps what was said of your target and of
the others, the skills that were asked with whether each has ever answered
(`skills`), whether they are skills the game does not call attacks
(`unsure`), and what each of its first four skills said of enemies other
than your target, asked of the action bar (`bar`) and of the skill itself
(`book`), each counted as yes, no or silent (`said`, since 0.5.44). The
question whether an enemy stands within trading distance has its own entry
there (`near`, since 0.5.46), and `large` counts how often it said "not near"
of an enemy that a shorter range put within reach. With your settings are
kept which skills have told enemies apart (`told`) and whether the game
refused that question (`shut`), each for the version of the game. And whose
fight the enemies
near you were in (`fight`): how many were in yours (`yours`) and how many in
a fight with somebody else and left out for it (`theirs`), each counted once
in a fight for each side it was found on, how many of somebody else's became
yours (`turned`) and how many of those did so within a second and a half
(`quick`), with a line for the first one of a
fight that was left out (`notes`). Each area skill's entry under
`spells` gives how far it is taken to reach (`reach`) and the words that was
read from (`around`), and every skill's entry says whom the game says it is
for (`aim`: enemy, friend, self, or nothing). And what was seen of enemy nameplates (`sight`): for
each kind of place you fought in (`none` is the open world, `party` a
dungeon) the number of fights, in how many of them an enemy's nameplate was
seen, in how many the game announced a nameplate at all and how many began
with the setting off (`fights`), the most enemy nameplates seen at once
(`most`), how often there were none to go by and why, and how often they came
back (`blind`), how often your focus, the enemy under your mouse, the game's
pick and a party member's target stood in as a further enemy, were one already
counted, or could not be told from one (`handles`), how often the addon turned
nameplates on (`switched`) and was refused (`refused`), whether the game calls
the setting protected (`secure`), and a line for each change of the setting
and for anything out of the ordinary (`notes`). And, since 0.5.26, what was
seen of effects that take each other's place (`places`): how often one effect
was read taking another's place (`swaps`), how many pairs came to count for
each other by that (`counted`), how often two such effects were read on one
unit together after all (`together`), and the last of these in words
(`lines`). The same lines say when, in a fight, a cast of yours landed on an
enemy that did not have its effect in the very moment another effect went
from that enemy, with what the addon had in its books for that enemy
(`fights`). Nothing is decided by those: in a fight the game does not say
which effect went. They are kept to find out whether such moments could
teach the addon more. `/se debug`
prints the summary. The full
record is saved with the addon's settings at the next `/reload` or logout,
under `report` in `WTF\Account\<account>\SavedVariables\StatusEfficiency.lua`,
and is the thing to send with a bug report. It holds spell names, counts and
timings, and no character or account names.

The same record says what the game answered about each skill being usable
(`usable`) and which of the three ways of asking got the answer, in a fight and
out of one (`usableFrom`), and what it said of your party or raid (`group`):
how often that turned to someone fighting close by, someone fighting but nobody
close by, nobody fighting, or the game not saying. Next to it, under `panel`, is
what the settings panel
found out about this client: which of the game's controls it kept, which fonts
it had to replace, which labels were a tight fit, how much room the Options
window gave the page, and which skills the game had no picture for.

Since 0.5.33 the record says what the game was left to decide, and since
0.5.32 it holds one thing the addon only looks at, which changes no icon yet.

- **What the game decides** (`game`, see
  [What the game decides itself](#what-the-game-decides-itself)). How many
  pairs of marks were made this session (`pairs`), how many the game refused
  (`refused`, with the first reason in `why`), why the addon stopped asking,
  if it did (`off`), how often the pairs on the screen took word of a new
  target and how often they refused it (`retarget`), and for each skill how
  far it is left to the game (`skills`): "the game decides", "the game
  decides, out of a group" or "the game adds". The spell ids a skill's effect
  was read under are kept with the rest of what was learned about the skill
  (`learned`, under `ids`).
- **Notices of an enemy's stats changing** (`stats`). The game sends a notice
  when a unit's attack speed, attack power or armor changes, and some effects
  change exactly those: Thunder Clap slows attacks, Demoralizing Shout lowers
  attack power, Sunder Armor takes armor away. For each of the three, the
  record counts the notices that came in a fight and out of one, through which
  name of the unit, whether the game let the value be read (and which way it
  went where it did), what the enemy's own report of that moment said, and
  whether it was the moment of a cast of yours or of someone in your group,
  with a line for each of the last 20. Your own casts in a fight are counted
  next to them (`casts`), as is whether the game said stats were kept secret
  just then (`restricted`).

## Known limitations

- **The game only decides for your target, and only for some skills.** See
  [What the game decides itself](#what-the-game-decides-itself). Wherever it
  does not decide alone (an enemy that is not your target, a skill that hits
  every enemy around you, an effect that stacks, a buff, a skill whose effect
  has not been read under its own spell id yet, a skill another player's copy
  counts for while you are in a group, every skill while **Recast early** is
  above 0), the limitations below hold as they did. Where it does, the ones
  about misses the game does not name, about effects that end early and about
  effects the addon had no chance to read no longer reach the icon.

- **In a fight, an effect that counts as your skill's own is only known of
  where it was read before the fight or its cast could be followed.** The
  game hides the effects on an enemy while you fight. An effect another
  player puts on an enemy during the fight is known of when that player is in
  your party or raid and the game names the skill they cast. An effect from
  someone outside your group, or one the game does not name, shows as the
  green check until the fight is over. An effect that was read before the
  fight and is renewed during it counts as gone when its first run would have
  ended. And the addon only learns by itself which effects take each other's
  place outside a fight, where it can read them: in a fight, name them with
  `/se same`.

- **In combat the addon is told that a unit's effects changed, not which
  effect or whose.** The game hides what is in that report from addons. The
  most a client lets through is the kind of change: an effect arriving, being
  renewed, or going. So a cast counts as landed when an effect arrives or is
  renewed on the unit within moments of it. Another effect arriving there in
  the same moment (another player's debuff landing, an effect the enemy puts
  on itself, an effect of your own that a talent or a weapon adds) passes for
  your cast, so a miss the game does not name can still show a red X now and
  then, more often in a group than alone. Where the game does name it
  ("Miss", "Dodge" and the like) the word does not say whose attack missed,
  so the button shows the likelier answer, which is wrong about one time in
  ten (see
  [When the game says two things at once](#when-the-game-says-two-things-at-once)).
  On your own buffs this is weaker still, because your effects come and go all
  through a fight.
- **On a client that does not show what kind of change a report is, an effect
  going is told from a cast landing only by its timing.** Build 71139 shows
  the kind, so there this is left for the rare report that says nothing (one
  that says everything on the unit may have changed). Elsewhere any change on
  the unit within moments of a cast passes for the cast: an effect of the
  enemy's own or another player's running out as much as one arriving. One of
  your own effects running out is known by when it happens: a change that
  comes just when an effect of yours on the unit was due to end is put down
  to that, and not to a cast. Three things follow:
  - It needs the effect's length to be right, and the game to report the
    ending when it happens. The addon keeps count, and stops doing this for a
    spell whose endings went unreported twice and more than one time in three.
    An ending that goes unreported while someone in your group or your pet
    fights beside you is not counted for an effect that anyone's copy counts
    for (since 0.5.42): their cast may have renewed it unseen, as another
    warrior's Sunder Armor renews yours.
  - For an effect you renewed before it ran out, it rests on the renewed
    effect ending one full length after the renewal. If the game gives a
    renewed effect extra time, its ending comes later than expected and can
    pass for a cast.
  - A change in the very frame a cast is announced goes to the cast, because
    that is when the game reports a landing. So a cast that misses in the exact
    frame another of your effects ends shows a red X, unless the game named
    the miss. And an effect renewed in
    its last tenth of a second, where the report comes a frame apart from the
    cast, shows a green check until the next cast.
- **"Close by", for a fight that someone in your group is in, means close
  enough for the game to show them to you**, which is about a hundred yards.
  The game's own test for a group member being in range (about 40 yards)
  answers addons with a hidden value, so it is only asked where the game will
  not say whether it shows the member to you.
  A member the game will not answer about is not counted: whether they are in
  combat, or whether they are close by. `/se debug` says what was found, under
  "Your group".
- **Only your group and your pet are known to fight beside you.** A player
  outside your group who fights the same enemy, or a friendly creature (a
  guard, someone you escort), puts effects on it too, and the game does not
  say so. In such a fight your casts teach the addon what they would on your
  own: a change of theirs in the wait of a cast can count for the skill. A
  skill that leaves nothing still needs six casts, four in five of them
  followed by a change, to earn an icon that way. What is kept for good asks
  for more: how far a skill reaches is only learned from a change in the
  very frame of the cast, and so, for a skill used at arm's length, is that a
  kind of creature takes a skill after all.
- **An effect that ends early in combat is not noticed.** A debuff that is
  dispelled or used up, or a buff that is removed, keeps its red X until its
  timer runs out or the fight ends. The game says that an effect went from the
  unit, and not which one. A buff you already had when the fight began keeps
  its real end time.
- **A cast is still assumed to land where the addon has nothing to go on.**
  There a miss shows a red X for the length of the effect, unless the game
  named the miss in the moment of the cast (which it can only do for an enemy
  that is your target, the game's pick, or showing a nameplate). In a group
  the opposite can then happen too: somebody else's attack missing that enemy
  in the very moment of your cast leaves the green check on a cast that
  landed. That covers three cases:
  - an enemy that is neither your target nor showing a nameplate;
  - a client that has been found not to report changes in combat (see
    [Checking it against your client](#checking-it-against-your-client));
  - a spell you set to **Always** show an icon (or `/se track`) that the enemy
    does not answer: once two or more of its casts have been watched and fewer
    than half were followed by a change, the addon takes your word that it
    leaves something it cannot see. A buff set to **Always** is taken to land
    from its first cast. Both end once an effect with the spell's own name has
    been read off a unit.
- **A very slow landing can be taken for a miss.** An effect that shows up more
  than three seconds after its cast (a slow missile from far away) is not put
  down to that cast, and the button stays green. A skill used at arm's length
  that has always shown in the moment of its cast and for once shows later is
  taken to have landed if that is within 0.6 seconds (since 0.5.24, see
  [How it knows what is there](#how-it-knows-what-is-there)); later than
  that, or where one of the exceptions listed there holds, the button stays
  green as well. The record keeps a line about each such change (`late`).
- **In a fight, another player's effect is only seen through their cast.**
  The game hides what is on a unit, so their copy is followed by the cast that
  put it there (see [Other players' effects](#other-players-effects)). That
  leaves these gaps, and in each of them the button stays green or yellow
  where a red X would be right, never the other way round:
  - The game has to say which spell a group member cast. Its documentation
    lets a client keep that back during a fight, and build 71139 does, so
    there their casts cannot be followed. The record says what your client
    does, under `others`.
  - Where their casts cannot be followed, their copy is only found out once
    it has taken the place of yours, and only when yours was due to run out
    (since 0.5.31, see [Other players' effects](#other-players-effects)).
    Their copy on an enemy that did not carry yours is not known, unless it
    came in the same moment as one that did, for a skill that hits every
    enemy. And when they renew their own copy, that is not seen either: the
    red X can turn green before theirs runs out.
  - Only the casts of people in your party or raid are heard, and only a cast
    that the unit answers with a change in the same moment counts.
  - An effect that was already on an enemy when the fight began, and that the
    addon had no chance to read, is not known.
  - Your own cast still finds some of it out: where the client shows that your
    cast only renewed an effect, the effect was there already, and a stacking
    one is counted as two.
- **How long another player's effect lasts is a careful guess until it has
  been read.** Theirs is given two thirds of the time yours lasts, so the red
  X can turn green up to a third early when theirs lasts as long as yours.
  Once their copy has been read off a unit out of a fight, with the game
  saying who put it there, their casts are given what theirs really lasts.
  Whether the game says who put an effect there is in the record too
  (`others.sourced`).
- **Effects that go by different names are not known to exclude each other.**
  Two skills whose effects do not stack with one another (two different
  shouts that raise the same thing, say) are each judged by their own name.
- **Stacks are counted in a fight, not read.** The count can fall behind the
  real number: a stack added by someone outside your group, or by a group
  member whose cast the game kept secret, or by a cast of yours whose landing
  was reported a moment later than usual, is not counted. The button then
  shows the green check where the red X would be right. It is put right
  when the effect is read out of a fight.
- **An immune enemy is only known by the game's word for it.** If a client
  does not send that word to addons, or keeps it secret during a fight, no
  enemy is ever learned to be immune and the green check stays, as before
  0.4.2. `/se debug` and the record (`combat`) say what your client does.
  The same goes for these, in each of which the green check stays where a red
  X would be right:
  - a skill whose damage lands while only its effect is refused, where the
    game's data does not name it as such a skill (see
    [Immune enemies](#immune-enemies)), or a skill the data does not have;
  - a spell that takes a while to reach its target, which is answered when it
    arrives and not when it is cast;
  - an "Immune" that came together with a miss (see
    [Immune enemies](#immune-enemies)).

  `/se immune <skill>` adds such a creature by hand.
- **A shield can still be taken for a lasting immunity** when nothing else is
  turned away while it holds. If a skill of yours with an icon is the one
  thing an enemy's shield turns away, that enemy keeps the red X after the
  shield is gone. If you were also fighting on your own and your hits landed
  within four seconds before and after, or it happens with two of a kind, the
  kind is kept as immune. This takes a shield that comes and goes between two
  of your swings, before the skill has ever been seen to land on that kind of
  creature. Casting the skill once all the same puts it right for good: the
  effect is seen to land, and that kind is never counted on as immune again.
  So does `/se immune forget <skill>`.
- **A kind of enemy is only known to be immune after the game has said so
  once.** The first cast at the first one of its kind still shows the green
  check.
- **A totem counts as immune to every skill until the skill is seen to work
  on one** (see [Immune enemies](#immune-enemies)). A skill that does work on
  totems shows the red X on a totem, and is judged without it, until then:
  until its effect is read off a totem out of a fight, or it was seen to land
  on totems twice. `/se immune forget <skill>` starts that over. Where a
  client does not say during a fight what sort of creature an enemy is, a
  totem put down in the fight is judged like any enemy, as before 0.5.28. The
  record says what your client does (`combat`, under `sorts`). A totem the
  game files under another sort, and whose name does not say it is one, is
  only taken for one once a skill that hits every enemy around you has passed
  it by (since 0.5.51): until then it keeps that skill's icon on the half
  circle, and the first of its kind in a session costs one cast.
- **Which sorts of creature a skill works on is only known where the game's
  spell tables say so, or the skill's description does, in English and in
  one of a few wordings** (see
  [Skills for some sorts of creature](#skills-for-some-sorts-of-creature)).
  The tables are those of one build of the game, and they are only gone by
  for a debuff on an enemy. A skill they do not have, whose description puts
  it another way ("Scares a beast") or is in another language, keeps its
  icon on every creature, as all such skills did before 0.5.47. A player
  keeps the icon whatever they are, and so does a creature whose sort the
  game does not tell. The record keeps what was gone by for each skill on
  your bars: the sorts the tables give, or the words that were read
  (`combat`, under `sorts`).
- **How far off an enemy stands is only known through the ranges of your own
  skills, through whether it stands within trading distance, and through
  what a cast shows** (see [Enemies out of reach](#enemies-out-of-reach)).
  Where the game does not answer the question about trading distance, or
  refuses it, and there is nothing but melee skills on the bars, an enemy 6
  yards off and one 30 yards off look the same, and neither is left out of a
  skill that reaches 8 yards until that skill has been cast once and gone
  past one of them. So the yellow half circle can still show there for an
  enemy out of reach until the first cast, and in a group, where a cast
  going past an enemy is not gone by. It also shows where the game answers
  for nothing that would say when such an enemy has come near: the enemy
  counts then, as it did before 0.5.34. Where the question is answered, an
  enemy between 8 and 10 yards off is left out of a skill that reaches 10
  yards, and the question is not believed of enemies other than your target
  until the game has told two of them apart once, which the first fight
  with two enemies at different distances does.
  And an enemy that a cast went past stays left out until something puts it
  within reach again: one that has since come nearer than the skill reaches,
  but no nearer than your other skills can tell (between 5 and 10 yards off,
  for a Roar and a skill that reaches as far as your paws), shows the red X
  until the next cast.
- **Whose fight an enemy is in comes from the game's list of whom it has a
  quarrel with** (see [Whose fight it is](#whose-fight-it-is)). An enemy
  another player is fighting is left out even when it stands within your
  skill's reach and the cast would land on it. In a raid, and wherever the
  game does not answer, every enemy near you that is in a fight counts.
- **A skill is held to the moment of its cast only after three landings.**
  Until then its casts are waited for a little longer, and in that time
  another effect arriving on the enemy after a miss can pass for the landing,
  unless the game named the miss.
  The first three landed casts of each skill after updating to 0.4.0 are
  judged that way.
- **Where the game's spell data does not know a skill, spell detection is a
  guess from the tooltip.** (See
  [The game's own spell data](#the-games-own-spell-data) for which skills it
  leaves out.) A spell whose tooltip
  gives a time gets an icon unless the words around that time say it is
  something other than an effect's length (see point 4 under
  [Which spells get an icon](#which-spells-get-an-icon)). Those words are read
  in English only, as are the ones that say how often an effect stacks and
  whether it is each caster's own. No list of wordings is complete, so a skill that leaves
  nothing behind can still start out with an icon. It does not keep it: once
  its first three casts have all left nothing, or six casts have been watched
  of which at most one left anything, the addon drops the icon by itself and
  says so in chat, so that an icon never just goes missing. It can watch that
  out of combat, and in combat for a spell cast on enemies (the enemy's
  effects do not change). For a buff it needs a client that lets it count
  effects in combat. Otherwise use `/se ignore <skill>`. A real status spell
  can lose its icon this way when its first three casts all miss, or after a
  long run of misses, on a client that does not name a miss to addons (a cast
  the game called a miss is not held against the skill), or after casts at
  immune enemies that the game did not call immune (one it did call immune
  is not held against the skill either). It
  keeps being watched, and gets its icon back by itself, with a line in chat,
  once at least two in five of its casts have left something. `/se track <skill>` gives it back at once. The
  other way round, a real status spell whose tooltip words its length
  unusually is still given its icon, because only the wordings listed in
  point 4 are ruled out.
- **Spells with no target** cannot be recognised from the tooltip. The game's
  spell data knows most of them. Of the rest, an area
  debuff gets an icon when it is on the small built-in list, when you add it
  with `/se track <skill>`, or once its casts have been seen to work (point 5
  under [Which spells get an icon](#which-spells-get-an-icon)). Such a buff
  is recognised once its buff has been
  seen on you out of combat, or straight away with `/se buff <skill>`.
- **In a fight, `/se early` goes by the addon's own count of an effect's
  time.** The game does not tell an addon when an effect on an enemy ends
  during a fight, so the addon counts from your cast, and the green check
  comes as early as that count says. Whether the game gives an effect that is
  renewed before its end more time than a fresh one has not been seen on this
  client. If it does, the check comes that much sooner than the real end.
- **Durations come from the tooltip.** When a tooltip gives no duration the
  addon assumes 12 seconds until it has seen the real effect. Fix one with
  `/se duration <skill> <seconds>`.
- **An effect named differently from its spell** cannot be looked up by name, so
  that spell falls back to counting, change reports or timers.
- **Buffs that switch each other off** (stances, forms and aspects, or a spell
  that turns its own buff off when cast again) are followed correctly out of
  combat. In combat, when the client hides your buffs, the addon only knows
  what you cast, so the buff that was switched off keeps its red X until the
  fight ends.
- **Buffs on other people** are only judged on the friend you have targeted.
  The addon does not look across your party, so a buff never shows yellow for
  being on some of you and not on others.
- **A buff that always shows a green check** because it is meant to be used
  only now and then (a defensive cooldown) can be hidden with
  `/se ignore <skill>`.
- **Without enemy nameplates most enemies cannot be seen at all.** The addon
  turns nameplates back on unless you tell it not to, and the game keeps it
  from doing so during a fight (see
  [Without enemy nameplates](#without-enemy-nameplates)). Until they are on, a
  skill that hits every enemy around you goes by your target, your focus, the
  enemy under your mouse, the game's pick and your party's targets, and:
  - An enemy that none of those names is not counted. The icon can show the
    red X while such an enemy lacks the effect, and the green check where the
    yellow half circle would be right.
  - The game reports changes for your target and for its own pick, and for no
    other of these enemies, so a cast is taken to land on the rest. A miss on
    one of them shows as landed.
  - An enemy that is first named after a cast is not known to carry the
    effect, so the icon goes back to yellow or green for it.
  - How far off those enemies stand is still asked, and one proven out of
    reach is left out. The icon is not hidden for having nobody within reach.
- **Casts aimed somewhere else** (a mouseover or focus macro, or a buff cast on
  yourself with a modifier key while a friend is targeted) are judged against
  your current target. In combat that unit reports no change, so the cast is
  taken to have left nothing.
- **When the client hides who an enemy is**, enemies are told apart by their
  nameplates. With nameplates off, switching away from an enemy and back forgets
  what was on it, and an enemy that turns up under another name (first under
  your mouse, then as your target) is taken for a new one.
- **Action bars.** The default bars are supported. Bartender4, Dominos and ElvUI
  buttons are picked up by name but have not been tried.
- **Whether a skill can be used is only as good as what the game tells.** Where
  the game answers about the action, that answer is used as it comes. Where it
  does not, and the addon falls back on the spell or on the button's colours, a
  "cannot be used" from either is believed only once that source has been
  right: checked against the action bar while it still answered, or seen to say
  "yes" or "short of rage" about the same skill. Until then the icon shows. On
  a bar addon that paints its buttons in colours of its own, or keeps them from
  being read, the colours say nothing and the icon shows as well.
- **The game's own icons** (ready check marks, raid markers) are named by their
  usual texture paths. If one shows up blank in this client, pick another.

## Development

```
StatusEfficiency/     the addon; this folder is what gets installed
  StatusEfficiency.toc
  Compat.lua          every call into the game, guarded against secret values
  Data.lua            what the game's own spell tables say each skill leaves (made by tools/gen_spell_data.py)
  Icons.lua           the three results and the icons on offer
  Spells.lua          which spells leave a status effect, and for how long
  Tracker.lua         which of your effects are on whom
  Core.lua            action buttons, enemies, casts, the update loop
  Options.lua         the settings panel
  Commands.lua        the /se command
  Media/              the shipped icons, 64x64 TGA, and Logo.tga, the addon's own icon
tests/                a pretend game client and the scenarios run against it
tools/make_icons.py   draws the icons in Media/
tools/gen_spell_data.py  makes Data.lua from the game's spell tables
```

The addon is plain Lua 5.1, the dialect the game embeds, so the tests load it
unchanged into a Lua 5.1 runtime where `tests/wow_mock.lua` stands in for the
game. The mock imitates secret values (they throw when compared, indexed or
used in arithmetic), the different ways a client might restrict aura queries
in combat, the reports a client sends when a unit's effects change, and the
casts of the people in your group, with the spell readable or kept secret. By
default every aura query is refused in combat, as the documentation has it,
and only those reports get through. What comes with a report is played two
ways, and every scenario is run under both: the way build 71139 was seen to
send it, where the kind of change shows, and the way the documentation
describes it, where nothing does. It can also be told to lack or
break the game's controls, fonts and art, to draw text wider, to give the
Options page less room, to keep back what it says about using a skill, and to
have enemy nameplates off, with the setting locked during a fight, unreadable
or refused, so that each thing the addon does by itself has a scenario.

```
pip install lupa
python3 tests/run_tests.py                # everything, both ways a client reports changes
python3 tests/run_tests.py settings       # only scenarios with "settings" in the name
python3 tests/run_tests.py --only lists   # only the way build 71139 reports them ("sealed": the documented way)
```

The scenarios give the same results on Windows as on Linux (on Windows the
command is `python` or `py -3`). The runner makes the Lua inside Python sort
letters and punctuation the way the game does whatever the computer's language
settings are, and stops with a message if it cannot.

`tools/checks/` holds the checks that are run before a release, besides the
scenarios. They need `lupa` as well, and each says more at its top.

```
python3 tools/checks/list_globals.py                    # every global the addon reads or writes (catches typos no scenario reaches)
python3 tools/checks/break_one_at_a_time.py --check     # does the list of deliberate mistakes still fit the code?
python3 tools/checks/break_one_at_a_time.py --jobs 16 --scratch /some/empty/folder
                                                        # make each mistake in a copy and see that a scenario notices
python3 tools/checks/compare_tooltip_readers.py         # which tooltips the changed reader reads differently
python3 tools/checks/replay_saved_fights.py <saved file>   # play a few fights from a saved settings file
python3 tools/checks/show_saved.py <saved file> keys       # look into a saved settings file
```

`break_one_at_a_time.py` holds some 2,000 ways of breaking the addon, one line
changed at a time. A mistake that no scenario catches means a rule nothing
holds the addon to. The whole run plays the scenarios once per mistake, so it
is the long one: about ten seconds each, shared over as many copies as
`--jobs` says. It never changes the checkout, only the copies it makes.

A saved settings file is the player's own data: the last two tools only read
the copy they are given, and no such copy belongs in the repository.

To make `Data.lua` again from a newer build of the game, save its tables from
wago.tools as CSV files in one folder (`tools/gen_spell_data.py` says which
tables and where, at its top) and run:

```
python3 -I tools/gen_spell_data.py <folder of tables> --report report.txt
```

It stops with an error when a skill whose answer is certain (Battle Shout,
Rend, Wrath and others it names) comes out differently, and the report lists
every skill by name with its code, and those it left out. The scenarios
starting "data:" check the shipped file against the skills on a warrior's and
a druid's bars.

To redraw the icons (needs Pillow):

```
python3 tools/make_icons.py
```
