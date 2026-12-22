# Design: RCPL as its own loot council

Status: draft, 2026-12-18, updated 2026-12-22 with the mockup review. Decision already made: staged, RCLC stays underneath until a team has run a full raid night on our own engine (see ROADMAP).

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

Updated 2026-12-22: the settings belong to the team and come from Raid Hub; the leader's addon still sends them to the raid. Auto-pass is a per-raider setting, not part of the ruleset. See "Decisions from the mockup review".

## Mixed raids

If the leader picks `rcpl`, everyone must run a compatible version. The ruleset message is followed by a hello/ack round. If any council member or any raider is missing or too old, the leader sees who and the raid stays on `rclc`. No half-switched raids. (Open question below: whether raiders without the addon can use Blizzard's own roll UI.)

Updated 2026-12-22: an older version only blocks the switch when what changed matters ("Too old to join" vs "Older, still works"). See "Decisions from the mockup review".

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
- A test run (`/rh test`) with starter items and pretend raiders so officers can try a session outside a raid. See "Slash commands and test runs" below.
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

## Decisions from the mockup review (2026-12-22)

Kat reviewed full mockups of the addon, drawn in the site's look (blue and ember buttons, Onest). These rules came out of that review. Where they differ from the sections above, these win.

Wording: "collector" is whoever gathers the loot. Retail has no master looter; "loot master" above means the same person.

### Group loot and the collector

- The collector rolls on every tradeable drop: Need if allowed, else Transmog, else Greed. Everyone else's addon passes on Blizzard's roll popup and hides it. This is built in, not a setting. Like RCLC's `GroupLoot.lua`, legendaries and untradeable items (toys, hearthstones) are left for everyone to roll on.
- Passing on Blizzard's roll is not passing in the council. Raiders still answer every item in the loot window.
- Who collects is a team setting: "The group leader" or "This person, whenever they're in the raid". If that person is missing, or their addon can't join, the group leader collects. Changed in Settings only.
- Raiders only pass to a collector in their own guild (like RCLC's guild group check).
- BoEs drop from trash and skip Blizzard's rolls. The addon reminds the looter to file the BoE found form on Raid Hub first, then deposit the item in the guild bank. This is WGA's way, built in; a team setting can come when other guilds use the addon.

### Settings

- Loot council settings belong to the team and are kept on Raid Hub. Sync carries them to every officer, both ways, and the newest change wins. They can be changed in game or on the site.
- Sync runs all the time. The wait is WoW: it saves addon data only on logout or `/reload`, and loads new data only at login or `/reload`. Never word it as "the next time Sync runs".
- The loot council page has three tabs:
  - **Council:** guild ranks plus people added by name (typed, or picked from the group or the guild list), the voting switches, and the enchanter list.
  - **Sessions and loot:** when to use the loot council, time to answer (0:30 to 5:00), what happens when time runs out, the session, chat and trade switches, random rolls, and who collects.
  - **Answer buttons:** a button set per item type (all gear, tier armor, pets and mounts, cosmetics, more can be added). Each button has a color, "needs a note", and what it counts as.
- When to use: a popup when the leader joins or forms a raid group or enters a raid, or always on when I lead, or off.
- Per raider, not per team: "Gear you can't use" is Pass, Pass unless it's a new appearance, or Never. Tier tokens for another class always pass. Mounts, pets and toys never pass.
- Window and sounds, and Data and Sync, are per computer.

### Ready checks, versions and old data

- No messages when people join the group or zone in. Checks ride the leader's Blizzard ready checks: one hello, one reply each.
- Raid setup opens once, at the first ready check after the loot council is on, and only if someone can't join. Later ready checks give a chat line per new problem. Late joiners show as "No addon found" in the council window.
- An older version is a problem only if what changed matters: "Too old to join" when the messages changed, "Older, still works" when it only lacks a newer feature.
- The hello carries each addon's Raid Hub data time. The council uses the newest copy: that addon sends the ranks for the items in the session, so the whole council sees the same ranks, with a line naming whose addon they came from. Anyone whose data is older than a raid member's gets a chat line to `/reload`.
- Version notices come from the same hellos, once per login.

### Loot window (raiders)

- An answer locks once it is sent.
- Notes are an icon button. An answer can need a note (Offspec by default); the loot window says so, and the answer can't be sent without one.
- Running out of time gives its own status, "Didn't answer in time", not Pass. The council can still award to them. A setting can keep waiting instead.
- While the game blocks addon messages (a boss fight), the answer shows "Waiting to send" and the time to answer pauses for everyone.
- After a reload or a disconnect the loot window comes back with what is left.

### Council window

- Award menu: to the raider, for disenchant (to an enchanter in the raid; counts as nobody's loot), to the guild bank (the collector keeps it and deposits it), or for free (goes to the raider but does not count toward their loot or priority). Also: change a raider's answer (shown as "Changed by" that officer), ask a raider again, and undo the last award.
- Recent loot on hover: the last 30 days, same slot marked, bonus rolls included.
- Rolls: "Roll for everyone" has the addon roll 1 to 100 for each raider (the RCLC way); "Ask raiders to roll" has them roll in game. A setting adds random rolls when a session starts.
- Votes: everyone watching sees counts. Names show on hover to the council only, if Settings allow.
- A "Your answers" tab lets council members answer for their own characters without leaving the window.
- Watch mode (a setting) lets the whole raid see the council window without voting. Priority and sims stay hidden except the raider's own row. Raiders only ever see their own priority rank.
- Awards can be posted in raid chat (a setting).

### Sessions

- When a boss dies, the session window opens by itself for the collector: tick what goes up, hold items for later, add items from bags, then start now or let it start by itself. `/rh session` opens it again if it was closed.
- A new raid leader gets a popup to keep the loot council on. The collector setting stays as set, and an open session carries on.
- If the collector goes offline, the open session keeps going and the items in their bags wait for them. The raid leader picks who collects from the next boss; if nobody picks, the leader does.

### Trades

- Trades are paused until a boss's items are all awarded. The collector and the raider both see why.
- Awarded items go into the trade window by themselves when either side opens a trade, up to 6 at a time.
- An item counts as traded only when the game says the trade finished, the item has left the collector's bags, and the winner's addon sees it arrive.
- If a trade is cancelled or closed, chat says the item is still in your bags. Reminders come at 30 and 10 minutes left on the 2-hour trade timer. Leaving the group or logging out with items still owed asks first. The winner sees "Owed to you" on the loot window and hub until the item lands.
- Named problems, each with a fix: looted by the winner (no trade needed), a different copy traded (item level or bonuses), traded to the wrong character.
- History keeps who awarded it and when, council votes (N of M), answer changes, the note and the trade time. Export as CSV or JSON. Raid Hub already gets every award through Sync.

### Slash commands and test runs

- The shipped command is `/rh` (also `/raidhub`). The dev addon keeps `/wgad` until the merge.
- Everyone: `/rh`, `/rh loot`, `/rh history`, `/rh settings`, `/rh version`. Council: `/rh council`. Collector and raid leader: `/rh start`, `/rh stop`, `/rh add`, `/rh session`, `/rh trade`, `/rh setup`.
- `/rh add [item]` takes a shift-clicked link from bags or the Adventure Guide. `/rh add bags` adds everything in bags that can still be traded. `/rh add Name [item]` adds an item someone else has.
- `/rh test [number]` opens a test run with starter items from the current season's raid (a tier token, a weapon, a trinket, a ring, armor), so it never starts empty, plus about 10 pretend raiders with answers, notes and priority. `/rh test group` runs it for the leader's group, marked Test. `/rh test end` ends it. Test awards never reach history, Raid Hub, raid chat or the trade window.

### Minimap

- A minimap button, also listed in the game's addon menu. Its tooltip shows whether the loot council is on, who collects, and items owed to you.

## Open questions

None blocking. Detail questions (response button set, leader-side tools) are settled in S2.
