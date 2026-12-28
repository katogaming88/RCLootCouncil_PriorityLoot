-- .luacheckrc for RCLootCouncil_PriorityLoot
--
-- Run locally:    luacheck .
-- Run in CI:      see .github/workflows/ci.yml

std = "lua51"

-- Tolerated style relaxations for a small WoW addon.
ignore = {
    "212",       -- Unused argument (DoCellUpdate, AceEvent callbacks have fixed signatures)
    "542",       -- Empty if branch (occasionally intentional in event guards)
    "611",       -- Line consists only of whitespace
    "612",       -- Line contains trailing whitespace
    "614",       -- Trailing whitespace in comment
}

max_line_length = 140

-- ── WoW API + Blizzard FrameXML globals --------------------------------------
read_globals = {
    -- Core types
    "bit", "string", "table", "math",

    -- Common helpers
    "tinsert", "tremove", "wipe", "strtrim", "strsplit", "strjoin",
    "strsub", "strlen", "strfind", "strmatch", "strgmatch", "strgsub",
    "strlower", "strupper", "format", "date", "time",

    -- Frame creation + display API
    "CreateFrame", "UIParent", "UISpecialFrames", "GameTooltip",

    -- Item / unit info
    -- Not the bare GetItemInfo/GetItemInfoInstant: removed from the game,
    -- they only exist under C_Item now. Leaving them out makes luacheck flag them.
    "Item", "C_Item",
    "UnitName", "UnitGUID", "UnitClass", "UnitRace", "UnitFactionGroup",
    "UnitIsPlayer", "UnitIsConnected", "UnitExists", "UnitIsGroupLeader",
    "UnitIsUnit",

    -- Frame templates referenced by name
    "BasicFrameTemplateWithInset", "BackdropTemplate",
    "UIPanelScrollFrameTemplate", "UIPanelButtonTemplate", "UIPanelCloseButton",

    -- Font objects
    "ChatFontNormal", "GameFontNormal", "GameFontNormalSmall", "GameFontNormalLarge",
    "GameFontHighlight",

    -- LibStub + saved-variable wiring
    "LibStub",

    -- Project libs (declared in .toc, exposed as globals)
    "LibRCPLJSON",

    -- WoW-side helpers occasionally reached for
    "GetTime", "GetServerTime", "GetRealmName", "GetLocale",
    "IsInGuild", "IsInRaid", "IsInGroup",
    "GetNumGroupMembers", "GetInstanceInfo",
    "C_Timer", "TooltipDataProcessor", "Settings", "Enum",
    "Mixin", "CreateFromMixins",
    "StaticPopup_Show", "C_UI", "ReloadUI",
    "C_AddOns", "IsAddOnLoaded", "GetAddOnMetadata",
    "GetNumGuildMembers", "GetGuildRosterInfo", "Ambiguate",
    "C_WeeklyRewards", "GetSpecialization", "GetSpecializationInfo", "GetSpecializationInfoByID", "CONFIRMATION_PROMPT_BONUS_ROLL", "C_CurrencyInfo", "C_ItemUpgrade", "C_DateAndTime", "C_Item", "hooksecurefunc", "GetNormalizedRealmName",
    "IsAltKeyDown", "RAID_CLASS_COLORS", "MenuUtil", "GameFontHighlightSmall", "IsModifiedClick", "HandleModifiedItemClick",
}

-- ── Globals defined by this addon --------------------------------------------
globals = {
    -- WoW slash command registration (writable in the WoW global env)
    "SLASH_RCPL1", "SlashCmdList",

    -- SavedVariable
    "RCPL_DB",

    -- Module handle (Core.lua sets this so Modules/*.lua can reach it)
    "RCLootCouncil_PriorityLoot",

    -- Public functions surfaced as globals (called from Core.lua slash handler
    -- and from each other across module boundaries)
    "RCPL_Vault_Snapshot", "RCPL_Vault_MarkPicked", "RCPL_CharStore", "RCPL_Share_Touch", "RCPL_Share_Normalize", "RCPL_Share_Validate", "RCPL_Share_Prune", "RCPL_Share_Extract", "RCPL_SEASON", "RCPL_Bonus_Append", "RCPL_DataImport_Run",
    "RCPL_Stats_SetIfChanged", "RCPL_Stats_ReadCrests", "RCPL_Stats_CountSparks",
    "RCPL_Data_SaveImportedData",
    "RCPL_Data_GetPlayerPriority",
    "RCPL_Data_SlotWishes",
    "RCPL_Data_SimGain",
    "RCPL_Data_HasSims",
    "RCPL_Data_CountText",
    "RCPL_Data_OtherSims",
    "RCPL_Data_OtherSimsText",
    "RCPL_Data_SimText",
    "RCPL_Data_GainText",
    "RCPL_Data_SetTeamSims",
    "RCPL_Data_ResetData",
    "RCPL_Data_TeamKey",
    "RCPL_Data_InitTeams",
    "RCPL_Data_BeforeLogout",
    "RCPL_Data_ShowTeam",
    "RCPL_Data_ShownTeam",
    "RCPL_Data_Teams",
    "RCPL_Data_TeamImportedAt",
    "RCPL_Data_Team",
    "RCPL_Data_SyncIsForMe",
    "RCPL_Data_ShowAll",
    "RCPL_Data_SetShowAll",
    "RCPL_Data_SetTeamShowAll",
    "RCPL_HubRefresh",
    "RCPL_HubPages",
    "RCPL_CanChooseRaidTeam",
    "RCPL_UseTeamForRaid",
    "RCPL_VotingPanel_Refresh",
    "RCPL_Data_MarkAwarded",
    "RCPL_Data_UnmarkAwarded",
    "RCPL_Data_RankColor",
    "RCPL_Data_TrackLabel",
    "RCPL_Data_TrackLabelShort",
    "RCPL_Data_CurrentTrack",
    "RCPL_Data_HasBonusRolled",
    "RCPL_Data_ImportAge",
    "RCPL_Data_StaleAlertSeconds",
    "RCPL_Data_WishlistStatusLabel",
    "RCPL_Data_Sidegrade",
    "RCPL_Data_IsWishlist",
    "RCPL_Data_Marks",
    "RCPL_Data_SetTeamLabels",
    "RCPL_Data_VotingWindowMode",
    "RCPL_SetVotingWindowMode",
    "RCPL_VotingPanel_AttachTo",
    "RCPL_Style",
    "RCPL_ApplyPanelBackdrop",
    "RCPL_CreateHeaderStrip",
    "RCPL_CreateStyledTitle",
    "RCPL_CreateStyledButton",
    "RCPL_ImportString",
    "RCPL_DataPage_OpenImport",
    "RCPL_AwardsPage_Rows",
    "RCPL_VersionCheck_Rows", "RCPL_CompareVersions",
    "RCPL_ShowHub",
    "RCPL_SetMinimapButtonShown",
    "RCPL_OnAddonCompartmentClick",
    "RCPL_OnAddonCompartmentEnter",
    "RCPL_OnAddonCompartmentLeave",
    "RCPL_VersionCheck_Reset",
    "RCPL_VersionCheck_SeedWaiting",
    "RCPL_VersionCheck_UpdateRow",
    "RCPL_VersionCheck_MarkMissing",
    "RCPL_SyncStatus_Reset",
    "RCPL_SyncStatus_UpdateRow",
    "RCPL_SyncStatus_MarkMissing",
    "RCPL_SyncStatus_Summary",

    -- Centralised logger (Modules/log.lua); used across Core.lua and modules
    "RCPL_Log",

    -- Blizzard's own global table -- addons register new entries into it
    -- rather than owning it (StaticPopup_Show reads dialog definitions from
    -- here by key)
    "StaticPopupDialogs",
}

-- ── Per-file overrides --------------------------------------------------------
files["Libs/"] = {
    -- Vendored library: don't lint, the upstream owns it.
    ignore = { ".*" },
}

files["spec/"] = {
    -- Test files use busted's globals + may reach into the addon.
    std = "+busted",
    read_globals = {
        "describe", "it", "before_each", "after_each", "setup", "teardown",
        "assert", "spy", "stub", "mock", "pending", "finally",
    },
}

-- Defensive: if the v0.0.1 orphan files (Data.lua, Import.lua, UI.lua at root)
-- still exist on a branch where chore/cleanup-dead-code hasn't merged yet,
-- skip them - they're scheduled for deletion and not loaded by the .toc.
exclude_files = {
    "Data.lua",
    "Import.lua",
    "UI.lua",
    ".luarocks/",
    "lua_modules/",
}
