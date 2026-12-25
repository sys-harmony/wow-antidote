<p align="center">
  <img src="docs/images/banner.png" alt="Antidote: decursing for WoW Forever, from dungeons to raids" width="900">
</p>

<p align="center">
  <a href="https://github.com/sys-harmony/wow-antidote/actions/workflows/tests.yml"><img src="https://github.com/sys-harmony/wow-antidote/actions/workflows/tests.yml/badge.svg" alt="Tests"></a>
  <a href="https://github.com/sys-harmony/wow-antidote/releases"><img src="https://img.shields.io/github/v/release/sys-harmony/wow-antidote?include_prereleases&sort=semver" alt="Latest release"></a>
  <a href="https://www.curseforge.com/wow/addons/antidote"><img src="https://img.shields.io/curseforge/dt/1839587?label=CurseForge" alt="CurseForge downloads"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/sys-harmony/wow-antidote" alt="MIT license"></a>
</p>

**Antidote** is a decursing addon for **World of Warcraft: Forever**. It shows which group member to cure next, in priority order, and cures them with one key: fully automatic out of combat, one click per square in combat, from 5-player dungeons to 40-player raids.

Get it on [CurseForge](https://www.curseforge.com/wow/addons/antidote), [Wago](https://addons.wago.io/addons/E6gzqAN1) or from the [Releases](../../releases) page. The player guide is [`Antidote/README.md`](Antidote/README.md).

<p align="center">
  <img src="docs/images/1-grid.png" alt="The priority grid and the Quick dispel button" width="720">
</p>

## Highlights

- **Built for secret values.** In combat the client hides aura data from addons. Antidote never compares, computes with or indexes a value that may be secret; while it is blind, it hands each square to a game-side aura container that lights it without Antidote ever learning what it shows ([`Engine.lua`](Antidote/Engine.lua)).
- **Secure targeting.** The Antidote keys are secure action buttons whose restricted snippet picks the unit before each cast ([`Secure.lua`](Antidote/Secure.lua)). Every change to a secure frame is queued until the fight ends ([`Core.lua`](Antidote/Core.lua)).
- **Work split without a coordinator.** Several dispellers of the same class each take a different player from the same deterministic priority order, then back each other up after a delay. The strategy and its timings were chosen with simulations kept in [`tests/lab/`](tests/lab).
- **Group protocols.** Raid rules are shared by the raid leader or an assistant only, in a versioned message format ([`Sync.lua`](Antidote/Sync.lua)). Debuffs learned out of combat are exchanged between clients and trusted once two players report them ([`Known.lua`](Antidote/Known.lua)).
- **Tested outside the game.** About 1,100 checks run on Lua 5.1 against a model of the Forever API with its secret values ([`tests/wowmock.lua`](tests/wowmock.lua)), including several clients over a channel that delays, duplicates and drops messages, and saved data from every past format.

## Repository layout

| Path | Content |
|---|---|
| [`Antidote/`](Antidote) | The addon, exactly as players get it |
| [`tests/`](tests) | The test suite and the API model; [`tests/lab/`](tests/lab) holds simulations and a benchmark |
| [`tools/`](tools) | Maintenance scripts: merging the debuffs players report into the built-in list |
| [`docs/`](docs) | [Development guide](docs/development.md), the CurseForge and Wago page text, images |
| [`.github/workflows/`](.github/workflows) | Lint and tests on every push; release on every tag |
| `.luacheckrc`, `.pkgmeta` | Lint rules, and packaging rules for the BigWigs packager |

## Development

```sh
luacheck .                         # lint
cd tests && lua5.1 run_tests.lua   # test suite
```

Architecture, saved data, network messages and the release process are described in [`docs/development.md`](docs/development.md); every test and simulation in [`tests/README.md`](tests/README.md).

**Releases** are cut by pushing a tag. The release workflow runs the lint and the tests on the tagged commit, then the [BigWigs packager](https://github.com/BigWigsMods/packager) publishes to CurseForge, Wago and GitHub Releases. The version number comes from the tag; what changed is in [`Antidote/CHANGELOG.md`](Antidote/CHANGELOG.md).

## Bugs and ideas

Open an [issue](../../issues/new/choose). The bug form asks for what helps most: your class, where it happened, and the output of `/anti status`.

## License

[MIT](LICENSE) © sys-harmony. World of Warcraft is a trademark of Blizzard Entertainment; this project is not affiliated with or endorsed by Blizzard.
