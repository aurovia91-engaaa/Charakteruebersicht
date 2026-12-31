-- Erhaltene Items aus "Braucht noch" streichen, Fenster bei Kampfbeginn schliessen
local _, ns = ...
local L = ns.L

local TRACK = {
    Abenteurer = 1, Adventurer = 1, Veteran = 2, Champion = 3,
    Held = 4, Hero = 4, Mythos = 5, Myth = 5,
}
-- Schwierigkeit im Eintrag -> noetiger Pfad und, ersatzweise, niedrigste Stufe
local MODE = {
    LFR = { 2, 279 }, Normal = { 3, 292 }, HC = { 4, 305 }, Mythisch = { 5, 318 }, Mythic = { 5, 318 },
}

local function WantedItem(c, slot)
    local link = c.wish and c.wish[slot]
    local mode, level = (c.needs[slot] or ""):match("%((%a+) (%d+)%)")
    if not link or not MODE[mode] then return end -- selbst getippt: nie anfassen
    return tonumber(link:match("item:(%d+)")), MODE[mode], tonumber(level)
end

-- Reicht das gefundene Teil fuer den Wunsch?
local function GoodEnough(link, mode, level)
    local ilvl = C_Item.GetDetailedItemLevelInfo(link)
    if level >= 344 then return ilvl ~= nil and ilvl >= 344 end
    local info = C_Item.GetItemUpgradeInfo and C_Item.GetItemUpgradeInfo(link)
    local track = info and TRACK[info.trackString or ""]
    if track then return track >= mode[1] end
    return ilvl ~= nil and ilvl >= mode[2]
end

-- Sucht angelegt und in den Taschen nur nach den gewuenschten Kennungen
local function Owned(wanted)
    local links = {}
    local function Add(link)
        if link and wanted[tonumber(link:match("item:(%d+)"))] then links[#links + 1] = link end
    end
    for slot = 1, 17 do Add(GetInventoryItemLink("player", slot)) end
    if C_Container then
        local ItemID = C_Container.GetContainerItemID
        for bag = 0, 5 do
            for i = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
                -- erst die Nummer pruefen, den Link nur bei Treffern holen
                if not ItemID or wanted[ItemID(bag, i)] then Add(C_Container.GetContainerItemLink(bag, i)) end
            end
        end
    end
    return links
end

function ns.RemoveObtained()
    if not (CharUebersichtDB and ns.Settings().autoRemove) then return end
    local name, realm = UnitName("player"), GetRealmName()
    local c = name and realm and CharUebersichtDB.chars[name .. "-" .. realm]
    if not c or not next(c.needs or {}) then return end
    local wanted, wishes = {}, {}
    for _, slot in ipairs(ns.SLOTS) do
        local id, mode, level = WantedItem(c, slot[1])
        if id then
            wanted[id] = true
            wishes[#wishes + 1] = { slot = slot[1], id = id, mode = mode, level = level }
        end
    end
    if #wishes == 0 then return end
    local links, changed = Owned(wanted), false
    for _, wish in ipairs(wishes) do
        for i, link in ipairs(links) do
            if tonumber(link:match("item:(%d+)")) == wish.id and GoodEnough(link, wish.mode, wish.level) then
                print(L("|cffffd100Meine Charaktere:|r ") .. L("Erhalten und gestrichen: ") .. c.needs[wish.slot])
                c.needs[wish.slot], c.wish[wish.slot] = nil, nil
                if c.plan then c.plan[wish.slot] = nil end
                c.notesUpdated = time()
                table.remove(links, i) -- ein Teil erfuellt nur einen Wunsch
                changed = true
                break
            end
        end
    end
    if changed then
        if ns.Refresh then ns.Refresh() end
        if ns.RefreshPicker then ns.RefreshPicker() end
    end
end

function ns.CloseAll()
    for _, name in ipairs({ "CharUebersichtFrame", "CharUebersichtPicker", "CharUebersichtIO",
        "CharUebersichtOptions", "CharUebersichtWeek", "CharUebersichtWeekChooser" }) do
        local f = _G[name]
        if f and f:IsShown() then f:Hide() end
    end
end

local frame = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED" }) do
    frame:RegisterEvent(event)
end
local skipped = false -- im Kampf wird nichts durchsucht, sondern danach einmal
frame:SetScript("OnEvent", function(_, event)
    if not CharUebersichtDB then return end
    if event == "PLAYER_REGEN_DISABLED" then
        if ns.Settings().blockCombat then ns.CloseAll() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if skipped then
            skipped = false
            ns.RemoveObtained()
        end
    elseif InCombatLockdown and InCombatLockdown() then
        skipped = true
    else
        ns.RemoveObtained()
    end
end)
