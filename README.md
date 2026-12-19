# Havoc Tally

See completed Havoc missions next to a player's level in *Warhammer 40,000: Darktide*. This add-on extends [True Level](https://www.nexusmods.com/warhammer40kdarktide/mods/156) by Zombine and LucLeto.

[Download on Nexus Mods](https://www.nexusmods.com/warhammer40kdarktide/mods/1608) · [简体中文](README.zh-CN.md) · [How sharing works](docs/sharing.md) · [Changelog](CHANGELOG.md)

**· 87 ×** means 87 successful Havoc missions across the account. Assignment rank and remaining deployments are separate values shown by True Level.

## Install

1. Install [Darktide Mod Loader](https://www.nexusmods.com/warhammer40kdarktide/mods/19), [Darktide Mod Framework](https://www.nexusmods.com/warhammer40kdarktide/mods/8) and True Level.
2. Copy the inner `havoc_tally` folder into the game's `mods` directory. Check that `mods/havoc_tally/havoc_tally.mod` exists.
3. In `mods/mod_load_order.txt`, add `havoc_tally` on its own line after `true_level`. Restart the game.

## What others can see

**Share my count is on by default.** In v0.5.0 it publishes both positive Havoc wins and positive total mission wins through game presence. Turn off **Share my count** to stop publishing both. Hiding a number on your screen does not stop sharing it.

Other players' counts appear only when a compatible client shares them. A missing number can mean unavailable data, disabled sharing or zero wins.

## Display options

| Option | Behavior |
| --- | --- |
| Havoc wins | Enabled by default. Compare your number with the in-game Havoc completion penance. |
| Total wins | Off by default. Shows successful missions across all difficulties for you and your squad. This display filter does not restrict who receives presence data. |
| Screens | Choose in-mission, social, party list and character views independently. |
| Defer to player trackers | With State Your Name enabled, hides the suffix on selected views, including Group Finder. |

In v0.5.0 the global **Show tally** switch is unreliable. Use the individual number or screen controls.

## Source

The [mod folder](havoc_tally/) matches the five runtime files from the v0.5.0 package. See the [implementation notes](docs/sharing.md) for code links, test coverage and known limitations. Development included AI assistance. The author tested sharing in game.

## License

[MIT](LICENSE) © 2026 Moisten. This license covers Havoc Tally only. True Level and the other dependencies are distributed separately.
