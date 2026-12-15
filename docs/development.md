# Developing Antidote

`tests/`, `tools/` and `docs/` are for development: they never go into the players' zip (see `.pkgmeta`).

## Ground rules

WoW: Forever runs the modern client API (Midnight era) on Lua 5.1. Two rules shape the whole addon, and are restated at the top of `Core.lua`:

- **Secret values.** In combat the game hides aura data from addons: names, spell IDs and dispel types become secret values. A value that may be secret is never compared, computed with or used as a table key; test it with `ns.issecret` first.
- **Secure frames.** In combat no addon may change which unit a spell targets. Secure frames (the squares, the Quick dispel button, the Antidote keys) are only changed out of combat, through `ns:RunOOC()`, which queues the change until the fight ends.

## The files

Everything below lives in `Antidote/`, in the order of `Antidote.toc`.

| File | Role |
|---|---|
| `Locales/` | `enUS.lua` is the base; one file per other language, each a function that overwrites the English texts it translates. `Apply.lua` applies the game's language, or the one chosen with `/anti lang` |
| `Core.lua` | Namespace, saved variables and their migrations, events, the out-of-combat queue, secret-safe helpers |
| `Spells.lua` | Dispel spells per class, the debuff types each cures, which spell goes on slot 1 and 2, the answer to mind control |
| `Ignore.lua` | Debuffs left alone: harmless ones, ones to keep, ones irrelevant to some classes |
| `Roster.lua` | Group list, role tiers and priority profiles |
| `Cover.lua` | Covered groups: raid groups another dispeller already takes care of |
| `Scanner.lua` | Who has a debuff we can cure |
| `Colors.lua` | Dispel type colours, painted even when the type is secret |
| `Watch.lua` | In combat: debuffs that are never secret, and casts aimed at the group |
| `Share.lua` | Who cures whom when several Antidotes of a class play together |
| `Debug.lua` | `/anti debug`: debuffs Antidote may have missed |
| `Log.lua` | `/anti log`: the last clicks and the game's answers, always on, kept in `AntidoteCharDB.log` |
| `Engine.lua` | Squares coloured by the game itself while it hides debuffs from addons |
| `Sound.lua` | The alert sound, once per wave |
| `Sync.lua` | Raid rules shared by the raid leader (`/anti master`) |
| `KnownData.lua`, `Known.lua` | Dispellable debuffs: built in, learned here, received |
| `KnownNet.lua` | Exchanging learned debuffs with the group's other Antidotes |
| `Secure.lua` | The hidden secure buttons behind the Antidote keys and the macro |
| `Tooltips.lua` | The tooltips of the squares, of the help and of the Quick dispel button |
| `Grid.lua`, `Spot.lua` | The grid of squares and the Quick dispel button |
| `Outside.lua` | One more square, for a friendly target outside the group. Its unit is always `target`; in combat the game's own state driver shows and hides it |
| `Move.lua` | Alt + drag moves the block |
| `Minimap.lua` | The minimap button |
| `Config.lua` | What follows a change of settings |
| `Commands.lua` | `/anti`, its subcommands and `/anti status` |
| `Options.lua`, `OptionsTabs.lua` | The options window: its widgets and its Esc > Options > AddOns entry, then its four tabs |
| `README.md` | The full player guide, shipped in the zip |
| `CHANGELOG.md` | What changes, version by version, for players |

The text of the CurseForge and Wago page is in `docs/description.md`, English first, then French.

## Saved data

`AntidoteDB` is shared by all characters: the settings of each character (under `"First Surname - Realm"`), the language and the learned debuffs. `AntidoteCharDB` only holds what belongs to one character's session: spell overrides and the raid-master switch. `AntidoteDB` carries a version number: `MIGRATIONS` in `Core.lua` converts older data one version at a time, and data saved by a newer version is kept and used as far as this version understands it. Never edit a published migration: add a new one. `tests/test_login.lua` covers old, current, newer and broken saves.

## Network messages

Antidote talks to the group's other Antidotes over hidden addon messages:

- `Sync.lua`: raid rules, from the raid leader or an assistant only. The message carries a protocol number (`PROTO`); rules of another protocol are ignored.
- `KnownNet.lua`: learned debuffs, and questions about debuffs received from a single player. A received debuff is used once two players have sent it.

Nothing is sent in combat. `tests/test_multiclient.lua` runs several clients over a channel that delays, doubles and loses messages.

## Adding a language

Add `Locales/xxXX.lua` with `ns.LOCALES.xxXX = function(L) ... end`, list it in `Antidote.toc` before `Locales\Apply.lua`, and run `lua5.1 check_locales.lua` from `tests/`: it reports missing texts and placeholders (`%s`, `%d`) that do not match English.

## Building in learned debuffs

Players send what Antidote learned with `/anti learned export`. Save each message in a text file, then:

```sh
lua5.1 tools/merge_learned.lua --dry-run export1.txt export2.txt   # what would change
lua5.1 tools/merge_learned.lua export1.txt export2.txt             # writes Antidote/KnownData.lua
```

A debuff is built in when a player saw it themselves, or when two players received it. A type that differs between sources is left out and reported.

## Checking

```sh
luacheck .                         # lint, configured in .luacheckrc
cd tests && lua5.1 run_tests.lua   # the test suite, see tests/README.md
```

The CI runs both on every push. `.luacheckrc` lists the WoW API the addon uses: luacheck reports any other global, which is either new API to add to the list or a typo.

In combat, the test client hands over the tables that come with an event as the game does: secret, field by field. A test fails when a handler reads fields of such a table without asking `issecretvalue` about any of them, which is how the `isFullUpdate` error of Nat's Tall Tales 0.5.1 would have been caught.

## Checking in game

The tests run on a simulated client, and the real one can still differ. Before tagging a version, copy the addon folder of the repository into `Interface/AddOns`, restart the game (a new or changed file needs a restart, `/reload` is not enough), show Lua errors with `/console scriptErrors 1`, then:

- `/anti` opens the options: go through every tab.
- `/anti status` lists the dispels found and the rules in force.
- Hover the grid's squares; in a group, dispel a debuff with a click and with the Antidote key.
- Enter and leave a fight once with the grid shown.
- The minimap button: left click, right click, drag.

No error window should open. `/console scriptErrors 0` hides them again.

## Releasing a version

The version number comes from the git tag: the TOC holds `@project-version@`, which the BigWigs packager fills in. While Antidote is in beta, versions are `1.0.0-betaNN`.

1. Check the addon in game (above).
2. In `Antidote/CHANGELOG.md`, turn `## Unreleased` into the version and its date, `## 1.0.0-beta42 (YYYY-MM-DD)`.
3. If what players see has changed, update `docs/description.md`, in both languages.
4. Commit and push, then tag the version and push the tag:

   ```sh
   git tag -a 1.0.0-beta42 -m "Antidote 1.0.0-beta42"
   git push origin 1.0.0-beta42
   ```

The release workflow checks that the changelog's first section is the tag and runs the lint and the tests on the tagged commit; if any of them fails, nothing is published. Then the packager publishes to CurseForge, Wago and GitHub Releases.

To build the zip locally without publishing anything, run the BigWigs packager with `-d` (skip upload): it reads the same `.pkgmeta` and fills in the version from the tag.
