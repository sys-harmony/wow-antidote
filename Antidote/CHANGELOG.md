# Changelog

## 1.0.0-beta47 (2026-12-26)

- In a battleground or a dungeon finder group joined with friends, Antidote now shares with everyone in the group. Before, it reached only your friends, or nobody in a battleground.

## 1.0.0-beta46 (2026-12-25)

- A maintenance version: only comments in the code changed. Nothing is different in game, and your settings are untouched.

## 1.0.0-beta45 (2026-12-15)

- The minimap button is redrawn: the flask sits in the middle of its ring and no longer touches the top of it, on a lighter background without the black edge.

## 1.0.0-beta44 (2026-12-15)

- New: **help players outside your group.** Target a friendly player or NPC who has something you can cure, and a square for them appears beside the Quick dispel button: left and right click work as on any square. In combat the game hides debuffs, so the square shows for any friendly target outside the group and the game colours it. It never rings, is never chosen by the Quick dispel button, and warns you in its tooltip when helping them would flag you for PvP. On by default; "Square for a non-group target" in the Display tab turns it off.
- The Antidote key already worked on someone outside the group (under your mouse, otherwise your target); out of combat it now picks the right spell for what they have, instead of always the first one.
- Polymorph, cast by Arcanist Doan in the Scarlet Monastery, joins the built-in debuffs: the game rings for it in combat from the first fight.
- New: `/anti log`. Antidote now always keeps your last clicks (square, key or Quick dispel button) and what the game answered: the spell, what the player had, what you were casting, the red message, whether a dispel came from Antidote or from elsewhere, and what was left. Nothing to turn on; paste it in a bug report. No player names, about five dungeons per character.
- A click the game refuses at once ("Another action is in progress") is now recognised: its red message could come before Antidote knew about the click, so debug mode stayed silent.
- Names on the squares (option): the first four letters are now cut properly for accented, Cyrillic, Korean and Chinese names, instead of leaving a broken character.

## 1.0.0-beta43 (2026-12-14)

- 19 debuffs seen in game are now built in, so the game rings for them in combat from the very first fight: among them Inquisition, Silence, Slow and Hammer of Justice in the Scarlet Monastery, and Chains of Ice and Frost Shot in Razorfen Kraul.
- Debug mode (`/anti debug on`) now says why a click did nothing: the game's red message right after it ("Another action is in progress", "Out of range"...), or, when your dispel went through, what the player still has. A dispel removes one effect per cast (two for Dispel Magic rank 2), and the game picks which.

## 1.0.0-beta42 (2026-12-14)

- A click on a square, an Antidote key or the Quick dispel button now stops the spell you are casting, then dispels, as Decursive does: a click in the middle of a heal is no longer refused by the game. On by default; "Stop my current cast to dispel at once" in the Character tab turns it off. Never for a warlock's felhunter.
- Simplified Chinese removed: the WoW Forever client does not offer it. Traditional Chinese stays. Antidote comes in 9 languages.
- English: the covered-groups message speaks of the other dispeller as "they", no longer "he".

## 1.0.0-beta41 (2026-12-12)

- The minimap button and the add-on list now show the addon's own logo, redrawn to stay recognisable at that small size.

## 1.0.0-beta40 (2026-12-09)

- **Two players before a received debuff is used.** A debuff received from one player only is kept but waits: no sound, not followed in combat, not exported, never passed on. It is used once a second player sends it with the same type. One player alone (a broken or modified client) can no longer make the group ring for a spell that is not a dispellable debuff, nor spread it to other groups.
  - What the whole group sees is still learned by each Antidote on its own, at once.
  - For the rest, Antidote asks the group's other Antidotes, out of combat, whether they know the waiting debuffs (new message on the same hidden channel): as soon as a waiting debuff arrives, again when an Antidote joins the group or comes back from a loading screen (they may know it, or have missed the question), and otherwise after a fight, at most every 30 minutes. One of them answers. With only one other Antidote in the group, what they learned elsewhere waits for a second player, and is not sent again at each loading screen.
  - Seen here, the game's word wins: a waiting or received debuff becomes your own, with the game's type, or is dropped if the game shows it without a dispel type.
  - A waiting debuff nobody confirms is forgotten after 30 days. `/anti learned` and `/anti status` say how many wait.
  - Debuffs received in beta39 now wait for one more player. Antidotes of beta39 still exchange with beta40 (they do not answer the questions).
- **Settings kept from one version to the next.** Instead of starting again from the defaults when the way settings are saved changes, Antidote now converts them, step by step (settings saved before beta32 still start again, once). Every value is checked at load: one of the wrong type or out of range (a hand edit, a damaged file) goes back to its default, the others are kept. Settings saved by a newer version are kept as they are if you go back to an older one, with a notice in the chat.
- CurseForge description: a five-line quick start at the top. New texts in all 11 languages. Your settings and learned debuffs are kept.

## 1.0.0-beta39 (2026-12-08)

- **Sounds in combat for every known debuff.** In combat the game only rings for a debuff it was given by its exact spell number before the fight, and hides those numbers from addons. Antidote used to register 16 at most, and only debuffs your class cures that it had seen itself out of combat: in a dungeon new to you, debuffs cured during the fight never rang. Now:
  - **Every type is learned**: any magic, curse, disease or poison the game shows on a group member out of combat, whatever your class cures (a priest learns curses for the mages). 2,000 at most, for all your characters.
  - **Shared with the group**: each Antidote sends the new debuffs it sees to the group's other Antidotes at once, out of combat, on a hidden addon channel (prefix AntidoteK). Someone who joins says hello with a short summary; the one who knows most sends what differs, the others only what it left out. Received debuffs are checked (the spell must exist and must not be a buff) and marked as received. `/anti learned share on|off`, or "Share learned debuffs with the group" in the Character tab (on by default).
  - **Built in**: a list shipped with Antidote (KnownData.lua, empty for now), for debuffs collected by players. `/anti learned export [all]` (or the Export button) opens a window with the lines to copy for it.
  - **No more cap of 16**: every known debuff of your types is registered for every player, a few hundred per frame between fights. A debuff ignored for a player's class no longer rings for them.
  - Still impossible: learning in combat (the spell is secret then). A debuff never seen out of combat stays silent the first time; once known, it rings from the next fight on every Antidote of the group.
- `/anti learned` gives the counts per type (seen, received, built in); `/anti status` too, with the number of other Antidotes heard. New texts in all 11 languages. Your settings and learned debuffs are kept.

## 1.0.0-beta38 (2026-12-08)

- **Covered groups** (raid, off by default): `/anti cover on`, or "Raid: dim groups another dispeller covers" in the Priorities tab. A raid group holding another dispeller (priest, paladin, druid, shaman or mage, of your class or not; not warlocks, whose dispel is the felhunter's) is covered for the types they cure: its debuffs of those types are left to them (not lit, no halo, Quick dispel, key or alert for you; the tooltip says who takes them). Players covered for every type you cure are dimmed; squares never move, so it follows deaths in combat too.
  - Your own group stays yours. Players of your class still split the whole list, so every screen agrees.
  - A dispeller dead, disconnected or mind-controlled covers nothing, at once; back from the dead, 10 seconds later. Moves count at once where a player leaves, after one second without change where they arrive. Whatever the game hides counts as not covered.
  - Out of combat, a covered debuff still there after 3 seconds (1.5 for crowd control) is yours again.
  - The game's sounds are set before each fight, only for what is yours then. No effect in a 5-player group. Shared by `/anti master` (members need beta38; with it off, the rules are the same as before). `/anti status` lists the covered groups.
- New texts in all 11 languages. With the option off, Antidote works exactly as in beta37. Your settings are kept.

## 1.0.0-beta37 (2026-12-06)

- **In combat, the game names the debuff.** While the game hides a player's debuffs, hovering their square shows a second tooltip beside Antidote's: the game's own tooltip for their first debuff you can remove (with your filter), as when you hover a debuff under a target frame. The game writes it, Antidote never reads it (Decursive's method). One debuff, in the game's order; nothing when there is nothing you can remove; not shown out of combat, where Antidote's tooltip already names every debuff. `/anti engine off` turns it off with the game's colours.
- **Debuff icon in squares** (option, off by default): "Show the debuff's icon in squares" in the Display tab, or `/anti icons on|off`. A lit square shows the icon of the debuff that lights it, the colour as a thin frame around it, the 1 / 2 in the corners. Out of combat Antidote draws it; in combat the game draws it on the squares it colours (AuraButton:SetIcon), without Antidote learning which debuff it is. Turned on or off in combat, the game-coloured squares change when the fight ends. Each debuff's icon is read once and kept: the option costs the scan nothing.
- **One golden halo: where to click.** Out of combat, when the Quick dispel button can be used, it takes the golden halo (pulsing; its frame keeps the debuff's colour) and the next player's square keeps a thin golden frame. In combat, or with the button off, the full halo goes back to their square. A mind-controlled player never gets gold. Images 1, 4 and 5 updated.
- `/anti help` lists `/anti names on|off` and `/anti icons on|off`. New text in all 11 languages. Your settings are kept.

## 1.0.0-beta36 (2026-12-06)

- **Game-coloured squares follow your filter again**, the same as out of combat: the debuffs the game says you can remove (every dispellable debuff with `/anti filter all`), split by the types each of your spells cures. Beta35 had switched them to "every debuff of the types you cure", like Decursive, on a wrong diagnosis: the Crystal Gaze miss came from the secret auras (fixed in beta35), not from this filter, which shows that stun out of combat. So a debuff the game says you cannot remove no longer lights a square in combat, and a square never shows in combat what it would not show out of combat.
- **A warning when the game cannot colour the squares**: if the game hides debuffs (in combat) and no square can show its colours (a client without the game's aura containers, or containers that failed to build), a chat line says so, once per session: the squares stay dark until the fight ends. `/anti status` says more. Nothing is shown after `/anti engine off`.
- The game-coloured squares are sized from the computed square size instead of the frame's reported size, so they are exact even before the game lays the frame out.
- The button's English name is written **Quick dispel**, with a capital on the first word only, like Antidote's other labels. The other languages already followed their own rules.
- Code: dead code removed (the hint painter's branch for the old two-icon button, a redundant position reset, unused exports and locals), comments brought up to date. New text in all 11 languages. Your settings are kept.
- README and CurseForge description: the false reason given in beta35 for the type filter is gone, with the design choice that went with it.

## 1.0.0-beta35 (2026-12-05)

- **Smart Dispel becomes Quick Dispel** (« Dissipation rapide » in French, renamed in all 11 languages): the end-of-fight button. Park your cursor on it, click, click, and the whole group is cured with the right spells.
- **One simple button instead of a stack of 40.** In combat the old button relied on a client behaviour (clipping) that Antidote had to check all the time (button test, hover checks, a shield, greying after wrong clicks), and on WoW Forever it could only follow the few debuffs the game never hides during fights. It is now one plain secure button, set between fights as Decursive and Detox did:
  - out of combat it is lit with the icon of the spell that cures the next player, framed in the debuff's colour; **any click casts the right spell** (no more 1/2 on the button), and any Antidote key with the mouse on it does the same;
  - in combat it is grey and casts nothing, never the wrong player: click the squares. Grey also means nothing to cure; its tooltip says which. The yellow and orange **?** are gone;
  - `/anti button test` and the test button in the options are gone; `/anti button on|off` stays.
- **Fix: debuffs missed in combat.** On WoW Forever, while the game makes auras secret (in combat), its debuff lists still look normal but leave the secret debuffs out. Antidote trusted them, saw "nothing to cure", and neither lit the square nor showed that it could not see (seen in Thousand Needles: the Saltstone Gazer's Crystal Gaze, a Magic stun a priest removes, appeared in Decursive but not in Antidote, and in Antidote only once the fight was over). Antidote now asks the game whether auras are secret, as Decursive does, and while they are it reads no list: every square switches to the game's colours.
- **Game-coloured squares sorted by type**, like Decursive: they take every harmful aura of the types your spells cure, instead of the game's "dispellable by you" filter.
- **Debug mode** (`/anti debug on`):
  - the probe: when a group member's debuffs change, a chat line says what each of the game's aura filters returns for them, and whether auras are secret;
  - it now also checks debuffs that land during a fight (it only looked during full scans);
  - game calls that fail are counted per place; the first failure of each is written in the chat, and `/anti status` lists them all. A client patch that changes an API shows up there.
- `/anti status` starts with your Antidote version (for bug reports).
- **Key bindings... button** in the Character tab: opens the game's key bindings page (Antidote's keys are under AddOns > Antidote).
- README: a "Known limitations" section (what the client imposes, what we chose), also summed up in the CurseForge description, and what to send with a bug report. The sentence saying a key cannot follow the Smart Dispel button was out of date (it can, on the button, since beta33).
- Code: a duplicated line removed. Your settings are kept. Texts in all 11 languages.

## 1.0.0-beta34 (2026-12-04)

- **Mind control: your choice.** What frees a mind-controlled player depends on the boss (on Baroness Anastari in Stratholme you hit them down to 50%; elsewhere a Polymorph or a dispel), and in combat the game never tells addons which control it is. So Antidote no longer casts an answer by itself:
  - their square stays red with the "!", and their tooltip says it;
  - left and right clicks on it, the Antidote keys 1 and 2, the Smart Dispel button and the golden halo ignore them (the button no longer turns red);
  - **Ctrl-left click** on their square casts your class's answer (Dispel Magic, Purge, Polymorph, Devour Magic or Fear);
  - new **Antidote key 3** (not bound by default; `/anti bind3 <KEY>`, `/anti macro 3`): the same on the red square under the mouse;
  - middle click and Shift-click always target them, so you can use any of your own spells;
  - new option "Answer mind control" (Character tab), on by default: turned off, Ctrl-left click and key 3 cast nothing; greyed for druids and paladins, who have no answer.
- **Help tooltip (bottom right):**
  - all its lines now use the same font size: the game was giving the first line its bigger title font (made for a player or item name), so "Left click" looked bigger than "Right click". Antidote sets it back to the normal size, as Decursive does;
  - on the squares, a "Middle click / Shift-click: Target" line;
  - on a red square, the Ctrl-left click answer (and key 3 once bound), then the target line.
- README: Baroness Anastari advice (hit the possessed player down to 50%, do not polymorph them: Polymorph heals).
- Your settings are kept. Texts in all 11 languages.

## 1.0.0-beta33 (2026-12-04)

- **One rule for the Antidote keys: the key is a click on what the mouse points at.** On a square it already was (key 1 = left click, key 2 = right click); it is now true on Smart Dispel too, in combat as well, and for the "Antidote" macros. Out of combat, on Smart Dispel, either key cures the next player with the spell for their debuff (the wrong key still casts the right spell, like the wrong click). In combat the key goes where a click would go, and the button's safety checks count it like a click. With nothing to cure, or the button greyed, a key pressed there casts nothing (never your friendly target). Elsewhere the keys work as before.
- **Help tooltip, like Decursive's**: hovering a square or Smart Dispel shows, at the game's usual tooltip place (bottom right), what each click and key casts: "Left click / CTRL-D: Dispel Magic", "Right click / CTRL-F: Abolish Disease". A key is named only once you have bound it (Antidote has no default keys); a class with one dispel spell gets one line ("Click / CTRL-D"); a mind-controlled player, your class's answer. The click lines added to the square tooltip in beta32 are gone from it, and so is "Mouse only" from the button's. Translations in all 11 languages.
- Unchanged: dispel choices and colours (the test suite and the sharing simulations give the same results as beta14), the squares, the clicks.

## 1.0.0-beta32 (2026-12-03)

- **Your settings start again from the defaults, once.** During the beta, settings of another version are no longer converted (that code is gone); this version saves them under your full name.
- The decurse button is now called **Smart Dispel** (Dissipation intelligente, Intelligentes Bannen, Disipación inteligente, Dissoluzione intelligente, Dissipação inteligente, Умное рассеивание, 스마트 해제, 智能驱散, 智慧驅散), in every text and every language.
- Full names: on WoW Forever every character has a first name and a surname, and Antidote now writes "First Surname" everywhere (tooltips, sharing messages, `/anti status`, lists); squares that show names keep the first four letters of the first name. Two players with the same first name are no longer mixed up.
- Sharing between Antidote players on WoW Forever is fixed: Antidote compared the sender's full name, given by the game, with a first name, so the leader could not recognise the others' answers and each player could take their own messages for someone else's. The rules protocol changes (version 3): rules from older versions are ignored.
- Lists (tanks, skip, priority) hold full names. A first name typed alone (`/anti tank add Sebounet`) is completed from your group; if nobody or several players have it, Antidote asks for the full name. Targeting the player works as before.
- The square tooltip says what your clicks cast: "Left click: Dispel Magic" and "Right click: Abolish Disease" (one "Click:" line for a class with one spell).
- Abolish Disease and Abolish Poison: once your Abolish lands on a player (cast by a square, Smart Dispel or the Antidote key), they are passed over for 7 seconds (two ticks of the spell plus a second of margin), so the next player comes and you do not cast Abolish again for nothing. Their square keeps its colour and its tooltip says how long is left. Out of combat Antidote sees the buff itself: if an enemy dispels it, or if what is left on them is not a disease (or a poison), they are offered again at once. Option in the Character tab, on by default. Not followed: an Abolish cast from your own action bar (Antidote only knows the target of its own casts), or another priest's.
- Removed: the `/anti spot` alias and the old profile name "raid".
- Comments reviewed across the code. Translations in all 11 languages. Unchanged: dispel choices and colours (the test suite and the sharing simulations give the same results as beta14), the keys and the macro.

## 1.0.0-beta31 (2026-12-03)

- Solo, your own square is back under the decurse button (beta29 and beta30 showed the button alone). In combat, when the game hides your debuffs from addons, Antidote cannot see them and the button shows **?**: with the button alone there was nothing left to click. Your square always casts on you (left click: spell 1, right click: spell 2) and the game colours it with your debuffs. The block solo is 44 × 68 pixels; nothing else changes, with a pet or in a group.
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), the button and its rules, the keys, the macro, the texts and their translations.

## 1.0.0-beta30 (2026-12-03)

- Smaller reference scale: squares are 20 pixels by default (pets 16), like Decursive's, with 2 pixels between them (24 and 3 before), and the decurse button is now the size of a game action button (36 pixels, about 1.8 squares; it follows the square size). Settings still at the old defaults move to the new ones once; a size or spacing you chose stays.
- The block follows the group: it hangs from the top centre of the decurse button, which never moves, and grows left and right. Solo without a pet the block is just the button; with two players their squares are centred under it; with three the middle one sits under its centre; up to the Columns setting a row. Further rows keep the columns of the first one and start on the left, so a player who leaves only moves the squares after theirs. Nothing moves during a fight: changes wait for the end of combat, as before. Your position is kept (the button stays where it was, within a few pixels).
- The alarm clock is the default alert sound and comes first in the list. If you had the tribal bell, the old default, you get the alarm clock once; any other choice stays.
- The block could vanish and stay hidden until an option was ticked again: after a change of spells, Antidote did not lay the block out again, so a moment when the spell book answered late (no dispel spell found) hid it for good. The block and the button are now laid out again after every change of spells, and a spell that vanishes is looked up again 1.5 seconds later. `/anti status` says why the block is hidden when it is (turned off, no dispel spell, hidden when solo).
- The button test talks next to the button: its instructions and its result show in a tooltip beside the block instead of in chat. The hover tooltip does not replace them during the test; the result stays 12.5 seconds, with the four rounds on a line of their own.
- Esc > Options > AddOns > Antidote still shows the short page that presents Antidote; its "Open Antidote options" button now also closes the game's panel, which is large and hid the block (the button test needs to see it). Nothing happens to the game's panel in combat.
- Translations in all 11 languages. Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), the keys and the macro.

## 1.0.0-beta29 (2026-12-03)

- One block: the big spot is gone, replaced by the **decurse button**, a square at the top centre of the grid, about two squares high. Each click cures the next player (left click: spell 1, right click: spell 2), in combat too; a mind-controlled player gets your class's answer. It shows the spell's icon framed in the debuff's colour, with a glow when there is something to cure, the **1**/**2** for two-spell classes (only the icon of the right spell shows), a dim grey icon when there is nothing, and a **!** when an enemy casts a debuff Antidote knows. It is mouse only: the Antidote key and `/anti macro` stay the keyboard way.
- The title line is gone: hovering the button shows the next player's tooltip, at the same place as the squares' tooltips. The grid keeps the width of its Columns setting whatever the group size, so the button never moves; solo without a pet, the button is alone. Alt + drag moves the whole block; unlocked, the block drags without Alt and a right click opens the options.
- The button greys itself with a **?**, and a shield takes the clicks so nothing is cast on the wrong player, whenever it cannot be trusted in combat: the game hides the debuff list (the "?" only, the squares coloured by the game show the debuffs); another player's slot still has the mouse (until the mouse moves, checked before you click); two wrong clicks in a row, not counting late clicks right after a change (until the end of the fight); an action blocked by the game (until the end of the fight, then until `/reload` if it happens again); a failed `/anti button test` (until a test passes or the game is patched). It always comes back by itself, never needs turning on again, and out of combat any click goes straight to the next player. Hover checks are only used while the real clicks prove them right.
- `/anti button on|off|test` (`/anti spot` still works). `/anti status` adds a line on the button: its state in combat, the clicks of this session and the hover check. A new game build asks for the click test again.
- Everyone gets the button once after the update (the old spot could turn itself off), with a message that explains it; the old spot's own position, size and lock are dropped. Translations in all 11 languages.
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), the squares, the keys and the macro.

## 1.0.0-beta28 (2026-11-30)

- In combat, what the game never hides is followed again. The game declares some spells "never secret" and still answers for them while it hides the debuff list. Antidote watches the learned debuffs of a type you cure that are never secret (this instance first, 8 at most, each player 5 times a second, a bounded cost): a player with one is curable again, so the halo, the spot, the "Next" title, the sharing and the alert work for these debuffs in combat. Crowd control learned out of combat keeps its priority. The ignore list still applies.
- Incoming debuffs: when an enemy casts a learned debuff and the game shows that cast, the title says "Incoming: name" for 3 seconds, before anyone is hit. Casts by your own group are ignored.
- Sounds played by the game itself: for the learned debuffs the game hides in combat, Antidote registers a sound with the game for each group member, out of combat. When one lands, the game plays it: the urgent tone for tanks and healers, the normal one for the others, at most every 3 seconds, Master channel. Your own sound file is used if you chose one, otherwise two short tones made for Antidote (new Sounds folder, about 13 KB). The never-secret debuffs ring through Antidote's usual alert instead, so nothing rings twice in combat. `/anti sound off` or `/anti engine off` removes them; `/anti status` counts them.
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), the spot with someone to cure (exactly as in beta21), and the spot, still on by default.

## 1.0.0-beta27 (2026-11-30)

- In combat, when the game hides the debuff list from addons (WoW Forever, as Midnight 12.1), the game now colours Antidote's squares itself: each square holds one of Blizzard's own aura containers, given Antidote's colours, and the game writes **1** or **2** on it (which key or mouse button cures the debuff). Before, the squares stayed dark for the whole fight. Antidote never learns what the game shows: while the list is hidden there is no halo, no spot and no sharing, but the squares are still in priority order, so the first lit square is still the one to cure first. Out of range, the square is dimmed. The rest of the time nothing changes: Antidote paints its squares itself, with the halo, the "!" and the ignored debuffs.
- The containers follow the rules of the real client: built, retargeted and enabled out of combat and outside encounters only (never a client error), the Forever order (slots, then the player, then enabled), reused rather than thrown away (the game never frees them), and they never take the mouse (clicks, tooltip and the Antidote key stay Antidote's). Names and key hints stay above them.
- `/anti engine on|off` turns the game's colours on or off (on by default), in case your client behaves otherwise. The title says nothing while the game colours the squares, and "Debuffs hidden" when they stay dark.
- Debuffs learned out of combat: every debuff you could cure that Antidote sees out of combat is remembered for all your characters, with whether the game shows it in combat and announces its cast. `/anti status` gives the counts and whether the game's colours are ready.
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), the spot with someone to cure (exactly as in beta21), and the spot, still on by default.

## 1.0.0-beta26 (2026-11-30)

- Honest title: when the game hides the debuff list from addons (in combat on Forever, as in Midnight 12.1), the title says "Debuffs hidden" instead of "Nothing to cure", which was false. Nothing else changes when the game shows everything.
- Out of line of sight: when a cure from an Antidote square, the spot or the Antidote key fails because the player is out of line of sight, Antidote passes them over for 3 seconds. The next press and the spot go to the next player, or to them again if they are the only one. With sharing, you back the other dispeller up after the usual delay (no double dispel at once).
- `/anti status` also says whether the game made auras secret for addons during the last fight, next to the existing line about a hidden debuff list: together they tell whether Antidote could see in combat.
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), the spot with someone to cure (exactly as in beta21), and the spot, still on by default.

## 1.0.0-beta25 (2026-11-30)

- The square tooltip now sits just above the whole grid, on its left edge, like in Decursive: it no longer covers the title bar ("Nothing to cure", "Next: ...") or the squares. Under the grid when it sits at the top of the screen.
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), the spot with someone to cure (exactly as in beta21), and the spot, still on by default.

## 1.0.0-beta24 (2026-11-30)

- The spot with nothing to cure takes the exact colour and transparency of the grid's background, so both match: lighter when the grid is locked, darker when it is unlocked, and both follow the Transparency slider.
- The spot with someone to cure is unchanged: still exactly as in beta21, checked value by value.
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), and the spot, still on by default.

## 1.0.0-beta23 (2026-11-30)

- The square tooltip lines up with the left edge of the grid, like in Decursive (still just above the square, at once).
- The spot with nothing to cure is darker and more see-through: a dark outline and a faint background (it still follows the Transparency slider).
- The spot with someone to cure looks exactly as in beta21 again: beta22 had made its background pure black instead of near-black, and the move mode lighter. Checked value by value against beta21 (magic, disease, mind control, in combat, out of range, move mode).
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), and the spot, still on by default.

## 1.0.0-beta22 (2026-11-30)

Feedback from the first game in Gnomeregan:
- The square tooltip shows at once, just above the square, like in Decursive (under it when the grid sits at the top of the screen). It still never takes the mouse, and a click still hides it.
- The spot with nothing to cure is see-through: a light background and border instead of a dark grey square. It follows the grid's Transparency slider (`/anti alpha`). With someone to cure, it is fully visible, as before.
- The grid is locked by default, like the spot: a drag on its title bar no longer moves it by accident, and Alt + drag still moves it, out of combat. Grids left unlocked by the old default are locked once; `/anti unlock` (or the Lock box in the options) unlocks it again. A locked grid has a lighter background, as before.
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), and the spot, still on by default.

## 1.0.0-beta21 (2026-11-29)

- Raid rules now reach everyone even when messages go astray. Tested with several Antidote clients side by side over a simulated addon channel that delays, doubles and loses messages, with loading screens, reloads and rank changes:
  - a member in a loading screen while the rules (or a change) go out asks for them again afterwards;
  - a member who got the rules only in part asks again, up to 3 times, until they arrive complete;
  - when the raid leader stops sharing or loses their rank, an assistant who shares too takes over;
  - after the master's /reload, their followers answer them again, so their `/anti status` shows them.
- A member asks for the rules at most once every 5 seconds (commands you type always ask): the answer goes to the whole raid anyway.
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), and the spot, still on by default.

## 1.0.0-beta20 (2026-11-29)

- The master's `/anti status` only counts answers to rules they really sent: an answer carrying a number they never sent (from before their /reload, or forged by a group member) is ignored.
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), and the spot, still on by default.

## 1.0.0-beta19 (2026-11-29)

- Raid rules can no longer be faked from outside the group. Rules, stops and requests are only accepted on the group's own channel: before, someone carrying the raid leader's name on another realm could whisper rules the whole raid would follow, and anyone could whisper requests that made the master send their rules to the raid again and again. Only group members' answers count in the master's `/anti status`.
- `/anti size`, `/anti cols`, `/anti spacing` and `/anti spot size` stay within the limits of the options window (12-40, 1-40, 0-10, 24-200), and `/anti scale` within 0.5-2: a typo such as `/anti scale 0` no longer breaks the grid at every display, and `/anti size 0` no longer hides the squares.
- `/anti prio list`, `/anti tank list` and `/anti skip list` only show the list: they no longer count as a change (the master no longer sends their rules again, and someone following raid rules no longer gets the "change saved for later" note).
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), and the spot, still on by default.

## 1.0.0-beta18 (2026-11-29)

- Raid rules of any size reach the raid: members accepted at most 10 messages (about 2,000 characters), so a raid leader with many tanks, priority names or ignored debuffs was silently ignored by everyone. Up to 50 messages now, and the master never sends more than every member can keep (40 names per list, names of 48 characters at most).
- When the game holds messages back (too many at once), the rest of the rules leaves later from where it stopped, with the same number; before, everything started again from the beginning and big rules could never arrive. A request from a newcomer while rules are on their way sends them again once they have all left.
- A master demoted, then promoted again to leader or assistant, shares their rules again on their own.
- `/anti status` for a master only counts the members who answered the current rules (answers to older rules no longer count; the same rules sent again keep them).
- Debug mode remembers up to 40 debuffs per player in combat (was 10), like the scan.
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), and the spot, still on by default.

## 1.0.0-beta17 (2026-11-29)

- Raid rules: a stop the game refused to send (combat, restrictions, too many messages) can no longer leave after newer rules and cancel them on every screen. Refused messages are sent again 2 s later, instead of waiting for the end of a fight or of a restriction, and a refused stop is no longer lost.
- Up to 40 debuffs per player are examined, instead of 8: crowd control or a curable debuff beyond the 8th is no longer missed.
- `/anti status` reports a debuff list hidden by the game for the last fight: still shown after the fight (when you type the command), forgotten at the next one.
- The title bar and the spot are redrawn only when the next player changes, and debuff lists are read straight from the game's own list instead of being copied. Simulated busy 40-man fight: 788 calls to the game per second instead of 988 in beta16, and about four times less memory to collect.
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), and the spot, still on by default.

## 1.0.0-beta16 (2026-11-29)

- Only the players whose auras changed are read again (before: the whole group at every change). The range of the players with a debuff is checked again at the same time, so it stays as fresh as before, and a full scan still runs twice a second for range and deaths. When a backup delay between dispellers of your class is over, Antidote chooses again without reading the whole group. Measured on a simulated busy 40-man raid fight (5 players' auras changing every 0.1 s), per second: 988 calls to the game instead of 2,490 in beta15 (3,610 in beta14), 1.4 ms of CPU instead of 2.4 ms. Choosing who to cure creates no temporary tables any more.
- Names typed in lowercase now match names that start with an accented or Cyrillic capital: `/anti tank add élise` finds "Élise", `/anti skip add артём` finds "Артём", `/anti ignore add немота` ignores "Немота", and `/anti copy élodie` finds "Élodie - Forever". Lists saved by older versions are converted at login, and raid rules are read the same way on every screen. Everyone in the raid should update.
- Debug mode costs less in combat, runs with the full scan (twice a second), and reminds you at login that it is still on.
- Unchanged: dispel choices, colours and sharing (the test suite and the sharing simulations give the same results as beta14), and the spot, still on by default.

## 1.0.0-beta15 (2026-11-29)

- Lighter in combat, same behaviour. Aura changes on nameplates, your target, focus and other units outside the group no longer wake Antidote up: only group members count. A square is redrawn only when what it shows changes (the first debuff included), instead of on every scan for players with a debuff. No more temporary tables for players without debuffs. Measured on a simulated 40-man raid in combat, per scan: about 30 % fewer calls to the game, a third less CPU time, about 85 % less memory for the game to collect. Dispel choices, colours and sharing are unchanged: the test suite and the sharing simulations give the same results as beta14.
- `/anti status` shows Antidote's CPU time per frame (lately, in boss fights, peak), read from the game's addon profiler only when you type it.

## 1.0.0-beta14 (2026-11-29)

- Antidote now speaks the 11 languages of the WoW Forever client: English, German, Spanish (Spain and Mexico), French, Italian, Brazilian Portuguese, Russian, Korean, Simplified and Traditional Chinese. Every text is translated (options, tooltips, chat messages, help, key bindings, addon list notes) with the usual WoW terms of each language; spell and class names come from the game itself.
- Language switch: Antidote follows your game's language, and the new Language row of the Display tab (or `/anti lang auto|en|de|es|mx|fr|it|pt|ru|ko|cn|tw`) picks another one, English for example, for all your characters. It applies after a reload: a Reload button is next to it. Korean and Chinese are offered on Korean and Chinese clients only (other clients lack their fonts).
- A text a language lacks would show in English, never as a blank or a code.
- Options window: two long hints get a second line and a button is wider, so that no text is cut in any language.

## 1.0.0-beta13 (2026-11-29)

- Ignored debuffs, like Detox and Decursive. For everyone: Dreamless Sleep, Greater Dreamless Sleep, Mind Vision, Delusions of Jin'do, Banish (the player is left alone) and Frost Trap Aura. On warriors and rogues: Silence, Sonic Burst and the mana debuffs (Ancient Hysteria, Ignite Mana, Tainted Mind, Widow's Embrace). On hunters and mages: Magma Shackles. On casters: Cripple and Dust Cloud. Edit the list per class in the new Ignored tab or with `/anti ignore add|del|reset`; pets only follow the "Everyone" entries. The raid leader's list goes out with the raid rules. In combat the game hides debuff names from addons: the list works out of combat, and in combat for debuffs recognised before the fight and for the spells the game leaves visible (the Ignored tab and `/anti status` say how many).
- Mind control: a mind-controlled group member gets a red square with a "!" and comes first, like crowd control. The Antidote key, a click on their square and the spot cast your class's answer: Dispel Magic (priest), Purge (shaman), Polymorph (mage), Devour Magic or Fear (warlock), in combat too. Druids and paladins see it, and nothing is cast on them. A duel is not taken for a mind control.
- Settings per character. After the update every character starts from your previous settings; copy another character's settings in the Character tab or with `/anti copy <Name - Realm>` (`/anti chars` lists them). `/anti reset` resets this character only.
- Tooltip on the squares, after a short stop: name, debuffs, how long the player has waited, who takes them when you share the work, ignored debuffs, mind control. It shows next to the grid (never over a square), never takes the mouse, and a click hides it. No more click instructions in it.
- New options window: the game's standard frame with four tabs (Priorities, Ignored, Display, Character). Square size, columns, spacing and transparency are sliders, and labels no longer run into each other.
- Transparency of the squares with nothing to cure: 45 % by default, `/anti alpha <0-90>`.
- Minimap button: left click for the options, right click to show or hide the grid, drag to move it. Hide it in the Display tab or with `/anti minimap off`.
- If the game hides the whole debuff list in combat, Antidote no longer risks Lua errors: the squares stay dark until the fight ends, and `/anti debug on` and `/anti status` say so.
- Raid rules: protocol 2 (adds the ignored debuffs). Rules from beta12 are still read, but beta12 cannot read rules from beta13: everyone in the raid should update.

## 1.0.0-beta12 (2026-11-29)

- Alert sound: always the game's tribal bell by default. Antidote never plays Decursive's sound any more, even when Decursive is installed: the "Decursive" choice is gone (a saved one plays the bell).
- Pixel-perfect squares: sizes and positions are whole screen pixels and the grid and the spot sit on the pixel grid, so all squares are exactly the same size at any UI scale (before, the game rounded each edge on its own and squares could differ by one pixel). Redone when the UI scale or the resolution changes.
- The grid now grows down and to the right from its top-left corner when the group grows.
- Options window: under the sound row, a line says when it rings.

## 1.0.0-beta11 (2026-11-29) - test build, not published

- Alert sound: it now rings only when there is someone for you to cure (your share of the work when other players of your class run Antidote, in range), once per wave, never more than once every 3 seconds, and not while you are dead. Before, it rang for every new debuff in the group. By default: Decursive's own alert when Decursive is installed, otherwise the game's tribal bell (Decursive's original alert).
- Choice of sounds: Decursive's, tribal bell, minimap ping (the old one), alarm clock, raid warning, or your own file. Arrows and a Play button in the options window, `/anti sound decursive|bell|ping|alarm|raid|test`, `/anti sound file <path or FileDataID>`. Master channel. Antidote ships no sound file.
- Alt + drag moves the grid and the spot, out of combat, locked or not: no command needed. While Alt is held, clicks there cast nothing; in combat Alt changes nothing, so it never gets in the way of a dispel. The tooltip, the help and the welcome message say so. `/anti unlock` and `/anti spot unlock` still work.
- Pets get smaller squares (80 %), like in Decursive, in the middle of their cell.
- Options window: the sound has its own row (the long label overlapped the next column), two French labels are shorter.
- `/anti spot lock|unlock` now says "Spot" instead of "Grid".
- `/anti status` shows the alert sound.

## 1.0.0-beta10 (2026-11-29)

- The spot is now on by default, next to the grid. A one-time message explains it. `/anti spot test` is now only a diagnostic, for after a game patch or if another addon covers the spot. Until it has been tested on your computer it uses the refresh trick, which the first real client needed. It still checks every real click and turns itself off if clicks do not land right.
- Updating from an older version turns the spot on only if it was never tested; a spot whose test failed, or that you turned off after testing it, keeps its state.

## 1.0.0-beta9 (2026-11-29)

- Raid rules: the raid leader or an assistant types `/anti master on` and their rules (profile and custom order, myself first, sharing, pets, filter, tank, priority and skip lists) go to every Antidote of the group over the addon channel. Members follow them without losing their own settings (`/anti sync off` to keep yours). Out of combat only (messages wait while the game restricts addon chat); newcomers and reloads ask for the rules; the raid leader wins over assistants; members answer only when something changes, so a 40-man raid stays quiet.
- `/anti status` and `/anti sync` show whose rules you follow; the master sees how many Antidote users answered and how many follow.

## 1.0.0-beta8 (2026-11-29)

- Tanks: the raid leader's Main Tank marks come first, then the Tank role, then your own `/anti tank` list. Between tanks, raid position decides instead of the class (paladins and druids tank on Forever), and the order is the same on every screen. Warriors with no mark and no Tank role stay damage dealers.
- In a raid where nobody counts as a tank, Antidote says so once, 10 seconds after you join, and tells how to fix it.
- `/anti status` lists the known tanks and where each one comes from (mark, role, your list).

## 1.0.0-beta7 (2026-11-29)

- Smart order, closer to how guilds play: crowd control on healers, decursers and tanks first (raid-wide), then yourself, tanks, healers, decursers, others. Inside each category, your own raid group comes first (except tanks). New "Yourself" category in the custom order; "Myself first" can be turned off.
- Sharing: a player preferably goes to a dispeller of their own raid group, and spare dispellers double up on urgent players (crowd control on healers, decursers and tanks; tanks), so that one of them acts even if the other is busy healing.
- Chosen with a new simulation (40-man raid, priests busy healing half of the time, fear waves, 20 fights per case) against several other strategies. Compared with everyone rushing the top player, wasted dispels (healing time lost) are divided by 2 to 3, the time players stay debuffed is about the same in calm fights and 4 to 11% lower in hard ones, and the overall score drops by 17 to 47%. Compared with beta6, tanks wait less and the overall score is equal or up to 11% better.
- No addon-channel coordination: the simulation showed no gain, and the game restricts addon messages in some situations.

## 1.0.0-beta6 (2026-11-29)

- No double dispels: players of the same class using Antidote split the work without talking to each other. Each takes a different player, a player with a curable debuff takes themselves, spare players back up after 1 s (0.5 s for crowd control), and a crowd-controlled healer left waiting gets help from everyone. On by default, `/anti share off` to turn it off. Alone of your class, nothing changes.
- In a raid simulation (2 to 6 priests, 0.6 and 1.5 debuffs per second), double dispels drop from 14-80% of casts to 1-35%, far fewer debuffs wear off uncured (almost none with 3 priests or more), and with 3 priests or more the average wait is roughly halved.

## 1.0.0-beta5 (2026-11-28)

- `/anti debug on`: reports in chat any debuff Antidote may have missed. Out of combat it checks every debuff by type, the way Decursive does, and compares with what the game says you can cure. In combat, where types are hidden, it checks them when the fight ends. It also tells you when a friendly target outside your group has a debuff you can cure.

## 1.0.0-beta4 (2026-11-28)

- Spot test: a click that reaches nobody (the game had not noticed the change yet) now fails the step at once instead of waiting for a later click. That is what made step 2 take several seconds, and it could hide the need for the refresh trick.
- Step 2 and 3 now count any mouse move, even one pixel.
- In play, a click on the spot that reaches nobody is reported in chat.

## 1.0.0-beta3 (2026-11-28)

- New spot test (`/anti spot test`): 4 guided clicks on the spot, nothing is cast. It checks where your clicks really land, with and without moving the mouse, instead of only watching a still cursor. It can now tell "works", "works once the mouse has moved" and "does not work" apart, and prints the detail of each click.
- The spot now checks every real click: if one lands on the wrong player, it says so in chat, and it turns itself off if it never lands right.
- If your clicks only follow once the mouse moves, the spot dims when the name changes under a still cursor: nudge the mouse, then click.

## 1.0.0-beta2 (2026-11-28)

- Pets are now included by default (players always come first). Existing settings are switched on once; `/anti pets off` to turn them off again.
- The grid title is now wide enough for "Nothing to cure" and "Next: <name>" when you are solo or in a small group.

## 1.0.0-beta1 (2026-11-28)

First public beta for World of Warcraft: Forever 1.60.x. Works solo, in dungeons and in raids, in and out of combat.

- Priority grid: one square per group member, debuff-type colours, golden halo on the next player to cure, dimmed when out of range, "!" for crowd control.
- Smart Antidote key: full auto out of combat (player and spell); in combat, hovered square, then mouseover, then friendly target.
- Secondary key for two-spell classes, with 1/2 hints on the squares.
- `/anti macro` creates an "Antidote" macro for any action bar button.
- Priority profiles: Smart (crowd-control aware, recommended), Classic Detox, Tank first, Custom; forced priority, skip list and forced tanks.
- `/anti filter mine|all`: debuffs you can cure (default) or every dispellable debuff.
- Experimental spot, disabled by default, with a built-in self-test (`/anti spot test`).
- English and French.
