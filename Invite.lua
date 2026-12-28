-- Gruppeneinladungen von Gilde und Freunden (auch Battle.net) automatisch annehmen
local _, ns = ...

local function Hidden(value)
    return issecretvalue and issecretvalue(value) and true or false
end

-- "Name-Server" ohne Leerzeichen; ohne Server ist der eigene gemeint
local function Full(name, realm)
    if type(name) ~= "string" or Hidden(name) or name == "" then return nil end
    local short, server = name:match("^([^%-]+)%-(.+)$")
    if short then name, realm = short, server end
    if not realm or realm == "" then realm = GetNormalizedRealmName and GetNormalizedRealmName() or GetRealmName() end
    return name .. "-" .. (realm or ""):gsub("[%s%-]", "")
end

-- Ersatz ueber den Namen, falls das Spiel keine Spieler-Kennung mitschickt
local function GuildByName(who)
    if not (who and GetNumGuildMembers and GetGuildRosterInfo) then return false end
    for i = 1, GetNumGuildMembers() do
        if Full((GetGuildRosterInfo(i))) == who then return true end
    end
    return false
end

local function FriendByName(who)
    if not who then return false end
    local list = C_FriendList
    if list and list.GetNumFriends and list.GetFriendInfoByIndex then
        for i = 1, list.GetNumFriends() do
            local info = list.GetFriendInfoByIndex(i)
            if info and Full(info.name) == who then return true end
        end
    end
    if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendNumGameAccounts then
        for i = 1, BNGetNumFriends() do
            for j = 1, C_BattleNet.GetFriendNumGameAccounts(i) do
                local game = C_BattleNet.GetFriendGameAccountInfo(i, j)
                if game and Full(game.characterName, game.realmName) == who then return true end
            end
        end
    end
    return false
end

local function InGuild(guid)
    if not guid then return false end
    if IsPlayerInGuildFromGUID and IsPlayerInGuildFromGUID(guid) then return true end
    return IsGuildMember and IsGuildMember(guid) and true or false
end

local function IsFriend(guid)
    if not guid then return false end
    if C_FriendList and C_FriendList.IsFriend and C_FriendList.IsFriend(guid) then return true end
    if C_BattleNet then
        local account = C_BattleNet.GetAccountInfoByGUID and C_BattleNet.GetAccountInfoByGUID(guid)
        if account and account.isFriend then return true end
        -- liefert nur fuer Spielkonten etwas, die Battle.net dir zeigen darf, also Freunde
        if C_BattleNet.GetGameAccountInfoByGUID and C_BattleNet.GetGameAccountInfoByGUID(guid) then return true end
    end
    return false
end

-- In der Warteschlange der Gruppensuche nicht annehmen, sonst fliegt man aus ihr raus
local function Queued()
    if not GetLFGMode then return false end
    for category = 1, NUM_LE_LFG_CATEGORYS or 6 do
        if GetLFGMode(category) then return true end
    end
    return false
end

-- Das Fenster von Blizzard schliessen, ohne dass es dabei ablehnt
local function ClosePopup()
    for i = 1, STATICPOPUP_NUMDIALOGS or 4 do
        local popup = _G["StaticPopup" .. i]
        if popup and popup:IsShown() and (popup.which == "PARTY_INVITE" or popup.which == "PARTY_INVITE_XREALM") then
            popup.inviteAccepted = 1
            StaticPopup_Hide(popup.which)
        end
    end
    if LFGInvitePopup and LFGInvitePopup:IsShown() and StaticPopupSpecial_Hide then
        StaticPopupSpecial_Hide(LFGInvitePopup)
    end
end

local frame = CreateFrame("Frame")
pcall(frame.RegisterEvent, frame, "PARTY_INVITE_REQUEST")
pcall(frame.RegisterEvent, frame, "GROUP_ROSTER_UPDATE")
local cleanUp = false -- nach dem Annehmen das Fenster noch einmal wegraeumen
frame:SetScript("OnEvent", function(_, event, name, ...)
    if event == "GROUP_ROSTER_UPDATE" then
        if cleanUp then
            cleanUp = false
            ClosePopup()
        end
        return
    end
    if not CharUebersichtDB then return end
    -- die Spieler-Kennung unter allen Angaben suchen, egal an welcher Stelle sie steht
    local guid
    for i = 1, select("#", ...) do
        local value = select(i, ...)
        if not Hidden(value) and type(value) == "string" and value:match("^Player%-") then
            guid = value
            break
        end
    end
    if (IsInGroup and IsInGroup()) or Queued() then return end
    local settings, who = ns.Settings(), Full(name)
    if not ((settings.inviteGuild and (InGuild(guid) or GuildByName(who)))
        or (settings.inviteFriends and (IsFriend(guid) or FriendByName(who)))) then
        return
    end
    AcceptGroup() -- still, ohne Meldung im Chat
    cleanUp = true
    ClosePopup()
    if C_Timer then C_Timer.After(0, ClosePopup) end -- falls das Fenster erst danach aufgeht
end)
ns.inviteFrame = frame
