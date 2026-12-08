-- Modules/greatVault.lua
-- Records the Great Vault for the logged-in character: unlocked slots, the
-- items offered once rewards are available, and which one was picked.
-- Saved in RCPL_DB.characters["Name-Realm"].vault and cleared at the weekly
-- reset. Needs no RCLootCouncil.

-- -- Pure logic (unit-tested in spec/great_vault_spec.lua) ---------------------

-- Dungeon, raid and world rows. GetActivities() also lists the "currency
-- instead" option as its own row, which is not a vault slot.
local SLOT_TYPES = { [1] = true, [3] = true, [6] = true }

-- activities: C_WeeklyRewards.GetActivities() rows. env supplies the WoW
-- calls so the logic runs outside the client:
--   env.now, env.secondsToReset, env.exampleIlvl(activity),
--   env.itemLink(itemDBID), env.itemIlvl(link), env.isCurrency(reward)
-- prev: this character's previous record (or nil). Returns the new record.
function RCPL_Vault_Snapshot(prev, activities, env)
    local rec = prev
    if not rec or (rec.resetAt or 0) <= env.now then
        rec = { resetAt = env.now + env.secondsToReset, items = {} }
    end
    rec.seenAt = env.now
    rec.slots = {}
    local offered = {}
    for _, a in ipairs(activities or {}) do
        if SLOT_TYPES[a.type] then
            rec.slots[#rec.slots + 1] = {
                type     = a.type,
                slot     = a.index,
                unlocked = (a.progress or 0) >= (a.threshold or 1),
                ilvl     = env.exampleIlvl and env.exampleIlvl(a) or nil,
            }
            for _, r in ipairs(a.rewards or {}) do
                if not env.isCurrency(r) then
                    local link = env.itemLink(r.itemDBID)
                    offered[#offered + 1] = {
                        dbid = tostring(r.itemDBID),
                        id   = r.id,
                        quantity = r.quantity,
                        slot = a.index,
                        type = a.type,
                        link = link,
                        ilvl = link and env.itemIlvl(link) or nil,
                    }
                end
            end
        end
    end
    -- Only replace the offer while the game still lists items; after a claim
    -- the list is empty and the saved copy (with the pick) stays.
    if #offered > 0 then
        for _, o in ipairs(offered) do
            for _, old in ipairs(rec.items) do
                if old.dbid == o.dbid and old.picked then o.picked = true end
            end
        end
        rec.items = offered
    end
    return rec
end

-- Marks the claimed reward. Returns true if it was one we knew about.
function RCPL_Vault_MarkPicked(rec, itemDBID)
    if not rec then return false end
    local dbid = tostring(itemDBID)
    local found = false
    for _, it in ipairs(rec.items) do
        it.picked = (it.dbid == dbid) or nil
        if it.picked then found = true end
    end
    return found
end

-- -- Game wiring ---------------------------------------------------------------

-- Shared with Modules/characterStats.lua: this character's saved table.
function RCPL_CharStore()
    local name = UnitName("player")
    local realm = GetNormalizedRealmName and GetNormalizedRealmName() or GetRealmName()
    local key = name .. "-" .. (realm or "")
    RCPL_DB.characters = RCPL_DB.characters or {}
    RCPL_DB.characters[key] = RCPL_DB.characters[key] or {}
    return RCPL_DB.characters[key]
end

local function Env()
    local CW = C_WeeklyRewards
    local currencyType = Enum and Enum.CachedRewardType and Enum.CachedRewardType.Currency
    return {
        now            = time(),
        secondsToReset = C_DateAndTime.GetSecondsUntilWeeklyReset(),
        isCurrency     = function(r) return currencyType ~= nil and r.type == currencyType end,
        itemLink       = function(dbid) return CW.GetItemHyperlink(dbid) end,
        itemIlvl       = function(link) return C_Item.GetDetailedItemLevelInfo(link) end,
        exampleIlvl    = function(a)
            local link = CW.GetExampleRewardItemHyperlinks(a.id)
            return link and C_Item.GetDetailedItemLevelInfo(link) or nil
        end,
    }
end

local function Scan()
    if type(RCPL_DB) ~= "table" or not C_WeeklyRewards then return end
    local store = RCPL_CharStore()
    store.vault = RCPL_Vault_Snapshot(store.vault, C_WeeklyRewards.GetActivities(), Env())
    if RCPL_Share_Touch then RCPL_Share_Touch() end
end

if CreateFrame and C_WeeklyRewards then
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:RegisterEvent("WEEKLY_REWARDS_UPDATE")
    f:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_LOGIN" then
            hooksecurefunc(C_WeeklyRewards, "ClaimReward", function(itemDBID)
                RCPL_Vault_MarkPicked(RCPL_CharStore().vault, itemDBID)
                if RCPL_Share_Touch then RCPL_Share_Touch() end
            end)
        end
        Scan()
    end)
end
