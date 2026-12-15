# Antidote

Decursing for **World of Warcraft: Forever** (client 1.60.x, Interface 16001), from dungeons to raids. Antidote shows you *who to cure next* and lets you cure them with *one key*.

It works everywhere: solo, in 5-player dungeons, in raids of up to 40, and in the open world, in and out of combat.

Languages: English, Deutsch, Español (España and México), Français, Italiano, Português (Brasil), Русский, 한국어 and 繁體中文. Antidote follows your game's language; `/anti lang` or the Display tab switches it (to English, for example) for all your characters, after a reload.

## Installation

1. Copy the `Antidote` folder into `World of Warcraft/_retail_/Interface/AddOns/`.
2. Start WoW Forever and enable *Antidote* in the AddOns list.
3. Bind the Antidote key in *Esc > Options > Keybindings > AddOns > Antidote*, or with one command, for example `/anti bind CTRL-D` (that key loses its previous binding).
4. Prefer an action bar button? `/anti macro` creates an "Antidote" macro (`#showtooltip` + `/click AntidoteMacro`), and `/anti macro 2` creates the one for your secondary spell. Drag it from `/macro`, character tab, onto any button.

## Usage

| Action | Effect |
|---|---|
| Antidote key, out of combat | Cures the next player in the list, with the right spell for the debuff type; with nobody left to cure in your group, your mouseover, otherwise your friendly target, in your group or not |
| Antidote key, in combat | Hovered square, otherwise your mouseover, otherwise your friendly target, in your group or not |
| Antidote key with the mouse on Quick dispel | A click on it (any key, out of combat) |
| Antidote key 2 | Same, with your secondary spell (priest: disease, druid: poison, shaman: disease) |
| "Antidote" macro | Exactly the Antidote key, on the action bar button of your choice (`/anti macro 2` and `3` for keys 2 and 3) |
| Click the Quick dispel button (top of the grid), out of combat | Cures the next player with the right spell for their debuff, whatever the mouse button (grey in combat) |
| Left-click a square | Spell 1 |
| Right-click a square | Spell 2 |
| Shift-click / middle-click | Target |
| Ctrl-left-click a red (mind-controlled) square | Your class's answer, if you want it (option, on by default) |
| Antidote key 3 | Same as Ctrl-left click, on the red square under the mouse (not bound by default) |
| Hover a square | Tooltip: name, debuffs, how long they have waited, who takes them; bottom right, what your clicks and keys cast |
| Left-click the minimap button (or right-click the unlocked grid) | Options |
| Right-click the minimap button | Show or hide the grid |
| **Alt + drag** the grid | Move it with its button (out of combat), locked or not |

The **Quick dispel** button at the top of the grid shows the spell that cures the next player, framed in the debuff's colour, in a pulsing golden halo while one click is all it takes; a dim grey icon when it cannot be used: nothing to cure, or in combat; its tooltip says which. Squares take the colour of the debuff you can cure (blue magic, purple curse, brown disease, green poison), the next player gets a golden halo (out of combat, while the Quick dispel button holds the halo, their square keeps a thin golden frame: one place to click), out-of-range players are dimmed, and a red **!** marks crowd control. Pets get smaller squares, like in Decursive. Squares are 20 pixels by default (pets 16), like Decursive's. Sizes are counted in whole screen pixels, so every square is exactly the same size whatever your UI scale. For two-spell classes, a small **1** or **2** on each square tells you which key or mouse button cures it. A mind-controlled player's square turns red.

**Debuff icon** (option, off by default: "Show the debuff's icon in squares" in the Display tab, or `/anti icons on`): a lit square also shows the icon of the debuff that lights it, in its middle; the colour stays as a thin frame around it and the **1** / **2** stay in the corners, so you see what you are about to dispel. Out of combat Antidote draws it; in combat the game draws it on the squares it colours itself, without Antidote learning which debuff it is. One icon per square: the first debuff of spell 1, otherwise of spell 2; if a player has two debuffs of the same type, the game decides which one your spell removes. Small squares make small icons (16 pixels at the default 20-pixel size). Turning it on or off in combat changes the game-coloured squares when the fight ends.

**Abolish Disease / Abolish Poison**: once your Abolish lands on a player (cast by a square, the Quick dispel button or the Antidote key), Antidote passes them over for 7 seconds, two ticks of the spell plus a second of margin, so you do not cast it again for nothing; their square keeps its colour and its tooltip says how long is left. Out of combat Antidote sees the buff itself: if an enemy dispels it, the player is offered again at once, and so are they if what is left on them is a type Abolish does not remove. Option: "After a successful Abolish, wait 7 s" (Character tab), on by default.

**Stop my cast to dispel** (on by default, Character tab): like Decursive, every click of a square, an Antidote key or the Quick dispel button first stops the spell you are casting, then dispels. Without it, a click in the middle of a heal is refused by the game. A warlock's Devour Magic is cast by the felhunter, so it never stops your own cast. Ctrl-left click on a mind-controlled player (key 3) does not stop it either.

**Players outside your group** (on by default, "Square for a non-group target" in the Display tab): target a friendly player or NPC with a debuff you can cure, and a square for them appears beside the Quick dispel button. It works like the others: left click spell 1, right click spell 2, or an Antidote key with the mouse on it. It goes away once they are clean. In combat the game hides debuffs, so the square shows for any friendly target outside the group, and the game colours it if there is something to cure. It makes no sound, the Quick dispel button never picks it, and your group always comes first for the Antidote key. Helping a player flagged for PvP flags you too: the square's tooltip warns you. Without targeting them, point your mouse at them and press the Antidote key.

When a cure fails because the player is **out of line of sight**, Antidote passes them over for 3 seconds: the next press of the Antidote key, and the Quick dispel button, go to the next player (to them again if they are the only one). With sharing, you back the others up after the usual delay, so two dispellers never jump on the same player at once.

Players are named in full, "First Surname" as on WoW Forever, everywhere Antidote writes a name (squares that show names keep the first four letters of the first name). Lists (tanks, skip, priority) hold full names: a first name typed alone (`/anti tank add Sebounet`) is completed from your group, and Antidote asks for the full name when nobody or several players have it. Targeting the player works too.

Hover a square and a tooltip tells you at once who it is, which debuffs they have (names are hidden by the game in combat, except for debuffs seen before the fight), how long they have been waiting, who takes them when several players of your class run Antidote, and which debuffs are ignored. Like in Decursive, it shows just above the grid, on its left edge (under the grid when it sits at the top of the screen), so it never covers a square or the cursor, and it never takes the mouse: it cannot stop a click or the Antidote key. A click hides it until you leave the square. Hovering the Quick dispel button shows the next player's tooltip at the same place.

**In combat, the game names the debuff.** While the game hides a player's debuffs, a second tooltip sits right beside Antidote's (on its left if there is no room): the game's own tooltip for their first debuff you can remove (with your filter), the same as when you hover a debuff under a target frame. The game writes it; Antidote never reads it, as in Decursive. It shows one debuff only, in the game's order, which is not always the one your spell removes, and nothing when there is nothing you can remove. Out of combat Antidote's own tooltip already names every debuff, so the second one does not appear. `/anti engine off` turns it off together with the game's colours.

A help tooltip, like Decursive's, sits at the game's usual tooltip place (bottom right) while you hover a square or the Quick dispel button: what each click and Antidote key casts, for example "Left click / CTRL-D: Dispel Magic" and "Right click / CTRL-F: Abolish Disease". A key appears once you have bound it (Antidote has no default keys); a class with one dispel spell gets one line; on a mind-controlled player, the Ctrl-left click answer if you want it. On the squares a last line says how to target: "Middle click / Shift-click: Target". All its lines use the same font size: the game gives the first line of a tooltip its bigger title font, made for a player or item name, so Antidote sets it back, as Decursive does.

## Options

`/anti`, a left-click on the minimap button, a right-click on the unlocked grid, or Antidote in *Esc > Options > AddOns* opens the options, the game's standard window with four tabs (from the game's settings, a short page presents Antidote; its button opens Antidote's window and closes the game's panel, so it does not hide the block):

- **Priorities**: profile, order, myself first, pets, sharing, covered groups.
- **Ignored**: the ignored debuffs, per class.
- **Display**: grid (show, lock, names, hide when solo, debuff icon), square size, columns, spacing and transparency (of the squares and the Quick dispel button with nothing to cure), the Quick dispel button, the alert sound, the minimap button, Antidote's language.
- **Character**: copy another character's settings, reset this character, keys (with a **Key bindings...** button that opens the game's key bindings page), spells, mind control answer, raid rules, learned debuffs (share with the group, export).

## Settings per character

Each character has its own settings, saved under "First Surname - Realm": your priest and your mage reroll can have different ones. Copy another character's settings in the Character tab or with `/anti copy <Name - Realm>` (`/anti chars` lists them). `/anti reset` resets this character only.

Settings are kept from one version to the next: since 1.0.0-beta40, a version that changes how they are saved converts them (settings saved before 1.0.0-beta32 start again from the defaults, once). Each value is checked when Antidote loads: a value of the wrong type or out of range (a hand edit, a damaged file) goes back to its default, the others are kept. Settings saved by a newer version of Antidote are kept as they are, if you go back to an older one; it tells you so, and uses what it understands.

## Ignored debuffs

Like Detox and Decursive, Antidote leaves some debuffs alone:

- for everyone: Dreamless Sleep and Greater Dreamless Sleep (a potion), Mind Vision, Delusions of Jin'do (the cursed player must see the shades), Banish (the player is out of reach: Antidote leaves them alone), Frost Trap Aura;
- on warriors and rogues: Silence, Sonic Burst and the mana debuffs (Ancient Hysteria, Ignite Mana, Tainted Mind, Widow's Embrace);
- on hunters and mages: Magma Shackles; on casters: Cripple and Dust Cloud.

Edit the list in the Ignored tab (click a debuff, then the class icons or *Everyone*), or with `/anti ignore add <name or spell ID>`, `/anti ignore del <name>`, `/anti ignore reset`. Pets only follow the *Everyone* entries. The raid leader's list goes to the raid with the raid rules.

**In combat the game hides debuff names and spell IDs from addons** (WoW Forever API: secret values, and a lookup by name returns nothing for a hidden debuff). So the list always works out of combat, and in combat only for debuffs Antidote already recognised before the fight and for the few spells the game leaves visible. The Ignored tab and `/anti status` tell how many entries of your list the game lets Antidote recognise in combat. Decursive has the very same limit.

## Mind control

A group member who fights for the enemy (Dominate Mind, Mind Control, Possess...) gets a red square with a **!**, and their tooltip says it. What to do depends on the boss, and in combat the game never tells addons which control it is, so Antidote does not choose for you:

- Left and right clicks on their square, the Antidote keys 1 and 2, the Quick dispel button and the golden halo ignore them: they are not a player to cure.
- **Ctrl-left click** on their square casts your class's answer: **Dispel Magic** (priest), **Purge** (shaman), **Polymorph** (mage), **Devour Magic** or **Fear** (warlock). **Antidote key 3** does the same on the red square under the mouse (not bound by default: `/anti bind3 <KEY>`). It works in combat too: the game tests whether the player is attackable at the moment of the click.
- Middle click and Shift-click target them, so you can use any of your own spells.
- Option "Answer mind control" (Character tab), on by default: turned off, Ctrl-left click and key 3 cast nothing on them; the square stays red.
- Druids and paladins have no spell for it: the square still shows it, the option is greyed. A duel is not taken for a mind control.

Example: on **Baroness Anastari** (Stratholme), the possessed player is freed when they drop to 50% health (or after 2 minutes). Hit them with direct damage, stop as soon as they are friendly again, and keep a heal ready. Do not polymorph them: Polymorph heals its target, so they stay possessed longer.

## Moving the grid

Hold **Alt** and drag it with the left mouse button, out of combat: the Quick dispel button moves with it. No command needed, locked or not. While Alt is held, the grid turns golden under the cursor: clicks there cast nothing until you release Alt. In combat, Alt changes nothing, so it can never get in the way of a dispel.

It is locked by default, so nothing moves by accident, and its empty areas let your clicks through. `/anti unlock` lets you drag it without Alt (and right-click it for the options) until `/anti lock`.

(In Decursive, the equivalent is Alt + left-drag on a small invisible handle just above its first square.)

## Alert sound

Antidote rings when there is someone **for you** to cure: the next player it picked for you, in range. With other players of your class running Antidote, only your share of the work rings, so five priests do not all ring for the same debuff. It rings once per wave of debuffs, not again while you keep curing, and never more than once every 3 seconds.

The default sound is the game's **alarm clock**. Other choices: tribal bell, minimap ping, raid warning (all sounds of the game), or any file of yours (`/anti sound file <path or FileDataID>`). Pick one with the arrows in the options window or with `/anti sound alarm|bell|ping|raid`: each choice plays once so you hear it. The two short tones in Antidote's Sounds folder (made for it) are only used for the sounds the game plays itself while it hides debuffs (see below). Sounds use the Master channel: you hear them even with the game's sound effects off, at the master volume.

## Supported classes

| Class | Spell 1 | Spell 2 |
|---|---|---|
| Priest | Dispel Magic | Abolish Disease / Cure Disease |
| Paladin | Cleanse / Purify | |
| Druid | Remove Curse | Abolish Poison / Cure Poison |
| Mage | Remove Lesser Curse | |
| Shaman | Cure Poison | Cure Disease |
| Warlock | Devour Magic (Felhunter) | |

Spells are detected automatically. If one is not found, set it with `/anti spell1 <name>` or `/anti spell2 <name>` (`/anti spell reset` to go back to automatic).

## Priorities

| Profile | Order |
|---|---|
| **Smart** (default, recommended) | Crowd control (fear, sleep, polymorph...): healers, then decursers, then tanks. Then: **yourself, tanks, healers, decursers, others**. Inside each category, your raid group first (except tanks, who matter to everyone) |
| Classic Detox | Healers (priests first) and decursers, then tanks, then everyone else |
| Tank first | Tanks, healers, decursers, others. Always |
| Custom | Your own order, edited with the arrows in the options window |

Inside each category, class order is fixed: priests first among healers, mages first among decursers. You can force players to the top (`/anti prio add`, your target by default) or skip them (`/anti skip add`). Without a role, healing classes count as healers. "Myself first" can be turned off in the options.

**Tanks** are, in this order: the players your raid leader marked as Main Tank in the raid frames (as many as needed), the players with the Tank role, then your own list (`/anti tank add`). Between tanks, raid position decides, never the class: on Forever, paladins and druids tank too. Warriors with no mark and no Tank role count as damage dealers. If nobody counts as a tank in a raid, Antidote tells you once, 10 seconds after you join; `/anti status` lists the tanks it knows and where each comes from. Prefer the raid leader's marks: they are the same on every screen, while your own list exists only on yours, and sharing works best when every Antidote sees the same tanks.

**Why this order?** It follows the usual guild habit (cure yourself, then your group, healers first) with two changes:
- Crowd control comes before everything, raid-wide: a feared healer or decurser can do nothing at all, whatever their group.
- Tanks come before your own group: a tank in trouble is everyone's problem.

**Why not a different order for curses, diseases or poisons?** In combat the game hides the type and the name of debuffs from addons. The only thing it tells, in combat, is whether a debuff is crowd control, and that is exactly the case that matters most, so Antidote uses it.

## No double dispels

When several players of your class use Antidote (five priests in a raid, two in a dungeon), they split the work without talking to each other: every Antidote sees the same group, sorted the same way, so each one can work out its own share.

- A player who has a debuff they can cure takes care of themselves.
- The others take the remaining players in priority order, one each, preferably a player of their own raid group: with three feared healers and five priests, each healer has their own priest from the first second.
- Spare players (more of you than players to cure) double up on the urgent ones (crowd control on healers, decursers and tanks; tanks): if one is busy healing, the other acts.
- The rest back up the others: they only go for a player still afflicted after a second (half a second for crowd control), in case someone missed it, is dead, out of range or plays without Antidote. A crowd-controlled healer left waiting gets help from everyone.

Alone of your class, nothing changes. `/anti share off` turns it off; `/anti status` shows your number among the players of your class.

This was chosen by simulation: a 40-man raid, priests busy healing half of the time, fear waves, 20 fights per case, against "everyone rushes the top player" (the Decursive way), the pure "my group first" habit, fixed group ownership and other mixes. Compared with everyone rushing, wasted dispels (healing time lost) are divided by 2 to 3, and the time players stay debuffed is about the same in calm fights and 4 to 11% lower in hard ones; the overall score drops by 17 to 47%. Knowing which players run Antidote (over the addon channel) did not help, so Antidote sends nothing.

## Covered groups (raid, off by default)

In a raid, you may want to watch only the players nobody else can cure: `/anti cover on`, or "Raid: dim groups another dispeller covers" in the Priorities tab.

- **Covered:** a raid group is covered for a debuff type when it holds another dispeller who cures that type, of your class or another: a priest covers magic and disease; a paladin magic, poison and disease; a druid curse and poison; a shaman poison and disease; a mage curse. Warlocks do not count: their dispel is the felhunter's, which may not be out. Only the types you cure matter: a group with a shaman and no priest or paladin is still yours for magic.
- **Not yours:** a debuff of a covered type on a player of that group is left to that dispeller: their square does not light for it, and no halo, Quick dispel, key or alert sends you there. Their tooltip says who takes it ("Left to Thrall (group 3)"). Your clicks stay free: you can still cure them yourself.
- **Dimmed:** a player covered for every type you cure has their square dimmed. Squares never move or disappear, so it works in combat too: a dispeller who dies in a fight lights their group up again at once.
- **Your group:** your own group is always yours.
- **When a dispeller is gone:** dead, disconnected or mind-controlled, they cover nothing, at once; their group is everyone's again, as many times as it takes. Back from the dead, they take their group back 10 seconds later (they can dispel before that: the delay is only for your screen). Players moved between groups count at once where they leave, and after one second without change where they arrive, so squares do not flicker while a leader rearranges the raid.
- **Safety net:** out of combat, a covered debuff still there after 3 seconds (1.5 seconds for crowd control) is yours again, in case that dispeller does not dispel. In combat the game hides debuffs from addons, so there is no such net; the game colours dimmed squares too.
- **Sharing:** players of your class still split the whole list, covered or not, so every screen agrees; coverage only changes what you see and pick. A covered player the split gives you is backed up by their own group's dispeller after a second.
- **In doubt, yours:** whatever the game hides (a player's group, whether they are dead or connected) counts as not covered.
- **Sounds:** the game's own sounds are set before each fight and cannot change during it: only for what is yours then.
- **In a 5-player group** it does nothing. The raid leader can share it with `/anti master` (members need 1.0.0-beta38; with it off, the rules are the same as before). `/anti status` lists the covered groups.

## Raid rules (shared by the raid leader)

Sharing the work only avoids double dispels if every Antidote computes with the same rules. So the raid leader, or an assistant, can share theirs:

- They type `/anti master on`. Their rules go to every Antidote of the group: profile (and custom order), "myself first", sharing, pets, filter, covered groups, tank list, priority list, skip list and ignored debuffs. The grid, the Quick dispel button, keys, spells and sound are never shared. Everyone needs 1.0.0-beta13 or later to follow rules sent by 1.0.0-beta13.
- Members follow them automatically, without losing their own settings: these come back when they leave the group, or at once with `/anti sync off`. A change you make while following is saved for later, and Antidote tells you so.
- Rules travel over the hidden addon channel, out of combat only: the game may restrict addon messages during fights, so they wait for the end of combat. When the game holds messages back, the rest leaves a little later from where it stopped. A member who was in a loading screen, or who got the rules only in part, asks for them again; if the raid leader stops sharing, an assistant who shares takes over. Up to 40 names per list and 40 ignored debuffs are shared. Newcomers (and anyone who reloads) ask for the rules and get them.
- The raid leader's rules win over an assistant's; between assistants, the first one followed. Only the raid leader or an assistant can share rules, and only on the group's own channel: nothing whispered from outside the group is taken.
- `/anti status` (or `/anti sync`) says whose rules you follow. The master sees how many Antidote users answered and how many follow their current rules. Everyone in the raid should use the same version (1.0.0-beta18 or later for rules longer than about 2,000 characters).

## Quick dispel (on by default)

A square button at the top centre of the grid, the size of a game action button (36 pixels with the default 20-pixel squares; it follows the square size), that aims at the next player to cure, out of combat. Park your cursor on it: each click cures that player with the right spell for their debuff, whatever the mouse button. It is made for the end of each fight: click, click, and the whole group is cured. In combat it is grey and casts nothing: the game does not let an addon change a button's target during a fight, so the squares take over.

The button is the block's anchor and never moves: the block hangs from its top centre and grows left and right with the group. Solo, your own square sits under the button; with two players their squares are centred under it; with three the middle one sits under its centre; up to the Columns setting a row. Further rows keep the columns of the first one and start on the left, so a player who leaves only moves the squares after theirs. Nothing moves during a fight (the game forbids it): changes wait for the end of combat.

- Its look: the icon of the spell that cures the next player, in colour, framed in the debuff's colour, with a glow (a red tint when the player is out of range, like the action bars); otherwise a dim grey icon, which means "not usable now": nothing to cure, or in combat. Its tooltip says which. A small **!** when an enemy is casting a debuff Antidote knows.
- It is one plain secure button: Antidote sets its target and spell between fights, in the open, as Decursive and Detox did. Every click goes where it says; in combat it does nothing, never the wrong player.
- On the keyboard: with the mouse on the button, any Antidote key (and the macros) is a click on it, out of combat. In combat, or with nothing to cure, a key pressed there casts nothing.
- When the button is grey, click the squares: a square always casts on its player, in combat too, and while the game hides debuffs it colours the squares itself. Solo, your own square stays under the button for that reason.
- `/anti button off` hides it, `/anti button on` brings it back.
- If the whole block is hidden, `/anti status` says why: turned off (option, `/anti hide` or a right-click on the minimap button), no dispel spell found, or "hide when solo".

## When the game hides debuffs in combat

On WoW Forever, as in Midnight since patch 12.1, the game hides the debuff list from every addon during combat, encounters and PvP: an addon may show auras, not know them. Antidote handles it in two ways:

- **How Antidote knows.** It asks the game whether auras are secret right now, as Decursive does. On WoW Forever the lists then still look normal but leave the secret debuffs out (a Magic stun was missing from them in combat and there once the fight was over), so Antidote does not read them at all while the game says auras are secret: every square switches to the game's colours. Before 1.0.0-beta35 Antidote trusted those lists and could miss a debuff in combat.

- **The game colours the squares itself.** Each square holds one of Blizzard's own aura containers, given Antidote's colours and the key to press. They use the same filter as out of combat (debuffs the game says you can remove; every dispellable debuff with `/anti filter all`), split by the types each spell cures: the game lights the square with the debuff colour and writes **1** or **2** (which key or mouse button cures it), and the debuff's icon if you turned that option on, without Antidote ever learning what it shows. They are only used while the game hides the list: the rest of the time Antidote paints its squares itself, with the halo, the **!** and the ignored debuffs. Squares are still in priority order, so the first lit square is still the one to cure first. While the game hides the list, Antidote cannot choose for you: no halo and no sharing until the fight ends, and ignored debuffs may light their square. `/anti engine off` turns the game's colours off if your client behaves otherwise.
- **Known debuffs**: the ones Antidote learned or received, and the ones built into this version (see "Learned debuffs, shared with the group" below), with whether the game ever shows them in combat, whether they are crowd control, and the instance they were seen in. `/anti status` gives the counts.
- **What the game never hides is followed in combat.** The game declares some spells "never secret" and still answers for them while it hides everything else. Antidote watches the known ones of a type you cure (those of the current instance first, 8 at most, each player 5 times a second): a player with one is curable again for Antidote, so the halo, the sharing and the alert work for these debuffs in combat, crowd control first as usual.
- **Incoming debuffs.** When an enemy casts a known debuff and the game shows that cast, the Quick dispel button shows a **!** (its tooltip names the debuff) for 3 seconds, before anyone is hit.
- **Sounds played by the game.** For every known debuff of a type you cure, Antidote asks the game to play a sound itself when it lands on a group member: the urgent tone for tanks and healers, the normal one for the others, 3 seconds apart, on the Master channel. The game only takes these out of combat, one per player and per spell: Antidote registers them between fights, a few hundred per frame (with 300 known debuffs in a 40-player raid, about 12,000, in a second or so). Your own sound file is used if you chose one; otherwise two short tones made for Antidote (in its Sounds folder). The debuffs the game never hides that Antidote watches ring through its usual alert instead, and a debuff ignored for a player's class does not ring for them. `/anti sound off` or `/anti engine off` removes them.

## Learned debuffs, shared with the group

In combat the game only plays a sound for a debuff it was given by its exact spell number beforehand, and it hides those numbers from addons during the fight. So Antidote needs to know a debuff before the fight to ring for it. It collects them:

- **Seen out of combat.** Any debuff of the four types (magic, curse, disease, poison) that the game shows on a group member out of combat is learned, whatever your class cures: a priest also learns curses, for the mages. That covers debuffs applied before a pull and those still there when a fight ends. Saved for all your characters (2,000 at most).
- **Received from the group.** Each Antidote sends the new debuffs it sees to the group's other Antidotes at once (out of combat, on a hidden addon channel). Someone who joins says hello with a short summary of what they know; those who know something else answer, the one who knows most sends what differs, the others only what it left out. A received debuff is checked (the spell must exist and must not be a buff), its other details are asked of the game, and it is marked as received until you see it yourself. `/anti learned share off` (or the box in the Character tab) stops sending and receiving; you still learn for yourself.
- **Two players before it is used.** A debuff received from one player only is kept but waits: no sound, not followed in combat, not exported, and never passed on to others. It is used once a second player sends it with the same type. So one player alone (a broken or modified client) cannot make the group's Antidotes ring for a spell that is not a dispellable debuff, nor spread it further. What the whole group sees is learned by each Antidote on its own, without waiting. For the rest, Antidote asks the group's other Antidotes, out of combat, whether they know the waiting ones (as soon as a waiting debuff arrives, again when an Antidote joins the group or comes back from a loading screen, and otherwise after a fight, at most every 30 minutes); one of them answers. Sending 800 debuffs to a newcomer then takes about 80 short messages: about half to send them, half to confirm them. With only one other Antidote in the group, what they learned elsewhere waits until a second player confirms it; it is not sent again at each loading screen. A waiting debuff nobody confirms is forgotten after 30 days. Seen here, the game's word wins: a waiting or received debuff becomes your own, with the game's type, or is dropped if the game shows it without a dispel type. `/anti learned` and `/anti status` say how many wait.
- **Built in.** Debuffs collected by players are added to Antidote between versions (KnownData.lua), so they ring from the very first fight. `/anti learned export` opens a window with the debuffs that are not built in yet, as lines ready for that file: copy them and send them to the author. `/anti learned export all` lists every known debuff.
- **Limits.** Nothing can be learned in combat: the spell is secret then. A debuff always removed during the fight and never seen outside one stays unknown, so the first fight with it is silent (the squares still light up). Once known, it rings from the next fight on, on the screen of every Antidote of the group. `/anti learned` gives the counts per type.

## Commands

```
/anti                              options window
/anti help                         list of commands
/anti show|hide|lock|unlock        grid (Alt + drag moves it anyway)
/anti profile smart|detox|tank|custom
/anti prio|skip|tank add|del|list|clear [name]
/anti bind <KEY>, /anti bind2 <KEY>, /anti bind3 <KEY>
/anti macro [2/3]                  create the "Antidote" macro
/anti spells                       detected spells
/anti spell1|spell2 <name>, /anti spell reset
/anti pets on|off                  include pets (on by default, always after players)
/anti sound on|off|test            alert sound (the alarm clock by default)
/anti sound alarm|bell|ping|raid
/anti sound file <path or id>      your own sound file
/anti learned                      known debuffs: counts per type, seen, received, built in
/anti learned export [all]         a window with the learned debuffs to copy (for the author)
/anti learned share on|off         exchange learned debuffs with the group (on by default)
/anti filter mine|all              debuffs you can cure / every dispellable debuff
/anti share on|off                 split the work with players of your class (on by default)
/anti cover on|off                 raid: dim the groups another dispeller covers (off by default)
/anti master on|off                share your rules with the group (raid leader or assistant)
/anti sync on|off                  follow the raid rules (default) or keep your own
/anti ignore                       list the ignored debuffs
/anti ignore add|del <name or id>, /anti ignore reset
/anti size <12-40>, /anti cols <1-40>, /anti scale <0.5-2>, /anti spacing <0-10>
/anti alpha <0-90>                 transparency of the squares and the button with nothing to cure
/anti names on|off                 names on squares (off by default)
/anti icons on|off                 the debuff's icon in lit squares (off by default)
/anti minimap on|off               minimap button
/anti chars, /anti copy <Name - Realm>   settings per character
/anti lang auto|enUS|deDE|esES|esMX|frFR|itIT|ptBR|ruRU|koKR|zhTW   Antidote's language (after a reload)
/anti button on|off                the Quick dispel button (on by default)
/anti engine on|off                while the game hides debuffs: squares coloured by the game, its tooltip
                                   beside Antidote's, its sounds (on by default)
/anti status                       diagnostics, with Antidote's own CPU time and what the game hid in the last fight
/anti debug on|off                 report in chat any debuff Antidote may have missed, what each of the
                                   game's aura filters returns when a debuff changes (the probe), and the
                                   game calls that failed (also listed by /anti status)
/anti log [all|clear]              your last clicks on Antidote and what the game answered, ready to copy
                                   (always on, the last 5000 lines per character; no player names)
/anti reset                        factory settings (this character)
```

## Why not a true one-button decurse in combat?

Since patch 2.0, Blizzard does not let any addon choose the target of a spell during combat, and the WoW Forever client hides aura details from addons while you fight. Antidote does everything that is allowed: it is fully automatic out of combat (the Quick dispel button and the Antidote key cure the next player with the right spell); in combat the squares show you exactly who to click, in priority order. A key does what a click would do on the square the mouse points at, never more.

## Known limitations

**Imposed by the game client** (no addon can do better):

- In combat the game hides debuffs from addons. Antidote cannot choose for you then: no golden halo, no sharing, no priority choice; the game colours the squares itself (in priority order). Only the debuffs the game declares "never secret" are still followed.
- Debuff names and spell IDs are hidden in combat: the ignore list works out of combat, and in combat only for debuffs already recognised; an ignored debuff may light its square. To see which debuff it is: the game's tooltip beside Antidote's, or the debuff icon option.
- No addon may pick the target of a spell during combat. The Quick dispel button is grey in combat; a key only acts on what the mouse points at, your mouseover or your friendly target.
- Nothing can move or be resized during combat: grid changes wait for the end of the fight.
- Addon messages may be held back during fights: raid rules and learned debuffs travel out of combat.
- Spell numbers are hidden in combat, and the game's sounds take exact numbers registered out of combat: a debuff nobody has seen out of combat yet is silent the first time (see "Learned debuffs").
- Covered groups, in combat: the game-coloured squares cannot leave one debuff type out, so a player covered for only some of your types shows all of them during a fight.
- The game never tells addons which mind control a player is under.

**Design choices** (they can change if you need it):

- A mind-controlled player gets your class's answer only on Ctrl-left click or Antidote key 3, and you can turn it off: the right answer depends on the boss.
- Sharing the work between dispellers sends nothing over the network (chosen by simulation); only learned debuffs are exchanged.
- Covered groups trust the other dispellers; out of combat a debuff left more than 3 seconds comes back to you.
- A debuff received from one player only waits for a second one before it rings: in a group with a single other Antidote, what they learned elsewhere stays silent until someone else confirms it.
- Antidote has no default keys; the grid, keys, spells and sound are never part of the raid rules.

## Performance

Antidote only wakes up when the auras of a group member change (nameplates and the like are ignored; your target counts only while it is a friend outside the group), at most 10 times a second, and then reads again only the players who changed, plus the range of the players with a debuff. A full scan runs twice a second for range and deaths (with covered groups on, it also looks at who can dispel in each raid group). A square is redrawn only when what it shows changes, and players without debuffs cost no memory. Learning reads each new debuff of a player once, out of combat, when their auras change. `/anti status` shows Antidote's own CPU time, read from the game's addon profiler.

Names are compared without case, accented and Cyrillic capitals included: `/anti tank add élise` finds "Élise".

## Status

Beta for WoW Forever 1.60.x. Feedback is welcome. Please send: your Antidote version (first line of `/anti status`), the whole output of `/anti status` typed right after the problem, the text of `/anti log`, a screenshot, and what you expected instead; for a debuff not shown, what `/anti debug on` wrote in the chat.

## License

MIT, see `LICENSE`.
