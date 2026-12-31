-- Aussehen: flache dunkle Fenster, Schriften, Einstellungen
local _, ns = ...
local L = ns.L

local WHITE = "Interface\\Buttons\\WHITE8X8"
local DEFAULTS = {
    width = 940, height = 570, listWidth = 270, headFont = "Friz Quadrata", textFont = "Arial Narrow",
    headSize = 14, textSize = 13, outline = "OUTLINE",
    theme = "dark", accentMode = "custom", accentR = 0.05, accentG = 0.82, accentB = 0.62, alpha = 0.92, accentA = 1, bgR = 0.05, bgG = 0.05, bgB = 0.06,
    showUpgrade = true, showSockets = true, showEnchants = true,
    colGS = 0, colUp = 0, colEnch = 0, colSock = 0, colNeed = 0, needL = 0, needW = 0, needH = 22, blockCombat = true, autoRemove = true, halfCrests = false, showTier = true, inviteGuild = true, inviteFriends = true, lootW = 660, lootH = 620, lootIcon = 32,
    weekColW = 78, weekRowH = 20, weekR = 1, weekG = 1, weekB = 1,
}
local GAME_FONTS = {
    ["Friz Quadrata"] = "Fonts\\FRIZQT__.TTF", ["Arial Narrow"] = "Fonts\\ARIALN.TTF",
    ["Morpheus"] = "Fonts\\MORPHEUS.TTF", ["Skurri"] = "Fonts\\SKURRI.TTF",
}
local OUTLINES = { { "", "Normal" }, { "OUTLINE", L("Fett (Umriss)") }, { "THICKOUTLINE", L("Sehr fett") } }

local THEMES = { { "dark", L("Dunkel") }, { "black", L("Schwarz") }, { "gray", L("Grau") }, { "accent", L("Akzent getönt") }, { "custom", L("Eigene Farbe") } }
local BACKGROUND = { dark = { 0.05, 0.05, 0.06 }, black = { 0, 0, 0 }, gray = { 0.14, 0.14, 0.15 } }
local panels, bars, highlights = {}, {}, {}
local tinted = {} -- Texte in Akzentfarbe

ns.fontHead = CreateFont("CharUebersichtFontHead")
ns.fontList = CreateFont("CharUebersichtFontList")
ns.fontText = CreateFont("CharUebersichtFontText")
ns.fontSmall = CreateFont("CharUebersichtFontSmall")
ns.fontWeek = CreateFont("CharUebersichtFontWeek")

local filled -- Standardwerte nur einmal je Einstellungstabelle eintragen
function ns.Settings()
    CharUebersichtDB.settings = CharUebersichtDB.settings or {}
    local s = CharUebersichtDB.settings
    if s == filled then return s end
    filled = s
    for k, v in pairs(DEFAULTS) do
        if s[k] == nil then s[k] = v end
    end
    -- Liste links: ohne eigene Wahl wie die Ueberschriften
    s.listFont = s.listFont or s.headFont
    s.listSize = s.listSize or s.headSize
    s.listOutline = s.listOutline or s.outline
    s.rowHeight = s.rowHeight or 36
    -- Woche-Fenster: ohne eigene Wahl wie der normale Text
    s.weekFont = s.weekFont or s.textFont
    s.weekSize = s.weekSize or s.textSize
    s.weekZoom = s.weekZoom or math.floor((s.weekScale or 1) * 100 + 0.5) -- Skalierung in Prozent
    return s
end

-- Schriften des Spiels plus die aus anderen Add-ons (LibSharedMedia), falls vorhanden
local function Fonts(withNames)
    local all, names = {}, {}
    for name, path in pairs(GAME_FONTS) do all[name] = path end
    local lib = LibStub and LibStub("LibSharedMedia-3.0", true)
    if lib then
        for name, path in pairs(lib:HashTable("font")) do all[name] = path end
    end
    if withNames then
        for name in pairs(all) do names[#names + 1] = name end
        table.sort(names)
    end
    return all, names
end

function ns.ApplyFonts()
    local s, all = ns.Settings(), Fonts()
    local function Apply(font, name, size, r, g, b, outline)
        font:SetFont(all[name] or GAME_FONTS["Friz Quadrata"], size, outline or s.outline)
        font:SetTextColor(r, g, b)
    end
    Apply(ns.fontHead, s.headFont, s.headSize, 1, 1, 1)
    Apply(ns.fontList, s.listFont, s.listSize, 1, 1, 1, s.listOutline)
    Apply(ns.fontText, s.textFont, s.textSize, 0.95, 0.95, 0.95)
    Apply(ns.fontWeek, s.weekFont, s.weekSize, s.weekR, s.weekG, s.weekB)
    Apply(ns.fontSmall, s.textFont, math.max(9, s.textSize - 2), 0.65, 0.65, 0.65)
end

-- true, wenn das Oeffnen gerade gesperrt ist (mit Hinweis im Chat)
function ns.Blocked()
    if ns.Settings().blockCombat and InCombatLockdown and InCombatLockdown() then
        print(L("|cffffd100Meine Charaktere:|r ") .. L("Im Kampf gesperrt."))
        return true
    end
    return false
end

function ns.Accent()
    local s = ns.Settings()
    if s.accentMode == "class" then
        local col = RAID_CLASS_COLORS and RAID_CLASS_COLORS[select(2, UnitClass("player"))]
        if col then return col.r, col.g, col.b end
    end
    return s.accentR, s.accentG, s.accentB
end

function ns.ApplyTheme()
    local r, g, b = ns.Accent()
    local s = ns.Settings()
    local bg = BACKGROUND[s.theme] or { r * 0.12, g * 0.12, b * 0.12 }
    if s.theme == "custom" then bg = { s.bgR, s.bgG, s.bgB } end
    for _, f in ipairs(panels) do f:SetBackdropColor(bg[1], bg[2], bg[3], f.alpha or ns.Settings().alpha) end
    for _, bar in ipairs(bars) do bar:SetColorTexture(0.14, 0.14, 0.15, 1) end
    for _, fs in ipairs(tinted) do fs:SetTextColor(r, g, b) end
    for _, hl in ipairs(highlights) do hl:SetVertexColor(r, g, b, hl.alpha or 0.35 * ns.Settings().accentA) end
end

function ns.Skin(frame, r, g, b, a)
    frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
    frame:SetBackdropColor(r, g, b, a)
    frame:SetBackdropBorderColor(0, 0, 0, 1)
end

function ns.Button(parent, label, width, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width, 22)
    ns.Skin(b, 0.2, 0.2, 0.21, 0.97)
    local fs = b:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(ns.fontText)
    fs:SetPoint("CENTER")
    fs:SetText(label)
    b:SetHighlightTexture(WHITE, "ADD")
    local hl = b:GetHighlightTexture()
    if hl then
        highlights[#highlights + 1] = hl
        local r, g, bl = ns.Accent()
        hl:SetVertexColor(r, g, bl, 0.35)
    end
    b:SetScript("OnClick", onClick)
    return b
end

-- Schmaler Scrollbalken ohne Pfeile in der Akzentfarbe
function ns.ScrollFrame(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent)
    local bar = CreateFrame("Slider", nil, scroll)
    bar:SetOrientation("VERTICAL")
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 6, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 6, 0)
    bar:SetWidth(5)
    bar:SetHitRectInsets(-4, -4, 0, 0) -- etwas leichter zu greifen
    bar:SetThumbTexture(WHITE)
    bar:SetMinMaxValues(0, 0)
    bar:SetValue(0)
    local thumb = bar:GetThumbTexture()
    if thumb then
        thumb:SetSize(5, 40)
        thumb.alpha = 1
        highlights[#highlights + 1] = thumb
        local r, g, b = ns.Accent()
        thumb:SetVertexColor(r, g, b, 1)
    end
    bar:Hide()
    bar:SetScript("OnValueChanged", function(_, value) scroll:SetVerticalScroll(value) end)

    local function Update(range)
        range = range or scroll:GetVerticalScrollRange() or 0
        local height = scroll:GetHeight() or 0
        bar:SetMinMaxValues(0, range)
        bar:SetShown(range > 0.5)
        if thumb and height > 0 then
            thumb:SetHeight(math.max(24, height * height / (height + range)))
        end
        if (scroll:GetVerticalScroll() or 0) > range then scroll:SetVerticalScroll(range) end
    end
    scroll:SetScript("OnScrollRangeChanged", function(_, _, range) Update(range) end)
    scroll:SetScript("OnSizeChanged", function() Update() end)
    scroll:SetScript("OnVerticalScroll", function(_, offset) bar:SetValue(offset) end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        local target = (self:GetVerticalScroll() or 0) - delta * 40
        self:SetVerticalScroll(math.max(0, math.min(range, target)))
    end)
    scroll.bar = bar
    return scroll
end

-- Bei Items im Add-on kein "Ausgeruestet"-Vergleichsfenster; im restlichen Spiel bleibt es
for _, compare in ipairs({ ShoppingTooltip1, ShoppingTooltip2 }) do
    compare:HookScript("OnShow", function(self)
        local owner = GameTooltip:GetOwner()
        if owner and owner.noCompare then self:Hide() end
    end)
end

-- Frueher gezogene Fenstergroesse behalten (die Ecke zum Ziehen gibt es nicht mehr)
function ns.KeepScale(f, key)
    f:SetScale(ns.Settings()[key] or 1)
end

function ns.Panel(name, width, height, title)
    ns.ApplyFonts()
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(width, height)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    ns.Skin(f, 0.03, 0.03, 0.03, 0.88)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local bar = f:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("TOPLEFT", 1, -1)
    bar:SetPoint("TOPRIGHT", -1, -1)
    bar:SetHeight(24)
    f.TitleText = f:CreateFontString(nil, "OVERLAY")
    f.TitleText:SetFontObject(ns.fontHead)
    f.TitleText:SetPoint("TOP", 0, -6)
    f.TitleText:SetText(title or "")
    tinted[#tinted + 1] = f.TitleText
    local close = ns.Button(f, "X", 22, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -2, -2)
    if name then tinsert(UISpecialFrames, name) end
    panels[#panels + 1], bars[#bars + 1] = f, bar
    ns.ApplyTheme()
    return f
end

---------------------------------------------------------------------------
-- Einstellungsfenster
---------------------------------------------------------------------------
local options

local function Changed()
    ns.ApplyFonts()
    ns.ApplyTheme()
    if ns.Layout then ns.Layout() end
    if ns.Refresh then ns.Refresh() end
    if ns.RefreshPicker then ns.RefreshPicker() end
    if ns.RefreshWeek then ns.RefreshWeek() end
end

local activeTab = 1

-- Aufbau des Einstellungsfensters
local WIN_W, WIN_H = 820, 690
local CARD_X, CARD_W = 190, 618
local CONTROL_X, CONTROL_W = CARD_X + 226, CARD_W - 226 - 14

local function Tint(fs)
    tinted[#tinted + 1] = fs
    local r, g, b = ns.Accent()
    fs:SetTextColor(r, g, b)
    return fs
end

local function Accented(texture, alpha)
    texture:SetColorTexture(1, 1, 1, 1)
    texture.alpha = alpha
    highlights[#highlights + 1] = texture
    local r, g, b = ns.Accent()
    texture:SetVertexColor(r, g, b, alpha)
    return texture
end

local function Line(x, y, width, height, r, g, b, a)
    local t = options:CreateTexture(nil, "OVERLAY")
    t:SetColorTexture(r, g, b, a)
    t:SetPoint("TOPLEFT", x, y)
    t:SetSize(width, height)
    return t
end

local function Label(y, text, font)
    local fs = options:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(font or ns.fontText)
    fs:SetPoint("TOPLEFT", CARD_X + 14, y - 3)
    fs:SetText(text)
    return fs
end

-- Umrandete Karte mit Ueberschrift in Akzentfarbe und Trennlinie
local function Card(y, rows, title)
    local height = 40 + rows * 32
    local fill = options:CreateTexture(nil, "ARTWORK")
    fill:SetColorTexture(1, 1, 1, 0.02)
    fill:SetPoint("TOPLEFT", CARD_X, y)
    fill:SetSize(CARD_W, height)
    for _, edge in ipairs({ { CARD_X, y, CARD_W, 1 }, { CARD_X, y - height + 1, CARD_W, 1 },
        { CARD_X, y, 1, height }, { CARD_X + CARD_W - 1, y, 1, height }, { CARD_X, y - 30, CARD_W, 1 } }) do
        Line(edge[1], edge[2], edge[3], edge[4], 1, 1, 1, 0.14)
    end
    local fs = options:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(ns.fontHead)
    fs:SetPoint("TOPLEFT", CARD_X + 14, y - 8)
    fs:SetText(title)
    Tint(fs)
    return y - 40, y - height - 10 -- erste Zeile, naechste Karte
end

local function Slider(y, key, label, min, max)
    Label(y, label)
    -- Zahl rechts: anklicken, Wert eintippen, Enter
    local value = CreateFrame("EditBox", nil, options, "BackdropTemplate")
    value:SetSize(52, 22)
    value:SetPoint("TOPLEFT", CONTROL_X + CONTROL_W - 52, y)
    ns.Skin(value, 0.08, 0.08, 0.09, 1)
    value:SetBackdropBorderColor(1, 1, 1, 0.18)
    value:SetFontObject(ns.fontText)
    value:SetJustifyH("CENTER")
    value:SetAutoFocus(false)
    value:SetMaxLetters(5)
    local track = CONTROL_W - 52 - 8 - 44
    local sl = CreateFrame("Slider", nil, options, "BackdropTemplate")
    sl:SetOrientation("HORIZONTAL")
    sl:SetSize(track, 4)
    sl:SetPoint("TOPLEFT", CONTROL_X + 22, y - 9)
    sl:SetHitRectInsets(0, 0, -8, -8)
    ns.Skin(sl, 0.22, 0.22, 0.24, 1)
    sl:SetThumbTexture(WHITE)
    local thumb = sl:GetThumbTexture()
    if thumb then
        thumb:SetSize(8, 16)
        thumb.alpha = 1
        highlights[#highlights + 1] = thumb
        local r, g, b = ns.Accent()
        thumb:SetVertexColor(r, g, b, 1)
        -- gefuellter Teil links vom Griff
        local fill = sl:CreateTexture(nil, "ARTWORK")
        Accented(fill, 0.55)
        fill:SetPoint("TOPLEFT", sl, "TOPLEFT", 0, 0)
        fill:SetPoint("BOTTOMRIGHT", thumb, "CENTER", 0, -2)
    end
    sl:SetMinMaxValues(min, max)
    sl:SetValueStep(1) -- jeder Wert moeglich, nicht nur grobe Schritte
    sl:SetObeyStepOnDrag(true)
    local function Show() value:SetText(tostring(ns.Settings()[key])) end
    sl:SetScript("OnValueChanged", function(_, v)
        local new = math.floor(v + 0.5)
        if ns.Settings()[key] == new then return Show() end
        ns.Settings()[key] = new
        Show()
        Changed()
    end)
    sl:SetValue(ns.Settings()[key])
    Show()
    local function Typed(self)
        local n = tonumber((self:GetText() or ""):match("^%s*(-?%d+)%s*$"))
        self:ClearFocus()
        if n then sl:SetValue(math.max(min, math.min(max, n))) end -- zu gross/klein: Grenzwert
        Show()
    end
    value:SetScript("OnEnterPressed", Typed)
    value:SetScript("OnEscapePressed", function(self) self:ClearFocus() Show() end)
    value:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    value:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) Show() end)
    -- Pfeile links und rechts: genau um 1 kleiner oder groesser
    for _, arrow in ipairs({ { "<", -1, CONTROL_X }, { ">", 1, CONTROL_X + 22 + track + 6 } }) do
        local button = ns.Button(options, arrow[1], 16, function()
            sl:SetValue(math.max(min, math.min(max, ns.Settings()[key] + arrow[2])))
        end)
        button:SetSize(16, 18)
        button:SetPoint("TOPLEFT", arrow[3], y - 2)
    end
end

local function FontList()
    local _, names = Fonts(true)
    local list = {}
    for i, name in ipairs(names) do list[i] = { name, name } end
    return list
end

-- Flache Auswahlliste im Stil des Fensters
local function Choice(y, key, label, list)
    Label(y, label)
    local d = CreateFrame("DropdownButton", nil, options, "BackdropTemplate")
    d:SetSize(CONTROL_W, 22)
    d:SetPoint("TOPLEFT", CONTROL_X, y)
    ns.Skin(d, 0.18, 0.18, 0.19, 1)
    local text = d:CreateFontString(nil, "OVERLAY")
    text:SetFontObject(ns.fontText)
    text:SetPoint("LEFT", 8, 0)
    local arrow = d:CreateFontString(nil, "OVERLAY")
    arrow:SetFontObject(ns.fontSmall)
    arrow:SetPoint("RIGHT", -8, 0)
    arrow:SetText("v")
    local function Show()
        local current = ns.Settings()[key]
        for _, entry in ipairs(list()) do
            if entry[1] == current then
                text:SetText(entry[2])
                return
            end
        end
        text:SetText(tostring(current or ""))
    end
    Show()
    d:SetupMenu(function(_, root)
        if root.SetScrollMode then root:SetScrollMode(300) end
        for _, entry in ipairs(list()) do
            root:CreateRadio(entry[2],
                function() return ns.Settings()[key] == entry[1] end,
                function()
                    ns.Settings()[key] = entry[1]
                    Show()
                    Changed()
                end)
        end
    end)
end

local swatches = {}

local function UpdateSwatches()
    local s = ns.Settings()
    for mode, sw in pairs(swatches) do
        if mode == "week" then
            sw:SetBackdropColor(s.weekR, s.weekG, s.weekB, 1)
        elseif mode == "background" then
            sw:SetBackdropColor(s.bgR, s.bgG, s.bgB, 1)
        elseif mode == "class" then
            local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[select(2, UnitClass("player"))]
            if color then sw:SetBackdropColor(color.r, color.g, color.b, 1) end
        else
            sw:SetBackdropColor(s.accentR, s.accentG, s.accentB, 1)
        end
        local v = s.accentMode == mode and 1 or 0
        if mode == "background" or mode == "week" then v = 0.5 end
        sw:SetBackdropBorderColor(v, v, v, 1)
    end
end

local function PickColor()
    local s = ns.Settings()
    local oldMode, r, g, b, a = s.accentMode, s.accentR, s.accentG, s.accentB, s.accentA
    s.accentMode = "custom"
    UpdateSwatches()
    Changed()
    ColorPickerFrame:SetupColorPickerAndShow({
        r = r, g = g, b = b, hasOpacity = true, opacity = a,
        opacityFunc = function()
            s.accentA = math.max(0.1, ColorPickerFrame:GetColorAlpha())
            Changed()
        end,
        swatchFunc = function()
            s.accentR, s.accentG, s.accentB = ColorPickerFrame:GetColorRGB()
            UpdateSwatches()
            Changed()
        end,
        cancelFunc = function()
            s.accentMode, s.accentR, s.accentG, s.accentB, s.accentA = oldMode, r, g, b, a
            UpdateSwatches()
            Changed()
        end,
    })
    ColorPickerFrame:SetFrameStrata("FULLSCREEN_DIALOG")
    ColorPickerFrame:ClearAllPoints()
    ColorPickerFrame:SetPoint("TOPLEFT", options, "TOPRIGHT", 8, 0)
    ColorPickerFrame:Raise()
end

local function PickWeekColor()
    local s = ns.Settings()
    local r, g, b = s.weekR, s.weekG, s.weekB
    local function Set(nr, ng, nb)
        s.weekR, s.weekG, s.weekB = nr, ng, nb
        UpdateSwatches()
        Changed()
    end
    ColorPickerFrame:SetupColorPickerAndShow({
        r = r, g = g, b = b, hasOpacity = false,
        swatchFunc = function() Set(ColorPickerFrame:GetColorRGB()) end,
        cancelFunc = function() Set(r, g, b) end,
    })
    ColorPickerFrame:SetFrameStrata("FULLSCREEN_DIALOG")
    ColorPickerFrame:ClearAllPoints()
    ColorPickerFrame:SetPoint("TOPLEFT", options, "TOPRIGHT", 8, 0)
    ColorPickerFrame:Raise()
end

local function PickBackground()
    local s = ns.Settings()
    local old = { s.theme, s.bgR, s.bgG, s.bgB, s.alpha }
    local function Take()
        s.theme = "custom"
        s.bgR, s.bgG, s.bgB = ColorPickerFrame:GetColorRGB()
        s.alpha = math.max(0.2, ColorPickerFrame:GetColorAlpha()) -- nie ganz unsichtbar
        UpdateSwatches()
        Changed()
    end
    ColorPickerFrame:SetupColorPickerAndShow({
        r = s.bgR, g = s.bgG, b = s.bgB, hasOpacity = true, opacity = s.alpha,
        swatchFunc = Take, opacityFunc = Take,
        cancelFunc = function()
            s.theme, s.bgR, s.bgG, s.bgB, s.alpha = old[1], old[2], old[3], old[4], old[5]
            UpdateSwatches()
            Changed()
        end,
    })
    ColorPickerFrame:SetFrameStrata("FULLSCREEN_DIALOG")
    ColorPickerFrame:ClearAllPoints()
    ColorPickerFrame:SetPoint("TOPLEFT", options, "TOPRIGHT", 8, 0)
    ColorPickerFrame:Raise()
end

local function Swatch(x, y, mode, tip, onClick)
    local sw = CreateFrame("Button", nil, options, "BackdropTemplate")
    sw:SetSize(22, 22)
    sw:SetPoint("TOPLEFT", x, y)
    sw:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 2 })
    sw:SetScript("OnClick", onClick)
    sw:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(tip)
        GameTooltip:Show()
    end)
    sw:SetScript("OnLeave", function() GameTooltip:Hide() end)
    swatches[mode] = sw
end

-- Haken-Kaestchen: ausgefuellt in Akzentfarbe, wenn an
local function Check(y, key, label)
    local c = CreateFrame("Button", nil, options, "BackdropTemplate")
    c:SetSize(18, 18)
    c:SetPoint("TOPLEFT", CARD_X + 14, y - 1)
    c:SetHitRectInsets(0, -320, -4, -4) -- auch der Text ist anklickbar
    ns.Skin(c, 0.18, 0.18, 0.19, 1)
    local mark = c:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("TOPLEFT", 2, -2)
    mark:SetPoint("BOTTOMRIGHT", -2, 2)
    Accented(mark, 1)
    mark:SetShown(ns.Settings()[key])
    c:SetScript("OnClick", function()
        ns.Settings()[key] = not ns.Settings()[key]
        mark:SetShown(ns.Settings()[key])
        Changed()
    end)
    local fs = c:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(ns.fontText)
    fs:SetPoint("LEFT", c, "RIGHT", 10, 0)
    fs:SetText(label)
end

function ns.OpenSettings()
    if not options then
        local window = ns.Panel("CharUebersichtOptions", WIN_W, WIN_H, L("Meine Charaktere") .. "  -  " .. L("Einstellungen"))
        window:Hide()
        window:SetFrameStrata("DIALOG") -- Auswahllisten oeffnen eine Ebene darueber
        window.alpha = 1 -- deckend, damit das Hauptfenster nicht durchscheint
        ns.ApplyTheme()
        options = window

        -- Navigation links
        Line(8, -32, 170, WIN_H - 40, 1, 1, 1, 0.04)
        Line(184, -28, 1, WIN_H - 32, 1, 1, 1, 0.12)
        local pages, entries = {}, {}
        local function ShowTab(index)
            activeTab = index
            if pages.scroll then pages.scroll:SetShown(index == 1) end
            for i, page in ipairs(pages) do
                page:SetShown(i == index)
                entries[i].back:SetShown(i == index)
                entries[i].mark:SetShown(i == index)
            end
        end
        local navY = -38
        for _, group in ipairs({
            { L("ALLGEMEIN"), L("Fenster"), L("Farbe"), L("Schriftart"), L("Sichtbarkeit"), L("Einladungen") },
        }) do
            local head = window:CreateFontString(nil, "OVERLAY")
            head:SetFontObject(ns.fontSmall)
            head:SetPoint("TOP", window, "TOPLEFT", 93, navY)
            head:SetText(group[1])
            Tint(head)
            navY = navY - 18
            for g = 2, #group do
                local index = #entries + 1
                local entry = CreateFrame("Button", nil, window)
                entry:SetSize(170, 24)
                entry:SetPoint("TOPLEFT", 8, navY)
                entry.back = entry:CreateTexture(nil, "BACKGROUND")
                entry.back:SetAllPoints()
                Accented(entry.back, 0.25)
                entry.mark = entry:CreateTexture(nil, "ARTWORK")
                entry.mark:SetPoint("TOPLEFT")
                entry.mark:SetPoint("BOTTOMLEFT")
                entry.mark:SetWidth(3)
                Accented(entry.mark, 1)
                local text = entry:CreateFontString(nil, "OVERLAY")
                text:SetFontObject(ns.fontText)
                text:SetPoint("LEFT", 14, 0)
                text:SetText(group[g])
                entry:SetHighlightTexture(WHITE, "ADD")
                local hover = entry:GetHighlightTexture()
                if hover then hover:SetVertexColor(1, 1, 1, 0.08) end
                entry:SetScript("OnClick", function() ShowTab(index) end)
                entries[index] = entry
                pages[index] = CreateFrame("Frame", nil, window)
                pages[index]:SetAllPoints(window)
                navY = navY - 25
            end
            navY = navY - 8
        end

        local y, nextY
        -- Fenster
        options = pages[1] -- Regler und Auswahlen in diese Seite setzen
        y, nextY = Card(-34, 2, L("Fenster"))
        Slider(y, "width", L("Breite"), 900, 2000)
        Slider(y - 32, "height", L("Höhe"), 520, 900)
        options = pages[2] -- eigene Seite
        y = Card(-34, 3, L("Farben"))
        Choice(y, "theme", L("Optik-Thema"), function() return THEMES end)
        Label(y - 32, L("Akzentfarbe"))
        Swatch(CONTROL_X, y - 32, "class", L("Klassenfarbe"), function()
            ns.Settings().accentMode = "class"
            UpdateSwatches()
            Changed()
        end)
        Swatch(CONTROL_X + 30, y - 32, "custom", L("Eigene Farbe und Deckkraft wählen"), PickColor)
        Label(y - 64, L("Hintergrundfarbe"))
        Swatch(CONTROL_X, y - 64, "background", L("Farbe und Transparenz wählen"), PickBackground)
        UpdateSwatches()
        -- Schrift
        options = pages[3]
        y = Card(-34, 5, L("Schrift"))
        Choice(y, "headFont", L("Schriftart Überschriften"), FontList)
        Choice(y - 32, "textFont", L("Schriftart Text"), FontList)
        Choice(y - 64, "outline", L("Dicke der Schrift"), function() return OUTLINES end)
        Slider(y - 96, "headSize", L("Größe Überschriften"), 11, 18)
        Slider(y - 128, "textSize", L("Größe Text"), 10, 16)
        -- Zweite Karte auf der Schrift-Seite: linke Charakterliste
        y = Card(-244, 5, L("Charakterschriftart und GS Schriftart"))
        Choice(y, "listFont", L("Schriftart"), FontList)
        Choice(y - 32, "listOutline", L("Dicke der Schrift"), function() return OUTLINES end)
        Slider(y - 64, "listSize", L("Größe"), 10, 22)
        Slider(y - 96, "rowHeight", L("Zeilenhöhe"), 22, 50)
        Slider(y - 128, "listWidth", L("Breite der Liste"), 170, 400)
        -- Sichtbarkeit
        options = pages[4]
        y = Card(-34, 7, L("Sichtbarkeit"))
        Check(y, "showUpgrade", L("Aufwertung in der Liste anzeigen"))
        Check(y - 32, "showEnchants", L("Verzauberungen in der Liste anzeigen"))
        Check(y - 64, "showSockets", L("Sockel in der Liste anzeigen"))
        Check(y - 96, "showTier", L("Tier-Set-Leiste im Beutefenster"))
        Check(y - 128, "autoRemove", L("Erhaltene Items entfernen"))
        Check(y - 160, "halfCrests", L("Marken immer zum halben Preis"))
        Check(y - 192, "blockCombat", L("Im Kampf schließen und sperren"))
        -- Einladungen
        options = pages[5]
        y = Card(-34, 3, L("Gruppeneinladungen"))
        Check(y, "inviteGuild", L("Von Gildenmitgliedern automatisch annehmen"))
        Check(y - 32, "inviteFriends", L("Von Freunden annehmen (auch Battle.net)"))
        Label(y - 64, L("Alle anderen Einladungen bleiben offen."), ns.fontSmall)
        -- Direkt unter "Fenster": Woche-Fenster
        options = pages[1]
        y = Card(-148, 6, L("Wochencheck"))
        Slider(y, "weekColW", L("Breite (Spalten)"), 60, 140)
        Slider(y - 32, "weekRowH", L("Höhe (Zeilen)"), 16, 34)
        Choice(y - 64, "weekFont", L("Schriftart"), FontList)
        Label(y - 96, L("Schriftfarbe"))
        Swatch(CONTROL_X, y - 96, "week", L("Schriftfarbe wählen"), PickWeekColor)
        Slider(y - 128, "weekSize", L("Schriftgröße"), 9, 18)
        Slider(y - 160, "weekZoom", L("Skalierung in %"), 50, 200)
        UpdateSwatches()
        -- Dritte Karte auf der Fenster-Seite: Spalten verschieben
        options = pages[1]
        y = Card(-536, 4, L("GS, Aufwertung, Verzauberung, Sockel verschieben"))
        Slider(y, "colGS", L("GS"), -200, 300)
        Slider(y - 32, "colUp", L("Aufwertung"), -200, 300)
        Slider(y - 64, "colEnch", L("Verzauberung"), -200, 300)
        Slider(y - 96, "colSock", L("Sockel"), -200, 300)
        -- Vierte Karte: Felder der BiS-Liste
        y = Card(-714, 5, L("BiS-Liste"))
        Slider(y, "colNeed", L("Verschieben"), -200, 300)
        Slider(y - 32, "needL", L("Breite nach links"), -200, 500)
        Slider(y - 64, "needW", L("Breite nach rechts"), -200, 800)
        Slider(y - 96, "needH", L("Höhe"), 16, 44)
        Label(y - 128, L("0 = normale Position bzw. Breite"), ns.fontSmall)
        -- Karte unter "Fenster": Groesse des Beutefensters
        options = pages[1]
        y = Card(-390, 3, L("Beutefenster"))
        Slider(y, "lootW", L("Breite"), 660, 1400)
        Slider(y - 32, "lootH", L("Höhe"), 450, 900)
        Slider(y - 64, "lootIcon", L("Itemgröße"), 24, 36)
        options = window
        -- falls die Fenster-Seite laenger wird als das Fenster: Mausrad oder Balken
        local scroll = ns.ScrollFrame(window)
        scroll:SetPoint("TOPLEFT", CARD_X - 2, -30)
        scroll:SetPoint("BOTTOMRIGHT", -10, 22)
        scroll.bar:ClearAllPoints()
        scroll.bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 1, 0)
        scroll.bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 1, 0)
        local child = CreateFrame("Frame", nil, scroll)
        child:SetSize(CARD_W + 4, 894)
        scroll:SetScrollChild(child)
        pages[1]:SetParent(child)
        pages[1]:ClearAllPoints()
        pages[1]:SetSize(WIN_W, 932)
        pages[1]:SetPoint("TOPLEFT", child, "TOPLEFT", 2 - CARD_X, 30)
        pages.scroll = scroll
        ShowTab(activeTab)

        -- unten links: Import, Export, Charakter loeschen, Item-Diagnose, Zuruecksetzen
        local import = ns.Button(window, "Import", 154, function() ns.ShowIO(true) end)
        import:SetPoint("BOTTOMLEFT", 16, 120)
        local export = ns.Button(window, "Export", 154, function() ns.ShowIO(false) end)
        export:SetPoint("BOTTOMLEFT", 16, 94)
        local delete = ns.Button(window, L("Charakter löschen"), 154, function() ns.DeleteSelected() end)
        delete:SetPoint("BOTTOMLEFT", 16, 68)
        local diag = ns.Button(window, L("Item-Diagnose"), 154, function() ns.Diagnose() end)
        diag:SetPoint("BOTTOMLEFT", 16, 42)
        local reset = ns.Button(window, L("Zurücksetzen"), 154, function()
            CharUebersichtDB.settings = nil
            if CharUebersichtFrame and CharUebersichtFrame.SetScale then CharUebersichtFrame:SetScale(1) end
            if CharUebersichtPicker and CharUebersichtPicker.SetScale then CharUebersichtPicker:SetScale(1) end
            if CharUebersichtWeek and CharUebersichtWeek.SetScale then CharUebersichtWeek:SetScale(1) end
            options:Hide()
            options = nil
            Changed()
            ns.OpenSettings()
        end)
        reset:SetPoint("BOTTOMLEFT", 16, 16)
        ns.KeepScale(window, "optScale")
    end
    options:SetShown(not options:IsShown())
    if options:IsShown() then options:Raise() end
end
