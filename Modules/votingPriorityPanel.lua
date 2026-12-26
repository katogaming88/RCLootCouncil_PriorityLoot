-- Modules\votingPriorityPanel.lua
-- Side panel attached to the officer voting frame, showing the full saved
-- priority order (every ranked player, both tracks) for whichever item is
-- currently selected in the session -- unlike the "Priority" column
-- (Modules/votingFrame.lua), which only shows the local candidates'
-- individual ranks, this shows the complete list at a glance.

local addon = LibStub("AceAddon-3.0"):GetAddon("RCLootCouncil", true)
if not addon then return end -- loot feature: needs RCLootCouncil
local RCVotingFrame = addon:GetModule("RCVotingFrame")
local RCPLAddon = addon:GetModule("RCLootCouncil_PriorityLoot")
local RCPLVotingPanel = RCPLAddon:NewModule("RCPLVotingPriorityPanel", "AceTimer-3.0", "AceEvent-3.0")

local ROW_H     = 20
local CONTENT_W = 240
local PAD       = 8

local panel
local currentSession = 1
local linePool = {}

local function GetOrCreateLine(i)
    if not linePool[i] then
        local fs = panel.content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetJustifyH("LEFT")
        fs:SetWidth(CONTENT_W - PAD * 2)
        linePool[i] = fs
    end
    return linePool[i]
end

local function ColorHex(color)
    return string.format(
        "%02x%02x%02x",
        math.floor(color.r * 255 + 0.5),
        math.floor(color.g * 255 + 0.5),
        math.floor(color.b * 255 + 0.5)
    )
end

local function Build()
    -- Same look as the voting window (Modules/voteWindow.lua): dark slate
    -- background, thin outline, a header strip with the blue accent line.
    local S = RCPL_Style
    local C = S.C
    panel = CreateFrame("Frame", "RCPLVotingPriorityPanel", RCVotingFrame.frame)
    panel:SetSize(CONTENT_W + 20, 340)
    panel:SetPoint("TOPLEFT", RCVotingFrame.frame, "TOPRIGHT", 8, 0)
    S.Solid(panel, C.canvas):SetAllPoints()
    S.Outline(panel, C.line)
    panel:SetFrameStrata(RCVotingFrame.frame:GetFrameStrata())
    panel:Hide()

    local header = S.Solid(panel, C.surface, "ARTWORK")
    header:SetPoint("TOPLEFT", 1, -1); header:SetPoint("TOPRIGHT", -1, -1); header:SetHeight(32)
    local accent = S.Solid(panel, C.blue, "OVERLAY")
    accent:SetPoint("TOPLEFT", header, "BOTTOMLEFT"); accent:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT"); accent:SetHeight(1)

    local titleText = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    titleText:SetPoint("LEFT", header, "LEFT", 12, 0)
    titleText:SetText("Full Priority Order")
    titleText:SetTextColor(unpack(C.text))
    panel.titleText = titleText

    local itemText = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    itemText:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 12, -8)
    itemText:SetWidth(CONTENT_W - 4)
    itemText:SetJustifyH("LEFT")
    panel.itemText = itemText

    local scrollFrame = CreateFrame("ScrollFrame", "RCPLVotingPriorityPanelScroll", panel, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -58)
    scrollFrame:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -24, 10)
    S.StyleScrollBar(scrollFrame)
    scrollFrame:EnableMouseWheel(true)
    scrollFrame:SetScript("OnMouseWheel", function(self, delta)
        local cur = self:GetVerticalScroll()
        local maxScroll = math.max(0, panel.content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(maxScroll, cur - delta * ROW_H * 3)))
    end)
    panel.scrollFrame = scrollFrame

    local content = CreateFrame("Frame", nil, scrollFrame)
    content:SetWidth(CONTENT_W)
    content:SetHeight(1)
    scrollFrame:SetScrollChild(content)
    panel.content = content
end

local function ShortName(fullName)
    return (fullName:match("^([^%-]+)")) or fullName
end

local function Refresh()
    if not panel or not panel:IsShown() then return end

    for _, fs in ipairs(linePool) do fs:Hide() end

    local wishlist = RCPL_Data_IsWishlist()
    panel.titleText:SetText(wishlist and "Who wants this" or "Full Priority Order")
    local nothing = wishlist and "Nobody marked this item." or "No saved priority order for this item."

    local lootTable = addon:GetLootTable()
    local entry = lootTable and lootTable[currentSession]
    if not entry or not entry.itemID then
        panel.itemText:SetText("|cFF999999No item selected|r")
        panel.content:SetHeight(1)
        return
    end

    local itemName = C_Item.GetItemInfo(entry.itemID)
    panel.itemText:SetText(itemName and ("|cFFe6ebf2" .. itemName .. "|r") or ("Item #" .. entry.itemID))

    local itemPriority = type(RCPL_DB) == "table" and type(RCPL_DB.priority) == "table"
        and RCPL_DB.priority[tostring(entry.itemID)]

    local lines = {}
    local function add(text)
        lines[#lines + 1] = text
    end

    if type(itemPriority) ~= "table" then
        add("|cFF999999" .. nothing .. "|r")
    else
        -- Lead with whichever track this specific drop actually is, when
        -- it's resolvable -- an officer looking at a Mythic drop cares about
        -- the Mythic list first, not whichever track happens to be listed
        -- first. Falls back to the fixed Heroic-then-Mythic order when the
        -- track can't be determined (e.g. /rc test's synthetic item links).
        local dropTrack = RCPL_Data_CurrentTrack(entry.link)
        local trackOrder = { "H", "M" }
        if dropTrack == "M" then
            trackOrder = { "M", "H" }
        end

        -- Short names of this item's candidates, so ranked players who
        -- aren't in the raid can be marked instead of read as contenders.
        local rcEntry = RCVotingFrame:GetLootTable()[currentSession]
        local present = {}
        for name in pairs(rcEntry and rcEntry.candidates or {}) do
            present[ShortName(name)] = true
        end

        local any = false
        for _, trackKey in ipairs(trackOrder) do
            local list = itemPriority[trackKey]
            if type(list) ~= "table" then list = {} end
            local sideLabel, sideNames = RCPL_Data_Sidegrade(itemPriority, trackKey)
            local marks = wishlist and RCPL_Data_Marks(itemPriority, trackKey) or {}
            if #list > 0 or sideNames or #marks > 0 then
                any = true
                local label = RCPL_Data_TrackLabel(trackKey) or trackKey
                if trackKey == dropTrack then
                    -- Blue accent instead of the muted heading color so the
                    -- track that actually matters for this drop pops out
                    -- immediately instead of reading as just another list.
                    add("|cFF5b9cf5" .. label .. " (this drop):|r")
                else
                    add("|cFF8c99ab" .. label .. ":|r")
                end
                for rank, playerName in ipairs(list) do
                    local hex = ColorHex(RCPL_Data_RankColor(rank))
                    -- Loot-council-only context (this whole panel is part of
                    -- the officer voting frame) -- shows whether this rank
                    -- is the player's real wishlist BiS pick vs. a
                    -- lower-tier Good/OK pick vs. not wishlist-backed at all
                    -- (no tag), instead of a bare rank number that reads the
                    -- same for all three (#760).
                    local statusLabel = RCPL_Data_WishlistStatusLabel(itemPriority, trackKey, playerName)
                    local statusSuffix = statusLabel and (" |cFF999999(" .. statusLabel .. ")|r") or ""
                    if next(present) and not present[ShortName(playerName)] then
                        add("  |cFF666666" .. rank .. ". " .. ShortName(playerName) .. " - not in group|r")
                    else
                        add("  |cFF" .. hex .. rank .. ". " .. ShortName(playerName) .. "|r" .. statusSuffix)
                    end
                end
                -- A Wishlist team (#79): a heading per mark, then who made it.
                local lastLabel
                for _, mark in ipairs(marks) do
                    if mark.label ~= lastLabel then
                        lastLabel = mark.label
                        add("  |cFF999999" .. mark.label .. ":|r")
                    end
                    local away = next(present) and not present[ShortName(mark.name)]
                    add("    |cFF" .. ((away or mark.has) and "666666" or "e6ebf2") .. ShortName(mark.name)
                        .. (mark.has and " - has it" or "") .. (away and " - not in group" or "") .. "|r")
                end
                -- Unranked Sidegrade raiders (WGA-Raid-Hub#1553), so the
                -- council can still favor them over a Pass.
                -- The label on its own line, then one raider per line like
                -- the ranked list, so a long list wraps tidily (#104).
                if sideNames then
                    add("  |cFF999999" .. sideLabel .. ":|r")
                    for _, playerName in ipairs(sideNames) do
                        if next(present) and not present[ShortName(playerName)] then
                            add("    |cFF666666" .. ShortName(playerName) .. "|r")
                        else
                            add("    |cFFe6ebf2" .. ShortName(playerName) .. "|r")
                        end
                    end
                end
                add("")
            end
        end
        if not any then
            add("|cFF999999" .. nothing .. "|r")
        end
    end

    local y = -PAD
    for i, text in ipairs(lines) do
        local fs = GetOrCreateLine(i)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", panel.content, "TOPLEFT", PAD, y)
        fs:SetText(text)
        fs:Show()
        y = y - math.max(ROW_H, fs:GetStringHeight())
    end
    panel.content:SetHeight(math.max(1, -y + PAD))
    panel.scrollFrame:SetVerticalScroll(0)
end

function RCPLVotingPanel:OnInitialize()
    if not RCVotingFrame.frame then
        return self:ScheduleTimer("OnInitialize", 0.5)
    end
    Build()

    -- Show/hide together with the voting frame itself -- tracked via the
    -- underlying Blizzard frame's own OnShow/OnHide script rather than
    -- SecureHook-ing RCVotingFrame:Show()/:Hide() (the Ace3 module wrapper
    -- methods). A method hook only fires when that specific method gets
    -- called, and RCVotingFrame:Show() has its own internal guard
    -- (`if self.frame and lootTable[session] then ... else print "No
    -- session running" end`) that can leave the real frame hidden even
    -- though :Show() was called (SecureHook still fires our handler
    -- unconditionally afterward) -- confirmed live: the panel sometimes
    -- failed to reappear after a raid lead/Master Looter handoff (in
    -- current retail, RCLootCouncil treats these as the same thing, so a
    -- lead pass forces its own ML/session-state resync). OnShow/OnHide
    -- fire for every real visibility change to the frame no matter which
    -- internal code path caused it, so this can't drift out of sync with
    -- what's actually on screen the way a method hook can.
    RCVotingFrame.frame:HookScript("OnShow", function() RCPL_VotingPanel_AttachTo(RCVotingFrame.frame) end)

    -- RCSessionChangedPre is delivered before RCVotingFrame's own session
    -- index updates, but it passes the new session number as the message
    -- argument, so reading that directly (not RCVotingFrame's internal
    -- state) is safe -- same approach Modules/votingFrame.lua's Priority
    -- column already uses.
    self:RegisterMessage("RCSessionChangedPre", function(_, s)
        currentSession = s or 1
        Refresh()
    end)

    -- Covers the addon loading (or /reload happening) while a session is
    -- already running -- our Show/Hide hooks only fire on the *next* call,
    -- so without this the panel would stay hidden despite the voting frame
    -- already being visible.
    if RCVotingFrame.frame:IsShown() then
        RCPL_VotingPanel_AttachTo(RCVotingFrame.frame)
    end
end

-- Redraws the panel after the group's team or data changed (#99).
function RCPL_VotingPanel_Refresh()
    Refresh()
end

-- Docks the panel to the right of whichever voting window just opened --
-- RCLootCouncil's or ours (Modules/voteWindow.lua). Parenting it to that
-- window means it hides with it, with no OnHide hook needed.
function RCPL_VotingPanel_AttachTo(host)
    if not panel then return end
    panel:SetParent(host)
    panel:SetFrameStrata(host:GetFrameStrata())
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", host, "TOPRIGHT", 8, 0)
    panel:Show()
    Refresh()
end
