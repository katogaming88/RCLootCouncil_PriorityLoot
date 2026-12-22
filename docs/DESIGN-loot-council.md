# Design: RCPL as its own loot council

Status: draft, 2026-12-18. Decision already made: staged, RCLC stays underneath until a team has run a full raid night on our own engine (see ROADMAP).

## Why

- Northern Sky Raid Tools shipped a standalone loot council in Dec 2026. Guilds can now run a council without RCLC.
- RCPL's edge is priority data (BiS rank, wishlist, sims, rotation, M+ rules). RCLC and NSRT have no equivalent. Today it is bolted onto RCLC's frames.
- Owning the session makes priority part of the decision flow: sort, suggest, warn, and record why an item went where it did.

## Non-goals

- No rewrite on day one. RCLC stays the default engine until Stage 4.
- No copying NSRT code. Its license is unstated (GitHub reports NOASSERTION). Its design is read for ideas only; everything here is written fresh.
- No copying EllesmereUI Simple Loot Council code. Its license is "All rights reserved". Ideas only (see "Ideas from EllesmereUI Simple Loot Council" below).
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

5. **Addon still required** (re-checked 2026-12-22). Ellesmere SLC lets raiders without the addon whisper a response or roll in chat. We keep decision 1: no whisper or roll fallback.

## Ideas from EllesmereUI Simple Loot Council

EllesmereUI ships its own loot council (Simple Loot Council, v1.5.0, about 52k lines of Lua). Read 2026-12-22 from its settings, on-screen text and the game events it registers. Ideas only, written fresh, by stage.

| Stage | Idea |
|---|---|
| S0 | Its event list is a head start on the probe: `LOOT_HISTORY_UPDATE_DROP`, `LOOT_HISTORY_UPDATE_ENCOUNTER`, `ENCOUNTER_LOOT_RECEIVED`, `BOSS_KILL`, `BONUS_ROLL_RESULT`, `TRADE_SHOW` / `TRADE_ACCEPT_UPDATE` / `TRADE_CLOSED`, `ADDON_RESTRICTION_STATE_CHANGED`. |
| S1 | Hold sends while blocked, not only retry. It listens for `ADDON_RESTRICTION_STATE_CHANGED`, treats `Enum.AddOnRestrictionType` Encounter, ChallengeMode and Chat as blocking, queues sends (capped at 500, oldest dropped and logged) and flushes when the block lifts. Our retry stays for sends that fail anyway. |
| S1 | Three lanes with their own prefixes: control (session, awards), bulk (history, bags, config) and presence (hello, version, spec). A big history sync never delays an award. We have two prefixes; presence is the third. |
| S1 | Council by guild rank as well as by name: a promotion grants a vote with no edit. Already in our ruleset list, worth keeping. |
| S1 | Mains and alts stored by player GUID, so a rename or realm move keeps them. A name typed before the player is seen is upgraded to the GUID on first sight. |
| S2 | Collecting drops through group loot: raiders who join auto-pass their rolls, the loot master rolls Need, and the council distributes from the loot master's bags. A "guild only" guard stops passing to a loot master outside the guild. |
| S2 | A join prompt for raiders ("Use SLC for this raid?" / "Join and auto-pass") with an "always join" setting, and a prompt for the leader when they take lead. |
| S2 | Auto-pass reasons shown to the raider (wrong armor type, wrong class stat, wrong weapon type, class restricted). Never auto-pass an item that teaches a new appearance. |
| S2 | Reload recovery: a saved session snapshot is restored if under 12 hours old; if the roster changed during the reload, ask the group for a current copy instead. Fits our event log. |
| S2 | A countdown that is display only: running out never closes a session or rejects a response. |
| S3 | Candidate rows carry set facts: "Completes their 4-piece bonus", "They already have this slot, worn or in their bags". Sits next to our priority columns. |
| S3 | Votes hidden until you vote, self-vote and multi-vote as ruleset switches. |
| S3 | Council members queue items and ask the loot master to start (a start request the loot master approves or declines with a reason). |
| S4 | Trade tracking that names every way delivery fails: holder equipped it, it left their bags, the trade gave it to someone else, or the trade window ended. Each one asks the loot master to re-award or strike it. Plus an "owed by others" list for the raider. |
| S4 | History import from other loot addons by CSV (comma or semicolon, since a paste into the game loses tabs). |

**Later, after go-live: be a data source for other councils.** Ellesmere SLC fills its Wishlist and Sim columns from another addon, picked in a setting: wowutils (`WowUtilsAPI.GetWishlist`, `GetDroptimizers`), wowaudit or Guilds of WoW. If WGA Raid Hub exposed a small public function for its priority data, guilds on Ellesmere could use it without our engine. That needs the SLC author to add us as a source. Revisit when the addon work starts; it does not change S0 to S4.

## Open questions

None blocking. Detail questions (response button set, leader-side tools) are settled in S2.
