-- Modules\importFrame.lua
-- In-game import UI. Opens with /rcpl import.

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

local importFrame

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

local function CreateImportFrame()
    local f = CreateFrame("Frame", "RCPL_ImportFrame", UIParent, "BackdropTemplate")
    f:SetSize(500, 250)
    f:SetPoint("CENTER")
    RCPL_ApplyPanelBackdrop(f)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop",  f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    f:SetFrameStrata("DIALOG")
    tinsert(UISpecialFrames, "RCPL_ImportFrame")

    RCPL_CreateHeaderStrip(f, 34)
    RCPL_CreateStyledTitle(f, "RCLootCouncil - Import Priority Data")

    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -2, -2)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT",  f, "TOPLEFT",  14, -44)
    label:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -44)
    label:SetJustifyH("LEFT")
    label:SetText("Paste the Base64-encoded priority export string below, then click Confirm.")

    -- Only the leader's import ever reaches anyone else (see the leader-check
    -- below/Modules/prioSync.lua's Broadcast()), and a successful one shares
    -- itself with the whole raid/party automatically -- but every raid that's
    -- opened this window has had at least one raider ask "do I need to paste
    -- this too?" or "where do I get the string?" without knowing the answer
    -- is simply no. Spelled out here instead of leaving it to word of mouth.
    --
    -- The Heroic/Mythic split (#859) is also spelled out here rather than
    -- left to word of mouth: the two strings import as separate pastes now
    -- (each one adds to what's already stored, per RCPL_Data_SaveImportedData
    -- -- neither wipes the other out), and that's not obvious from the
    -- window alone if you've only ever pasted one combined string before.
    local note = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    note:SetPoint("TOPLEFT",  label, "BOTTOMLEFT",  0, -4)
    note:SetPoint("TOPRIGHT", label, "BOTTOMRIGHT", 0, -4)
    note:SetJustifyH("LEFT")
    note:SetTextColor(0.75, 0.75, 0.75)
    note:SetText("Only the raid/party leader needs to do this. Nobody else needs the string -- "
        .. "everyone in the raid/party gets the data automatically once you import.\n"
        .. "Import the Heroic and Mythic strings separately (either order) -- each import adds to "
        .. "what's already stored. Use /rcpl reset first if you want to start over completely.")

    -- Deliberately single-line, not multiline+wrapped: the export string is a
    -- multi-thousand-character unbroken blob, and pasting that into a
    -- multiline EditBox makes the client's word-wrap layout engine lay out
    -- the whole blob (it has to, to compute content height for the scroll
    -- frame), which stalls the game for several seconds -- close to enough
    -- to trigger a disconnect. A single-line EditBox never runs that layout
    -- pass; it just scrolls horizontally, so pasting is instant regardless
    -- of string length (#852).
    local boxBackdrop = CreateFrame("Frame", nil, f, "BackdropTemplate")
    boxBackdrop:SetPoint("TOPLEFT",  note, "BOTTOMLEFT",  0, -12)
    boxBackdrop:SetPoint("TOPRIGHT", note, "BOTTOMRIGHT", 0, -12)
    boxBackdrop:SetHeight(24)
    boxBackdrop:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    boxBackdrop:SetBackdropColor(0, 0, 0, 0.5)

    local editBox = CreateFrame("EditBox", "RCPL_ImportEditBox", boxBackdrop)
    editBox:SetFontObject(ChatFontNormal)
    editBox:SetAutoFocus(false)
    editBox:SetPoint("LEFT",  boxBackdrop, "LEFT",  6, 0)
    editBox:SetPoint("RIGHT", boxBackdrop, "RIGHT", -6, 0)
    editBox:SetHeight(20)
    editBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local statusText = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    statusText:SetPoint("BOTTOMLEFT",  f, "BOTTOMLEFT",  14, 12)
    statusText:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -100, 12)
    statusText:SetJustifyH("LEFT")
    statusText:SetText("")

    local confirmBtn = RCPL_CreateStyledButton(f, 80, 22, "Confirm")
    confirmBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -14, 10)

    confirmBtn:SetScript("OnClick", function()
        local raw = editBox:GetText()
        if not raw or raw:match("^%s*$") then
            statusText:SetText("|cFFFF4444No data entered.|r")
            return
        end

        -- Only the raid/party leader's import can ever reach anyone else
        -- (Modules/prioSync.lua's Broadcast() refuses to send a non-leader's
        -- data). Refuse to even save one locally here, rather than letting a
        -- non-leader end up looking at priority data nobody else in the raid
        -- will ever see.
        local sync = RCLootCouncil_PriorityLoot and RCLootCouncil_PriorityLoot:GetModule("RCPLPrioSync", true)
        if sync and not sync:IsLocalPlayerLeader() then
            -- Used to also report RCPL_DB.importedAt as "when %s already
            -- imported" -- but that's this *local* client's own last-import
            -- timestamp (whatever RCPL_DB happens to hold: a prior self-import
            -- or a stale sync), not the leader's, so it misattributed stale
            -- data to the wrong person whenever those two didn't match (#50).
            -- The leader's actual import time isn't available client-side, so
            -- just name the leader instead of guessing at a timestamp.
            local leader = sync:GetLeaderName() or "The raid/party leader"
            statusText:SetText(string.format(
                "|cFFFF4444Only the raid/party leader can import. (%s is currently the leader.)|r", leader))
            return
        end

        local jsonStr, decodeErr = Base64Decode(raw)
        if not jsonStr then
            statusText:SetText("|cFFFF4444Decode error: " .. (decodeErr or "unknown") .. "|r")
            return
        end

        local ok, decoded = pcall(function() return LibRCPLJSON:decode(jsonStr) end)
        if not ok or type(decoded) ~= "table" then
            statusText:SetText("|cFFFF4444JSON parse error. Check your export string.|r")
            return
        end

        local playerCount, priorityCount = RCPL_Data_SaveImportedData(decoded, "local")
        priorityCount = priorityCount or 0
        if playerCount == 0 and priorityCount == 0 then
            statusText:SetText("|cFFFF4444Import succeeded but contained no player or priority entries.|r")
        else
            -- Names the team (#99), so an officer can see whose data this is.
            local _, team = RCPL_Data_ShownTeam()
            local msg = string.format("Imported %s: %d player(s) and %d priority item(s).",
                team or "Unknown team", playerCount, priorityCount)
            statusText:SetText("|cFF00FF00" .. msg .. "|r")
            print("|cFF00FF00[RCLootCouncil_PriorityLoot]|r " .. msg)
            StaticPopup_Show("RCPL_RELOAD_AFTER_IMPORT")
            -- Share the freshly-imported data with the rest of the raid/party
            -- right away, so other officers/raiders don't each have to run
            -- their own /rcpl import separately (Modules/prioSync.lua).
            local broadcastSync = RCLootCouncil_PriorityLoot and RCLootCouncil_PriorityLoot:GetModule("RCPLPrioSync", true)
            if broadcastSync then broadcastSync:Broadcast("import") end
        end

        editBox:SetText("")
    end)

    f:SetScript("OnHide", function()
        editBox:SetText("")
        statusText:SetText("")
        editBox:ClearFocus()
    end)

    f.editBox    = editBox
    f.statusText = statusText
    f:Hide()
    return f
end

function RCPL_ShowImportFrame()
    if not importFrame then importFrame = CreateImportFrame() end
    if importFrame:IsShown() then
        importFrame:Hide()
    else
        importFrame:Show()
        importFrame.editBox:SetFocus()
    end
end
