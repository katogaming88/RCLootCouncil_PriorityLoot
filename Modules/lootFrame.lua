-- Modules\lootFrame.lua
-- Adds to RCLootCouncil's loot frame: on each item card a short line about the
-- local player ("Priority: 3rd  1.76%") and a button that opens "Wishes in this slot"
-- (#65). The frame itself, and the responses it sends, are left alone. The
-- data rules, including what a raider is never told, are in Data/db.lua.

local addon = LibStub("AceAddon-3.0"):GetAddon("RCLootCouncil", true)
if not addon then return end -- loot feature: needs RCLootCouncil
local RCPLAddon = addon:GetModule("RCLootCouncil_PriorityLoot")
local RCPLootFrame = RCPLAddon:NewModule("RCPLootFrame", "AceHook-3.0", "AceTimer-3.0")

-- Color for "On wishlist", past the places a raider is shown. Magenta means
-- nothing else on this row: not a rank color, not an item quality, and not the
-- cyan RCLootCouncil gives the item type beside it.
local WISHLIST_FALLBACK_COLOR = { r = 1.0, g = 0.4, b = 0.75 }

-- 4th and 5th are white here, not the voting frame's grey, which read as
-- disabled on the card (Kat, 2026-12-24).
local LOW_PLACE_COLOR = { r = 1.0, g = 1.0, b = 1.0 }

local ROW_HEIGHT = 24
local POPUP_WIDTH = 430

-- RCLootCouncil reuses entry widgets, so our pieces are kept per entry.
local extras = {}
local popup, openEntry
-- The popup starts open. Closing it with the arrow holds until the next loot frame.
local closedByUser = false

local function GetItemIDFromLink(link)
    return tonumber((link or ""):match("item:(%d+):"))
end

-- RCLootCouncil_wowaudit appends its own text to the item level line, so with
-- it loaded ours goes on a separate line below the card.
local function WowauditActive()
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        return C_AddOns.IsAddOnLoaded("RCLootCouncil_wowaudit")
    end
    return IsAddOnLoaded and IsAddOnLoaded("RCLootCouncil_wowaudit")
end

local function Hex(color)
    return string.format("%02x%02x%02x", math.floor(color.r * 255 + 0.5),
        math.floor(color.g * 255 + 0.5), math.floor(color.b * 255 + 0.5))
end

local function GainText(row)
    return row.gain and string.format("%.2f%%", row.gain) or ""
end

-- A shown place is 5 at most, so no 11th or 21st to special-case.
local function Ordinal(n)
    return n .. (({ "st", "nd", "rd" })[n] or "th")
end

local function PlaceText(row)
    if row.awarded then return "Awarded" end
    if row.place then return Ordinal(row.place) end
    return row.listed and "Wishlist" or ""
end

-- The line on the card, or nil when there is nothing to say about this drop.
local function LineText(wishes)
    local row = wishes and wishes.dropped
    if not row then return nil end
    local parts, color = {}, RCPL_Data_RankColor(99)
    if row.awarded then
        parts[#parts + 1] = "Awarded"
    elseif row.place then
        parts[#parts + 1] = "Priority: " .. Ordinal(row.place)
        color = row.place > 3 and LOW_PLACE_COLOR or RCPL_Data_RankColor(row.place)
    elseif row.listed then
        parts[#parts + 1] = "On wishlist"
        color = WISHLIST_FALLBACK_COLOR
    end
    if row.gain then parts[#parts + 1] = GainText(row) end
    if #parts == 0 then return nil end
    return "|cff" .. Hex(color) .. table.concat(parts, "  ") .. "|r"
end

local function HidePopup()
    if popup then popup:Hide() end
end

local function SetArrow(arrow, open)
    arrow.art:SetTexCoord(open and 1 or 0, open and 0 or 1, 0, 1)
end

local function BuildPopup()
    local S = RCPL_Style
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetWidth(POPUP_WIDTH)
    f:EnableMouse(true)
    f:Hide()
    S.Solid(f, S.C.surface):SetAllPoints()
    S.Outline(f, S.C.edge)

    f.title = S.Text(f, "GameFontHighlight")
    f.title:SetPoint("TOPLEFT", 12, -10)
    f.title:SetText("Wishes in this slot")
    f.sub = S.Text(f, "GameFontHighlightSmall")
    f.sub:SetPoint("LEFT", f.title, "RIGHT", 8, 0)
    f.sub:SetTextColor(unpack(S.C.muted))

    local function Head(text, anchor, x, justify)
        local fs = S.Text(f, "GameFontHighlightSmall", justify)
        fs:SetPoint(anchor, f, anchor, x, -32)
        fs:SetTextColor(unpack(S.C.muted))
        fs:SetText(text)
    end
    Head("Item", "TOPLEFT", 34, "LEFT")
    Head("Priority", "TOPRIGHT", -76, "RIGHT")
    Head("Sim", "TOPRIGHT", -12, "RIGHT")

    f.lines = {}
    f:SetScript("OnHide", function(self)
        if openEntry and extras[openEntry] then SetArrow(extras[openEntry].arrow, false) end
        openEntry = nil
        self:Hide() -- stays closed when the loot frame comes back
    end)
    return f
end

local function PopupLine(i)
    if popup.lines[i] then return popup.lines[i] end
    local S = RCPL_Style
    local line = CreateFrame("Frame", nil, popup)
    line:SetHeight(ROW_HEIGHT)
    line:SetPoint("TOPLEFT", 1, -48 - (i - 1) * ROW_HEIGHT)
    line:SetPoint("RIGHT", -1, 0)
    line:EnableMouse(true)
    line.on = S.Solid(line, S.C.navOn)
    line.on:SetAllPoints()
    line.num = S.Text(line, "GameFontHighlightSmall")
    line.num:SetPoint("LEFT", 8, 0)
    line.num:SetTextColor(unpack(S.C.muted))
    line.icon = line:CreateTexture(nil, "ARTWORK")
    line.icon:SetSize(18, 18)
    line.icon:SetPoint("LEFT", 22, 0)
    line.gain = S.Text(line, "GameFontHighlight", "RIGHT")
    line.gain:SetPoint("RIGHT", -11, 0)
    line.place = S.Text(line, "GameFontHighlight", "RIGHT")
    line.place:SetPoint("RIGHT", -75, 0)
    line.name = S.Text(line, "GameFontHighlight")
    line.name:SetPoint("LEFT", line.icon, "RIGHT", 7, 0)
    line:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:Show()
    end)
    line:SetScript("OnLeave", function() GameTooltip:Hide() end)
    popup.lines[i] = line
    return line
end

-- Name, quality color, icon and the Tier marker: a token (nothing to equip) or
-- a piece of a set, which the catalyst makes. Filled in once the item loads.
local function FillItem(line, itemID)
    line.itemID = itemID
    line.name:SetText("...")
    line.icon:SetTexture(nil)
    Item:CreateFromItemID(itemID):ContinueOnItemLoad(function()
        if line.itemID ~= itemID then return end
        local name, _, quality, _, _, _, _, _, equipLoc, texture, _, _, _, _, _, setID = C_Item.GetItemInfo(itemID)
        if not name then return end
        local _, _, _, hex = C_Item.GetItemQualityColor(quality or 4)
        local tier = (setID or equipLoc == "" or equipLoc == "INVTYPE_NON_EQUIP_IGNORE") and "  |cff5b9cf5Tier|r" or ""
        line.name:SetText("|c" .. hex .. name .. "|r" .. tier)
        line.icon:SetTexture(texture)
    end)
end

local function ShowPopup(entry)
    local wishes = extras[entry] and extras[entry].wishes
    if not wishes then return HidePopup() end
    popup = popup or BuildPopup()
    HidePopup()
    local track = RCPL_Data_TrackLabel(wishes.track)
    popup.sub:SetText(table.concat({ wishes.slot, track }, wishes.slot and track and ", " or ""))
    for i, row in ipairs(wishes.rows) do
        local line = PopupLine(i)
        line.on:SetShown(row == wishes.dropped)
        line.num:SetText(row.n)
        line.place:SetText(PlaceText(row))
        line.gain:SetText(GainText(row))
        line.gain:SetAlpha(row.stale and 0.5 or 1)
        -- The name takes what the two columns leave.
        line.name:SetWidth(POPUP_WIDTH - 190)
        FillItem(line, row.id)
        line:Show()
    end
    for i = #wishes.rows + 1, #popup.lines do popup.lines[i]:Hide() end
    popup:SetHeight(52 + #wishes.rows * ROW_HEIGHT)
    popup:SetParent(entry.frame:GetParent())
    popup:SetFrameStrata("DIALOG")
    popup:ClearAllPoints()
    popup:SetPoint("TOPLEFT", entry.frame, "TOPRIGHT", 2, 0)
    popup:Show()
    openEntry = entry
    SetArrow(extras[entry].arrow, true)
end

local function GetExtras(entry)
    if extras[entry] then return extras[entry] end
    local S = RCPL_Style
    local arrow = CreateFrame("Button", nil, entry.frame)
    arrow:SetHeight(16) -- width follows its label
    arrow:SetFrameLevel(entry.frame:GetFrameLevel() + 2)
    -- Solid blue with a count: a bare arrow was too easy to miss.
    S.Solid(arrow, S.C.blue):SetAllPoints()
    arrow.label = S.Text(arrow, "GameFontHighlightSmall")
    arrow.label:SetPoint("LEFT", 6, 0)
    arrow.label:SetTextColor(S.C.canvas[1], S.C.canvas[2], S.C.canvas[3])
    arrow.label:SetShadowOffset(0, 0)
    arrow.art = arrow:CreateTexture(nil, "ARTWORK")
    arrow.art:SetSize(10, 10)
    arrow.art:SetPoint("RIGHT", -4, 0)
    arrow.art:SetAtlas("common-icon-forwardarrow")
    arrow.art:SetDesaturated(true)
    arrow.art:SetVertexColor(unpack(S.C.canvas))
    arrow:SetScript("OnClick", function()
        closedByUser = openEntry == entry
        if closedByUser then HidePopup() else ShowPopup(entry) end
    end)
    arrow:Hide()

    local below = entry.frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    below:SetPoint("TOP", entry.frame, "BOTTOM", 0, 12)

    entry.frame:HookScript("OnHide", function()
        if openEntry == entry then HidePopup() end
    end)
    extras[entry] = { arrow = arrow, below = below }
    return extras[entry]
end

local function UpdateEntry(entry, item, playerName)
    if not entry.frame then return end
    local ex = GetExtras(entry)
    ex.below:SetText("")
    ex.arrow:Hide()
    ex.wishes = nil

    local itemID = item and GetItemIDFromLink(item.link)
    -- A tier token has no equip slot, so an empty one is not skipped.
    local wishes = itemID and RCPL_Data_SlotWishes(playerName, itemID, item.equipLoc, item.link)
    local text = LineText(wishes)
    local more = wishes and (#wishes.rows > 1 or (#wishes.rows == 1 and not wishes.dropped))
    local beside = WowauditActive()

    if beside then
        ex.below:SetText(text or "")
    elseif text and entry.itemLvl then
        -- RCLootCouncil's own Update has just reset this line (we hook after
        -- it), so appending cannot pile up.
        entry.itemLvl:SetText((entry.itemLvl:GetText() or "") .. "   " .. text)
    end

    if more then
        ex.wishes = wishes
        ex.arrow.label:SetText(#wishes.rows == 1 and "1 wish" or (#wishes.rows .. " wishes"))
        ex.arrow:SetWidth(ex.arrow.label:GetStringWidth() + 24)
        ex.arrow:ClearAllPoints()
        ex.arrow:SetPoint("LEFT", beside and ex.below or entry.itemLvl, "RIGHT", 6, 0)
        ex.arrow:Show()
    end

    if entry.bonuses and entry.itemLvl then
        entry.bonuses:ClearAllPoints()
        entry.bonuses:SetPoint("LEFT", (more and not beside) and ex.arrow or entry.itemLvl, "RIGHT",
            (more and not beside) and 4 or 1, 0)
    end

    -- RCLootCouncil sized the card before our text: widen it to fit. Its
    -- EntryManager:Update then gives every card the widest one's width.
    if entry.icon and entry.itemLvl and entry.width then
        local needed = 26 + entry.icon:GetWidth() + entry.itemLvl:GetStringWidth()
            + ((more and not beside) and ex.arrow:GetWidth() + 10 or 0)
            + (entry.bonuses and entry.bonuses:GetStringWidth() or 0)
        entry.width = math.max(entry.width, needed)
    end

    if openEntry == entry then
        if ex.wishes then ShowPopup(entry) else HidePopup() end
    end
end

-- Only one popup fits beside the stacked cards: the first card that has one.
local function OpenFirst(entries)
    if openEntry or closedByUser then return end
    for _, entry in ipairs(entries) do
        if extras[entry] and extras[entry].wishes then return ShowPopup(entry) end
    end
end

function RCPLootFrame:OnInitialize()
    local ok, rcLootFrame = pcall(function()
        return addon:GetModule("RCLootFrame")
    end)
    if not ok or not rcLootFrame then return end

    local playerName = UnitName("player")
    local realm = GetRealmName()
    if realm and realm ~= "" then playerName = playerName .. "-" .. realm end

    local function Run(entry, item)
        local done, err = pcall(UpdateEntry, entry, item, playerName)
        if not done then RCPL_Log.error("loot frame: %s", tostring(err)) end
    end

    -- Runs after the cards are laid out, including after one is answered.
    self:SecureHook(rcLootFrame.EntryManager, "Update", function(em)
        local done, err = pcall(OpenFirst, em.entries)
        if not done then RCPL_Log.error("loot frame: %s", tostring(err)) end
    end)
    self:SecureHook(rcLootFrame, "OnDisable", function() closedByUser = false end)

    self:SecureHook(rcLootFrame.EntryManager, "GetEntry", function(em, item)
        local entry = em.entries[item]
        if type(entry) ~= "table" then return end

        -- Hook each entry's own Update once, to run after each native text
        -- reset. Entries are recycled, so read e.item: a closure over `item`
        -- would show the widget's first item forever (a raider saw "3rd" on a
        -- drop they were 14th on). A restored entry's Update runs inside
        -- GetEntry and so already reaches the hook; only a brand-new entry,
        -- updated before we could hook it, is run here.
        if not self:IsHooked(entry, "Update") then
            self:SecureHook(entry, "Update", function(e) Run(e, e.item) end)
            Run(entry, item)
        end
    end)
end
