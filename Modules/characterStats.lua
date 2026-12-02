-- Modules/characterStats.lua
-- Records, for the logged-in character: crests (on hand and total earned),
-- upgrade caps per slot, and sparks in bags and bank. Saved in
-- RCPL_DB.characters["Name-Realm"].{crests,upgradeCaps,sparks}, each as
-- { seenAt = <time>, checkedAt = <time>, data = <value> }: seenAt and data
-- move only when the value changed, checkedAt on every scan. Needs no
-- RCLootCouncil. Loads after Modules/greatVault.lua, which
-- defines RCPL_CharStore().

-- -- Season config: the one place to edit for a new season ---------------------
-- Crest currency ids match season_crests.currency_id on the site
-- (WGA-Raid-Hub migration 20261114230843, season MID2).
-- The season's code, matching the site's seasons table. Bonus roll history is
-- kept for this season only (Modules/bonusRollHistory.lua).
RCPL_SEASON = "MID2"

local CRESTS = {
    { track = "Adventurer", currencyID = 3442 },
    { track = "Veteran",    currencyID = 3443 },
    { track = "Champion",   currencyID = 3444 },
    { track = "Hero",       currencyID = 3445 },
    { track = "Myth",       currencyID = 3446 },
}
-- Item ids of the spark items counted in bags and bank. These change every
-- major patch (x.0.0, x.1.0, x.2.0): update them when the patch lands.
local SPARK_ITEM_IDS = {
    274476, -- 12.1 spark
}

-- -- Pure logic (unit-tested in spec/character_stats_spec.lua) -----------------

local function DeepEqual(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not DeepEqual(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- Stores value under rec[field] as { seenAt, checkedAt, data }. seenAt moves
-- only when the value differs from what is saved; checkedAt moves on every
-- scan, so the site can tell a value is still current this week even when it
-- has not changed (WGA-Raid-Hub #1440). Returns true if the value changed.
function RCPL_Stats_SetIfChanged(rec, field, value, now)
    if rec[field] and DeepEqual(rec[field].data, value) then
        rec[field].checkedAt = now
        return false
    end
    rec[field] = { seenAt = now, checkedAt = now, data = value }
    return true
end

-- readCurrency(id) -> { quantity=, totalEarned= } or nil
function RCPL_Stats_ReadCrests(crests, readCurrency)
    local out = {}
    for _, c in ipairs(crests) do
        local info = readCurrency(c.currencyID)
        if info then
            out[#out + 1] = {
                track = c.track, id = c.currencyID,
                quantity = info.quantity or 0, totalEarned = info.totalEarned or 0,
            }
        end
    end
    return out
end

-- getCount(itemID) -> number in bags and bank. nil when no ids are configured.
function RCPL_Stats_CountSparks(itemIDs, getCount)
    if #itemIDs == 0 then return nil end
    local total = 0
    for _, id in ipairs(itemIDs) do total = total + (getCount(id) or 0) end
    return total
end

-- -- Game wiring ---------------------------------------------------------------

local function Save(field, value)
    if value == nil then return end
    if RCPL_Stats_SetIfChanged(RCPL_CharStore(), field, value, time()) then
        if RCPL_Share_Touch then RCPL_Share_Touch() end
    end
end

local function ScanCrests()
    Save("crests", RCPL_Stats_ReadCrests(CRESTS, C_CurrencyInfo.GetCurrencyInfo))
end

local function ScanUpgradeCaps()
    if not (C_ItemUpgrade and C_ItemUpgrade.GetHighWatermarkForSlot and Enum and Enum.ItemRedundancySlot) then return end
    local caps = {}
    for name, slot in pairs(Enum.ItemRedundancySlot) do
        local ok, character, account = pcall(C_ItemUpgrade.GetHighWatermarkForSlot, slot)
        if ok and character then caps[name] = { character = character, account = account } end
    end
    Save("upgradeCaps", caps)
end

local function ScanSparks()
    Save("sparks", RCPL_Stats_CountSparks(SPARK_ITEM_IDS, function(id) return C_Item.GetItemCount(id, true) end))
end

if CreateFrame and C_CurrencyInfo then
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
    f:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    f:RegisterEvent("BAG_UPDATE_DELAYED")
    f:SetScript("OnEvent", function(_, event)
        if type(RCPL_DB) ~= "table" then return end
        if event == "PLAYER_LOGIN" then
            ScanCrests(); ScanUpgradeCaps(); ScanSparks()
        elseif event == "CURRENCY_DISPLAY_UPDATE" then ScanCrests()
        elseif event == "PLAYER_EQUIPMENT_CHANGED" then ScanUpgradeCaps()
        else ScanSparks() end
    end)
end
