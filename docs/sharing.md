# Havoc completion sharing

[Havoc Tally](../README.md) · [True Level discussion #117](https://github.com/zombine04/darktide-mods/issues/117)

These links refer to the standalone implementation. The proposed True Level integration is a separate change.

## Follow a count through the code

1. [Read the account stats](../havoc_tally/scripts/mods/havoc_tally/havoc_tally.lua#L119-L145). Every [two seconds](../havoc_tally/scripts/mods/havoc_tally/havoc_tally.lua#L1556-L1579), the add-on reads `havoc_missions` and `missions` for local user 1. It skips a missing state and the `pulling` and `pushing` states. A failed read leaves the previous count intact.
2. [Publish changes](../havoc_tally/scripts/mods/havoc_tally/havoc_tally.lua#L157-L208). The add-on requests a partial presence update. It leaves True Level’s assignment payload alone. The share setting controls both keys independently of display settings.
3. [Receive and cache](../havoc_tally/scripts/mods/havoc_tally/havoc_tally.lua#L226-L361). The receiver checks decimal values, caches by account ID and asks True Level to redraw on change or explicit clear. A missing key is not a reliable zero. The older three-part beta format is accepted on input only.
4. [Render the suffix](../havoc_tally/scripts/mods/havoc_tally/havoc_tally.lua#L365-L505). The add-on decorates the text returned by `replace_level`. Squad membership gates local display of total wins.

| Presence key | Example | Meaning |
| --- | --- | --- |
| `true_level_havoc_win_count` | `87` | Read only, True Level PR #133. Zero is valid. `none` withdraws this source. |
| `havoc_tally` | `87` | Successful Havoc missions across characters |
| `havoc_tally_w` | `431` | Successful missions across all difficulties |
| `true_account_level` | `2300:87` | Read only the wins after the colon |
| `true_account_level_missions` | `431` | Read only, total wins |

True Account Level 1.1 accepts our Havoc wins but does not consume our total. Havoc wins use TL, HT, then TAL. Total wins use HT, then TAL. Accepted presence snapshots replace prior values, including when empty. Stale packets are ignored. A blank level is valid. A blank wins field or `none` withdraws the corresponding TAL data. We never publish TAL keys.

The normal receiver accepts up to six digits per key. Empty values withdraw previously shared numbers. Unknown and genuine zero cannot reliably be distinguished remotely. The first local read may also return a default zero before initial download completes.

## Evidence and remaining checks

- Two players verified reciprocal counts in v0.3.2. Players using the published add-on have also seen each other's counts in regular play.
- Mocked LuaJIT checks exercised both directions between v0.3.2 and v0.5.0, including withdrawal. These checks do not simulate backend delivery.
- To run the [standalone smoke test](../tests/presence.lua) from the repository root, use `luajit tests/presence.lua`. It runs offline with mock players.
- In game, check initial loading, a genuine zero, character changes, delayed Group Finder updates and removal, and live mixed-version sharing. Confirm that assignment rank and charges stay intact. Check repeated rendering with both numbers enabled for duplicate suffixes.

Additional offline checks use `luajit tests/experiments.lua` and `luajit tests/profiles.lua`. For `luajit tests/summary.lua <scripts-directory>`, supply a local Darktide scripts directory containing `backend/havoc.lua`.

## Live tests

Four players took part. Results describe what the HT 0.5.7 viewer saw. TL means True Level, and TAL means True Account Level. TL 1.14.0 refers to [PR #133 at 094d438](https://github.com/LucLeto/zombine04-darktide-mods/tree/094d43858ef5efd57435743ddd84cffbf82578bb/true_level).

| Viewer with HT | Other player | Havoc wins |
| --- | --- | --- |
| TL 1.13.0 | TL 1.14.0 preview alone | Visible |
| TL 1.14.0 preview | TL 1.14.0 preview alone | Visible |
| TL 1.14.0 preview | TL 1.13.0 + TAL 1.1 | Missing, unresolved |
| TL 1.14.0 preview | TL 1.13.0 alone | Absent as expected |

In the first setup the other player initially could not see the HT user's count. Reverse sharing and duplicate suppression with both displays enabled still need live confirmation. The TAL result does not establish which client caused the failure. Further TAL testing is paused.

The receiver logs the first nonempty sample of each HT key for diagnostics. Redact identifying information before sharing any game logs.
