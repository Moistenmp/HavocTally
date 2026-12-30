# Changelog

Selected changes and test milestones.

## 0.5.7 (compatibility preview)

- Read Havoc wins shared by the True Level PR #133 preview. Keep HT sharing independent.
- In [live tests](docs/sharing.md#live-tests), incoming preview counts were visible. Reverse sharing remains unconfirmed. One TAL 1.1 sender's count did not appear.
- Clear stale peer totals on accepted empty snapshots, disconnects and session changes.
- Preserve True Level separators and squad totals when hiding duplicate Havoc counts.

## 0.5.6 (unreleased)

- Retry incomplete synchronized profile JSON on later sampling ticks, up to three attempts per object.

## 0.5.5 (unreleased)

- Scan masked fields, distinguish traversal limits and compare native self summaries with local penance wins via /htrsummary self.

## 0.5.4 (unreleased)

- Keep diagnostics commands discoverable when off. Add /htprobe on, off and status.

## 0.5.3

- Probe existing social and session profiles locally when diagnostics are enabled. Use /htrprofiles to inspect coverage.

## 0.5.2

- Integrated optional Havoc Tally Research diagnostics. Disabled by default. Disable the standalone research mod before use.

## 0.5.1

- Read Havoc wins and total mission wins shared by True Account Level 1.1. Prefer Havoc Tally for each count when both are available. Outgoing keys and display controls are unchanged.

## 0.5.0

- Added optional total mission wins for the local player and squad members.
- Kept Havoc completions on `havoc_tally` and placed total wins on `havoc_tally_w`.

## 0.4.1

- Requested a True Level refresh after display settings change.

## 0.4.0

- Added screen controls for in-mission, social, party list and character views.

## 0.3.2

- Two players verified reciprocal Havoc completion counts in game using the single-key implementation.
