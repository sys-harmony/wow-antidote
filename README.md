# Antidote

Decursing for **World of Warcraft: Forever** (1.60.x, Interface 16001), from dungeons to raids: a priority grid that shows who to cure next, a self-aiming **Quick dispel** button, and one smart **Antidote key**.

- Works solo, in 5-player dungeons, in raids of up to 40 and in the open world.
- Squares coloured by debuff type, the next player highlighted, crowd control flagged.
- Several dispellers running Antidote share the work instead of curing the same player.
- 11 languages: English, Deutsch, Español (ES and MX), Français, Italiano, Português (BR), Русский, 한국어, 简体中文, 繁體中文.

## Install

Download Antidote from CurseForge or Wago with your addon manager, or take the zip from the [Releases](../../releases) page and copy the `Antidote` folder into `World of Warcraft/_retail_/Interface/AddOns/`.

Then bind the Antidote key (`/anti bind CTRL-D`, for example) and type `/anti` for the options.

The full user guide (every click, key and option) is in [`Antidote/README.md`](Antidote/README.md). What changed in each version is in [`Antidote/CHANGELOG.md`](Antidote/CHANGELOG.md).

## Report a bug

Open an [issue](../../issues) with your Antidote version (shown at the top of the options window, `/anti`), what you were doing, and the Lua error if there is one (`/console scriptErrors 1` shows them).

## Repository layout

| Path | Content |
|---|---|
| `Antidote/` | The addon, exactly as players get it |
| `tests/` | Tests and simulations, run outside the game with Lua 5.1 (see its README) |
| `docs/description.md` | The text of the CurseForge and Wago page, in English and French |
| `.pkgmeta` | Packaging rules for the BigWigs packager |

## Technical notes

Antidote runs under the WoW Forever addon rules (the Midnight-era API with secret values in combat). Out of combat it reads auras itself; in combat it relies on what the game still colours and on secure buttons set up between fights, like Decursive and Detox did. The `tests` folder holds a model of the Forever API, secret values included, used by the test suite.

Releases are built and published by the [BigWigs packager](https://github.com/BigWigsMods/packager).

## License

[MIT](LICENSE) © sys-harmony
