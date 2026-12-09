local cfg = esoteric_shelf.cfg
-- ----- geometry -------------------------------------------------------------
local PAD, GAP, COLS = cfg.PAD, cfg.GAP, cfg.COLS
local CELL = cfg.ICON_SIZE + GAP
local GRID_W = COLS * cfg.ICON_SIZE + (COLS - 1) * GAP
local function SectionHeight(slots)
    local rows = math.ceil(slots / COLS)
    return rows * cfg.ICON_SIZE + (rows - 1) * GAP
end
-- ----- action handlers ------------------------------------------------------
local function ReadyCheck()
    if GetNumPartyMembers() > 0 or GetNumRaidMembers() > 0 then
        DoReadyCheck()
    else
        print(
            "|cffffd200esoteric_shelf:|r You must be in a group to ready check."
        )
    end
end
local function TradeFocus()
    InitiateTrade("focus")
end
-- Everything you can dismiss with one click: trade, static popups, ready
-- check, LFD role check and the dungeon-ready dialog.
local ACCEPT_BUTTONS = {
    "StaticPopup1Button1",
    "StaticPopup2Button1",
    "StaticPopup3Button1",
    "StaticPopup4Button1",
    "ReadyCheckFrameYesButton",
    "LFDRoleCheckPopupAcceptButton",
    "LFDDungeonReadyDialogEnterDungeonButton",
}
local function AcceptAll()
    AcceptTrade()
    for i = 1, #ACCEPT_BUTTONS do
        local btn = _G[ACCEPT_BUTTONS[i]]
        if btn and btn:IsVisible() then
            btn:Click()
        end
    end
end
local function QueueLFD()
    ShowUIPanel(LFDParentFrame)
    LFDQueueFrameFindGroupButton:Click()
end
local function MaxCamera()
    SetCVar("cameraDistanceMaxFactor", 5)
    SetView(5)
    CameraZoomOut(15)
end
local function OpenMacro()
    if not InCombatLockdown() then
        ShowMacroFrame()
    end
end
local function Elv()
    return ElvUI and ElvUI[1]
end
local function ElvOptions()
    local e = Elv()
    if not e then
        return
    end
    -- AceConfigDialog only exists once ElvUI_OptionsUI has been loaded,
    -- so a live dialog means the options window is already open.
    local acd = e.Libs and e.Libs.AceConfigDialog
    if acd and acd.OpenFrames and acd.OpenFrames.ElvUI then
        return
    end
    e:ToggleOptionsUI() -- loads ElvUI_OptionsUI if needed, handles combat
end
local function ElvMovers()
    local e = Elv()
    if not e then
        return
    end
    if e.ConfigurationMode then
        if ElvUIMoverPopupWindow then
            ElvUIMoverPopupWindow:Show()
        end
        return
    end
    e:ToggleMoveMode("ALL")
end
local function MoveAnything()
    if
        MovAny
        and MovAny.ToggleGUI
        and not (MAOptions and MAOptions:IsShown())
    then
        MovAny:ToggleGUI()
    end
end
local function ShowOptions(panel)
    HideUIPanel(GameMenuFrame)
    ShowUIPanel(panel)
end
local function KeyBindings()
    HideUIPanel(GameMenuFrame)
    if not KeyBindingFrame then
        KeyBindingFrame_LoadUI()
    end
    ShowUIPanel(KeyBindingFrame)
end
local function InterfaceOptions()
    HideUIPanel(GameMenuFrame)
    ShowUIPanel(InterfaceOptionsFrame)
    -- twice on purpose: the first call only loads the panel, the second selects it
    InterfaceOptionsFrame_OpenToCategory("Controls")
    InterfaceOptionsFrame_OpenToCategory("Controls")
end
-- ----- helpers for the other esoteric_* addons ------------------------------
-- Run another addon's slash command without having to know what it called its
-- SlashCmdList entry: the client builds hash_SlashCmdList from the SLASH_*
-- globals, so finding the global that holds "/esoteric_banner" hands us the
-- exact key. Scanned per click only, so nothing is cached stale.
local function RunSlash(cmd, arg)
    for k, v in pairs(_G) do
        if type(k) == "string" and v == cmd and k:sub(1, 6) == "SLASH_" then
            local key = k:match("^SLASH_(.-)%d+$")
            local handler = key and SlashCmdList[key]
            if type(handler) == "function" then
                handler(arg or "")
                return
            end
        end
    end
    print("|cffffd200esoteric_shelf:|r " .. cmd .. " is not available.")
end
local function Slash(cmd, arg)
    return function()
        RunSlash(cmd, arg)
    end
end
-- Each esoteric_* addon parks a global under its own name; fall back to the
-- addon list in case one of them is named differently on disk.
local function AddonOn(name)
    if _G[name] then
        return true
    end
    return IsAddOnLoaded and IsAddOnLoaded(name) and true or false
end
-- AdiBags and the stock bags keep their own container frames.
local BAG_FRAMES = {
    "AdiBagsContainer1",
    "ContainerFrameCombinedBags",
    "ContainerFrame1",
    "ContainerFrame2",
    "ContainerFrame3",
    "ContainerFrame4",
    "ContainerFrame5",
}
local function BagsOpen()
    for i = 1, #BAG_FRAMES do
        local fr = _G[BAG_FRAMES[i]]
        if fr and fr:IsShown() then
            return true
        end
    end
    return false
end
local function Bag(open)
    if BagsOpen() ~= open then
        ToggleBackpack()
    end
end
local function OpenBag()
    Bag(true)
end
local function CloseBag()
    Bag(false)
end
local function Char(open)
    if InCombatLockdown() then
        return
    end
    local shown = CharacterFrame:IsShown()
    if open and not shown then
        ToggleCharacter("PaperDollFrame")
    elseif not open and shown then
        HideUIPanel(CharacterFrame)
    end
end
local function OpenChar()
    Char(true)
end
local function CloseChar()
    Char(false)
end
-- ----- the deck contents ----------------------------------------------------
-- { label, tooltip, icon, run[, opts] }. `false` leaves a hole so the rows stay
-- grouped. `opts` is optional:
--   addon  = "esoteric_x"  hide the slot entirely unless that addon is loaded
--   secure = "FrameName"   secure action button that presses someone else's
--                          button, instead of running `run` (leave run false)
--   mod    = "shift"       the click does nothing unless that modifier is held
--                          (with `secure`, it becomes the "<mod>-clickbutton"
--                          prefix so the secure code enforces it itself)
local ACTIONS = {
    { "TradeF", "Trade focus target", "INV_Misc_Coin_02", TradeFocus },
    {
        "Accept",
        "Accept trade, dialogs, RDF etc",
        "Spell_ChargePositive",
        AcceptAll,
    },
    {
        "RC",
        "Start a ready check (group only)",
        "Spell_Holy_DivineSpirit",
        ReadyCheck,
    },
    { "RDF", "Show and queue the Dungeon Finder", "INV_Misc_Map_01", QueueLFD },
    {
        "ClearT",
        "Clear your current target",
        "Ability_Hunter_SniperShot",
        ClearTarget,
    },
    { "Sheath", "Draw or sheathe your weapons", "INV_Sword_34", ToggleSheath },
    {
        "CamV",
        "Max camera distance and zoom all the way out",
        "Ability_Hunter_EagleEye",
        MaxCamera,
    },
    {
        "Played",
        "Show time played on this character (/played)",
        "INV_Misc_PocketWatch_01",
        RequestTimePlayed,
    },
    { "Macro", "Open the macro window", "INV_Scroll_03", OpenMacro },
    { "ElvUI", "Open the ElvUI options", "INV_Misc_Gear_01", ElvOptions },
    {
        "ElvMov",
        "Toggle ElvUI's frame movers",
        "INV_Misc_Wrench_01",
        ElvMovers,
        { mod = "shift" },
    },
    { "MovAny", "Open the MoveAnything window", "INV_Hammer_01", MoveAnything },
    {
        "Sound",
        "Open the sound options",
        "INV_Misc_Horn_02",
        function()
            ShowOptions(AudioOptionsFrame)
        end,
    },
    {
        "Video",
        "Open the video options",
        "INV_Misc_Spyglass_02",
        function()
            ShowOptions(VideoOptionsFrame)
        end,
    },
    { "Keys", "Open the key binding options", "INV_Misc_Key_01", KeyBindings },
    {
        "Inter",
        "Open the interface options",
        "INV_Misc_Book_09",
        InterfaceOptions,
    },
}
-- ----- the external addons --------------------------------------------------
-- Eat / drink / buff / cancel-buff must press another addon's button, and in
-- combat only a SecureActionButtonTemplate may do that, so those entries carry
-- a `secure` target and get no OnClick script of their own.
local EXTERNAL = {
    {
        "Banner",
        "Toggle the bottom banner (esoteric_banner)",
        "INV_BannerPVP_01",
        Slash("/esoteric_banner"),
        { addon = "esoteric_banner" },
    },
    {
        "Eat",
        "Eat the best food you have (esoteric_consumption)",
        "INV_Misc_Food_15",
        false,
        {
            addon = "esoteric_consumption",
            secure = "esoteric_consumptionEatButton",
        },
    },
    {
        "Drink",
        "Drink the best drink you have (esoteric_consumption)",
        "INV_Drink_07",
        false,
        {
            addon = "esoteric_consumption",
            secure = "esoteric_consumptionDrinkButton",
        },
    },
    {
        "Count",
        "Report food and drink to party chat (esoteric_consumption count)",
        "INV_Misc_Note_02",
        Slash("/esoteric_consumption", "count"),
        { addon = "esoteric_consumption" },
    },
    {
        "Buff",
        "Buff the party (esoteric_fortified)",
        "Spell_Holy_WordFortitude",
        false,
        { addon = "esoteric_fortified", secure = "esoteric_fortifiedButton" },
    },
    {
        "ClrBf",
        "Shift-click: cancel your own buffs (esoteric_fortified)",
        "Spell_Holy_DispelMagic",
        false,
        {
            addon = "esoteric_fortified",
            secure = "esoteric_fortifiedCancelButton",
            mod = "shift",
        },
    },
    {
        "Slots",
        "Open the slots window (esoteric_slots)",
        "Interface\\PaperDoll\\UI-PaperDoll-Slot-Head",
        Slash("/esoteric_slots"),
        { addon = "esoteric_slots" },
    },
}
for i = 1, #EXTERNAL do
    ACTIONS[#ACTIONS + 1] = EXTERNAL[i]
end
-- Pad the new group to whole rows: the tail below was hand-placed for the
-- original length, so this keeps rui/Logout/Bag/BagC/Quit exactly where they
-- are (Quit stays in the bottom-right corner) whatever COLS is.
for i = 1, (COLS - #EXTERNAL % COLS) % COLS do
    ACTIONS[#ACTIONS + 1] = false
end
-- Tail: right-aligned reload/logout pair, then the bags with Quit in the corner.
local TAIL = {
    {
        "rui",
        "Reload the user interface (/reloadui)",
        "Trade_Engineering",
        ReloadUI,
        { mod = "shift" },
    },
    false,
    {
        "Logout",
        "Log out to the character selection screen",
        "INV_Misc_Key_03",
        Logout,
        { mod = "shift" },
    },
    {
        "Quit",
        "Exit the game",
        "INV_Misc_Key_04",
        Quit,
        { mod = "shift" },
    },
    { "Bag", "Open your bags", "INV_Misc_Bag_10", OpenBag },
    { "BagC", "Close your bags", "INV_Misc_Bag_08", CloseBag },
    false,
    false,
}
for i = 1, #TAIL do
    ACTIONS[#ACTIONS + 1] = TAIL[i]
end
-- cfg.EMOTES is { label, emote, icon }; baked into the same shape as ACTIONS.
local EMOTES = {}
for i, e in ipairs(cfg.EMOTES) do
    EMOTES[i] = {
        e[1],
        "/" .. strlower(e[2]),
        e[3],
        function()
            DoEmote(e[2])
        end,
    }
end
-- ----- the deck frame -------------------------------------------------------
-- Static: no SetMovable, no drag bar, no title. Sits just inside the right
-- edge of the screen, vertically centred with a slight offset.
local f = CreateFrame("Frame", "esoteric_shelfFrame", UIParent)
local eH, aH = SectionHeight(#EMOTES), SectionHeight(#ACTIONS)
f:SetSize(PAD * 2 + GRID_W, PAD * 2 + eH + cfg.SECTION_GAP + aH)
f:SetPoint("RIGHT", UIParent, "RIGHT", cfg.X, cfg.Y)
-- One shared Font object: ElvUI's font when it is installed, FRIZQT otherwise.
local LABEL_FONT = CreateFont("esoteric_shelfLabelFont")
for _, path in ipairs({
    "Interface\\AddOns\\ElvUI\\Media\\Fonts\\homespun.ttf",
    "Interface\\AddOns\\ElvUI\\Core\\Media\\Fonts\\PT Sans Narrow.ttf",
    "Fonts\\FRIZQT__.TTF",
}) do
    LABEL_FONT:SetFont(path, cfg.FONT_SIZE, "OUTLINE, MONOCHROME")
    if LABEL_FONT:GetFont() then
        break
    end
end
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BACKDROP = { edgeFile = WHITE, edgeSize = 1 }
local function IconPath(tex)
    if not tex or tex == "" then
        return "Interface\\Icons\\INV_Misc_QuestionMark"
    end
    if tex:find("\\", 1, true) then
        return tex
    end
    return "Interface\\Icons\\" .. tex
end
-- ----- hover / opacity ------------------------------------------------------
local buttons = {}
local lastOnDeck, lastOnBtn, lastTarget
-- A child button swallows its parent's OnEnter/OnLeave, so instead of relying
-- on those events we ask the client what is under the cursor and walk up its
-- parent chain: that tells us both "is the cursor anywhere on the deck" and
-- "which button is it on".
local function HoverState()
    local m, onDeck, onBtn = GetMouseFocus(), false, nil
    while m do
        if m == f then
            onDeck = true
        end
        if m.isDeckButton then
            onBtn = m
        end
        m = m:GetParent()
    end
    return onDeck, onBtn
end
-- Hovered button beats "on deck" beats "something is targeted" beats idle.
local function TargetAlpha(b, onDeck, onBtn, hasTarget)
    if b == onBtn then
        return cfg.ALPHA_HOVER
    end
    if onDeck then
        return cfg.ALPHA_FRAME
    end
    return hasTarget and cfg.ALPHA_TARGET or cfg.ALPHA_IDLE
end
-- Only recomputes *targets*; the fading itself happens in OnUpdate.
local function Refresh(force)
    local onDeck, onBtn = HoverState()
    local hasTarget = UnitExists("target") -- any mob or player
    if
        not force
        and onDeck == lastOnDeck
        and onBtn == lastOnBtn
        and hasTarget == lastTarget
    then
        return
    end
    lastOnDeck, lastOnBtn, lastTarget = onDeck, onBtn, hasTarget
    for i = 1, #buttons do
        local b = buttons[i]
        b.targetAlpha = TargetAlpha(b, onDeck, onBtn, hasTarget)
    end
end
-- ----- button construction --------------------------------------------------
local MOD_DOWN = {
    shift = IsShiftKeyDown,
    ctrl = IsControlKeyDown,
    alt = IsAltKeyDown,
}
local function ModHeld(mod)
    local check = MOD_DOWN[mod]
    return not check or check()
end
local function OnClick(self)
    if not ModHeld(self.needMod) then
        return -- e.g. shift-click required, plain click is ignored
    end
    self.run()
end
local function OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT") -- deck lives on the right edge
    GameTooltip:SetText(self.label, 1, 1, 1)
    GameTooltip:AddLine(self.tip, 0.7, 0.7, 0.7)
    if self.needMod then
        local label = self.needMod:sub(1, 1):upper() .. self.needMod:sub(2)
        GameTooltip:AddLine(label .. "-click", 1, 0.82, 0)
    end
    GameTooltip:Show()
end
local function OnLeave()
    GameTooltip:Hide()
end
local function MakeButton(spec, slot, topOffset)
    local opts = spec[5] or {}
    local secure = opts.secure
    local b
    if secure then
        -- Secure template: it owns OnClick, so no script of ours may be set.
        -- `type click` is the 3.3.5 attribute protocol for pressing another
        -- frame. `clickbutton` must be armed with the frame *object* (see
        -- Arm() below): SecureTemplates just does clickButton:Click() on the
        -- raw attribute value, so a frame *name* only errors.
        b = CreateFrame("Button", nil, f, "SecureActionButtonTemplate")
        b:SetAttribute("type", "click")
        b:SetAttribute("type1", "click")
        b.secureName = secure
        b.securePrefix = opts.mod and (opts.mod .. "-") or "" -- e.g. "shift-"
    else
        b = CreateFrame("Button", nil, f)
        b:SetScript("OnClick", OnClick)
        b.needMod = opts.mod -- "shift": a plain click is a no-op
    end
    b:SetSize(cfg.ICON_SIZE, cfg.ICON_SIZE)
    b:RegisterForClicks("LeftButtonDown") -- left click only, no right-click hide
    b.isDeckButton = true -- tag used by HoverState()
    b.label, b.tip, b.run = spec[1], spec[2], spec[4]
    b.needAddon = opts.addon
    b:SetBackdrop(BACKDROP)
    b:SetBackdropBorderColor(0, 0, 0, 0.5)
    -- Icon (the crop trims the baked-in rounded corners -> square)
    b.icon = b:CreateTexture(nil, "BACKGROUND")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexture(IconPath(spec[3]))
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetPushedTexture(WHITE)
    local pushed = b:GetPushedTexture()
    pushed:SetVertexColor(0, 0, 0, 0.4)
    pushed:SetAllPoints(b.icon)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:GetHighlightTexture():SetAllPoints(b.icon)
    -- Label inside the icon, bottom right corner
    b.text = b:CreateFontString(nil, "OVERLAY")
    b.text:SetFontObject(LABEL_FONT)
    b.text:SetText(spec[1])
    b.text:SetPoint("BOTTOMRIGHT", -1, 1)
    b.text:SetJustifyH("RIGHT")
    b:SetScript("OnEnter", OnEnter)
    b:SetScript("OnLeave", OnLeave)
    b.targetAlpha = cfg.ALPHA_IDLE
    b:SetAlpha(cfg.ALPHA_IDLE)
    if opts.addon or secure then
        b:Hide() -- Resolve() shows it once the addon behind it exists
    end
    local col, row = (slot - 1) % COLS, math.floor((slot - 1) / COLS)
    b:SetPoint(
        "TOPLEFT",
        f,
        "TOPLEFT",
        PAD + col * CELL,
        -(PAD + topOffset + row * CELL)
    )
    buttons[#buttons + 1] = b
end
-- Fixed placement: emotes on top, utility actions below the section gap.
local function Build(list, topOffset)
    for slot = 1, #list do
        local spec = list[slot]
        if spec then
            MakeButton(spec, slot, topOffset)
        end
    end
end
Build(EMOTES, 0)
Build(ACTIONS, eH + cfg.SECTION_GAP)
-- ----- external addon availability ------------------------------------------
-- The deck is built once at load, but the addons it drives may load before or
-- after us and may not be installed at all, so arming and visibility are
-- deferred: `clickbutton` needs the real frame, which only exists after that
-- addon has run, and SetAttribute/SetShown on a secure button are only legal
-- out of combat.
local function Arm(b)
    local target = _G[b.secureName or ""]
    -- a global that exists but is not a button would fail exactly like before
    if not target or not target.Click then
        return false
    end
    if b.armedTo ~= target then
        b:SetAttribute(b.securePrefix .. "clickbutton", target)
        b:SetAttribute(b.securePrefix .. "clickbutton1", target)
        b.armedTo = target
    end
    return true
end
local function Available(b)
    if b.needAddon and not AddonOn(b.needAddon) then
        return false
    end
    if b.secureName and not Arm(b) then
        return false
    end
    return true
end
local function Resolve()
    if InCombatLockdown() then
        return -- retried on PLAYER_REGEN_ENABLED
    end
    for i = 1, #buttons do
        local b = buttons[i]
        if b.needAddon or b.secureName then
            local show = Available(b)
            if b:IsShown() ~= show then
                if show then
                    b:Show()
                else
                    b:Hide()
                end
            end
        end
    end
end
local resolver = CreateFrame("Frame")
resolver:RegisterEvent("ADDON_LOADED")
resolver:RegisterEvent("PLAYER_LOGIN")
resolver:RegisterEvent("PLAYER_REGEN_ENABLED")
resolver:SetScript("OnEvent", function(_, event, name)
    -- only react to addons we care about, not the hundred others
    if event == "ADDON_LOADED" and not (name and name:find("^esoteric_")) then
        return
    end
    Resolve()
end)
-- Poll mouse focus and the current target once per frame, then ease every
-- alpha toward its target. Only a handful of alphas are touched, and doing it
-- this way avoids every OnEnter/OnLeave ordering problem when the cursor
-- slides from one icon onto its neighbour.
f:SetScript("OnUpdate", function(_, elapsed)
    Refresh(false)
    local step = math.min(1, elapsed * cfg.FADE_RATE)
    for i = 1, #buttons do
        local b = buttons[i]
        local cur, tgt = b:GetAlpha(), b.targetAlpha
        if cur ~= tgt then
            local a = cur + (tgt - cur) * step
            b:SetAlpha(math.abs(tgt - a) < 0.005 and tgt or a) -- settle exactly
        end
    end
end)
f:SetScript("OnShow", function()
    for i = 1, #buttons do
        buttons[i].targetAlpha = cfg.ALPHA_IDLE
        buttons[i]:SetAlpha(cfg.ALPHA_IDLE)
    end
    Refresh(true) -- fades up from idle on show
end)
-- ----- slash command (the only way to hide the deck) ------------------------
SLASH_ESOTERICSHELF1 = "/esh" -- avoid conflict with esoteric_slots
SLASH_ESOTERICSHELF2 = "/eshelf"
SLASH_ESOTERICSHELF3 = "/esoteric_shelf"
SlashCmdList["ESOTERICSHELF"] = function()
    if f:IsShown() ~= show then
        if show then
            f:Show()
        else
            f:Hide()
        end
    end
end
-- ----- key binds ------------------------------------------------------------
-- No binding can run Lua directly, so each bind gets a hidden click button and
-- a CLICK binding pointing at it.
BINDING_HEADER_ESOTERICSHELF = "esoteric_shelf"
local BINDS = {
    -- ALT-SHIFT-x works, SHIFT-ALT-x does not(!)
    { "esoteric_shelfOpenBagBind", "Open Bag", "ALT-B", OpenBag },
    { "esoteric_shelfCloseBagBind", "Close Bag", "ALT-SHIFT-B", CloseBag },
    { "esoteric_shelfOpenCharBind", "Open Char", "ALT-C", OpenChar },
    { "esoteric_shelfCloseCharBind", "Close Char", "ALT-SHIFT-C", CloseChar },
}
local function ApplyBinds()
    for i = 1, #BINDS do
        local name, label, key, run =
            BINDS[i][1], BINDS[i][2], BINDS[i][3], BINDS[i][4]
        local btn = _G[name] or CreateFrame("Button", name, UIParent)
        btn:Hide() -- Click() ignores visibility
        btn:RegisterForClicks("AnyUp")
        btn:SetScript("OnClick", run)
        local action = "CLICK " .. name .. ":LeftButton"
        _G["BINDING_NAME_" .. action] = label -- only read if listed in the UI
        -- bind ONCE, so the player's own rebinds survive a relog
        if not GetBindingKey(action) then
            SetBinding(key, action)
        end
    end
    SaveBindings(GetCurrentBindingSet()) -- without this it's memory-only
end
local binder = CreateFrame("Frame")
binder:RegisterEvent("PLAYER_LOGIN")
binder:RegisterEvent("PLAYER_REGEN_ENABLED")
binder:SetScript("OnEvent", function(self)
    if InCombatLockdown() then
        return
    end -- retried on PLAYER_REGEN_ENABLED
    self:UnregisterAllEvents()
    ApplyBinds()
end)
