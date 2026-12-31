-- Meine Charaktere: Fenster
local _, ns = ...
local L = ns.L

local main, listChild, detail, ioFrame
local listScroll
local rows, slotRows = {}, {}
local selected

local function ClassColor(class)
    local col = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if col then return col.r, col.g, col.b end
    return 1, 1, 1
end

local function Text(parent, font, x, y, width)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(font or ns.fontText)
    fs:SetPoint("TOPLEFT", x, y)
    if width then fs:SetWidth(width) end
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    return fs
end

local Button = ns.Button

-- Ein Eintrag aus der Beuteliste heisst intern "Name (Mythisch 334) - Boss".
-- Angezeigt wird "Name - Boss", die Schwierigkeit steht beim Drueberfahren.
local function SplitNeed(text)
    local name, level, boss = (text or ""):match("^(.-) %((%S+ %d+)%) %- (.+)$")
    return name, level, boss
end
ns.SplitNeed = SplitNeed

local function ShortNeed(text)
    local name, _, boss = SplitNeed(text)
    return name and (name .. " - " .. boss) or text
end
ns.ShortNeed = ShortNeed

local function Input(parent, width, onChange)
    local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    e:SetSize(width, 20)
    e:SetAutoFocus(false)
    e:SetFontObject(ns.fontText)
    e:SetTextInsets(5, 5, 0, 0)
    ns.Skin(e, 0.1, 0.1, 0.1, 0.95)
    e:SetMaxLetters(200)
    e:SetScript("OnEnterPressed", e.ClearFocus)
    e:SetScript("OnEscapePressed", e.ClearFocus)
    e:SetScript("OnTextChanged", function(self, userInput)
        local c = selected and CharUebersichtDB.chars[selected]
        if userInput and c then
            onChange(c, self:GetText())
            c.notesUpdated = time()
        end
    end)
    return e
end

-- Schluessel des Charakters, mit dem man gerade spielt
local function OnlineKey()
    local name, realm = UnitName("player"), GetRealmName()
    if name and realm then return name .. "-" .. realm end
end

-- Gegenstandsstufe mit zwei Nachkommastellen (im deutschen Client mit Komma)
local function ItemLevelText(c)
    if not c.ilvlExact then return tostring(c.ilvl or 0) end
    local text = string.format("%.2f", c.ilvlExact)
    if not GetLocale or GetLocale() == "deDE" then text = text:gsub("%.", ",") end
    return text
end
ns.ItemLevelText = ItemLevelText

-- Eigene Reihenfolge; neue Charaktere kommen ans Ende
local function SortedKeys()
    local chars = CharUebersichtDB.chars
    local order, seen = {}, {}
    for _, key in ipairs(CharUebersichtDB.order or {}) do
        if chars[key] and not seen[key] then
            order[#order + 1], seen[key] = key, true
        end
    end
    local new = {}
    for key in pairs(chars) do
        if not seen[key] then new[#new + 1] = key end
    end
    table.sort(new, function(a, b)
        local ia, ib = chars[a].ilvl or 0, chars[b].ilvl or 0
        if ia ~= ib then return ia > ib end
        return a < b
    end)
    for _, key in ipairs(new) do order[#order + 1] = key end
    CharUebersichtDB.order = order
    return order
end

ns.SortedKeys = SortedKeys

function ns.MoveChar(key, targetKey)
    local order, from, to = SortedKeys(), nil, nil
    for i, k in ipairs(order) do
        if k == key then from = i end
        if k == targetKey then to = i end
    end
    if from and to and from ~= to then
        table.remove(order, from)
        table.insert(order, to, key)
    end
    ns.Refresh()
    if ns.RefreshWeek then ns.RefreshWeek() end
end

-- Aufwertung und Sockel werden aus dem gespeicherten Link gelesen
local function UpgradeText(item)
    local info = ns.UpgradeInfo(item)
    if not info or not info.maxLevel or info.maxLevel == 0 then return "" end
    return string.format("%s %d/%d", info.trackString or "", info.currentLevel or 0, info.maxLevel)
end

local CREST_PER_RANK = 20 -- Saison 2, mit Rabatt-Erfolg die Haelfte

-- Fuer welche Saison die Erfolge und Kosten oben gelten. Die Kennung der laufenden Saison wird beim
-- ersten Start gemerkt; aendert sie sich, faellt der Rabatt weg, bis das Add-on neue Werte hat.
local CREST_DATA = 2

function ns.NewCrestSeason()
    local id = C_SeasonInfo and C_SeasonInfo.GetCurrentDisplaySeasonID and C_SeasonInfo.GetCurrentDisplaySeasonID()
    if not (id and id > 0) then return false end -- zwischen zwei Saisons: nichts aendern
    local known = CharUebersichtDB.crestSeason
    if not (known and known.data == CREST_DATA) then
        CharUebersichtDB.crestSeason = { data = CREST_DATA, id = id }
        return false
    end
    if known.id == id then return false end
    if not known.cleared then -- den Haken "halber Preis" einmal herausnehmen
        known.cleared = true
        ns.Settings().halfCrests = false
    end
    return true
end

local function Discounted(c, track)
    local new = ns.NewCrestSeason()
    if ns.Settings().halfCrests then return true end
    if new then return false end
    for _, a in ipairs(ns.CREST_ACHIEVEMENTS) do
        if track == a.de or track == a.en then
            if c.discount and c.discount[a.id] then return true end
            -- direkt nachsehen, falls der Charakter noch nicht neu eingelesen wurde
            return GetAchievementInfo and select(4, GetAchievementInfo(a.id)) or false
        end
    end
end

-- Fehlende Marken aller angelegten Teile, je Aufwertungspfad
function ns.CrestText(c)
    local sum, order, total = {}, {}, 0
    for _, item in pairs(c.equip) do
        local info = ns.UpgradeInfo(item)
        if info and info.maxLevel and info.currentLevel and info.currentLevel < info.maxLevel then
            local track = info.trackString or "?"
            if not sum[track] then order[#order + 1] = track end
            local cost = (info.maxLevel - info.currentLevel) * CREST_PER_RANK
            if Discounted(c, track) then
                cost = math.floor(cost / 2)
            end
            sum[track] = (sum[track] or 0) + cost
            total = total + cost
        end
    end
    local note = ns.NewCrestSeason() and L("  |cffff8040Neue Saison: Add-on-Update nötig|r") or ""
    if total == 0 then return L("Marken bis voll aufgewertet: keine offen") .. note end
    table.sort(order)
    local parts = {}
    for i, track in ipairs(order) do parts[i] = track .. " " .. sum[track] end
    return L("Marken bis voll aufgewertet: ") .. table.concat(parts, ",  ") .. L("   (gesamt ") .. total .. ")" .. note
end

local CAN_ADD_SOCKET = { [1] = true, [9] = true, [6] = true } -- Kopf, Handgelenke, Taille

-- Verzauberbare Plaetze in Midnight; die Schildhand zaehlt nur, wenn dort eine Waffe liegt
local ENCHANTABLE = { [1] = true, [3] = true, [5] = true, [7] = true, [8] = true, [11] = true, [12] = true, [16] = true }
local OFFHAND_WEAPON = { INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true, INVTYPE_2HWEAPON = true }
-- Rauten (und Haken/X fuer die Verzauberung) (Farbe steht am Ende: Rot, Gruen, Blau)
local function Diamond(name, color)
    return "|TInterface\\AddOns\\Charakteruebersicht\\" .. name .. ":14:14:0:0:32:32:0:32:0:32:" .. color .. "|t"
end
local SOCKET_FULL = Diamond("sockel_voll", "64:230:90")
local SOCKET_EMPTY = Diamond("sockel_leer", "255:96:96")
local SOCKET_NEW = Diamond("sockel_neu", "255:255:255")

local ENCHANTED = Diamond("vz_ja", "64:230:90") -- gruener Haken
local MISSING = Diamond("vz_nein", "255:96:96") -- rotes X

local function EnchantText(link, slot)
    if not link then return "" end
    if slot == 17 then
        local equipLoc = select(4, C_Item.GetItemInfoInstant(link))
        if not OFFHAND_WEAPON[equipLoc] then return "" end
    elseif not ENCHANTABLE[slot] then
        return ""
    end
    -- zweites Feld im Link ist die Kennung der Verzauberung
    local enchant = tonumber(link:match("item:%d+:(%d+)"))
    return (enchant and enchant > 0) and ENCHANTED or MISSING
end
ns.EnchantText = EnchantText

local function SocketText(link, slot)
    if not link then return "" end
    local filled = 0
    local f = {}
    for field in ((link:match("item:[%-%d:]+") or "") .. ":"):gmatch("([^:]*):") do f[#f + 1] = field end
    for i = 4, 7 do
        if tonumber(f[i]) and tonumber(f[i]) > 0 then filled = filled + 1 end
    end
    local total = C_Item.GetItemNumSockets and C_Item.GetItemNumSockets(link) or 0
    total = math.max(total, filled)
    if total == 0 then
        return CAN_ADD_SOCKET[slot] and SOCKET_NEW or ""
    end
    -- je Sockel eine Raute: zuerst die vollen, dann die leeren
    return SOCKET_FULL:rep(filled) .. SOCKET_EMPTY:rep(total - filled)
end
ns.SocketText = SocketText

-- Schreibmarke aus den "Braucht noch"-Feldern nehmen
function ns.ClearNeedFocus()
    for _, row in ipairs(slotRows or {}) do row.need:ClearFocus() end
end

function ns.SetWish(key, slot, name, link)
    local c = CharUebersichtDB.chars[key]
    if not c then return end
    c.wish = c.wish or {}
    c.needs[slot], c.wish[slot] = name, link
    if not name and c.plan then c.plan[slot] = nil end -- Platz geleert: Wuerfel weg
    c.notesUpdated = time()
    ns.ClearNeedFocus() -- sonst bliebe im angeklickten Feld der alte Text stehen
    ns.Refresh()
end

-- Wuerfel neben dem Plus: hier will ich einen Bonuswurf benutzen
local function ShowDie(row, on)
    row.die.tex:SetDesaturated(not on)
    row.die.tex:SetAlpha(on and 1 or 0.25)
    if on then
        local r, g, b = ns.Accent()
        row.die:SetBackdropBorderColor(r, g, b, 1)
    else
        row.die:SetBackdropBorderColor(0.23, 0.23, 0.24, 1)
    end
end

local function TogglePlan(slot)
    local c = selected and CharUebersichtDB.chars[selected]
    if not c then return end
    c.plan = c.plan or {}
    c.plan[slot] = not c.plan[slot] or nil
    c.notesUpdated = time()
    ns.Refresh()
end

local function ShowDetail()
    local c = selected and CharUebersichtDB.chars[selected]
    detail:SetShown(c ~= nil)
    if not c then return end
    detail.title:SetText(c.name or "?")
    detail.title:SetTextColor(ClassColor(c.class))
    detail.stand:SetText(L("Stand: ") .. date("%d.%m.%Y %H:%M", c.updated or 0))
    for _, row in ipairs(slotRows) do
        local item = c.equip[row.slot]
        row.link = item and item.link
        row.item:SetText(item and item.link or L("|cff808080leer|r"))
        row.ilvl:SetText(item and item.ilvl or "")
        row.up:SetText(UpgradeText(item))
        row.sock:SetText(SocketText(row.link, row.slot))
        row.ench:SetText(EnchantText(row.link, row.slot))
        ShowDie(row, c.plan and c.plan[row.slot])
        if not row.need:HasFocus() then
            local text = c.needs[row.slot] or ""
            -- nur bei angeklickten Items kuerzen, selbst Getipptes bleibt wie es ist
            row.need:SetText(c.wish and c.wish[row.slot] and ShortNeed(text) or text)
            row.need:SetCursorPosition(0)
        end
    end
    detail.crests:SetText(ns.CrestText(c))
    if not detail.note:HasFocus() then
        detail.note:SetText(c.note or "")
        detail.note:SetCursorPosition(0)
    end
end

local function Select(key)
    for _, row in ipairs(slotRows) do row.need:ClearFocus() end
    detail.note:ClearFocus()
    selected = key
    ns.Refresh()
end

-- Zahl stellenweise setzen: Feld 3 von rechts ist das Komma, ganze Zahlen lassen
-- die Nachkommafelder frei, damit die Stellen vor dem Komma untereinander stehen
local function SetNumber(row, text, red, green, blue)
    local size = ns.Settings().listSize
    local digit, comma = math.ceil(size * 0.66), math.ceil(size * 0.34)
    local shift = text:find("[,%.]") and 0 or 3
    local right = 24 -- ganz rechts stehen die Pfeile
    for n = 1, 6 do -- von rechts nach links
        local width = n == 3 and comma or digit
        local index = #text - (n - 1 - shift)
        local char = (n > shift and index >= 1) and text:sub(index, index) or ""
        local cell = row.cells[n]
        cell:ClearAllPoints()
        cell:SetPoint("CENTER", row, "TOPRIGHT", -(right + width / 2), -4 - size / 2)
        cell:SetText(char)
        cell:SetTextColor(red, green, blue)
        right = right + width
    end
end

-- Charakter einen Platz nach oben (-1) oder unten (1)
local function Step(key, dir)
    local keys = SortedKeys()
    for i, k in ipairs(keys) do
        if k == key then
            if keys[i + dir] then ns.MoveChar(key, keys[i + dir]) end
            return
        end
    end
end

local function Arrow(row, dir)
    local a = CreateFrame("Button", nil, row)
    a:SetSize(18, 16)
    -- uebereinander: hoch in der oberen Haelfte, runter in der unteren
    a:SetPoint(dir == -1 and "TOPRIGHT" or "BOTTOMRIGHT", -2, 0)
    a.tex = a:CreateTexture(nil, "ARTWORK")
    a.tex:SetTexture("Interface\\AddOns\\Charakteruebersicht\\pfeil")
    a.tex:SetSize(11, 11)
    a.tex:SetPoint("CENTER")
    if dir == 1 then a.tex:SetTexCoord(0, 1, 1, 0) end -- nach unten: gespiegelt
    a:SetScript("OnClick", function() Step(row.key, dir) end)
    return a
end

local function ListRow(i)
    if rows[i] then return rows[i] end
    local r = CreateFrame("Button", nil, listChild)
    r:SetSize(270, 34)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * 36)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    r.name = Text(r, ns.fontList, 4, -4, 160)
    -- je Zeichen ein eigenes Feld, weil die Schrift unterschiedlich breite Ziffern hat
    r.cells = {}
    for n = 1, 6 do
        r.cells[n] = r:CreateFontString(nil, "OVERLAY")
        r.cells[n]:SetFontObject(ns.fontList)
    end
    r.info = Text(r, ns.fontSmall, 4, -20, 140)
    r.up = Arrow(r, -1)
    r.down = Arrow(r, 1)
    r:RegisterForDrag("LeftButton")
    r:SetScript("OnDragStart", function(self) self:SetAlpha(0.4) end)
    r:SetScript("OnDragStop", function(self)
        self:SetAlpha(1)
        for _, other in ipairs(rows) do
            if other:IsShown() and other:IsMouseOver() then
                ns.MoveChar(self.key, other.key)
                return
            end
        end
    end)
    r:SetScript("OnClick", function(self) Select(self.key) end)
    rows[i] = r
    return r
end

function ns.Refresh()
    if not main or not main:IsShown() then return end
    local keys = SortedKeys()
    if not (selected and CharUebersichtDB.chars[selected]) then selected = keys[1] end

    for i, key in ipairs(keys) do
        local c, r = CharUebersichtDB.chars[key], ListRow(i)
        r.key = key
        local s = ns.Settings()
        r:SetSize(s.listWidth, s.rowHeight - 2)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -(i - 1) * s.rowHeight)
        r.name:SetWidth(s.listWidth - 36 - s.listSize * 4)
        local half = math.floor((s.rowHeight - 2) / 2) -- zwei Pfeile teilen sich die Zeilenhoehe
        r.up:SetSize(18, half)
        r.down:SetSize(18, half)
        r.up.tex:SetSize(math.min(11, half), math.min(11, half))
        r.down.tex:SetSize(math.min(11, half), math.min(11, half))
        local ar1, ag1, ab1 = ns.Accent()
        for arrow, active in pairs({ [r.up] = i > 1, [r.down] = i < #keys }) do
            arrow:SetEnabled(active)
            if active then
                arrow.tex:SetVertexColor(ar1, ag1, ab1, 1)
            else
                arrow.tex:SetVertexColor(0.3, 0.3, 0.32, 1) -- oben und unten geht es nicht weiter
            end
        end
        r.info:ClearAllPoints()
        r.info:SetPoint("TOPLEFT", 4, -(s.listSize + 6))
        r.info:SetShown(s.rowHeight >= s.listSize + 18) -- sonst kein Platz
        r.name:SetText(c.name)
        r.name:SetTextColor(ClassColor(c.class))
        SetNumber(r, ItemLevelText(c), ClassColor(c.class))
        local open = 0
        for _, text in pairs(c.needs) do
            if text ~= "" then open = open + 1 end
        end
        local info = open > 0 and (L("offen: ") .. open) or ""
        r.info:SetText(info)
        if key == selected then
            local ar, ag, ab = ns.Accent()
            r.bg:SetColorTexture(ar, ag, ab, 0.3 * ns.Settings().accentA)
        else
            r.bg:SetColorTexture(1, 1, 1, 0.04)
        end
        r:Show()
    end
    for i = #keys + 1, #rows do rows[i]:Hide() end
    listChild:SetHeight(math.max(1, #keys * ns.Settings().rowHeight))
    ShowDetail()
end

local function ShowIO(isImport, report)
    if not ioFrame then
        local f = ns.Panel("CharUebersichtIO", 520, 360, "Export / Import")
        f.hint = Text(f, ns.fontSmall, 14, -32, 490)
        local scroll = ns.ScrollFrame(f)
        scroll:SetPoint("TOPLEFT", 14, -52)
        scroll:SetPoint("BOTTOMRIGHT", -34, 44)
        local box = CreateFrame("EditBox", nil, scroll)
        box:SetMultiLine(true)
        box:SetFontObject(ns.fontText)
        box:SetWidth(465)
        box:SetAutoFocus(false)
        box:SetMaxLetters(0)
        box:SetScript("OnEscapePressed", function() f:Hide() end)
        scroll:SetScrollChild(box)
        scroll:EnableMouse(true)
        scroll:SetScript("OnMouseDown", function() box:SetFocus() end)
        f.box = box
        f.ok = Button(f, L("Einlesen"), 120, function()
            local ok, msg = ns.Import(box:GetText())
            print(L("|cffffd100Meine Charaktere:|r ") .. msg)
            if ok then
                f:Hide()
                ns.Refresh()
            end
        end)
        f.ok:SetPoint("BOTTOM", 0, 12)
        ioFrame = f
    end
    ioFrame:Show()
    ioFrame:Raise() -- vor dem Einstellungsfenster
    ioFrame.ok:SetShown(isImport)
    if report then
        ioFrame.hint:SetText(L("Alles ist markiert: Strg+C drücken und in den Chat mit Claude einfügen."))
        ioFrame.box:SetText(report)
        ioFrame.box:HighlightText()
    elseif isImport then
        ioFrame.hint:SetText(L("Export-Text vom anderen Account mit Strg+V einfügen, dann 'Einlesen'."))
        ioFrame.box:SetText("")
    else
        ioFrame.hint:SetText(L("Alles ist markiert: Strg+C drücken, dann auf dem anderen Account importieren."))
        ioFrame.box:SetText(ns.Export())
        ioFrame.box:HighlightText()
    end
    ioFrame.box:SetFocus()
end

-- Sammelt echte Daten aus dem Spiel, damit die Aufwertung gezielt korrigiert werden kann
function ns.Diagnose()
    local out = { "Diagnose Meine Charaktere 14.27" }
    local function Add(label, link)
        local raw = link and link:match("item:[%-%d:]+")
        if not raw then return end
        local ok, info = pcall(function() return C_Item.GetItemUpgradeInfo(link) end)
        info = ok and info or nil
        out[#out + 1] = string.format("%s | %s | Stufe %s | %s %s/%s", label, raw,
            tostring(C_Item.GetDetailedItemLevelInfo(link)), tostring(info and info.trackString),
            tostring(info and info.currentLevel), tostring(info and info.maxLevel))
    end
    local c = selected and CharUebersichtDB.chars[selected]
    if c then
        for _, slot in ipairs(ns.SLOTS) do
            local item = c.equip[slot[1]]
            if item then Add("angelegt " .. slot[2], item.link) end
        end
        for slot, link in pairs(c.wish or {}) do Add("vorgemerkt " .. slot, link) end
        local mythic = { raid = 16, dungeon = 23 }
        local class = ({ WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, DEATHKNIGHT = 6,
            SHAMAN = 7, MAGE = 8, WARLOCK = 9, MONK = 10, DRUID = 11, DEMONHUNTER = 12, EVOKER = 13 })[c.class]
        local loot = ns.CollectLoot and ns.CollectLoot(class or 0, c.spec or 0, 1, mythic) or {}
        for i = 1, math.min(3, #loot) do
            Add("Beute", loot[i].link)
            Add("Beute Test 12854", ns.UpgradedLink(loot[i], 334, 6, L("Mythos")))
        end
    end
    for _, a in ipairs(ns.CREST_ACHIEVEMENTS) do
        if GetAchievementInfo then
            local _, name, _, completed = GetAchievementInfo(a.id)
            out[#out + 1] = string.format("Erfolg %d %s: %s", a.id, tostring(name), tostring(completed))
        end
    end
    ShowIO(false, table.concat(out, "\n"))
end

StaticPopupDialogs["CHARUEBERSICHT_DELETE"] = {
    text = L("%s wirklich aus der Liste löschen? Deine Notizen dazu gehen verloren."),
    button1 = YES,
    button2 = NO,
    OnAccept = function(_, key)
        CharUebersichtDB.chars[key] = nil
        selected = nil
        SortedKeys()
        ns.Refresh()
        if ns.RefreshPicker then ns.RefreshPicker() end
        if ns.RefreshWeek then ns.RefreshWeek() end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

-- Knoepfe im Einstellungsfenster
ns.ShowIO = ShowIO

function ns.DeleteSelected()
    if not (selected and CharUebersichtDB.chars[selected]) then
        print(L("|cffffd100Meine Charaktere:|r ") .. L("Bitte zuerst im Hauptfenster einen Charakter anklicken."))
        return
    end
    local popup = StaticPopup_Show("CHARUEBERSICHT_DELETE", selected, nil, selected)
    if popup and popup.Raise then popup:Raise() end
end

-- Breite der beiden Symbol-Spalten
local ENCH_W, SOCK_W = 30, 44

-- Verteilt alles passend zur eingestellten Breite und Hoehe
function ns.Layout()
    if not main then return end
    local s = ns.Settings()
    s.width = math.max(900, s.width)
    -- breitere oder schmalere linke Liste macht das Fenster mit, rechts bleibt alles gleich
    listScroll:SetWidth(s.listWidth + 2)
    listChild:SetWidth(s.listWidth)
    detail:ClearAllPoints()
    detail:SetPoint("TOPLEFT", s.listWidth + 50, -36)
    local width, height = s.width - 335, s.height - 45
    detail:SetSize(width, height)
    local auto = math.min(34, (height - 150) / #ns.SLOTS)
    -- hoehere "Braucht noch"-Felder brauchen mehr Zeilenabstand; das Fenster waechst mit
    local step = s.needH > 22 and math.max(auto, s.needH + 2) or auto
    local boxH = math.min(s.needH, step - 2)
    local upW = s.showUpgrade and 84 or 0
    local sockW = s.showSockets and 48 or 0
    local enchW = s.showEnchants and 36 or 0
    local free = width - 185 - upW - sockW - enchW -- Platz fuer Gegenstand und L("Braucht noch")
    local need = math.floor(free * 0.55)
    local item = free - need
    local base = 86 + item
    -- Grundplaetze der Spalten, dazu die eigene Verschiebung aus den Einstellungen.
    -- Das Fenster bleibt dabei immer gleich gross, nichts wird ueber den Rand geschoben.
    local function Within(x, wide) return math.max(82, math.min(x, width - wide)) end
    local ilvlX = Within(base + s.colGS, 40)
    local upX = Within(base + 36 + s.colUp, 84)
    local enchX = Within(base + 36 + upW + s.colEnch, 36)
    local sockX = Within(base + 36 + upW + enchW + s.colSock, 48)
    local needBase = base + 36 + upW + enchW + sockW
    -- "Braucht noch": linker und rechter Rand des Feldes, unabhaengig von den anderen Spalten
    local needX = math.max(82, math.min(needBase + s.colNeed - s.needL, width - 121))
    local needEnd = math.min(width - 61, width - 61 + s.colNeed + s.needW)
    local needW = math.max(60, needEnd - needX)
    item = math.max(60, ilvlX - 86) -- Itemname reicht bis zur GS-Spalte
    main:SetSize(s.width + s.listWidth - 270, s.height + math.ceil(#ns.SLOTS * (step - auto)))
    detail.title:SetWidth(width - 175)
    detail.stand:ClearAllPoints()
    detail.stand:SetPoint("TOPRIGHT", 0, -2)
    detail.head310:SetPoint("TOPLEFT", ilvlX, -24)
    detail.headUp:SetPoint("TOPLEFT", upX, -24)
    detail.headUp:SetShown(s.showUpgrade)
    detail.headSock:SetPoint("TOPLEFT", sockX, -24)
    detail.headSock:SetShown(s.showSockets)
    detail.headEnch:SetPoint("TOPLEFT", enchX, -24)
    detail.headEnch:SetWidth(ENCH_W)
    detail.headEnch:SetJustifyH("CENTER")
    detail.headSock:SetWidth(SOCK_W)
    detail.headSock:SetJustifyH("CENTER")
    detail.headEnch:SetShown(s.showEnchants)
    detail.head350:SetPoint("TOPLEFT", needX, -24)
    detail.head350:SetWidth(needW) -- Ueberschrift mittig ueber den Feldern
    detail.head350:SetJustifyH("CENTER")
    for i, row in ipairs(slotRows) do
        local y = -42 - (i - 1) * step
        row.label:SetPoint("TOPLEFT", 0, y - 4)
        row.item:SetPoint("TOPLEFT", 82, y - 4)
        row.item:SetWidth(item)
        row.hover:SetPoint("TOPLEFT", 82, y)
        row.hover:SetSize(item, 20)
        row.ilvl:SetPoint("TOPLEFT", ilvlX, y - 4)
        row.up:SetPoint("TOPLEFT", upX, y - 4)
        row.up:SetShown(s.showUpgrade)
        row.sock:ClearAllPoints()
        row.sock:SetWidth(SOCK_W)
        row.sock:SetJustifyH("CENTER")
        row.sock:SetPoint("CENTER", detail, "TOPLEFT", sockX + SOCK_W / 2, y - 10)
        row.sock:SetShown(s.showSockets)
        -- beide Symbole an der Mitte ausrichten: gleiche Hoehe, mittig unter der Ueberschrift
        row.ench:ClearAllPoints()
        row.ench:SetWidth(ENCH_W)
        row.ench:SetJustifyH("CENTER")
        row.ench:SetPoint("CENTER", detail, "TOPLEFT", enchX + ENCH_W / 2, y - 10)
        row.ench:SetShown(s.showEnchants)
        row.need:SetPoint("TOPLEFT", needX, y)
        row.need:SetSize(needW, boxH)
        row.pick:SetPoint("TOPLEFT", needX + needW + 4, y)
        row.pick:SetHeight(boxH)
        row.die:SetHeight(boxH)
        local side = math.max(10, math.min(17, boxH - 3))
        row.die.tex:SetSize(side, side)
    end
    local noteY = -46 - #ns.SLOTS * step
    detail.noteLabel:SetPoint("TOPLEFT", 0, noteY)
    detail.note:SetPoint("TOPLEFT", 0, noteY - 18)
    detail.note:SetWidth(width - 4)
    detail.crests:SetPoint("TOPLEFT", 0, noteY - 44)
    detail.crests:SetWidth(width)
end

local function Build()
    main = ns.Panel("CharUebersichtFrame", 940, 570, L("Meine Charaktere"))
    main:SetFrameStrata("HIGH")
    main:Hide()

    local scroll = ns.ScrollFrame(main)
    scroll:SetPoint("TOPLEFT", 14, -32)
    scroll:SetPoint("BOTTOMLEFT", 14, 46)
    scroll:SetWidth(272)
    listScroll = scroll
    listChild = CreateFrame("Frame", nil, scroll)
    listChild:SetSize(270, 1)
    scroll:SetScrollChild(listChild)

    detail = CreateFrame("Frame", nil, main)
    detail:SetPoint("TOPLEFT", 320, -36)
    detail:SetSize(605, 525)
    detail.title = Text(detail, ns.fontHead, 0, 0, 430)
    detail.stand = Text(detail, ns.fontSmall, 445, -2, 160)
    detail.head0 = Text(detail, ns.fontSmall, 0, -24)
    detail.head0:SetText(L("Platz"))
    detail.head82 = Text(detail, ns.fontSmall, 82, -24)
    detail.head82:SetText(L("Angelegt"))
    detail.head310 = Text(detail, ns.fontSmall, 310, -24)
    detail.head310:SetText("GS")
    detail.head350 = Text(detail, ns.fontSmall, 350, -24)
    detail.head350:SetText(L("BiS-Liste"))

    detail.headUp = Text(detail, ns.fontSmall, 360, -24)
    detail.headUp:SetText(L("Aufwertung"))
    detail.headSock = Text(detail, ns.fontSmall, 440, -24)
    detail.headSock:SetText(L("Sockel"))
    detail.headEnch = Text(detail, ns.fontSmall, 488, -24)
    detail.headEnch:SetText(L("VZ"))

    for i, slot in ipairs(ns.SLOTS) do
        local y = -42 - (i - 1) * 25
        local row = { slot = slot[1] }
        local label = Text(detail, nil, 0, y - 4, 78)
        label:SetText(slot[2])
        row.item = Text(detail, nil, 82, y - 4, 222)
        row.ilvl = Text(detail, nil, 310, y - 4, 34)
        row.up = Text(detail, ns.fontSmall, 360, y - 4, 82)
        row.sock = Text(detail, ns.fontSmall, 440, y - 4, 46)
        row.ench = Text(detail, ns.fontSmall, 488, y - 4, 30)
        row.need = Input(detail, 212, function(c, text)
            if c.wish then c.wish[row.slot] = nil end -- selbst getippt
            c.needs[row.slot] = text ~= "" and text or nil
        end)
        row.need:SetPoint("TOPLEFT", 356, y)
        row.need:SetJustifyH("CENTER")
        -- Klick ins Feld: ganzer Name markiert, Entf loescht ihn
        row.need:SetScript("OnMouseUp", function(self)
            self:SetFocus()
            self:HighlightText()
        end)
        row.need:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
        row.need:SetScript("OnEnter", function(self)
            local c = selected and CharUebersichtDB.chars[selected]
            local link = c and c.wish and c.wish[row.slot]
            if link then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                -- auch aeltere Eintraege mit dem richtigen Pfad zeigen
                link = ns.LinkFromNeed and ns.LinkFromNeed(link, c.needs[row.slot]) or link
                GameTooltip:SetHyperlink(link)
                local rank = ns.RankFromNeed and ns.RankFromNeed(c.needs[row.slot])
                if rank then
                    -- nur berichtigen, wenn der gespeicherte Link wirklich die Stufe des Eintrags hat
                    local level = C_Item.GetDetailedItemLevelInfo(link)
                    if level and c.needs[row.slot]:find(" " .. level .. ")", 1, true) then
                        ns.FixRankLine(GameTooltip, rank)
                    end
                end
                local _, level, boss = SplitNeed(c.needs[row.slot])
                if level then
                    GameTooltip:AddLine(level, 0.1, 0.9, 0.2)
                    GameTooltip:AddLine(L("Boss: ") .. boss, 1, 0.82, 0)
                end
                GameTooltip:Show()
            end
        end)
        row.need:SetScript("OnLeave", function() GameTooltip:Hide() end)
        local pick = Button(detail, "+", 26, function()
            row.need:ClearFocus()
            ns.OpenPicker(selected, row.slot)
        end)
        pick:SetPoint("TOPLEFT", 575, y + 2)
        local die = CreateFrame("Button", nil, detail, "BackdropTemplate")
        die:SetSize(26, 22)
        die:SetPoint("LEFT", pick, "RIGHT", 3, 0)
        ns.Skin(die, 0.08, 0.08, 0.08, 1)
        die.tex = die:CreateTexture(nil, "ARTWORK")
        die.tex:SetTexture("Interface\\AddOns\\Charakteruebersicht\\wuerfel")
        die.tex:SetSize(17, 17)
        die.tex:SetPoint("CENTER")
        die:SetScript("OnClick", function() TogglePlan(row.slot) end)
        die:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L("Bonuswurf geplant"))
            GameTooltip:AddLine(L("Klicken: Würfel an oder aus"), 1, 1, 1)
            GameTooltip:Show()
        end)
        die:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.die = die
        local hover = CreateFrame("Frame", nil, detail)
        hover:SetPoint("TOPLEFT", 82, y)
        hover:SetSize(222, 22)
        hover:EnableMouse(true)
        hover.noCompare, row.need.noCompare = true, true
        hover:SetScript("OnEnter", function(self)
            if row.link then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(row.link)
                GameTooltip:Show()
            end
        end)
        hover:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.label, row.hover, row.pick = label, hover, pick
        slotRows[i] = row
    end

    detail.noteLabel = Text(detail, ns.fontSmall, 0, -452)
    detail.noteLabel:SetText(L("Allgemeine Notiz"))
    detail.note = Input(detail, 595, function(c, text) c.note = text end)
    detail.note:SetMaxLetters(300)
    detail.note:SetPoint("TOPLEFT", 6, -468)

    detail.crests = Text(detail, nil, 0, -500, 595)
    -- Maus ueber die Markenzeile: Stand der Rabatt-Erfolge
    local crestHover = CreateFrame("Frame", nil, detail)
    crestHover:SetPoint("TOPLEFT", detail.crests, "TOPLEFT")
    crestHover:SetPoint("BOTTOMRIGHT", detail.crests, "BOTTOMRIGHT")
    crestHover:EnableMouse(true)
    crestHover:SetScript("OnEnter", function(self)
        local c = selected and CharUebersichtDB.chars[selected]
        if not (c and GetAchievementInfo) then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(L("Rabatt-Erfolge (halbe Markenkosten)"))
        for _, a in ipairs(ns.CREST_ACHIEVEMENTS) do
            local _, name, _, completed = GetAchievementInfo(a.id)
            if name then
                local state = not completed and L("offen")
                    or (c.discount and c.discount[a.id] and L("Rabatt aktiv") or L("erreicht"))
                GameTooltip:AddDoubleLine(name, state, 1, 1, 1, completed and 0.2 or 0.7, completed and 1 or 0.7, 0.2)
            end
        end
        GameTooltip:Show()
    end)
    crestHover:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local options = Button(main, L("Einstellungen"), 110, ns.OpenSettings)
    options:SetPoint("BOTTOMLEFT", 14, 12)
    local loot = Button(main, L("Beute ansehen"), 140, function() ns.OpenPicker(selected) end)
    loot:SetPoint("BOTTOMRIGHT", -14, 12)
    local week = Button(main, L("Wochencheck"), 110, function() ns.OpenWeek() end)
    week:SetPoint("BOTTOM", 0, 12)
    ns.KeepScale(main, "mainScale")
    ns.Layout()
end

function CharUebersicht_Toggle()
    -- Schliessen geht immer, nur das Oeffnen ist im Kampf gesperrt
    if not (main and main:IsShown()) and ns.Blocked() then return end
    if not main then Build() end
    main:SetShown(not main:IsShown())
    ns.ApplyFonts()
    if main:IsShown() then
        ns.ScanCharacter()
        ns.ScanEquipment() -- eingeloggten Charakter frisch einlesen
        -- beim Oeffnen immer den eingeloggten Charakter zeigen
        local key = OnlineKey()
        if key and CharUebersichtDB.chars[key] then selected = key end
    end
    ns.Refresh()
end

SLASH_CHARUEBERSICHT1 = "/charu"
SLASH_CHARUEBERSICHT2 = "/chars"
SlashCmdList.CHARUEBERSICHT = CharUebersicht_Toggle
