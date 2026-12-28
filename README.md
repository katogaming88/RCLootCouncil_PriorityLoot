# RCLootCouncil – PriorityLoot

[![CI](https://github.com/katogaming88/RCLootCouncil_PriorityLoot/actions/workflows/ci.yml/badge.svg)](https://github.com/katogaming88/RCLootCouncil_PriorityLoot/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

A World of Warcraft addon (patch **12.1.5 – Midnight**) that integrates with [RCLootCouncil](https://www.curseforge.com/wow/addons/rclootcouncil) to surface BiS priority data directly inside the voting frame and raider loot popup.

---

## Features

- **Our own voting window**: opens in place of RCLootCouncil's voting frame by default, styled to match WGA Raid Hub. Each candidate's response, priority rank, sim gain (with their other specs' sims small and grey under it, for information only), item level, equipped gear, roll and votes are in one list, with the full priority order docked beside it. Vote, Unvote, Award and the right-click menu all go through RCLootCouncil exactly as its own frame does, so the loot master's hidden-votes, anonymous, self-vote and multi-vote settings still apply. The window can be resized and remembers its size and position. `/rcpl window alongside` shows both windows; `/rcpl window off` keeps RCLootCouncil's only. If the window errors, or RCLootCouncil is a version it hasn't been tested with, RCLootCouncil's own frame opens instead and chat says why.
- **Officer voting frame** — adds a sortable *Priority* column showing each candidate's BiS rank (1st / 2nd / 3rd) for the dropped item and a *Sim* column with their sim gain at its difficulty, plus a side panel showing the *full* saved priority order (every ranked player, both Heroic and Mythic) for whichever item is currently selected — not just the candidates who happened to roll on it.
- **Raider loot frame** — each item card gets a short line such as `Priority: 3rd 1.76%`: your priority on it and your sim gain (from the Raid Hub Sync app, or synced from the raid leader). **Wishes in this slot** opens beside the first card with more to show and follows the card under your mouse (its X closes it until the next loot): every item you want there, numbered best first, with your other specs' sims in grey under your roster spec's, then the items you marked Sidegrade, unnumbered, to compare. Places 1st-5th show the exact position; beyond that it just says "On wishlist" instead, so a low rank doesn't discourage someone from clicking Upgrade/OS/M+ at all (a raider who never clicks reads to the loot council as "doesn't want it right now," which can hide them from a deliberate priority override).
- **Priority order** -- `/rcpl prio` opens the Priority order page of the Raid Hub window: items down the left (search by item, or by raider for the council), the chosen item's Heroic and Mythic order on the right, and a tab per saved team. The master looter and current loot council see every raider's place; everyone else sees only their own, unless the council turns on **Raiders see the whole order** for that team on the Settings page, which reaches raiders with the leader's sync. The raid's team is marked RAID TEAM; the leader (or anyone ungrouped) can pick another with **Use <team> for this raid** on its tab or the **Raid team** menu in the window header, and the choice is sent to the group.
- **Offline-first** — data is imported once per week by an officer via a single in-game paste; no external server, desktop client, or API key required.
- **Raid/party sync** — importing broadcasts the data to the raid or party right away, so every other officer's voting frame and every raider's loot frame picks it up without each person separately running `/rcpl import`. A client that reloads or joins mid-raid also gets automatically resynced shortly after the roster changes. `/rcpl broadcast` and `/rcpl sync` cover it manually if needed; `/rcpl status` shows who's actually in sync and can force-push straight to anyone who isn't. **Only the current raid/party leader can import while grouped** — `/rcpl import` refuses outright for anyone else, naming the leader and (if the leader already has data) when they imported it, rather than letting a non-leader end up with priority data nobody else in the raid will ever see. Importing while ungrouped (the normal pre-raid workflow) is unaffected, since there's no leader to defer to yet. A client that ends up with no priority data at all (e.g. one running an older version that missed all of this) gets a proactive chat warning a few seconds after joining a group, instead of silently sitting on an empty side panel/loot overlay all raid.
- **Guild version broadcast** — on login the addon quietly announces its version to the guild. Officers running an older version receive a one-time chat warning naming the sender and their version so the guild stays in sync without manual coordination.
- **Optional for raiders** — raiders who do not install the addon see the default RCLootCouncil UI with no changes. Raiders who do install it never need to run `/rcpl import` themselves -- they just need to be in the raid/party when an officer imports (or shortly after joining).

---

## Requirements

| Dependency | Notes |
|---|---|
| [RCLootCouncil](https://www.curseforge.com/wow/addons/rclootcouncil) | Required for the loot features. Optional dependency: without it, the rest of the addon still loads. |
| WoW patch 12.0.7+ | Interface version `120007`. |
| WGA Raid Hub officer dashboard | **Required for officers.** The Priority tab's **Generate** button produces the Base64 import string live from the guild's roster/BiS/priority data. Raiders who never run `/rcpl import` do not need access to it. |

---

## Installation

1. Download or clone this folder into your addons directory:
   ```
   World of Warcraft/_retail_/Interface/AddOns/RCLootCouncil_PriorityLoot/
   ```
2. Ensure RCLootCouncil is also installed.
3. Launch the game — the addon loads automatically.

---

## Weekly Officer Workflow

1. Open the WGA Raid Hub officer dashboard's Priority tab and click **Generate** (or **Regenerate**) — this produces a **Base64-encoded JSON string** matching the format below, computed live, no manual spreadsheet step required.
2. In-game, type `/rcpl import`. **If you're already grouped, you must be the raid/party leader** -- anyone else gets refused outright (the window names the current leader, and when they last imported if they already have). Importing before the raid forms (not grouped yet) always works, since there's no leader to defer to.
3. Paste the export string into the text box and click **Confirm**. It replaces the item lists stored for the difficulty it carries (Heroic or Mythic), so items no longer in the export go away; the other difficulty's lists stay. Both exports carry everyone's BiS picks, so either one replaces them all: a raider with none in the export loses their old ones.
4. The addon prints a confirmation with the number of players and priority items imported, then prompts to reload your UI. Reload when it asks -- SavedVariables only get written to disk on reload/logout, so the import isn't safely saved until then. Data persists via SavedVariables until the next import or a manual reset.
5. The import also broadcasts the data to your current raid/party immediately, so other officers and raiders in the group pick it up without importing themselves. If you imported before the raid formed, pass yourself raid lead once it does (or have the leader run `/rcpl sync` once grouped, or re-run `/rcpl broadcast` yourself after becoming leader) so the broadcast actually goes out. If someone missed it (e.g. joined afterward), have them run `/rcpl sync` once they're in the group.

---

## Slash Commands

| Command | Description |
|---|---|
| `/rcpl import` | Open the Priority data page with the paste box ready. |
| `/rcpl prio` | Open the Priority order page of the Raid Hub window. Every raider's place for the master looter/loot council (and for raiders when the council turned on "Raiders see the whole order"); otherwise only your own. |
| `/rcpl broadcast` | (Re-)send your currently-stored priority data to the raid/party. Happens automatically after an import; use this to manually resend (e.g. to a raid that's since grown). |
| `/rcpl sync` | Ask the raid/party to (re-)send their priority data to you. Useful if you joined/reloaded after the automatic roster-change resync window already passed. |
| `/rcpl status` | Open the Priority data page: who in the group has the same data as you, and a "Send to <name>" button for anyone with an older copy (only lands if you're the raid/party leader, same rule as `/rcpl broadcast`). |
| `/rcpl reset` | Clear the priority data of the team shown. `/rcpl reset all` clears every team's. |
| `/rcpl version` | Open the Addon versions page -- shows your own version immediately; "Check the group" and "Check the guild" trigger the actual poll (never an automatic one, matching base RCLootCouncil's own version checker). Aliases: `ver`, `v`. |
| `/rcpl version guild` | Same page, but also fires the guild poll immediately -- a shortcut for chat-only workflows. |
| `/rcpl window <mode>` | Which voting window opens: `replace` (ours only, the default), `alongside` (both) or `off` (RCLootCouncil's only). With no mode, says the current one. Also on the Settings page of the Raid Hub window. |
| `/rcpl debug` | Toggle debug logging on or off. Persisted across sessions in `RCPL_DB.debug`. Accepts `on`, `off`, `1`, `0`. |
| `/rcpl log` | Open the Log page of the Raid Hub window. Subcommands: `dump` (prints to chat), `clear` (empties the buffer). |
| `/rcpl` | Open (or close) the Raid Hub window, also from the minimap button. A side menu holds Priority order, Priority data (Import, Send to everyone, Ask the group for theirs, who has the same data), Season awards, Addon versions, Settings (voting window, minimap button, debug logging, clearing saved data) and Log. Import is only enabled for council/ML, the current raid/party leader, or anyone ungrouped -- the same people the import itself lets through. |

### Logging

Every comm and lifecycle event passes through `Modules/log.lua`, which keeps the last 500 entries in an in-memory ring buffer. The buffer resets on `/reload`. By default only `info`, `warn`, and `error` entries print to chat; turning on `/rcpl debug` mirrors `debug` entries to chat as well so you can watch the version-check broadcast and the per-sender response flow in real time. Even with debug off, `/rcpl log` still shows the full recorded history, so you can flip debug mode on after a problem has already happened and replay what was captured.

---

## Data Format

The import string is a **Base64-encoded JSON** blob. When decoded, the expected structure is:

```json
{
  "team": { "id": 1, "name": "Phoenix" },
  "priority": {
    "12345": {
      "H": ["Playername-Realm", "Playername2-Realm", "Playername3-Realm"],
      "H_status": { "Playername-Realm": "bis" },
      "H_sidegrade": ["Playername4-Realm"],
      "M": ["Playername2-Realm", "Playername-Realm"]
    }
  },
  "players": {
    "Playername-Realm": {
      "helm":      { "bis": [111, 222, 333] },
      "neck":      { "bis": [111, 222, 333] },
      "shoulders": { "bis": [111, 222, 333] },
      "chest":     { "bis": [111, 222, 333] },
      "gloves":    { "bis": [111, 222, 333] },
      "legs":      { "bis": [111, 222, 333] },
      "ring1":     { "bis": [111, 222, 333] },
      "ring2":     { "bis": [111, 222, 333] },
      "trinket1":  { "bis": [111, 222, 333] },
      "trinket2":  { "bis": [111, 222, 333] },
      "mh2h":      { "bis": [111, 222, 333] },
      "oh":        { "bis": [111, 222, 333] }
    }
  }
}
```

**`priority`** (optional) — item-centric lookup. Keyed by item ID string; value is a per-track object with `H` (Heroic) and/or `M` (Mythic) keys, each an ordered array of `Name-Realm` strings. Heroic and Mythic share the same item ID in this game (the track only changes item level, not the ID), so a single flat list can't tell them apart — the addon resolves the track per lookup, in order: (1) `instanceDifficultyID`, a dedicated field in the dropped item's own item link (set by the server the instant a real loot drop is generated) — correct for every genuine award with no per-tier maintenance, but unset on synthetic links such as `/rc test`'s Encounter Journal previews; (2) the item's own live item level (`C_Item.GetDetailedItemLevelInfo`, compared against this tier's known Heroic/Mythic ilvl values), which does survive `/rc test` since ilvl scaling rides on bonus IDs rather than `instanceDifficultyID`; (3) the live raid's difficulty via `GetInstanceInfo()`, if the item level isn't cached yet. When a `priority` entry exists for the dropped item it takes precedence over the player's `players` BiS list. Players absent from the relevant track's list display as **N/A**; if none of the three signals can resolve a track, the column shows an "unknown raid difficulty" message instead of guessing.

Beside each track's list, two optional keys. `H_status` / `M_status` maps a ranked `Name-Realm` to its wishlist mark (`bis` or `ok`), shown as a tag after the name in the loot council's priority panel. `H_sidegrade` / `M_sidegrade` is an array of `Name-Realm` strings for raiders who marked the item Sidegrade and are not ranked (WGA Raid Hub ranks only BiS picks); the panel lists them under the ranked order, a `Sidegrade:` line and then one raider per line, greyed out when they are not in the group. An item with only Sidegrade raiders has an empty ranked array. An export without these keys shows no tag and no line.

**`system`** (optional): `"wishlist"` when the team is on WGA Raid Hub's Wishlist loot system, where nobody is ranked. Each track's ranked array is then empty, `H_status` / `M_status` holds every raider's mark (`bis` or `ok`), and `H_received` / `M_received` names the ones who already have the item. The Priority column shows BiS, Sidegrade or Not on wishlist, sorted in that order, or Awarded; the side panel and the Priority order page list who marked the item. When a team's import changes system, its old lists are cleared. Without the key, an item with `H_received` or `M_received` says the same, so the raid leader's sync needs no flag. The export's `notes` (raiders' wishlist notes, for officers) are not stored or sent to the group.

**`team`** (optional): which team the export is for. Each team's data is kept apart, by `id`, so importing a second team never mixes into the first, and the name is shown on the Priority order page (one tab per team), `/rcpl status` and the import message. Up to 3 teams are kept; a fourth drops the one used least recently. The group's priority sync carries the team too, and the team shown follows the group leader's data. An export without it is saved as "Unknown team". A synced order is kept only by raiders on that team (their `Name-Realm` is in `players` or in an item's lists) and by the loot council and master looter; a one-night fill-in ignores it, keeps their own data, and is told once in chat.

**`statusLabels`** (optional): the team's own names for each wishlist mark, such as `{ "bis": "BiS", "ok": "Sidegrade" }`, used for the tags and the Sidegrade line. Without it the addon uses those defaults.

**`players`** (required) — each raider's BiS picks. Never shown as a priority rank; only `priority` ranks anyone. Keyed by `Name-Realm`; each slot holds a `bis` array of item IDs ordered by priority (index 1 = highest).

**Player keys** must match the `Name-Realm` format RCLootCouncil uses internally.  
**Item IDs** are integers — the same IDs returned by `GetItemInfo()`.

### Slot keys

| Key(s) | Covers |
|---|---|
| `helm` | Head |
| `neck` | Neck |
| `shoulders` | Shoulders |
| `cloak` | Back |
| `chest` | Chest / Robe |
| `bracers` | Wrist |
| `gloves` | Hands |
| `belt` | Waist |
| `legs` | Legs |
| `boots` | Feet |
| `ring1`, `ring2` | Finger (both slots checked) |
| `trinket1`, `trinket2` | Trinket (both slots checked) |
| `mh2h` | Main-hand, Two-handed, Weapon |
| `oh` | Off-hand |

---

## File Structure

```
RCLootCouncil_PriorityLoot/
├── RCLootCouncil_PriorityLoot.toc    metadata, load order, saved variables
├── Core.lua                          addon init, slash commands, comm hooks
├── Data/
│   └── db.lua                        SavedVariable read/write, priority lookup
├── Modules/
│   ├── log.lua                       centralised logger, ring buffer, /rcpl log
│   ├── voteWindow.lua                our own voting window (replaces RCLootCouncil's by default)
│   ├── votingFrame.lua               voting frame column injection
│   ├── lootFrame.lua                 raider loot frame overlay
│   ├── importFrame.lua               pasted export string import, Base64 decoder
│   ├── dataPage.lua                  Priority data page of the Raid Hub window (import, send, who has the same data)
│   ├── awardsPage.lua                Season awards page of the Raid Hub window (/rcpl awards)
│   ├── versionsPage.lua              Addon versions page of the Raid Hub window (/rcpl version)
│   ├── prioSync.lua                  raid/party broadcast of imported data
│   └── prioPage.lua                  Priority order page of the Raid Hub window (/rcpl prio)
├── Libs/
│   └── LibJSON.lua                   bundled pure-Lua JSON decoder
└── spec/
    ├── wow_mocks.lua                 WoW API stubs for unit tests
    ├── data_db_spec.lua              priority lookup and slot resolution specs
    ├── import_save_spec.lua          import parsing and save specs
    └── log_spec.lua                  logger level gating and ring buffer specs
```

The export string is generated by WGA Raid Hub's `build_rclc_export()` Supabase function, wired to the officer dashboard's Priority tab; neither lives in this addon's repo.

---

## Colour Reference

| Value | Colour |
|---|---|
| 1st BiS | Green `#00FF00` |
| 2nd BiS | Yellow `#FFFF00` |
| 3rd BiS | Orange `#FF8000` |
| 4th or lower | White `#FFFFFF` |
| Sim gain / loss | Green `#33FF33` / Red `#FF5555` |
| Out-of-date sim | Orange `#FF9933`, with "old" |
| Not on list / no data | Grey `#999999` |

---

## SavedVariables

Data is stored in `RCPL_DB` (declared in `.toc`). WoW persists this table automatically between sessions per account. Each team's priority data is kept apart (up to 3 teams); `/rcpl reset` clears the team shown and `/rcpl reset all` clears them all. To wipe everything else, delete the entry from your `WTF/` saved variables file.

---

## Versioning

`MAJOR.MINOR.PATCH`

| Segment | Bumped when… |
|---|---|
| `MAJOR` | WoW expansion launch · new or removed dependency · priority data source type change · major UI overhaul · first stable release |
| `MINOR` | Column added to a new RCLootCouncil frame · new priority tier/category system · new standalone UI surface (options panel, minimap button, etc.) |
| `PATCH` | Bug fixes · `.toc` interface version bumps · UX polish |

Priority data is imported by officers — changes to player priority entries do not affect the version number.

---

## Development

For the full per-platform setup (Lua 5.1, LuaRocks, `luacheck`, `busted` on Linux, macOS, and Windows + MSYS2 / Git Bash) see [`docs/SETUP.md`](docs/SETUP.md). Once installed:

```bash
luacheck .                  # lint
bash scripts/run_tests.sh   # specs covering db, import, and logging
```

Both should exit 0 before you push. CI runs the same commands on every push and PR via `.github/workflows/ci.yml`.

### Roadmap

See [`docs/ROADMAP.md`](docs/ROADMAP.md) for the phased improvement plan, branching strategy, and commit/version conventions.

### Contributing

See [`CONTRIBUTING.md`](CONTRIBUTING.md) for the full setup, branch and commit conventions, PR checklist, and style notes. Bug reports and feature requests use the templates under `.github/ISSUE_TEMPLATE/`.

---

## License

MIT
