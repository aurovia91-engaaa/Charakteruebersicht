-- Gegenstandsauswahl aus dem Abenteuerfuehrer (aktuelle Saison)
local _, ns = ...
local L = ns.L

local CLASS_ID = {
    WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, DEATHKNIGHT = 6, SHAMAN = 7,
    MAGE = 8, WARLOCK = 9, MONK = 10, DRUID = 11, DEMONHUNTER = 12, EVOKER = 13,
}
local function Set(...)
    local t = {}
    for i = 1, select("#", ...) do t["INVTYPE_" .. select(i, ...)] = true end
    return t
end
local SLOT_TYPES = {
    [1] = Set("HEAD"), [2] = Set("NECK"), [3] = Set("SHOULDER"), [15] = Set("CLOAK"),
    [5] = Set("CHEST", "ROBE"), [9] = Set("WRIST"), [10] = Set("HAND"), [6] = Set("WAIST"),
    [7] = Set("LEGS"), [8] = Set("FEET"), [11] = Set("FINGER"), [12] = Set("FINGER"),
    [13] = Set("TRINKET"), [14] = Set("TRINKET"),
    [16] = Set("WEAPON", "2HWEAPON", "WEAPONMAINHAND", "RANGED", "RANGEDRIGHT"),
    [17] = Set("WEAPON", "2HWEAPON", "WEAPONOFFHAND", "SHIELD", "HOLDABLE"),
}

-- Aufwertungspfade, Stufe 1/6 bis 6/6 (Midnight Saison 2), neue Saison: hier anpassen
local CHAMPION = { 292, 295, 298, 302, 305, 308 }
local HERO = { 305, 308, 311, 315, 318, 321 }
local MYTH = { 318, 321, 324, 328, 331, 334 }

-- Schwierigkeitsgrade: IDs des Spiels fuer Raid und Dungeon (ohne Schlachtzugsbrowser)
-- Die Wahl bestimmt den Aufwertungspfad, auch bei Dungeon-Teilen: die lassen sich ueber
-- Mythisch+ und die Schatzkammer auf hoeheren Pfaden erfarmen.
local MODES = {
    { key = "NHC", label = "Normal", long = "Normal", raid = 14, dungeon = 1, track = L("Champion"), levels = CHAMPION },
    { key = "HC", label = "HC", long = L("Heroisch"), raid = 15, dungeon = 2, track = L("Held"), levels = HERO },
    { key = "M", label = L("Mythisch"), long = L("Mythisch"), raid = 16, dungeon = 23, track = L("Mythos"), levels = MYTH },
}

-- Raidbosse, deren Beute schon mit hoeherem Rang faellt (alle anderen: 1/6)
local BOSS_RANK = {
    ["Eingeschlossene Wächter"] = 2, ["Entombed Sentinels"] = 2,
    ["Die verirrten Entdecker"] = 2, ["The Lost Explorers"] = 2,
    ["Vashnik der Bösartige"] = 3, ["Vashnik the Malignant"] = 3,
    ["Sszorak"] = 3, ["Die Zwillingsfänge"] = 3, ["The Twin Fangs"] = 3,
    ["Der Gewundene Altar"] = 4, ["The Coiled Altar"] = 4, ["Ula'tek"] = 4,
}

-- Farbe einer Gegenstandsstufe (Qualitaetsfarben wie bei KeystoneLoot):
-- gruen ab 292, blau ab 305, lila ab 318, legendaer ueber 328
local function LevelColor(level)
    if level > MYTH[4] then return "ffff8000" end
    if level >= MYTH[1] then return "ffa335ee" end
    if level >= HERO[1] then return "ff0070dd" end
    if level >= CHAMPION[1] then return "ff1eff00" end
    return "ff9d9d9d"
end

local function Colored(level, text)
    return "|c" .. LevelColor(level) .. (text or level) .. "|r"
end

local function Mode()
    for _, mode in ipairs(MODES) do
        if mode.key == CharUebersichtDB.difficulty then return mode end
    end
    return MODES[#MODES] -- Mythisch, auch wenn frueher LFR gewaehlt war
end

local function Rank()
    return CharUebersichtDB.rank or 6
end

-- Die letzten beiden Raidbosse droppen auf Mythisch mit 344 (Midnight Saison 2)
local TOP_LEVEL = 344
local TOP_BOSSES = {
    ["Der Gewundene Altar"] = true, ["The Coiled Altar"] = true, ["Ula'tek"] = true,
}

-- Stufe und Rang fuer genau diesen Eintrag, dazu Drop-Stufe, Maximum und Pfad.
-- Unter den Rang, mit dem ein Teil faellt, kann es nie liegen.
local function ItemLevel(item)
    local mode = Mode()
    if item.rare then return TOP_LEVEL, 6 end
    -- nur im Raid faellt Beute spaeterer Bosse schon mit hoeherem Rang
    local drop = item.isRaid and BOSS_RANK[item.boss] or 1
    local rank = math.max(Rank(), drop)
    -- Teile mit Sondereffekt koennen hoeher sein als der Pfad: dann zaehlt die Stufe des Spiels
    local fixed = ns.FixedLevel(item, mode.levels[rank], rank, mode.track)
    if fixed then return fixed, rank, fixed, fixed, mode.track end
    return mode.levels[rank], rank, mode.levels[drop], mode.levels[6], mode.track
end

-- Feste Spielkennungen der Aufwertungspfade (Midnight Saison 2): Rang 1..6 = erste Kennung + Rang - 1
local TRACK_IDS = { [L("Champion")] = 12833, [L("Held")] = 12841, [L("Mythos")] = 12849 }
-- Sondereffekte einzelner Teile, die aus dem Drop-Link uebernommen werden
local KEEP_IDS = { [13708] = true, [13846] = true, [13847] = true, [13987] = true, [14049] = true }
-- Teile mit festem Sondereffekt (z. B. "Giftverflucht"): der Drop-Link bringt ihn nicht immer mit
local SPECIAL_ITEMS = {
    [268202] = 13847, [268207] = 13708, [268215] = 13846, [268265] = 13987,
    [271874] = 13846, [271875] = 13847, [271876] = 13846, [271878] = 13708,
    [281235] = 14049, [281236] = 14049, [281238] = 14049, [281239] = 14049,
}
local LEVEL_BONUS = 1472 -- Kennung 1472 + n hebt die Gegenstandsstufe um n (-100 bis 200)
local EPIC = 1674

local function SpecialIDs(link)
    local out, f = {}, {}
    local raw = link and link:match("item:[%-%d:]+")
    if not raw then return out end
    for field in (raw .. ":"):gmatch("([^:]*):") do f[#f + 1] = field end
    for i = 15, 14 + (tonumber(f[14]) or 0) do
        local id = tonumber(f[i])
        if id and KEEP_IDS[id] then out[#out + 1] = id end
    end
    return out
end

-- Baut den Link des Gegenstands in der gewaehlten Aufwertung neu auf; der Drop-Link aus dem
-- Abenteuerfuehrer traegt seinen eigenen Pfad und taugt dafuer nicht. Sonst nil.
function ns.UpgradedLink(item, level, rank, track)
    local itemID = item.itemID or (item.link and tonumber(item.link:match("item:(%d+)")))
    local first = track and TRACK_IDS[track]
    if not (itemID and first and rank and level and C_Item.GetDetailedItemLevelInfo) then return nil end
    local special = SpecialIDs(item.link)
    local fixed = SPECIAL_ITEMS[itemID]
    if fixed then
        local found = false
        for _, id in ipairs(special) do if id == fixed then found = true end end
        if not found then special[#special + 1] = fixed end
    end

    local function Link(delta)
        local ids = {}
        for _, id in ipairs(special) do ids[#ids + 1] = id end
        if delta and delta ~= 0 and delta >= -100 and delta <= 200 then ids[#ids + 1] = LEVEL_BONUS + delta end
        ids[#ids + 1] = first + rank - 1
        ids[#ids + 1] = EPIC
        return string.format("item:%d::::::::90:%s:::%d:%s", itemID, tostring(ns.lootSpec or ""), #ids,
            table.concat(ids, ":"))
    end

    -- Grundstufe des Teils plus Unterschied zum Ziel; das Spiel muss die Stufe bestaetigen
    local _, _, base = C_Item.GetDetailedItemLevelInfo(itemID)
    local tries = {}
    if base then tries[#tries + 1] = Link(level - base) end
    tries[#tries + 1] = Link()
    local plain = C_Item.GetDetailedItemLevelInfo(tries[#tries])
    if plain then tries[#tries + 1] = Link(level - plain) end
    for _, link in ipairs(tries) do
        if C_Item.GetDetailedItemLevelInfo(link) == level then return link end
    end
    -- der Sondereffekt hebt die Stufe selbst an (z. B. Mythos 6/6 mit 344 statt 334)
    if SPECIAL_ITEMS[itemID] then
        local link = Link()
        local actual = C_Item.GetDetailedItemLevelInfo(link)
        if actual and actual > level and actual <= level + 13 then return link, actual end
    end
end

function ns.FixedLevel(item, level, rank, track)
    if not (item.itemID and SPECIAL_ITEMS[item.itemID]) then return nil end
    local _, actual = ns.UpgradedLink(item, level, rank, track)
    return actual
end

-- Schreibt in der Zeile "Stufe aufwerten: Veteran 3/6" den gewaehlten Rang hinein.
-- Stufe und Werte kommen vom Spiel, nur die Anzeige x/6 wird berichtigt.
function ns.FixRankLine(tooltip, rank)
    local name = tooltip:GetName()
    for i = 2, tooltip:NumLines() do
        local line = _G[name .. "TextLeft" .. i]
        local text = line and line:GetText()
        if text and text:find("%d/6") then
            line:SetText((text:gsub("%d/6", rank .. "/6", 1)))
            return true
        end
    end
    return false
end

-- Link zu einem vorgemerkten Eintrag passend zu seinem Text, z. B. "Guertel (HC 321) - Boss"
function ns.LinkFromNeed(link, text)
    local label, level = (text or ""):match("%((%S+) (%d+)%)")
    level = tonumber(level)
    if not (link and level) then return nil end
    for _, mode in ipairs(MODES) do
        if label == mode.label or (mode.key == "M" and (label == "Mythisch" or label == "Mythic")) then
            local rank = level == 344 and mode.key == "M" and 6 or nil
            for r, l in ipairs(mode.levels) do
                if l == level then rank = r end
            end
            if rank then return ns.UpgradedLink({ link = link }, level, rank, mode.track) end
        end
    end
end

-- Rang aus dem eigenen Eintrag lesen, z. B. "Guertel (HC 321) - Boss"
function ns.RankFromNeed(text)
    if text and (text:find("(Mythisch 344)", 1, true) or text:find("(Mythic 344)", 1, true)) then return 6 end
    for _, mode in ipairs(MODES) do
        local all = {}
        for rank, level in ipairs(mode.levels) do all[#all + 1] = { rank, level } end
        for _, entry in ipairs(all) do
            local rank, level = entry[1], entry[2]
            -- auch Eintraege erkennen, die in der anderen Sprache angelegt wurden
            for _, label in ipairs({ mode.label, mode.key == "M" and "Mythisch", mode.key == "M" and "Mythic" }) do
                if text and label and text:find("(" .. label .. " " .. level .. ")", 1, true) then return rank end
            end
        end
    end
end

local picker, request, scanning, pending
local lines, buttons, rules = {}, {}, {}

-- Wer darf eine Waffe in die Schildhand nehmen? Nach Spezialisierung, ohne Wahl nach Klasse.
local DUAL_CLASS = { [1] = true, [3] = true, [4] = true, [6] = true, [7] = true, [10] = true, [12] = true }
local DUAL_SPEC = {
    [72] = true, [255] = true, [259] = true, [260] = true, [261] = true, [251] = true, [263] = true,
    [268] = true, [269] = true, [577] = true, [581] = true, [1480] = true,
}
local OFFHAND_ONLY_DUAL = { INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true }

local function OffhandAllowed(equipLoc, classID, specID)
    if not classID or classID == 0 then return true end
    local all = not specID or specID == 0
    if equipLoc == "INVTYPE_2HWEAPON" then -- zwei Zweihaender: nur Furor-Krieger
        return specID == 72 or (all and classID == 1)
    end
    if not OFFHAND_ONLY_DUAL[equipLoc] then return true end -- Schild, Nebenhand-Gegenstand
    if all then return DUAL_CLASS[classID] == true end
    return DUAL_SPEC[specID] == true
end

function ns.SlotsFor(equipLoc, classID, specID)
    local t = {}
    for _, slot in ipairs(ns.SLOTS) do
        if SLOT_TYPES[slot[1]][equipLoc] and (slot[1] ~= 17 or OffhandAllowed(equipLoc, classID, specID)) then
            t[#t + 1] = slot[1]
        end
    end
    return t
end

-- Reine Aussehen-Teile (Kosmetik / Vorlagen) gehoeren nicht in die Liste
local function IsCosmetic(item)
    if C_Item.IsCosmeticItem and C_Item.IsCosmeticItem(item.link or item.itemID) then return true end
    local classID, subclassID = select(6, C_Item.GetItemInfoInstant(item.itemID))
    return classID == 4 and subclassID == 5 -- Ruestung, Unterart Kosmetik
end

-- Set-Marken sind nicht anlegbar; welcher Platz daraus wird, haengt am Boss
local TOKEN_BOSSES = {
    ["Eingeschlossene Wächter"] = { 10 }, ["Entombed Sentinels"] = { 10 },           -- Haende
    ["Die verirrten Entdecker"] = { 3 }, ["The Lost Explorers"] = { 3 },             -- Schultern
    ["Vashnik der Bösartige"] = { 5 }, ["Vashnik the Malignant"] = { 5 },            -- Brust
    ["Sszorak"] = { 7 },                                                             -- Beine
    ["Die Zwillingsfänge"] = { 1 }, ["The Twin Fangs"] = { 1 },                      -- Kopf
    ["Ula'tek"] = { 1, 3, 5, 10, 7 },                                                -- freie Wahl
}

local function TokenSlots(boss, itemID)
    if not TOKEN_BOSSES[boss] then return end
    local classID, subclassID = select(6, C_Item.GetItemInfoInstant(itemID))
    if classID == 5 or (classID == 15 and subclassID == 0) then return TOKEN_BOSSES[boss] end
end

function ns.ItemSlots(item)
    return item.tokenSlots or item.slots or ns.SlotsFor(item.equipLoc)
end

-- Alle passenden Gegenstaende fuer Klasse und Platz einsammeln
local lootCache = {}
local complete = {} -- vollstaendig gelesen: nicht bei jedem Klick neu durchsuchen
local stats = { instances = 0, bosses = 0, raw = 0, unnamed = 0 }
local retries, retryKey, retrying = 0, nil, false

local function GuideOpen()
    return EncounterJournal and EncounterJournal.IsShown and EncounterJournal:IsShown()
end

function ns.CollectLoot(classID, specID, slot, mode)
    local cacheKey = table.concat({ classID, specID, slot or 0, mode.raid or 0, mode.dungeon or 0 }, ":")
    -- Der offene Abenteuerfuehrer benutzt dieselben Filter: dann nicht dazwischenfunken
    if GuideOpen() then return lootCache[cacheKey] or {}, true end
    if complete[cacheKey] then
        stats.unnamed = 0
        return lootCache[cacheKey]
    end
    -- Platzfilter, den man im Abenteuerfuehrer gesetzt hat, wuerde die Liste leeren
    if C_EncounterJournal.ResetSlotFilter then C_EncounterJournal.ResetSlotFilter() end
    local found, seen, instanceNr = {}, {}, 0
    scanning = true
    stats.instances, stats.bosses, stats.raw, stats.unnamed = 0, 0, 0, 0
    EJ_SelectTier(EJ_GetNumTiers())
    for _, isRaid in ipairs({ true, false }) do
        local difficulty
        if isRaid then difficulty = mode.raid else difficulty = mode.dungeon end
        local i = 1
        while difficulty do
            local instanceID, instanceName = EJ_GetInstanceByIndex(i, isRaid)
            if not instanceID then break end
            EJ_SelectInstance(instanceID)
            local count = 0
            -- Instanzen ohne diesen Schwierigkeitsgrad ueberspringen
            if EJ_IsValidInstanceDifficulty(difficulty) then
                EJ_SetDifficulty(difficulty)
                EJ_SetLootFilter(classID, specID)
                count = EJ_GetNumLoot()
            end
            -- Reihenfolge der Bosse in dieser Instanz
            local bossOrder, bossName, b = {}, {}, 1
            while true do
                local name, _, encounterID = EJ_GetEncounterInfoByIndex(b, instanceID)
                if not name then break end
                bossOrder[encounterID], bossName[encounterID] = b, name
                b = b + 1
            end
            instanceNr = instanceNr + 1
            stats.instances = stats.instances + 1
            local function Read(total)
              for n = 1, total do
                local item = C_EncounterJournal.GetLootInfoByIndex(n)
                if item and item.itemID then
                    stats.raw = stats.raw + 1
                    if not item.name then stats.unnamed = stats.unnamed + 1 end
                end
                if item and item.itemID and item.name and not seen[item.itemID] then
                    local equipLoc = select(4, C_Item.GetItemInfoInstant(item.itemID))
                    local boss = bossName[item.encounterID] or L("Sonstiges")
                    local possible = ns.SlotsFor(equipLoc, classID, specID)
                    local tokenSlots = isRaid and #possible == 0 and TokenSlots(boss, item.itemID) or nil
                    local fits = not slot and (tokenSlots or #possible > 0)
                    for _, s in ipairs(slot and (tokenSlots or possible) or {}) do
                        if s == slot then fits = true end
                    end
                    if fits and not IsCosmetic(item) then
                        seen[item.itemID] = true
                        found[#found + 1] = { itemID = item.itemID, name = item.name, link = item.link, equipLoc = equipLoc,
                            isRaid = isRaid, instance = instanceName, instanceID = instanceID,
                            boss = boss, tokenSlots = tokenSlots, slots = possible[1] and possible or nil,
                            icon = item.icon,
                            -- vom Spiel als "sehr selten" markiert
                            veryRare = item.displayAsVeryRare or item.displayAsExtremelyRare,
                            instanceNr = instanceNr, bossNr = bossOrder[item.encounterID] or 99 }
                    end
                end
            end
            end
            Read(count)
            -- Jeden Boss selbst auswaehlen: Ein im Abenteuerfuehrer angeklickter Boss bleibt
            -- sonst ausgewaehlt, und das Spiel liefert nur noch dessen Beute.
            if EJ_SelectEncounter and EJ_IsValidInstanceDifficulty(difficulty) then
                local ids = {}
                for encounterID, nr in pairs(bossOrder) do ids[nr] = encounterID end
                for _, encounterID in ipairs(ids) do
                    stats.bosses = stats.bosses + 1
                    EJ_SelectEncounter(encounterID)
                    Read(EJ_GetNumLoot())
                end
            end
            i = i + 1
        end
    end
    EJ_ResetLootFilter()
    scanning = false
    table.sort(found, function(a, b)
        if a.instanceNr ~= b.instanceNr then return a.instanceNr < b.instanceNr end
        if a.bossNr ~= b.bossNr then return a.bossNr < b.bossNr end
        return a.name < b.name
    end)
    if #found > 0 then
        lootCache[cacheKey] = found
        complete[cacheKey] = stats.unnamed == 0 or nil
    end
    return found
end

-- Nur Mythisch: Teile der Top-Bosse gibt es zusaetzlich mit 344 (Marken nie).
-- Sie bekommen ein Symbol; beim Klick waehlt man die Fassung.
local function RareVariant(item)
    if Mode().key ~= "M" or not (item.isRaid and TOP_BOSSES[item.boss]) or item.tokenSlots then return nil end
    if ItemLevel(item) >= TOP_LEVEL then return nil end -- gibt es nur so, nichts auszuwaehlen
    local copy = {}
    for k, v in pairs(item) do copy[k] = v end
    copy.rare = true
    return copy
end

-- Ist der Gegenstand schon vorgemerkt? Liefert den Platz.
local function MarkedSlot(c, item, anyVariant)
    for _, slot in ipairs(item.tokenSlots or ns.SlotsFor(item.equipLoc)) do
        local link = c.wish and c.wish[slot]
        local need = c.needs[slot] or ""
        local rare = need:find("(Mythisch " .. TOP_LEVEL .. ")", 1, true) ~= nil
            or need:find("(Mythic " .. TOP_LEVEL .. ")", 1, true) ~= nil
        if link and tonumber(link:match("item:(%d+)")) == item.itemID
            and (anyVariant or rare == (item.rare == true)) then
            return slot
        end
    end
end

local Update

-- Gegenstand auf die BiS-Liste setzen
local function Add(c, item)
    -- andere Fassung desselben Teils schon vorgemerkt: dort ersetzen
    local slot = request.slot or MarkedSlot(c, item, true)
    -- ueber "+" geoeffnet: passt das Teil auf diesen Platz, kommt es dorthin
    if not slot and request.target then
        for _, s in ipairs(ns.ItemSlots(item)) do
            if s == request.target then slot = s end
        end
    end
    if not slot then
        -- erster passender Platz ohne Eintrag (wichtig bei Ringen und Schmuck)
        local possible = ns.ItemSlots(item)
        slot = possible[1]
        for _, s in ipairs(possible) do
            if not c.needs[s] then slot = s break end
        end
    end
    local level, rank, _, _, track = ItemLevel(item)
    ns.SetWish(request.key, slot, item.name .. " (" .. Mode().label .. " " .. level .. ") - " .. item.boss,
        ns.UpgradedLink(item, level, rank, track) or item.link)
end

-- Kleines Menue: normale Fassung oder die sehr seltene 344er
local function ChooseVariant(button, c, item, rare)
    MenuUtil.CreateContextMenu(button, function(_, root)
        root:CreateTitle(item.name)
        for _, variant in ipairs({ item, rare }) do
            local level = ItemLevel(variant)
            local text = Mode().label .. " " .. Colored(level)
            if item.veryRare then text = text .. L(" (sehr selten)") end -- dann beide Fassungen
            root:CreateRadio(text,
                function() return MarkedSlot(c, variant) ~= nil end,
                function()
                    if not MarkedSlot(c, variant) then Add(c, variant) end
                    Update()
                end)
        end
        local marked = MarkedSlot(c, item, true)
        if marked then
            root:CreateButton(L("Von der BiS-Liste entfernen"), function()
                ns.SetWish(request.key, marked, nil, nil)
                Update()
            end)
        end
    end)
end

-- angelegt, oder beim eingeloggten Charakter auch in Taschen und Bank
local function HasItem(c, key, itemID)
    if not itemID then return false end
    for _, equipped in pairs(c.equip or {}) do
        if equipped.link and tonumber(equipped.link:match("item:(%d+)")) == itemID then return true end
    end
    local name, realm = UnitName("player"), GetRealmName()
    if name and realm and key == name .. "-" .. realm and C_Item.GetItemCount then
        return (C_Item.GetItemCount(itemID, true) or 0) > 0
    end
    return false
end

local function Click(self, button)
    local c, item = CharUebersichtDB.chars[request.key], self.item
    if not c then return end
    if button == "RightButton" then -- Wuerfel "Bonuswurf" setzen oder entfernen
        ns.ToggleRolled(c, item.itemID)
        Update()
        return
    end
    if request.classID ~= CLASS_ID[c.class] then
        print(L("|cffffd100Meine Charaktere:|r ") .. c.name .. L(" hat eine andere Klasse, nicht vorgemerkt."))
        return
    end
    local rare = RareVariant(item)
    if rare then
        ChooseVariant(self, c, item, rare)
        return
    end
    local marked = MarkedSlot(c, item, true)
    if marked then
        ns.SetWish(request.key, marked, nil, nil)
    else
        Add(c, item)
    end
    Update()
end

-- Groesse eines Symbols samt Rahmen, Stern, Wuerfel und Haken (Grundmass 28)
local function SizeButton(b, size)
    local k = size / 28
    local function P(n) return math.floor(n * k + 0.5) end
    b:SetSize(size, size)
    b.mark:SetPoint("TOPLEFT", -P(2), P(2))
    b.mark:SetPoint("BOTTOMRIGHT", P(2), -P(2))
    b.star:SetSize(P(17), P(17))
    b.roll:SetSize(P(15), P(15))
    b.roll:SetPoint("BOTTOMLEFT", -P(5), -P(5))
    b.have:SetSize(P(14), P(14))
    b.have:SetPoint("TOPLEFT", -P(5), P(5))
end

local function Line(i)
    if lines[i] then return lines[i] end
    local fs = picker.child:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(ns.fontText)
    fs:SetJustifyH("LEFT")
    lines[i] = fs
    return fs
end

local function ItemButton(i)
    if buttons[i] then return buttons[i] end
    local b = CreateFrame("Button", nil, picker.child)
    b:SetSize(28, 28)
    b.noCompare = true
    b.mark = b:CreateTexture(nil, "BACKGROUND")
    b.mark:SetPoint("TOPLEFT", -2, 2)
    b.mark:SetPoint("BOTTOMRIGHT", 2, -2)
    b.mark:SetColorTexture(0.1, 0.9, 0.2, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.star = b:CreateTexture(nil, "OVERLAY")
    b.star:SetAtlas("PetJournal-FavoritesIcon")
    b.star:SetSize(17, 17)
    b.star:SetPoint("CENTER", b, "TOPRIGHT", -2, -2)
    b.roll = b:CreateTexture(nil, "OVERLAY")
    b.roll:SetAtlas("lootroll-toast-icon-need-up") -- Doppelwuerfel unten links: Bonuswurf
    b.roll:SetSize(15, 15)
    b.roll:SetPoint("BOTTOMLEFT", -5, -5)
    b.have = b:CreateTexture(nil, "OVERLAY") -- Haken oben links: Gegenstand erhalten
    b.have:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
    b.have:SetSize(14, 14)
    b.have:SetPoint("TOPLEFT", -5, 5)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.level = b:CreateFontString(nil, "OVERLAY")
    b.level:SetFontObject(ns.fontSmall)
    b.level:SetPoint("TOP", b, "BOTTOM", 0, -2)
    b.level:Hide() -- keine Zahl unter dem Symbol, die Stufe steht im Tooltip
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetScript("OnEnter", function(self)
        if not self.item.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local c, rare = CharUebersichtDB.chars[request.key], RareVariant(self.item)
        local shownItem = rare and c and MarkedSlot(c, rare) and rare or self.item
        local level, rank, dropLevel, maxLevel, track = ItemLevel(shownItem)
        if self.item.tokenSlots then
            GameTooltip:SetHyperlink(self.item.link)
            GameTooltip:AddLine(L("Set-Marke: ergibt ein Setteil mit Stufe ") .. level .. ".", 0.1, 0.9, 0.2)
            GameTooltip:Show()
            return
        end
        local upgraded = ns.UpgradedLink(shownItem, level, rank, track)
        GameTooltip:SetHyperlink(upgraded or self.item.link)
        if upgraded then ns.FixRankLine(GameTooltip, rank) end
        if self.item.veryRare then GameTooltip:AddLine(L("Sehr seltene Beute"), 1, 0.82, 0) end
        if level == TOP_LEVEL then
            GameTooltip:AddLine(L("Droppt auf Mythisch mit Stufe ") .. TOP_LEVEL .. ".", 0.1, 0.9, 0.2)
        elseif self.item.isRaid and not (Mode().key == "M" and TOP_BOSSES[self.item.boss]) then
            GameTooltip:AddLine(track .. L(": droppt mit ") .. dropLevel .. L(", aufwertbar bis ") .. maxLevel, 0.1, 0.9, 0.2)
        end
        if rare then
            GameTooltip:AddLine(L("Gibt es auch mit Stufe ") .. TOP_LEVEL .. L(" - Klick zum Auswählen."),
                0.1, 0.9, 0.2)
        end
        if not self.item.isRaid then
            GameTooltip:AddLine(L("Dungeon: höhere Stufen über Mythisch+ und Schatzkammer."), 0.7, 0.7, 0.7)
        end
        local c = CharUebersichtDB.chars[request.key]
        if c and ns.IsRolled(c, self.item.itemID) then
            GameTooltip:AddLine(L("Schon per Bonuswurf bekommen (Rechtsklick entfernt den Würfel)."), 0.1, 0.9, 0.2)
        else
            GameTooltip:AddLine(L("Rechtsklick: als Bonuswurf markieren."), 0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", Click)
    buttons[i] = b
    return b
end

function Update()
    local mode = Mode()
    local c = CharUebersichtDB.chars[request.key]
    if not c then return picker:Hide() end -- Charakter wurde geloescht
    -- Groesse aus den Einstellungen (Fenster - Beutefenster)
    local s = ns.Settings()
    picker:SetSize(s.lootW, s.lootH)
    picker.child:SetWidth(s.lootW - 50)
    ns.lootSpec = request.specID ~= 0 and request.specID or nil
    local items, guideOpen = ns.CollectLoot(request.classID, request.specID, request.slot, mode)
    picker.empty:SetText(guideOpen and L("Bitte erst den Abenteuerführer schließen.")
        or L("Lade Gegenstände ...\nBleibt es leer, gibt es hier nichts Passendes."))
    picker.waiting = guideOpen
    -- Leere oder unvollstaendige Liste: das Spiel laedt noch, also erneut versuchen
    local key = table.concat({ request.classID, request.specID, request.slot or 0, mode.key }, ":")
    if key ~= retryKey then retryKey, retries = key, 0 end
    if not guideOpen and (#items == 0 or stats.unnamed > 0) then
        if retries < 10 and not retrying then
            retries, retrying = retries + 1, true
            C_Timer.After(0.6, function()
                retrying = false
                if picker:IsShown() then Update() end
            end)
        elseif retries >= 10 and #items == 0 then
            picker.empty:SetText(L("Nichts gefunden. Bitte einmal /reload eingeben.")
                .. string.format("\n(%d / %d / %d)", stats.instances, stats.bosses, stats.raw))
        end
    end
    do -- Tier-Set-Leiste rechts, in der gewaehlten Raid-Stufe
        local level, rank, _, _, track = ItemLevel({ isRaid = true })
        ns.UpdateTierBar(picker, c, request.key, request.classID, level, rank, track)
    end
    -- Je nach Reiter unten: Dungeons (je Dungeon ein Block) oder Schlachtzug (je Boss eine Zeile)
    local nLine, nButton, nRule, nBanner = 0, 0, 0, 0
    local size = ns.Settings().lootIcon
    local step = size + 8
    -- Trennlinie quer durchs Fenster: alle gleich dick und in der Akzentfarbe
    local function Rule(py)
        nRule = nRule + 1
        local t = rules[nRule]
        if not t then
            t = picker.child:CreateTexture(nil, "ARTWORK")
            rules[nRule] = t
        end
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", 0, -py)
        -- genau 1 Bildschirmpixel, damit jede Linie gleich duenn bleibt (auch mit Ziehgriff)
        local thin = PixelUtil and PixelUtil.GetNearestPixelSize(1, picker.child:GetEffectiveScale(), 1) or 1
        t:SetSize(picker.child:GetWidth() or 610, thin)
        local ar, ag, ab = ns.Accent()
        t:SetColorTexture(ar, ag, ab, 1)
        t:Show()
    end
    -- Bild aus dem Abenteuerfuehrer als schmaler Streifen hinter dem Dungeonnamen
    local BANNER = 24
    local function Banner(instanceID, py)
        nBanner = nBanner + 1
        picker.banners = picker.banners or {}
        local t = picker.banners[nBanner]
        if not t then
            t = picker.child:CreateTexture(nil, "BACKGROUND")
            picker.banners[nBanner] = t
        end
        local width = picker.child:GetWidth() or 610
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", 0, -py)
        t:SetSize(width, BANNER)
        local lore
        if EJ_GetInstanceInfo and instanceID then lore = select(5, EJ_GetInstanceInfo(instanceID)) end
        if lore and lore ~= 0 and lore ~= "" then
            -- sichtbarer Teil des Bildes: 390 x 336 von 512 x 512; daraus ein Streifen ohne Verzerren
            local v = math.min(0.65, 390 * BANNER / width / 512)
            t:SetTexture(lore)
            t:SetTexCoord(0, 0.7617, 0.33 - v / 2, 0.33 + v / 2)
            t:SetVertexColor(0.7, 0.7, 0.7, 1)
        else
            t:SetTexCoord(0, 1, 0, 1)
            t:SetVertexColor(1, 1, 1, 1)
            t:SetColorTexture(1, 1, 1, 0.08)
        end
        t:Show()
    end
    local function Write(text, font, px, py, width, justify)
        nLine = nLine + 1
        local fs = Line(nLine)
        fs:SetFontObject(font)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", px, -py)
        fs:SetWidth(width)
        fs:SetJustifyH(justify or "LEFT") -- die Zeilen werden wiederverwendet, deshalb immer setzen
        fs:SetText(text)
        fs:Show()
    end
    local function Place(item, px, py)
        nButton = nButton + 1
        local b = ItemButton(nButton)
        b.item = item
        SizeButton(b, size)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", px, -py)
        b.icon:SetTexture(item.icon)
        local rare = RareVariant(item)
        local chosen = rare and (MarkedSlot(c, rare) and rare or MarkedSlot(c, item) and item)
        local shown = ItemLevel(chosen or item)
        b.level:SetText(shown) -- nur eine Zahl; 344 erst, wenn sie im Menue gewaehlt wurde
        local hex = LevelColor(shown)
        b.level:SetTextColor(tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255,
            tonumber(hex:sub(7, 8), 16) / 255)
        b.mark:SetShown(MarkedSlot(c, item, true) ~= nil)
        b.star:SetShown(item.veryRare and true or false) -- nur, was das Spiel "sehr selten" nennt
        local rolled = ns.IsRolled(c, item.itemID)
        b.roll:SetShown(rolled)
        local have = HasItem(c, request.key, item.itemID)
        b.have:SetShown(have)
        -- erhaltene Teile verblassen
        b.icon:SetDesaturation(have and 0.5 or 0)
        local light = have and 0.4 or 1
        b.icon:SetVertexColor(light, light, light)
        b:Show()
    end
    local function Column(isRaid, left, perRow, title)
        local y, x, instance, boss = 0, 0, nil, nil
        local level, rank, _, _, track = ItemLevel({ isRaid = isRaid })
        Write(title .. "  (" .. track .. " " .. rank .. "/6, " .. Colored(level) .. ")", ns.fontHead,
            left, y, 560)
        y = y + 26
        if not isRaid then y = y + 6 end -- etwas Abstand vor dem ersten Dungeonbild
        local first = true
        for _, item in ipairs(items) do
            if (item.isRaid and true or false) == isRaid then
                local newInstance = item.instance ~= instance
                if newInstance or (isRaid and item.boss ~= boss) then
                    if not first then
                        y = y + size + 20
                        if not (isRaid and newInstance) then Rule(y - 10) end
                    end
                    first = false
                    instance, boss, x = item.instance, item.boss, 0
                    if newInstance then
                        if isRaid then
                            Write("|cffffd100" .. instance .. "|r", ns.fontText, left, y, 560)
                            y = y + 20
                            Rule(y)
                            y = y + 14
                        else
                            Banner(item.instanceID, y)
                            Write("|cffffffff" .. instance .. "|r", ns.fontText, left + 8, y + 5, 560) -- links auf dem Bild
                            y = y + BANNER + 10
                        end
                    end
                    if isRaid then Write(boss, ns.fontText, left, y + 4, 136) end
                elseif x == perRow then
                    x, y = 0, y + size + 12
                end
                Place(item, left + (isRaid and 142 or 4) + x * step, y)
                x = x + 1
            end
        end
        if first then return y end
        Rule(y + size + 10) -- Abschluss unter dem letzten Block
        return y + size + 14
    end
    local raid = CharUebersichtDB.lootTab == "raid"
    local r, g, b = ns.Accent()
    for key, tab in pairs(picker.tabs) do
        local on = (key == "raid") == raid
        tab.line:SetColorTexture(r, g, b, 1)
        tab.line:SetShown(on)
        tab.text:SetTextColor(on and 1 or 0.6, on and 1 or 0.6, on and 1 or 0.6)
    end
    local height
    local inner = picker.child:GetWidth() or 610
    if raid then
        height = Column(true, 2, math.floor((inner - 144 - size) / step) + 1, L("Schlachtzüge"))
    else
        height = Column(false, 2, math.floor((inner - 6 - size) / step) + 1, L("Dungeons"))
    end
    for i = nLine + 1, #lines do lines[i]:Hide() end
    for i = nButton + 1, #buttons do buttons[i]:Hide() end
    for i = nRule + 1, #rules do rules[i]:Hide() end
    for i = nBanner + 1, #(picker.banners or {}) do picker.banners[i]:Hide() end
    picker.child:SetHeight(height + 8)
    picker.empty:SetShown(nButton == 0)
    if #items > 0 and nButton == 0 then
        picker.empty:SetText(L("Hier gibt es für diesen Platz nichts."))
    end
end

local function Dropdown(x, width)
    local d = CreateFrame("DropdownButton", nil, picker, "WowStyle1DropdownTemplate")
    d:SetPoint("TOPLEFT", x, -32)
    d:SetWidth(width)
    return d
end

-- Klassenname in der Klassenfarbe des Spiels
local function ClassColored(classFile, text)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
    if not c then return text end
    return string.format("|cff%02x%02x%02x%s|r", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5),
        math.floor(c.b * 255 + 0.5), text)
end

local function SetupDropdowns()
    local numSpecs = (C_SpecializationInfo and C_SpecializationInfo.GetNumSpecializationsForClassID)
        or GetNumSpecializationsForClassID
    picker.class:SetupMenu(function(_, root)
        for i = 1, GetNumClasses() do
            local className, classFile, classID = GetClassInfo(i)
            if className then
                local sub = root:CreateButton(ClassColored(classFile, className))
                local function Add(specID, label)
                    sub:CreateRadio(ClassColored(classFile, label .. " - " .. className),
                        function() return request.classID == classID and request.specID == specID end,
                        function()
                            request.classID, request.specID = classID, specID
                            Update()
                        end)
                end
                Add(0, L("Alle"))
                for n = 1, numSpecs(classID) do
                    local specID, specName = GetSpecializationInfoForClassID(classID, n)
                    Add(specID, specName)
                end
            end
        end
    end)
    picker.slot:SetupMenu(function(_, root)
        local function Add(id, label)
            root:CreateRadio(label, function() return request.slot == id end, function()
                request.slot = id
                Update()
            end)
        end
        Add(nil, L("Alle Plätze"))
        for _, slot in ipairs(ns.SLOTS) do Add(slot[1], slot[2]) end
    end)
    picker.mode:SetupMenu(function(_, root)
        for _, mode in ipairs(MODES) do
            local sub = root:CreateButton(mode.long)
            for rank, level in ipairs(mode.levels) do
                sub:CreateRadio(mode.long .. " " .. Colored(level, level .. " (" .. rank .. "/6)"),
                    function() return Mode() == mode and Rank() == rank end,
                    function()
                        CharUebersichtDB.difficulty, CharUebersichtDB.rank = mode.key, rank
                        Update()
                    end)
            end
        end
    end)
end

local function Build()
    picker = ns.Panel("CharUebersichtPicker", 660, 620)
    picker:Hide()
    picker.alpha = 1 -- deckend
    ns.ApplyTheme()
    picker.class = Dropdown(14, 250)
    picker.slot = Dropdown(274, 150)
    picker.mode = Dropdown(434, 210)
    local scroll = ns.ScrollFrame(picker)
    scroll:SetPoint("TOPLEFT", 12, -66)
    scroll:SetPoint("BOTTOMRIGHT", -32, 30)
    picker.scroll = scroll
    picker.child = CreateFrame("Frame", nil, scroll)
    picker.child:SetSize(610, 1)
    local hint = picker:CreateFontString(nil, "OVERLAY")
    hint:SetFontObject(ns.fontSmall)
    hint:SetPoint("BOTTOMLEFT", 14, 10)
    hint:SetText(L("Linksklick: auf die BiS-Liste   -   Rechtsklick: Bonuswurf (Würfel)"))
    ns.KeepScale(picker, "pickerScale")

    -- Reiter unten am Fenster: Dungeons oder Schlachtzuege
    picker:SetClampRectInsets(0, 0, 0, -28)
    picker.tabs = {}
    for i, entry in ipairs({ { "dungeon", L("Dungeons") }, { "raid", L("Schlachtzüge") } }) do
        local key = entry[1]
        local tab = CreateFrame("Button", nil, picker, "BackdropTemplate")
        tab:SetSize(120, 28)
        tab:SetPoint("TOPLEFT", picker, "BOTTOMLEFT", 10 + (i - 1) * 121, 1)
        ns.Skin(tab, 0.07, 0.07, 0.08, 1)
        tab.text = tab:CreateFontString(nil, "OVERLAY")
        tab.text:SetFontObject(ns.fontText)
        tab.text:SetPoint("CENTER")
        tab.text:SetText(entry[2])
        tab.line = tab:CreateTexture(nil, "OVERLAY")
        tab.line:SetPoint("BOTTOMLEFT", 1, 1)
        tab.line:SetPoint("BOTTOMRIGHT", -1, 1)
        tab.line:SetHeight(2)
        tab:SetScript("OnClick", function()
            CharUebersichtDB.lootTab = key
            picker.scroll:SetVerticalScroll(0)
            Update()
        end)
        picker.tabs[key] = tab
    end
    scroll:SetScrollChild(picker.child)
    picker.empty = picker:CreateFontString(nil, "OVERLAY")
    picker.empty:SetFontObject(ns.fontText)
    picker.empty:SetPoint("CENTER")
    picker.empty:SetText(L("Lade Gegenstände ...\nBleibt es leer, gibt es hier nichts Passendes."))

    -- Beutedaten kommen verzoegert (Schreibweise des Ereignisses stammt von Blizzard)
    picker:RegisterEvent("EJ_LOOT_DATA_RECIEVED")
    -- sobald der Abenteuerfuehrer zu ist, Liste neu laden
    picker:SetScript("OnUpdate", function(self)
        if self.waiting and not GuideOpen() then
            self.waiting = false
            Update()
        end
    end)
    picker:SetScript("OnEvent", function()
        if scanning or pending or not picker:IsShown() then return end
        complete = {} -- neue Daten vom Spiel: neu lesen
        pending = true
        C_Timer.After(0.5, function()
            if picker:IsShown() then Update() end
            pending = false
        end)
    end)
end

-- slot = nil zeigt alle Plaetze
function ns.OpenPicker(key, slot)
    local c = key and CharUebersichtDB.chars[key]
    if not c or ns.Blocked() then return end
    if not picker then Build() end
    ns.ImportRolled()
    complete = {}
    request = { key = key, slot = slot, target = slot, classID = CLASS_ID[c.class] or 0, specID = c.spec or 0 }
    picker.TitleText:SetText(L("Beute für ") .. c.name)
    SetupDropdowns()
    picker:Show()
    picker:Raise()
    picker.scroll:SetVerticalScroll(0) -- immer oben anfangen
    Update()
end

-- nach einem Bonuswurf sofort den Haken zeigen
function ns.RefreshPicker()
    if picker and picker:IsShown() then Update() end
end
