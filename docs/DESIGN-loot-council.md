# Design: RCPL as its own loot council

Status: draft, 2026-12-18. Decision already made: staged, RCLC stays underneath until a team has run a full raid night on our own engine (see ROADMAP).

## Why

- Northern Sky Raid Tools shipped a standalone loot council in Dec 2026. Guilds can now run a council without RCLC.
- RCPL's edge is priority data (BiS rank, wishlist, sims, rotation, M+ rules). RCLC and NSRT have no equivalent. Today it is bolted onto RCLC's frames.
- Owning the session makes priority part of the decision flow: sort, suggest, warn, and record why an item went where it did.

## Non-goals

- No rewrite on day one. RCLC stays the default engine until Stage 4.
- No copying NSRT code. Its license is unstated (GitHub reports NOASSERTION). Its design is read for ideas only; everything here is written fresh.
- No server. Data arrives through WGA Raid Hub Sync (it writes the `WGA_RaidHub_Data` addon, which `Modules/dataImport.lua` loads at login or `/reload`), then `prioSync` shares it with the raid. The officer import string stays as a manual fallback. The engine does not change this path.

## What RCLC does for us today

RCPL calls RCLC in about a dozen places. These are what an own engine must replace.

| RCLC call (used by RCPL) | Job | Replaced in |
|---|---|---|
| `GetLootTable`, `GetCurrentSession`, `SwitchSession` | what is up for loot, which item is shown | S2 session |
| `RCVotingFrame:AddColumn`, `SetCellVote(s)` | candidate rows, votes | S3 (we already have `voteWindow.lua`) |
| `GetResponse`, `GetColoredResponseText` | response buttons and labels | S2 ruleset |
| `addon:Send` (comms), `Getdb` | messages, settings | S1 transport |
| `GetAwardPopupData`, `RequestVotes` | awarding | S3 awards |
| loot detection, trade, history | not touched by RCPL today | S2 / S4 |

## Shape of the engine

Keep it small and boring.

1. **One log per session.** A session is an ordered list of events (open, response, vote, award, undo, close). Every client applies the same events with the same pure function, so state is rebuilt from the log. This makes resync, late joiners and reloads one code path.
2. **Idempotent events.** Each has a session id and a sequence number. Applying one twice changes nothing, so resending after a failure is always safe.
3. **Who may send what** is one table: type -> allowed sender check (leader, loot master, council, anyone for their own response). Receivers drop anything else.
4. **One file owns all addon messages.** Own prefix (`WGARHD`, bulk `WGARHDB`), separate from `RCPL_Sync`. The envelope has a protocol number. Additive changes stay inside a major.
5. **Whole-message retry.** Midnight can reject addon messages during encounters or lockdown. Track each message until every chunk reports sent; on failure re-queue the whole message.
6. **Core never touches frames.** Core fires events, frames listen. Lets us test core with no UI (the repo already uses busted specs).
7. **Priority is a first-class column**, not an overlay: the candidate row carries rank, sim gain, rotation flag, and M+ status, and the ruleset can say "sort by priority".

## Ruleset (set by the raid leader, sent to everyone)

Council members (names, assistants, guild rank), who can open the window, who can vote, multi-vote on or off, response buttons (per slot optional), auto-pass on or off, and the engine itself: `rclc` or `rcpl`.

The engine choice lives in the ruleset, so one switch moves the whole raid.

## Mixed raids

If the leader picks `rcpl`, everyone must run a compatible version. The ruleset message is followed by a hello/ack round. If any council member or any raider is missing or too old, the leader sees who and the raid stays on `rclc`. No half-switched raids. (Open question below: whether raiders without the addon can use Blizzard's own roll UI.)

## Stages

Each stage ships alone, behind the engine setting, and leaves RCLC working.

| Stage | Adds | Done when |
|---|---|---|
| S0 spike | Probe the Midnight loot APIs (loot history per encounter, roll info, trade). Wrap each in a defensive call that returns nil when missing. | A `/rcpl probe` command prints what works on live and PTR. |
| S1 transport | Prefix, envelope, retry queue, roster and leader checks, hello/ack, ruleset broadcast. No loot yet. | Two clients agree on the ruleset and see who is out of date. A loopback test runs with no game. |
| S2 session | Detect drops, open session, our own raider loot frame with response buttons, responses into the log, auto-pass for unusable gear. | A raid can collect responses for a boss with RCLC disabled. |
| S3 council | Voting and award in our own window, undo, "redo this item", late joiner and reload resync. | A full boss kill is awarded without RCLC loaded. |
| S4 plumbing | Trade tracking, history, bonus roll records, import of RCLC history, season data file. Then make RCLC optional. | One team runs a full raid night on `rcpl`. |

## Testing

- Pure reducer and envelope code gets busted specs, like `spec/*_spec.lua` today.
- A loopback harness runs two or three fake clients in one process, with an option to drop and reorder messages. Most S1 to S3 bugs are message bugs.
- A preview mode with fake items so officers can try a session outside a raid.
- Real checks: one test group on the PTR before any live team.

## Season upkeep

A single data file per season (tier set ids, token ids by slot, upgrade-track bonuses, encounter names), with a short checklist in `docs/`. This is the main recurring cost of owning the engine.

## Risks

| Risk | Answer |
|---|---|
| Patch breaks loot APIs | Defensive wrappers, S0 probe each patch, RCLC stays as fallback until S4. |
| Raiders must install | Hello/ack tells the leader exactly who is missing. Engine stays `rclc` until all are ready. |
| History is lost on switch | S4 imports RCLC history. Sync also reads `RCLootCouncil.lua` (loot history) today, so the engine must either keep that file's shape or Sync learns ours. Decide in S4. |
| Upkeep (seasons, patches) | One season file, one checklist, specs for the pure parts. |
| NSRT copying questions | Design only from the public behavior; ask the NSRT authors if we want to reuse any code. |

## Decisions (2026-12-18)

1. **Everyone needs RCPL** for the `rcpl` engine. No Blizzard-roll fallback. The hello/ack round shows who is missing.
2. **Our own response set and ids.** Not tied to RCLC's. S4 history import needs a mapping from RCLC responses to ours, and Sync's history reader must follow (see Risks).
3. **Plain council too.** The engine works with no priority data: priority columns, sort and warnings hide when none is imported. Priority stays the headline feature for WGA, but nothing in the engine may assume it exists.

4. **Separate dev addon folder.** The engine is built as its own addon, `WGA_RaidHub_Dev`, the future WGA Raid Hub addon name, so raid nights always run the stable RCPL.
   - Own saved variables (`WGARaidHubDev_DB`), own message prefixes, own slash command (`/wgad`). It must load cleanly next to stable RCPL and RCLC, and never touch their data.
   - Its own version line (`0.x`) and changelog until it merges.
   - Shared pieces (priority data, `prioSync`, frames) are read from stable RCPL's saved data through a thin adapter, not copied. Merge into RCPL happens at the end of S3 or S4, when one team has run a full raid night on it. Renaming prefixes, saved variables and the slash command is the merge checklist.
   - The Sync app only ever writes `WGA_RaidHub_Data`, which both addons can read, so Sync needs no change until S4's history question.

## Open questions

None blocking. Detail questions (response button set, leader-side tools) are settled in S2.
