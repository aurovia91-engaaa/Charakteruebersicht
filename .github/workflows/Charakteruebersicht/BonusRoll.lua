-- Merkt sich pro Charakter, welche Gegenstaende schon per Bonuswurf gekommen sind
local _, ns = ...

local function Season()
    local id = C_SeasonInfo and C_SeasonInfo.GetCurrentDisplaySeasonID and C_SeasonInfo.GetCurrentDisplaySeasonID()
    return id and id > 0 and id or nil
end

-- Liste des Charakters; in einer neuen Saison faengt sie leer an
local function Rolled(c)
    local season = Season()
    if season and c.rolledSeason and c.rolledSeason ~= season then c.rolled = nil end
    if season then c.rolledSeason = season end
    c.rolled = c.rolled or {}
    return c.rolled
end

function ns.IsRolled(c, itemID)
    return Rolled(c)[itemID] == true
end

-- false statt nil: von Hand entfernte Haken holt der Abgleich nicht wieder
function ns.ToggleRolled(c, itemID)
    local rolled = Rolled(c)
    rolled[itemID] = not (rolled[itemID] == true)
end

-- Aeltere Wuerfe aus SimulationCraft und KeystoneLoot uebernehmen, falls installiert
function ns.ImportRolled()
    local season = Season()
    local function Add(c, itemID)
        if itemID and Rolled(c)[itemID] == nil then Rolled(c)[itemID] = true end
    end
    local simc = type(SimulationCraftDB) == "table" and SimulationCraftDB.char
    for _, c in pairs(CharUebersichtDB.chars) do
        local data = simc and c.name and c.realm and simc[c.name .. " - " .. c.realm]
        for _, roll in ipairs(data and data.bonusRolls or {}) do
            if roll.season == season then Add(c, roll.itemId) end
        end
    end
    local keystone = type(KeystoneLootCharDB) == "table" and KeystoneLootCharDB.voidcore
    local name, realm = UnitName("player"), GetRealmName()
    local own = name and realm and CharUebersichtDB.chars[name .. "-" .. realm]
    if keystone and own then
        for itemID, used in pairs(keystone) do
            if used == true then Add(own, itemID) end
        end
    end
end

local frame = CreateFrame("Frame")
pcall(frame.RegisterEvent, frame, "BONUS_ROLL_RESULT")
frame:SetScript("OnEvent", function(_, _, kind, link)
    if kind ~= "item" or type(link) ~= "string" or not CharUebersichtDB then return end
    local itemID = tonumber(link:match("item:(%d+)"))
    local name, realm = UnitName("player"), GetRealmName()
    local c = name and realm and CharUebersichtDB.chars[name .. "-" .. realm]
    if not (c and itemID) then return end
    Rolled(c)[itemID] = true
    if ns.RefreshPicker then ns.RefreshPicker() end
end)
ns.bonusFrame = frame
