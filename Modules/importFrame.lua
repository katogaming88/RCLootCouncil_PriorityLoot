-- Modules\importFrame.lua
-- Turns a pasted export string into saved priority data. The paste box itself
-- is on the Priority data page (dataPage.lua); /rcpl import opens it.

local B64_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local B64_DECODE = {}
for i = 1, #B64_CHARS do
    B64_DECODE[string.sub(B64_CHARS, i, i)] = i - 1
end

local function Base64Decode(str)
    str = str:gsub("%s+", ""):gsub("=+$", "")
    local output = {}
    local len = #str
    for i = 1, len, 4 do
        local c1 = B64_DECODE[str:sub(i,   i)]
        local c2 = B64_DECODE[str:sub(i+1, i+1)]
        local c3 = B64_DECODE[str:sub(i+2, i+2)]
        local c4 = B64_DECODE[str:sub(i+3, i+3)]
        if c1 == nil or c2 == nil then
            return nil, "Invalid base64 character near position " .. i
        end
        local byte1 = bit.bor(bit.lshift(c1, 2), bit.rshift(c2, 4))
        output[#output + 1] = string.char(byte1)
        if c3 ~= nil then
            local byte2 = bit.bor(bit.lshift(bit.band(c2, 0xF), 4), bit.rshift(c3, 2))
            output[#output + 1] = string.char(byte2)
        end
        if c4 ~= nil then
            local byte3 = bit.bor(bit.lshift(bit.band(c3, 0x3), 6), c4)
            output[#output + 1] = string.char(byte3)
        end
    end
    return table.concat(output)
end

-- SavedVariables only get flushed to disk on UI reload/logout -- until then,
-- a successful import lives in memory only, and a crash or /console-forced
-- close (or another /rcpl import that never gets confirmed) can lose it.
-- Prompt for a reload right after a successful import so the data is safely
-- on disk before the raid actually needs it. preferredIndex avoids fighting
-- other addons' popups for the same StaticPopup slot.
StaticPopupDialogs["RCPL_RELOAD_AFTER_IMPORT"] = {
    text = "Priority data imported.\nReload your UI now so it's saved to disk?",
    button1 = "Reload Now",
    button2 = "Later",
    OnAccept = function()
        if C_UI and C_UI.Reload then
            C_UI.Reload()
        else
            ReloadUI()
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

-- Imports a pasted export string. Returns true and a green message, or
-- false and a red one; the caller shows the message wherever it likes.
function RCPL_ImportString(raw)
    if not raw or raw:match("^%s*$") then
        return false, "|cFFFF4444No data entered.|r"
    end

    -- Only the raid/party leader's import can ever reach anyone else
    -- (Modules/prioSync.lua's Broadcast() refuses to send a non-leader's
    -- data). Refuse to even save one locally here, rather than letting a
    -- non-leader end up looking at priority data nobody else in the raid
    -- will ever see.
    local sync = RCLootCouncil_PriorityLoot and RCLootCouncil_PriorityLoot:GetModule("RCPLPrioSync", true)
    if sync and not sync:IsLocalPlayerLeader() then
        -- The leader's actual import time isn't available client-side, so
        -- just name the leader instead of guessing at a timestamp (#50).
        local leader = sync:GetLeaderName() or "The raid/party leader"
        return false, string.format(
            "|cFFFF4444Only the raid/party leader can import. (%s is currently the leader.)|r", leader)
    end

    local jsonStr, decodeErr = Base64Decode(raw)
    if not jsonStr then
        return false, "|cFFFF4444Decode error: " .. (decodeErr or "unknown") .. "|r"
    end

    local ok, decoded = pcall(function() return LibRCPLJSON:decode(jsonStr) end)
    if not ok or type(decoded) ~= "table" then
        return false, "|cFFFF4444JSON parse error. Check your export string.|r"
    end

    local playerCount, priorityCount = RCPL_Data_SaveImportedData(decoded, "local")
    priorityCount = priorityCount or 0
    if playerCount == 0 and priorityCount == 0 then
        return false, "|cFFFF4444Import succeeded but contained no player or priority entries.|r"
    end

    -- Names the team (#99), so an officer can see whose data this is.
    local _, team = RCPL_Data_ShownTeam()
    local msg = string.format("Imported %s: %d player(s) and %d priority item(s).",
        team or "Unknown team", playerCount, priorityCount)
    print("|cFF00FF00[RCLootCouncil_PriorityLoot]|r " .. msg)
    StaticPopup_Show("RCPL_RELOAD_AFTER_IMPORT")
    -- Share the freshly-imported data with the rest of the raid/party right
    -- away, so nobody else has to import it too (Modules/prioSync.lua).
    if sync then sync:Broadcast("import") end
    return true, "|cFF00FF00" .. msg .. "|r"
end
