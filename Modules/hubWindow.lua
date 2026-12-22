-- Modules\hubWindow.lua
-- The Raid Hub window (addon #110, part of #27): /rcpl opens one window in
-- the site's look with a side menu. Settings and Log are real pages. The
-- other pages become real in their own issues (#111 to #114); until then
-- each one holds the buttons that open its old window, so nothing the old
-- options window offered is lost.

local RCPLAddon = RCLootCouncil_PriorityLoot
local S = RCPL_Style
local C = S.C

local W, H        = 900, 540
local HEADER_H    = 52
local NAV_W       = 168
local PAD         = 18

local frame
local current

local function Hex(color)
    return string.format("%02x%02x%02x",
        math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5), math.floor(color[3] * 255 + 0.5))
end
local BLUE, MUTED = Hex(C.blue), Hex(C.muted)

local function Sync() return RCPLAddon:GetModule("RCPLPrioSync", true) end

-- Import is offered to the council, the master looter, the group leader or
-- anyone ungrouped: the only people the import itself accepts
-- (prioSync.lua's IsLocalPlayerLeader). Read on every show, since
-- leadership and council can change mid-raid.
local function CanImport()
    local rc = RCPLAddon.rc
    if rc and (rc.isCouncil or rc.isMasterLooter) then return true end
    local sync = Sync()
    return sync ~= nil and sync:IsLocalPlayerLeader()
end

-- "Katorri-Stormrage | Phoenix | Imported 2026-12-22 14:05", name in class
-- color and the time colored by age (the same scale /rcpl prio uses).
local function SubtitleText()
    local name = UnitName("player") or "?"
    local _, classFile = UnitClass("player")
    local cc = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    local parts = { (cc and ("|c" .. cc.colorStr .. name .. "|r") or name) .. "-" .. (GetRealmName() or "") }
    local _, team = RCPL_Data_ShownTeam()
    parts[#parts + 1] = team or "No priority data yet"
    if team and type(RCPL_DB.importedAt) == "string" then
        local _, ageColor = RCPL_Data_ImportAge()
        local hex = ageColor and string.format("%02x%02x%02x",
            math.floor(ageColor.r * 255 + 0.5), math.floor(ageColor.g * 255 + 0.5), math.floor(ageColor.b * 255 + 0.5))
        parts[#parts + 1] = "Imported " .. (hex and ("|cFF" .. hex .. RCPL_DB.importedAt .. "|r") or RCPL_DB.importedAt)
    end
    return table.concat(parts, "  |cFF" .. MUTED .. "|||r  ")
end

------------------------------------------------------------------------
-- Page pieces
------------------------------------------------------------------------

-- Page heading plus a muted line under it; returns the y below them.
local function Heading(page, title, sub)
    local t = S.Text(page, "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", PAD, -14)
    t:SetTextColor(unpack(C.text))
    t:SetText(title)
    if not sub then return -44 end
    local s = S.Text(page, "GameFontHighlightSmall")
    s:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -4)
    s:SetTextColor(unpack(C.muted))
    s:SetText(sub)
    return -60
end

-- A hairline across the page at y.
local function Rule(page, y)
    local r = S.Solid(page, C.line, "ARTWORK")
    r:SetPoint("TOPLEFT", PAD, y)
    r:SetPoint("TOPRIGHT", -PAD, y)
    r:SetHeight(1)
end

-- One row of a "button on the left, what it does on the right" list.
local function ActionRow(page, y, label, desc, onClick, main)
    local b = S.Button(page, 170, 26, label, main)
    b:SetPoint("TOPLEFT", PAD, y)
    b:SetScript("OnClick", onClick)
    local d = S.Text(page, "GameFontHighlight")
    d:SetPoint("LEFT", b, "RIGHT", 14, 0)
    d:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
    d:SetWordWrap(true)
    d:SetTextColor(unpack(C.muted))
    d:SetText(desc)
    return b
end

-- A setting row: label in the left column, its controls placed by the caller.
local function SettingRow(page, y, label)
    Rule(page, y)
    local l = S.Text(page, "GameFontHighlight")
    l:SetPoint("TOPLEFT", PAD, y - 12)
    l:SetTextColor(unpack(C.text))
    l:SetText(label)
    return y - 10
end

------------------------------------------------------------------------
-- Pages. Each builder fills its page once; page.Refresh (if any) runs on
-- every show.
------------------------------------------------------------------------
local BUILD = {}
RCPL_HubPages = BUILD   -- pages in their own files add themselves (prioPage.lua)

-- The old windows share the hub's strata and could open underneath it, so
-- the hub steps aside for them (as the old options window did).
local function Open(show)
    return function(...)
        frame:Hide()
        show(...)
    end
end

BUILD.data = function(page)
    local y = Heading(page, "Priority data", "Get the priority data in, and share it with the group.") - 10
    page.import = ActionRow(page, y, "Import", "Paste the export from Raid Hub (Raid Hub Sync does it for you)",
        Open(function() RCPL_ShowImportFrame() end), true)
    ActionRow(page, y - 34, "Send to everyone", "Send your priority data to everyone in the group", function()
        local sync = Sync()
        if sync then sync:Broadcast("manual") end
    end)
    ActionRow(page, y - 68, "Ask the group", "Ask the group to send their priority data to you", function()
        local sync = Sync()
        if sync then
            sync:RequestSync()
            print("|cFF00FF00[RCPL]|r Asked the group for their priority data.")
        end
    end)
    ActionRow(page, y - 102, "Who has it", "Who in the group has the same data, and send it to who does not",
        Open(function() RCPL_ShowSyncStatusFrame() end))
    page.Refresh = function() page.import:SetEnabled(CanImport()) end
end

BUILD.awards = function(page)
    local y = Heading(page, "Season awards", "Everything given out this season. This becomes a page here soon.")
    ActionRow(page, y - 10, "Open season awards", "The awards window, where an award can be removed",
        Open(function() RCPL_ShowAwardsFrame() end))
end

BUILD.versions = function(page)
    local y = Heading(page, "Addon versions", "Who has the addon, and which version. This becomes a page here soon.") - 10
    ActionRow(page, y, "Check the group", "Opens the version check and checks your group now", Open(function()
        RCPL_ShowVersionCheckFrame()
        RCPLAddon:StartVersionCheck()
    end))
    ActionRow(page, y - 34, "Check the guild", "Opens the version check and checks your guild now", Open(function()
        RCPL_ShowVersionCheckFrame()
        RCPLAddon:StartVersionCheck("guild")
    end))
end

StaticPopupDialogs["RCPL_CLEAR_TEAM"] = {
    text = "Clear %s's priority data?",
    button1 = "Clear", button2 = "Cancel",
    OnAccept = function()
        local name = RCPL_Data_ResetData()
        if name then print(string.format("|cFF00FF00[RCPL]|r %s's priority data cleared.", name)) end
        if frame and frame:IsShown() then RCPL_ShowHub(current) end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
StaticPopupDialogs["RCPL_CLEAR_ALL"] = {
    text = "Clear the priority data of every saved team?",
    button1 = "Clear all", button2 = "Cancel",
    OnAccept = function()
        RCPL_Data_ResetData(true)
        print("|cFF00FF00[RCPL]|r Every team's priority data cleared.")
        if frame and frame:IsShown() then RCPL_ShowHub(current) end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

local VOTING_MODES = {
    { mode = "replace",   label = "Replace RCLootCouncil's" },
    { mode = "alongside", label = "Next to RCLootCouncil's" },
    { mode = "off",       label = "Off" },
}

BUILD.settings = function(page)
    local y = Heading(page, "Settings") - 4
    local COL = PAD + 150

    -- Voting window: three choices, only with RCLootCouncil loaded (the
    -- voting window is an RCLootCouncil feature).
    y = SettingRow(page, y, "Voting window")
    local radios = {}
    if RCPL_SetVotingWindowMode then
        for i, m in ipairs(VOTING_MODES) do
            local r = S.Choice(page, m.label, true, function()
                RCPL_SetVotingWindowMode(m.mode)
                page.Refresh()
            end)
            r:SetPoint("TOPLEFT", COL, y - (i - 1) * 22)
            r.mode = m.mode
            radios[i] = r
        end
        y = y - 3 * 22 - 8
    else
        local t = S.Text(page, "GameFontHighlight")
        t:SetPoint("TOPLEFT", COL, y - 2)
        t:SetTextColor(unpack(C.muted))
        t:SetText("Needs RCLootCouncil")
        y = y - 32
    end

    y = SettingRow(page, y, "Minimap button")
    local minimap = S.Choice(page, "Show the minimap button", false, function()
        local show = RCPL_DB.minimap.hide == true
        RCPL_DB.minimap.hide = not show
        if RCPL_SetMinimapButtonShown then RCPL_SetMinimapButtonShown(show) end
        page.Refresh()
    end)
    minimap:SetPoint("TOPLEFT", COL, y)
    y = y - 32

    y = SettingRow(page, y, "Troubleshooting")
    local debug = S.Choice(page, "Debug logging (it fills the Log page)", false, function()
        RCPL_Log.ToggleDebug()
        page.Refresh()
    end)
    debug:SetPoint("TOPLEFT", COL, y)
    y = y - 32

    y = SettingRow(page, y, "Clear saved data")
    local clearTeam = S.Button(page, 150, 24, "Clear team shown")
    clearTeam:SetPoint("TOPLEFT", COL, y + 4)
    clearTeam:SetScript("OnClick", function()
        local _, name = RCPL_Data_ShownTeam()
        if name then StaticPopup_Show("RCPL_CLEAR_TEAM", name) end
    end)
    local clearAll = S.Button(page, 150, 24, "Clear every team")
    clearAll:SetPoint("LEFT", clearTeam, "RIGHT", 8, 0)
    clearAll:SetScript("OnClick", function() StaticPopup_Show("RCPL_CLEAR_ALL") end)
    y = y - 34

    -- Raiders see the whole order (#111): only the loot council and master
    -- looter see this row. Saved with the team shown and sent with the
    -- leader's sync, so it reaches raiders from the leader.
    local showAllY = y
    local showAllRule = S.Solid(page, C.line, "ARTWORK")
    showAllRule:SetPoint("TOPLEFT", PAD, y)
    showAllRule:SetPoint("TOPRIGHT", -PAD, y)
    showAllRule:SetHeight(1)
    local showAllLabel = S.Text(page, "GameFontHighlight")
    showAllLabel:SetPoint("TOPLEFT", PAD, y - 12)
    showAllLabel:SetTextColor(unpack(C.text))
    showAllLabel:SetText("Priority order")
    -- Only the leader can change it while grouped: the leader's sync is what
    -- raiders follow, and it would put anyone else's change back.
    local showAll = S.Choice(page, "Raiders see the whole order", false, function()
        if not RCPL_CanChooseRaidTeam() then return end
        RCPL_Data_SetShowAll(not RCPL_Data_ShowAll())
        local sync = RCPLAddon:GetModule("RCPLPrioSync", true)
        if sync and (IsInRaid() or IsInGroup()) then sync:Broadcast("raiders see the whole order") end
        page.Refresh()
    end)
    showAll:SetPoint("TOPLEFT", COL, y - 10)
    local showAllNote = S.Text(page, "GameFontHighlightSmall")
    showAllNote:SetPoint("LEFT", showAll, "RIGHT", 10, 0)
    showAllNote:SetTextColor(unpack(C.muted))
    showAllNote:SetText("Only the raid leader can change this")
    local showAllRow = { showAllRule, showAllLabel, showAll }

    local note = S.Text(page, "GameFontHighlightSmall")
    local noteRule = S.Solid(page, C.line, "ARTWORK")
    noteRule:SetHeight(1)
    note:SetWordWrap(true)
    note:SetTextColor(unpack(C.muted))
    note:SetText("Typed commands: /rcpl award <player> <item> and /rcpl unaward <player> <item>"
        .. " record or undo an award by hand.")

    page.Refresh = function()
        local mode = RCPL_DB.votingWindow or "replace"
        for _, r in ipairs(radios) do r:SetOn(r.mode == mode) end
        if type(RCPL_DB.minimap) ~= "table" then RCPL_DB.minimap = { hide = false } end
        minimap:SetOn(not RCPL_DB.minimap.hide)
        debug:SetOn(RCPL_Log.IsDebugOn())
        local _, name = RCPL_Data_ShownTeam()
        clearTeam:SetText(name and ("Clear " .. name) or "Clear team shown")
        clearTeam:SetEnabled(name ~= nil)

        local rc = RCPLAddon.rc
        local council = rc ~= nil and (rc.isCouncil or rc.isMasterLooter) and name ~= nil
        for _, w in ipairs(showAllRow) do w:SetShown(council) end
        showAll:SetOn(RCPL_Data_ShowAll())
        local canChange = RCPL_CanChooseRaidTeam()
        showAll:SetAlpha(canChange and 1 or 0.5)
        showAllNote:SetShown(council and not canChange)
        local noteY = council and showAllY - 34 or showAllY
        noteRule:ClearAllPoints()
        noteRule:SetPoint("TOPLEFT", PAD, noteY)
        noteRule:SetPoint("TOPRIGHT", -PAD, noteY)
        note:ClearAllPoints()
        note:SetPoint("TOPLEFT", PAD, noteY - 12)
        note:SetPoint("RIGHT", page, "RIGHT", -PAD, 0)
    end
end

BUILD.log = function(page)
    local title = S.Text(page, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", PAD, -14)
    title:SetTextColor(unpack(C.text))

    local clear = S.Button(page, 90, 24, "Clear log")
    clear:SetPoint("TOPRIGHT", -PAD, -12)
    clear:SetScript("OnClick", function()
        RCPL_Log.Clear()
        page.Refresh()
    end)

    local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", PAD, -48)
    scroll:SetPoint("BOTTOMRIGHT", -PAD - 12, PAD)
    S.StyleScrollBar(scroll)

    -- Plain text in a selectable EditBox so it can be copied out.
    local box = CreateFrame("EditBox", nil, scroll)
    box:SetFontObject(ChatFontNormal)
    box:SetMultiLine(true)
    box:SetAutoFocus(false)
    box:SetWidth(W - NAV_W - PAD * 2 - 16)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(box)

    page.Refresh = function()
        local entries = RCPL_Log.GetEntries()
        local lines = {}
        for i, e in ipairs(entries) do
            lines[i] = string.format("[%s] [%s] %s", date("%H:%M:%S", e.ts), e.level, e.message)
        end
        title:SetText(string.format("Log  |cFF%s%d entries|r", MUTED, #entries))
        box:SetText(#lines > 0 and table.concat(lines, "\n") or "No log entries.")
        box:SetHeight(math.max(1, #lines * 14))
        -- Newest entries are at the bottom: open there, once the scroll
        -- range has caught up with the new text.
        C_Timer.After(0, function() scroll:SetVerticalScroll(scroll:GetVerticalScrollRange()) end)
    end
end

------------------------------------------------------------------------
-- The window
------------------------------------------------------------------------
local MENU = {
    { key = "prio",     label = "Priority order" },
    { key = "data",     label = "Priority data" },
    { key = "awards",   label = "Season awards" },
    { key = "versions", label = "Addon versions" },
    { key = "settings", label = "Settings" },
    { key = "log",      label = "Log" },
}

local function Build()
    frame = CreateFrame("Frame", "RCPLHubFrame", UIParent)
    frame:SetSize(W, H)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    tinsert(UISpecialFrames, "RCPLHubFrame")   -- Escape closes it
    S.Solid(frame, C.surface):SetAllPoints()
    S.Outline(frame, C.edge)

    -- Header
    local head = CreateFrame("Frame", nil, frame)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(HEADER_H)
    S.Solid(head, C.raised):SetAllPoints()
    local headRule = S.Solid(head, C.line, "BORDER")
    headRule:SetPoint("BOTTOMLEFT")
    headRule:SetPoint("BOTTOMRIGHT")
    headRule:SetHeight(1)

    local logo = head:CreateTexture(nil, "ARTWORK")
    -- 64px art at 32 units: an exact 2x step, and no pixel-grid snapping,
    -- keep it sharp (a 128px file shrunk to 34 came out soft in game).
    logo:SetSize(32, 32)
    logo:SetPoint("LEFT", 14, 0)
    logo:SetTexture("Interface\\AddOns\\RCLootCouncil_PriorityLoot\\Media\\logo")
    logo:SetSnapToPixelGrid(false)
    logo:SetTexelSnappingBias(0)

    local title = S.Text(head, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, 0)
    title:SetTextColor(unpack(C.text))
    title:SetText("|cFF" .. BLUE .. "WGA|r Raid Hub")
    frame.subtitle = S.Text(head, "GameFontHighlightSmall")
    frame.subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    frame.subtitle:SetTextColor(unpack(C.muted))

    local close = CreateFrame("Button", nil, head)
    close:SetSize(26, 26)
    close:SetPoint("RIGHT", -10, 0)
    local x = S.Text(close, "GameFontNormalLarge", "CENTER")
    x:SetPoint("CENTER")
    x:SetText("x")
    x:SetTextColor(unpack(C.muted))
    close:SetScript("OnEnter", function() x:SetTextColor(unpack(C.text)) end)
    close:SetScript("OnLeave", function() x:SetTextColor(unpack(C.muted)) end)
    close:SetScript("OnClick", function() frame:Hide() end)

    -- Raid team: which saved team's order the raid uses (#111). The leader
    -- (or anyone ungrouped) can change it; it is sent to the group.
    local teamBtn = S.Button(head, 160, 26, "")
    teamBtn:SetPoint("RIGHT", close, "LEFT", -10, 0)
    local teamLabel = S.Text(head, "GameFontHighlightSmall", "RIGHT")
    teamLabel:SetPoint("RIGHT", teamBtn, "LEFT", -8, 0)
    teamLabel:SetTextColor(unpack(C.muted))
    teamLabel:SetText("Raid team")
    teamBtn:SetScript("OnClick", function(self)
        local teams = RCPL_Data_Teams()
        if MenuUtil and MenuUtil.CreateContextMenu then
            MenuUtil.CreateContextMenu(self, function(_, root)
                for _, team in ipairs(teams) do
                    root:CreateRadio(team.name,
                        function() return RCPL_Data_ShownTeam() == team.key end,
                        function() RCPL_UseTeamForRaid(team.key) end)
                end
            end)
        else
            -- No menu API: step to the next team.
            local shown = RCPL_Data_ShownTeam()
            for i, team in ipairs(teams) do
                if team.key == shown then
                    RCPL_UseTeamForRaid((teams[i + 1] or teams[1]).key)
                    return
                end
            end
        end
    end)
    function frame.RefreshTeam()
        local _, name = RCPL_Data_ShownTeam()
        local show = name ~= nil
        teamBtn:SetShown(show)
        teamLabel:SetShown(show)
        if not show then return end
        teamBtn:SetText(name .. "  v")
        teamBtn:SetWidth(math.max(120, teamBtn.label:GetStringWidth() + 28))
        teamBtn:SetEnabled(RCPL_CanChooseRaidTeam() and #RCPL_Data_Teams() > 1)
    end

    -- Side menu
    local nav = CreateFrame("Frame", nil, frame)
    nav:SetPoint("TOPLEFT", 1, -HEADER_H - 1)
    nav:SetPoint("BOTTOMLEFT", 1, 1)
    nav:SetWidth(NAV_W)
    local navRule = S.Solid(nav, C.line, "BORDER")
    navRule:SetPoint("TOPRIGHT")
    navRule:SetPoint("BOTTOMRIGHT")
    navRule:SetWidth(1)

    frame.menu, frame.pages = {}, {}
    for i, item in ipairs(MENU) do
        local b = CreateFrame("Button", nil, nav)
        b:SetPoint("TOPLEFT", 8, -10 - (i - 1) * 32)
        b:SetSize(NAV_W - 16, 30)
        b.bg = S.Solid(b, C.navOn)
        b.bg:SetAllPoints()
        b.label = S.Text(b, "GameFontHighlight")
        b.label:SetPoint("LEFT", 10, 0)
        b.label:SetText(item.label)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.05)
        b:SetScript("OnClick", function() RCPL_ShowHub(item.key) end)
        frame.menu[item.key] = b
    end

    local version = C_AddOns and C_AddOns.GetAddOnMetadata
        and C_AddOns.GetAddOnMetadata("RCLootCouncil_PriorityLoot", "Version")
    local foot = S.Text(nav, "GameFontHighlightSmall")
    foot:SetPoint("TOPLEFT", 18, -10 - #MENU * 32 - 14)
    foot:SetTextColor(unpack(C.muted))
    foot:SetText(((version and version ~= "@project-version@") and ("Version " .. version .. "  ||  ") or "") .. "/rcpl")

    frame.body = CreateFrame("Frame", nil, frame)
    frame.body:SetPoint("TOPLEFT", NAV_W + 1, -HEADER_H - 1)
    frame.body:SetPoint("BOTTOMRIGHT", -1, 1)
end

-- Opens the window on a page ("prio", "data", "awards", "versions",
-- "settings" or "log"; the last page shown, else Priority order). With no page and
-- the window already open, closes it, so /rcpl and the minimap button toggle.
function RCPL_ShowHub(key)
    if not frame then Build() end
    if not key and frame:IsShown() then
        frame:Hide()
        return
    end
    key = (key and BUILD[key]) and key or current or "prio"

    local page = frame.pages[key]
    if not page then
        page = CreateFrame("Frame", nil, frame.body)
        page:SetAllPoints()
        BUILD[key](page)
        frame.pages[key] = page
    end
    for k, p in pairs(frame.pages) do p:SetShown(k == key) end
    for k, b in pairs(frame.menu) do
        local on = k == key
        b.bg:SetShown(on)
        b.label:SetTextColor(unpack(on and C.text or C.muted))
    end
    current = key
    frame.subtitle:SetText(SubtitleText())
    frame.RefreshTeam()
    if page.Refresh then page.Refresh() end
    frame:Show()
end

-- Redraws an open window after the team shown or its data changed: the
-- header and the page on screen (prioSync.lua calls it after a sync).
function RCPL_HubRefresh()
    if frame and frame:IsShown() then RCPL_ShowHub(current) end
end
