-- Modules\prioPage.lua
-- The Priority order page of the Raid Hub window (#111, part of #27), in
-- place of the old /rcpl prio window: items down the left, the chosen
-- item's Heroic and Mythic order on the right, a tab per saved team, and a
-- way to choose which team's order the raid uses.
--
-- Who sees what is unchanged: the loot council and master looter see every
-- raider's place; everyone else sees only their own, unless the council
-- turned on "Raiders see the whole order" for that team (Settings page),
-- which reaches raiders with the leader's sync.

local RCPLAddon = RCLootCouncil_PriorityLoot
local S = RCPL_Style
local C = S.C

local PAD    = 14
local LIST_W = 300
local ROW_H  = 40
local LINE_H = 24
local TRACKS = { "H", "M" }

local BLUE = "5b9cf5"   -- C.blue

local function ShortName(full) return (full:match("^([^%-]+)")) or full end

local function MyFullName()
    local rc = RCPLAddon.rc
    if rc and rc.Utils then return rc.Utils:UnitName("player") end
    return (UnitName("player") or "") .. "-" .. (GetNormalizedRealmName() or "")
end

-- A name in its class color when the game knows them (in the group),
-- plain otherwise. Names show without their realm (Kat, 2026-12-22).
local classCache = {}
local function ColoredName(full)
    local short = ShortName(full)
    local cls = classCache[full]
    if cls == nil then
        cls = select(2, UnitClass(full)) or select(2, UnitClass(short)) or false
        classCache[full] = cls
    end
    local cc = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
    return cc and ("|c" .. cc.colorStr .. short .. "|r") or short
end

local function Matches(needle, hay)
    return needle == "" or (hay ~= nil and hay:lower():find(needle, 1, true) ~= nil)
end

-- Choosing the raid's team: the group leader (or anyone not in a group).
-- The leader's choice reaches the group with their sync, which every
-- raider on that team follows (prioSync.lua). Public for the header's
-- Raid team menu (hubWindow.lua).
function RCPL_CanChooseRaidTeam()
    local sync = RCPLAddon:GetModule("RCPLPrioSync", true)
    if not sync or not (IsInRaid() or IsInGroup()) then return true end
    return sync:IsLocalPlayerLeader()
end

function RCPL_UseTeamForRaid(key)
    if not RCPL_CanChooseRaidTeam() or not RCPL_Data_ShowTeam(key) then return end
    local sync = RCPLAddon:GetModule("RCPLPrioSync", true)
    local sent = sync ~= nil and (IsInRaid() or IsInGroup()) and sync:Broadcast("raid team chosen") == true
    local _, name = RCPL_Data_ShownTeam()
    print(string.format("|cFF00FF00[RCPL]|r The raid uses %s's priority order%s.",
        tostring(name), sent and ", sent to the group" or ""))
    if RCPL_VotingPanel_Refresh then RCPL_VotingPanel_Refresh() end
    if RCPL_HubRefresh then RCPL_HubRefresh() end
end

RCPL_HubPages.prio = function(page)
    local viewKey      -- the tab looked at; nil = the raid's team
    local selected     -- item id string on the right
    local pending = {} -- item ids waiting on the game's item cache

    page:SetScript("OnHide", function() viewKey, selected = nil, nil end)

    --------------------------------------------------------------------
    -- Tabs
    --------------------------------------------------------------------
    local tabRow = CreateFrame("Frame", nil, page)
    tabRow:SetPoint("TOPLEFT")
    tabRow:SetPoint("TOPRIGHT")
    tabRow:SetHeight(36)
    local tabRule = S.Solid(tabRow, C.line, "BORDER")
    tabRule:SetPoint("BOTTOMLEFT")
    tabRule:SetPoint("BOTTOMRIGHT")
    tabRule:SetHeight(1)
    local tabs = {}

    -- Notice when looking at another team than the raid's.
    local notice = CreateFrame("Frame", nil, page)
    notice:SetPoint("TOPLEFT", 0, -36)
    notice:SetPoint("TOPRIGHT", 0, -36)
    notice:SetHeight(40)
    S.Solid(notice, C.raised):SetAllPoints()
    local noticeText = S.Text(notice, "GameFontHighlight")
    noticeText:SetPoint("LEFT", PAD, 0)
    noticeText:SetTextColor(unpack(C.text))
    local useBtn = S.Button(notice, 220, 26, "", true)
    useBtn:SetPoint("RIGHT", -PAD, 0)
    useBtn:SetScript("OnClick", function()
        local key = viewKey
        viewKey = nil
        RCPL_UseTeamForRaid(key)
        page.Refresh()
    end)

    --------------------------------------------------------------------
    -- Left: search + item list
    --------------------------------------------------------------------
    local left = CreateFrame("Frame", nil, page)
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(LIST_W)
    local leftRule = S.Solid(left, C.line, "BORDER")
    leftRule:SetPoint("TOPRIGHT")
    leftRule:SetPoint("BOTTOMRIGHT")
    leftRule:SetWidth(1)

    local search = CreateFrame("EditBox", nil, left)
    search:SetPoint("TOPLEFT", PAD, -12)
    search:SetPoint("TOPRIGHT", -PAD, -12)
    search:SetHeight(26)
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

    local count = S.Text(left, "GameFontHighlightSmall")
    count:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -6)
    count:SetPoint("RIGHT", left, "RIGHT", -PAD, 0)
    count:SetTextColor(unpack(C.muted))

    local listScroll = CreateFrame("ScrollFrame", nil, left, "UIPanelScrollFrameTemplate")
    listScroll:SetPoint("TOPLEFT", 6, -64)
    listScroll:SetPoint("BOTTOMRIGHT", -14, 8)
    S.StyleScrollBar(listScroll)
    local list = CreateFrame("Frame", nil, listScroll)
    list:SetSize(LIST_W - 20, 1)
    listScroll:SetScrollChild(list)
    local rows = {}

    local function ItemIcon(parent, size)
        local border = parent:CreateTexture(nil, "BORDER")
        border:SetSize(size, size)
        local icon = parent:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", border, "TOPLEFT", 2, -2)
        icon:SetPoint("BOTTOMRIGHT", border, "BOTTOMRIGHT", -2, 2)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        return border, icon
    end

    local function Row(i)
        if rows[i] then return rows[i] end
        local r = CreateFrame("Button", nil, list)
        r:SetSize(LIST_W - 20, ROW_H)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
        r.bg = S.Solid(r, C.navOn)
        r.bg:SetAllPoints()
        local hl = r:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.05)
        r.border, r.icon = ItemIcon(r, 28)
        r.border:SetPoint("LEFT", 8, 0)
        r.right = S.Text(r, "GameFontHighlightSmall", "RIGHT")
        r.right:SetPoint("RIGHT", -8, 0)
        r.name = S.Text(r, "GameFontHighlight")
        r.name:SetPoint("TOPLEFT", r.border, "TOPRIGHT", 8, -1)
        r.name:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
        r.slot = S.Text(r, "GameFontHighlightSmall")
        r.slot:SetPoint("BOTTOMLEFT", r.border, "BOTTOMRIGHT", 8, 1)
        r.slot:SetTextColor(unpack(C.muted))
        r:SetScript("OnClick", function(self)
            selected = self.id
            page.Refresh()
        end)
        rows[i] = r
        return r
    end

    --------------------------------------------------------------------
    -- Right: the chosen item and its order
    --------------------------------------------------------------------
    local right = CreateFrame("Frame", nil, page)
    right:SetPoint("BOTTOMRIGHT")
    right:SetPoint("LEFT", left, "RIGHT")

    local head = CreateFrame("Frame", nil, right)
    head:SetPoint("TOPLEFT", PAD + 4, -14)
    head:SetPoint("TOPRIGHT", -PAD, -14)
    head:SetHeight(40)
    local bigBorder, bigIcon = ItemIcon(head, 40)
    bigBorder:SetPoint("LEFT")
    head:EnableMouse(true)
    head:SetScript("OnEnter", function(self)
        if not selected then return end
        GameTooltip:SetOwner(self, "ANCHOR_NONE")
        GameTooltip:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -4)
        GameTooltip:SetItemByID(tonumber(selected))
        GameTooltip:Show()
    end)
    head:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local itemName = S.Text(head, "GameFontNormalLarge")
    itemName:SetPoint("TOPLEFT", bigBorder, "TOPRIGHT", 10, -2)
    itemName:SetPoint("RIGHT", head, "RIGHT")
    local itemSlot = S.Text(head, "GameFontHighlightSmall")
    itemSlot:SetPoint("BOTTOMLEFT", bigBorder, "BOTTOMRIGHT", 10, 2)
    itemSlot:SetTextColor(unpack(C.muted))
    local headRule = S.Solid(right, C.line, "BORDER")
    headRule:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -12)
    headRule:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -12)
    headRule:SetHeight(1)

    local detailScroll = CreateFrame("ScrollFrame", nil, right, "UIPanelScrollFrameTemplate")
    detailScroll:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -20)
    detailScroll:SetPoint("BOTTOMRIGHT", -PAD - 10, 10)
    S.StyleScrollBar(detailScroll)
    local detail = CreateFrame("Frame", nil, detailScroll)
    detail:SetSize(380, 1)
    detailScroll:SetScrollChild(detail)

    local cols = {}
    for i, track in ipairs(TRACKS) do
        local col = { lines = {} }
        col.title = S.Text(detail, "GameFontHighlightSmall")
        col.title:SetPoint("TOPLEFT", (i - 1) * 200, 0)
        col.title:SetTextColor(unpack(C.muted))
        col.title:SetText(string.upper(RCPL_Data_TrackLabel(track) or track))
        col.x = (i - 1) * 200
        cols[track] = col
    end
    local function ColLine(col, n)
        local l = col.lines[n]
        if not l then
            l = {}
            l.rule = S.Solid(detail, C.line, "BORDER")
            l.rule:SetSize(180, 1)
            l.rule:SetPoint("TOPLEFT", col.x, -18 - (n - 1) * LINE_H)
            l.rank = S.Text(detail, "GameFontHighlight")
            l.rank:SetPoint("TOPLEFT", col.x, -18 - (n - 1) * LINE_H - 6)
            l.text = S.Text(detail, "GameFontHighlight")
            l.text:SetPoint("TOPLEFT", col.x + 28, -18 - (n - 1) * LINE_H - 6)
            l.text:SetWidth(168)  -- fits a name, its mark and "has it" (#79)
            col.lines[n] = l
        end
        return l
    end
    local function HideCol(col, from)
        for n = from, #col.lines do
            local l = col.lines[n]
            l.rule:Hide(); l.rank:Hide(); l.text:Hide()
        end
    end
    local function SetLine(col, n, rankText, rankColor, text)
        local l = ColLine(col, n)
        l.rule:Show(); l.rank:Show(); l.text:Show()
        l.rank:SetText(rankText)
        l.rank:SetTextColor(unpack(rankColor))
        l.text:SetText(text)
    end

    -- Empty state: no data at all for the team.
    local empty = S.Text(page, "GameFontHighlight")
    empty:SetTextColor(unpack(C.muted))
    local emptyBtn = S.Button(page, 200, 26, "Go to Priority data")
    emptyBtn:SetPoint("TOPLEFT", empty, "BOTTOMLEFT", 0, -12)
    emptyBtn:SetScript("OnClick", function() RCPL_ShowHub("data") end)

    page:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    page:SetScript("OnEvent", function(_, _, itemID, ok)
        if ok and pending[itemID] and page:IsVisible() then page.Refresh() end
    end)
    search:SetScript("OnTextChanged", function(self)
        hint:SetShown(self:GetText() == "")
        if page:IsVisible() then page.Refresh() end
    end)

    --------------------------------------------------------------------
    -- Refresh
    --------------------------------------------------------------------
    function page.Refresh()
        wipe(pending)
        wipe(classCache)
        local raidKey, raidName = RCPL_Data_ShownTeam()
        if viewKey and (viewKey == raidKey or not RCPL_Data_Team(viewKey)) then viewKey = nil end
        local shownKey = viewKey or raidKey
        local src = viewKey and RCPL_Data_Team(viewKey) or RCPL_DB
        local rc = RCPLAddon.rc
        local council = rc ~= nil and (rc.isCouncil or rc.isMasterLooter)
        local full = council or (type(src) == "table" and src.showAll == true)
        local wishlist = RCPL_Data_IsWishlist(src)   -- marks in place of places (#79)

        -- Tabs
        local x = PAD
        local teams = RCPL_Data_Teams()
        for i, team in ipairs(teams) do
            local t = tabs[i]
            if not t then
                t = CreateFrame("Button", nil, tabRow)
                t:SetHeight(36)
                t.label = S.Text(t, "GameFontHighlight")
                t.label:SetPoint("LEFT")
                t.line = S.Solid(t, C.blue, "ARTWORK")
                t.line:SetPoint("BOTTOMLEFT")
                t.line:SetPoint("BOTTOMRIGHT")
                t.line:SetHeight(2)
                t:SetScript("OnClick", function(self)
                    viewKey = self.key
                    selected = nil
                    page.Refresh()
                end)
                tabs[i] = t
            end
            t.key = team.key
            local on = team.key == shownKey
            t.label:SetText(team.name .. (team.key == raidKey and ("  |cFF" .. BLUE .. "RAID TEAM|r") or ""))
            t.label:SetTextColor(unpack(on and C.text or C.muted))
            t.line:SetShown(on)
            t:SetWidth(t.label:GetStringWidth())
            t:ClearAllPoints()
            t:SetPoint("LEFT", x, 0)
            t:Show()
            x = x + t:GetWidth() + 22
        end
        for i = #teams + 1, #tabs do tabs[i]:Hide() end

        -- Notice
        local top = -36
        if viewKey then
            local name = src.name or viewKey
            local when = src.importedAt and ("  |cFF8c99abThis tab: imported " .. src.importedAt .. "|r") or ""
            local choose = RCPL_CanChooseRaidTeam()
            noticeText:SetText(string.format("The raid uses %s%s.%s", raidName or "?",
                choose and "" or ", the leader's team", when))
            noticeText:ClearAllPoints()
            noticeText:SetPoint("LEFT", PAD, 0)
            if choose then
                useBtn:SetText("Use " .. name .. " for this raid")
                useBtn:SetWidth(useBtn.label:GetStringWidth() + 28)
                useBtn:Show()
                noticeText:SetPoint("RIGHT", useBtn, "LEFT", -12, 0)
            else
                useBtn:Hide()
                noticeText:SetPoint("RIGHT", notice, "RIGHT", -PAD, 0)
            end
            notice:Show()
            top = -76
        else
            notice:Hide()
        end
        left:SetPoint("TOPLEFT", 0, top)
        right:SetPoint("TOPRIGHT", 0, top)

        -- Data
        local priority = type(src) == "table" and type(src.priority) == "table" and src.priority or {}
        local total = 0
        for _ in pairs(priority) do total = total + 1 end
        local hasData = total > 0
        left:SetShown(hasData)
        right:SetShown(hasData)
        empty:SetShown(not hasData)
        emptyBtn:SetShown(not hasData)
        empty:ClearAllPoints()
        empty:SetPoint("TOPLEFT", PAD + 4, top - 20)
        if not hasData then
            empty:SetText(raidKey and "No priority order saved for this team yet." or "No priority data yet.")
            return
        end

        hint:SetText(full and "Search item or raider" or "Search item")
        local filter = strtrim(search:GetText() or ""):lower()
        local me = not full and MyFullName() or nil

        local items = {}
        for idStr, tracks in pairs(priority) do
            local id = tonumber(idStr)
            local name, _, quality, _, _, _, _, _, equipLoc = C_Item.GetItemInfo(id or 0)
            if id and not name then
                pending[id] = true
                if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
            end
            local it = { id = idStr, name = name, quality = quality, equipLoc = equipLoc, tracks = tracks, mine = {} }
            local keep = Matches(filter, name) or Matches(filter, idStr)
            for _, track in ipairs(TRACKS) do
                local l = type(tracks) == "table" and tracks[track]
                local marks = wishlist and RCPL_Data_Marks(tracks, track, src)
                if marks then
                    l = {}
                    for i, mark in ipairs(marks) do l[i] = mark.name end
                end
                if type(l) == "table" then
                    for rank, who in ipairs(l) do
                        if me and who == me then it.mine[track] = marks and marks[rank].label or rank end
                        if full and not keep and Matches(filter, ShortName(who)) then keep = true end
                    end
                end
            end
            -- A raider's list shows only items they are in line for, unless
            -- they searched for an item by name.
            if not full and filter == "" and not (it.mine.H or it.mine.M) then keep = false end
            if keep then items[#items + 1] = it end
        end
        table.sort(items, function(a, b)
            if a.name and b.name then return a.name < b.name end
            if a.name or b.name then return a.name ~= nil end
            return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
        end)

        local n = #items
        local ownOnly = wishlist and "  |  your own picks only" or "  |  your own place only"
        count:SetText(string.format("%d of %d items%s", n, total, full and "" or ownOnly))

        local sel
        for _, it in ipairs(items) do if it.id == selected then sel = it end end
        sel = sel or items[1]
        selected = sel and sel.id

        local function QualityColor(q)
            if q and C_Item.GetItemQualityColor then
                local r, g, b = C_Item.GetItemQualityColor(q)
                if r then return r, g, b end
            end
            return 0.64, 0.21, 0.93
        end
        local function Slot(it)
            local slot = it.equipLoc and it.equipLoc ~= "" and _G[it.equipLoc]
            return type(slot) == "string" and slot or ""
        end

        for i, it in ipairs(items) do
            local r = Row(i)
            r.id = it.id
            r.bg:SetShown(it.id == selected)
            local qr, qg, qb = QualityColor(it.quality)
            r.border:SetColorTexture(qr, qg, qb, 1)
            r.icon:SetTexture(C_Item.GetItemIconByID(tonumber(it.id)))
            r.name:SetText(it.name or ("Item " .. it.id))
            r.name:SetTextColor(qr, qg, qb)
            r.slot:SetText(Slot(it))
            if wishlist then
                local mine = it.mine.H or it.mine.M
                r.right:SetText(not full and mine and ("|cFF" .. BLUE .. mine .. "|r") or "")
            elseif full then
                local firstH = type(it.tracks.H) == "table" and it.tracks.H[1]
                local first = firstH or (type(it.tracks.M) == "table" and it.tracks.M[1])
                r.right:SetText(first and ColoredName(first) or "")
            else
                local rank = it.mine.H or it.mine.M
                r.right:SetText(rank and ("|cFF" .. BLUE .. "#" .. rank .. "|r") or "")
            end
            r:Show()
        end
        for i = n + 1, #rows do rows[i]:Hide() end
        list:SetHeight(math.max(1, n * ROW_H))

        -- Right side
        head:SetShown(sel ~= nil)
        detail:SetShown(sel ~= nil)
        if not sel then return end
        local qr, qg, qb = QualityColor(sel.quality)
        bigBorder:SetColorTexture(qr, qg, qb, 1)
        bigIcon:SetTexture(C_Item.GetItemIconByID(tonumber(sel.id)))
        itemName:SetText(sel.name or ("Item " .. sel.id))
        itemName:SetTextColor(qr, qg, qb)
        itemSlot:SetText(Slot(sel))

        local tallest = 0
        for _, track in ipairs(TRACKS) do
            local col = cols[track]
            local l = type(sel.tracks[track]) == "table" and sel.tracks[track] or {}
            local shown
            if wishlist then
                local marks = RCPL_Data_Marks(sel.tracks, track, src)
                shown = 0
                for _, mark in ipairs(marks) do
                    if full or mark.name == me then
                        shown = shown + 1
                        SetLine(col, shown, "", C.muted, (full and ColoredName(mark.name) .. "  " or "")
                            .. "|cFF" .. (mark.order == 1 and BLUE or "8c99ab") .. mark.label .. "|r"
                            .. (mark.has and "  |cFF8c99abhas it|r" or ""))
                    end
                end
                if shown == 0 then
                    shown = 1
                    SetLine(col, 1, "", C.muted, "|cFF8c99ab"
                        .. (full and "Nobody marked it" or "Not on your wishlist") .. "|r")
                end
            elseif #l == 0 then
                shown = 1
                SetLine(col, 1, "", C.muted, "|cFF8c99abNobody in line|r")
            elseif full then
                for rank, who in ipairs(l) do
                    SetLine(col, rank, tostring(rank), rank == 1 and C.blue or C.muted, ColoredName(who))
                end
                shown = #l
            else
                local rank = sel.mine[track]
                shown = 1
                if rank then
                    SetLine(col, 1, "#" .. rank, rank == 1 and C.blue or C.text, "|cFF8c99abof " .. #l .. "|r")
                else
                    SetLine(col, 1, "", C.muted, "|cFF8c99abYou are not in line|r")
                end
            end
            HideCol(col, shown + 1)
            tallest = math.max(tallest, shown)
        end
        detail:SetHeight(18 + tallest * LINE_H + 8)
    end
end
