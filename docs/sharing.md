# Havoc completion sharing

[Havoc Tally](../README.md) · [True Level discussion #117](https://github.com/zombine04/darktide-mods/issues/117)

These links refer to the standalone v0.5.0 implementation. The proposed True Level integration is a separate change.

## Follow a count through the code

1. [Read the account stats](../havoc_tally/scripts/mods/havoc_tally/havoc_tally.lua#L119-L145). Every [two seconds](../havoc_tally/scripts/mods/havoc_tally/havoc_tally.lua#L514-L537), the add-on reads `havoc_missions` and `missions` for local user 1. It skips a missing state and the `pulling` and `pushing` states. A failed read leaves the previous count intact.
2. [Publish changes](../havoc_tally/scripts/mods/havoc_tally/havoc_tally.lua#L157-L208). The add-on requests a partial presence update. It leaves True Level’s assignment payload alone. The share setting controls both keys independently of display settings.
3. [Receive and cache](../havoc_tally/scripts/mods/havoc_tally/havoc_tally.lua#L226-L311). The receiver checks decimal values, caches by account ID and asks True Level to redraw on change or explicit clear. A missing key is not a reliable zero. The older three-part beta format is accepted on input only.
4. [Render the suffix](../havoc_tally/scripts/mods/havoc_tally/havoc_tally.lua#L318-L444). The add-on decorates the text returned by `replace_level`. Squad membership gates local display of total wins.

| Presence key | Example | Meaning |
| --- | --- | --- |
| `havoc_tally` | `87` | Successful Havoc missions across characters |
| `havoc_tally_w` | `431` | Successful missions across all difficulties |

The normal receiver accepts up to six digits per key. Empty values withdraw previously shared numbers. Unknown and genuine zero cannot reliably be distinguished remotely. The first local read may also return a default zero before initial download completes.

## Evidence and remaining checks

- Two players verified reciprocal counts in v0.3.2. Players using the published add-on have also seen each other's counts in regular play.
- Mocked LuaJIT checks exercised both directions between v0.3.2 and v0.5.0, including withdrawal. These checks do not simulate backend delivery.
- To run the [standalone smoke test](../tests/presence.lua) from the repository root, use `luajit tests/presence.lua`. It runs offline with mock players.
- In game, check initial loading, a genuine zero, character changes, delayed Group Finder updates and removal, and live mixed-version sharing. Confirm that assignment rank and charges stay intact. Check repeated rendering with both numbers enabled for duplicate suffixes.

The v0.5.0 receiver logs the first nonempty sample of each key for diagnostics. Redact identifying information before sharing any game logs.
