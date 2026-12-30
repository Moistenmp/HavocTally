# Havoc Tally

See completed Havoc missions next to a player's level in *Warhammer 40,000: Darktide*. This add-on extends [True Level](https://www.nexusmods.com/warhammer40kdarktide/mods/156) by Zombine and LucLeto.

[Download on Nexus Mods](https://www.nexusmods.com/warhammer40kdarktide/mods/1608) · [简体中文](README.zh-CN.md) · [How sharing works](docs/sharing.md) · [Changelog](CHANGELOG.md)

**· 87 ×** means 87 successful Havoc missions across the account. Assignment rank and remaining deployments are separate values shown by True Level.

## Install

1. Install [Darktide Mod Loader](https://www.nexusmods.com/warhammer40kdarktide/mods/19), [Darktide Mod Framework](https://www.nexusmods.com/warhammer40kdarktide/mods/8) and True Level.
2. Copy the inner `havoc_tally` folder into the game's `mods` directory. Check that `mods/havoc_tally/havoc_tally.mod` exists.
3. In `mods/mod_load_order.txt`, add `havoc_tally` on its own line after `true_level`. Restart the game.

## What others can see

**Share my count is on by default.** It publishes both positive Havoc wins and positive total mission wins through game presence. Turn off **Share my count** to stop publishing both. Hiding a number on your screen does not stop sharing it.

Version 0.5.7 can read Havoc wins shared by the [True Level PR #133 preview](https://github.com/zombine04/darktide-mods/pull/133). You can keep True Level 1.13.0 on your side. Other mods can share independently even when HT sharing is off.

Other players' counts appear only when a compatible client shares them. A missing number can mean unavailable data, disabled sharing or zero wins.

**Known limitation.** True Account Level 1.1 is optional. HT can parse its shared wins offline, but a live test with a TAL sender showed no count. The cause is still unknown.

## Display options

| Option | Behavior |
| --- | --- |
| Havoc wins | Enabled by default. Compare your number with the in-game Havoc completion penance. |
| Total wins | Off by default. Shows successful missions across all difficulties for you and your squad. This display filter does not restrict who receives presence data. |
| Screens | Choose in-mission, social, party list and character views independently. |
| Defer to player trackers | With State Your Name enabled, hides the suffix on selected views, including Group Finder. |

The global **Show tally** switch is unreliable. Use the individual number or screen controls.

## Source

The [mod folder](havoc_tally/) contains the five runtime files. See the [implementation notes](docs/sharing.md) for code links, test coverage and known limitations. Development included AI assistance. See the [four-player test results](docs/sharing.md#live-tests) for the combinations tested in game.

## Experimental diagnostics (off by default)

Disable standalone havoc_tally_research in the load order. Enable Experimental diagnostics under Havoc Tally in DMF to observe existing summary responses and mission results. This does not change sharing or TAL display. Switching off clears diagnostics and discards pending results.

- In the hub, /htr reads local counters and /htrmission requests your character statistics.
- /htrhistory reads this week's orders and establishes a baseline for assists. Use /htrhistory 2026W49 for a specific week. Order counts do not establish wins.
- /htrsummary shows passive sampling status. Field types alone cannot confirm another player's wins.
- /htrsummary self requests one native summary for your own account in the hub. equal counts integer matches, agree and disagree require an explicit havoc_missions field. Masked names remain searchable. No peer requests.
- /htprobe on, /htprobe off and /htprobe status control diagnostics. Disabled commands only show help.
- /htrprofiles reports social and synchronized profile samples. Missing HT data does not establish whether HT is installed. No profile requests are sent.

## License

[MIT](LICENSE) © 2026 Moisten. This license covers Havoc Tally only. True Level and the other dependencies are distributed separately.
