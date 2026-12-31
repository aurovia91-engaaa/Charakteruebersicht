-- Meine Charaktere: Daten sammeln, speichern, exportieren, importieren
local _, ns = ...
local L = ns.L

ns.SLOTS = {
    { 1, L("Kopf") }, { 2, L("Hals") }, { 3, L("Schultern") }, { 15, L("Rücken") },
    { 5, L("Brust") }, { 9, L("Handgelenke") }, { 10, L("Hände") }, { 6, L("Taille") },
    { 7, L("Beine") }, { 8, L("Füße") }, { 11, L("Ring 1") }, { 12, L("Ring 2") },
    { 13, L("Schmuck 1") }, { 14, L("Schmuck 2") }, { 16, L("Waffenhand") }, { 17, L("Schildhand") },
}

-- "of the Mist" (Midnight Saison 2): halbiert die Markenkosten fuer andere Charaktere
ns.CREST_ACHIEVEMENTS = {
    { id = 62410, de = "Abenteurer", en = "Adventurer" }, { id = 62411, de = "Veteran", en = "Veteran" },
    { id = 62412, de = "Champion", en = "Champion" }, { id = 62414, de = "Held", en = "Hero" },
    { id = 62416, de = "Mythos", en = "Myth" },
}

local function InitDB()
    CharUebersichtDB = CharUebersichtDB or {}
    CharUebersichtDB.chars = CharUebersichtDB.chars or {}
end

local function CharKey()
    local name = UnitName("player")
    local realm = GetRealmName()
    if not name or not realm then return nil end
    return name .. "-" .. realm
end

local function CurrentChar()
    local key = CharKey()
    if not key then return nil end
    local c = CharUebersichtDB.chars[key]
    if not c then
        c = { equip = {}, needs = {}, note = "", notesUpdated = 0 }
        CharUebersichtDB.chars[key] = c
    end
    return c, key
end

function ns.ScanCharacter()
    local c = CurrentChar()
    if not c then return end
    c.name = UnitName("player")
    c.realm = GetRealmName()
    c.class = select(2, UnitClass("player"))
    c.level = UnitLevel("player")
    local index = GetSpecialization and GetSpecialization()
    if index then c.spec = GetSpecializationInfo(index) or c.spec end
    -- Rabatt-Erfolge merken (auch fuer Export auf andere Accounts)
    if GetAchievementInfo then
        c.discount = c.discount or {}
        for _, a in ipairs(ns.CREST_ACHIEVEMENTS) do
            local _, _, _, completed = GetAchievementInfo(a.id)
            c.discount[a.id] = completed and 1 or nil
        end
    end
    c.updated = time()
end

-- Gespeicherte Ausruestung wird nie pauschal geleert: Beim Laden und Ausloggen meldet
-- das Spiel kurz keine Gegenstaende. Geleert wird nur der Platz, den man selbst ablegt.
function ns.ScanEquipment(changed) -- changed = selbst gewechselte Plaetze { [platz] = true }
    local c = CurrentChar()
    if not c then return end
    for _, slot in ipairs(ns.SLOTS) do
        local id = slot[1]
        local link = GetInventoryItemLink("player", id)
        if link then
            local ilvl = C_Item.GetDetailedItemLevelInfo(link)
            local old = c.equip[id]
            if not (old and old.link == link and (not ilvl or old.ilvl == ilvl)) then
                c.equip[id] = { link = link, ilvl = ilvl or 0 }
            end
        elseif changed and changed[id] and not GetInventoryItemID("player", id) then
            c.equip[id] = nil -- Platz ist wirklich leer
        end
    end
    local _, equipped = GetAverageItemLevel()
    if equipped and equipped > 0 then
        c.ilvl = math.floor(equipped)
        c.ilvlExact = equipped
    end
    c.updated = time()
end

---------------------------------------------------------------------------
-- Export / Import (ohne loadstring, es wird nie Code ausgefuehrt)
---------------------------------------------------------------------------
local function Serialize(v, out)
    local t = type(v)
    if t == "boolean" then
        out[#out + 1] = v and "b1" or "b0"
    elseif t == "string" then
        out[#out + 1] = "s" .. #v .. ":" .. v
    elseif t == "number" then
        out[#out + 1] = "n" .. string.format(v == math.floor(v) and "%.0f" or "%.4f", v) .. ";"
    elseif t == "table" then
        out[#out + 1] = "{"
        local known = { string = true, number = true, table = true, boolean = true }
        for k, val in pairs(v) do
            if known[type(val)] then -- sonst stuende ein Name ohne Wert im Text
                Serialize(k, out)
                Serialize(val, out)
            end
        end
        out[#out + 1] = "}"
    end
end

local function Deserialize(s, pos, depth)
    local tag = s:sub(pos, pos)
    if tag == "b" then
        local flag = s:sub(pos + 1, pos + 1)
        assert(flag == "0" or flag == "1")
        return flag == "1", pos + 2
    elseif tag == "s" then
        local len, start = s:match("^(%d+):()", pos + 1)
        len = assert(tonumber(len))
        assert(start + len - 1 <= #s)
        return s:sub(start, start + len - 1), start + len
    elseif tag == "n" then
        local num, nextPos = s:match("^(-?[%d%.]+);()", pos + 1)
        return assert(tonumber(num)), nextPos
    elseif tag == "{" then
        assert(depth < 6)
        local t = {}
        pos = pos + 1
        while s:sub(pos, pos) ~= "}" do
            local k, v
            k, pos = Deserialize(s, pos, depth + 1)
            v, pos = Deserialize(s, pos, depth + 1)
            t[k] = v
        end
        return t, pos + 1
    end
    error("Format")
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function Encode(data)
    local out = {}
    for i = 1, #data, 3 do
        local a, b, c = data:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        local chars = b and (c and 4 or 3) or 2
        for j = 1, 4 do
            if j <= chars then
                local idx = math.floor(n / 64 ^ (4 - j)) % 64 + 1
                out[#out + 1] = B64:sub(idx, idx)
            else
                out[#out + 1] = "="
            end
        end
    end
    return table.concat(out)
end

local function Decode(text)
    text = text:gsub("[^%w%+/]", "")
    local out = {}
    for i = 1, #text, 4 do
        local n, count = 0, 0
        for j = 0, 3 do
            local ch = text:sub(i + j, i + j)
            local v = 0
            if ch ~= "" then
                v = B64:find(ch, 1, true) - 1
                count = count + 1
            end
            n = n * 64 + v
        end
        local bytes = { math.floor(n / 65536), math.floor(n / 256) % 256, n % 256 }
        for j = 1, count - 1 do out[#out + 1] = string.char(bytes[j]) end
    end
    return table.concat(out)
end

function ns.Export()
    local out = {}
    Serialize({ chars = CharUebersichtDB.chars }, out)
    return "CU1:" .. Encode(table.concat(out))
end

local function ValidChar(c)
    return type(c) == "table" and type(c.name) == "string" and type(c.realm) == "string"
        and type(c.updated) == "number"
end

-- Neuere Daten gewinnen; Notizen haben einen eigenen Zeitstempel.
function ns.Import(text)
    text = (text or ""):gsub("%s", "")
    if text:sub(1, 4) ~= "CU1:" then return false, L("Das ist kein Export dieses Add-ons.") end
    local ok, data = pcall(function()
        local raw = Decode(text:sub(5))
        local result, nextPos = Deserialize(raw, 1, 0)
        assert(nextPos == #raw + 1)
        return result
    end)
    if not ok or type(data) ~= "table" or type(data.chars) ~= "table" then
        return false, L("Der Text ist unvollständig oder beschädigt.")
    end

    local count = 0
    for key, new in pairs(data.chars) do
        if ValidChar(new) then
            new.equip = type(new.equip) == "table" and new.equip or {}
            new.needs = type(new.needs) == "table" and new.needs or {}
            new.note = type(new.note) == "string" and new.note or ""
            new.wish = type(new.wish) == "table" and new.wish or {}
            new.plan = type(new.plan) == "table" and new.plan or nil
            new.notesUpdated = tonumber(new.notesUpdated) or 0
            local old = CharUebersichtDB.chars[key]
            if not old then
                CharUebersichtDB.chars[key] = new
            else
                local notes = old
                if new.notesUpdated > (old.notesUpdated or 0) then notes = new end
                local base = old
                if new.updated > (old.updated or 0) then base = new end
                base.needs, base.wish, base.note, base.notesUpdated = notes.needs, notes.wish, notes.note, notes.notesUpdated
                base.plan = notes.plan
                -- Bonuswurf-Haken aus beiden Staenden behalten
                local rolled = {}
                for _, from in ipairs({ old.rolled or {}, type(new.rolled) == "table" and new.rolled or {} }) do
                    for id, used in pairs(from) do rolled[id] = rolled[id] or used end
                end
                base.rolled = rolled
                CharUebersichtDB.chars[key] = base
            end
            count = count + 1
        end
    end
    return true, count .. L(" Charaktere eingelesen.")
end

---------------------------------------------------------------------------
-- Ereignisse
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_EQUIPMENT_CHANGED",
    "PLAYER_LEVEL_UP", "SOCKET_INFO_CLOSE", "ACHIEVEMENT_EARNED", "PLAYER_AVG_ITEM_LEVEL_UPDATE",
}) do
    pcall(frame.RegisterEvent, frame, event)
end
-- nur der eigene Charakter: sonst meldet sich im Raid staendig jeder Mitspieler
if frame.RegisterUnitEvent then frame:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player") end

-- Mehrere Ereignisse kurz hintereinander werden zu einem einzigen Einlesen zusammengefasst
local pending, scanGear, changed = false, false, {}
local function Process()
    pending = false
    ns.ScanCharacter()
    if scanGear then ns.ScanEquipment(changed) end
    scanGear, changed = false, {}
    if ns.Refresh then ns.Refresh() end
end

frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_LOGIN" then
        InitDB()
    end
    if not CharUebersichtDB then return end
    if event == "UNIT_INVENTORY_CHANGED" and arg1 ~= "player" then return end

    if event == "PLAYER_LEVEL_UP" and arg1 then
        local c = CurrentChar()
        if c then c.level = arg1 end
    end
    if event == "PLAYER_EQUIPMENT_CHANGED" and arg1 then changed[arg1] = true end
    if event ~= "PLAYER_LOGIN" and event ~= "PLAYER_LEVEL_UP" and event ~= "ACHIEVEMENT_EARNED" then
        scanGear = true
    end
    -- Gegenstaende laden nach dem Einloggen verzoegert: noch zweimal nachlesen
    if event == "PLAYER_ENTERING_WORLD" then
        for _, seconds in ipairs({ 3, 12 }) do
            C_Timer.After(seconds, function()
                ns.ScanEquipment()
                if ns.Refresh then ns.Refresh() end
            end)
        end
    end
    if not pending then
        pending = true
        C_Timer.After(0.5, Process)
    end
end)

---------------------------------------------------------------------------
-- Aufwertungsstufe eines gespeicherten Teils
-- Direkt nach dem Einloggen kennt das Spiel die Items der anderen Charaktere noch nicht und
-- liefert keine Stufe. Dann: Daten anfordern, so lange den gemerkten Stand nehmen.
---------------------------------------------------------------------------
local waiting, refreshPending = {}, false

local function ItemID(link)
    return tonumber(link:match("item:(%d+)"))
end

local function Loaded(link)
    local id = ItemID(link)
    if not (id and C_Item.IsItemDataCachedByID) or C_Item.IsItemDataCachedByID(id) then return true end
    if not waiting[id] then
        waiting[id] = true
        if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    end
    return false
end

function ns.UpgradeInfo(item)
    local link = item and item.link
    if not (link and C_Item.GetItemUpgradeInfo) then return nil end
    local loaded = Loaded(link)
    local info = C_Item.GetItemUpgradeInfo(link)
    if info and info.maxLevel and info.maxLevel > 0 and info.currentLevel then
        item.up = { currentLevel = info.currentLevel, maxLevel = info.maxLevel, trackString = info.trackString }
        return item.up
    end
    if loaded then
        item.up = nil -- geladen und ohne Aufwertungspfad
        return nil
    end
    return item.up
end

-- Beim Einloggen alle gespeicherten Teile aller Charaktere anfordern
function ns.PreloadItems()
    for _, c in pairs(CharUebersichtDB and CharUebersichtDB.chars or {}) do
        for _, item in pairs(c.equip or {}) do ns.UpgradeInfo(item) end
    end
end

local loader = CreateFrame("Frame")
pcall(loader.RegisterEvent, loader, "ITEM_DATA_LOAD_RESULT")
pcall(loader.RegisterEvent, loader, "PLAYER_ENTERING_WORLD")
loader:SetScript("OnEvent", function(_, event, itemID)
    if event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(1, ns.PreloadItems)
        return
    end
    if not waiting[itemID] then return end
    waiting[itemID] = nil
    -- viele Items kommen kurz hintereinander: nur einmal neu zeichnen
    if not refreshPending then
        refreshPending = true
        C_Timer.After(0.2, function()
            refreshPending = false
            if ns.Refresh then ns.Refresh() end
        end)
    end
end)
ns.loaderFrame = loader
