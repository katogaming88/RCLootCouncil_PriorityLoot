-- Modules/dataImport.lua
-- Reads priority data from a small generated data addon that the WGA Raid Hub
-- Sync app writes (Sync issue #3), so officers no longer copy the export and
-- run /rcpl import. The folder is named for the final Raid Hub name now
-- (WGA_RaidHub_Data) so the rename (#63) doesn't move it. It is listed under
-- OptionalDeps in the .toc, so it loads before this addon when present.
--
-- Contract with the Sync app: the data addon's Lua file sets one global,
--   WGA_RaidHub_Data = {
--       revision    = <number>,   -- bumped by the Sync app on every write
--       generatedAt = <number>,   -- unix time the export was generated
--       data        = { players = {...}, priority = {...}, statusLabels = {...}, team = { id, name },
--                       sims = { H = { gains, outOfDate, otherSpecs, otherSpecsOutOfDate }, M = {...} } },
--   }
-- where data has the same shape /rcpl import takes. At login it is imported
-- when generatedAt is newer than the last import (RCPL_DB.importedAtEpoch).
-- Priority sync then shares it with the raid as usual. /rcpl import still works.

local DATA_GLOBAL = "WGA_RaidHub_Data"

-- Imports the data addon's export if it is newer than what we have. Returns
-- true if it imported, or false and a reason ("missing", "invalid", "not newer").
-- env is optional: { global = <the data table> } so tests need no globals.
function RCPL_DataImport_Run(env)
    local src = env and env.global or _G[DATA_GLOBAL]
    if src == nil then return false, "missing" end
    if type(src) ~= "table" or type(src.data) ~= "table" or type(src.generatedAt) ~= "number" then
        return false, "invalid"
    end
    -- Newer than the last import of the same team (#99).
    local have = RCPL_Data_TeamImportedAt(src.data.team) or 0
    if src.generatedAt <= have then return false, "not newer" end
    local players, priority = RCPL_Data_SaveImportedData(src.data, "bridge")
    if players == 0 and priority == 0 then return false, "invalid" end
    local _, team = RCPL_Data_ShownTeam()
    print(string.format(
        "|cFF00FF00[RCLootCouncil_PriorityLoot]|r Imported %s's priority data from the Raid Hub Sync app"
        .. " (%d player(s), %d priority item(s)).", team or "Unknown team", players, priority))
    return true
end

if CreateFrame then
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:SetScript("OnEvent", function() RCPL_DataImport_Run() end)
end
