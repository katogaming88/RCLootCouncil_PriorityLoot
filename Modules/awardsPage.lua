-- Modules\awardsPage.lua
-- The Season awards page of the Raid Hub window (addon #113, part of #27), in
-- place of the old /rcpl awards window: one row per item with who got it,
-- a search by item or raider, and "Remove award" for the raiders checked.

local PAD = 18
local ITEM_W = 300   -- the item column; raiders flow to the right of it
local CHOICE_H = 22

local function ShortName(full) return (full:match("^([^%-]+)")) or full end

local function ColoredName(full)
    local cls = select(2, UnitClass(full)) or select(2, UnitClass(ShortName(full)))
    local cc = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
    return cc and ("|c" .. cc.colorStr .. ShortName(full) .. "|r") or ShortName(full)
end

-- The awards that match a search, as { id, link, name, players = { names } }
-- sorted by item id. The search matches the item's name or a raider's name;
-- a raider match keeps only that raider's lines on the item.
function RCPL_AwardsPage_Rows(awarded, filter)
    filter = (filter or ""):lower()
    local rows = {}
    for id, players in pairs(type(awarded) == "table" and awarded or {}) do
        local link, names = nil, {}
        for who, stored in pairs(players) do
            names[#names + 1] = who
            if type(stored) == "string" then link = stored end
        end
        table.sort(names)
        local name = link and link:match("%[(.-)%]") or nil
        if filter == "" or (name and name:lower():find(filter, 1, true)) or tostring(id):find(filter, 1, true) then
            rows[#rows + 1] = { id = id, link = link, name = name, players = names }
        else
            local keep = {}
            for _, who in ipairs(names) do
                if ShortName(who):lower():find(filter, 1, true) then keep[#keep + 1] = who end
            end
            if #keep > 0 then rows[#rows + 1] = { id = id, link = link, name = name, players = keep } end
        end
    end
    table.sort(rows, function(a, b) return (tonumber(a.id) or 0) < (tonumber(b.id) or 0) end)
    return rows
end

-- The item as shown: its link in its quality color. An award recorded by
-- hand (/rcpl award) stored the link without the color part, so the color
-- comes from the game's item info when the stored link has none.
local function ItemText(e)
    if not e.link then return "|cFF8c99abitem:" .. e.id .. "|r" end
    if e.link:find("^|c") then return e.link end
    local quality = select(3, C_Item.GetItemInfo(tonumber(e.id) or 0))
    if not quality then
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(tonumber(e.id) or 0) end
        return e.link
    end
    local r, g, b = C_Item.GetItemQualityColor(quality)
    return string.format("|cFF%02x%02x%02x%s|r", r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5, e.link)
end

StaticPopupDialogs["RCPL_REMOVE_AWARDS"] = {
    text = "Remove %d award(s)?",
    button1 = "Remove", button2 = "Cancel",
    OnAccept = function(_, data) if data then data() end end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

RCPL_HubPages.awards = function(page)
    local S = RCPL_Style
    local C = S.C
    local checked, nChecked = {}, 0   -- "itemID|player" -> { id, who }

    local title = S.Text(page, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", PAD, -14)
    title:SetTextColor(unpack(C.text))
    title:SetText("Season awards")
    local sub = S.Text(page, "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetTextColor(unpack(C.muted))

    local remove = S.Button(page, 130, 28, "Remove award", true)
    remove:SetPoint("TOPRIGHT", -PAD, -14)

    local search = CreateFrame("EditBox", nil, page)
    search:SetPoint("TOPLEFT", PAD, -66)
    search:SetSize(300, 26)
    S.Solid(search, C.canvas):SetAllPoints()
    S.Outline(search, C.edge)
    search:SetFontObject(ChatFontNormal)
    search:SetTextInsets(8, 8, 0, 0)
    search:SetAutoFocus(false)
    search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    local hint = S.Text(search, "GameFontHighlightSmall")
    hint:SetPoint("LEFT", 8, 0)
    hint:SetTextColor(unpack(C.muted))
    hint:SetText("Search item or raider")

    local empty = S.Text(page, "GameFontHighlight")
    empty:SetPoint("TOPLEFT", PAD, -110)
    empty:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
    empty:SetWordWrap(true)
    empty:SetTextColor(unpack(C.muted))

    local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", PAD, -106)
    scroll:SetPoint("BOTTOMRIGHT", -PAD - 12, PAD)
    S.StyleScrollBar(scroll)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll:SetScript("OnSizeChanged", function(_, w)
        content:SetWidth(w)
        if page.Refresh then page.Refresh() end   -- the raider wrap depends on the width
    end)

    local rows, choices = {}, {}   -- pools
    local function Row(i)
        if not rows[i] then
            local r = CreateFrame("Frame", nil, content)
            r:SetPoint("RIGHT", content, "RIGHT")
            -- The item is a real link: hover for its tooltip, shift-click to
            -- put it in chat.
            local b = CreateFrame("Button", nil, r)
            b:SetPoint("TOPLEFT", 2, -4)
            b:SetSize(ITEM_W - 10, 20)
            r.item = S.Text(b, "GameFontHighlight")
            r.item:SetPoint("LEFT")
            r.item:SetWidth(ITEM_W - 10)
            b:SetScript("OnEnter", function(self)
                if not self.hyperlink then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(self.hyperlink)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            b:SetScript("OnClick", function(self)
                if self.fullLink and HandleModifiedItemClick then HandleModifiedItemClick(self.fullLink) end
            end)
            r.itemBtn = b
            local line = S.Solid(r, C.line, "BORDER")
            line:SetPoint("BOTTOMLEFT")
            line:SetPoint("BOTTOMRIGHT")
            line:SetHeight(1)
            rows[i] = r
        end
        return rows[i]
    end
    local nextChoice
    local function Choice(parent)
        nextChoice = nextChoice + 1
        local c = choices[nextChoice]
        if not c then
            c = S.Choice(parent, "", false, function(self)
                local k = self.key
                if checked[k] then
                    checked[k] = nil
                    nChecked = nChecked - 1
                else
                    checked[k] = { id = self.id, who = self.who }
                    nChecked = nChecked + 1
                end
                self:SetOn(checked[k] ~= nil)
                remove:SetEnabled(nChecked > 0)
            end)
            choices[nextChoice] = c
        end
        c:SetParent(parent)
        return c
    end

    function page.Refresh()
        local awarded = type(RCPL_DB) == "table" and RCPL_DB.awarded or {}
        local total, items = 0, 0
        for _, players in pairs(type(awarded) == "table" and awarded or {}) do
            items = items + 1
            for _ in pairs(players) do total = total + 1 end
        end
        sub:SetText(total == 0 and "No awards recorded this season."
            or string.format("%d award%s across %d item%s", total, total == 1 and "" or "s", items, items == 1 and "" or "s"))

        local text = strtrim(search:GetText() or "")
        hint:SetShown(text == "")
        local list = RCPL_AwardsPage_Rows(awarded, text)
        empty:SetShown(#list == 0)
        scroll:SetShown(#list > 0)
        if total == 0 then
            empty:SetText("Awards are recorded when the master looter gives out loot. /rcpl award <player> <item> records one by hand.")
        else
            empty:SetText("Nothing matches that search.")
        end

        local width = (content:GetWidth() > 1 and content:GetWidth() or 700) - ITEM_W - 4
        local y = 0
        nextChoice = 0
        for i, e in ipairs(list) do
            local r = Row(i)
            r.item:SetText(ItemText(e))
            r.itemBtn.hyperlink = (e.link and e.link:match("|H(item:[^|]+)|h")) or ("item:" .. e.id)
            r.itemBtn.fullLink = ItemText(e)
            -- Raiders flow left to right, wrapping when the row is full.
            local x, line = 0, 0
            for _, who in ipairs(e.players) do
                local c = Choice(r)
                local k = e.id .. "|" .. who
                c.key, c.id, c.who = k, e.id, who
                c.label:SetText(ColoredName(who))
                c:SetWidth(22 + c.label:GetStringWidth())
                if x > 0 and x + c:GetWidth() > width then x, line = 0, line + 1 end
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", r, "TOPLEFT", ITEM_W + x, -6 - line * CHOICE_H)
                c:SetOn(checked[k] ~= nil)
                c:Show()
                x = x + c:GetWidth() + 14
            end
            local h = 12 + (line + 1) * CHOICE_H
            r:SetHeight(h)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
            r:SetPoint("RIGHT", content, "RIGHT")
            r:Show()
            y = y + h
        end
        for i = #list + 1, #rows do rows[i]:Hide() end
        for i = nextChoice + 1, #choices do choices[i]:Hide() end
        content:SetHeight(math.max(1, y))
        remove:SetEnabled(nChecked > 0)
    end

    -- A new search clears the checks, so nothing hidden by it can be removed.
    search:SetScript("OnTextChanged", function()
        wipe(checked)
        nChecked = 0
        page.Refresh()
    end)
    remove:SetScript("OnClick", function()
        local picked = {}
        for _, v in pairs(checked) do picked[#picked + 1] = v end
        StaticPopup_Show("RCPL_REMOVE_AWARDS", #picked, nil, function()
            for _, v in ipairs(picked) do RCPL_Data_UnmarkAwarded(v.who, v.id) end
            wipe(checked)
            nChecked = 0
            page.Refresh()
        end)
    end)
    page:SetScript("OnHide", function() wipe(checked); nChecked = 0 end)
    -- Item names and colors the game was still loading arrive here.
    page:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    page:SetScript("OnEvent", function() if page:IsVisible() then page.Refresh() end end)
end
