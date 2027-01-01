local addonName = ...;

local gameType = (C_AddOns.GetAddOnMetadata(addonName, "X-GameType") or GetGameType()):lower();
-- yay for Blizzard's heavyhanded nonsense -.-
local guildInvitesRestricted = gameType == 'camelot';

local playerRealm = GetRealmName();

local BNInviteFriend = C_BattleNet and C_BattleNet.InviteFriend or BNInviteFriend;

---@class InviteOnWhisper: AceAddon, AceConsole-3.0, AceHook-3.0, NumyAceEvent-3.0
local IOW = LibStub('AceAddon-3.0'):NewAddon(addonName, 'AceConsole-3.0', 'AceHook-3.0', 'NumyAceEvent-3.0');

function IOW:OnInitialize()
    IOWDB = IOWDB or {};
    self.DB = IOWDB;
    self:InitDefaults();

    self.Config:Initialize();

    self:RegisterEvent("CHAT_MSG_BN_WHISPER", function(_, ...)
        local message = select(1, ...);
        local bnSenderID = select( 13, ...);
        self:HandleBnetWhisper(message, bnSenderID, false);
    end);
    self:RegisterEvent("CHAT_MSG_BN_WHISPER_INFORM", function(_, ...)
        local message = select(1, ...);
        local bnSenderID = select( 13, ...);
        self:HandleBnetWhisper(message, bnSenderID, true);
    end);
    self:RegisterEvent("CHAT_MSG_WHISPER", function(_, message, characterName, _)
        self:HandleWhisper(message, characterName, false);
    end);
    self:RegisterEvent("CHAT_MSG_WHISPER_INFORM", function(_, message, characterName, _)
        self:HandleWhisper(message, characterName, true);
    end);
    self:RegisterChatCommand('iow', function() self.Config:OpenConfig(); end);

    if guildInvitesRestricted then
        local function hidePopup(editBox)
            editBox:GetParent():Hide();
        end
        StaticPopupDialogs["IOWguildinvPopup"] = {
            text = "CTRL-C to copy guild invite command to invite %s",
            button1 = CLOSE,
            --- @param dialog StaticPopupTemplate
            --- @param data string
            OnShow = function(dialog, data)
                --- @type StaticPopupTemplate_EditBox
                local editBox = dialog.GetEditBox and dialog:GetEditBox() or dialog.editBox;
                editBox:SetScript('OnKeyUp', function(_, key)
                    AutoCompleteEditBox_OnKeyUp(editBox, key);
                    if (dialog.which == "IOWguildinvPopup") and IsControlKeyDown() and ((key == 'C') or (key == 'X')) then
                        dialog:Hide();
                    end
                end);
                editBox:SetMaxLetters(0);
                editBox:SetText(SLASH_GUILD_INVITE1 .. " " .. data);
                editBox:HighlightText();
            end,
            EditBoxOnEnterPressed = hidePopup,
            EditBoxOnEscapePressed = hidePopup,
            hasEditBox = true,
            editBoxWidth = 240,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3,
        };
    else
        StaticPopupDialogs["IOWguildinvPopup"] = {
            text = "Do you want to invite %s to your guild?",
            button1 = YES,
            button2 = NO,
            OnAccept = function(_, characterName)
                C_GuildInfo.Invite(characterName);
            end,
            OnCancel = function() end,
            timeout = 0,
            whileDead = true,
            hideOnEscape = true,
            preferredIndex = 3,
        };
    end

    StaticPopupDialogs["IOWgroupinvPopup"] = {
        text = "Do you want to invite %s to your party/raid?",
        button1 = YES,
        button2 = NO,
        OnAccept = function(_, characterNameOrPresenceID)
            if type(characterNameOrPresenceID) == "number" then
                BNInviteFriend(characterNameOrPresenceID);
            else
                C_PartyInfo.InviteUnit(characterNameOrPresenceID);
            end
        end,
        OnCancel = function() end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    };
end

function IOW:InitDefaults()
    local defaults = {
        ginv = {
            ginv = true,
            guildinv = true,
            ginvite = true
        },
        inv = {
            inv = true,
            invite = true
        },
        confirm = true,
        keywordMatchMiddle = true,
        triggerOutgoingGInv = true,
        triggerOutgoingInv = false,
    };

    for property, value in pairs(defaults) do
        if self.DB[property] == nil then
            self.DB[property] = value;
        end
    end
end

function IOW:HandleWhisper(message, characterName, outgoing)
    self:ProcessMessage(message, characterName, outgoing);
end

function IOW:GetCharacterNameFromPresenceID(presenceID)
    if issecretvalue and issecretvalue(presenceID) then return end
    local accountInfo = C_BattleNet.GetAccountInfoByID(presenceID);
    if accountInfo and accountInfo.gameAccountInfo and accountInfo.gameAccountInfo.characterName then
        if accountInfo.gameAccountInfo.wowProjectID == WOW_PROJECT_CAMELOT then
            return accountInfo.gameAccountInfo.characterName, accountInfo.gameAccountInfo.gameAccountID;
        elseif  accountInfo.gameAccountInfo.realmName then
            return accountInfo.gameAccountInfo.characterName .. '-' .. accountInfo.gameAccountInfo.realmName, accountInfo.gameAccountInfo.gameAccountID;
        end
    end
end

---@param message string
---@param outgoing boolean
---@param presenceID number?
function IOW:HandleBnetWhisper(message, presenceID, outgoing)
    local characterName, gameAccountID = self:GetCharacterNameFromPresenceID(presenceID);
    if characterName and gameAccountID then
        self:ProcessMessage(message, characterName, outgoing, gameAccountID);
    end
end

---@param message string
---@param name string
---@param outgoing boolean
---@param presenceID number?
function IOW:ProcessMessage(message, name, outgoing, presenceID)
    if issecretvalue and issecretvalue(message) then return end
    message = message:lower():trim();
    local characterName, realmName = string.split("-", name, 2);
    if gameType ~= "camelot" and realmName and realmName ~= playerRealm and realmName ~= "" then
        characterName = characterName .. "-" .. realmName;
    end
    if self.DB.ginv[message] and (not outgoing or self.DB.triggerOutgoingGInv) then
        local dialog = StaticPopup_Show("IOWguildinvPopup", characterName, nil, characterName);
        if (dialog) then
            dialog.data = characterName;
        end

        return;
    elseif self.DB.inv[message] and (not outgoing or self.DB.triggerOutgoingInv) then
        if self.DB.confirm then
            local dialog = StaticPopup_Show("IOWgroupinvPopup", characterName);
            if (dialog) then
                dialog.data = presenceID or characterName;
            end
        else
            self:Print("Trying to invite " .. characterName .. " to your party/raid");
            if presenceID then
                BNInviteFriend(presenceID);
            else
                C_PartyInfo.InviteUnit(characterName);
            end
        end

        return;
    end

    if self.DB.keywordMatchMiddle then
        local found = false;
        message = ' ' .. message .. ' ';
        -- wrapping spaces around message, so that it starts and ends with a non alphabetical letter
        for phrase in pairs(self.DB.ginv) do
            if (not outgoing) and message:find('[^A-z]' .. phrase:lower():trim() .. '[^A-z]') then
                local dialog = StaticPopup_Show("IOWguildinvPopup", characterName, nil, characterName);
                if (dialog) then
                    found = true;
                    dialog.data = characterName;
                end

                break;
            end
        end

        if not found then
            for phrase in pairs(self.DB.inv) do
                if (not outgoing) and message:find('[^A-z]' .. phrase:lower():trim() .. '[^A-z]') then
                    local dialog = StaticPopup_Show("IOWgroupinvPopup", characterName);
                    if (dialog) then
                        found = true;
                        dialog.data = presenceID or characterName;
                    end

                    break;
                end
            end
        end

        if found then
            self:Print("An invite keyword was found in the whisper you received. Type \"/iow\" and disable 'Smart Match' if you don't want long whispers to trigger an invite.");
            if not self.DB.confirm then
                self:Print("The confirmation dialog cannot be disabled when Smart Match got triggered");
            end
        end
    end
end
