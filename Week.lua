-- Wochen-Fenster: Schluesselstein, Schatzkammer, Mythisch+ und Waehrungen aller Charaktere
local _, ns = ...
local L = ns.L

local LABEL_W, COL_W, ROW_H, TOP = 200, 78, 20, 34
local window, chooser
local used = { text = 0, rect = 0, hover = 0 }
local discovering = false

local function Call(api, fn, ...)
    local lib = _G[api]
    if lib and lib[fn] then return lib[fn](...) end
end

local function CurrentChar()
    local name, realm = UnitName("player"), GetRealmName()
    if not name or not realm or not CharUebersichtDB then return end
    return CharUebersichtDB.chars[name .. "-" .. realm]
end

-- Die fuenf Wappen der Saison 2 mit fester Nummer: so fehlen sie nie, auch wenn das Spiel
-- sie (noch) nicht in seiner Waehrungsliste zeigt. Reihenfolge = Rang.
local CRESTS = { { 3446 }, { 3445 }, { 3444 }, { 3443 }, { 3442 } }
-- weitere Waehrungen der Saison 2: Manaflux, Funkenstaub, Leerenkern, Tiefen
local SEASON = { 3465, 3509, 3418, 3028, 3310, 3356 }
local CREST_RANK = {}
for rank, ids in ipairs(CRESTS) do
    for _, id in ipairs(ids) do CREST_RANK[id] = rank end
end

-- Wappen an den Anfang der Liste setzen (Namen und Symbole kommen aus dem Spiel)
local function AddCrests(list)
    local crests, mine = { { header = L("Wappen") } }, {}
    for _, ids in ipairs(CRESTS) do
        for _, id in ipairs(ids) do
            local info = Call("C_CurrencyInfo", "GetCurrencyInfo", id)
            if info and info.name and info.name ~= "" then
                crests[#crests + 1] = { id = id, name = info.name, icon = info.iconFileID }
                mine[id] = true
                break
            end
        end
    end
    if #crests == 1 then return list end
    local more = { { header = L("Saison 2") } }
    for _, id in ipairs(SEASON) do
        local info = Call("C_CurrencyInfo", "GetCurrencyInfo", id)
        if info and info.name and info.name ~= "" then
            more[#more + 1] = { id = id, name = info.name, icon = info.iconFileID }
            mine[id] = "more"
        end
    end
    if #more > 1 then
        for _, e in ipairs(more) do crests[#crests + 1] = e end
    end
    for _, e in ipairs(list) do
        if not (e.id and mine[e.id]) then crests[#crests + 1] = e end
    end
    -- einmalig alle fuenf anhaken und die Reihenfolge neu aufbauen
    if (CharUebersichtDB.crestsAdded or 0) ~= 2 then
        CharUebersichtDB.crestsAdded = 2
        CharUebersichtDB.weekCurrencies = CharUebersichtDB.weekCurrencies or {}
        CharUebersichtDB.weekCurrencies[3441] = nil -- falsche Nummer aus Version 14.3
        for id, kind in pairs(mine) do
            if kind == true then CharUebersichtDB.weekCurrencies[id] = true end
        end
        CharUebersichtDB.currencyOrder = nil
    end
    return crests
end

-- Alle Waehrungen des Spiels merken (zugeklappte Gruppen kurz oeffnen und wieder schliessen)
local function Discover()
    local C = C_CurrencyInfo
    if discovering or not (C and C.GetCurrencyListSize) then return end
    discovering = true
    local opened = {}
    local i = 1
    while i <= C.GetCurrencyListSize() and i < 500 do
        local info = C.GetCurrencyListInfo(i)
        if info and info.isHeader and not info.isHeaderExpanded and C.ExpandCurrencyList then
            C.ExpandCurrencyList(i, true)
            opened[info.name] = true
        end
        i = i + 1
    end
    local list = {}
    local unused -- Ebene der Gruppe "Unbenutzt": alles darunter kommt nicht in die Liste
    for n = 1, C.GetCurrencyListSize() do
        local info = C.GetCurrencyListInfo(n)
        if info and info.isHeader then
            local depth = info.currencyListDepth or 0
            if unused and depth <= unused then unused = nil end
            if not unused then
                if info.name == "Unbenutzt" or info.name == "Unused" or (UNUSED and info.name == UNUSED) then
                    unused = depth
                else
                    list[#list + 1] = { header = info.name }
                end
            end
        elseif info and not (unused or info.isTypeUnused) then
            local link = C.GetCurrencyListLink and C.GetCurrencyListLink(n)
            local id = info.currencyID or (link and C.GetCurrencyIDFromLink and C.GetCurrencyIDFromLink(link))
            if id then list[#list + 1] = { id = id, name = info.name, icon = info.iconFileID } end
        end
    end
    for n = C.GetCurrencyListSize(), 1, -1 do
        local info = C.GetCurrencyListInfo(n)
        if info and info.isHeader and opened[info.name] then C.ExpandCurrencyList(n, false) end
    end
    discovering = false
    -- Ueberschriften ohne Eintraege weglassen
    for n = #list, 1, -1 do
        if list[n].header and not (list[n + 1] and list[n + 1].id) then table.remove(list, n) end
    end
    local fresh = CharUebersichtDB.weekCurrencies == nil
    list = AddCrests(list)
    if #list == 0 then return end
    CharUebersichtDB.currencyList = list
    -- beim ersten Mal: Wappen, Manaflux und Leerenkern der Saison schon anhaken
    if fresh then
        local chosen, any = CharUebersichtDB.weekCurrencies or {}, false
        for _, e in ipairs(list) do
            local lower = e.id and (e.name or ""):lower() or ""
            for _, word in ipairs({ "nebelwappen", "mistcrest", "gifthauch", "venomblight", "leerenkern", "voidcore" }) do
                if lower:find(word, 1, true) then chosen[e.id], any = true, true end
            end
        end
        if any then CharUebersichtDB.weekCurrencies = chosen end
    end
end

-- Stand des eingeloggten Charakters festhalten
function ns.ScanWeek()
    local c = CurrentChar()
    if not c then return end
    local now = time()
    local left = Call("C_DateAndTime", "GetSecondsUntilWeeklyReset")
    local season = Call("C_MythicPlus", "GetCurrentSeason")
    local week = c.week or {}
    if week.reset and now > week.reset then
        week.keyMap, week.keyLevel, week.vault, week.need, week.done, week.gear, week.bosses, week.runs = nil, nil, nil, nil, nil, nil, nil, nil
        week.heroic, week.mythic = nil, nil
    end
    if season and season > 0 then
        if week.season and week.season ~= season then
            week.best, week.timed, week.dur, week.score, week.rating, week.seasonRuns = nil, nil, nil, nil, nil, nil
        end
        week.season = season
        CharUebersichtDB.season = season
    end
    if left then week.reset = now + left end

    local map = Call("C_MythicPlus", "GetOwnedKeystoneChallengeMapID")
    local level = Call("C_MythicPlus", "GetOwnedKeystoneLevel")
    if map and level then week.keyMap, week.keyLevel = map, level end

    local activities = Call("C_WeeklyRewards", "GetActivities")
    if activities and #activities > 0 then
        local types = Enum and Enum.WeeklyRewardChestThresholdType or {}
        local rows = { [types.Raid or 3] = "r", [types.Activities or 1] = "d", [types.World or 6] = "w" }
        local vault, need, done, gear = {}, {}, {}, {}
        for _, a in ipairs(activities) do
            local row = rows[a.type]
            if row and a.index then
                need[row .. a.index] = a.threshold or 1
                done[row] = math.max(done[row] or 0, a.progress or 0)
                if (a.progress or 0) >= (a.threshold or 1) then
                    local level = a.level or 0
                    if row == "r" and GetBaseDifficultyID then level = GetBaseDifficultyID(level) or level end
                    vault[row .. a.index] = level
                    -- Stufe der Belohnung aus dem Beispiel-Item
                    local link = a.id and Call("C_WeeklyRewards", "GetExampleRewardItemHyperlinks", a.id)
                    local ilvl = link and C_Item and C_Item.GetDetailedItemLevelInfo(link)
                    gear[row .. a.index] = ilvl or (week.gear and week.gear[row .. a.index])
                end
            end
        end
        week.vault, week.need, week.done, week.gear = vault, need, done, gear

        -- welche Schlachtzugbosse diese Woche gelegt wurden
        local encounters = Call("C_WeeklyRewards", "GetActivityEncounterInfo", types.Raid or 3, 1)
        if encounters and #encounters > 0 then
            table.sort(encounters, function(x, y)
                if x.instanceID ~= y.instanceID then return (x.instanceID or 0) < (y.instanceID or 0) end
                return (x.uiOrder or 0) < (y.uiOrder or 0)
            end)
            local bosses = {}
            for _, e in ipairs(encounters) do
                local name = EJ_GetEncounterInfo and EJ_GetEncounterInfo(e.encounterID)
                local instance = EJ_GetInstanceInfo and e.instanceID and EJ_GetInstanceInfo(e.instanceID)
                if name then
                    bosses[#bosses + 1] = { n = name, i = instance or "", d = e.bestDifficulty or 0 }
                end
            end
            week.bosses = bosses
        end
    end

    local history = Call("C_MythicPlus", "GetRunHistory", false, true)
    if history and #history > 0 then
        local runs = {}
        for _, run in ipairs(history) do
            if run.thisWeek ~= false then
                local reward = Call("C_MythicPlus", "GetRewardLevelForDifficultyLevel", run.level or 0)
                runs[#runs + 1] = { m = run.mapChallengeModeID, l = run.level or 0, g = reward }
            end
        end
        table.sort(runs, function(x, y) return x.l > y.l end)
        while #runs > 8 do table.remove(runs) end
        week.runs = runs
    end

    local heroic, mythic = Call("C_WeeklyRewards", "GetNumCompletedDungeonRuns")
    if heroic then week.heroic, week.mythic = heroic, mythic or 0 end

    local maps = Call("C_ChallengeMode", "GetMapTable")
    if maps and #maps > 0 then
        local season_maps = {}
        week.best = week.best or {}
        for i, id in ipairs(maps) do
            season_maps[i] = id
            local timed, over
            if C_MythicPlus and C_MythicPlus.GetSeasonBestForMap then
                timed, over = C_MythicPlus.GetSeasonBestForMap(id)
            end
            local run = timed
            if over and (over.level or 0) > (timed and timed.level or 0) then run = over end
            local best = run and run.level or 0
            if best > 0 and best >= (week.best[id] or 0) then
                week.best[id] = best
                week.timed, week.dur = week.timed or {}, week.dur or {}
                week.timed[id] = run == timed
                week.dur[id] = run.durationSec
            end
            if C_MythicPlus and C_MythicPlus.GetSeasonBestAffixScoreInfoForMap then
                local _, score = C_MythicPlus.GetSeasonBestAffixScoreInfoForMap(id)
                if score then
                    week.score = week.score or {}
                    week.score[id] = math.floor(score + 0.5)
                end
            end
        end
        CharUebersichtDB.seasonMaps = season_maps
    end

    -- Wertung (Rio): aktuelle Saison, beste Saison und Anzahl aller Laeufe
    local summary = Call("C_PlayerInfo", "GetPlayerMythicPlusRatingSummary", "player")
    if summary and summary.currentSeasonScore then
        -- direkt nach dem Einloggen kann noch 0 kommen: dann den bekannten Wert behalten
        if summary.currentSeasonScore > 0 or not week.rating then week.rating = summary.currentSeasonScore end
    end
    local all = Call("C_MythicPlus", "GetRunHistory", true, true)
    if all and (#all > 0 or not week.seasonRuns) then week.seasonRuns = #all end
    local bestScore, bestNumber = Call("C_MythicPlus", "GetSeasonBestMythicRatingFromThisExpansion")
    if bestScore and bestScore > 0 then week.bestScore, week.bestNumber = bestScore, bestNumber end

    local money = week.currency or {}
    for _, e in ipairs(CharUebersichtDB.currencyList or {}) do
        local info = e.id and Call("C_CurrencyInfo", "GetCurrencyInfo", e.id)
        if info then
            money[e.id] = info.quantity or 0
            -- fuer das Cap: Saisonmaximum gilt oft fuer "verdient", nicht fuer "vorhanden"
            week.earned, week.cap, week.byEarned = week.earned or {}, week.cap or {}, week.byEarned or {}
            week.earned[e.id] = info.totalEarned or 0
            week.cap[e.id] = info.maxQuantity or 0
            week.byEarned[e.id] = info.useTotalEarnedForMaxQty and true or false
        end
    end
    week.currency = money
    c.week = week
end

-- Kuerzel der Dungeons aus Saison 2 wie in AlterEgo
local ABBR = { [588] = "AOF", [587] = "MR", [586] = "DON", [584] = "BV", [585] = "VSA",
    [249] = "KR", [250] = "TOS", [399] = "RLP" }

-- Farbe des Spiels zu einer Wertung als Textcode; ohne Antwort weiss
local function Paint(fn, score, text)
    local c = score and score > 0 and Call("C_ChallengeMode", fn, score)
    if not c then return "|cffffffff" .. text .. "|r" end
    return string.format("|cff%02x%02x%02x%s|r", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5),
        math.floor(c.b * 255 + 0.5), text)
end

-- Wie AlterEgo: ist RaiderIO installiert, gelten dessen Farben, sonst die des Spiels
local DISPLAY_SEASON = 2 -- angezeigte Saisonnummer; fuer aeltere Bestwerte nimmt RaiderIO die alte Farbskala

local function Rating(score, text, season)
    local rio = _G["RaiderIO"]
    if score and score > 0 and rio and rio.GetScoreColor then
        local ok, r, g, b = pcall(rio.GetScoreColor, score, season ~= nil and season > 0 and season < DISPLAY_SEASON)
        if ok and r and g and b then
            return string.format("|cff%02x%02x%02x%s|r", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5),
                math.floor(b * 255 + 0.5), text or tostring(score))
        end
    end
    return Paint("GetDungeonScoreRarityColor", score, text or tostring(score))
end

-- Kurzname eines Dungeons: Anfangsbuchstaben
local function Short(name)
    local out = {}
    for word in (name or ""):gmatch("%S+") do out[#out + 1] = word:match("^[^\128-\191][\128-\191]*") end
    if #out < 2 then return (name or ""):sub(1, 4) end
    return table.concat(out)
end

local function MapInfo(id)
    if C_ChallengeMode and C_ChallengeMode.GetMapUIInfo then
        local name, _, _, texture = C_ChallengeMode.GetMapUIInfo(id)
        return name or tostring(id), texture
    end
    return tostring(id)
end

local RAID_LETTER = { [17] = "LFR", [14] = "N", [15] = "H", [16] = "M" }

local function VaultText(week, row)
    local parts = {}
    for i = 1, 3 do
        local level = week.vault and week.vault[row .. i]
        if not level then
            parts[i] = "|cff5a5a5a-|r"
        elseif row == "r" then
            parts[i] = "|cffc060ff" .. (RAID_LETTER[level] or "x") .. "|r"
        else
            parts[i] = "|cff40e65a" .. level .. "|r"
        end
    end
    return table.concat(parts, "  ")
end

local DIFFICULTY = { [17] = "LFR", [14] = "Normal", [15] = "Heroisch", [16] = "Mythisch" }
local function Difficulty(id) return DIFFICULTY[id] and L(DIFFICULTY[id]) or "?" end

local function Add(left, right, r, g, b, r2, g2, b2)
    if right then
        GameTooltip:AddDoubleLine(left, right, r or 1, g or 0.82, b or 0, r2 or 1, g2 or 1, b2 or 1)
    else
        GameTooltip:AddLine(left, r or 1, g or 1, b or 1, true)
    end
end

local function CurrencyTip(w, e)
    Add(e.name)
    local n = w.currency and w.currency[e.id]
    if not n then return Add(L("Noch keine Daten: einmal mit dem Charakter einloggen.")) end
    local cap, earned = w.cap and w.cap[e.id] or 0, w.earned and w.earned[e.id] or 0
    Add(L("Vorhanden:"), tostring(n))
    local byEarned = w.byEarned and w.byEarned[e.id]
    if earned > 0 and not (byEarned and cap > 0) then Add(L("Diese Saison verdient:"), tostring(earned)) end
    if cap > 0 then
        local have = byEarned and earned or n
        if byEarned then
            Add(L("Saison-Maximum:"), earned .. "/" .. cap)
        else
            Add(L("Maximum:"), tostring(cap))
        end
        if have >= cap then
            Add(L("Cap erreicht"), nil, 1, 0.3, 0.3)
        else
            Add(L("Bis zum Cap:") .. " " .. (cap - have), nil, 0.3, 0.9, 0.35)
        end
    else
        Add(L("Maximum:"), L("kein Limit"))
    end
end

local function AtCap(w, id)
    local cap = w.cap and w.cap[id] or 0
    if cap <= 0 then return false end
    local have = w.byEarned and w.byEarned[id] and w.earned and w.earned[id] or w.currency[id]
    return (have or 0) >= cap
end

local function VaultTip(w, row, title)
    Add(title)
    if not w.need then return Add(L("Noch keine Daten: einmal mit dem Charakter einloggen.")) end
    local done, nextNeed, lowest = w.done and w.done[row] or 0, nil, nil
    for i = 1, 3 do
        local need = w.need[row .. i]
        if need then
            local level, gear = w.vault and w.vault[row .. i], w.gear and w.gear[row .. i]
            local unit = row == "r" and L("Bosse") or row == "d" and L("Dungeons") or L("Aktivitäten")
            if level then
                local what = row == "r" and Difficulty(level) or row == "d" and ("+" .. level) or (L("Stufe") .. " " .. level)
                if gear then what = what .. " (" .. gear .. ")" end
                Add(need .. " " .. unit .. ":", what)
                lowest = lowest and math.min(lowest, row == "r" and level or 0) or (row == "r" and level or 0)
            else
                nextNeed = nextNeed or need
                Add(need .. " " .. unit .. ":", math.min(done, need) .. "/" .. need, nil, nil, nil, 0.55, 0.55, 0.55)
            end
        end
    end
    if row == "r" and w.bosses then
        local last
        for _, boss in ipairs(w.bosses) do
            if boss.i ~= last then
                last = boss.i
                Add(" ")
                Add(boss.i, nil, 1, 0.82, 0)
            end
            if boss.d > 0 then
                GameTooltip:AddDoubleLine(boss.n, Difficulty(boss.d), 0.2, 1, 0.2, 0.2, 1, 0.2)
            else
                GameTooltip:AddDoubleLine(boss.n, "-", 0.55, 0.55, 0.55, 0.55, 0.55, 0.55)
            end
        end
    elseif row == "d" and (w.runs and #w.runs > 0 or (w.heroic or 0) + (w.mythic or 0) > 0) then
        Add(" ")
        Add(L("Deine besten Läufe der Woche:"), nil, 1, 0.82, 0)
        for i, run in ipairs(w.runs or {}) do
            -- gruen: dieser Lauf bestimmt die Belohnung eines Platzes
            local counts = i == w.need.d1 or i == w.need.d2 or i == w.need.d3
            local text = "+" .. run.l .. (run.g and run.g > 0 and (" (" .. run.g .. ")") or "")
            GameTooltip:AddDoubleLine((MapInfo(run.m)), text, 1, 1, 1, counts and 0.2 or 1, 1, counts and 0.2 or 1)
        end
        if (w.mythic or 0) > 0 then Add(L("Mythisch 0:"), tostring(w.mythic), 1, 1, 1) end
        if (w.heroic or 0) > 0 then Add(L("Heroisch:"), tostring(w.heroic), 1, 1, 1) end
    end
    Add(" ")
    if nextNeed then
        Add(L("Nächster Schritt:") .. " " .. L("noch") .. " " .. (nextNeed - done) .. " " .. L("bis zum nächsten Platz."))
    elseif row == "r" and lowest and lowest < 16 then
        Add(L("Nächster Schritt:") .. " " .. L("höhere Schwierigkeit für bessere Belohnungen."))
    else
        Add(L("Alle drei Plätze sind frei."), nil, 0.3, 0.9, 0.35)
    end
end

local function RatingTip(w)
    Add(L("Mythisch+ Wertung"), nil, 1, 1, 1)
    if not w.rating then return Add(L("Noch keine Daten: einmal mit dem Charakter einloggen."), nil, 0.55, 0.55, 0.55) end
    Add(L("Aktuelle Saison:"), Rating(w.rating))
    if w.bestScore then
        local number = w.bestNumber and w.bestNumber > 0 and (" |cffaaaaaa(" .. L("Saison") .. " " .. w.bestNumber .. ")|r") or ""
        Add(L("Beste Saison:"), Rating(w.bestScore, nil, w.bestNumber) .. number)
    end
    Add(L("Läufe diese Saison:"), tostring(w.seasonRuns or 0))
    Add(" ")
    Add(L("Höchste Schlüsselsteine:"), nil, 1, 0.82, 0)
    for _, id in ipairs(CharUebersichtDB.seasonMaps or {}) do
        local best = w.best and w.best[id]
        GameTooltip:AddDoubleLine((MapInfo(id)), best and ("+" .. best) or "-", 1, 1, 1,
            best and 1 or 0.55, best and 1 or 0.55, best and 1 or 0.55)
    end
end

local function KeyTip(w)
    Add(L("Schlüsselstein"))
    if not w.keyMap then return Add(L("Keiner bekannt."), nil, 0.55, 0.55, 0.55) end
    Add((MapInfo(w.keyMap)), "+" .. (w.keyLevel or 0))
end

-- unsichtbare Flaechen fuer die Maus
local hovers = {}

local function Hover(x, y, width, tip)
    used.hover = used.hover + 1
    local h = hovers[used.hover]
    if not h then
        h = CreateFrame("Frame", nil, window)
        h:EnableMouse(true)
        h:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            self.tip()
            GameTooltip:Show()
        end)
        h:SetScript("OnLeave", function() GameTooltip:Hide() end)
        hovers[used.hover] = h
    end
    h.tip = tip
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", window, "TOPLEFT", x, y)
    h:SetSize(width, ROW_H)
    h:Show()
end

local Draw

-- wiederverwendbare Texte und Flaechen
local texts, rects = {}, {}

local function Text(x, y, width, justify, value, font)
    used.text = used.text + 1
    local fs = texts[used.text]
    if not fs then
        fs = window:CreateFontString(nil, "OVERLAY")
        texts[used.text] = fs
    end
    fs:SetFontObject(font or ns.fontWeek)
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", window, "TOPLEFT", x, y - ROW_H / 2)
    fs:SetSize(width, ROW_H)
    fs:SetJustifyH(justify)
    fs:SetWordWrap(false)
    local s = ns.Settings()
    fs:SetTextColor(s.weekR, s.weekG, s.weekB)
    fs:SetText(value)
    fs:Show()
    return fs
end

local function Rect(x, y, width, height, r, g, b, a, texture)
    used.rect = used.rect + 1
    local t = rects[used.rect]
    if not t then
        t = window:CreateTexture(nil, "ARTWORK")
        rects[used.rect] = t
    end
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", window, "TOPLEFT", x, y)
    t:SetSize(width, height)
    if texture then
        t:SetTexture(texture)
        t:SetVertexColor(1, 1, 1, 1)
    else
        t:SetColorTexture(r, g, b, a)
    end
    t:Show()
end

-- Feste Reihenfolge wie in AlterEgo: Abenteurer oben, Mythos unten, dann der Rest
local ORDER = { 3442, 3443, 3444, 3445, 3446, 3465, 3509, 3418, 3310, 3028, 3356 }

local function Selected()
    local chosen, byID = CharUebersichtDB.weekCurrencies or {}, {}
    for _, e in ipairs(CharUebersichtDB.currencyList or {}) do
        if e.id then byID[e.id] = e end
    end
    local list, seen = {}, {}
    for _, id in ipairs(ORDER) do
        if chosen[id] and byID[id] then
            list[#list + 1], seen[id] = byID[id], true
        end
    end
    for _, e in ipairs(CharUebersichtDB.currencyList or {}) do
        if e.id and chosen[e.id] and not seen[e.id] then
            list[#list + 1], seen[e.id] = e, true
        end
    end
    return list
end

function Draw()
    if not window then return end
    for i = 1, used.hover do hovers[i]:Hide() end
    for i = 1, used.text do texts[i]:Hide() end
    for i = 1, used.rect do rects[i]:Hide() end
    used.text, used.rect, used.hover = 0, 0, 0

    local s = ns.Settings()
    window:SetScale(s.weekZoom / 100)
    COL_W = s.weekColW
    ROW_H = math.max(s.weekRowH, s.weekSize + 4) -- die Schrift muss in die Zeile passen
    LABEL_W = math.max(200, math.floor(200 * s.weekSize / 13))

    local keys = ns.SortedKeys()
    local width = math.max(560, LABEL_W + #keys * COL_W + 24)
    local y, stripe = -TOP, 0
    local accent = { ns.Accent() }
    local now = time()

    local function Week(c)
        local week = c.week or {}
        -- Stand aus einer alten Saison: Wertung, Keys und Kammer nicht mehr zeigen
        if week.season and CharUebersichtDB.season and week.season ~= CharUebersichtDB.season then
            return { currency = week.currency, earned = week.earned, cap = week.cap, byEarned = week.byEarned,
                bestScore = week.bestScore, bestNumber = week.bestNumber }
        end
        if week.reset and now > week.reset then -- neue Woche: Stein und Kammer sind verfallen
            return { best = week.best, timed = week.timed, dur = week.dur, score = week.score, currency = week.currency,
                rating = week.rating, seasonRuns = week.seasonRuns, bestScore = week.bestScore, bestNumber = week.bestNumber,
                earned = week.earned, cap = week.cap, byEarned = week.byEarned, season = week.season }
        end
        return week
    end

    local function Line(label, value, icon, tip, labelWidth)
        stripe = stripe + 1
        local shade = stripe % 2 == 0 and 0.06 or 0.03
        Rect(12, y, width - 24, ROW_H, 1, 1, 1, shade)
        local x = 18
        if icon then
            Rect(x, y - math.floor((ROW_H - 14) / 2), 14, 14, nil, nil, nil, nil, icon)
            x = x + 20
        end
        Text(x, y, labelWidth or (LABEL_W - x), "LEFT", label)
        for i, key in ipairs(keys) do
            local c = CharUebersichtDB.chars[key]
            local w, cx = Week(c), 12 + LABEL_W + (i - 1) * COL_W
            local text, mark = value(w, c)
            if mark then
                -- erst das Symbol, immer an derselben Stelle, dann die Zahl: eine gerade Linie
                -- bei schmalen Spalten und grosser Schrift nach links ruecken, damit 4 Ziffern passen
                local need = 17 + math.ceil(s.weekSize * 2.4)
                local left = cx + math.max(2, math.min(math.floor(COL_W / 2) - 22, COL_W - need - 2))
                Rect(left, y - math.floor((ROW_H - 13) / 2), 13, 13, nil, nil, nil, nil, mark)
                Text(left + 17, y, COL_W - (left - cx) - 17, "LEFT", text):SetTextColor(1, 1, 1) -- Zahlen immer weiss
            else
                Text(cx, y, COL_W - 2, "CENTER", text):SetTextColor(1, 1, 1)
            end
            if tip then Hover(cx, y, COL_W - 2, function() tip(w) end) end
        end
        y = y - ROW_H
    end

    local function Head(title)
        local fs = Text(14, y - 2, LABEL_W, "LEFT", title)
        fs:SetTextColor(accent[1], accent[2], accent[3])
        y = y - ROW_H - 4
    end

    for i, key in ipairs(keys) do
        local c = CharUebersichtDB.chars[key]
        local col = c.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
        local fs = Text(12 + LABEL_W + (i - 1) * COL_W, y, COL_W - 2, "CENTER", c.name)
        if col then fs:SetTextColor(col.r, col.g, col.b) end
    end
    y = y - ROW_H - 2

    Line(L("Mythisch+ Wertung"), function(w)
        if not w.rating or w.rating <= 0 then return "|cff5a5a5a-|r" end
        return Rating(w.rating)
    end, nil, RatingTip)

    Line(L("Schlüsselstein"), function(w)
        if not w.keyMap then return "|cff5a5a5a-|r" end
        return (ABBR[w.keyMap] or Short(MapInfo(w.keyMap))) .. " +" .. (w.keyLevel or 0)
    end, nil, KeyTip)

    Head(L("Große Schatzkammer"))
    Line(L("Schlachtzüge"), function(w) return VaultText(w, "r") end, nil, function(w) VaultTip(w, "r", L("Schlachtzüge")) end)
    Line(L("Dungeons"), function(w) return VaultText(w, "d") end, nil, function(w) VaultTip(w, "d", L("Dungeons")) end)
    Line(L("Welt"), function(w) return VaultText(w, "w") end, nil, function(w) VaultTip(w, "w", L("Welt")) end)

    Head(L("Mythisch+ Dungeons"))
    for _, id in ipairs(CharUebersichtDB.seasonMaps or {}) do
        local name, icon = MapInfo(id)
        Line(name, function(w)
            local best = w.best and w.best[id]
            if not best then return "|cff5a5a5a-|r" end
            -- Farbe nach der Wertung dieses Dungeons
            return Paint("GetSpecificDungeonOverallScoreRarityColor", w.score and w.score[id], tostring(best))
        end, icon)
    end

    Head(L("Währungen"))
    local chosen = Selected()
    for _, e in ipairs(chosen) do
        local info = Call("C_CurrencyInfo", "GetCurrencyInfo", e.id)
        local quality = info and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info.quality or 1]
        local label = e.name
        if quality and quality.hex then label = quality.hex .. label .. "|r" end
        Line(label, function(w)
            local n = w.currency and w.currency[e.id]
            if not n then return "|cff5a5a5a-|r" end
            if AtCap(w, e.id) then return "|cffcc4444" .. n .. "|r", e.icon end
            if n == 0 then
                -- Wappen, von denen man noch nie eines bekommen hat: Strich
                local never = e.id >= 3442 and e.id <= 3446 and (w.earned and w.earned[e.id] or 0) == 0
                if never then return "|cff5a5a5a-|r" end
                return "|cff5a5a5a0|r", e.icon
            end
            return tostring(n), e.icon
        end, e.icon, function(w) CurrencyTip(w, e) end)
    end
    if #chosen == 0 then
        Text(18, y, width - 40, "LEFT", L("Noch keine ausgewählt: oben auf \"Währungen wählen\" klicken."))
        y = y - ROW_H
    end

    y = y - 8
    Text(14, y, width - 28, "LEFT", L("Werte vom letzten Einloggen des Charakters."), ns.fontSmall):SetTextColor(0.65, 0.65, 0.65)
    window:SetSize(width, -y + ROW_H + 8)
end

-- Auswahl der Waehrungen
local boxes = {}

local function DrawChooser()
    local child, y, n = chooser.child, 0, 0
    for _, b in ipairs(boxes) do b:Hide() end
    for _, e in ipairs(CharUebersichtDB.currencyList or {}) do
        n = n + 1
        local b = boxes[n]
        if not b then
            b = CreateFrame("Button", nil, child)
            b:SetSize(250, 20)
            b.box = b:CreateTexture(nil, "ARTWORK")
            b.box:SetSize(14, 14)
            b.box:SetPoint("LEFT", 0, 0)
            b.mark = b:CreateTexture(nil, "OVERLAY")
            b.mark:SetSize(8, 8)
            b.mark:SetPoint("CENTER", b.box, "CENTER")
            b.text = b:CreateFontString(nil, "OVERLAY")
            b.text:SetFontObject(ns.fontText)
            b.text:SetJustifyH("LEFT")
            b:SetScript("OnClick", function(self)
                if not self.id then return end
                local chosen = CharUebersichtDB.weekCurrencies or {}
                chosen[self.id] = not chosen[self.id] or nil
                CharUebersichtDB.weekCurrencies = chosen
                ns.ScanWeek()
                DrawChooser()
                Draw()
            end)
            boxes[n] = b
        end
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, y)
        b.id = e.id
        local r, g, bl = ns.Accent()
        b.box:SetColorTexture(0.2, 0.2, 0.21, 1)
        b.mark:SetColorTexture(r, g, bl, 1)
        b.box:SetShown(e.id ~= nil)
        b.mark:SetShown(e.id ~= nil and (CharUebersichtDB.weekCurrencies or {})[e.id] == true)
        b.text:ClearAllPoints()
        b.text:SetPoint("LEFT", e.id and 22 or 0, 0)
        b.text:SetText(e.id and e.name or e.header)
        if e.id then b.text:SetTextColor(1, 1, 1) else b.text:SetTextColor(r, g, bl) end
        b:Show()
        y = y - 22
    end
    child:SetSize(250, math.max(1, -y))
end

local function ToggleChooser()
    if not chooser then
        chooser = ns.Panel("CharUebersichtWeekChooser", 290, 440, L("Währungen wählen"))
        chooser:Hide()
        chooser.alpha = 1
        ns.ApplyTheme()
        local scroll = ns.ScrollFrame(chooser)
        scroll:SetPoint("TOPLEFT", 12, -34)
        scroll:SetPoint("BOTTOMRIGHT", -16, 10)
        chooser.child = CreateFrame("Frame", nil, scroll)
        chooser.child:SetSize(250, 1)
        scroll:SetScrollChild(chooser.child)
    end
    if chooser:IsShown() then return chooser:Hide() end
    Discover()
    ns.ScanWeek()
    DrawChooser()
    chooser:ClearAllPoints()
    chooser:SetPoint("TOPLEFT", window, "TOPRIGHT", 4, 0) -- rechts neben dem Fenster
    chooser:Show()
    chooser:Raise()
    Draw()
end

function ns.RefreshWeek()
    if window and window:IsShown() then Draw() end
end

function ns.OpenWeek()
    if not window then
        window = ns.Panel("CharUebersichtWeek", 900, 460, L("Meine Charaktere") .. "  -  " .. L("Wochencheck"))
        window:Hide()
        window.alpha = 1
        ns.ApplyTheme()
        local choose = ns.Button(window, L("Währungen wählen"), 140, ToggleChooser)
        choose:SetPoint("TOPRIGHT", -30, -2)
        window:SetScript("OnHide", function() if chooser then chooser:Hide() end end)
            end
    if window:IsShown() then return window:Hide() end
    if ns.Blocked() then return end
    Call("C_MythicPlus", "RequestMapInfo")
    Discover()
    ns.ScanWeek()
    Draw()
    window:Show()
    window:Raise()
end

-- Ereignisse: kurz sammeln, dann einmal lesen
local pending, discovered = false, false
local frame = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "WEEKLY_REWARDS_UPDATE", "CHALLENGE_MODE_MAPS_UPDATE",
    "CHALLENGE_MODE_COMPLETED", "CURRENCY_DISPLAY_UPDATE", "BAG_UPDATE_DELAYED", "PLAYER_LOGOUT" }) do
    pcall(frame.RegisterEvent, frame, event)
end
frame:SetScript("OnEvent", function(_, event)
    if not CharUebersichtDB or discovering then return end
    if event == "PLAYER_LOGOUT" then return ns.ScanWeek() end
    if event == "PLAYER_ENTERING_WORLD" then Call("C_MythicPlus", "RequestMapInfo") end
    if pending or (InCombatLockdown and InCombatLockdown()) then return end
    pending = true
    C_Timer.After(event == "PLAYER_ENTERING_WORLD" and 6 or 2, function()
        pending = false
        if not discovered and CurrentChar() then
            discovered = true
            Discover()
        end
        ns.ScanWeek()
        ns.RefreshWeek()
    end)
end)
