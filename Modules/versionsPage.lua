-- Modules\versionsPage.lua
-- The Addon versions page of the Raid Hub window (addon #114, part of #27),
-- in place of the old version checker window: "Check the group" and "Check
-- the guild" at the top, then one line per person with their version and a
-- plain colored word.
--
-- Core.lua drives the comm traffic (RCPLAddon:StartVersionCheck) and feeds
-- replies through the RCPL_VersionCheck_* functions below, which keep the
-- list and redraw the page while it is on screen.

local RCPLAddon = RCLootCouncil_PriorityLoot
local PAD = 18
local ROW_H = 28

local rowOrder = {}   -- names, insertion order; the first is the local player
local rowData  = {}   -- name -> { version = string|nil, isSelf = bool, missing = bool, class = string|nil }
local redraw          -- set by the page

local function Changed() if redraw then redraw() end end

-- { x, y, z, beta } or nil when there is no x.y.z in it. A finished release
-- counts as a higher beta than any of its own.
local function Parts(version)
    local x, y, z, rest = version:match("(%d+)%.(%d+)%.(%d+)(.*)")
    if not x then return nil end
    local beta = rest:sub(1, 1) == "-" and (tonumber(rest:match("%d+")) or 0) or math.huge
    return { tonumber(x), tonumber(y), tonumber(z), beta }
end

-- -1 when a is older than b, 0 when they are the same release, 1 when a is
-- newer; nil when either has no version number. A leading "v" is ignored.
-- Core.lua's login message uses it too.
function RCPL_CompareVersions(a, b)
    local pa, pb = Parts(a), Parts(b)
    if not (pa and pb) then return nil end
    for i = 1, 4 do
        if pa[i] ~= pb[i] then return pa[i] < pb[i] and -1 or 1 end
    end
    return 0
end

-- One entry per person for the page: { name, version, word, tone, class } where tone
-- is "good", "warn", "bad" or "muted" (the page picks the color).
function RCPL_VersionCheck_Rows()
    local mine = rowData[rowOrder[1]] and rowData[rowOrder[1]].version
    local rows = {}
    for _, name in ipairs(rowOrder) do
        local e = rowData[name]
        local word, tone
        local cmp = mine and e.version and RCPL_CompareVersions(mine, e.version)
        if e.isSelf then
            word, tone = "you", "muted"
        elseif e.missing then
            word, tone = "no addon found", "bad"
        elseif not e.version then
            word, tone = "waiting...", "muted"
        elseif not mine or e.version == mine or cmp == 0 then
            word, tone = "up to date", "good"
        elseif cmp == -1 then
            word, tone = "newer than yours", "warn"
        else
            word, tone = "older", "warn"
        end
        rows[#rows + 1] = {
            name = name, version = e.version, word = word, tone = tone, isSelf = e.isSelf, class = e.class,
        }
    end
    return rows
end

-- Public API, called from Core.lua as the check progresses

-- Clears the list back to just the local player, whenever a new check starts.
function RCPL_VersionCheck_Reset(selfName, selfVersion)
    wipe(rowOrder)
    wipe(rowData)
    rowOrder[1] = selfName
    rowData[selfName] = { version = selfVersion, isSelf = true }
    Changed()
end

-- A placeholder for someone a reply is expected from, "waiting..." until they
-- answer or the check times out. class ("MAGE") comes from the guild roster: the
-- game only knows the class of people in your group.
function RCPL_VersionCheck_SeedWaiting(name, class)
    if rowData[name] then return end
    rowOrder[#rowOrder + 1] = name
    rowData[name] = { isSelf = false, class = class }
    Changed()
end

-- Works whether or not the name was seeded: a reply can come from someone not
-- on the expected roster (a cross-realm guildie named slightly differently).
function RCPL_VersionCheck_UpdateRow(name, version)
    if not rowData[name] then
        rowOrder[#rowOrder + 1] = name
        rowData[name] = { isSelf = false }
    end
    rowData[name].version = version
    rowData[name].missing = false
    Changed()
end

-- Called once the check's timeout passes: no reply means no addon.
function RCPL_VersionCheck_MarkMissing()
    for _, name in ipairs(rowOrder) do
        local e = rowData[name]
        if not e.isSelf and not e.version then e.missing = true end
    end
    Changed()
end

local function ShortName(full) return (full:match("^([^%-]+)")) or full end

local function ColoredName(full, class)
    local cls = class or select(2, UnitClass(full)) or select(2, UnitClass(ShortName(full)))
    local cc = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
    return cc and ("|c" .. cc.colorStr .. ShortName(full) .. "|r") or ShortName(full)
end

RCPL_HubPages.versions = function(page)
    local S = RCPL_Style
    local C = S.C
    local TONES = {
        good = { 0.45, 0.82, 0.55, 1 },
        warn = { 0.95, 0.72, 0.32, 1 },
        bad = { 0.90, 0.42, 0.42, 1 },
        muted = C.muted,
    }

    local title = S.Text(page, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", PAD, -14)
    title:SetTextColor(unpack(C.text))
    title:SetText("Addon versions")
    local sub = S.Text(page, "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetTextColor(unpack(C.muted))

    local guild = S.Button(page, 140, 28, "Check the guild")
    guild:SetPoint("TOPRIGHT", -PAD, -14)
    guild:SetScript("OnClick", function() RCPLAddon:StartVersionCheck("guild") end)
    local group = S.Button(page, 140, 28, "Check the group")
    group:SetPoint("RIGHT", guild, "LEFT", -8, 0)
    group:SetScript("OnClick", function() RCPLAddon:StartVersionCheck() end)

    local rule = S.Solid(page, C.line, "ARTWORK")
    rule:SetPoint("TOPLEFT", PAD, -62)
    rule:SetPoint("TOPRIGHT", -PAD, -62)
    rule:SetHeight(1)

    local scroll = CreateFrame("ScrollFrame", nil, page, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", PAD, -68)
    scroll:SetPoint("BOTTOMRIGHT", -PAD - 12, PAD)
    S.StyleScrollBar(scroll)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll:SetScript("OnSizeChanged", function(_, w) content:SetWidth(w) end)

    local pool = {}
    local function Row(i)
        if not pool[i] then
            local r = CreateFrame("Frame", nil, content)
            r:SetHeight(ROW_H)
            r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
            r:SetPoint("RIGHT", content, "RIGHT")
            r.name = S.Text(r, "GameFontHighlight")
            r.name:SetPoint("LEFT", 2, 0)
            r.version = S.Text(r, "GameFontHighlight")
            r.version:SetPoint("LEFT", 240, 0)
            r.version:SetTextColor(unpack(C.text))
            r.word = S.Text(r, "GameFontHighlight")
            r.word:SetPoint("LEFT", 400, 0)
            local line = S.Solid(r, C.line, "BORDER")
            line:SetPoint("BOTTOMLEFT")
            line:SetPoint("BOTTOMRIGHT")
            line:SetHeight(1)
            pool[i] = r
        end
        return pool[i]
    end

    function page.Refresh()
        local list = RCPL_VersionCheck_Rows()
        local have = 0
        for i, e in ipairs(list) do
            if e.version then have = have + 1 end
            local r = Row(i)
            r.name:SetText(ColoredName(e.name, e.class))
            r.version:SetText(e.version or "")
            r.word:SetText(e.word)
            r.word:SetTextColor(unpack(TONES[e.tone]))
            r:Show()
        end
        for i = #list + 1, #pool do pool[i]:Hide() end
        content:SetHeight(math.max(1, #list * ROW_H))
        sub:SetText(#list > 1 and string.format("%d of %d have the addon", have, #list)
            or "Check the group or the guild to see who has the addon.")
    end

    redraw = function() if page:IsVisible() then page.Refresh() end end
    -- The list always starts with you.
    if #rowOrder == 0 then RCPL_VersionCheck_Reset(UnitName("player"), RCPLAddon:GetVersion()) end
end
