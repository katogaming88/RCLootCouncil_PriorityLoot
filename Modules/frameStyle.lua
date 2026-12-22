-- Modules\frameStyle.lua
-- Shared look for the addon's windows. The gold helpers below are the old
-- look, still used by the windows that are not yet Raid Hub pages; RCPL_Style
-- at the bottom is the site's look (addon #27) used by everything new.

local BORDER_COLOR = { 0.71, 0.55, 0.15, 1 }
local HEADER_COLOR = { 0.71, 0.55, 0.15, 0.18 }
local TITLE_COLOR  = { 1, 0.82, 0 }

-- Window titles sit directly on the gold-tinted header strip (HEADER_COLOR),
-- not the plain dark panel body -- gold-on-gold-tint still clears WCAG's
-- luminance-only contrast math (they're different alpha/opacity, so the
-- strip stays dark), but reads as one flat hue at a glance. White text keeps
-- the title legible as text rather than a smear of gold, while borders and
-- buttons stay gold for the accent color.
local HEADING_COLOR = { 1, 1, 1 }

-- Applies the shared backdrop to any BackdropTemplate frame. Callers still
-- own size/point/strata/movability -- this only touches the skin.
function RCPL_ApplyPanelBackdrop(frame)
    frame:SetBackdrop({
        bgFile   = "Interface/Tooltips/UI-Tooltip-Background",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    frame:SetBackdropColor(0, 0, 0, 0.92)
    frame:SetBackdropBorderColor(unpack(BORDER_COLOR))
end

-- Gold-tinted strip behind a window's title, sized to fit just the title
-- (headerHeight) or the title plus a subtitle line beneath it.
function RCPL_CreateHeaderStrip(parent, headerHeight)
    local header = parent:CreateTexture(nil, "ARTWORK")
    header:SetPoint("TOPLEFT", 4, -4)
    header:SetPoint("TOPRIGHT", -4, -4)
    header:SetHeight(headerHeight or 34)
    header:SetColorTexture(unpack(HEADER_COLOR))
    return header
end

-- White GameFontNormalLarge title, centered at the top of the frame -- see
-- HEADING_COLOR above for why this isn't gold like the border/buttons.
function RCPL_CreateStyledTitle(parent, text)
    local titleText = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    titleText:SetPoint("TOP", 0, -12)
    titleText:SetText(text)
    titleText:SetTextColor(unpack(HEADING_COLOR))
    return titleText
end

-- 0.55 rather than the visually "dimmer" 0.4 -- 0.4 only clears ~3.0:1
-- against the button's dark fill, below WCAG AA's 4.5:1 for text (WCAG 1.4.3
-- exempts disabled controls, but there's no reason not to clear it anyway).
-- 0.55 lands at ~5.2:1 against the button fill and ~6.3:1 against the panel
-- background, comfortably past AA with margin to spare.
local DISABLED_COLOR = { 0.55, 0.55, 0.55, 1 }

-- Flat dark button with a thin gold edge, matching the panel skin -- used in
-- place of UIPanelButtonTemplate's red/brown Blizzard button art, which
-- clashed against the new tooltip-style background. WHITE8x8 (solid white)
-- is tinted separately for fill vs. edge so the same texture serves both.
function RCPL_CreateStyledButton(parent, width, height, text)
    local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
    btn:SetSize(width, height)
    btn:SetBackdrop({
        bgFile   = "Interface/Buttons/WHITE8x8",
        edgeFile = "Interface/Buttons/WHITE8x8",
        edgeSize = 1,
    })
    btn:SetBackdropColor(0.1, 0.1, 0.1, 0.95)
    btn:SetBackdropBorderColor(unpack(BORDER_COLOR))

    local label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("CENTER")
    label:SetTextColor(unpack(TITLE_COLOR))
    if text then label:SetText(text) end
    btn.label = label

    function btn:SetText(newText) label:SetText(newText) end
    function btn:GetText() return label:GetText() end

    local highlight = btn:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(unpack(TITLE_COLOR))
    highlight:SetAlpha(0.15)
    highlight:SetBlendMode("ADD")

    -- Text nudges down-right on press, same feedback UIPanelButtonTemplate
    -- gives, since the flat backdrop has no built-in pushed-state art.
    btn:SetScript("OnMouseDown", function(self)
        if self:IsEnabled() then label:SetPoint("CENTER", 1, -1) end
    end)
    btn:SetScript("OnMouseUp", function() label:SetPoint("CENTER") end)
    btn:SetScript("OnDisable", function(self)
        self:SetBackdropBorderColor(unpack(DISABLED_COLOR))
        label:SetTextColor(unpack(DISABLED_COLOR))
    end)
    btn:SetScript("OnEnable", function(self)
        self:SetBackdropBorderColor(unpack(BORDER_COLOR))
        label:SetTextColor(unpack(TITLE_COLOR))
    end)

    return btn
end

------------------------------------------------------------------------
-- The site's look (addon #27, Kat 2026-12-22): blue-slate panels, the
-- blue accent and one ember main button per window. Used by the Raid Hub
-- window, our voting window and the Full Priority Order panel. The gold
-- helpers above stay until the windows still using them become pages.
------------------------------------------------------------------------
local C = {
    canvas  = { 0.043, 0.055, 0.075, 0.97 },
    surface = { 0.075, 0.094, 0.125, 1 },
    raised  = { 0.102, 0.125, 0.161, 1 },
    line    = { 0.129, 0.157, 0.200, 1 },
    edge    = { 0.169, 0.200, 0.251, 1 },
    blue    = { 0.357, 0.612, 0.961, 1 },
    navOn   = { 0.110, 0.188, 0.314, 1 },
    ember   = { 0.949, 0.439, 0.247, 1 },
    text    = { 0.902, 0.922, 0.949, 1 },
    muted   = { 0.55, 0.60, 0.67, 1 },
}

local function Solid(parent, color, layer)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetColorTexture(unpack(color))
    return t
end

-- 1px outline around a frame, drawn as four thin textures.
local function Outline(f, color)
    local top = Solid(f, color, "BORDER"); top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(1)
    local bot = Solid(f, color, "BORDER"); bot:SetPoint("BOTTOMLEFT"); bot:SetPoint("BOTTOMRIGHT"); bot:SetHeight(1)
    local lft = Solid(f, color, "BORDER"); lft:SetPoint("TOPLEFT"); lft:SetPoint("BOTTOMLEFT"); lft:SetWidth(1)
    local rgt = Solid(f, color, "BORDER"); rgt:SetPoint("TOPRIGHT"); rgt:SetPoint("BOTTOMRIGHT"); rgt:SetWidth(1)
end

local function Text(parent, font, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(false)
    return fs
end

-- Flat scroll bar: no arrow buttons, a thin track and a muted thumb, in
-- place of WoW's stone-and-gold one.
local function StyleScrollBar(scroll)
    local bar = scroll.ScrollBar
    if not bar then return end
    for _, b in ipairs({ bar.ScrollUpButton, bar.ScrollDownButton }) do
        b:SetAlpha(0)
        b:EnableMouse(false)
    end
    bar:ClearAllPoints()
    bar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 14, 0)
    bar:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 14, 0)
    bar:SetWidth(6)
    local track = Solid(bar, C.line)
    track:SetAllPoints()
    local thumb = bar:GetThumbTexture()
    if thumb then
        thumb:SetColorTexture(unpack(C.muted))
        thumb:SetSize(6, 40)
    end
end

-- Flat button. main = the window's one ember button (dark text), else the
-- neutral raised one. Greys out when disabled.
local function Button(parent, w, h, label, main)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.bg = Solid(b, main and C.ember or C.raised)
    b.bg:SetAllPoints()
    Outline(b, main and C.ember or C.edge)
    b.label = Text(b, "GameFontHighlight", "CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetText(label)
    if main then
        b.label:SetTextColor(0.08, 0.06, 0.05)
        b.label:SetShadowOffset(0, 0)   -- the default shadow smears dark text
    end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    b:SetScript("OnDisable", function(self) self:SetAlpha(0.45) end)
    b:SetScript("OnEnable", function(self) self:SetAlpha(1) end)
    function b:SetText(t) self.label:SetText(t) end
    return b
end

-- A checkbox (round = false) or radio choice (round = true) with its label.
-- Clicking calls onClick(self); the caller decides the state and calls
-- SetOn, so a radio group stays in step with the saved setting. The radio
-- is drawn art (32px shown at 16, no pixel snapping): a masked square came
-- out jagged at this size.
local MEDIA = "Interface\\AddOns\\RCLootCouncil_PriorityLoot\\Media\\"
local function Choice(parent, label, round, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(18)
    local box = CreateFrame("Frame", nil, b)
    box:SetSize(round and 16 or 14, round and 16 or 14)
    box:SetPoint("LEFT")
    local SetOn
    if round then
        local t = box:CreateTexture(nil, "ARTWORK")
        t:SetAllPoints()
        t:SetSnapToPixelGrid(false)
        t:SetTexelSnappingBias(0)
        SetOn = function(on) t:SetTexture(MEDIA .. (on and "radio-on" or "radio-off")) end
    else
        Solid(box, C.muted):SetAllPoints()
        local inner = Solid(box, C.canvas, "BORDER")
        inner:SetPoint("TOPLEFT", 1, -1)
        inner:SetPoint("BOTTOMRIGHT", -1, 1)
        local fill = Solid(box, C.blue, "ARTWORK")
        fill:SetPoint("TOPLEFT", 1, -1)
        fill:SetPoint("BOTTOMRIGHT", -1, 1)
        SetOn = function(on) fill:SetShown(on and true or false) end
    end
    b.label = Text(b, "GameFontHighlight")
    b.label:SetPoint("LEFT", box, "RIGHT", 6, 0)
    b.label:SetText(label)
    b:SetWidth(22 + b.label:GetStringWidth())
    function b:SetOn(on) SetOn(on) end
    b:SetScript("OnClick", function(self) onClick(self) end)
    b:SetOn(false)
    return b
end

RCPL_Style = {
    C = C, Solid = Solid, Outline = Outline, Text = Text,
    StyleScrollBar = StyleScrollBar, Button = Button, Choice = Choice,
}
