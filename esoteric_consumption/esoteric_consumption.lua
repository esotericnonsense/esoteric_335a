local format = string.format
local cfg = esoteric_consumption.cfg

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage(
        "|cff33ff99esoteric_consumption:|r " .. tostring(msg)
    )
end

local function OnOff(v)
    return v and "|cff20ff20on|r" or "|cffff2020off|r"
end

--=========================================================================
-- 1) item scan -- tooltip parsing, classified once per item ID
--=========================================================================
local scanTip = CreateFrame(
    "GameTooltip",
    "esoteric_consumptionScanTip",
    UIParent,
    "GameTooltipTemplate"
)
scanTip:SetOwner(UIParent, "ANCHOR_NONE")

local function ScanText(bag, slot)
    scanTip:ClearLines()
    scanTip:SetBagItem(bag, slot)
    local n = scanTip.NumLines and scanTip:NumLines() or 32
    local parts = {}
    for i = 1, n do
        local fs = _G["esoteric_consumptionScanTipTextLeft" .. i]
        local line = fs and fs:GetText()
        if not line then
            break
        end
        parts[i] = line
    end
    return (string.gsub(table.concat(parts, " "), ",", ""))
end

-- aura names of the "eating" / "drinking" buffs; learned from item spells too
local aura = {
    food = { Food = true },
    drink = { Drink = true },
    fed = { ["Well Fed"] = true },
}
local cache = {}

local function Learn(kind, name)
    if name and name ~= "" then
        aura[kind][name] = true
    end
end

local function ItemData(bag, slot)
    local texture, count, locked, quality, _, _, link =
        GetContainerItemInfo(bag, slot)
    if not link or not count or count < 1 then
        return nil
    end
    local id = tonumber(link:match("item:(%d+)"))
    if not id then
        return nil
    end
    local d = cache[id]
    if d == nil then
        local text = ScanText(bag, slot)
        local lower = text:lower()
        local spell = GetItemSpell(id) or GetItemSpell(link) or ""
        local spellLower = spell:lower()
        local isFood = lower:find("while eating", 1, true) ~= nil
            or text:find("%d+ health over %d+ sec") ~= nil
            or spellLower:find("food", 1, true) ~= nil
        local isDrink = lower:find("while drinking", 1, true) ~= nil
            or text:find("%d+ mana over %d+ sec") ~= nil
            or spellLower:find("drink", 1, true) ~= nil
        if not isFood and not isDrink then
            d = false
        else
            d = {
                isFood = isFood,
                isDrink = isDrink,
                hp = tonumber(text:match("(%d+) health"))
                    or (isFood and 1 or 0),
                mp = tonumber(text:match("(%d+) mana")) or (isDrink and 1 or 0),
                buff = lower:find("well fed", 1, true) ~= nil,
                spell = spell,
            }
            if isFood then
                Learn("food", spell)
            end
            if isDrink then
                Learn("drink", spell)
            end
        end
        cache[id] = d
    end
    if not d then
        return nil
    end
    local name, _, iQuality, _, req = GetItemInfo(link)
    return {
        id = id,
        bag = bag,
        slot = slot,
        count = count,
        locked = locked,
        link = link,
        name = name or link,
        icon = texture,
        quality = iQuality or quality or 1,
        req = req or 0,
        hp = d.hp,
        mp = d.mp,
        isFood = d.isFood,
        isDrink = d.isDrink,
        buff = d.buff,
        spell = d.spell,
    }
end

--=========================================================================
-- 2) already eating / drinking?
--=========================================================================
local function HasAura(set)
    for i = 1, 40 do
        local name = UnitBuff("player", i)
        if not name then
            return false
        end
        if set[name] then
            return true
        end
    end
    return false
end

local busyAt = { food = 0, drink = 0 }

-- the aura shows up a moment after /use, so stay "busy" for a short grace
local function Busy(kind, active)
    if active then
        busyAt[kind] = GetTime()
        return true
    end
    return GetTime() - busyAt[kind] < 2
end

--=========================================================================
-- 3) rank what is in the bags
--=========================================================================
local function Copy(t)
    local c = {}
    for k, v in pairs(t) do
        c[k] = v
    end
    return c
end

local function Add(list, byID, e)
    local prev = byID[e.id]
    if prev then
        prev.count = prev.count + e.count
    else
        byID[e.id] = e
        list[#list + 1] = e
    end
end

local function Better(a, b)
    if a.tier ~= b.tier then
        return a.tier > b.tier
    end
    if a.amount ~= b.amount then
        return a.amount > b.amount
    end
    if a.quality ~= b.quality then
        return a.quality > b.quality
    end
    return a.name < b.name
end

local function Collect()
    local foods, drinks = {}, {}
    local foodBy, drinkBy = {}, {}
    local level = UnitLevel("player")
    local _, class = UnitClass("player")
    local hasMana = class ~= "WARRIOR"
        and class ~= "ROGUE"
        and class ~= "DEATHKNIGHT"
    local wellFed = HasAura(aura.fed)
    for bag = 0, 4 do
        for slot = 1, (GetContainerNumSlots(bag) or 0) do
            local e = ItemData(bag, slot)
            if e and not e.locked and e.req <= level then
                if e.isFood and e.hp > 0 then
                    e.tier = (cfg.PREFER_BUFF and e.buff)
                            and (wellFed and -1 or 1)
                        or 0
                    e.amount = e.hp
                    Add(foods, foodBy, e)
                end
                if e.isDrink and e.mp > 0 and hasMana then
                    -- an item that is both food and water needs its own entry
                    local drink = (e.isFood and e.hp > 0) and Copy(e) or e
                    drink.tier, drink.amount = 0, e.mp
                    Add(drinks, drinkBy, drink)
                end
            end
        end
    end
    table.sort(foods, Better)
    table.sort(drinks, Better)
    return foods, drinks
end

--=========================================================================
-- 4) "how many are left" report
--=========================================================================
-- Zone names exactly as the enUS client returns them. GetZoneText() is
-- localized, so on a deDE/frFR client these strings differ -- add them here.
local CITY = {
    ["Stormwind City"] = true,
    ["Ironforge"] = true,
    ["Darnassus"] = true,
    ["The Exodar"] = true,
    ["Orgrimmar"] = true,
    ["Thunder Bluff"] = true,
    ["Undercity"] = true,
    ["Silvermoon City"] = true,
    ["Shattrath City"] = true, -- neutral sanctuaries
    ["Dalaran"] = true,
}

local function Channel()
    if GetNumRaidMembers() > 0 then
        return "RAID"
    end
    if GetNumPartyMembers() > 0 then
        return "PARTY"
    end
    if IsInInstance() then
        return "SAY"
    end
    local zone = GetRealZoneText()
    if not zone or zone == "" then
        zone = GetZoneText()
    end
    return CITY[zone] and nil or "SAY" -- no /say spam in a capital
end

local function SendCount(doFood, doWater, auto)
    local foods, drinks = Collect()
    local lines = {}
    local function line(list, title, unit)
        if #list == 0 then
            return title .. " 0 [!]"
        end
        local best, total = list[1].amount, 0
        for _, e in ipairs(list) do
            if e.amount == best then
                total = total + e.count
            end
        end
        if auto then
            return format("%s %d remaining [%d %s]", title, total, best, unit)
        end
        return format("%s %d [%d %s]", title, total, best, unit)
    end
    if doWater then
        lines[#lines + 1] =
            line(drinks, auto and "drinking!" or "water:", "mana")
    end
    if doFood then
        lines[#lines + 1] = line(foods, auto and "eating!" or "food:", "hp")
    end
    local text = (auto and "" or "remaining: ") .. table.concat(lines, " - ")
    if #text > 250 then
        text = text:sub(1, 247) .. "..."
    end
    local channel = Channel()
    if channel then
        SendChatMessage(text, channel)
    else
        Print(text)
    end
end

--=========================================================================
-- 5) report once, on the tick where eating / drinking actually starts
--=========================================================================
local pending = { food = false, drink = false, due = 0 }
local primed, wasFood, wasDrink = false, false, false

local function NoteStart(kind)
    if not cfg.PARTY_REPORT then
        return
    end
    if kind == "food" and not cfg.REPORT_EAT then
        return
    end
    if kind == "drink" and not cfg.REPORT_DRINK then
        return
    end
    pending[kind] = true
    -- small delay: the item has left the bag by then, and a simultaneous
    -- eat + drink still goes out as a single line
    pending.due = GetTime() + 0.5
end

local function WatchAuras(f, d)
    if not primed then
        primed, wasFood, wasDrink = true, f, d
        return
    end
    if f and not wasFood then
        NoteStart("food")
    end
    if d and not wasDrink then
        NoteStart("drink")
    end
    wasFood, wasDrink = f, d
    if (pending.food or pending.drink) and GetTime() >= pending.due then
        local rf, rd = pending.food and f, pending.drink and d
        pending.food, pending.drink = false, false
        if rf or rd then
            SendCount(rf, rd, true)
        end
    end
end

--=========================================================================
-- 6) secure icon grid -- the click / keybind performs the actual /use
--=========================================================================
local ICON, GAP, PERROW, ROWS, PAD = 30, 4, 8, 2, 12
local SLOTS = PERROW * ROWS
local ui = { icons = { food = {}, drink = {} } }
local GROUPS = {
    { kind = "food", title = "Food", unit = "hp", verb = "eating" },
    { kind = "drink", title = "Water", unit = "mana", verb = "drinking" },
}
local bags = { food = nil, drink = nil } -- last bag scan, nil = rescan needed
local dirty, acc, lastFood, lastDrink = true, 0, false, false

-- binding labels (must exist before the key bindings UI is opened)
BINDING_HEADER_ESOTERICCONSUMPTION = "esoteric_consumption"
_G["BINDING_NAME_CLICK esoteric_consumptionEatButton:LeftButton"] =
    "Eat best food"
_G["BINDING_NAME_CLICK esoteric_consumptionDrinkButton:LeftButton"] =
    "Drink best water"

local function SetAction(btn, e, enabled)
    if InCombatLockdown() then
        return
    end -- secure attributes are frozen in combat
    local on = e and enabled
    btn:SetAttribute("type", on and "macro" or "none")
    btn:SetAttribute(
        "macrotext",
        on and ("/use item:" .. e.id .. ":0:0:0:0:0:0") or nil
    )
    if btn.icon then
        btn.icon:SetDesaturated(not on)
    end
end

local function MakeIcon(parent, name)
    local b = CreateFrame("Button", name, parent, "SecureActionButtonTemplate")
    b:SetSize(ICON, ICON)
    b:RegisterForClicks("LeftButtonUp")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints(b)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.count = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.count:SetPoint("BOTTOMRIGHT", 1, -1)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    local hl = b:GetHighlightTexture()
    if hl then
        hl:SetBlendMode("ADD")
    end
    b:SetScript("OnEnter", function(self)
        if not self.itemID then
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink("item:" .. self.itemID .. ":0:0:0:0:0:0")
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    return b
end

local function BuildUI()
    if ui.frame then
        return ui.frame
    end
    local f = CreateFrame("Frame", "esoteric_consumptionFrame", UIParent)
    ui.frame = f
    f:SetSize(PERROW * ICON + (PERROW - 1) * GAP + 2 * PAD, 246)
    f:SetPoint("CENTER", 260, 40)
    f:SetFrameStrata("DIALOG")
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true,
        tileSize = 16,
        edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0, 0, 0, 0.85)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    f:Hide()

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", PAD + 4, -8)
    title:SetText("esoteric_consumption")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -3)

    local x0 = PAD + 4
    for row, g in ipairs(GROUPS) do
        local y = -28 - (row - 1) * 84
        g.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        g.label:SetPoint("TOPLEFT", x0, y)
        for i = 1, SLOTS do
            local b = MakeIcon(f, "esoteric_consumptionIcon" .. g.kind .. i)
            b:SetPoint(
                "TOPLEFT",
                x0 + ((i - 1) % PERROW) * (ICON + GAP),
                y - 16 - math.floor((i - 1) / PERROW) * (ICON + GAP)
            )
            b:Hide()
            ui.icons[g.kind][i] = b
        end
    end

    local function TextButton(text, name, x)
        local b = CreateFrame(
            "Button",
            name,
            f,
            "UIPanelButtonTemplate,SecureActionButtonTemplate"
        )
        b:SetSize(80, 22)
        b:SetPoint("TOPLEFT", x, -196)
        b:RegisterForClicks("LeftButtonUp")
        b:SetText(text)
        return b
    end
    ui.eat = TextButton("Eat", "esoteric_consumptionEatButton", x0)
    ui.drink = TextButton("Drink", "esoteric_consumptionDrinkButton", x0 + 88)

    local hint = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", x0, -222)
    hint:SetText("|cff888888click to use - /eco bind for SHIFT-F / SHIFT-G|r")
    return f
end

local function Update(bf, bd)
    if InCombatLockdown() then
        return
    end
    if not bags.food then
        bags.food, bags.drink = Collect()
    end
    local blocked = { food = bf, drink = bd }
    for i, g in ipairs(GROUPS) do
        local list, block =
            (i == 1) and bags.food or bags.drink, blocked[g.kind]
        local icons = ui.icons[g.kind]
        for n = 1, SLOTS do
            local b, e = icons[n], list[n]
            b.itemID = e and e.id or nil
            if e then
                b.icon:SetTexture(e.icon)
                b.count:SetText(e.count > 1 and tostring(e.count) or "")
                SetAction(b, e, not block)
                b:Show()
            else
                SetAction(b, nil, false)
                b:Hide()
            end
        end
        local best = list[1]
        if best then
            local name = #best.name > 24 and best.name:sub(1, 23) .. ".."
                or best.name
            g.label:SetText(
                format(
                    "%s: |cffffd200%s|r x%d |cff888888(%d %s)|r%s",
                    g.title,
                    name,
                    best.count,
                    best.amount,
                    g.unit,
                    block and (" |cffff4040(already " .. g.verb .. ")|r") or ""
                )
            )
        else
            g.label:SetText(g.title .. ": |cff888888none in bags|r")
        end
    end
    SetAction(ui.eat, bags.food[1], bags.food[1] and not bf)
    SetAction(ui.drink, bags.drink[1], bags.drink[1] and not bd)
end

-- one polling tick: refresh aura state, redraw only when something changed
local function Tick(force)
    local f, d = HasAura(aura.food), HasAura(aura.drink)
    local bf, bd = Busy("food", f), Busy("drink", d)
    if force or dirty or bf ~= lastFood or bd ~= lastDrink then
        dirty, lastFood, lastDrink = false, bf, bd
        Update(bf, bd)
    end
    WatchAuras(f, d)
end

local function ToggleUI()
    local f = BuildUI()
    if f:IsShown() then
        f:Hide()
    else
        f:Show()
        Tick(true)
    end
end

--=========================================================================
-- 7) diagnostics
--=========================================================================
local function Scan()
    Print("|cffffd200--- scan ---|r")
    local _, class = UnitClass("player")
    local buffs = {}
    for i = 1, 40 do
        local name = UnitBuff("player", i)
        if not name then
            break
        end
        buffs[i] = name
    end
    Print(
        format(
            "class=%s level=%d combat=%s",
            tostring(class),
            UnitLevel("player"),
            tostring(InCombatLockdown())
        )
    )
    Print("buffs: " .. (#buffs > 0 and table.concat(buffs, ", ") or "-"))
    Print(
        format(
            "auras: eating=%s drinking=%s wellFed=%s",
            tostring(HasAura(aura.food)),
            tostring(HasAura(aura.drink)),
            tostring(HasAura(aura.fed))
        )
    )
    local known = 0
    for bag = 0, 4 do
        for slot = 1, (GetContainerNumSlots(bag) or 0) do
            local e = ItemData(bag, slot)
            if e then
                known = known + 1
                Print(
                    format(
                        "%d/%d %s x%d food=%s(%d) drink=%s(%d) req=%d spell=%s",
                        bag,
                        slot,
                        e.name,
                        e.count,
                        tostring(e.isFood),
                        e.hp,
                        tostring(e.isDrink),
                        e.mp,
                        e.req,
                        tostring(e.spell)
                    )
                )
            end
        end
    end
    Print(known .. " consumable(s) recognised")
    local foods, drinks = Collect()
    Print("pick food  = " .. (foods[1] and foods[1].name or "|cffff2020NONE|r"))
    Print(
        "pick water = " .. (drinks[1] and drinks[1].name or "|cffff2020NONE|r")
    )
    Print(
        "eat button   -> "
            .. tostring(ui.eat and ui.eat:GetAttribute("macrotext"))
    )
    Print(
        "drink button -> "
            .. tostring(ui.drink and ui.drink:GetAttribute("macrotext"))
    )
end

--=========================================================================
-- 8) slash commands, event driver
--=========================================================================
SLASH_ESOTERICCONSUMPTION1 = "/eco" -- /ec is ElvUI config
SLASH_ESOTERICCONSUMPTION2 = "/econsumption"
SLASH_ESOTERICCONSUMPTION3 = "/esoteric_consumption"
SlashCmdList["ESOTERICCONSUMPTION"] = function(msg)
    local cmd, rest =
        string.match(string.lower(msg or ""), "^%s*(%S*)%s*(.-)%s*$")
    if cmd == "bind" then
        SetBindingClick(
            "SHIFT-F",
            "esoteric_consumptionEatButton",
            "LeftButton"
        )
        SetBindingClick(
            "SHIFT-G",
            "esoteric_consumptionDrinkButton",
            "LeftButton"
        )
        SaveBindings(GetCurrentBindingSet())
        Print("bound |cffffd200SHIFT-F|r = eat, |cffffd200SHIFT-G|r = drink")
    elseif cmd == "scan" then
        Scan()
    elseif cmd == "count" or cmd == "howmany" then
        local doFood, doWater = false, false
        for word in rest:gmatch("%S+") do
            if word == "food" or word == "f" then
                doFood = true
            elseif word == "water" or word == "w" or word == "drink" then
                doWater = true
            end
        end
        if not doFood and not doWater then
            doFood, doWater = true, true
        end
        SendCount(doFood, doWater, false)
    elseif cmd == "buff" then
        cfg.PREFER_BUFF = not cfg.PREFER_BUFF
        Print("prefer buff food while not Well Fed: " .. OnOff(cfg.PREFER_BUFF))
    elseif cmd == "report" then
        local what = rest:match("^%S+")
        if what == "eat" or what == "food" then
            cfg.REPORT_EAT = not cfg.REPORT_EAT
            Print("report after eating " .. OnOff(cfg.REPORT_EAT))
        elseif what == "drink" or what == "water" then
            cfg.REPORT_DRINK = not cfg.REPORT_DRINK
            Print("report after drinking " .. OnOff(cfg.REPORT_DRINK))
        else
            cfg.PARTY_REPORT = not cfg.PARTY_REPORT
            Print("auto party report on eat/drink " .. OnOff(cfg.PARTY_REPORT))
        end
    else
        ToggleUI()
    end
end

BuildUI() -- created at load: secure attributes must exist before login clicks

local driver = CreateFrame("Frame")
for _, event in ipairs({
    "PLAYER_LOGIN",
    "PLAYER_ENTERING_WORLD",
    "BAG_UPDATE",
    "PLAYER_REGEN_ENABLED",
    "PLAYER_LEVEL_UP",
}) do
    driver:RegisterEvent(event)
end

driver:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        primed = false -- first aura tick only records state, never reports
    end
    if event ~= "PLAYER_REGEN_ENABLED" then
        bags.food = nil -- something went in / out of the bags (or we levelled)
    end
    dirty = true
end)

driver:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.25 then
        return
    end
    acc = 0
    Tick()
end)
