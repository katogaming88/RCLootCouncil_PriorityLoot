-- Modules\dataPage.lua
-- The Priority data page of the Raid Hub window (addon #112, part of #27), in
-- place of the old Import, Sync Status, Broadcast and Sync pieces: what data
-- this client has and where it came from, who in the group has the same, and
-- the buttons to import, send and ask.
--
-- Also keeps the state of the "who has the same data" check. Modules\prioSync.lua
-- feeds it replies through RCPL_SyncStatus_UpdateRow / _MarkMissing.

local RCPLAddon = RCLootCouncil_PriorityLoot
local PAD = 18
local ROW_H = 30
local CHECK_EVERY = 20   -- seconds: opening the page again inside this reuses the last check

local SOURCES = {
    ["local"] = "a pasted export",
    bridge = "Raid Hub Sync",
    sync = "the group leader",
}
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

------------------------------------------------------------------------
-- The check: who in the group has the same data
------------------------------------------------------------------------
local rowOrder = {}   -- names asked, in order
local rowData  = {}   -- name -> { status = "match"|"different"|"missing"|nil, importedAt, timedOut }
local checkTeam       -- team shown when the check started
local checkedAt       -- time() the last check started
local redraw          -- set by the page: redraws it while it is on screen

local function Changed() if redraw then redraw() end end

function RCPL_SyncStatus_Reset(names)
    checkTeam = select(2, RCPL_Data_ShownTeam())
    checkedAt = time()
    wipe(rowOrder)
    wipe(rowData)
    for _, name in ipairs(names or {}) do
        rowOrder[#rowOrder + 1] = name
        rowData[name] = {}
    end
    Changed()
end

-- A reply can come from someone the roster walk missed (a mid-flight roster
-- change), so an unknown name is added.
function RCPL_SyncStatus_UpdateRow(name, status, _, _, importedAt)
    if not rowData[name] then
        rowOrder[#rowOrder + 1] = name
        rowData[name] = {}
    end
    rowData[name].status = status
    rowData[name].importedAt = importedAt
    Changed()
end

-- Called once the check's timeout passes: whoever never replied has no addon.
function RCPL_SyncStatus_MarkMissing()
    for _, name in ipairs(rowOrder) do
        if not rowData[name].status then rowData[name].timedOut = true end
    end
    Changed()
end

-- Counts for the page: how many in the group have the addon (those who
-- replied), how many have the same data, the names with an older copy, and
-- whether replies are still coming.
function RCPL_SyncStatus_Summary()
    local have, same, older, waiting = 0, 0, {}, false
    for _, name in ipairs(rowOrder) do
        local e = rowData[name]
        if e.status then
            have = have + 1
            if e.status == "match" then same = same + 1 else older[#older + 1] = name end
        elseif not e.timedOut then
            waiting = true
        end
    end
    return have, same, older, waiting
end

-- "imported Dec 15" from "2026-12-15 14:05"; "no Phoenix data" when they have none.
local function WhatTheyHave(name)
    local e = rowData[name]
    if e.status == "missing" then return "no " .. (checkTeam or "team") .. " data" end
    local month, day = (e.importedAt or ""):match("^%d+%-(%d+)%-(%d+)")
    if month and MONTHS[tonumber(month)] then return "imported " .. MONTHS[tonumber(month)] .. " " .. tonumber(day) end
    return "an older copy"
end

local function Sync() return RCPLAddon:GetModule("RCPLPrioSync", true) end

-- Starts a check when the page opens, unless one ran a moment ago. Silent
-- when not grouped or with nothing to compare: the page says so itself.
local function StartCheck()
    local sync = Sync()
    if not sync or not (IsInRaid() or IsInGroup()) then return end
    if checkedAt and time() - checkedAt < CHECK_EVERY then return end
    local names = sync:StartStatusCheck()
    if names then RCPL_SyncStatus_Reset(names) end
end

-- Import is offered to the council, the master looter, the group leader or
-- anyone ungrouped: the only people the import itself accepts
-- (prioSync.lua's IsLocalPlayerLeader). Read on every show, since
-- leadership and council can change mid-raid.
local function CanImport()
    local rc = RCPLAddon.rc
    if rc and (rc.isCouncil or rc.isMasterLooter) then return true end
    local sync = Sync()
    return sync == nil or sync:IsLocalPlayerLeader()   -- no sync module = no group rules to follow
end

local function Count(t)
    local n = 0
    if type(t) == "table" then for _ in pairs(t) do n = n + 1 end end
    return n
end

local function ShortName(full) return (full:match("^([^%-]+)")) or full end

local function ColoredName(full)
    local cls = select(2, UnitClass(full)) or select(2, UnitClass(ShortName(full)))
    local cc = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
    return cc and ("|c" .. cc.colorStr .. ShortName(full) .. "|r") or ShortName(full)
end

------------------------------------------------------------------------
-- The page
------------------------------------------------------------------------
local openPaste

-- /rcpl import: the page is already showing; open its paste box.
function RCPL_DataPage_OpenImport()
    if openPaste then openPaste() end
end

RCPL_HubPages.data = function(page)
    local S = RCPL_Style
    local C = S.C

    local title = S.Text(page, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", PAD, -14)
    title:SetTextColor(unpack(C.text))
    title:SetText("Priority data")
    local sub = S.Text(page, "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetPoint("RIGHT", page, "RIGHT", -150, 0)
    sub:SetTextColor(unpack(C.muted))

    local importBtn = S.Button(page, 110, 28, "Import", true)
    importBtn:SetPoint("TOPRIGHT", -PAD, -14)

    -- Three numbers in a row
    local function Rule(y)
        local r = S.Solid(page, C.line, "ARTWORK")
        r:SetPoint("TOPLEFT", PAD, y)
        r:SetPoint("TOPRIGHT", -PAD, y)
        r:SetHeight(1)
    end
    Rule(-66)
    local stats = {}
    for i = 1, 3 do
        local f = CreateFrame("Frame", nil, page)
        f:SetPoint("TOPLEFT", PAD + (i - 1) * 230, -76)
        f:SetSize(220, 70)
        f.label = S.Text(f, "GameFontHighlightSmall")
        f.label:SetPoint("TOPLEFT")
        f.label:SetTextColor(unpack(C.muted))
        f.value = S.Text(f, "GameFontNormalHuge")
        f.value:SetPoint("TOPLEFT", f.label, "BOTTOMLEFT", 0, -4)
        f.value:SetTextColor(unpack(C.text))
        f.note = S.Text(f, "GameFontHighlightSmall")
        f.note:SetPoint("TOPLEFT", f.value, "BOTTOMLEFT", 0, -4)
        f.note:SetPoint("RIGHT", f, "RIGHT")
        f.note:SetTextColor(unpack(C.muted))
        stats[i] = f
    end
    stats[1].label:SetText("In the group")
    stats[2].label:SetText("Same data as you")
    stats[3].label:SetText("Raid team")
    Rule(-152)

    -- Buttons
    local sendAll = S.Button(page, 150, 26, "Send to everyone")
    sendAll:SetPoint("TOPLEFT", PAD, -164)
    sendAll:SetScript("OnClick", function()
        local sync = Sync()
        if sync then sync:Broadcast("manual") end
        Changed()
    end)
    local ask = S.Button(page, 190, 26, "Ask the group for theirs")
    ask:SetPoint("LEFT", sendAll, "RIGHT", 8, 0)
    ask:SetScript("OnClick", function()
        local sync = Sync()
        if sync then
            sync:RequestSync()
            print("|cFF00FF00[RCPL]|r Asked the group for their priority data.")
        end
    end)

    -- Older copies
    local listHead = S.Text(page, "GameFontHighlightSmall")
    listHead:SetPoint("TOPLEFT", PAD, -206)
    listHead:SetTextColor(unpack(C.muted))
    local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", PAD, -226)
    scroll:SetPoint("BOTTOMRIGHT", -PAD - 12, PAD)
    S.StyleScrollBar(scroll)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll:SetScript("OnSizeChanged", function(_, w) content:SetWidth(w) end)
    local rows = {}
    local function Row(i)
        if not rows[i] then
            local r = CreateFrame("Frame", nil, content)
            r:SetHeight(ROW_H)
            r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
            r:SetPoint("RIGHT", content, "RIGHT")
            r.name = S.Text(r, "GameFontHighlight")
            r.name:SetPoint("LEFT", 2, 0)
            r.what = S.Text(r, "GameFontHighlight")
            r.what:SetPoint("LEFT", 170, 0)
            r.what:SetTextColor(unpack(C.muted))
            r.btn = S.Button(r, 150, 22, "")
            r.btn:SetPoint("RIGHT", -2, 0)
            local line = S.Solid(r, C.line, "BORDER")
            line:SetPoint("BOTTOMLEFT")
            line:SetPoint("BOTTOMRIGHT")
            line:SetHeight(1)
            rows[i] = r
        end
        return rows[i]
    end

    -- The paste box: covers the page until Confirm or Cancel.
    local paste = CreateFrame("Frame", nil, page)
    paste:SetAllPoints()
    paste:SetFrameLevel(page:GetFrameLevel() + 20)
    paste:EnableMouse(true)
    paste:Hide()
    S.Solid(paste, C.surface):SetAllPoints()
    local pTitle = S.Text(paste, "GameFontNormalLarge")
    pTitle:SetPoint("TOPLEFT", PAD, -14)
    pTitle:SetTextColor(unpack(C.text))
    pTitle:SetText("Import priority data")
    local note = S.Text(paste, "GameFontHighlight")
    note:SetPoint("TOPLEFT", pTitle, "BOTTOMLEFT", 0, -10)
    note:SetPoint("RIGHT", paste, "RIGHT", -PAD, 0)
    note:SetWordWrap(true)
    note:SetTextColor(unpack(C.muted))
    note:SetText("Paste the export from Raid Hub, then Confirm. Raid Hub Sync can do this for you.\n\n"
        .. "Only the raid leader needs to import: everyone in the group gets the data once you do.\n\n"
        .. "Import the Heroic and Mythic strings one after the other, in either order. Each import adds "
        .. "to what is already saved; /rcpl reset clears it first if you want to start over.")
    -- Single-line on purpose: the export is one unbroken blob of thousands of
    -- characters, and a multi-line box lays all of it out when pasted, which
    -- freezes the game for seconds (#852).
    local box = CreateFrame("EditBox", nil, paste)
    box:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -90)
    box:SetPoint("RIGHT", paste, "RIGHT", -PAD, 0)
    box:SetHeight(28)
    S.Solid(box, C.canvas):SetAllPoints()
    S.Outline(box, C.edge)
    box:SetFontObject(ChatFontNormal)
    box:SetTextInsets(8, 8, 0, 0)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local result = S.Text(paste, "GameFontHighlight")
    result:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -10)
    result:SetPoint("RIGHT", paste, "RIGHT", -PAD, 0)
    local confirm = S.Button(paste, 110, 28, "Confirm", true)
    confirm:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -44)
    local cancel = S.Button(paste, 90, 28, "Cancel")
    cancel:SetPoint("LEFT", confirm, "RIGHT", 8, 0)

    local function ClosePaste()
        box:SetText("")
        box:ClearFocus()
        paste:Hide()
        Changed()
    end
    cancel:SetScript("OnClick", ClosePaste)
    confirm:SetScript("OnClick", function()
        local ok, msg = RCPL_ImportString(box:GetText())
        if ok then
            ClosePaste()
            if RCPL_HubRefresh then RCPL_HubRefresh() end
        else
            result:SetText(msg)
        end
    end)
    openPaste = function()
        if not CanImport() then
            local leader = Sync() and Sync():GetLeaderName() or "The raid leader"
            print("|cFFFF4444[RCPL]|r Only the council, the master looter or the raid leader can import. "
                .. leader .. " is the leader.")
            return
        end
        result:SetText("")
        paste:Show()
        box:SetFocus()
    end
    importBtn:SetScript("OnClick", openPaste)
    paste:SetScript("OnHide", function() result:SetText("") end)

    --------------------------------------------------------------------
    function page.Refresh()
        local key, team = RCPL_Data_ShownTeam()
        local has = key ~= nil
        local parts = {}
        if has then
            parts[1] = team
            parts[2] = Count(RCPL_DB.priority) .. " items"
            parts[3] = Count(RCPL_DB.players) .. " raiders"
            if RCPL_Data_HasSims(RCPL_DB.sims) then parts[3] = parts[3] .. ", with sims" end
            parts[4] = "from " .. (SOURCES[RCPL_DB.importSource] or "an earlier import")
        else
            parts[1] = "No priority data yet. Import it, or let Raid Hub Sync bring it in."
        end
        sub:SetText(table.concat(parts, "  |  "))
        importBtn:SetEnabled(CanImport())

        local grouped = IsInRaid() or IsInGroup()
        local sync = Sync()
        local haveCount, same, older, waiting = RCPL_SyncStatus_Summary()
        if grouped and has then
            stats[1].value:SetText(haveCount + 1)
            stats[1].note:SetText(waiting and "checking who has the addon..." or "have the addon")
            stats[2].value:SetText(same)
            stats[2].note:SetText(#older > 0 and (#older .. " have an older copy")
                or (waiting and "checking..." or (haveCount > 0 and "everyone has it" or "")))
        else
            for i = 1, 2 do
                stats[i].value:SetText("-")
                stats[i].note:SetText(grouped and "no data to compare" or "not in a group")
            end
        end
        stats[3].value:SetText(team or "-")
        local sent = sync and sync.lastSentAt
        stats[3].note:SetText(sent and ("last sent to the group " .. date("%H:%M", sent)) or "not sent to the group yet")

        sendAll:SetEnabled(has)
        ask:SetEnabled(grouped)

        listHead:SetText(#older > 0 and "OLDER COPY" or "")
        for i, name in ipairs(older) do
            local r = Row(i)
            r.name:SetText(ColoredName(name))
            r.what:SetText(WhatTheyHave(name))
            r.btn:SetText("Send to " .. ShortName(name))
            r.btn:SetScript("OnClick", function()
                local s = Sync()
                if s then s:ForcePush(name) end
            end)
            r:Show()
        end
        for i = #older + 1, #rows do rows[i]:Hide() end
        content:SetHeight(math.max(1, #older * ROW_H))
    end

    page:SetScript("OnShow", StartCheck)
    redraw = function()
        if page:IsVisible() then page.Refresh() end
    end
    -- Opened from the side menu, the page is already on screen when it is
    -- built, so OnShow never fires for the first visit.
    StartCheck()
end
