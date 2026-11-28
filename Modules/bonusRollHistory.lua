-- Modules/bonusRollHistory.lua
-- Keeps this season's bonus rolls for the logged-in character: boss,
-- difficulty, instance, item, spec, time. Saved in
-- RCPL_DB.characters["Name-Realm"].bonusRolls = { season = "MID2", rolls = {...} }.
-- Entries from older seasons are dropped. Does not touch the voting window's
-- bonus flag (Modules/bonusRollFlag.lua). Needs no RCLootCouncil. Loads after
-- Modules/characterStats.lua, which defines RCPL_SEASON.

-- -- Pure logic (unit-tested in spec/bonus_roll_history_spec.lua) --------------

-- Adds entry to rec for the given season. A record from another season is
-- dropped first. Returns the (possibly new) record.
function RCPL_Bonus_Append(rec, season, entry)
    if type(rec) ~= "table" or rec.season ~= season or type(rec.rolls) ~= "table" then
        rec = { season = season, rolls = {} }
    end
    rec.rolls[#rec.rolls + 1] = entry
    return rec
end

-- -- Game wiring ---------------------------------------------------------------

local lastBoss    -- { name, id, difficultyID } from the last boss kill
local pending     -- snapshot taken when the bonus roll prompt appears

local function Snapshot()
    local instanceName, _, _, _, _, _, _, instanceID = GetInstanceInfo()
    local _, specName = GetSpecializationInfo(GetSpecialization() or 0)
    return {
        boss         = lastBoss and lastBoss.name or nil,
        bossID       = lastBoss and lastBoss.id or nil,
        difficultyID = lastBoss and lastBoss.difficultyID or select(3, GetInstanceInfo()),
        instance     = instanceName,
        instanceID   = instanceID,
        promptSpec   = specName,
    }
end

if CreateFrame then
    local f = CreateFrame("Frame")
    f:RegisterEvent("ENCOUNTER_END")
    f:RegisterEvent("SPELL_CONFIRMATION_PROMPT")
    f:RegisterEvent("BONUS_ROLL_RESULT")
    f:SetScript("OnEvent", function(_, event, ...)
        if event == "ENCOUNTER_END" then
            local id, name, difficultyID, _, success = ...
            if success == 1 then lastBoss = { id = id, name = name, difficultyID = difficultyID } end
        elseif event == "SPELL_CONFIRMATION_PROMPT" then
            local _, confirmType = ...
            if confirmType == CONFIRMATION_PROMPT_BONUS_ROLL then pending = Snapshot() end
        elseif event == "BONUS_ROLL_RESULT" then
            if type(RCPL_DB) ~= "table" then return end
            local kind, link, quantity, specID = ...
            local entry = pending or Snapshot()
            entry.kind, entry.link, entry.quantity, entry.specID = kind, link, quantity, specID
            entry.time = time()
            pending = nil
            local store = RCPL_CharStore()
            store.bonusRolls = RCPL_Bonus_Append(store.bonusRolls, RCPL_SEASON, entry)
            if RCPL_Share_Touch then RCPL_Share_Touch() end
        end
    end)
end
