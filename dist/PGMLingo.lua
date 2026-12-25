-- ============================================================================
-- PGM LINGO WoW v10.4 — TRADUCTEUR TEMPS REEL (MODE RAPIDE GTX + IA GEMINI)
-- - 100% integre dans la vraie boite de chat officielle de World of Warcraft
-- - ZERO TAINT (hooksecurefunc + FontStringContainer + protection Secret Values)
-- - Respect des onglets de chat (Journal de combat, onglets persos)
-- - Glossaire WoW (Fear, Sheep, Sap, Kick, HR, SR, LOS, Pat, Po/Pa/Pc...)
-- - Prefixe "!message" pour envoyer en brut (0 ms sans traduction)
-- - Conforme structure CurseForge (scope local propre, zero pollution _G)
-- ============================================================================

local ADDON_NAME, ns = ...

-- Protection WoW 1.15.9 / 12.0+ (Secret Values en BG, Raid et Combat) :
-- Ne JAMAIS comparer, concatener ou parser une valeur secrete renvoyee par Blizzard !
local _issecretvalue = issecretvalue
local _canaccessvalue = canaccessvalue
local function IsSecret(val)
    if val == nil then return false end
    if _issecretvalue and _issecretvalue(val) then return true end
    if _canaccessvalue and not _canaccessvalue(val) then return true end
    return false
end

PGMLingoWoWDB = PGMLingoWoWDB or {}
if PGMLingoWoWDB.mode == nil or PGMLingoWoWDB.mode == "GOOGLE" then PGMLingoWoWDB.mode = "AI" end
if not PGMLingoWoWDB.readLang then PGMLingoWoWDB.readLang = "FR" end
if PGMLingoWoWDB.outEnabled == nil then PGMLingoWoWDB.outEnabled = true end
if not PGMLingoWoWDB.outMode then PGMLingoWoWDB.outMode = "AUTO" end
if not PGMLingoWoWDB.defaultOutLang then PGMLingoWoWDB.defaultOutLang = "EN" end
if not PGMLingoWoWDB.engine then PGMLingoWoWDB.engine = "FAST" end
PGMLingoWoWDB.channelOverrides = PGMLingoWoWDB.channelOverrides or {}
if not PGMLingoWoWDB.rpStyle then PGMLingoWoWDB.rpStyle = "NONE" end
if type(PGMLingoWoWDB.rpChannels) ~= "table" then
    PGMLingoWoWDB.rpChannels = { SAY = true, GUILD = true, PARTY = true, RAID = true, WHISPER = true, PUBLIC = false }
end
if not PGMLingoWoWDB.secretLang then PGMLingoWoWDB.secretLang = "NONE" end
if PGMLingoWoWDB.secretKey == nil then PGMLingoWoWDB.secretKey = "" end
if type(PGMLingoWoWDB.secretChannels) ~= "table" then
    PGMLingoWoWDB.secretChannels = { GUILD = true, PARTY = true, RAID = true, SAY = true, WHISPER = true, PUBLIC = false }
end

local RestoreNativeWoWChatHistory
local RefreshNativeMiniBar
local RefreshOptionsWindow
local ToggleOptionsWindow
local OpenOptionsOnTab
local GetActiveChannelKey
local GetShortChannelLabel

local function GetChannelGroupForFilter(chKey)
    if not chKey or chKey == "" then return "SAY" end
    if chKey == "GUILD" or chKey == "OFFICER" then return "GUILD" end
    if chKey == "PARTY" or chKey == "PARTY_LEADER" or chKey == "INSTANCE_CHAT" or chKey == "INSTANCE_CHAT_LEADER" then return "PARTY" end
    if chKey == "RAID" or chKey == "RAID_LEADER" or chKey == "RAID_WARNING" then return "RAID" end
    if string.sub(chKey, 1, 8) == "WHISPER:" then return "WHISPER" end
    if string.sub(chKey, 1, 8) == "CHANNEL:" then return "PUBLIC" end
    return "SAY"
end

local NUM_CELLS = 227
local HOLD_TIME = 0.045

local msgQueue = {}
local seqId = 2
local currentHold = 0
local isTransmitting = false
local hookedAddMessage = {}
local hookedTransform = {}
local hookedEditBoxes = {}
local censorBeforeLines = nil
local secretChatUntil = 0
local lastSecretVisualState = false

local function IsInRestrictedPvPInstance()
    if not IsInInstance then return false end
    local ok, inInst, instType = pcall(IsInInstance)
    if not ok or not inInst then return false end
    return (instType == "pvp" or instType == "arena")
end

local function IsNativeSecretChatModeActive()
    if IsInRestrictedPvPInstance() then return true end
    if secretChatUntil > 0 and GetTime() < secretChatUntil then return true end
    return false
end

local awaitingAIPaste = false
local readyToSendTranslated = false
local outgoingLockUntil = 0
local outgoingFallbackAt = 0
local outgoingPendingRawText = nil
local outgoingPendingEditBox = nil
local outgoingSavedLinks = {}

-- Mots universels / ultra-courts envoyes en 0 ms natif sans JAMAIS passer par le traducteur !
local INSTANT_PASSTHROUGH_WORDS = {
    ["gg"] = true, ["ggwp"] = true, ["ty"] = true, ["thx"] = true, ["tyvm"] = true,
    ["np"] = true, ["yw"] = true, ["ok"] = true, ["okay"] = true, ["k"] = true, ["kk"] = true,
    ["lol"] = true, ["lmao"] = true, ["rofl"] = true, ["mdr"] = true, ["ptdr"] = true,
    ["xd"] = true, ["haha"] = true, ["hahaha"] = true, ["hehe"] = true, ["gz"] = true,
    ["gratz"] = true, ["rip"] = true, ["r.i.p"] = true, ["r.i.p."] = true, ["afk"] = true,
    ["brb"] = true, ["oom"] = true, ["inv"] = true, ["invite"] = true, ["inc"] = true,
    ["go"] = true, ["gogogo"] = true, ["pull"] = true, ["wipe"] = true, ["r"] = true,
    ["ready"] = true, ["yes"] = true, ["no"] = true, ["yup"] = true, ["nope"] = true,
    ["yep"] = true, ["hi"] = true, ["hey"] = true, ["yo"] = true, ["wb"] = true,
    ["bb"] = true, ["cya"] = true, ["gl"] = true, ["hf"] = true, ["glhf"] = true,
    ["wp"] = true, ["ez"] = true, ["mb"] = true, ["sry"] = true, ["sorry"] = true,
    ["wtf"] = true, ["omg"] = true, ["nice"] = true, ["gj"] = true, ["res"] = true,
    ["rez"] = true, ["buff"] = true, ["sum"] = true, ["hs"] = true, ["dc"] = true,
    ["lag"] = true, ["re"] = true, ["omw"] = true, ["lfg"] = true, ["lfm"] = true,
    ["wtb"] = true, ["wts"] = true, ["wtt"] = true, ["ploc"] = true, ["lo"] = true,
    ["plop"] = true, ["o/"] = true, ["\\o"] = true, ["<3"] = true, ["^^"] = true,
    [":)"] = true, [";)"] = true, [":d"] = true, [":p"] = true, ["+1"] = true, ["+2"] = true,
    ["fear"] = true, ["sheep"] = true, ["poly"] = true, ["sap"] = true, ["kick"] = true,
    ["stun"] = true, ["taunt"] = true, ["los"] = true, ["pat"] = true, ["adds"] = true,
    ["add"] = true, ["boss"] = true, ["mana"] = true, ["heal"] = true, ["tank"] = true,
    ["dps"] = true, ["bop"] = true, ["di"] = true, ["innerv"] = true, ["cd"] = true,
    ["cds"] = true, ["lust"] = true, ["bl"] = true, ["hero"] = true, ["kite"] = true,
    ["root"] = true, ["banish"] = true, ["shackle"] = true, ["dispel"] = true,
    ["decurse"] = true, ["cleanse"] = true, ["purge"] = true, ["tranq"] = true,
    ["brez"] = true, ["cr"] = true, ["ss"] = true, ["wb"] = true, ["wcb"] = true,
    ["hr"] = true, ["sr"] = true, ["g2g"] = true, ["mt"] = true, ["ot"] = true,
    ["rl"] = true, ["ml"] = true, ["bis"] = true, ["ubrs"] = true, ["lbrs"] = true,
    ["strat"] = true, ["scholo"] = true, ["brd"] = true, ["mc"] = true, ["bwl"] = true,
    ["aq"] = true, ["zg"] = true, ["ony"] = true, ["naxx"] = true
}

local function ShouldSendInstantlyWithoutTranslation(rawText)
    if not rawText or rawText == "" then return true end
    if string.sub(rawText, 1, 1) == "/" then return true end

    -- Retirer les liens WoW (objets, quetes, sorts) pour verifier le texte restant
    local plain = string.gsub(rawText, "|c%x%x%x%x%x%x%x%x|H[^|]+|h.-|h|r", " ")
    plain = string.gsub(plain, "|cn[^:]+:|H[^|]+|h.-|h|r", " ")
    plain = string.gsub(plain, "|H[^|]+|h.-|h", " ")
    plain = string.gsub(plain, "^%s*(.-)%s*$", "%1")

    -- Si le message ne contenait qu'un lien d'objet/quete ou des espaces -> envoi 0 ms !
    if plain == "" then return true end

    local lowerFull = string.lower(plain)
    if INSTANT_PASSTHROUGH_WORDS[lowerFull] then return true end

    -- Si tous les mots du message sont dans la liste universelle (ex: "gg ty!", "ok go", "ty !") -> 0 ms !
    local allUniversal = true
    local wordCount = 0
    for token in string.gmatch(lowerFull, "%S+") do
        local stripped = string.gsub(token, "^[%p]+", "")
        stripped = string.gsub(stripped, "[%p]+$", "")
        if stripped ~= "" then
            wordCount = wordCount + 1
            if not INSTANT_PASSTHROUGH_WORDS[stripped] and not INSTANT_PASSTHROUGH_WORDS[token] then
                allUniversal = false
                break
            end
        end
    end
    if wordCount > 0 and allUniversal then return true end

    -- Si moins de 2 lettres (chiffres, +1, ???, :), ...) -> 0 ms !
    local lettersOnly = string.gsub(plain, "[^%a\192-\255]", "")
    if string.len(lettersOnly) < 2 then return true end

    return false
end

local function ShieldOutgoingWoWLinks(rawText)
    outgoingSavedLinks = {}
    if not rawText or not string.find(rawText, "|H", 1, true) then
        return rawText
    end
    local function saveAndStrip(fullMatch)
        local bracketText = string.match(fullMatch, "|h(.-)|h")
        if bracketText and bracketText ~= "" then
            outgoingSavedLinks[bracketText] = fullMatch
            return bracketText
        end
        return fullMatch
    end
    -- Capturer les liens complets colores (quetes, objets, sorts, recettes) pour eviter que SendInput n'echappe les '|' en '||'
    local s = string.gsub(rawText, "|c%x%x%x%x%x%x%x%x|H[^|]+|h.-|h|r", saveAndStrip)
    s = string.gsub(s, "|cn[^:]+:|H[^|]+|h.-|h|r", saveAndStrip)
    s = string.gsub(s, "|H[^|]+|h.-|h", saveAndStrip)
    return s
end

local function RestoreOutgoingWoWLinks(translatedText)
    if not translatedText or not next(outgoingSavedLinks) then
        return translatedText
    end
    local res = translatedText
    for bracketText, fullLink in pairs(outgoingSavedLinks) do
        local escaped = string.gsub(bracketText, "([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
        res = string.gsub(res, escaped, function() return fullLink end, 1)
    end
    outgoingSavedLinks = {}
    return res
end

local function SetTexColor(tex, r, g, b, a)
    if tex.SetColorTexture then
        tex:SetColorTexture(r, g, b, a or 1)
    else
        tex:SetTexture(r, g, b, a or 1)
    end
end

local function SetCellNibbles(cellTex, nR, nG, nB)
    local r = (math.max(0, math.min(15, math.floor(nR or 0))) * 17) / 255
    local g = (math.max(0, math.min(15, math.floor(nG or 0))) * 17) / 255
    local b = (math.max(0, math.min(15, math.floor(nB or 0))) * 17) / 255
    SetTexColor(cellTex, r, g, b, 1)
end

-- ============================================================================
-- 1. COMPATIBILITE ADDONS & VISIBILITE ZERO-TAINT (FontStringContainer Alpha)
-- ============================================================================

local function SetChatFrameTextHidden(cf, hide)
    if not cf then return end
    if cf.IsForbidden and cf:IsForbidden() then return end
    local fsc = cf.FontStringContainer
    if fsc and fsc.SetAlpha and fsc.GetAlpha then
        local targetAlpha = hide and 0 or 1
        local ok, curAlpha = pcall(fsc.GetAlpha, fsc)
        if ok and (not IsSecret(curAlpha)) and type(curAlpha) == "number" and math.abs(curAlpha - targetAlpha) > 0.01 then
            pcall(fsc.SetAlpha, fsc, targetAlpha)
        end
    end
end

local function SyncAllChatFramesTextVisibility(forceShowAll)
    local aiOn = (not forceShowAll) and (PGMLingoWoWDB.mode == "AI")
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local cf = _G["ChatFrame" .. i]
        if cf then
            local shouldHide = aiOn and (i ~= 2) and (not cf.isCombatLog) and (i == 1 or (cf.isDocked and true or false))
            SetChatFrameTextHidden(cf, shouldHide)
        end
    end
end

local function EnsureChatFrameVisibleNonDestructive()
    -- Ne JAMAIS forcer SetAlpha sur les fonds/boutons Blizzard : ElvUI, Prat ou Leatrix Plus
    -- peuvent les cacher volontairement ! On synchronise uniquement FontStringContainer.
    SyncAllChatFramesTextVisibility(PGMLingoWoWDB.mode ~= "AI")
end

-- ============================================================================
-- 2. DETECTION GEOMETRIQUE REELLE : NE MASQUE QUE SI UNE FENETRE CHEVAUCHE LE CHAT
-- ============================================================================

local OVERLAP_CANDIDATE_FRAMES = {
    "DropDownList1", "DropDownList2", "DropDownList3",
    "GameMenuFrame", "SettingsPanel", "InterfaceOptionsFrame",
    "ChatConfigFrame", "WorldMapFrame", "EditModeManagerFrame",
    "ColorPickerFrame", "StaticPopup1", "StaticPopup2",
    "QuestLogFrame", "QuestMapFrame", "FriendsFrame", "GuildFrame",
    "SpellBookFrame", "CharacterFrame", "AuctionFrame", "AuctionHouseFrame",
    "MailFrame", "BankFrame", "MerchantFrame", "TradeFrame", "PGMLingoOptionsFrame"
}

local function GetChatFrameIndex(cf)
    if not cf then return nil end
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        if _G["ChatFrame" .. i] == cf then
            return i
        end
    end
    return nil
end

local function IsTranslatableDockedFrame(cf, idx)
    if not cf then return false end
    idx = idx or GetChatFrameIndex(cf)
    if not idx or idx == 2 then return false end -- Toujours exclure ChatFrame2 (Journal de combat)
    if cf.isCombatLog then return false end
    if idx == 1 then return true end
    -- Dans WoW Classic/Retail, cf.isDocked contient l'index numerique de l'onglet (1, 2, 3, 4...), PAS juste 1 ou true !
    return (cf.isDocked and true or false)
end

local function GetActiveTranslatableChatFrame()
    local active = SELECTED_CHAT_FRAME or ChatFrame1
    local idx = GetChatFrameIndex(active)
    if not active or not idx or not IsTranslatableDockedFrame(active, idx) then
        return nil, nil
    end
    if not active:IsShown() or not active:IsVisible() then
        return nil, nil
    end
    return active, idx
end

local function DoesFrameOverlapChat(f)
    if not f then return false end
    if f.IsForbidden and f:IsForbidden() then return false end
    if not f.IsShown then return false end
    local okShown, shown = pcall(f.IsShown, f)
    if not okShown or IsSecret(shown) or not shown then return false end
    local targetChat = GetActiveTranslatableChatFrame() or ChatFrame1
    if not targetChat or (targetChat.IsForbidden and targetChat:IsForbidden()) then return false end
    if not targetChat.GetRect or not f.GetRect then return false end
    local okC, cl, cb, cw, ch = pcall(targetChat.GetRect, targetChat)
    local okF, fl, fb, fw, fh = pcall(f.GetRect, f)
    if not okC or not okF then return false end
    if IsSecret(cl) or IsSecret(cb) or IsSecret(cw) or IsSecret(ch) then return false end
    if IsSecret(fl) or IsSecret(fb) or IsSecret(fw) or IsSecret(fh) then return false end
    if not cl or not fl or cw <= 0 or ch <= 0 or fw <= 0 or fh <= 0 then return false end
    local cr, ct = cl + cw, cb + ch
    local fr, ft = fl + fw, fb + fh
    -- Uniquement si la fenetre recouvre reellement la zone du chat actif (marge 6px)
    return (fl < cr - 6) and (fr > cl + 6) and (fb < ct - 6) and (ft > cb + 6)
end

local function IsAnyMenuBlockingChat()
    for _, fname in ipairs(OVERLAP_CANDIDATE_FRAMES) do
        local f = _G[fname]
        if f and DoesFrameOverlapChat(f) then
            return true
        end
    end
    if Menu and Menu.GetManager then
        local okMgr, mgr = pcall(Menu.GetManager)
        if okMgr and mgr and mgr.GetOpenMenu then
            local okOpen, openMenu = pcall(mgr.GetOpenMenu, mgr)
            if okOpen and openMenu and DoesFrameOverlapChat(openMenu) then
                return true
            end
        end
    end
    return false
end

-- ============================================================================
-- 3. PONT PIXEL ULTRA-DISCRET 2px EN BAS A GAUCHE (NE GENE NI TITANPANEL NI ELVUI)
-- ============================================================================

local bridgeFrame = CreateFrame("Frame", "PGMLingoPixelBridge", UIParent)
bridgeFrame:SetFrameStrata("TOOLTIP")
bridgeFrame:SetFrameLevel(9999)
bridgeFrame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
bridgeFrame:SetWidth(200)
bridgeFrame:SetHeight(2)
bridgeFrame:Show()

local cells = {}
for i = 0, NUM_CELLS - 1 do
    local t = bridgeFrame:CreateTexture(nil, "OVERLAY")
    SetTexColor(t, 0, 0, 0, 1)
    t:Hide()
    cells[i] = t
end

local lastLayoutW, lastLayoutH = 0, 0

local function UpdateBridgeLayout()
    local uiW = UIParent:GetWidth() or 1024
    local uiH = UIParent:GetHeight() or 768
    if math.abs(uiW - lastLayoutW) < 1 and math.abs(uiH - lastLayoutH) < 1 then
        return
    end
    lastLayoutW = uiW
    lastLayoutH = uiH

    -- Ultra-fin : 0.0011 * largeur (~2-4px en 4K/1080p) x 0.0012 * hauteur (~2px en 4K/1080p) colle au bord inferieur gauche !
    local cellW = uiW * 0.0012
    local cellH = uiH * 0.0012
    bridgeFrame:SetWidth(NUM_CELLS * cellW + 2)
    bridgeFrame:SetHeight(cellH + 1)

    for i = 0, NUM_CELLS - 1 do
        local t = cells[i]
        t:ClearAllPoints()
        t:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", i * cellW, 0)
        t:SetWidth(cellW + 0.15)
        t:SetHeight(cellH + 0.15)
    end
end

local function ComputeEditBoxSignalNibble(ebOverride, textOverride)
    local activeEb = ebOverride or (ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()) or nil
    local hasEditFocus = (activeEb ~= nil)
    if not hasEditFocus and ChatFrame1EditBox and ChatFrame1EditBox.HasFocus then
        local okF, f = pcall(ChatFrame1EditBox.HasFocus, ChatFrame1EditBox)
        if okF and (not IsSecret(f)) and f then
            hasEditFocus = true
            activeEb = ChatFrame1EditBox
        end
    end
    if not hasEditFocus or not activeEb then
        return 11
    end
    if PGMLingoWoWDB.mode ~= "AI" or awaitingAIPaste or readyToSendTranslated then
        return 12
    end
    local rawText = textOverride
    if rawText == nil and activeEb.GetText then
        local okT, t = pcall(activeEb.GetText, activeEb)
        if okT then rawText = t end
    end
    if IsSecret(rawText) or type(rawText) ~= "string" or rawText == "" then
        return 12
    end
    -- Jamais intercepter les commandes slash (/s, /y, /p, /ra, /g, /reload, /cast, /use, /target...)
    if string.sub(rawText, 1, 1) == "/" then
        return 12
    end
    -- Prefixe "!message" -> intercepter pour retirer le "!" proprement en 0 ms
    if string.len(rawText) >= 2 and string.sub(rawText, 1, 1) == "!" and string.sub(rawText, 2, 2) ~= "!" then
        return 13
    end
    local activeChKey = GetActiveChannelKey and GetActiveChannelKey(activeEb) or "SAY"
    local chGroup = GetChannelGroupForFilter(activeChKey)
    local activeSecret = (PGMLingoWoWDB.secretLang and PGMLingoWoWDB.secretLang ~= "NONE" and PGMLingoWoWDB.secretChannels and PGMLingoWoWDB.secretChannels[chGroup]) and PGMLingoWoWDB.secretLang or "NONE"
    local activeRp = (PGMLingoWoWDB.rpStyle and PGMLingoWoWDB.rpStyle ~= "NONE" and PGMLingoWoWDB.rpChannels and PGMLingoWoWDB.rpChannels[chGroup]) and PGMLingoWoWDB.rpStyle or "NONE"
    local isChannelDirect = PGMLingoWoWDB.channelOverrides and PGMLingoWoWDB.channelOverrides[activeChKey] == "DIRECT"
    local shouldTranslate = PGMLingoWoWDB.outEnabled and (not isChannelDirect) and (not ShouldSendInstantlyWithoutTranslation(rawText))
    local shouldTransformSpecial = (activeSecret ~= "NONE" or activeRp ~= "NONE")
    if shouldTranslate or shouldTransformSpecial then
        return 13
    end
    return 12
end

local function RefreshEditBoxSignalImmediate(ebOverride, textOverride)
    if PGMLingoWoWDB.mode ~= "AI" then return end
    local sig = ComputeEditBoxSignalNibble(ebOverride, textOverride)
    local modeNib = IsNativeSecretChatModeActive() and 5 or 1
    SetCellNibbles(cells[0], modeNib, 14, sig)
end
local function ByteToNibbles(b)
    b = math.max(0, math.min(255, math.floor(b or 0)))
    local hi = math.floor(b / 16)
    local lo = b % 16
    return hi, lo
end

local function HideAllBridgeCells()
    for i = 0, NUM_CELLS - 1 do
        cells[i]:Hide()
    end
end

local lastSentActiveTabId = 1

local function QueueActiveTabSwitchIfNeeded(tabIdx)
    if not tabIdx or tabIdx == lastSentActiveTabId then return end
    lastSentActiveTabId = tabIdx
    table.insert(msgQueue, 1, {
        r = 255,
        g = 255,
        b = 255,
        payload = "\005" .. tostring(tabIdx)
    })
end

local function UpdateHeaderNibbles(activeSeq, lineR, lineG, lineB, payloadLen, crcNib)
    local activeChat, activeIdx = GetActiveTranslatableChatFrame()
    local menuBlocking = IsAnyMenuBlockingChat()
    if PGMLingoWoWDB.mode ~= "AI" or not activeChat or menuBlocking then
        HideAllBridgeCells()
        SyncAllChatFramesTextVisibility(true)
        return
    end

    local nativeSecretMode = IsNativeSecretChatModeActive()
    if nativeSecretMode ~= lastSecretVisualState then
        lastSecretVisualState = nativeSecretMode
        if RefreshNativeMiniBar then pcall(RefreshNativeMiniBar) end
    end

    -- En BG / Arene / Raid protege par les Secret Strings Blizzard :
    -- 1. Afficher 100% du chat natif Blizzard (FontStringContainer Alpha = 1) -> ZERO message /raid, /s, /w invisible !
    -- 2. Envoyer modeNib = 2 (overlay WPF masque Opacity=0, mais traduction sortante toujours active !)
    SyncAllChatFramesTextVisibility(nativeSecretMode)

    if (not nativeSecretMode) and activeIdx and activeIdx ~= lastSentActiveTabId then
        QueueActiveTabSwitchIfNeeded(activeIdx)
    end

    UpdateBridgeLayout()
    for i = 0, 6 do
        cells[i]:Show()
    end

    local uiW = UIParent:GetWidth() or 1024
    local uiH = UIParent:GetHeight() or 768
    local okRect, left, bottom, width, height = pcall(activeChat.GetRect, activeChat)

    local leftByte, topByte, widthByte, heightByte = 10, 175, 70, 45
    if okRect and (not IsSecret(left)) and (not IsSecret(bottom)) and (not IsSecret(width)) and (not IsSecret(height))
       and left and bottom and width and height and uiW > 0 and uiH > 0 then
        local topFromTop = uiH - (bottom + height)
        leftByte = math.max(0, math.min(255, math.floor((left / uiW) * 255 + 0.5)))
        topByte = math.max(0, math.min(255, math.floor((topFromTop / uiH) * 255 + 0.5)))
        widthByte = math.max(10, math.min(255, math.floor((width / uiW) * 255 + 0.5)))
        heightByte = math.max(10, math.min(255, math.floor((height / uiH) * 255 + 0.5)))
    end

    local seqHi, seqLo = ByteToNibbles(activeSeq or 1)
    local leftHi, leftLo = ByteToNibbles(leftByte)
    local topHi, topLo = ByteToNibbles(topByte)
    local widthHi, widthLo = ByteToNibbles(widthByte)
    local heightHi, heightLo = ByteToNibbles(heightByte)

    local clampedLen = math.min(255, payloadLen or 0)
    local lenHi, lenLo = ByteToNibbles(clampedLen)

    local rNib = math.floor((lineR or 255) / 17 + 0.5)
    local gNib = math.floor((lineG or 255) / 17 + 0.5)
    local bNib = math.floor((lineB or 255) / 17 + 0.5)

    local _, fontHeight = activeChat:GetFont()
    local fontNib = math.max(1, math.min(15, math.floor((fontHeight or 14) - 8 + 0.5)))
    local ebOpenNib = ComputeEditBoxSignalNibble()
    local modeNib = nativeSecretMode and 5 or 1

    SetCellNibbles(cells[0], modeNib, 14, ebOpenNib)
    SetCellNibbles(cells[1], 14, fontNib, seqHi)
    SetCellNibbles(cells[2], seqLo, leftHi, leftLo)
    SetCellNibbles(cells[3], topHi, topLo, widthHi)
    SetCellNibbles(cells[4], widthLo, heightHi, heightLo)
    SetCellNibbles(cells[5], rNib, gNib, bNib)
    SetCellNibbles(cells[6], lenHi, lenLo, crcNib or 0)
end

-- ============================================================================
-- 4. REGISTRE D'OBJETS WOW (POUR OUVRIR ITEMREFTOOLTIP AU CLIC) & NETTOYAGE
-- ============================================================================

local ITEM_QUALITY_HEX = {
    ["0"] = "|cff9d9d9d",
    ["1"] = "|cffffffff",
    ["2"] = "|cff1eff00",
    ["3"] = "|cff0070dd",
    ["4"] = "|cffa335ee",
    ["5"] = "|cffff8000",
    ["6"] = "|cffe6cc80",
    ["7"] = "|cff00ccff",
    ["8"] = "|cff00ccff"
}

local PGM_HYPERLINKS = {}
local PGM_PLAYER_LINKS = {}

local function NormalizeLinkKey(bracketStr)
    if not bracketStr then return "" end
    local clean = string.gsub(bracketStr, "|c%x%x%x%x%x%x%x%x", "")
    clean = string.gsub(clean, "|cn[^:]+:", "")
    clean = string.gsub(clean, "|r", "")
    clean = string.gsub(clean, "|T[^|]*|t", "")
    clean = string.gsub(clean, "|A:[^|]*|a", "")
    clean = string.gsub(clean, "|[Ww]", "")
    clean = string.gsub(clean, "\194\160", " ")
    clean = string.gsub(clean, "%s+", " ")
    clean = string.gsub(clean, "^%s*%[?(.-)%]?%s*$", "%1")
    return string.lower(clean)
end

local function RegisterAllHyperlinksFromLine(text)
    if not text then return end
    for linkData, displayContent in string.gmatch(text, "|H([^|]+)|h(.-)|h") do
        local linkType = string.match(linkData, "^([a-zA-Z]+):")
        if linkType == "player" or linkType == "playerGM" or linkType == "playerCommunity" then
            local pKey = NormalizeLinkKey(displayContent)
            local realTarget = string.match(linkData, "^[^:]+:([^:]+)")
            if pKey ~= "" and realTarget and realTarget ~= "" then
                PGM_PLAYER_LINKS[pKey] = {
                    target = realTarget,
                    link = linkData,
                    full = "|H" .. linkData .. "|h" .. displayContent .. "|h"
                }
            end
        elseif linkType and linkType ~= "channel" and linkType ~= "BNplayer" then
            local key = NormalizeLinkKey(displayContent)
            if key ~= "" then
                local entry = {
                    link = linkData,
                    full = "|H" .. linkData .. "|h" .. displayContent .. "|h"
                }
                PGM_HYPERLINKS[key] = entry
                PGM_HYPERLINKS["[" .. key .. "]"] = entry
            end
        end
    end
end

local function CleanHyperlinkMetadataKeepColors(text)
    if not text then return "" end
    RegisterAllHyperlinksFromLine(text)
    -- Preserver visuellement les pieces d'or, d'argent et de cuivre (boite aux lettres, loot, ventes HV)
    local cleaned = string.gsub(text, "|T[^|]*[Gg]old[Ii]con[^|]*|t", "|PGMG|")
    cleaned = string.gsub(cleaned, "|T[^|]*[Ss]ilver[Ii]con[^|]*|t", "|PGMS|")
    cleaned = string.gsub(cleaned, "|T[^|]*[Cc]opper[Ii]con[^|]*|t", "|PGMC|")
    cleaned = string.gsub(cleaned, "|A:[^|]*[Gg]old[^|]*|a", "|PGMG|")
    cleaned = string.gsub(cleaned, "|A:[^|]*[Ss]ilver[^|]*|a", "|PGMS|")
    cleaned = string.gsub(cleaned, "|A:[^|]*[Cc]opper[^|]*|a", "|PGMC|")
    cleaned = string.gsub(cleaned, "|T[^|]*|t", "")
    cleaned = string.gsub(cleaned, "|A:[^|]*|a", "")
    cleaned = string.gsub(cleaned, "|[Ww]", "")
    -- Convertir les balises grammaticales francaises de Blizzard (|2 -> de / d', |3-x(...), |4sing:plur;)
    cleaned = string.gsub(cleaned, "de%s+|2%s*([AEIOUYHaeiouyh\195])", "de l'%1")
    cleaned = string.gsub(cleaned, "envers%s+|2%s*([AEIOUYHaeiouyh\195])", "envers l'%1")
    cleaned = string.gsub(cleaned, "([lLdD])|2%s*", "%1'")
    cleaned = string.gsub(cleaned, "|2%s*([AEIOUYHaeiouyh\195])", "d'%1")
    cleaned = string.gsub(cleaned, "|2%s*", "de ")
    cleaned = string.gsub(cleaned, "|3%-%d+%(([^)]+)%)", "%1")
    cleaned = string.gsub(cleaned, "|4([^:;]+):([^;]+);", "%2")
    cleaned = string.gsub(cleaned, "|cnIQ(%d):", function(q)
        return ITEM_QUALITY_HEX[q] or "|cffffffff"
    end)
    cleaned = string.gsub(cleaned, "|cn[^:]+:", "|cffffffff")
    cleaned = string.gsub(cleaned, "|H[^|]*|h(.-)|h", "%1")
    return cleaned
end

local function PaintMessagePacket(pkt)
    local payload = pkt.payload or ""
    local len = string.len(payload)
    if len > 254 then
        payload = string.sub(payload, 1, 254)
        len = 254
    end

    seqId = seqId + 1
    if seqId > 240 then seqId = 2 end

    local nibSum = len
    local nibbles = {}
    for i = 1, len do
        local hi, lo = ByteToNibbles(string.byte(payload, i))
        table.insert(nibbles, hi)
        table.insert(nibbles, lo)
        nibSum = nibSum + hi + lo
    end
    local crcNib = nibSum % 16

    UpdateHeaderNibbles(seqId, pkt.r, pkt.g, pkt.b, len, crcNib)

    local totalNibbles = #nibbles
    local usedCells = math.ceil(totalNibbles / 3)
    local nIdx = 1

    for c = 7, NUM_CELLS - 1 do
        if (c - 7) < usedCells then
            local n1 = nibbles[nIdx] or 0
            local n2 = nibbles[nIdx + 1] or 0
            local n3 = nibbles[nIdx + 2] or 0
            SetCellNibbles(cells[c], n1, n2, n3)
            cells[c]:Show()
            nIdx = nIdx + 3
        else
            cells[c]:Hide()
        end
    end
end

local function QueueOpenApiSettingsWindow()
    table.insert(msgQueue, 1, {
        r = 255, g = 255, b = 255,
        payload = "\007A"
    })
end

local function QueueNativeFeedbackSubmission(catLabel, authorStr, commentStr, incChat, incTech, incLua, incAddons, incShot)
    local safeCat = string.gsub(tostring(catLabel or "Autre retour"), "[|\r\n]", " ")
    local safeAuthor = string.gsub(tostring(authorStr or ""), "[|\r\n]", " ")
    local flags = (incChat and "1" or "0")
               .. (incTech and "1" or "0")
               .. (incLua and "1" or "0")
               .. (incAddons and "1" or "0")
               .. (incShot and "1" or "0")

    -- Paquet debut (\007S<cat>|<author>|<flags>)
    table.insert(msgQueue, {
        r = 255, g = 255, b = 255,
        payload = "\007S" .. safeCat .. "|" .. safeAuthor .. "|" .. flags
    })

    -- Paquets commentaire decoupes en morceaux de 180 octets (reassembles en octets bruts UTF-8 cote C#)
    local body = tostring(commentStr or "")
    local pos = 1
    local totalLen = string.len(body)
    while pos <= totalLen do
        local chunk = string.sub(body, pos, pos + 179)
        table.insert(msgQueue, {
            r = 255, g = 255, b = 255,
            payload = "\007C" .. chunk
        })
        pos = pos + 180
    end

    -- Paquet fin & envoi (\007E)
    table.insert(msgQueue, {
        r = 255, g = 255, b = 255,
        payload = "\007E"
    })
end

local function QueueSettingsSyncPacket()
    local outModeStr = PGMLingoWoWDB.outEnabled and (PGMLingoWoWDB.outMode or "AUTO") or "OFF"
    local eng = PGMLingoWoWDB.engine or "FAST"
    local rp = PGMLingoWoWDB.rpStyle or "NONE"
    local sec = PGMLingoWoWDB.secretLang or "NONE"
    local key = string.gsub(tostring(PGMLingoWoWDB.secretKey or ""), "[|\t\r\n]", "")
    table.insert(msgQueue, 1, {
        r = 255,
        g = 255,
        b = 255,
        payload = "\002" .. (PGMLingoWoWDB.readLang or "FR") .. "|" .. outModeStr .. "|" .. (PGMLingoWoWDB.defaultOutLang or "EN") .. "|" .. eng .. "|" .. rp .. "|" .. sec .. "|" .. key
    })
end

local idleHeaderAcc = 0
local awaitingCensorRevealUntil = 0
local lastQueuedTextByTab = {}
local lastQueuedTimeByTab = {}

local function OnBridgeUpdateTick(elapsed)
    if PGMLingoWoWDB.mode ~= "AI" then
        HideAllBridgeCells()
        SyncAllChatFramesTextVisibility(true)
        return
    end

    -- Securite anti-perte & CurseForge ("Chat jamais vide") :
    -- Si l'overlay Windows n'a pas repondu sous 3.2s (app fermee ou non installee),
    -- restaurer automatiquement le chat natif WoW ET remettre le message pret a envoyer !
    if awaitingAIPaste and outgoingFallbackAt > 0 and GetTime() > outgoingFallbackAt then
        awaitingAIPaste = false
        outgoingLockUntil = 0
        outgoingFallbackAt = 0
        PGMLingoWoWDB.mode = "OFF"
        if RestoreNativeWoWChatHistory then RestoreNativeWoWChatHistory() end
        if RefreshNativeMiniBar then RefreshNativeMiniBar() end
        if ChatFrame1 and ChatFrame1.AddMessage then
            ChatFrame1:AddMessage("|cffffd100[PGM Lingo]|r Application Windows non détectée : retour automatique au chat natif. Lancez PGM-Lingo-WoW.exe puis cliquez sur PGM Lingo: OFF pour réactiver.", 1, 0.82, 0)
        end
        if outgoingPendingEditBox and outgoingPendingRawText and outgoingPendingRawText ~= "" then
            readyToSendTranslated = true
            outgoingPendingEditBox:Show()
            outgoingPendingEditBox:SetFocus()
            outgoingPendingEditBox:SetText(outgoingPendingRawText)
        end
        outgoingPendingRawText = nil
        outgoingPendingEditBox = nil
        return
    end

    if outgoingLockUntil > GetTime() then
        -- Toujours maintenir cells[0] (modeNib + ebOpenNib) a jour en temps reel !
        local modeNib = IsNativeSecretChatModeActive() and 5 or 1
        SetCellNibbles(cells[0], modeNib, 14, ComputeEditBoxSignalNibble())
        return
    end

    if isTransmitting then
        currentHold = currentHold + elapsed
        if currentHold >= HOLD_TIME then
            if #msgQueue > 0 then
                local nextPkt = table.remove(msgQueue, 1)
                PaintMessagePacket(nextPkt)
                currentHold = 0
            else
                isTransmitting = false
                currentHold = 0
                for i = 7, NUM_CELLS - 1 do cells[i]:Hide() end
                UpdateHeaderNibbles(1, 255, 255, 255, 0, 0)
            end
        end
    else
        if #msgQueue > 0 then
            local nextPkt = table.remove(msgQueue, 1)
            isTransmitting = true
            currentHold = 0
            idleHeaderAcc = 0
            PaintMessagePacket(nextPkt)
        else
            -- Throttle a 10 Hz au repos (au lieu de 144 Hz!) : -90% de charge CPU Lua en raid 40 / BG !
            idleHeaderAcc = idleHeaderAcc + elapsed
            if idleHeaderAcc >= 0.10 then
                idleHeaderAcc = 0
                UpdateHeaderNibbles(1, 255, 255, 255, 0, 0)
            end
        end
    end
end

bridgeFrame:SetScript("OnUpdate", function(self, elapsed)
    pcall(OnBridgeUpdateTick, elapsed)
end)

-- ============================================================================
-- 5. INTERCEPTION ZERO-TAINT MULTI-ONGLETS (hooksecurefunc ONLY, ZERO Clear)
-- ============================================================================

local PGM_CHAT_LOGS = {}

local function RecordOriginalMessage(tabIdx, text, r, g, b, id, wasSentToOverlay)
    if not tabIdx or IsSecret(text) or type(text) ~= "string" or text == "" or text == " " then return end
    PGM_CHAT_LOGS[tabIdx] = PGM_CHAT_LOGS[tabIdx] or {}
    local log = PGM_CHAT_LOGS[tabIdx]
    table.insert(log, {
        text = text,
        r = r,
        g = g,
        b = b,
        id = id,
        sent = wasSentToOverlay and true or false
    })
    while #log > 100 do
        table.remove(log, 1)
    end
end

local function RestoreSingleChatFrameNativeHistory(tabIdx)
    local cf = _G["ChatFrame" .. tostring(tabIdx)]
    if cf then
        SetChatFrameTextHidden(cf, false)
    end
end

RestoreNativeWoWChatHistory = function()
    HideAllBridgeCells()
    SyncAllChatFramesTextVisibility(true)
end

local function GetBgRosterKind(cleanText)
    if not cleanText then return nil end
    local lower = string.lower(cleanText)
    if string.match(lower, "^%d+%s+joueurs?%s+ont%s+rejoint%s+la%s+bataille")
        or string.match(lower, "^%d+%s+players?%s+have%s+joined%s+the%s+battle") then
        return "BG_JOIN"
    end
    if string.match(lower, "^%d+%s+joueurs?%s+ont%s+quitt")
        or string.match(lower, "^%d+%s+players?%s+have%s+left%s+the%s+battle") then
        return "BG_LEAVE"
    end
    return nil
end

local function QueueLineForAIOverlay(tabIdx, text, r, g, b)
    if IsSecret(text) or type(text) ~= "string" or text == "" or text == " " then return end
    if string.find(text, "|K", 1, true) or string.find(text, "|HBN", 1, true) or string.find(text, "BN_", 1, true) then
        return
    end
    local ok, cleanText = pcall(CleanHyperlinkMetadataKeepColors, text)
    if not ok or IsSecret(cleanText) or not cleanText or cleanText == "" then return end

    -- Anti-spam doublons consecutifs dans les 2 secondes
    local tId = tabIdx or 1
    local now = GetTime()
    if lastQueuedTextByTab[tId] == cleanText and lastQueuedTimeByTab[tId] and (now - lastQueuedTimeByTab[tId]) < 2.0 then
        return
    end
    lastQueuedTextByTab[tId] = cleanText
    lastQueuedTimeByTab[tId] = now

    local safeR = (not IsSecret(r) and type(r) == "number") and r or 1.0
    local safeG = (not IsSecret(g) and type(g) == "number") and g or 1.0
    local safeB = (not IsSecret(b) and type(b) == "number") and b or 1.0
    local R = math.max(0, math.min(255, math.floor(safeR * 255 + 0.5)))
    local G = math.max(0, math.min(255, math.floor(safeG * 255 + 0.5)))
    local B = math.max(0, math.min(255, math.floor(safeB * 255 + 0.5)))
    local newPayload = "\004" .. tostring(tId) .. "\t" .. cleanText

    -- Coalescing BG en file d'attente : si un compteur "X joueurs ont rejoint/quitte la bataille" est deja en attente, le remplacer en place !
    local bgKind = GetBgRosterKind(cleanText)
    if bgKind then
        for i = #msgQueue, 1, -1 do
            local q = msgQueue[i]
            if q and q.bgKind == bgKind and q.tabId == tId then
                q.r = R
                q.g = G
                q.b = B
                q.payload = newPayload
                return
            end
        end
    end

    -- Plafond anti-saturation de la file en BG 40v40 (ne jamais jeter les paquets de controle \001/\002/\005)
    if #msgQueue >= 80 then
        for i = 1, #msgQueue do
            local p = msgQueue[i] and msgQueue[i].payload
            if p and string.sub(p, 1, 1) == "\004" then
                table.remove(msgQueue, i)
                break
            end
        end
    end

    table.insert(msgQueue, {
        r = R,
        g = G,
        b = B,
        tabId = tId,
        bgKind = bgKind,
        payload = newPayload
    })
end

local function BuildSafeBattleNetLine(text)
    if IsSecret(text) or type(text) ~= "string" then return nil end
    local bnNick = string.match(text, "%(%s*([^%(%)|]+)%s*%)")
    local lower = string.lower(text)
    local isDisconn = string.find(lower, "déconnect", 1, true) or string.find(lower, "offline", 1, true)
    local isConn = (not isDisconn) and (string.find(lower, "connect", 1, true) or string.find(lower, "online", 1, true))

    if bnNick and bnNick ~= "" then
        bnNick = string.gsub(bnNick, "^%s*(.-)%s*$", "%1")
        if isDisconn then return "[" .. bnNick .. "] vient de se déconnecter." end
        if isConn then return "[" .. bnNick .. "] vient de se connecter." end
    else
        if isDisconn then return "Un ami Battle.net vient de se déconnecter." end
        if isConn then return "Un ami Battle.net vient de se connecter." end
    end
    return nil
end

local function HookSingleChatFrame(idx)
    if idx == 2 then return end -- Jamais toucher au Journal de combat (ChatFrame2)
    local cf = _G["ChatFrame" .. idx]
    if not cf or cf.isCombatLog or hookedAddMessage[cf] then return end
    if not cf.AddMessage or not hooksecurefunc then return end

    hookedAddMessage[cf] = true

    -- ZERO TAINT : hooksecurefunc s'execute APRES le AddMessage securise de Blizzard sans JAMAIS tainter la pile !
    -- Le texte natif est masque proprement via FontStringContainer:SetAlpha(0), SAUF en BG/Instance Secret Strings ou il reste 100% visible !
    hooksecurefunc(cf, "AddMessage", function(self, text, r, g, b, id)
        if PGMLingoWoWDB.mode ~= "AI" then return end
        if not IsTranslatableDockedFrame(self, idx) then return end

        -- Si Blizzard envoie une Secret String (chat BG/Raid/Combat sur WoW 1.15.9 / 12.0),
        -- basculer INSTANTANEMENT sur le chat natif Blizzard pour ne JAMAIS cacher aucun message /raid, /s, /w !
        if IsSecret(text) then
            secretChatUntil = GetTime() + 12.0
            SyncAllChatFramesTextVisibility(true)
            if not lastSecretVisualState then
                lastSecretVisualState = true
                if RefreshNativeMiniBar then pcall(RefreshNativeMiniBar) end
            end
            return
        end

        if type(text) ~= "string" or text == "" or text == " " then return end

        -- Tant qu'on est en BG/Arene ou chat protege Blizzard, ne pas re-masquer le chat natif !
        if IsNativeSecretChatModeActive() then
            SetChatFrameTextHidden(self, false)
            return
        end

        SetChatFrameTextHidden(self, true)
        RecordOriginalMessage(idx, text, r, g, b, id, true)

        if string.find(text, "|K", 1, true) or string.find(text, "|HBN", 1, true) or string.find(text, "BN_", 1, true) then
            local okBn, safeLine = pcall(BuildSafeBattleNetLine, text)
            if okBn and safeLine and safeLine ~= "" then
                local safeR = (not IsSecret(r) and type(r) == "number") and r or 0.51
                local safeG = (not IsSecret(g) and type(g) == "number") and g or 0.77
                local safeB = (not IsSecret(b) and type(b) == "number") and b or 1.0
                local R = math.max(0, math.min(255, math.floor(safeR * 255 + 0.5)))
                local G = math.max(0, math.min(255, math.floor(safeG * 255 + 0.5)))
                local B = math.max(0, math.min(255, math.floor(safeB * 255 + 0.5)))
                table.insert(msgQueue, { r = R, g = G, b = B, tabId = idx, payload = "\004" .. tostring(idx) .. "\t" .. safeLine })
            end
            return
        end

        pcall(QueueLineForAIOverlay, idx, text, r, g, b)
    end)

    -- Capturer UNIQUEMENT un message modere devoile dans les 0.6s apres un clic volontaire sur [Afficher le message] :
    -- Hors clic explicite, on ne touche JAMAIS a TransformMessages -> ZERO spam, ZERO taint, ZERO Clear !
    if cf.TransformMessages and not hookedTransform[cf] then
        hookedTransform[cf] = true
        hooksecurefunc(cf, "TransformMessages", function(self)
            if GetTime() > awaitingCensorRevealUntil then return end
            if InCombatLockdown and InCombatLockdown() then return end
            if PGMLingoWoWDB.mode == "AI" and IsTranslatableDockedFrame(self, idx) then
                awaitingCensorRevealUntil = 0
                local snapshot = censorBeforeLines
                censorBeforeLines = nil
                if self.GetNumMessages and self.GetMessageInfo then
                    local okN, n = pcall(self.GetNumMessages, self)
                    if okN and type(n) == "number" and n > 0 then
                        for i = math.max(1, n - 40), n do
                            local okM, mText, mR, mG, mB = pcall(self.GetMessageInfo, self, i)
                            if okM and (not IsSecret(mText)) and type(mText) == "string" and mText ~= "" and mText ~= " " then
                                local wasAlreadyPresent = snapshot and snapshot[mText]
                                local stillCensored = string.find(mText, "censoredmessage:", 1, true)
                                if (not wasAlreadyPresent) and (not stillCensored) then
                                    RecordOriginalMessage(idx, mText, mR, mG, mB, nil, true)
                                    pcall(QueueLineForAIOverlay, idx, mText, mR, mG, mB)
                                end
                            end
                        end
                    end
                end
            end
        end)
    end
end

local function HookChatFrame1AddMessage()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        if i ~= 2 then
            HookSingleChatFrame(i)
        end
    end
    SyncAllChatFramesTextVisibility(PGMLingoWoWDB.mode ~= "AI")
end

local function FlushSingleChatFrameHistory(idx)
    local cf = _G["ChatFrame" .. idx]
    if not cf or not IsTranslatableDockedFrame(cf, idx) then return end

    if PGMLingoWoWDB.mode == "AI" then
        SetChatFrameTextHidden(cf, true)
    end

    local log = PGM_CHAT_LOGS[idx]
    if log and #log > 0 then
        for _, entry in ipairs(log) do
            if not entry.sent and (not IsSecret(entry.text)) and type(entry.text) == "string" and entry.text ~= "" and entry.text ~= " " then
                entry.sent = true
                pcall(QueueLineForAIOverlay, idx, entry.text, entry.r, entry.g, entry.b)
            end
        end
        return
    end

    if not cf.GetNumMessages or not cf.GetMessageInfo then return end
    local okN, n = pcall(cf.GetNumMessages, cf)
    if okN and type(n) == "number" and n > 0 then
        local startIdx = math.max(1, n - 25)
        for i = startIdx, n do
            local okM, text, r, g, b = pcall(cf.GetMessageInfo, cf, i)
            if okM and (not IsSecret(text)) and type(text) == "string" and text ~= "" and text ~= " " then
                RecordOriginalMessage(idx, text, r, g, b, nil, true)
                pcall(QueueLineForAIOverlay, idx, text, r, g, b)
            end
        end
    end
end

local function FlushExistingChatHistoryToOverlay()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        if i ~= 2 then
            FlushSingleChatFrameHistory(i)
        end
    end
    local _, activeIdx = GetActiveTranslatableChatFrame()
    if activeIdx then
        lastSentActiveTabId = 0
        QueueActiveTabSwitchIfNeeded(activeIdx)
    end
end

-- ============================================================================
-- 6. MINI BARRE 100% DESIGN NATIF BLIZZARD AU-DESSUS DES ONGLETS DE CHAT
-- ============================================================================

local BACKDROP_TMPL = BackdropTemplateMixin and "BackdropTemplate" or nil

local function ApplyWoWBackdrop(frame, bgFile, edgeFile, edgeSize, insetSize, bgR, bgG, bgB, bgA, edR, edG, edB, edA)
    if frame and frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = bgFile,
            edgeFile = edgeFile,
            tile = true,
            tileSize = 32,
            edgeSize = edgeSize or 16,
            insets = { left = insetSize or 4, right = insetSize or 4, top = insetSize or 4, bottom = insetSize or 4 }
        })
        if bgR then frame:SetBackdropColor(bgR, bgG, bgB, bgA or 0.9) end
        if edR then frame:SetBackdropBorderColor(edR, edG, edB, edA or 1.0) end
    end
end

local miniBar = CreateFrame("Frame", "PGMLingoNativeBar", UIParent, BACKDROP_TMPL)
miniBar:SetWidth(356)
miniBar:SetHeight(22)
miniBar:SetPoint("BOTTOMLEFT", ChatFrame1, "TOPLEFT", 0, 26)
miniBar:SetFrameStrata("LOW")
miniBar:EnableMouse(true)
miniBar:SetMovable(true)
miniBar:RegisterForDrag("LeftButton")
miniBar:SetScript("OnDragStart", function(self) self:StartMoving() end)
miniBar:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
ApplyWoWBackdrop(
    miniBar,
    "Interface\\Tooltips\\UI-Tooltip-Background",
    "Interface\\Tooltips\\UI-Tooltip-Border",
    10, 3,
    0.07, 0.06, 0.04, 0.80,
    0.66, 0.54, 0.28, 0.88
)

local gearBtn = CreateFrame("Button", nil, miniBar)
gearBtn:SetWidth(16)
gearBtn:SetHeight(16)
gearBtn:SetPoint("LEFT", miniBar, "LEFT", 6, 0)
gearBtn:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
gearBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
gearBtn:SetScript("OnClick", function()
    if ToggleOptionsWindow then ToggleOptionsWindow() end
end)

local barDivider = miniBar:CreateTexture(nil, "ARTWORK")
barDivider:SetWidth(1)
barDivider:SetHeight(12)
barDivider:SetPoint("LEFT", gearBtn, "RIGHT", 5, 0)
SetTexColor(barDivider, 0.65, 0.53, 0.26, 0.45)

local powerBtn = CreateFrame("Button", nil, miniBar)
powerBtn:SetWidth(134)
powerBtn:SetHeight(18)
powerBtn:SetPoint("LEFT", barDivider, "RIGHT", 5, 0)
powerBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
local powerDot = powerBtn:CreateTexture(nil, "OVERLAY")
powerDot:SetWidth(11)
powerDot:SetHeight(11)
powerDot:SetPoint("LEFT", powerBtn, "LEFT", 0, 0)
powerDot:SetTexture("Interface\\COMMON\\Indicator-Green")
local powerText = powerBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
powerText:SetPoint("LEFT", powerDot, "RIGHT", 3, 0)

local outBtn = CreateFrame("Button", nil, miniBar)
outBtn:SetWidth(186)
outBtn:SetHeight(18)
outBtn:SetPoint("RIGHT", miniBar, "RIGHT", -6, 0)
outBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
local outText = outBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
outText:SetPoint("RIGHT", outBtn, "RIGHT", 0, 0)

local READ_LANGS = { "FR", "EN", "ES", "DE", "PT", "IT", "RU" }
local OUT_CYCLE  = { "AUTO", "EN", "ES", "DE", "RU", "TR", "OFF" }

GetShortChannelLabel = function(chKey)
    if not chKey or chKey == "" then return "" end
    if chKey == "GUILD" or chKey == "OFFICER" then return "Guilde" end
    if chKey == "PARTY" or chKey == "PARTY_LEADER" then return "Groupe" end
    if chKey == "RAID" or chKey == "RAID_LEADER" or chKey == "RAID_WARNING" then return "Raid" end
    if chKey == "INSTANCE_CHAT" or chKey == "INSTANCE_CHAT_LEADER" then return "Instance" end
    if chKey == "SAY" then return "Dire" end
    if chKey == "YELL" then return "Crier" end
    if string.sub(chKey, 1, 8) == "CHANNEL:" then return "/" .. string.sub(chKey, 9) end
    if string.sub(chKey, 1, 8) == "WHISPER:" then return "MP" end
    return ""
end

local function GetCurrentChannelContextKey()
    local eb = (ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()) or ChatFrame1EditBox
    if eb and GetActiveChannelKey then
        return GetActiveChannelKey(eb)
    end
    return "SAY"
end

RefreshNativeMiniBar = function()
    if PGMLingoWoWDB.mode ~= "AI" then
        if powerDot then powerDot:SetTexture("Interface\\COMMON\\Indicator-Gray") end
        powerText:SetText("|cff9d9d9dPGM Lingo: OFF|r")
        outText:SetText("|cff9d9d9dÉcrire: OFF|r")
        if RefreshOptionsWindow then RefreshOptionsWindow() end
        return
    end

    if IsNativeSecretChatModeActive() then
        if powerDot then powerDot:SetTexture("Interface\\COMMON\\Indicator-Yellow") end
        powerText:SetText("|cff69ccf0PGM BG:|r |cfff5e6c8Natif|r")
    else
        if powerDot then powerDot:SetTexture("Interface\\COMMON\\Indicator-Green") end
        local rl = PGMLingoWoWDB.readLang or "FR"
        local engTag = (PGMLingoWoWDB.engine == "AI") and "IA" or "Rapide"
        powerText:SetText("|cffffd100PGM " .. engTag .. ":|r |cfff5e6c8" .. rl .. "|r")
    end
    local rl = PGMLingoWoWDB.readLang or "FR"

    local chKey = GetCurrentChannelContextKey()
    local chGroup = GetChannelGroupForFilter(chKey)
    local chLabel = GetShortChannelLabel(chKey)
    local chPrefix = (chLabel ~= "") and ("|cffcbb58a[" .. chLabel .. "]|r ") or ""
    local chOverride = PGMLingoWoWDB.channelOverrides and PGMLingoWoWDB.channelOverrides[chKey]

    local secActive = PGMLingoWoWDB.secretLang and PGMLingoWoWDB.secretLang ~= "NONE" and PGMLingoWoWDB.secretChannels and PGMLingoWoWDB.secretChannels[chGroup]
    local rpActive = PGMLingoWoWDB.rpStyle and PGMLingoWoWDB.rpStyle ~= "NONE" and PGMLingoWoWDB.rpChannels and PGMLingoWoWDB.rpChannels[chGroup]

    if secActive then
        outText:SetText(chPrefix .. "|cffa335eeSecret: " .. PGMLingoWoWDB.secretLang .. "|r")
    elseif rpActive then
        outText:SetText(chPrefix .. "|cffff8000RP: " .. PGMLingoWoWDB.rpStyle .. "|r")
    elseif chOverride == "DIRECT" then
        outText:SetText(chPrefix .. "|cff1eff00Direct (" .. rl .. ")|r")
    elseif not PGMLingoWoWDB.outEnabled then
        outText:SetText(chPrefix .. "|cffcbb58aDirect (" .. rl .. ")|r")
    elseif PGMLingoWoWDB.outMode == "AUTO" then
        local defLang = PGMLingoWoWDB.defaultOutLang or "EN"
        outText:SetText(chPrefix .. "|cff69ccf0Auto (" .. defLang .. ")|r")
    else
        local forced = PGMLingoWoWDB.defaultOutLang or "EN"
        outText:SetText(chPrefix .. "|cffffd100" .. rl .. "->" .. forced .. "|r")
    end

    if RefreshOptionsWindow then RefreshOptionsWindow() end
end

local function ShowPGMBarTooltip(owner)
    if not GameTooltip then return end
    GameTooltip:SetOwner(owner, "ANCHOR_TOP")
    GameTooltip:AddLine("|cffffd100PGM Lingo v10.0|r", 1, 0.82, 0)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("|cffffd100Roue dentée / /pgm config :|r Ouvrir les préférences (Traduction, RP, Langue Secrète)", 0.95, 0.90, 0.78)
    GameTooltip:AddLine("|cffffd100Bouton gauche :|r ON/OFF (Clic droit : Langue de lecture + retraduction)", 0.95, 0.90, 0.78)
    GameTooltip:AddLine("|cffffd100Bouton droit :|r Langue d'envoi (Clic droit : Rapide / IA Gemini)", 0.95, 0.90, 0.78)
    GameTooltip:AddLine("|cff1eff00Maj + Clic droit bouton :|r Verrouiller ce canal en Direct (0 ms)", 0.85, 0.95, 0.85)
    GameTooltip:AddLine("|cff69ccf0Astuce :|r |cffffd100!message|r = envoi brut sans trad. |cffffd100/pgm bug|r = signaler un bug ou une idée.", 0.85, 0.90, 0.95)
    GameTooltip:Show()
end

gearBtn:SetScript("OnEnter", function(self) ShowPGMBarTooltip(self) end)
gearBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
powerBtn:SetScript("OnEnter", function(self) ShowPGMBarTooltip(self) end)
powerBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
outBtn:SetScript("OnEnter", function(self) ShowPGMBarTooltip(self) end)
outBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

powerBtn:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
        local cur = PGMLingoWoWDB.readLang or "FR"
        local nextIdx = 1
        for i, v in ipairs(READ_LANGS) do
            if v == cur then nextIdx = (i % #READ_LANGS) + 1 break end
        end
        PGMLingoWoWDB.readLang = READ_LANGS[nextIdx]
        QueueSettingsSyncPacket()
        RefreshNativeMiniBar()
        return
    end

    if PGMLingoWoWDB.mode == "AI" then
        PGMLingoWoWDB.mode = "OFF"
        RestoreNativeWoWChatHistory()
    else
        PGMLingoWoWDB.mode = "AI"
        QueueSettingsSyncPacket()
        FlushExistingChatHistoryToOverlay()
    end
    RefreshNativeMiniBar()
end)

outBtn:SetScript("OnClick", function(self, button)
    if PGMLingoWoWDB.mode ~= "AI" then return end
    if IsShiftKeyDown and IsShiftKeyDown() then
        local chKey = GetCurrentChannelContextKey()
        PGMLingoWoWDB.channelOverrides = PGMLingoWoWDB.channelOverrides or {}
        if PGMLingoWoWDB.channelOverrides[chKey] == "DIRECT" then
            PGMLingoWoWDB.channelOverrides[chKey] = nil
        else
            PGMLingoWoWDB.channelOverrides[chKey] = "DIRECT"
        end
        RefreshNativeMiniBar()
        return
    end
    if button == "RightButton" then
        PGMLingoWoWDB.engine = (PGMLingoWoWDB.engine == "AI") and "FAST" or "AI"
        QueueSettingsSyncPacket()
        RefreshNativeMiniBar()
        return
    end
    local curKey = "AUTO"
    if not PGMLingoWoWDB.outEnabled then
        curKey = "OFF"
    elseif PGMLingoWoWDB.outMode == "MANUAL" then
        curKey = PGMLingoWoWDB.defaultOutLang or "EN"
    end

    local nextIdx = 1
    for i, v in ipairs(OUT_CYCLE) do
        if v == curKey then nextIdx = (i % #OUT_CYCLE) + 1 break end
    end
    local choice = OUT_CYCLE[nextIdx]
    if choice == "OFF" then
        PGMLingoWoWDB.outEnabled = false
    elseif choice == "AUTO" then
        PGMLingoWoWDB.outEnabled = true
        PGMLingoWoWDB.outMode = "AUTO"
    else
        PGMLingoWoWDB.outEnabled = true
        PGMLingoWoWDB.outMode = "MANUAL"
        PGMLingoWoWDB.defaultOutLang = choice
    end
    QueueSettingsSyncPacket()
    RefreshNativeMiniBar()
end)

-- ============================================================================
-- 6 BIS. FENETRE D'OPTIONS 100% DESIGN NATIF BLIZZARD (OR, BOIS, BOUTONS WOW)
-- ============================================================================

local optionsFrame = nil
local activeOptionsTab = 1
local optTabPanels = {}
local optTabButtons = {}
local optRefreshCallbacks = {}

local function CreateWoWNativeButton(parent, width, height, label, onClick)
    local btn = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    btn:SetWidth(width)
    btn:SetHeight(height)
    btn:SetText(label)

    local fs = btn:GetFontString()
    if fs then
        fs:SetFontObject("GameFontNormalSmall")
    end

    -- Halo dore natif Blizzard quand l'option est active
    local glow = btn:CreateTexture(nil, "OVERLAY")
    glow:SetTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
    glow:SetBlendMode("ADD")
    glow:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 2)
    glow:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
    glow:SetVertexColor(1.0, 0.82, 0.15, 0.55)
    glow:Hide()
    btn._glow = glow

    btn:SetScript("OnClick", function(self)
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
            pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        end
        onClick(self)
    end)

    btn.SetSelected = function(self, isSel, accentR, accentG, accentB)
        local textObj = self:GetFontString()
        if isSel then
            self._glow:SetVertexColor(accentR or 1.0, accentG or 0.82, accentB or 0.15, 0.65)
            self._glow:Show()
            self:LockHighlight()
            if textObj then textObj:SetTextColor(1.0, 0.95, 0.72) end
        else
            self._glow:Hide()
            self:UnlockHighlight()
            if textObj then textObj:SetTextColor(1.0, 0.82, 0.0) end
        end
    end
    return btn
end

local function CreateWoWNativeCheck(parent, width, label, getVal, onToggle)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetWidth(24)
    cb:SetHeight(24)

    local fs = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
    fs:SetText(label)
    fs:SetTextColor(0.95, 0.90, 0.78)
    cb._label = fs

    local function sync()
        cb:SetChecked(getVal() and true or false)
    end

    cb:SetScript("OnClick", function()
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
            pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        end
        onToggle()
        sync()
        QueueSettingsSyncPacket()
        RefreshNativeMiniBar()
    end)

    table.insert(optRefreshCallbacks, sync)
    sync()
    return cb
end

local function CreateWoWSectionBox(parent, x, y, width, height, titleText)
    local box = CreateFrame("Frame", nil, parent, BACKDROP_TMPL)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    box:SetWidth(width)
    box:SetHeight(height)
    ApplyWoWBackdrop(
        box,
        "Interface\\Tooltips\\UI-Tooltip-Background",
        "Interface\\Tooltips\\UI-Tooltip-Border",
        12, 4,
        0.05, 0.04, 0.03, 0.62,
        0.60, 0.49, 0.25, 0.80
    )

    if titleText and titleText ~= "" then
        local lbl = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lbl:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -8)
        lbl:SetText(titleText)
    end
    return box
end

local function SwitchOptionsTab(idx)
    activeOptionsTab = idx
    for i = 1, #optTabPanels do
        if i == idx then
            optTabPanels[i]:Show()
            optTabButtons[i]:SetSelected(true, 1.0, 0.82, 0.1)
        else
            optTabPanels[i]:Hide()
            optTabButtons[i]:SetSelected(false)
        end
    end
end

local function BuildOptionsWindow()
    if optionsFrame then return optionsFrame end

    local f = CreateFrame("Frame", "PGMLingoOptionsFrame", UIParent, BACKDROP_TMPL)
    f:SetWidth(432)
    f:SetHeight(472)
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 35)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    f:Hide()

    ApplyWoWBackdrop(
        f,
        "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
        28, 7,
        0.08, 0.07, 0.05, 0.96,
        1.0, 1.0, 1.0, 1.0
    )

    if UISpecialFrames then
        table.insert(UISpecialFrames, "PGMLingoOptionsFrame")
    end

    -- Vrai ruban dore officiel Blizzard en haut de la fenetre
    local headerTex = f:CreateTexture(nil, "ARTWORK")
    headerTex:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
    headerTex:SetWidth(275)
    headerTex:SetHeight(64)
    headerTex:SetPoint("TOP", f, "TOP", 0, 12)

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", headerTex, "TOP", 0, -14)
    title:SetText("PGM Lingo")

    -- Vrai bouton fermer Blizzard (croix rouge doree)
    local closeBtn = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
    closeBtn:SetScript("OnClick", function() f:Hide() end)

    -- 4 Onglets en vrais boutons WoW (Traduction, Roleplay, Secret, Bug / Idee)
    local tabNames = { "Traduction", "Roleplay", "Secret", "Bug / Idée" }
    for i = 1, 4 do
        local tb = CreateWoWNativeButton(f, 95, 24, tabNames[i], function() SwitchOptionsTab(i) end)
        tb:SetPoint("TOPLEFT", f, "TOPLEFT", 18 + (i - 1) * 100, -34)
        optTabButtons[i] = tb

        local panel = CreateFrame("Frame", nil, f)
        panel:SetPoint("TOPLEFT", f, "TOPLEFT", 18, -66)
        panel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -18, 16)
        panel:Hide()
        optTabPanels[i] = panel
    end

    -- ================= ONGLET 1 : TRADUCTION =================
    local p1 = optTabPanels[1]

    local secRead = CreateWoWSectionBox(p1, 0, 0, 396, 56, "Langue de lecture (retraduit le chat en direct)")
    for i, lang in ipairs(READ_LANGS) do
        local b = CreateWoWNativeButton(secRead, 48, 22, lang, function()
            PGMLingoWoWDB.readLang = lang
            QueueSettingsSyncPacket()
            RefreshNativeMiniBar()
        end)
        b:SetPoint("TOPLEFT", secRead, "TOPLEFT", 10 + (i - 1) * 54, -24)
        table.insert(optRefreshCallbacks, function() b:SetSelected(PGMLingoWoWDB.readLang == lang, 0.35, 0.80, 1.0) end)
    end

    local secOut = CreateWoWSectionBox(p1, 0, -62, 396, 56, "Langue d'envoi (quand vous parlez)")
    for i, choice in ipairs(OUT_CYCLE) do
        local label = (choice == "OFF") and "Direct" or choice
        local b = CreateWoWNativeButton(secOut, 49, 22, label, function()
            if choice == "OFF" then
                PGMLingoWoWDB.outEnabled = false
            elseif choice == "AUTO" then
                PGMLingoWoWDB.outEnabled = true
                PGMLingoWoWDB.outMode = "AUTO"
            else
                PGMLingoWoWDB.outEnabled = true
                PGMLingoWoWDB.outMode = "MANUAL"
                PGMLingoWoWDB.defaultOutLang = choice
            end
            QueueSettingsSyncPacket()
            RefreshNativeMiniBar()
        end)
        b:SetPoint("TOPLEFT", secOut, "TOPLEFT", 10 + (i - 1) * 54, -24)
        table.insert(optRefreshCallbacks, function()
            local isSel = false
            if choice == "OFF" then isSel = (not PGMLingoWoWDB.outEnabled)
            elseif choice == "AUTO" then isSel = (PGMLingoWoWDB.outEnabled and PGMLingoWoWDB.outMode == "AUTO")
            else isSel = (PGMLingoWoWDB.outEnabled and PGMLingoWoWDB.outMode == "MANUAL" and PGMLingoWoWDB.defaultOutLang == choice) end
            b:SetSelected(isSel, 0.35, 0.80, 1.0)
        end)
    end

    local secEng = CreateWoWSectionBox(p1, 0, -124, 396, 86, "Moteur de traduction & Clés API gratuites")
    local bFast = CreateWoWNativeButton(secEng, 182, 22, "Gratuit (Sans clé)", function()
        PGMLingoWoWDB.engine = "FAST"
        QueueSettingsSyncPacket()
        RefreshNativeMiniBar()
    end)
    bFast:SetPoint("TOPLEFT", secEng, "TOPLEFT", 10, -24)
    local bAi = CreateWoWNativeButton(secEng, 182, 22, "Ma clé API (IA / DeepL)", function()
        PGMLingoWoWDB.engine = "AI"
        QueueSettingsSyncPacket()
        RefreshNativeMiniBar()
    end)
    bAi:SetPoint("LEFT", bFast, "RIGHT", 12, 0)
    local bApiCfg = CreateWoWNativeButton(secEng, 376, 24, "Configurer / Créer ma clé API gratuite (Groq, Gemini, DeepL...)", function()
        QueueOpenApiSettingsWindow()
    end)
    bApiCfg:SetPoint("TOPLEFT", bFast, "BOTTOMLEFT", 0, -8)
    bApiCfg:SetSelected(true, 1.0, 0.78, 0.15)
    table.insert(optRefreshCallbacks, function()
        bFast:SetSelected(PGMLingoWoWDB.engine ~= "AI", 0.20, 0.90, 0.35)
        bAi:SetSelected(PGMLingoWoWDB.engine == "AI", 1.0, 0.78, 0.15)
    end)

    local secDirect = CreateWoWSectionBox(p1, 0, -216, 396, 114, "Canaux verrouillés en Direct (0 ms sans traduction)")
    local directChannels = {
        { key = "GUILD", label = "Guilde (/g)" },
        { key = "PARTY", label = "Groupe (/p)" },
        { key = "RAID", label = "Raid (/ra)" },
        { key = "CHANNEL:1", label = "Général (/1)" },
        { key = "CHANNEL:2", label = "Commerce (/2)" },
        { key = "SAY", label = "Dire (/s)" }
    }
    for i, ch in ipairs(directChannels) do
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local cb = CreateWoWNativeCheck(secDirect, 170, ch.label,
            function() return PGMLingoWoWDB.channelOverrides and PGMLingoWoWDB.channelOverrides[ch.key] == "DIRECT" end,
            function()
                PGMLingoWoWDB.channelOverrides = PGMLingoWoWDB.channelOverrides or {}
                if PGMLingoWoWDB.channelOverrides[ch.key] == "DIRECT" then
                    PGMLingoWoWDB.channelOverrides[ch.key] = nil
                else
                    PGMLingoWoWDB.channelOverrides[ch.key] = "DIRECT"
                end
            end)
        cb:SetPoint("TOPLEFT", secDirect, "TOPLEFT", 10 + col * 190, -26 - row * 26)
    end

    -- ================= ONGLET 2 : ROLEPLAY =================
    local p2 = optTabPanels[2]
    local secRpStyle = CreateWoWSectionBox(p2, 0, 0, 396, 94, "Style Roleplay (compris par TOUS les joueurs)")

    local RP_STYLES = {
        { code = "NONE", label = "Aucun" },
        { code = "ORC", label = "Orc" },
        { code = "ELF", label = "Elfe" },
        { code = "DWARF", label = "Nain" },
        { code = "TROLL", label = "Troll" },
        { code = "GOBLIN", label = "Gobelin" },
        { code = "PIRATE", label = "Pirate" },
        { code = "MEDIEVAL", label = "Médiéval" }
    }
    for i, st in ipairs(RP_STYLES) do
        local col = (i - 1) % 4
        local row = math.floor((i - 1) / 4)
        local b = CreateWoWNativeButton(secRpStyle, 88, 22, st.label, function()
            PGMLingoWoWDB.rpStyle = st.code
            QueueSettingsSyncPacket()
            RefreshNativeMiniBar()
        end)
        b:SetPoint("TOPLEFT", secRpStyle, "TOPLEFT", 10 + col * 95, -26 - row * 30)
        table.insert(optRefreshCallbacks, function() b:SetSelected(PGMLingoWoWDB.rpStyle == st.code, 1.0, 0.58, 0.1) end)
    end

    local secRpCh = CreateWoWSectionBox(p2, 0, -102, 396, 118, "Activer le Style RP sur ces canaux")
    local filterList = {
        { key = "SAY", label = "Dire / Crier" },
        { key = "GUILD", label = "Guilde" },
        { key = "PARTY", label = "Groupe" },
        { key = "RAID", label = "Raid" },
        { key = "WHISPER", label = "Chuchoter (MP)" },
        { key = "PUBLIC", label = "Public (/1, /2)" }
    }
    for i, ch in ipairs(filterList) do
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local cb = CreateWoWNativeCheck(secRpCh, 170, ch.label,
            function() return PGMLingoWoWDB.rpChannels and PGMLingoWoWDB.rpChannels[ch.key] == true end,
            function()
                PGMLingoWoWDB.rpChannels = PGMLingoWoWDB.rpChannels or {}
                PGMLingoWoWDB.rpChannels[ch.key] = not PGMLingoWoWDB.rpChannels[ch.key]
            end)
        cb:SetPoint("TOPLEFT", secRpCh, "TOPLEFT", 10 + col * 190, -26 - row * 27)
    end

    local rpHint = p2:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    rpHint:SetPoint("TOPLEFT", p2, "TOPLEFT", 4, -230)
    rpHint:SetWidth(388)
    rpHint:SetJustifyH("LEFT")
    rpHint:SetText("|cffcbb58aRéécrit uniquement VOS messages envoyés dans un style naturel (pas mot-à-mot). Utilisez |cffffd100!message|r pour envoyer un message normal sans RP.|r")

    -- ================= ONGLET 3 : LANGUE SECRETE =================
    local p3 = optTabPanels[3]
    local secSecret = CreateWoWSectionBox(p3, 0, 0, 396, 92, "Langue Secrète (0 ms, 0 €, 100% exact entre amis PGM)")

    local SEC_LANGS = {
        { code = "NONE", label = "Désactivée" },
        { code = "ELFE", label = "Elfique (Mae')" },
        { code = "ORC", label = "Orc (Lok')" },
        { code = "KLINGON", label = "Klingon (Qap')" }
    }
    for i, sl in ipairs(SEC_LANGS) do
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local b = CreateWoWNativeButton(secSecret, 182, 22, sl.label, function()
            PGMLingoWoWDB.secretLang = sl.code
            QueueSettingsSyncPacket()
            RefreshNativeMiniBar()
        end)
        b:SetPoint("TOPLEFT", secSecret, "TOPLEFT", 10 + col * 194, -26 - row * 30)
        table.insert(optRefreshCallbacks, function() b:SetSelected(PGMLingoWoWDB.secretLang == sl.code, 0.72, 0.35, 1.0) end)
    end

    local secKey = CreateWoWSectionBox(p3, 0, -98, 396, 58, "Clé secrète de guilde (optionnelle — vide = tous les utilisateurs PGM)")
    local keyBox = CreateFrame("EditBox", "PGMLingoSecretKeyInput", secKey, "InputBoxTemplate")
    keyBox:SetWidth(248)
    keyBox:SetHeight(22)
    keyBox:SetPoint("TOPLEFT", secKey, "TOPLEFT", 14, -26)
    keyBox:SetAutoFocus(false)
    keyBox:SetMaxLetters(24)
    keyBox:SetText(PGMLingoWoWDB.secretKey or "")

    local saveKeyBtn = CreateWoWNativeButton(secKey, 112, 22, "Appliquer la clé", function()
        PGMLingoWoWDB.secretKey = string.gsub(keyBox:GetText() or "", "[|\t\r\n]", "")
        keyBox:ClearFocus()
        QueueSettingsSyncPacket()
        RefreshNativeMiniBar()
    end)
    saveKeyBtn:SetPoint("LEFT", keyBox, "RIGHT", 10, 0)
    keyBox:SetScript("OnEnterPressed", function(self)
        PGMLingoWoWDB.secretKey = string.gsub(self:GetText() or "", "[|\t\r\n]", "")
        self:ClearFocus()
        QueueSettingsSyncPacket()
        RefreshNativeMiniBar()
    end)
    keyBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

    local secSecCh = CreateWoWSectionBox(p3, 0, -162, 396, 110, "Activer l'envoi en Langue Secrète sur")
    for i, ch in ipairs(filterList) do
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        local cb = CreateWoWNativeCheck(secSecCh, 170, ch.label,
            function() return PGMLingoWoWDB.secretChannels and PGMLingoWoWDB.secretChannels[ch.key] == true end,
            function()
                PGMLingoWoWDB.secretChannels = PGMLingoWoWDB.secretChannels or {}
                PGMLingoWoWDB.secretChannels[ch.key] = not PGMLingoWoWDB.secretChannels[ch.key]
            end)
        cb:SetPoint("TOPLEFT", secSecCh, "TOPLEFT", 10 + col * 190, -25 - row * 25)
    end

    local secHint = p3:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    secHint:SetPoint("TOPLEFT", p3, "TOPLEFT", 4, -278)
    secHint:SetWidth(388)
    secHint:SetJustifyH("LEFT")
    secHint:SetText("|cffcbb58aVos amis décodent automatiquement même si leur envoi secret est OFF. Max ~75 caractères.|r")

    -- ================= ONGLET 4 : BUG / IDEE (100% DESIGN NATIF BLIZZARD) =================
    local p4 = optTabPanels[4]

    local bugState = {
        cat = "Bug : Mauvaise traduction / Glossaire",
        incChat = true,
        incTech = true,
        incLua = true,
        incAddons = true,
        incShot = false
    }

    local BUG_CATS = {
        { label = "Traduction",     value = "Bug : Mauvaise traduction / Glossaire" },
        { label = "Envoi bloqué",   value = "Bug : Message non envoyé / bloqué" },
        { label = "Affichage",      value = "Bug : Affichage / Superposition / Onglets" },
        { label = "Erreur / Freeze",value = "Bug : Erreur Lua / Freeze / Crash" },
        { label = "Idée",           value = "Idée / Suggestion d'amélioration" },
        { label = "Autre",          value = "Autre retour" }
    }

    local secBugCat = CreateWoWSectionBox(p4, 0, 0, 396, 82, "Type de retour")
    local bugCatButtons = {}
    local function RefreshBugCatButtons()
        for idxC, btnObj in ipairs(bugCatButtons) do
            local isSel = (bugState.cat == BUG_CATS[idxC].value)
            if BUG_CATS[idxC].label == "Idée" then
                btnObj:SetSelected(isSel, 0.25, 0.78, 1.0)
            else
                btnObj:SetSelected(isSel, 1.0, 0.65, 0.12)
            end
        end
    end
    for i, cat in ipairs(BUG_CATS) do
        local col = (i - 1) % 3
        local row = math.floor((i - 1) / 3)
        local b = CreateWoWNativeButton(secBugCat, 120, 22, cat.label, function()
            bugState.cat = cat.value
            RefreshBugCatButtons()
        end)
        b:SetPoint("TOPLEFT", secBugCat, "TOPLEFT", 10 + col * 128, -25 - row * 27)
        bugCatButtons[i] = b
    end
    table.insert(optRefreshCallbacks, RefreshBugCatButtons)
    f._setBugPreset = function(preset)
        if preset == "IDEA" then
            bugState.cat = "Idée / Suggestion d'amélioration"
        else
            bugState.cat = "Bug : Mauvaise traduction / Glossaire"
        end
        RefreshBugCatButtons()
    end

    local secBugMsg = CreateWoWSectionBox(p4, 0, -87, 396, 134, "Pseudo & Description détaillée")
    local authorLbl = secBugMsg:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    authorLbl:SetPoint("TOPLEFT", secBugMsg, "TOPLEFT", 10, -27)
    authorLbl:SetText("Pseudo (optionnel) :")
    authorLbl:SetTextColor(0.85, 0.78, 0.62)

    local defaultAuthor = PGMLingoWoWDB.feedbackAuthor
    if not defaultAuthor or defaultAuthor == "" then
        defaultAuthor = (UnitName and UnitName("player")) or ""
    end
    local bugAuthorBox = CreateFrame("EditBox", "PGMLingoBugAuthorInput", secBugMsg, "InputBoxTemplate")
    bugAuthorBox:SetWidth(242)
    bugAuthorBox:SetHeight(20)
    bugAuthorBox:SetPoint("LEFT", authorLbl, "RIGHT", 10, 0)
    bugAuthorBox:SetAutoFocus(false)
    bugAuthorBox:SetMaxLetters(48)
    bugAuthorBox:SetText(defaultAuthor)
    bugAuthorBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    bugAuthorBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    -- Zone multi-lignes parchemin sombre native Blizzard
    local msgBorder = CreateFrame("Frame", nil, secBugMsg, BACKDROP_TMPL)
    msgBorder:SetPoint("TOPLEFT", secBugMsg, "TOPLEFT", 10, -50)
    msgBorder:SetWidth(376)
    msgBorder:SetHeight(74)
    ApplyWoWBackdrop(
        msgBorder,
        "Interface\\Tooltips\\UI-Tooltip-Background",
        "Interface\\Tooltips\\UI-Tooltip-Border",
        10, 3,
        0.03, 0.025, 0.02, 0.85,
        0.55, 0.45, 0.22, 0.85
    )

    local msgScroll = CreateFrame("ScrollFrame", "PGMLingoBugMsgScroll", msgBorder, "UIPanelScrollFrameTemplate")
    msgScroll:SetPoint("TOPLEFT", msgBorder, "TOPLEFT", 6, -6)
    msgScroll:SetPoint("BOTTOMRIGHT", msgBorder, "BOTTOMRIGHT", -26, 6)

    local bugCommentBox = CreateFrame("EditBox", "PGMLingoBugCommentInput", msgScroll)
    bugCommentBox:SetMultiLine(true)
    bugCommentBox:SetAutoFocus(false)
    bugCommentBox:SetMaxLetters(1200)
    bugCommentBox:SetWidth(338)
    bugCommentBox:SetFontObject("GameFontHighlightSmall")
    bugCommentBox:SetTextColor(0.96, 0.92, 0.82)
    bugCommentBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    bugCommentBox:SetScript("OnTextChanged", function(self)
        if msgScroll.UpdateScrollChildRect then msgScroll:UpdateScrollChildRect() end
    end)
    msgScroll:SetScrollChild(bugCommentBox)

    msgBorder:EnableMouse(true)
    msgBorder:SetScript("OnMouseDown", function() bugCommentBox:SetFocus() end)

    local secBugDiag = CreateWoWSectionBox(p4, 0, -226, 396, 102, "Diagnostics à joindre automatiquement")
    local diagItems = {
        { label = "30 derniers messages",   col = 0, row = 0, get = function() return bugState.incChat end,   tog = function() bugState.incChat = not bugState.incChat end },
        { label = "Logs & config (DPI/rés.)", col = 1, row = 0, get = function() return bugState.incTech end,   tog = function() bugState.incTech = not bugState.incTech end },
        { label = "Erreurs Lua Blizzard",   col = 0, row = 1, get = function() return bugState.incLua end,    tog = function() bugState.incLua = not bugState.incLua end },
        { label = "Liste des add-ons",      col = 1, row = 1, get = function() return bugState.incAddons end, tog = function() bugState.incAddons = not bugState.incAddons end },
        { label = "Capture d'écran zone du chat uniquement", col = 0, row = 2, get = function() return bugState.incShot end, tog = function() bugState.incShot = not bugState.incShot end }
    }
    for _, d in ipairs(diagItems) do
        local cb = CreateFrame("CheckButton", nil, secBugDiag, "UICheckButtonTemplate")
        cb:SetWidth(22)
        cb:SetHeight(22)
        cb:SetPoint("TOPLEFT", secBugDiag, "TOPLEFT", 10 + d.col * 192, -24 - d.row * 24)
        local fs = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        fs:SetText(d.label)
        fs:SetTextColor(0.95, 0.90, 0.78)
        cb:SetChecked(d.get())
        cb:SetScript("OnClick", function(self)
            if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
                pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            end
            d.tog()
            self:SetChecked(d.get())
        end)
    end

    local bugStatus = p4:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bugStatus:SetPoint("TOPLEFT", p4, "TOPLEFT", 4, -337)
    bugStatus:SetWidth(226)
    bugStatus:SetJustifyH("LEFT")
    bugStatus:SetText("|cffcbb58aCentralisé sur pro-gamer.fr (/pgm bug)|r")

    local sendBugBtn = CreateWoWNativeButton(p4, 158, 24, "Envoyer le rapport", function()
        local commentText = string.gsub(bugCommentBox:GetText() or "", "^%s*(.-)%s*$", "%1")
        local authorText = string.gsub(bugAuthorBox:GetText() or "", "^%s*(.-)%s*$", "%1")
        if authorText ~= "" then PGMLingoWoWDB.feedbackAuthor = authorText end

        if commentText == "" and (not bugState.incChat) and (not bugState.incLua) then
            bugStatus:SetText("|cffff6666Écrivez un message ou cochez un diagnostic.|r")
            return
        end
        if PGMLingoWoWDB.mode ~= "AI" then
            bugStatus:SetText("|cffff9900Activez PGM Lingo pour envoyer depuis le jeu.|r")
            return
        end

        bugCommentBox:ClearFocus()
        bugAuthorBox:ClearFocus()
        if DoesFrameOverlapChat(f) then
            f:Hide()
        end
        QueueNativeFeedbackSubmission(
            bugState.cat,
            authorText,
            commentText,
            bugState.incChat,
            bugState.incTech,
            bugState.incLua,
            bugState.incAddons,
            bugState.incShot
        )
        bugCommentBox:SetText("")
        bugStatus:SetText("|cff1eff00✓ Envoyé ! Merci pour votre retour.|r")
        if C_Timer and C_Timer.After then
            C_Timer.After(2.0, function()
                if bugStatus then bugStatus:SetText("|cffcbb58aCentralisé sur pro-gamer.fr (/pgm bug)|r") end
            end)
        end
    end)
    sendBugBtn:SetPoint("TOPRIGHT", p4, "TOPRIGHT", 0, -333)

    optionsFrame = f
    SwitchOptionsTab(1)
    return f
end

OpenOptionsOnTab = function(tabIdx, bugPreset)
    local f = BuildOptionsWindow()
    if bugPreset and f._setBugPreset then
        f._setBugPreset(bugPreset)
    end
    SwitchOptionsTab(tabIdx or 1)
    RefreshOptionsWindow()
    f:Show()
end

RefreshOptionsWindow = function()
    if not optionsFrame then return end
    for i = 1, #optRefreshCallbacks do
        optRefreshCallbacks[i]()
    end
end

ToggleOptionsWindow = function()
    local f = BuildOptionsWindow()
    if f:IsShown() then
        f:Hide()
    else
        RefreshOptionsWindow()
        f:Show()
    end
end

-- ============================================================================
-- 7. MP (/pgmw), POPUP D'OBJETS (/pgmlink) & TRADUCTION SORTANTE IA (1 ENTREE)
-- ============================================================================

local function OpenWhisperBoxToPlayer(targetName)
    targetName = string.gsub(targetName or "", "^%s*(.-)%s*$", "%1")
    if targetName == "" then return end
    local pInfo = PGM_PLAYER_LINKS[NormalizeLinkKey(targetName)]
    -- 1. Si on possede le vrai lien |Hplayer:Nom-Royaume|h d'origine (BG inter-serveur / noms composes),
    --    l'utiliser directement via SetItemRef (100% identique au clic natif Blizzard, ZERO taint !)
    if pInfo and pInfo.link and SetItemRef then
        local ok = pcall(SetItemRef, pInfo.link, pInfo.full, "LeftButton", ChatFrame1)
        if ok then return end
    end
    local realTarget = (pInfo and pInfo.target) or targetName
    -- 2. Fallback officiel Blizzard (JAMAIS eb:SetAttribute qui tainterait ChatFrame1EditBox !)
    if ChatFrame_SendTell then
        ChatFrame_SendTell(realTarget, ChatFrame1)
    elseif ChatFrameUtil and ChatFrameUtil.SendTell then
        ChatFrameUtil.SendTell(realTarget, ChatFrame1)
    end
end

local function SendWhoForPlayer(targetName)
    targetName = string.gsub(targetName or "", "^%s*(.-)%s*$", "%1")
    if targetName == "" then return end
    if C_FriendList and C_FriendList.SetWhoToUi then
        C_FriendList.SetWhoToUi(false)
    elseif SetWhoToUI then
        SetWhoToUI(0)
    end
    if C_FriendList and C_FriendList.SendWho then
        C_FriendList.SendWho('n-"' .. targetName .. '"')
    elseif SendWho then
        SendWho('n-"' .. targetName .. '"')
    end
end

local function MoveChatContextMenuBesideChat()
    if InCombatLockdown and InCombatLockdown() then return end
    if not ChatFrame1 then return end
    if DropDownList1 and DropDownList1:IsShown() and DoesFrameOverlapChat(DropDownList1) then
        pcall(function()
            DropDownList1:ClearAllPoints()
            DropDownList1:SetPoint("BOTTOMLEFT", ChatFrame1, "BOTTOMRIGHT", 12, 0)
        end)
    end
    if Menu and Menu.GetManager then
        local mgr = Menu.GetManager()
        if mgr and mgr.GetOpenMenu then
            local openMenu = mgr:GetOpenMenu()
            if openMenu and DoesFrameOverlapChat(openMenu) then
                pcall(function()
                    openMenu:ClearAllPoints()
                    openMenu:SetPoint("BOTTOMLEFT", ChatFrame1, "BOTTOMRIGHT", 12, 0)
                end)
            end
        end
    end
end

local function OpenPlayerContextMenu(targetName)
    targetName = string.gsub(targetName or "", "^%s*(.-)%s*$", "%1")
    if targetName == "" then return end
    if SetItemRef then
        local pInfo = PGM_PLAYER_LINKS[NormalizeLinkKey(targetName)]
        if pInfo and pInfo.link then
            pcall(SetItemRef, pInfo.link, pInfo.full, "RightButton", ChatFrame1)
        else
            pcall(SetItemRef, "player:" .. targetName, "|Hplayer:" .. targetName .. "|h[" .. targetName .. "]|h", "RightButton", ChatFrame1)
        end
        MoveChatContextMenuBesideChat()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.02, MoveChatContextMenuBesideChat)
        end
    end
end

local function OpenGameLinkPopup(bracketText, isShiftClick)
    local key = NormalizeLinkKey(bracketText)
    if key == "" then return end
    local entry = PGM_HYPERLINKS[key] or PGM_HYPERLINKS["[" .. key .. "]"]
    if not entry then
        for k, v in pairs(PGM_HYPERLINKS) do
            if string.find(k, key, 1, true) or string.find(key, k, 1, true) then
                entry = v
                break
            end
        end
    end
    if entry and entry.link then
        -- Si c'est un lien de message modere Blizzard ([Afficher le message]), prendre un instantane des lignes
        -- existantes avant SetItemRef pour ne recuperer QUE la nouvelle ligne devoilee dans TransformMessages !
        if string.match(entry.link, "^censoredmessage:") then
            local activeChat = GetActiveTranslatableChatFrame() or ChatFrame1
            censorBeforeLines = {}
            if activeChat and activeChat.GetNumMessages and activeChat.GetMessageInfo then
                local okN, n = pcall(activeChat.GetNumMessages, activeChat)
                if okN and type(n) == "number" and n > 0 then
                    for i = math.max(1, n - 40), n do
                        local okM, mText = pcall(activeChat.GetMessageInfo, activeChat, i)
                        if okM and (not IsSecret(mText)) and type(mText) == "string" then
                            censorBeforeLines[mText] = true
                        end
                    end
                end
            end
            awaitingCensorRevealUntil = GetTime() + 0.6
            if SetItemRef then
                pcall(SetItemRef, entry.link, entry.full, "LeftButton", activeChat)
            end
            return
        end
        if isShiftClick and ChatEdit_InsertLink then
            ChatEdit_InsertLink(entry.full)
            return
        end
        local ok = false
        if SetItemRef then
            ok = pcall(SetItemRef, entry.link, entry.full, "LeftButton", ChatFrame1)
        end
        if (not ok or (ItemRefTooltip and not ItemRefTooltip:IsShown())) and ItemRefTooltip and ItemRefTooltip.SetHyperlink then
            ItemRefTooltip:SetOwner(UIParent, "ANCHOR_PRESERVE")
            pcall(ItemRefTooltip.SetHyperlink, ItemRefTooltip, entry.link)
            ItemRefTooltip:Show()
        end
        if ItemRefTooltip and ItemRefTooltip:IsShown() and ChatFrame1 then
            ItemRefTooltip:ClearAllPoints()
            ItemRefTooltip:SetPoint("BOTTOMLEFT", ChatFrame1, "BOTTOMRIGHT", 14, 0)
        end
    end
end

GetActiveChannelKey = function(editBox)
    if not editBox or not editBox.GetAttribute then return "SAY" end
    local okT, chatType = pcall(editBox.GetAttribute, editBox, "chatType")
    if not okT or IsSecret(chatType) or not chatType then return "SAY" end
    if chatType == "WHISPER" then
        local okW, target = pcall(editBox.GetAttribute, editBox, "tellTarget")
        if not okW or IsSecret(target) or not target then target = "" end
        return "WHISPER:" .. string.lower(tostring(target))
    elseif chatType == "CHANNEL" then
        local okC, ch = pcall(editBox.GetAttribute, editBox, "channelTarget")
        if not okC or IsSecret(ch) or not ch then ch = "1" end
        return "CHANNEL:" .. tostring(ch)
    end
    return tostring(chatType)
end

local function HookAllEditBoxesForAIOutgoing()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local eb = _G["ChatFrame" .. i .. "EditBox"]
        if eb and not hookedEditBoxes[eb] then
            hookedEditBoxes[eb] = true

            -- ZERO TAINT ABSOLU SUR ChatFrame1EditBox :
            -- On n'appelle JAMAIS eb:SetScript("OnEnterPressed", ...) !
            -- Seul HookScript (post-hook non destructif) est utilise : /s, /y, /cast, /use, /target restent 100% natifs Blizzard !
            local START_MARKER = "\194\171"   -- '«'
            local MARKER = "\194\164"         -- '¤'
            local MARKER_LEN = string.len(MARKER)
            local INTERCEPT_TRIG = "\194\167" -- '§' (envoye par PGM-Lingo-WoW.exe quand l'utilisateur appuie sur Entree avec traduction armee)
            local TRIG_LEN = string.len(INTERCEPT_TRIG)

            local function ExtractWrappedTranslation(str)
                if not str or str == "" then return nil end
                if string.len(str) <= MARKER_LEN or string.sub(str, -MARKER_LEN) ~= MARKER then
                    return nil
                end
                local withoutEnd = string.sub(str, 1, -MARKER_LEN - 1)
                local lastStart = nil
                local searchPos = 1
                while true do
                    local s, e = string.find(withoutEnd, START_MARKER, searchPos, true)
                    if not s then break end
                    lastStart = e + 1
                    searchPos = e + 1
                end
                if lastStart then
                    return string.sub(withoutEnd, lastStart)
                end
                return nil
            end

            eb:HookScript("OnEditFocusGained", function(self)
                if RefreshNativeMiniBar then RefreshNativeMiniBar() end
                RefreshEditBoxSignalImmediate(self)
            end)

            eb:HookScript("OnEditFocusLost", function()
                readyToSendTranslated = false
                if not awaitingAIPaste then
                    RefreshEditBoxSignalImmediate(nil, "")
                end
            end)

            eb:HookScript("OnHide", function()
                readyToSendTranslated = false
                if not awaitingAIPaste then
                    RefreshEditBoxSignalImmediate(nil, "")
                end
            end)

            eb:HookScript("OnEscapePressed", function()
                awaitingAIPaste = false
                readyToSendTranslated = false
                outgoingLockUntil = 0
                outgoingFallbackAt = 0
                outgoingPendingRawText = nil
                outgoingPendingEditBox = nil
                RefreshEditBoxSignalImmediate(nil, "")
            end)

            eb:HookScript("OnTextChanged", function(self)
                local txt = self:GetText()
                if IsSecret(txt) or type(txt) ~= "string" then return end
                if txt == "" then
                    RefreshEditBoxSignalImmediate(self, "")
                    return
                end

                -- 1. Declencheur '§' envoye par PGM-Lingo-WoW.exe apres avoir avale l'Entree physique :
                --    Blizzard n'a JAMAIS eu son OnEnterPressed modifie -> 0% taint garanti en BG/Raid (/s, /y, /1, /cast) !
                if string.len(txt) > TRIG_LEN and string.sub(txt, -TRIG_LEN) == INTERCEPT_TRIG then
                    local rawText = string.sub(txt, 1, -TRIG_LEN - 1)
                    -- Prefixe "!message" = envoi brut en 0 ms sans traduction !
                    if string.len(rawText) >= 2 and string.sub(rawText, 1, 1) == "!" and string.sub(rawText, 2, 2) ~= "!" then
                        local rawBypass = string.gsub(string.sub(rawText, 2), "^%s+", "")
                        if rawBypass ~= "" then
                            awaitingAIPaste = false
                            readyToSendTranslated = true
                            outgoingLockUntil = 0
                            outgoingFallbackAt = 0
                            outgoingPendingRawText = nil
                            outgoingPendingEditBox = nil
                            self:SetText(rawBypass)
                            RefreshEditBoxSignalImmediate(self, rawBypass)
                            PaintMessagePacket({ r = 255, g = 255, b = 255, payload = "\006" })
                            return
                        end
                    end

                    if PGMLingoWoWDB.mode == "AI" and rawText ~= "" and string.sub(rawText, 1, 1) ~= "/" then
                        local activeChKey = GetActiveChannelKey(self)
                        local chGroup = GetChannelGroupForFilter(activeChKey)
                        local activeSecret = (PGMLingoWoWDB.secretLang and PGMLingoWoWDB.secretLang ~= "NONE" and PGMLingoWoWDB.secretChannels and PGMLingoWoWDB.secretChannels[chGroup]) and PGMLingoWoWDB.secretLang or "NONE"
                        local activeRp = (PGMLingoWoWDB.rpStyle and PGMLingoWoWDB.rpStyle ~= "NONE" and PGMLingoWoWDB.rpChannels and PGMLingoWoWDB.rpChannels[chGroup]) and PGMLingoWoWDB.rpStyle or "NONE"
                        local isChannelDirect = PGMLingoWoWDB.channelOverrides and PGMLingoWoWDB.channelOverrides[activeChKey] == "DIRECT"
                        local shouldTranslate = PGMLingoWoWDB.outEnabled and (not isChannelDirect) and (not ShouldSendInstantlyWithoutTranslation(rawText))
                        local shouldTransformSpecial = (activeSecret ~= "NONE" or activeRp ~= "NONE")

                        if shouldTranslate or shouldTransformSpecial then
                            local rl = PGMLingoWoWDB.readLang or "FR"
                            local om = (PGMLingoWoWDB.outEnabled and not isChannelDirect) and (PGMLingoWoWDB.outMode or "AUTO") or "OFF"
                            local dl = PGMLingoWoWDB.defaultOutLang or "EN"

                            local shieldedRaw = ShieldOutgoingWoWLinks(rawText)
                            outgoingPendingRawText = rawText
                            outgoingPendingEditBox = self
                            awaitingAIPaste = true
                            readyToSendTranslated = false
                            outgoingLockUntil = GetTime() + 3.2
                            outgoingFallbackAt = GetTime() + 3.2
                            self:SetText("")
                            RefreshEditBoxSignalImmediate(self, "")
                            PaintMessagePacket({
                                r = 255,
                                g = 255,
                                b = 255,
                                payload = "\001" .. rl .. "|" .. om .. "|" .. dl .. "|" .. activeChKey .. "|" .. activeRp .. "|" .. activeSecret .. "\t" .. shieldedRaw
                            })
                            return
                        end
                    end

                    -- Secours si le texte n'avait finalement pas besoin d'etre traduit : retirer § et valider
                    readyToSendTranslated = true
                    self:SetText(rawText)
                    RefreshEditBoxSignalImmediate(self, rawText)
                    PaintMessagePacket({ r = 255, g = 255, b = 255, payload = "\006" })
                    return
                end

                -- 2. Retour de traduction ("«texte¤") ou commande clic overlay ("/pgmw ...¤")
                if string.len(txt) > MARKER_LEN and string.sub(txt, -MARKER_LEN) == MARKER then
                    local wrapped = ExtractWrappedTranslation(txt)
                    if wrapped ~= nil then
                        awaitingAIPaste = false
                        outgoingLockUntil = 0
                        outgoingFallbackAt = 0
                        outgoingPendingRawText = nil
                        outgoingPendingEditBox = nil
                        readyToSendTranslated = true
                        local restored = RestoreOutgoingWoWLinks(wrapped)
                        self:SetText(restored)
                        RefreshEditBoxSignalImmediate(self, restored)
                        return
                    end

                    local body = string.sub(txt, 1, -MARKER_LEN - 1)

                    if string.sub(body, 1, 6) == "/pgmw " then
                        local target = string.sub(body, 7)
                        awaitingAIPaste = false
                        outgoingLockUntil = 0
                        outgoingFallbackAt = 0
                        self:SetText("")
                        -- Fermer d'abord proprement l'editbox pour que SetItemRef / ChatFrame_SendTell ouvre un vrai chuchotement (et pas du texte "/w ...") !
                        if ChatEdit_OnEscapePressed then ChatEdit_OnEscapePressed(self) else self:Hide() end
                        if C_Timer and C_Timer.After then
                            C_Timer.After(0.02, function() OpenWhisperBoxToPlayer(target) end)
                        else
                            OpenWhisperBoxToPlayer(target)
                        end
                        return
                    end

                    if string.sub(body, 1, 8) == "/pgmwho " then
                        local target = string.sub(body, 9)
                        awaitingAIPaste = false
                        outgoingLockUntil = 0
                        outgoingFallbackAt = 0
                        self:SetText("")
                        if ChatEdit_OnEscapePressed then ChatEdit_OnEscapePressed(self) else self:Hide() end
                        if C_Timer and C_Timer.After then
                            C_Timer.After(0.01, function() SendWhoForPlayer(target) end)
                        else
                            SendWhoForPlayer(target)
                        end
                        return
                    end

                    if string.sub(body, 1, 7) == "/pgmrp " then
                        local target = string.sub(body, 8)
                        awaitingAIPaste = false
                        outgoingLockUntil = 0
                        outgoingFallbackAt = 0
                        self:SetText("")
                        if ChatEdit_OnEscapePressed then ChatEdit_OnEscapePressed(self) else self:Hide() end
                        if C_Timer and C_Timer.After then
                            C_Timer.After(0.01, function() OpenPlayerContextMenu(target) end)
                        else
                            OpenPlayerContextMenu(target)
                        end
                        return
                    end

                    if string.sub(body, 1, 9) == "/pgmlink " then
                        local linkTarget = string.sub(body, 10)
                        awaitingAIPaste = false
                        outgoingLockUntil = 0
                        outgoingFallbackAt = 0
                        self:SetText("")
                        if ChatEdit_OnEscapePressed then
                            ChatEdit_OnEscapePressed(self)
                        else
                            self:Hide()
                        end
                        if C_Timer and C_Timer.After then
                            C_Timer.After(0.01, function() OpenGameLinkPopup(linkTarget, false) end)
                        else
                            OpenGameLinkPopup(linkTarget, false)
                        end
                        return
                    end

                    if string.sub(body, 1, 10) == "/pgmlinks " then
                        local linkTarget = string.sub(body, 11)
                        awaitingAIPaste = false
                        outgoingLockUntil = 0
                        outgoingFallbackAt = 0
                        self:SetText("")
                        if C_Timer and C_Timer.After then
                            C_Timer.After(0.01, function() OpenGameLinkPopup(linkTarget, true) end)
                        else
                            OpenGameLinkPopup(linkTarget, true)
                        end
                        return
                    end

                    if awaitingAIPaste then
                        awaitingAIPaste = false
                        outgoingLockUntil = 0
                        outgoingFallbackAt = 0
                        outgoingPendingRawText = nil
                        outgoingPendingEditBox = nil
                        readyToSendTranslated = true
                        local restored = RestoreOutgoingWoWLinks(body)
                        self:SetText(restored)
                        RefreshEditBoxSignalImmediate(self, restored)
                        return
                    end
                end

                -- 3. Mise a jour immediate (0 ms) du signal cells[0] selon ce que le joueur tape
                RefreshEditBoxSignalImmediate(self, txt)
            end)
        end
    end
end

HookChatFrame1AddMessage()
HookAllEditBoxesForAIOutgoing()
if hooksecurefunc and ChatEdit_UpdateHeader then
    hooksecurefunc("ChatEdit_UpdateHeader", function()
        if RefreshNativeMiniBar then RefreshNativeMiniBar() end
    end)
end
if hooksecurefunc and FCF_Tab_OnClick then
    hooksecurefunc("FCF_Tab_OnClick", function(self, button)
        if button == "RightButton" then
            MoveChatContextMenuBesideChat()
            if C_Timer and C_Timer.After then
                C_Timer.After(0.02, MoveChatContextMenuBesideChat)
            end
        else
            local _, activeIdx = GetActiveTranslatableChatFrame()
            if activeIdx then QueueActiveTabSwitchIfNeeded(activeIdx) end
        end
    end)
end
if hooksecurefunc and FCF_SelectDockFrame then
    hooksecurefunc("FCF_SelectDockFrame", function(frame)
        HookChatFrame1AddMessage()
        local idx = GetChatFrameIndex(frame)
        if idx and IsTranslatableDockedFrame(frame, idx) then
            if PGMLingoWoWDB.mode == "AI" then
                FlushSingleChatFrameHistory(idx)
            end
            QueueActiveTabSwitchIfNeeded(idx)
        end
    end)
end
if hooksecurefunc and FCF_OpenNewWindow then
    hooksecurefunc("FCF_OpenNewWindow", function()
        HookChatFrame1AddMessage()
        if C_Timer and C_Timer.After then
            C_Timer.After(0.1, function()
                HookChatFrame1AddMessage()
                local _, activeIdx = GetActiveTranslatableChatFrame()
                if activeIdx then
                    FlushSingleChatFrameHistory(activeIdx)
                    QueueActiveTabSwitchIfNeeded(activeIdx)
                end
            end)
        end
    end)
end
if hooksecurefunc and FCF_UnDockFrame then
    hooksecurefunc("FCF_UnDockFrame", function(frame)
        local idx = GetChatFrameIndex(frame)
        if idx and idx ~= 1 and idx ~= 2 then
            RestoreSingleChatFrameNativeHistory(idx)
        end
    end)
end

local hasRunInitialSetup = false
local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
initFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
initFrame:SetScript("OnEvent", function(self, event, isInitialLogin, isReloadingUi)
    if event == "ZONE_CHANGED_NEW_AREA" or (hasRunInitialSetup and not isInitialLogin and not isReloadingUi) then
        -- Lors d'une entree/sortie de BG ou d'instance, synchroniser immediatement l'affichage natif vs overlay traduit !
        if not IsInRestrictedPvPInstance() then
            secretChatUntil = 0
        end
        local nativeNow = IsNativeSecretChatModeActive()
        lastSecretVisualState = nativeNow
        SyncAllChatFramesTextVisibility(PGMLingoWoWDB.mode ~= "AI" or nativeNow)
        if RefreshNativeMiniBar then pcall(RefreshNativeMiniBar) end
        return
    end
    hasRunInitialSetup = true
    if PGMLingoWoWDB.mode == nil then PGMLingoWoWDB.mode = "AI" end
    EnsureChatFrameVisibleNonDestructive()
    -- Laisser ElvUI / Prat / Chatter finir leur initialisation avant d'attacher notre hook proprement
    local function finishInit()
        HookChatFrame1AddMessage()
        HookAllEditBoxesForAIOutgoing()
        UpdateBridgeLayout()
        RefreshNativeMiniBar()
        QueueSettingsSyncPacket()
        if PGMLingoWoWDB.mode == "AI" then
            FlushExistingChatHistoryToOverlay()
        end
    end
    if C_Timer and C_Timer.After then
        C_Timer.After(0.4, finishInit)
    else
        finishInit()
    end
end)

SLASH_PGMLINGO1 = "/pgm"
SLASH_PGMLINGO2 = "/pgmlingo"
SlashCmdList["PGMLINGO"] = function(msg)
    local cmd = string.lower(string.gsub(msg or "", "^%s*(.-)%s*$", "%1"))
    if cmd == "api" or cmd == "key" or cmd == "cle" or cmd == "clé" or cmd == "cles" or cmd == "clés" then
        QueueOpenApiSettingsWindow()
        return
    end
    if cmd == "bug" or cmd == "report" or cmd == "feedback" or cmd == "retour" then
        if OpenOptionsOnTab then OpenOptionsOnTab(4, "BUG") end
        return
    end
    if cmd == "idee" or cmd == "idée" or cmd == "idea" or cmd == "suggestion" then
        if OpenOptionsOnTab then OpenOptionsOnTab(4, "IDEA") end
        return
    end
    if cmd == "config" or cmd == "lingo" or cmd == "opt" or cmd == "options" or cmd == "ui" or cmd == "menu" then
        if ToggleOptionsWindow then ToggleOptionsWindow() end
        return
    end
    if PGMLingoWoWDB.mode == "AI" then
        PGMLingoWoWDB.mode = "OFF"
        RestoreNativeWoWChatHistory()
    else
        PGMLingoWoWDB.mode = "AI"
        QueueSettingsSyncPacket()
        FlushExistingChatHistoryToOverlay()
    end
    EnsureChatFrameVisibleNonDestructive()
    RefreshNativeMiniBar()
end

SLASH_PGMWHISPER1 = "/pgmw"
SlashCmdList["PGMWHISPER"] = function(targetName)
    if C_Timer and C_Timer.After then
        C_Timer.After(0.02, function() OpenWhisperBoxToPlayer(targetName) end)
    else
        OpenWhisperBoxToPlayer(targetName)
    end
end

SLASH_PGMWHO1 = "/pgmwho"
SlashCmdList["PGMWHO"] = function(targetName)
    SendWhoForPlayer(targetName)
end

SLASH_PGMLINK1 = "/pgmlink"
SlashCmdList["PGMLINK"] = function(linkTarget)
    if C_Timer and C_Timer.After then
        C_Timer.After(0.02, function() OpenGameLinkPopup(linkTarget) end)
    else
        OpenGameLinkPopup(linkTarget)
    end
end
