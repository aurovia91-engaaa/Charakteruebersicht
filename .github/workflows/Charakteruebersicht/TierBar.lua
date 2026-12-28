-- Schmale Leiste rechts am Beutefenster mit den fuenf Tier-Set-Teilen der Klasse
local _, ns = ...
local L = ns.L

-- Kennung des Kopfteils je Klasse (Saison 2); die anderen Teile liegen direkt daneben
local HEAD = { 271456, 271465, 271492, 271510, 271555, 271474, 271483, 271564, 271546, 271519, 271528, 271537, 271501 }
-- Platz, Abstand zur Kopf-Kennung, Boss mit der passenden Marke
local PIECES = {
    { slot = 1, offset = 0, boss = "Die Zwillingsfänge" },
    { slot = 3, offset = -2, boss = "Die verirrten Entdecker" },
    { slot = 5, offset = 3, boss = "Vashnik der Bösartige" },
    { slot = 10, offset = 1, boss = "Eingeschlossene Wächter" },
    { slot = 7, offset = -1, boss = "Sszorak" },
}

function ns.TierItems(classID)
    local head, list = HEAD[classID or 0], {}
    if not head then return list end
    for _, piece in ipairs(PIECES) do
        list[#list + 1] = { itemID = head + piece.offset, slot = piece.slot, boss = piece.boss }
    end
    return list
end

-- angelegt, oder beim eingeloggten Charakter auch in Taschen und Bank
local function Owns(c, key, piece)
    local equipped = c.equip and c.equip[piece.slot]
    if equipped and equipped.link and tonumber(equipped.link:match("item:(%d+)")) == piece.itemID then return true end
    local name, realm = UnitName("player"), GetRealmName()
    if name and realm and key == name .. "-" .. realm and C_Item.GetItemCount then
        return (C_Item.GetItemCount(piece.itemID, true) or 0) > 0
    end
    return false
end

local bar

local function IsOpen()
    return CharUebersichtDB.tierOpen ~= false
end

local function Resize()
    local open = IsOpen()
    local count = 0
    for _, button in ipairs(bar.icons) do
        button:SetShown(open and button.piece ~= nil)
        if button.piece then count = count + 1 end
    end
    bar.arrow:SetNormalTexture(open and "Interface\\Buttons\\Arrow-Up-Up" or "Interface\\Buttons\\Arrow-Down-Up")
    bar:SetHeight(open and (76 + count * 42) or 70)
end

local function Tooltip(self)
    local piece = self.piece
    if not piece then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    -- Teil in der gewaehlten Aufwertung: Werte und Set-Bonus zeigt das Spiel selbst
    local item = { itemID = piece.itemID }
    local link = ns.UpgradedLink(item, bar.level, bar.rank, bar.track)
    GameTooltip:SetHyperlink(link or ("item:" .. piece.itemID))
    if link then ns.FixRankLine(GameTooltip, bar.rank) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L("Marke von: ") .. L(piece.boss) .. L(" (oder Ula'tek)"), 1, 0.82, 0)
    if self.check:IsShown() then GameTooltip:AddLine(L("Hast du schon."), 0.1, 0.9, 0.2) end
    GameTooltip:Show()
end

local function Build(parent)
    bar = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    bar:SetPoint("TOPLEFT", parent, "TOPRIGHT", 2, 0)
    bar:SetWidth(54)
    ns.Skin(bar, 0.05, 0.05, 0.06, 0.97)

    local head = CreateFrame("Frame", nil, bar)
    head:SetSize(32, 32)
    head:SetPoint("TOP", 0, -8)
    local token = head:CreateTexture(nil, "ARTWORK")
    token:SetAllPoints()
    token:SetAtlas("CreationCatalyst-32x32")
    head:EnableMouse(true)
    head:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L("Tier-Set"))
        GameTooltip:AddLine(L("Aus den Marken im Raid oder über den Katalysator."), 1, 1, 1)
        GameTooltip:Show()
    end)
    head:SetScript("OnLeave", function() GameTooltip:Hide() end)

    bar.arrow = CreateFrame("Button", nil, bar)
    bar.arrow:SetSize(20, 20)
    bar.arrow:SetPoint("TOP", 0, -44)
    bar.arrow:SetScript("OnClick", function()
        CharUebersichtDB.tierOpen = not IsOpen()
        Resize()
    end)

    bar.icons = {}
    for i = 1, #PIECES do
        local button = CreateFrame("Button", nil, bar)
        button:SetSize(34, 34)
        button:SetPoint("TOP", 0, -72 - (i - 1) * 42)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetAllPoints()
        button.check = button:CreateTexture(nil, "OVERLAY")
        button.check:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
        button.check:SetSize(18, 18)
        button.check:SetPoint("TOPLEFT", -7, 7)
        button:SetScript("OnEnter", Tooltip)
        button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        bar.icons[i] = button
    end
    return bar
end

function ns.UpdateTierBar(parent, c, key, classID, level, rank, track)
    local on = ns.Settings().showTier
    local items = on and ns.TierItems(classID) or {}
    if parent.SetClampRectInsets then parent:SetClampRectInsets(0, #items > 0 and 56 or 0, 0, -28) end
    if #items == 0 then
        if bar then bar:Hide() end
        return
    end
    if not bar then Build(parent) end
    bar.level, bar.rank, bar.track = level, rank, track
    for i, button in ipairs(bar.icons) do
        local piece = items[i]
        button.piece = piece
        if piece then
            if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(piece.itemID) end
            button.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(piece.itemID) or 134400)
            button.check:SetShown(Owns(c, key, piece))
        end
    end
    Resize()
    bar:Show()
    return bar
end
