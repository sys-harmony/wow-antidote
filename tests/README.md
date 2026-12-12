# Antidote tests and simulations

Everything here runs outside the game with plain Lua 5.1, next to the `Antidote` addon folder:

```
Antidote/          the addon
tests/             this folder: the runners and the API model (wowmock.lua)
tests/suite/       the parts of run_tests.lua, one theme each, and their shared helpers
tests/lab/         simulations, benchmark, preview
```

Run each command from `tests`.

## The test suite

Pass or fail: `run_tests.lua` runs everything below and exits with an error code when a check fails. The CI runs it on every push.

`run_tests.lua` loads the addon once, in a simulated 10-player raid, then runs the files of `suite/` in order (`01_core.lua` to `12_separate_runs.lua`): each part starts from the game the previous one left. A part takes what it uses from the table `T` it receives: the mock `M`, the addon namespace `ns`, `check`, `section`, and the helpers of `suite/helpers.lua`. A new test goes at the end of the part of its theme, or in a new part added to the list in `run_tests.lua`.

| Command | What it does |
|---|---|
| `lua5.1 run_tests.lua` | The full test suite: priorities, sharing, secure clicks in and out of combat, secret values, the Quick dispel button (layout, clicks out of combat, grey in combat, keys on the button), full names, Abolish, ignored debuffs, mind control, the game-coloured squares (with the debuff icon option) and the game's tooltip in combat, the single golden halo, covered groups (who covers whom, dimming, sharing unchanged, deaths, resurrections, moves, what the game hides, sounds, raid rules), learned debuffs (every type learned out of combat and never in combat, the built-in list, received ones checked, the export, game sounds for every known one, a few hundred per frame, ignored ones left out), received debuffs that wait for a second player (questions and answers, who counts as a second player, wrong claims dropped when the game shows the debuff, 30-day limit, the digest), settings per character, the options window, languages. |
| `lua5.1 test_multiclient.lua` | Several Antidote clients side by side, each in its own simulated game, over a fake addon channel that delays, doubles and loses messages (in order per sender, as in WoW), with loading screens, reloads, rank changes, two masters and the covered-groups rule; and learned debuffs exchanged between Antidotes (a new one at once, newcomers with nothing or with extras, a big list, loading screens, combat, sharing off, messages counted; two players before a received debuff is used, two Antidotes alone then a third, nothing passed on from one player alone) (also run by `run_tests.lua`). |
| `lua5.1 test_login.lua [addon dir] [old\|v9\|newer\|broken]` | Logins, one saved state each: settings older than beta32 dropped once (defaults, welcome message, saved under "First Surname - Realm") then kept; beta32-beta39 settings kept and converted; a later version's settings kept with a notice; values of the wrong type or out of range set back (all four run by `run_tests.lua`). |
| `lua5.1 check_locales.lua` | Checks the 11 languages against English: no missing text, same `%s`/`%d` placeholders in the same order. |
| `lua5.1 compare_spot.lua [addon dir]` | What the Quick dispel button shows, value by value (frame, glow, icon, range tint, "!") for magic, disease, mind control, in combat, hidden debuffs and idle. `button_baseline.txt` is the reference output (beta35) (one button, lit out of combat with the right spell, grey otherwise): `run_tests.lua` checks that it has not changed. |
| `lua5.1 test_merge_learned.lua [addon dir]` | `tools/merge_learned.lua` on made-up exports: debuffs seen or received by two players are built in, a single received one or a type that differs is left out and reported, merging twice changes nothing, a built-in type is never overwritten. |

## The lab

`lab/` holds simulations, a benchmark and a preview tool. They print figures to read, not pass or fail: the numbers behind design choices, kept so they can be measured again after a change.

| Command | What it does |
|---|---|
| `lua5.1 lab/sim_strategies.lua` | Strategy lab behind the README's "No double dispels" figures: a 40-man raid, priests busy healing half of the time, fear waves, 20 fights per case, several ways of choosing who to cure. |
| `lua5.1 lab/sim_share.lua` | Tuning of the sharing delays: 2 to 6 priests, 0.6 to 3 debuffs per second, with and without sharing. |
| `lua5.1 lab/scenario_121.lua [addon dir]` | Antidote under the 12.1 aura rules (secret aura list in combat, calls by instance ID refused): what still works in combat, what the game colours and what the button shows. |
| `lua5.1 lab/bench_scan.lua` | Cost of a scan in a 40-man raid in combat (calls to the game, Lua time, memory to collect), and of one second of a busy fight. |
| `lua5.1 lab/preview_options.lua <out.json> [locale]` | Dumps the options window layout (French by default) as JSON, to render a preview of it outside the game. |

`wowmock.lua` is a model of the WoW Forever API, secret values included: aura names, spell IDs and dispel types are hidden in combat the way the client hides them, and secure buttons resolve clicks the way the game does. It is a model, not the game. What only the game can tell is checked in game with `/anti status` and `/anti debug on`.

The simulations use fixed random seeds: the same addon gives the same numbers on every run.
