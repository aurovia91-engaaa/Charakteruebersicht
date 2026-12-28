-- Symbol an der Minimap (ohne fremde Bibliotheken)
local _, ns = ...
local L = ns.L
local ICON = "Interface\\AddOns\\Charakteruebersicht\\katze.tga"

local function Place(b, angle)
    local radius = Minimap:GetWidth() / 2 + 8
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function Create()
    local b = CreateFrame("Button", "MeineCharaktereMinimapButton", Minimap)
    b:SetSize(33, 28) -- Seitenverhaeltnis wie das Bild
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp")
    b:RegisterForDrag("LeftButton")

    -- ganzes Bild, ohne runden Rahmen
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetAllPoints()

    b:SetScript("OnClick", function() CharUebersicht_Toggle() end)
    -- Mit gedrueckter Maustaste um die Karte ziehen
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local x, y = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            local angle = math.atan2(y / scale - my, x / scale - mx)
            CharUebersichtDB.minimapAngle = angle
            Place(self, angle)
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText(L("Meine Charaktere"))
        GameTooltip:AddLine(L("Klicken: öffnen"), 1, 1, 1)
        GameTooltip:AddLine(L("Ziehen: verschieben"), 1, 1, 1)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)

    Place(b, CharUebersichtDB.minimapAngle or math.rad(200))
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
    CharUebersichtDB = CharUebersichtDB or {}
    Create()
end)
