-- Data\db.lua
-- All SavedVariable read/write logic for RCLootCouncil_PriorityLoot.

-- Modules/log.lua loads before this file (see .toc), so RCPL_Log is always
-- available by the time any function below executes. Capture as a local for
-- speed; fall back to no-ops if the global is ever missing, matching
-- Core.lua's own fallback pattern.
local Log = RCPL_Log or {
    debug = function() end, info = function() end,
    warn = function() end, error = function() end,
}

local COLOR_GREEN  = { r = 0.0, g = 1.0, b = 0.0 }
local COLOR_YELLOW = { r = 1.0, g = 1.0, b = 0.0 }
local COLOR_ORANGE = { r = 1.0, g = 0.5, b = 0.0 }
local COLOR_GREY   = { r = 0.6, g = 0.6, b = 0.6 }
local COLOR_WHITE  = { r = 1.0, g = 1.0, b = 1.0 }

local function OrdinalLabel(n)
    if     n == 1 then return "1st"
    elseif n == 2 then return "2nd"
    elseif n == 3 then return "3rd"
    else               return n .. "th"
    end
end

local function RankColor(rank)
    if     rank == 1 then return COLOR_GREEN
    elseif rank == 2 then return COLOR_YELLOW
    elseif rank == 3 then return COLOR_ORANGE
    -- Below 3rd, plain white: no rank color, but not grey, which read as
    -- disabled (Kat, 2026-12-24).
    else                   return COLOR_WHITE
    end
end

-- Public wrapper so other modules (Modules/prioPreviewFrame.lua) can reuse
-- the exact same rank -> color scheme the voting/loot frame overlay uses,
-- instead of maintaining a second copy that can drift out of sync (#27).
function RCPL_Data_RankColor(rank)
    return RankColor(rank)
end

local TRACK_LABEL = { H = "Heroic", M = "Mythic" }

-- Public so callers (Modules/lootFrame.lua, Modules/prioPreviewFrame.lua) can
-- turn the "H"/"M" RCPL_Data_GetPlayerPriority now returns as its third
-- value into the same human-readable label everywhere, one source of truth.
function RCPL_Data_TrackLabel(track)
    return TRACK_LABEL[track]
end

local TRACK_LABEL_SHORT = { H = "HERO", M = "MYTH" }

-- Condensed, all-caps variant of the above for space-constrained UI --
-- currently just the raider loot frame overlay (Modules/lootFrame.lua),
-- which is already competing with Upgrade/Catalyst/OS+M+/Pass for room on
-- one row. Kept as its own public function rather than a caller-side
-- abbreviation so every space-constrained caller stays on the same short
-- form (same "one source of truth" reasoning as the full-word version).
function RCPL_Data_TrackLabelShort(track)
    return TRACK_LABEL_SHORT[track]
end

-- WGA Raid Hub's rclc export (build_rclc_export, #760) attaches each ranked
-- player's wishlist status via "<track>_status" sibling keys alongside the
-- existing H/M ranked-name arrays (e.g. priority[itemID].H_status =
-- {["Name-Realm"] = "bis"}) -- only bis/good/ok ever appear there (catalyst
-- and pass aren't "wants this" wishlist tiers). Sparse: a ranked player with
-- no backing item_preferences row (e.g. a fallback-ranked player from
-- tier-token matching) simply has no entry, by design -- not every rank has
-- a wishlist tier to report.
--
-- The export also attaches a top-level statusLabels object (RCPL_DB.statusLabels
-- below) with each team's *actual* configured tier names -- WGA Raid Hub's
-- Wishlist Tier Labels are officer-editable per team, so a hardcoded "Good"/
-- "OK" here would already be wrong for a team that renamed them (confirmed
-- live: one team uses "2nd Choice"/"Sidegrade" instead). These site defaults
-- are only a fallback for a client that imported an export from before
-- #760 shipped statusLabels at all.
local WISHLIST_STATUS_LABEL_DEFAULT = { bis = "BiS", good = "2nd Choice", ok = "Sidegrade" }

-- Public so Modules/votingPriorityPanel.lua (the only caller -- this is
-- loot-council-only by product decision, never shown on the raider-facing
-- loot roll frame) can turn a raw export status into the same label
-- everywhere, and so a client on an addon version older than #760 (whose
-- export has no "<track>_status" key at all) degrades to nil/no tag rather
-- than erroring.
local function StatusLabel(status)
    local labels = type(RCPL_DB) == "table" and RCPL_DB.statusLabels
    if type(labels) == "table" and labels[status] then
        return labels[status]
    end
    return WISHLIST_STATUS_LABEL_DEFAULT[status]
end

function RCPL_Data_WishlistStatusLabel(itemPriority, track, playerName)
    if type(itemPriority) ~= "table" or type(track) ~= "string" or type(playerName) ~= "string" then
        return nil
    end
    local statuses = itemPriority[track .. "_status"]
    if type(statuses) ~= "table" then return nil end
    local status = statuses[playerName]
    if not status then return nil end
    return StatusLabel(status)
end

-- WGA Raid Hub ranks only BiS picks (WGA-Raid-Hub#1553), so a raider who
-- marked the item Sidegrade gets no rank. The export lists them, unranked,
-- under "<track>_sidegrade" (e.g. priority[itemID].H_sidegrade =
-- {"Name-Realm", ...}). Returns the team's label for Sidegrade and the names,
-- or nil when there are none -- including an export from before the key
-- existed.
function RCPL_Data_Sidegrade(itemPriority, track)
    if type(itemPriority) ~= "table" or type(track) ~= "string" then return nil end
    local names = itemPriority[track .. "_sidegrade"]
    if type(names) ~= "table" or #names == 0 then return nil end
    return StatusLabel("ok"), names
end

-- A team on WGA Raid Hub's Wishlist loot system (#79) ranks nobody: its export
-- says system = "wishlist", each item's ranked arrays are empty, and
-- "<track>_status" holds every raider's mark ("bis" or "ok"). Someone who
-- already has the item keeps their mark and is also in "<track>_received".
-- entry is a saved team; without it, the team shown.
function RCPL_Data_IsWishlist(entry)
    entry = entry or RCPL_DB
    return type(entry) == "table" and entry.system == "wishlist"
end

local MARK_ORDER = { bis = 1, ok = 2 }

-- Everyone who marked an item at a track, BiS first, then by name:
-- { name, label, order, has }. has = they already have it. label is the shown
-- team's name for the mark, or that of the saved team given.
function RCPL_Data_Marks(itemPriority, track, entry)
    local marks = {}
    local statuses = type(itemPriority) == "table" and itemPriority[track .. "_status"]
    if type(statuses) ~= "table" then return marks end
    local has = {}
    local received = itemPriority[track .. "_received"]
    for _, name in ipairs(type(received) == "table" and received or {}) do has[name] = true end
    local labels = type(entry) == "table" and type(entry.statusLabels) == "table" and entry.statusLabels or {}
    for name, status in pairs(statuses) do
        if MARK_ORDER[status] then
            marks[#marks + 1] = { name = name, label = labels[status] or StatusLabel(status),
                order = MARK_ORDER[status], has = has[name] == true }
        end
    end
    table.sort(marks, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.name < b.name
    end)
    return marks
end

-- Whether these item lists came from a Wishlist team's export: only that one
-- says who already has each item. Read off the lists, so the leader's sync and
-- data saved by an older version need no flag of their own.
local function HasMarks(priority)
    for _, item in pairs(type(priority) == "table" and priority or {}) do
        if type(item) == "table" and (item.H_received or item.M_received) then return true end
    end
    return false
end

-- A name with the game's spelling differences removed: see SyncIsForMe.
local function NameKey(name)
    return (name:gsub("[%s'%-]", ""):lower())
end

-- Each team's priority data is kept apart (#99). WGA Raid Hub's export names
-- its team ({ id, name }), and RCPL_DB.teams[<id>] holds that team's data:
--   { name, lastUsed, players, priority, awarded, awardedTrack, statusLabels,
--     importedAt, importedAtEpoch, importSource, system }
-- RCPL_DB.team is the key of the team shown, and the same fields at the top of
-- RCPL_DB are a working copy of that team's, so every reader (loot frame,
-- voting panel, /rcpl prio, sync) keeps reading RCPL_DB.players and the rest.
-- Keyed by id, not name, so a renamed team stays one set. An export with no
-- team (an older site) and data saved before this change go under "unknown".
local UNKNOWN_TEAM = "unknown"
local UNKNOWN_TEAM_NAME = "Unknown team"
local MAX_TEAMS = 3  -- Kat, 2026-12-22: a fourth drops the least recently used
local TEAM_FIELDS = {
    "players", "priority", "awarded", "awardedTrack", "statusLabels",
    "importedAt", "importedAtEpoch", "importSource", "showAll", "sims", "system",
}
local TEAM_TABLES = { players = true, priority = true, awarded = true, awardedTrack = true }

function RCPL_Data_TeamKey(team)
    if type(team) == "table" and (type(team.id) == "number" or type(team.id) == "string") then
        return tostring(team.id)
    end
    return UNKNOWN_TEAM
end

-- The saved teams. Data saved before #99 has no RCPL_DB.teams: what it has at
-- the top becomes the "Unknown team" entry, shown.
local function Teams()
    if type(RCPL_DB) ~= "table" then RCPL_DB = {} end
    if type(RCPL_DB.teams) ~= "table" then
        RCPL_DB.teams = {}
        RCPL_DB.team = nil
        local legacy = false
        for _, field in ipairs(TEAM_FIELDS) do
            local v = RCPL_DB[field]
            if v ~= nil and not (type(v) == "table" and next(v) == nil) then legacy = true end
        end
        if legacy then
            local entry = { name = UNKNOWN_TEAM_NAME, lastUsed = RCPL_DB.importedAtEpoch or 0 }
            for _, field in ipairs(TEAM_FIELDS) do entry[field] = RCPL_DB[field] end
            for field in pairs(TEAM_TABLES) do
                if type(entry[field]) ~= "table" then entry[field] = {} end
                RCPL_DB[field] = entry[field]
            end
            RCPL_DB.teams[UNKNOWN_TEAM] = entry
            RCPL_DB.team = UNKNOWN_TEAM
        end
    end
    return RCPL_DB.teams
end

-- Copies the working fields back into the shown team's saved entry.
local function StoreShown()
    local key = RCPL_DB and RCPL_DB.team
    local entry = key and Teams()[key]
    if not entry then return end
    for _, field in ipairs(TEAM_FIELDS) do entry[field] = RCPL_DB[field] end
end

-- Makes `key` the team shown, creating an empty entry for a new one. The
-- tables are shared, not copied, so a write through RCPL_DB.awarded lands in
-- the team's own table too.
local function Show(key, name)
    if type(RCPL_DB) == "table" and RCPL_DB.team ~= key then StoreShown() end
    local teams = Teams()
    local entry = teams[key]
    if not entry then
        entry = { name = name or (key == UNKNOWN_TEAM and UNKNOWN_TEAM_NAME) or ("Team " .. key) }
        teams[key] = entry
    end
    if name then entry.name = name end
    for field in pairs(TEAM_TABLES) do
        if type(entry[field]) ~= "table" then entry[field] = {} end
    end
    RCPL_DB.team = key
    for _, field in ipairs(TEAM_FIELDS) do RCPL_DB[field] = entry[field] end
    return entry
end

-- Keeps the MAX_TEAMS most recently used teams; the shown one always stays.
local function Prune()
    local teams = Teams()
    while true do
        local count, oldestKey, oldest = 0, nil, nil
        for key, entry in pairs(teams) do
            count = count + 1
            local used = entry.lastUsed or 0
            if key ~= RCPL_DB.team and (oldest == nil or used < oldest) then oldestKey, oldest = key, used end
        end
        if count <= MAX_TEAMS or not oldestKey then return end
        teams[oldestKey] = nil
    end
end

-- At load: shows the team last shown again, or the most recently used.
function RCPL_Data_InitTeams()
    local teams = Teams()
    -- Saved by a version from before #79, which did not keep the system.
    for _, entry in pairs(teams) do
        if entry.system == nil and HasMarks(entry.priority) then entry.system = "wishlist" end
    end
    local key = RCPL_DB.team
    if not (key and teams[key]) then
        key = nil
        for k, entry in pairs(teams) do
            if key == nil or (entry.lastUsed or 0) > (teams[key].lastUsed or 0) then key = k end
        end
    end
    if key then
        RCPL_DB.team = nil  -- nothing shown yet to store back
        Show(key)
    else
        RCPL_DB.team = nil
        for field in pairs(TEAM_TABLES) do RCPL_DB[field] = {} end
    end
end

-- Before the game writes SavedVariables: the working copy would save every
-- shown table twice, so it goes back into the team and is dropped.
function RCPL_Data_BeforeLogout()
    if type(RCPL_DB) ~= "table" then return end
    StoreShown()
    if RCPL_DB.team then
        for _, field in ipairs(TEAM_FIELDS) do RCPL_DB[field] = nil end
    end
end

-- Whether raiders see the whole order of the team shown (#111). Set by the
-- leader (on the loot council or master looter); nil when off. It travels
-- as its own sync message, never inside the priority data, so an older
-- client's copy of that data still matches.
function RCPL_Data_ShowAll()
    return type(RCPL_DB) == "table" and RCPL_DB.showAll == true
end

function RCPL_Data_SetShowAll(on)
    if type(RCPL_DB) ~= "table" or not RCPL_DB.team then return end
    RCPL_DB.showAll = on and true or nil
    StoreShown()
end

-- The same for a saved team by key, from the leader's sync. False when
-- that team is not saved here.
function RCPL_Data_SetTeamShowAll(key, on)
    if type(RCPL_DB) ~= "table" then return false end
    if key == RCPL_DB.team then
        RCPL_Data_SetShowAll(on)
        return true
    end
    local entry = type(key) == "string" and Teams()[key]
    if not entry then return false end
    entry.showAll = on and true or nil
    return true
end

-- The leader's sim gains for a saved team (#65); nil or false clears them.
function RCPL_Data_SetTeamSims(key, sims)
    local entry = type(key) == "string" and type(RCPL_DB) == "table" and Teams()[key]
    if not entry then return false end
    entry.sims = type(sims) == "table" and sims or nil
    if key == RCPL_DB.team then RCPL_DB.sims = entry.sims end
    return true
end

-- The leader's names for a saved team's marks (#79). Older leaders send none.
function RCPL_Data_SetTeamLabels(key, labels)
    local entry = type(key) == "string" and type(RCPL_DB) == "table" and Teams()[key]
    if not entry or type(labels) ~= "table" then return false end
    entry.statusLabels = labels
    if key == RCPL_DB.team then RCPL_DB.statusLabels = labels end
    return true
end

-- Shows a saved team's data: the group leader's team. The /rcpl prio tabs
-- never call this; they read a team's saved data without switching, so awards
-- and the loot frame stay on the raid's team (CodeRabbit on #107).
-- Returns false when there is no such team.
function RCPL_Data_ShowTeam(key)
    if type(key) ~= "string" or not Teams()[key] then return false end
    if RCPL_DB.team ~= key then Show(key) end
    return true
end

-- The shown team's key and name, or nil when nothing is saved.
function RCPL_Data_ShownTeam()
    local key = type(RCPL_DB) == "table" and RCPL_DB.team
    local entry = key and Teams()[key]
    if not entry then return nil end
    return key, entry.name
end

-- A saved team's data, or nil.
function RCPL_Data_Team(key)
    return type(key) == "string" and Teams()[key] or nil
end

-- Calls visit(name) for every raider with a sim gain, their other specs'
-- included, until it returns true. Returns whether it did.
local function AnySimName(sims, visit)
    for _, track in pairs(type(sims) == "table" and sims or {}) do
        for _, field in ipairs({ "gains", "otherSpecs" }) do
            local items = type(track) == "table" and track[field]
            for _, names in pairs(type(items) == "table" and items or {}) do
                for name, gain in pairs(type(names) == "table" and names or {}) do
                    if type(gain) == "table" then gain = select(2, next(gain)) end -- otherSpecs: by spec
                    if type(name) == "string" and type(gain) == "number" and visit(name) then return true end
                end
            end
        end
    end
    return false
end

-- Whether there is any sim gain at all: a team on Council can have nothing
-- else (#129).
function RCPL_Data_HasSims(sims)
    return AnySimName(sims, function() return true end)
end

-- What an import or a sync held, for its chat line.
function RCPL_Data_CountText(playerCount, priorityCount)
    if playerCount == 0 and priorityCount == 0 then return "sim gains only" end
    return string.format("%d player(s), %d priority item(s)", playerCount, priorityCount)
end

-- Calls visit(name) for every raider named in the item lists (ranks, marks,
-- Sidegrades, who has it), until it returns true. Returns whether it did.
local function AnyListName(priority, visit)
    for _, item in pairs(type(priority) == "table" and priority or {}) do
        for _, list in pairs(type(item) == "table" and item or {}) do
            for k, v in pairs(type(list) == "table" and list or {}) do
                local name = type(k) == "string" and k or v  -- marks are by name, the rest are lists
                if type(name) == "string" and visit(name) then return true end
            end
        end
    end
    return false
end

-- Whether a priority sync is for this player (#105): they are on that team
-- (their "Name-Realm" is a key in players, is in an item's lists (#135), or
-- has a sim gain), or they vote or award on it
-- (loot council or master looter). A one-night fill-in is neither, and keeps
-- what they had. Realm spelling can differ between the site and the game
-- ("Area 52" and "Area52", "Azjol-Nerub" and "AzjolNerub"), so spaces,
-- apostrophes, hyphens and case are ignored. A character name has no hyphen,
-- so this never joins two different characters.
function RCPL_Data_SyncIsForMe(payload, myName, onCouncil)
    if onCouncil then return true end
    if type(payload) ~= "table" or type(payload.players) ~= "table" or type(myName) ~= "string" then
        return false
    end
    if payload.players[myName] ~= nil then return true end
    local mine = NameKey(myName)
    for name in pairs(payload.players) do
        if type(name) == "string" and NameKey(name) == mine then return true end
    end
    local function IsMine(name) return NameKey(name) == mine end
    return AnyListName(payload.priority, IsMine) or AnySimName(payload.sims, IsMine)
end

-- Every saved team as { key, name }, by name.
function RCPL_Data_Teams()
    local list = {}
    for key, entry in pairs(Teams()) do list[#list + 1] = { key = key, name = entry.name or key } end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

-- When a team's data was last imported or synced, for the Sync app's "is this
-- newer" check, or nil.
function RCPL_Data_TeamImportedAt(team)
    local entry = Teams()[RCPL_Data_TeamKey(team)]
    return entry and entry.importedAtEpoch
end

-- `source` records where this data came from -- "local" for a string the
-- player pasted into the import frame themselves, "sync" for data applied
-- from another client's broadcast (Modules/prioSync.lua). Modules/prioSync.lua
-- checks this to avoid letting an automatic group sync silently overwrite
-- data the player deliberately imported on their own client (#1).
--
-- The web app's export string is split by track (Hero/Myth) as of #859 --
-- a combined export was large enough to stall the WoW client for several
-- seconds on paste. A "local" import is therefore often just one track's
-- half of the full dataset, so this MERGES into whatever's already stored
-- instead of wiping it -- importing Hero then Myth (either order, or
-- re-importing just one track later) accumulates into one complete
-- dataset rather than each import discarding the other's data. The track an
-- import carries is replaced whole, so items gone from the export go here too
-- (#133), and so are everyone's BiS picks, which both halves carry (#135).
-- `/rcpl reset` (RCPL_Data_ResetData) remains the explicit way to start fresh.
--
-- A "sync" payload (or a "bridge" one, from the Sync app's data addon, which
-- is the whole export) is different: Broadcast() (Modules/prioSync.lua) always
-- rebuilds it from the *sender's entire current* RCPL_DB.players/priority,
-- never a partial slice, so it's the sender's complete, authoritative
-- state -- applying it as a full replace (not a merge) is correct so a
-- receiving client doesn't keep its own stale leftover entries the sender
-- no longer has.
--
-- Returns the player and priority item counts, then true when it was saved:
-- an import with only sim gains is saved with both counts at 0 (#129).
function RCPL_Data_SaveImportedData(decoded, source)
    if type(decoded) ~= "table" or type(decoded.players) ~= "table" then
        print("|cFFFF4444[RCLootCouncil_PriorityLoot]|r Import failed: invalid data structure.")
        return 0, 0
    end

    if type(RCPL_DB) ~= "table" then RCPL_DB = {} end
    source = source or "local"

    -- Nothing usable: refused before any team is made or dropped (#99), so a
    -- rejected import never costs a saved team its data.
    local usable = RCPL_Data_HasSims(decoded.sims)
    for key, slots in pairs(decoded.players) do
        if type(key) == "string" and type(slots) == "table" then usable = true break end
    end
    if not usable and type(decoded.priority) == "table" then
        for _, trackData in pairs(decoded.priority) do
            if type(trackData) == "table" then usable = true break end
        end
    end
    if not usable then return 0, 0 end

    -- Into the export's own team (#99), which becomes the one shown. Its name
    -- is updated, so a renamed team shows its new name.
    local team = decoded.team
    local entry = Show(RCPL_Data_TeamKey(team), type(team) == "table" and type(team.name) == "string" and team.name or nil)

    if source == "sync" or source == "bridge" or type(RCPL_DB.players) ~= "table" or type(RCPL_DB.priority) ~= "table" then
        RCPL_DB.players      = {}
        RCPL_DB.priority     = {}
        RCPL_DB.awarded      = {}
        RCPL_DB.awardedTrack = {}
    end
    RCPL_DB.importSource = source

    -- Marks and ranks never mix (#79): a team that changed loot system starts
    -- its lists over, since the merge below would keep the old ones for every
    -- item the new export leaves out.
    local system = (decoded.system == "wishlist" or HasMarks(decoded.priority)) and "wishlist" or nil
    if RCPL_DB.system ~= system then
        RCPL_DB.priority = {}
        RCPL_DB.system = system
    end

    -- Sim gains (#65) come only in the Sync app's export, which is complete, so
    -- it also clears them. A paste or a group sync carries none and keeps what
    -- is here; a group sync gets its own message (Modules/prioSync.lua).
    if source == "bridge" or type(decoded.sims) == "table" then
        RCPL_DB.sims = type(decoded.sims) == "table" and decoded.sims or nil
    end

    -- Optional -- exports from before #760 shipped this have no
    -- statusLabels key at all, so leave whatever's currently stored alone
    -- (nil on a fresh client) rather than clobbering it with {} and losing
    -- RCPL_Data_WishlistStatusLabel's ability to fall back to its own
    -- hardcoded defaults.
    if type(decoded.statusLabels) == "table" then
        RCPL_DB.statusLabels = decoded.statusLabels
    end

    -- A player's BiS picks aren't track-specific: every export carries
    -- everyone's, whichever track it is for, and leaves out a raider with
    -- none. So a raider missing from a paste loses their old picks (#135), all
    -- of them when the paste has no picks at all. They stay listed, with no
    -- picks: the group sync reads this list for who is on the team, and
    -- without them would not reach the raider to clear their own copy.
    for playerKey in pairs(RCPL_DB.players) do RCPL_DB.players[playerKey] = {} end
    local playerCount = 0
    for playerKey, slots in pairs(decoded.players) do
        if type(playerKey) == "string" and type(slots) == "table" then
            RCPL_DB.players[playerKey] = slots
            playerCount = playerCount + 1
        end
    end

    -- Merges each item's track keys (H/H_status or M/M_status) into
    -- whatever's already stored for that item rather than replacing the
    -- whole entry -- a prior sync/import's other-track data for the same
    -- item survives. For a sync/first-time import RCPL_DB.priority was just
    -- wiped above, so "merging" onto an empty table is equivalent to a
    -- plain assignment there.
    local priorityCount = 0
    if type(decoded.priority) == "table" then
        -- An export lists only items someone is ranked on or marked, so an
        -- item nobody wants any more is just missing: drop everything stored
        -- for the track(s) this import carries first (#133).
        for _, track in ipairs({ "H", "M" }) do
            local carried = false
            for _, trackData in pairs(decoded.priority) do
                if type(trackData) == "table" and trackData[track] ~= nil then carried = true break end
            end
            if carried then
                for id, item in pairs(RCPL_DB.priority) do
                    item[track], item[track .. "_status"] = nil, nil
                    item[track .. "_received"], item[track .. "_sidegrade"] = nil, nil
                    if next(item) == nil then RCPL_DB.priority[id] = nil end
                end
            end
        end
        for itemIDStr, trackData in pairs(decoded.priority) do
            if type(trackData) == "table" then
                local existing = RCPL_DB.priority[itemIDStr]
                if type(existing) ~= "table" then existing = {} end
                for trackKey, trackValue in pairs(trackData) do
                    existing[trackKey] = trackValue
                end
                RCPL_DB.priority[itemIDStr] = existing
                priorityCount = priorityCount + 1
            end
        end
    end

    RCPL_DB.importedAt      = date("%Y-%m-%d %H:%M")
    RCPL_DB.importedAtEpoch = time()
    entry.lastUsed = RCPL_DB.importedAtEpoch
    StoreShown()
    Prune()
    return playerCount, priorityCount, true
end

-- Clears the team shown (Kat, 2026-12-22) and shows the most recently used
-- one left, if any. With all = true, clears every team. Returns the name of
-- the team cleared, or nil when it cleared all or there was nothing.
function RCPL_Data_ResetData(all)
    if type(RCPL_DB) ~= "table" then return nil end
    local teams = Teams()
    local _, name = RCPL_Data_ShownTeam()
    if all then
        RCPL_DB.teams = {}
        name = nil
    elseif RCPL_DB.team then
        teams[RCPL_DB.team] = nil
    end
    RCPL_DB.team = nil
    for _, field in ipairs(TEAM_FIELDS) do RCPL_DB[field] = nil end
    RCPL_Data_InitTeams()
    return name
end

-- Age thresholds for RCPL_Data_ImportAge()'s color -- purely a visual
-- "how long has this client been running on the same import" cue, not a
-- claim that the data is actually wrong. Nothing tells the client whether
-- the source priority list has changed since -- a week-old import can still
-- be perfectly current if nothing changed, and a five-minute-old one can
-- already be stale if the site changed right after. This just makes the age
-- visible instead of silently trusted, so a raider/officer can judge it
-- themselves (#raid report where a display bug was mistaken for stale data
-- before the real cause -- a recycled loot-frame widget -- was found).
local STALE_WARN_SECONDS  = 24 * 60 * 60  -- 1 day: yellow
local STALE_ALERT_SECONDS = 3  * 24 * 60 * 60  -- 3 days: red

-- Public so Modules/prioSync.lua's chat warning can key off the same "alert"
-- threshold this file uses for the preview window's color, instead of a
-- second copy of the number that could drift out of sync with it.
function RCPL_Data_StaleAlertSeconds()
    return STALE_ALERT_SECONDS
end

-- Returns (ageSeconds, color) for the currently loaded import, or (nil, nil)
-- when nothing has been imported yet (including data from before this
-- field existed -- importedAtEpoch is nil until the next import/sync).
-- entry is a saved team (the /rcpl prio tabs, #99); without it, the team shown.
function RCPL_Data_ImportAge(entry)
    entry = entry or RCPL_DB
    if type(entry) ~= "table" or type(entry.importedAtEpoch) ~= "number" then
        return nil, nil
    end
    local age = time() - entry.importedAtEpoch
    local color
    if age >= STALE_ALERT_SECONDS then
        color = COLOR_ORANGE
    elseif age >= STALE_WARN_SECONDS then
        color = COLOR_YELLOW
    else
        color = COLOR_GREEN
    end
    return age, color
end

-- track is the raid difficulty ("N"/"H"/"M") in effect *at the moment of the
-- award*, when the caller can determine it -- recorded up front because
-- re-deriving a track later from the stored link's item level breaks once
-- the item has been upgraded via crests: GetDetailedItemLevelInfo then
-- reports the item's current (upgraded) level, not the level it dropped at,
-- so a past Heroic award can start looking like Mythic (or ambiguous) months
-- later. Optional -- nil here just means "unknown", same as before this was
-- tracked at all.
function RCPL_Data_MarkAwarded(playerName, itemID, link, track)
    if type(RCPL_DB) ~= "table" then return end
    if not RCPL_DB.team then Show(UNKNOWN_TEAM) end
    if type(RCPL_DB.awarded) ~= "table" then RCPL_DB.awarded = {} end
    if not RCPL_DB.awarded[itemID] then RCPL_DB.awarded[itemID] = {} end
    RCPL_DB.awarded[itemID][playerName] = link or true

    if track then
        if type(RCPL_DB.awardedTrack) ~= "table" then RCPL_DB.awardedTrack = {} end
        if not RCPL_DB.awardedTrack[itemID] then RCPL_DB.awardedTrack[itemID] = {} end
        RCPL_DB.awardedTrack[itemID][playerName] = track
    end
    StoreShown()
end

function RCPL_Data_UnmarkAwarded(playerName, itemID)
    if type(RCPL_DB) ~= "table" or type(RCPL_DB.awarded) ~= "table" then return end
    if type(RCPL_DB.awarded[itemID]) ~= "table" then return end
    RCPL_DB.awarded[itemID][playerName] = nil
    if not next(RCPL_DB.awarded[itemID]) then
        RCPL_DB.awarded[itemID] = nil
    end

    if type(RCPL_DB.awardedTrack) == "table" and type(RCPL_DB.awardedTrack[itemID]) == "table" then
        RCPL_DB.awardedTrack[itemID][playerName] = nil
        if not next(RCPL_DB.awardedTrack[itemID]) then
            RCPL_DB.awardedTrack[itemID] = nil
        end
    end
end

-- Returns the name portion before the first "-Realm" suffix, if any.
local function BaseName(name)
    return (name:match("^([^%-]+)")) or name
end

-- `nonTradeables` is RCLootCouncil's own addon.nonTradeables list (Core.lua):
-- every {link, reason, owner} broadcast group-wide by OnBonusRoll/
-- OnTradeableStatusReceived since the last ENCOUNTER_END, which is when
-- RCLootCouncil wipes it. That reset is exactly the scope we want -- "has
-- this candidate already used their weekly Bonus Roll on the current boss" --
-- with no bookkeeping of our own needed. playerName may come with or without
-- a realm suffix on either side (comm senders and voting-frame candidate
-- names aren't guaranteed to agree), so both are compared via BaseName.
function RCPL_Data_HasBonusRolled(nonTradeables, playerName)
    if type(nonTradeables) ~= "table" or type(playerName) ~= "string" then
        return false
    end
    local baseName = BaseName(playerName)
    for _, entry in ipairs(nonTradeables) do
        if type(entry) == "table" and entry.reason == "bonus_roll" and type(entry.owner) == "string" then
            if entry.owner == playerName or BaseName(entry.owner) == baseName then
                return true
            end
        end
    end
    return false
end

-- Item IDs are shared between the Heroic and Mythic version of a given piece
-- (this game's item tracks scale ilvl, not the base item ID -- confirmed
-- from the WGA Raid Hub Supabase schema, which stores one wow_item_id per
-- conceptual item), so RCPL_DB.priority[itemID] holds one ranked list per
-- track ("H"/"M") rather than a single flat list.
--
-- Track detection, in priority order:
--   1. instanceDifficultyID off the item link itself (TrackFromItemLink) --
--      a dedicated field in every item string (position 11 of the
--      colon-separated "item:" string, distinct from bonusIDs), set by the
--      server the moment a real loot drop is generated. Correct for every
--      real award path (Start Session voting/loot frames) with zero
--      per-tier maintenance -- unlike ilvl, this field never changes
--      meaning across tiers. It is *not* set on synthetic links (e.g. /rc
--      test's Encounter Journal preview links were never itemized against a
--      real instance run), so it's only reliable for genuine drops.
--   2. The item's own live item level (TrackFromItemLevel) -- covers /rc
--      test, since ilvl scaling rides on bonus IDs, which Encounter
--      Journal's per-difficulty-tab preview links do carry correctly (unlike
--      instanceDifficultyID). Doesn't matter that this needs the ilvl ranges
--      below updated once per raid tier -- nothing is actually awarded from
--      a test session, so a stale value here is harmless. Ranges, not a
--      single exact value per track: item level climbs per boss within a
--      raid tier (an early boss's Heroic drop is a lower ilvl than a later
--      boss's Heroic drop), so there is no single "the Heroic ilvl" to
--      match against. Season 2 (per Kat, 2026-08-17): Heroic 305-321,
--      Mythic 318-344 -- these overlap (318-321 exists on both difficulties
--      depending on which boss), so that band is left genuinely ambiguous
--      (returns nil) rather than guessed.
--   3. GetInstanceInfo()'s live raid difficulty (TrackFromInstance) -- a
--      fallback for the rare case an item's detailed level info isn't
--      cached client-side yet (GetDetailedItemLevelInfo can return nil on
--      the first frame an item is seen).
local TIER_HEROIC_ILVL_MIN = 305
local TIER_HEROIC_ILVL_MAX = 321
local TIER_MYTHIC_ILVL_MIN = 318
local TIER_MYTHIC_ILVL_MAX = 344

-- "N" (Normal, difficultyID 14) is tracked here purely so CurrentTrack can
-- positively identify a Normal drop and hand back "N" instead of nil --
-- WGA Raid Hub doesn't export Normal priority data, so itemPriority["N"]
-- is never a table and the caller correctly falls through to a plain
-- "N/A" rather than the (misleading, since the difficulty *is* known)
-- "N/A (unknown raid difficulty)" message that a nil track produces.
local RAID_DIFFICULTY_TRACK = { [14] = "N", [15] = "H", [16] = "M" }

-- item:itemID:enchantID:gem1:gem2:gem3:gem4:suffixID:uniqueID:linkLevel:
-- specializationID:instanceDifficultyID:numBonusIDs:bonusID1:... -- 10
-- numeric fields (itemID through specializationID) after the "item:"
-- literal, then the 11th field (instanceDifficultyID) captured on its own.
-- Confirmed against real saved item links in this account's SavedVariables
-- (field 11 is empty on a bag/award link with no drop context, field 12 is
-- numBonusIDs). A previous version of this pattern captured field 12
-- instead (numBonusIDs, not instanceDifficultyID) -- harmless for an item
-- with zero or few bonus IDs, since numBonusIDs rarely lands on 14/15/16,
-- but a drop with extra bonus IDs (a tertiary stat and/or a socket) could
-- coincidentally produce a numBonusIDs value that collided with a real
-- RAID_DIFFICULTY_TRACK key, silently picking the wrong track's priority
-- list for that drop.
local ITEM_STRING_DIFFICULTY_PATTERN = "^item:" .. ("%-?%d*:"):rep(10) .. "(%-?%d*):"

-- Pure Lua string parsing, no WoW-specific API and no RCLootCouncil
-- dependency -- mirrors the one-liner RCLootCouncil's own
-- Utils.Item:GetItemStringFromLink uses internally (core.lua's
-- DecodeItemLink), reimplemented locally rather than reaching into
-- RCLootCouncil's non-public API.
local function TrackFromItemLink(itemLink)
    if not itemLink then return nil end
    local itemString = itemLink:match("item:[%-%d:]+")
    if not itemString then
        Log.debug("TrackFromItemLink: no item: substring in link=%s", tostring(itemLink))
        return nil
    end
    local instanceDifficultyID = itemString:match(ITEM_STRING_DIFFICULTY_PATTERN)
    local track = RAID_DIFFICULTY_TRACK[tonumber(instanceDifficultyID)]
    Log.debug("TrackFromItemLink: link=%s instanceDifficultyID=%s -> %s",
        tostring(itemLink), tostring(instanceDifficultyID), tostring(track))
    return track
end

local function TrackFromItemLevel(itemLink)
    if not itemLink then return nil end
    -- GetDetailedItemLevelInfo returns 3 values: the effective (possibly
    -- upgraded/preview) item level, whether it's a preview, and the base
    -- item level with no upgrade applied. Logging all three -- baseItemLevel
    -- turned out to be a flat per-item floor (identical regardless of
    -- track, confirmed empirically), not a usable signal, but kept in the
    -- log for visibility. A same-item "remember one track, infer the other"
    -- heuristic was also tried here and reverted -- real /rc test data
    -- showed a single item can report more than two distinct ilvls across
    -- repeated queries (observed: 266, 276, and 279 for the same item),
    -- which breaks the "only two real ilvls per item" assumption the
    -- heuristic depended on. A wrong-but-confident answer, cached for the
    -- rest of the session, is worse than an honest "unknown" here.
    local actualItemLevel, isPreview, baseItemLevel = C_Item.GetDetailedItemLevelInfo(itemLink)
    if not actualItemLevel then
        Log.debug("TrackFromItemLevel: link=%s ilvl=nil (not cached yet)", tostring(itemLink))
        return nil
    end

    local inHeroicRange = actualItemLevel >= TIER_HEROIC_ILVL_MIN and actualItemLevel <= TIER_HEROIC_ILVL_MAX
    local inMythicRange = actualItemLevel >= TIER_MYTHIC_ILVL_MIN and actualItemLevel <= TIER_MYTHIC_ILVL_MAX

    -- Both ranges match inside the overlap band -- item level alone can't
    -- tell them apart there, so don't guess.
    local track
    if inHeroicRange and inMythicRange then
        track = nil
    elseif inHeroicRange then
        track = "H"
    elseif inMythicRange then
        track = "M"
    end
    -- No "N" case here -- Normal's ilvl range isn't tracked (no data is
    -- exported for it anyway), and a low ilvl alone is too weak a signal
    -- to mean "Normal" specifically vs. an unrelated non-raid item. Real
    -- Normal drops are still caught via the difficulty-ID signals above
    -- (TrackFromItemLink's embedded instanceDifficultyID, or
    -- TrackFromInstance's live GetInstanceInfo()), both now mapped
    -- through RAID_DIFFICULTY_TRACK[14] = "N".

    Log.debug(
        "TrackFromItemLevel: link=%s ilvl=%s isPreview=%s baseItemLevel=%s inHeroicRange=%s inMythicRange=%s -> %s",
        tostring(itemLink), tostring(actualItemLevel), tostring(isPreview), tostring(baseItemLevel),
        tostring(inHeroicRange), tostring(inMythicRange), tostring(track))
    return track
end

local function TrackFromInstance()
    local _, instanceType, difficultyID = GetInstanceInfo()
    local track = (instanceType == "raid") and RAID_DIFFICULTY_TRACK[difficultyID] or nil
    Log.debug("TrackFromInstance: instanceType=%s difficultyID=%s -> %s",
        tostring(instanceType), tostring(difficultyID), tostring(track))
    return track
end

-- Link-only track detection, no live-instance fallback -- used to interpret
-- a *stored* award link (Data/db.lua's RCPL_DB.awarded), where falling back
-- to GetInstanceInfo() would wrongly describe a past award using whatever
-- raid difficulty happens to be live right now.
local function TrackFromLinkOnly(itemLink)
    return TrackFromItemLink(itemLink) or TrackFromItemLevel(itemLink)
end

local function CurrentTrack(itemLink)
    local track = TrackFromLinkOnly(itemLink) or TrackFromInstance()
    Log.debug("CurrentTrack: link=%s -> %s", tostring(itemLink), tostring(track))
    return track
end

-- N < H < M -- used to tell a same-or-better past award apart from one on a
-- strictly lower track than the current drop. N included now that
-- CurrentTrack/TrackFromLinkOnly can resolve "N" for a Normal item instead
-- of nil, so a past Normal award (or current Normal drop) still has a rank
-- to compare instead of erroring on a missing table entry.
local TRACK_RANK = { N = 0, H = 1, M = 2 }

-- Public wrapper so a caller that doesn't have a specific player in mind yet
-- (Modules/votingPriorityPanel.lua, to decide section order) can still
-- resolve "what track is this item" without duplicating the detection chain.
function RCPL_Data_CurrentTrack(itemLink)
    return CurrentTrack(itemLink)
end

-- A candidate's mark on a Wishlist team (#79), returned like a rank is by
-- RCPL_Data_GetPlayerPriority below.
local function PlayerMark(playerName, itemID, itemLink)
    local track = CurrentTrack(itemLink)
    if not track then return "N/A (unknown raid difficulty)", COLOR_GREY end
    -- Normal is never exported, and no marks at all for a track means it was
    -- not imported: not known, rather than not wanted.
    local imported = false
    for _, item in pairs(type(RCPL_DB.priority) == "table" and RCPL_DB.priority or {}) do
        if type(item) == "table" and item[track .. "_status"] then imported = true break end
    end
    if not imported then return "N/A", COLOR_GREY end
    -- A name with a realm matches only that realm, however it is spelled: a
    -- same-named raider's mark must not become theirs. A bare name is someone
    -- on the viewer's own realm.
    local bare = not playerName:find("-", 1, true)
    local mine = NameKey(playerName)
    local mark
    for _, m in ipairs(RCPL_Data_Marks(RCPL_DB.priority[tostring(itemID)], track)) do
        if NameKey(bare and BaseName(m.name) or m.name) == mine then mark = m break end
    end
    if not mark then return "Not on wishlist", COLOR_GREY, track, nil, 3 end
    if mark.has then return "Awarded", COLOR_GREY end
    return mark.label, RankColor(mark.order), track, nil, mark.order
end

-- What the Priority column says for a candidate: text, color, track, rank,
-- order. rank is their place in line, nil when they have none. order sorts the
-- column, lowest first: the rank, or on a Wishlist team BiS, Sidegrade, Not on
-- wishlist. nil (Awarded, N/A) goes last.
function RCPL_Data_GetPlayerPriority(playerName, itemID, equipLoc, itemLink)
    if type(RCPL_DB) ~= "table"
    or type(RCPL_DB.players) ~= "table"
    or type(playerName) ~= "string"
    then
        return "N/A", COLOR_GREY
    end

    -- Import data stores names without realm; RCLootCouncil provides them with
    -- realm for cross-realm players. Strip realm for lookups that use imported names.
    local baseName = BaseName(playerName)

    if type(RCPL_DB.awarded) == "table" then
        local awardsForItem = RCPL_DB.awarded[tostring(itemID)]
        local awardedValue = type(awardsForItem) == "table" and (awardsForItem[playerName] or awardsForItem[baseName])
        if awardedValue then
            -- A dupe on a *lower* track than the current drop shouldn't
            -- hide this drop's own priority -- already having the Heroic
            -- version doesn't make a Mythic-track drop of the same item a
            -- non-issue. Only short-circuits to "Awarded" when both tracks
            -- are actually resolvable and the past award is the same track
            -- or better; an unknown track on either side keeps the old
            -- "any award at all counts" behavior rather than risk silently
            -- hiding a genuine dupe from council. Prefer the track recorded
            -- at award time (RCPL_DB.awardedTrack) over re-deriving one from
            -- the stored link now -- GetDetailedItemLevelInfo on that link
            -- reports the item's *current* level, which climbs as the piece
            -- gets crest-upgraded, so a real past Heroic award can start
            -- reading back as Mythic (or an ambiguous overlap) well after
            -- the fact. Awards recorded before this tracking existed have no
            -- entry here and still fall back to the old link-based guess.
            local awardedTrackTable = type(RCPL_DB.awardedTrack) == "table" and RCPL_DB.awardedTrack[tostring(itemID)]
            local storedTrack = type(awardedTrackTable) == "table"
                and (awardedTrackTable[playerName] or awardedTrackTable[baseName])
            local awardedTrack = storedTrack
                or (type(awardedValue) == "string" and TrackFromLinkOnly(awardedValue))
            local dropTrack = awardedTrack and CurrentTrack(itemLink)
            if not awardedTrack or not dropTrack or TRACK_RANK[awardedTrack] >= TRACK_RANK[dropTrack] then
                return "Awarded", COLOR_GREY
            end
        end
    end

    if RCPL_Data_IsWishlist() then return PlayerMark(playerName, itemID, itemLink) end

    -- The item's ranked list is the only source of a rank.
    if type(RCPL_DB.priority) == "table" then
        local itemPriority = RCPL_DB.priority[tostring(itemID)]
        if type(itemPriority) == "table" then
            local track = CurrentTrack(itemLink)
            if not track then
                return "N/A (unknown raid difficulty)", COLOR_GREY
            end
            local priorityList = itemPriority[track]
            if type(priorityList) == "table" then
                -- Two passes rather than one combined check: an exact
                -- "Name-Realm" match must win over a same-character-name
                -- match on a *different* realm, no matter which one the
                -- list happens to rank higher. A single pass that accepted
                -- either condition at the first hit could return a
                -- same-named stranger's (higher) rank instead of this
                -- player's own (possibly much lower) one -- confirmed from
                -- a raider report: loot frame showed "Prio: 3rd" while the
                -- real entry for that exact Name-Realm was 14th, because a
                -- different-realm namesake ranked 3rd matched first.
                for rank, name in ipairs(priorityList) do
                    if name == playerName or name == baseName then
                        return OrdinalLabel(rank), RankColor(rank), track, rank, rank
                    end
                end
                -- No exact match anywhere in the list -- fall back to a
                -- bare-name match. This is what actually covers the
                -- connected-realm case (RCLootCouncil hands the voting/loot
                -- frame a bare name for anyone the game treats as the
                -- viewer's own realm), since a real connected-realm player
                -- has no exact "Name-Realm" entry to have matched above.
                for rank, name in ipairs(priorityList) do
                    if BaseName(name) == baseName then
                        return OrdinalLabel(rank), RankColor(rank), track, rank, rank
                    end
                end
            end
            return "N/A", COLOR_GREY
        end
    end

    -- No ranked list for this item means no rank. A raider's own BiS list is
    -- never shown as one: two raiders could both read as "1st".
    return "N/A", COLOR_GREY
end

-- Wishes in this slot (#65): the raider loot frame's line and popup.

-- Past this place a raider is only told they are on the wishlist. A raider who
-- sees "8th" tends not to click at all, which reads to the loot council as
-- "does not want it". The voting frame always shows the real rank.
local RAIDER_PLACE_LIMIT = 5

local SLOT_LABEL = {
    helm = "Head", neck = "Neck", shoulders = "Shoulders", cloak = "Back", chest = "Chest",
    bracers = "Wrist", gloves = "Hands", belt = "Waist", legs = "Legs", boots = "Feet",
    ring1 = "Ring", ring2 = "Ring", trinket1 = "Trinket", trinket2 = "Trinket",
    mh2h = "Weapon", oh = "Off hand",
}
local RINGS, TRINKETS = { "ring1", "ring2" }, { "trinket1", "trinket2" }
local PAIRED = { ring1 = RINGS, ring2 = RINGS, trinket1 = TRINKETS, trinket2 = TRINKETS }
local EQUIP_SLOTS = {
    INVTYPE_HEAD = { "helm" }, INVTYPE_NECK = { "neck" }, INVTYPE_SHOULDER = { "shoulders" },
    INVTYPE_CLOAK = { "cloak" }, INVTYPE_CHEST = { "chest" }, INVTYPE_ROBE = { "chest" },
    INVTYPE_WRIST = { "bracers" }, INVTYPE_HAND = { "gloves" }, INVTYPE_WAIST = { "belt" },
    INVTYPE_LEGS = { "legs" }, INVTYPE_FEET = { "boots" }, INVTYPE_FINGER = RINGS,
    INVTYPE_TRINKET = TRINKETS, INVTYPE_WEAPON = { "mh2h", "oh" }, INVTYPE_2HWEAPON = { "mh2h" },
    INVTYPE_WEAPONMAINHAND = { "mh2h" }, INVTYPE_RANGED = { "mh2h" }, INVTYPE_RANGEDRIGHT = { "mh2h" },
    INVTYPE_WEAPONOFFHAND = { "oh" }, INVTYPE_SHIELD = { "oh" }, INVTYPE_HOLDABLE = { "oh" },
}

-- A table keyed by "Name-Realm": the exact name first, then the bare name.
local function ByName(t, playerName)
    if t[playerName] ~= nil then return t[playerName] end
    local base = BaseName(playerName)
    for name, value in pairs(t) do
        if BaseName(name) == base then return value end
    end
    return nil
end

-- The raider's sim gain for an item at a track, and whether it is out of date.
function RCPL_Data_SimGain(playerName, itemID, track)
    local sims = type(RCPL_DB) == "table" and type(RCPL_DB.sims) == "table" and RCPL_DB.sims[track]
    if type(sims) ~= "table" or type(sims.gains) ~= "table" then return nil end
    local names = sims.gains[tostring(itemID)]
    local gain = type(names) == "table" and ByName(names, playerName)
    if type(gain) ~= "number" then return nil end
    local base = BaseName(playerName)
    for _, name in ipairs(type(sims.outOfDate) == "table" and sims.outOfDate or {}) do
        if BaseName(name) == base then return gain, true end
    end
    return gain, false
end

-- A sim gain as shown everywhere: green for a gain, red for a loss, and orange
-- with "old" when out of date (dimmed, it looked like any other grey text).
function RCPL_Data_GainText(gain, stale)
    local text = string.format("%.2f%%", gain)
    if stale then return "|cffff9933" .. text .. " old|r" end
    return (gain < 0 and "|cffff5555" or "|cff33ff33") .. text .. "|r"
end

-- The export names specs in English; the game's own names follow the client's
-- language, so specs are looked up by ID. Per class: Frost, Holy, Protection
-- and Restoration each belong to two.
local SPEC_IDS = {
    DEATHKNIGHT = { Blood = 250, Frost = 251, Unholy = 252 },
    DEMONHUNTER = { Havoc = 577, Vengeance = 581, Devourer = 1480 },
    DRUID = { Balance = 102, Feral = 103, Guardian = 104, Restoration = 105 },
    EVOKER = { Devastation = 1467, Preservation = 1468, Augmentation = 1473 },
    HUNTER = { ["Beast Mastery"] = 253, Marksmanship = 254, Survival = 255 },
    MAGE = { Arcane = 62, Fire = 63, Frost = 64 },
    MONK = { Brewmaster = 268, Windwalker = 269, Mistweaver = 270 },
    PALADIN = { Holy = 65, Protection = 66, Retribution = 70 },
    PRIEST = { Discipline = 256, Holy = 257, Shadow = 258 },
    ROGUE = { Assassination = 259, Outlaw = 260, Subtlety = 261 },
    SHAMAN = { Elemental = 262, Enhancement = 263, Restoration = 264 },
    WARLOCK = { Affliction = 265, Demonology = 266, Destruction = 267 },
    WARRIOR = { Arms = 71, Fury = 72, Protection = 73 },
}

-- The raider's sims for specs other than their roster one (#126), by spec name:
-- a list of { name, icon, gain, stale }, or nil when there are none. For
-- information only: never sort by these. class is the game's class token
-- ("MAGE"); without a match the spec shows by name instead of icon.
function RCPL_Data_OtherSims(playerName, itemID, track, class)
    local sims = type(RCPL_DB) == "table" and type(RCPL_DB.sims) == "table" and RCPL_DB.sims[track]
    if type(sims) ~= "table" or type(sims.otherSpecs) ~= "table" then return nil end
    local names = sims.otherSpecs[tostring(itemID)]
    local gains = type(names) == "table" and ByName(names, playerName)
    if type(gains) ~= "table" then return nil end
    local old = type(sims.otherSpecsOutOfDate) == "table" and ByName(sims.otherSpecsOutOfDate, playerName)
    local stale = {}
    for _, spec in ipairs(type(old) == "table" and old or {}) do stale[spec] = true end

    local list = {}
    for spec, gain in pairs(gains) do
        if type(spec) == "string" and type(gain) == "number" then
            local id = SPEC_IDS[class] and SPEC_IDS[class][spec]
            local _, name, icon
            if id and GetSpecializationInfoByID then
                _, name, _, icon = GetSpecializationInfoByID(id)
            end
            list[#list + 1] = { spec = spec, name = name or spec, icon = icon, gain = gain, stale = stale[spec] or false }
        end
    end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) return a.spec < b.spec end)
    return list
end

-- Those sims on one line, all grey, each after its dimmed spec icon.
function RCPL_Data_OtherSimsText(others)
    local parts = {}
    for i, o in ipairs(others or {}) do
        local mark = o.icon and "|T" .. o.icon .. ":11:11:0:0:64:64:5:59:5:59:150:150:150|t" or "|cff8c99ab" .. o.name .. "|r"
        parts[i] = string.format("%s |cff8c99ab%.2f%%%s|r", mark, o.gain, o.stale and " old" or "")
    end
    return table.concat(parts, " ")
end

-- A candidate's sim gain for the drop, at its difficulty, as the voting window
-- shows it (#62): the text ("" with no sim or an unknown difficulty), the gain
-- for sorting, whether the sim is out of date, and their other specs' sims
-- (RCPL_Data_OtherSims). A tier token's gain is exported under the token itself.
function RCPL_Data_SimText(playerName, itemID, itemLink, class)
    local track = itemID and type(playerName) == "string" and CurrentTrack(itemLink)
    if not track then return "" end
    local others = RCPL_Data_OtherSims(playerName, itemID, track, class)
    local gain, stale = RCPL_Data_SimGain(playerName, itemID, track)
    if not gain then return "", nil, nil, others end
    return RCPL_Data_GainText(gain, stale), gain, stale, others
end

-- Whether the raider marked an item Sidegrade (#127), on the drop's track, or
-- on either when that is not Heroic or Mythic. mine is their NameKey.
local function MarkedSidegrade(item, track, mine)
    for _, t in ipairs((track == "H" or track == "M") and { track } or { "H", "M" }) do
        local _, names = RCPL_Data_Sidegrade(item, t)
        for _, name in ipairs(names or {}) do
            if type(name) == "string" and NameKey(name) == mine then return true end
        end
        -- A Wishlist team's marks are all in one list. A ranked team's
        -- <track>_status is only ever about raiders who have a place.
        local statuses = RCPL_Data_IsWishlist() and type(item) == "table" and item[t .. "_status"]
        for name, status in pairs(type(statuses) == "table" and statuses or {}) do
            if status == "ok" and type(name) == "string" and NameKey(name) == mine then return true end
        end
    end
    return false
end

-- The slots an item belongs to. The export gives none for a Sidegrade, so it
-- comes from the game, or for a tier token (no equip slot), from where any
-- raider filed it as BiS.
local function ItemSlots(itemID)
    local _, _, _, equipLoc = C_Item.GetItemInfoInstant(itemID)
    if EQUIP_SLOTS[equipLoc] then return EQUIP_SLOTS[equipLoc] end
    for _, slots in pairs(RCPL_DB.players) do
        for key, slot in pairs(type(slots) == "table" and slots or {}) do
            for _, id in ipairs(type(slot) == "table" and type(slot.bis) == "table" and slot.bis or {}) do
                if id == itemID and SLOT_LABEL[key] then return PAIRED[key] or { key } end
            end
        end
    end
    return {}
end

local function Before(a, b)
    if (a.sidegrade == nil) ~= (b.sidegrade == nil) then return a.sidegrade == nil end
    if a.gain ~= b.gain then
        if a.gain and b.gain then return a.gain > b.gain end
        return a.gain ~= nil
    end
    if a.rank ~= b.rank then
        if a.rank and b.rank then return a.rank < b.rank end
        return a.rank ~= nil
    end
    return a.order < b.order
end

-- Every item the raider wants in the dropped item's slot, best first: by sim
-- gain, then by their place on it, then the order they were added. Then their
-- Sidegrade items for the slot (#127), by sim gain, with no n: they are not
-- part of the numbered wishes. Returns
-- { track, slot, rows, dropped }; dropped is the dropped item's row, or nil
-- when they neither want it nor are ranked on it. A row is { id, n, gain,
-- stale, others, awarded, listed, place, sidegrade }. sidegrade is the team's
-- name for that mark, or nil. place is set only up to the limit: a
-- later one never leaves this function. others is RCPL_Data_OtherSims for class.
function RCPL_Data_SlotWishes(playerName, itemID, equipLoc, itemLink, class)
    if type(RCPL_DB) ~= "table" or type(RCPL_DB.players) ~= "table" or type(playerName) ~= "string" then
        return nil
    end
    local slots = ByName(RCPL_DB.players, playerName) or {}

    local function Ids(key)
        local slot = slots[key]
        return type(slot) == "table" and type(slot.bis) == "table" and slot.bis or {}
    end

    -- The slot the raider filed the item under, which is the only way to place
    -- a tier token (it has no equip slot), else the item's own.
    local keys
    for key in pairs(SLOT_LABEL) do
        for _, id in ipairs(Ids(key)) do
            if id == itemID then keys = PAIRED[key] or { key } end
        end
    end
    local track = CurrentTrack(itemLink)
    local priority = type(RCPL_DB.priority) == "table" and RCPL_DB.priority or {}
    local mine = NameKey(playerName)
    local dropMark = MarkedSidegrade(priority[tostring(itemID)], track, mine) and StatusLabel("ok") or nil
    keys = keys or EQUIP_SLOTS[equipLoc] or (dropMark and ItemSlots(itemID)) or {}

    local rows, seen, dropped = {}, {}, nil
    local function Add(id, wished, sidegrade)
        if seen[id] then return end
        local text, _, _, rank = RCPL_Data_GetPlayerPriority(playerName, id, equipLoc, itemLink)
        local awarded = text == "Awarded"
        -- Never ranked, so a place found here is a same-named raider's from
        -- another realm (the lookup falls back to the bare name).
        if sidegrade then rank = nil end
        if not (wished or sidegrade or rank or awarded) then return end
        seen[id] = true
        local gain, stale, others
        if track then
            gain, stale = RCPL_Data_SimGain(playerName, id, track)
            others = RCPL_Data_OtherSims(playerName, id, track, class)
        end
        local row = {
            id = id, rank = rank, gain = gain, stale = stale, others = others,
            awarded = awarded, order = sidegrade and id or #rows + 1, sidegrade = sidegrade,
        }
        rows[#rows + 1] = row
        if id == itemID then dropped = row end
    end
    local wishedDrop = false
    for _, key in ipairs(keys) do
        for _, id in ipairs(Ids(key)) do
            Add(id, true)
            wishedDrop = wishedDrop or id == itemID
        end
    end
    if not wishedDrop then Add(itemID, false, dropMark) end
    for idStr, item in pairs(priority) do
        local id = tonumber(idStr)
        if id and MarkedSidegrade(item, track, mine) then
            local here = id == itemID
            for _, key in ipairs(ItemSlots(id)) do
                for _, dropKey in ipairs(keys) do here = here or key == dropKey end
            end
            if here then Add(id, false, StatusLabel("ok")) end
        end
    end

    table.sort(rows, Before)
    for n, row in ipairs(rows) do
        row.n = not row.sidegrade and n or nil
        row.listed = row.rank ~= nil
        row.place = row.rank and row.rank <= RAIDER_PLACE_LIMIT and row.rank or nil
        row.rank, row.order = nil, nil
    end
    return { track = track, slot = SLOT_LABEL[keys[1]], rows = rows, dropped = dropped }
end

-- RCLootCouncil versions (major.minor) our voting window has been checked
-- against. It leans on RCLootCouncil internals, not a supported API, so an
-- untested version gets RCLootCouncil's own frame instead (#64). Add a line
-- here only after checking a new RCLootCouncil release in game.
local TESTED_RC_VERSIONS = {
    ["3.23"] = true,
    ["3.24"] = true,
    ["3.26"] = true,
}

-- Which voting window to use: "replace" (ours only), "alongside" (both) or
-- "off" (RCLootCouncil's only). Returns the mode plus, when it had to fall
-- back to "off", a reason to show in chat.
function RCPL_Data_VotingWindowMode(setting, rcVersion)
    if setting == "off" then return "off" end
    if setting ~= "alongside" then setting = "replace" end
    local majorMinor = type(rcVersion) == "string" and rcVersion:match("^(%d+%.%d+)")
    if not (majorMinor and TESTED_RC_VERSIONS[majorMinor]) then
        return "off", "RCLootCouncil " .. tostring(rcVersion)
            .. " has not been tested with our voting window yet, so RCLootCouncil's own window is open instead."
    end
    return setting
end

if CreateFrame then
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGOUT")
    f:SetScript("OnEvent", function() RCPL_Data_BeforeLogout() end)
end
