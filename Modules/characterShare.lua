-- Modules/characterShare.lua
-- Shares the logged-in character's weekly data (Great Vault, crests, upgrade
-- caps, sparks, bonus rolls) with the guild, and stores guildmates' copies in
-- RCPL_DB.guildData[Name-Realm] = { receivedAt, data }. Lets one officer's
-- Sync app upload the guild's data, and gives officers current numbers in
-- game. Needs no RCLootCouncil. Loads last (see the .toc).
--
-- Rules:
--  * Only a character's own data is accepted from that character (the
--    claimed Name-Realm must equal the message's sender).
--  * Copies not refreshed in 14 days are dropped.
--  * Messages are compressed, and held while addon messages are restricted
--    (boss encounter / Mythic+), then sent when the restriction ends.
--  * GUILD distribution only, so other guilds never see or send anything.

local PREFIX      = "RCPL_Chr"
local MAX_AGE     = 14 * 24 * 60 * 60
local SEND_DELAY  = 30     -- seconds to wait so a burst of changes sends once
local BOSS_DELAY  = 10     -- after a boss kill, so crests are fresh at loot time
local FIELDS      = { "vault", "crests", "upgradeCaps", "sparks", "bonusRolls" }

-- -- Pure logic (unit-tested in spec/character_share_spec.lua) -----------------

-- AceComm gives "Name" for a same-realm sender and "Name-Realm" otherwise.
function RCPL_Share_Normalize(sender, myRealm)
    if type(sender) ~= "string" or sender == "" then return nil end
    if sender:find("-", 1, true) then return sender end
    return sender .. "-" .. (myRealm or "")
end

-- Returns the character key to store under, or nil and a reason. payload is
-- the decoded table { v = 1, key = "Name-Realm", data = {...} }.
function RCPL_Share_Validate(sender, payload, myKey, myRealm)
    local from = RCPL_Share_Normalize(sender, myRealm)
    if not from then return nil, "no sender" end
    if type(payload) ~= "table" or payload.v ~= 1 or type(payload.key) ~= "string"
        or type(payload.data) ~= "table" then
        return nil, "malformed"
    end
    if payload.key ~= from then return nil, "not that character's own data" end
    if from == myKey then return nil, "own data" end
    return from
end

-- Drops copies older than MAX_AGE. Returns how many were dropped.
function RCPL_Share_Prune(guildData, now)
    local dropped = 0
    for key, entry in pairs(guildData) do
        if type(entry) ~= "table" or (now - (entry.receivedAt or 0)) > MAX_AGE then
            guildData[key] = nil
            dropped = dropped + 1
        end
    end
    return dropped
end

-- The shareable part of a character's saved table.
function RCPL_Share_Extract(char)
    local data = {}
    for _, f in ipairs(FIELDS) do data[f] = char[f] end
    return data
end

-- -- Game wiring ---------------------------------------------------------------

if not (CreateFrame and C_Timer and LibStub) then return end

local AceComm        = LibStub("AceComm-3.0")
local AceSerializer  = LibStub("AceSerializer-3.0")
local LibDeflate     = LibStub("LibDeflate")

local restrictedBits = 0
local sendTimer
local queued = false
local host = {}
AceComm:Embed(host)

local function Restricted() return bit.band(restrictedBits, 0x6) ~= 0 end

local function MyRealm()
    return GetNormalizedRealmName and GetNormalizedRealmName() or GetRealmName()
end

local function MyKey() return UnitName("player") .. "-" .. (MyRealm() or "") end

local function SendNow()
    sendTimer = nil
    if not IsInGuild() or type(RCPL_DB) ~= "table" then return end
    if Restricted() then
        queued = true
        return
    end
    local payload = { v = 1, key = MyKey(), data = RCPL_Share_Extract(RCPL_CharStore()) }
    local packed = LibDeflate:EncodeForWoWAddonChannel(
        LibDeflate:CompressDeflate(AceSerializer:Serialize(payload)))
    host:SendCommMessage(PREFIX, packed, "GUILD")
end

local function Schedule(delay)
    if sendTimer then return end
    sendTimer = C_Timer.NewTimer(delay, SendNow)
end

-- Called by the recording modules when a value changed.
function RCPL_Share_Touch() if IsInGuild() then Schedule(SEND_DELAY) end end

host:RegisterComm(PREFIX, function(_, message, distribution, sender)
    if distribution ~= "GUILD" or type(RCPL_DB) ~= "table" then return end
    local raw = LibDeflate:DecompressDeflate(LibDeflate:DecodeForWoWAddonChannel(message))
    if not raw then return end
    local ok, payload = AceSerializer:Deserialize(raw)
    if not ok then return end
    local key = RCPL_Share_Validate(sender, payload, MyKey(), MyRealm())
    if not key then return end
    RCPL_DB.guildData = RCPL_DB.guildData or {}
    RCPL_DB.guildData[key] = { receivedAt = time(), data = payload.data }
end)

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("ENCOUNTER_END")
f:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
f:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        if type(RCPL_DB) == "table" then
            RCPL_DB.guildData = RCPL_DB.guildData or {}
            RCPL_Share_Prune(RCPL_DB.guildData, time())
        end
        Schedule(SEND_DELAY)
    elseif event == "ENCOUNTER_END" then
        local _, _, _, _, success = ...
        if success == 1 then Schedule(BOSS_DELAY) end
    else -- ADDON_RESTRICTION_STATE_CHANGED (type, state)
        local rtype, state = ...
        local active = (state == Enum.AddOnRestrictionState.Active
            or state == Enum.AddOnRestrictionState.Activating)
        if active then
            restrictedBits = bit.bor(restrictedBits, bit.lshift(1, rtype))
        else
            restrictedBits = bit.band(restrictedBits, bit.bnot(bit.lshift(1, rtype)))
            if queued and not Restricted() then
                queued = false
                Schedule(BOSS_DELAY)
            end
        end
    end
end)
