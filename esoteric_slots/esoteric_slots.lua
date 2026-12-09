local ADDON = "esoteric_slots"
local ACC = MAX_ACCOUNT_MACROS or 36 -- account macros: 1..36
local CHR = MAX_CHARACTER_MACROS or 18 -- character macros: 37..54
local MAXSLOT = MAX_ACTION_BUTTONS or 120 -- 6 pages + bonus bars
local cfg = esoteric_slots.cfg or {}

local function msg(t)
    print("|cff33ff99" .. ADDON .. ":|r " .. t)
end

local function blocked()
    if not InCombatLockdown() then
        return
    end
    msg("|cffff5555action bars cannot be changed in combat|r")
    return true
end

------------------------------------------------------------------- data helpers
-- dominant tree of the active spec, for the comment line
local function SpecName()
    local best, bestPts = nil, 0
    for i = 1, GetNumTalentTabs() do
        local name, _, pts = GetTalentTabInfo(i)
        if name and (pts or 0) > bestPts then
            best, bestPts = name, pts or 0
        end
    end
    return best or "Unspecced"
end

-- "Terenas-Alliance:Fire:lvl80 [2023-09-24T15:30:00Z]" (UTC)
local function Stamp()
    local who = UnitName("player") or "?"
    local realm = (
        GetNormalizedRealmName and GetNormalizedRealmName()
        or GetRealmName()
        or ""
    ):gsub("%s+", "-")
    if realm ~= "" then
        who = who .. "-" .. realm
    end
    return ("%s:%s:lvl%d [%s]"):format(
        who,
        SpecName(),
        UnitLevel("player") or 0,
        date("!%Y-%m-%dT%H:%M:%SZ")
    )
end

-- 3.3.5 hands back the spellbook SLOT for spell actions (other builds the spell ID);
-- the texture tells the two apart, so every spell is stored by NAME
local function SpellName(slot, id)
    local spid =
        tonumber((GetSpellLink(id, BOOKTYPE_SPELL) or ""):match("spell:(%d+)"))
    if
        spid
        and GetSpellTexture(id, BOOKTYPE_SPELL) == GetActionTexture(slot)
    then
        return GetSpellInfo(spid) -- id was a book slot
    end
    return GetSpellInfo(id) or (spid and GetSpellInfo(spid)) -- id was a spell ID
end

-- name -> book slot of the highest rank known (ranks are never stored: whatever
-- is highest at restore time gets placed)
local function Spellbook()
    local slots, rank = {}, {}
    for tab = 1, GetNumSpellTabs() do
        local _, _, offset, num = GetSpellTabInfo(tab)
        for i = offset + 1, offset + num do
            local id = tonumber(
                (GetSpellLink(i, BOOKTYPE_SPELL) or ""):match("spell:(%d+)")
            )
            local name, r = id and GetSpellInfo(id)
            r = tonumber((r or ""):match("(%d+)")) or 0
            if name and r >= (rank[name] or 0) then
                slots[name], rank[name] = i, r
            end
        end
    end
    return slots
end

-- equipment set name -> live handles; the list index and the persistent set ID
-- both map back to the name, so read-backs work whichever one the client stores
local function EquipSets()
    local byName, byHandle = {}, {}
    for i = 1, (GetNumEquipmentSets and GetNumEquipmentSets() or 0) do
        local name, _, id = GetEquipmentSetInfo(i)
        if name then
            byName[name] = { index = i, id = id }
            byHandle[i], byHandle[id or i] = name, name
        end
    end
    return byName, byHandle
end

-- companion name -> current index for that kind (indexes are per type, not stable)
local function CompanionIndex(kind, name)
    for i = 1, (GetNumCompanions and GetNumCompanions(kind) or 0) do
        local _, n = GetCompanionInfo(kind, i)
        if n == name then
            return i
        end
    end
end

local function MacroIndex(name, account)
    local loose
    for i = 1, ACC + CHR do
        if GetMacroInfo(i) == name then
            if (i <= ACC) == account then
                return i
            end
            loose = loose or i
        end
    end
    return loose
end

local function ClearAll()
    for slot = 1, MAXSLOT do
        PickupAction(slot)
        ClearCursor()
    end
end

-- sorted numeric slot keys of a set
local function Slots(data)
    local keys = {}
    for k, v in pairs(data) do
        if
            type(k) == "number"
            and k >= 1
            and k <= MAXSLOT
            and type(v) == "table"
        then
            keys[#keys + 1] = k
        end
    end
    table.sort(keys)
    return keys
end

------------------------------------------------------------------ dump
local function Grab()
    local data, skipped = { comment = Stamp() }, 0
    local _, byHandle = EquipSets()
    for slot = 1, MAXSLOT do
        local t, id, sub = GetActionInfo(slot)
        local e
        if t == "spell" then
            local name = SpellName(slot, id)
            e = name and { "spell", name }
        elseif t == "item" then
            local name = GetItemInfo(id) -- 3.3.5 reports the item ID
            e = name and { "item", name }
        elseif t == "macro" then
            local name = GetMacroInfo(id)
            e = name
                and { "macro", (id <= ACC and "account" or "character"), name }
        elseif t == "companion" then
            local _, name = GetCompanionInfo(sub, id) -- id is the per-type list index
            e = name and { "companion", sub, name }
        elseif t == "equipmentset" then
            local name = (type(id) == "string" and id ~= "") and id
                or byHandle[id]
            e = name and { "equipmentset", name }
        end
        if e then
            data[slot] = e
        elseif t then
            skipped = skipped + 1
        end
    end
    return data, skipped
end

-- set table -> text, pre-indented so it can be pasted straight into config.lua
local function Serialize(data, label)
    local out = {
        "        {",
        string.format("            comment = %q,", data.comment or label or ""),
    }
    for _, slot in ipairs(Slots(data)) do
        local t, a, b = data[slot][1], data[slot][2], data[slot][3]
        local args = (
            t == "macro" and string.format("%q, %q", a or "character", b or "")
        )
            or (t == "companion" and string.format("%q, %q", a or "", b or ""))
            or string.format("%q", a or "")
        out[#out + 1] =
            string.format("            [%d] = {%q, %s},", slot, t, args)
    end
    out[#out + 1] = "        }"
    return table.concat(out, "\n")
end

-- PickupEquipmentSet is unreliable about which handle it wants in 3.3.5, so try
-- name, list index and set ID, then read the slot back to see which one stuck
local function PickupSet(slot, name, byName, byHandle)
    local entry = byName[name]
    local handles = { name, entry and entry.index, entry and entry.id }
    for i = 1, #handles do
        ClearCursor()
        if pcall(PickupEquipmentSet, handles[i]) and GetCursorInfo() then
            PlaceAction(slot)
            ClearCursor()
            local t, got = GetActionInfo(slot)
            local gotName = t == "equipmentset"
                and (
                    (type(got) == "string" and got ~= "") and got
                    or byHandle[got]
                )
            if gotName == name then
                return true
            end
            PickupAction(slot) -- wrong set: take it off, try next handle
            ClearCursor()
        end
    end
    return false
end

------------------------------------------------------------------ restore
local function Restore(data)
    if type(data) ~= "table" then
        return msg("|cffff5555no table data|r")
    end
    if blocked() then
        return
    end
    local book, byName, byHandle = Spellbook(), EquipSets()
    local placed, bad, total = 0, {}, 0
    if cfg.WIPE_BEFORE_RESTORE then
        ClearAll()
    end

    for _, slot in ipairs(Slots(data)) do
        local t, a, b = data[slot][1], data[slot][2], data[slot][3]
        total = total + 1
        local ok
        if t == "equipmentset" then
            ok = PickupSet(slot, a, byName, byHandle) -- places and verifies itself
        else
            ClearCursor()
            if t == "spell" then
                if book[a] then
                    PickupSpell(book[a], BOOKTYPE_SPELL)
                end
            elseif t == "item" then
                local _, link = GetItemInfo(a) -- name -> ID from the local cache
                pcall(
                    PickupItem,
                    link and tonumber(link:match("item:(%d+)")) or a
                )
            elseif t == "macro" then
                local i = MacroIndex(b, a == "account")
                if i then
                    PickupMacro(i)
                end
            elseif t == "companion" then
                local i = CompanionIndex(a, b)
                if i then
                    pcall(PickupCompanion, a, i)
                end
            end
            if GetCursorInfo() then
                PlaceAction(slot)
                ClearCursor()
            end
            ok = GetActionInfo(slot) == t
        end
        if ok then
            placed = placed + 1
        else
            bad[#bad + 1] = slot
        end
    end

    if #bad == 0 then
        msg(("%d/%d slot(s) restored"):format(placed, total))
    else
        msg(
            ("%d/%d restored - |cffff5555failed: %s|r"):format(
                placed,
                total,
                table.concat(bad, ", ")
            )
        )
    end
end

------------------------------------------------------------------ UI
local f = CreateFrame("Frame", ADDON .. "Frame", UIParent) -- name needed for UISpecialFrames
f:SetSize(620, 440)
f:SetPoint("CENTER")
f:SetMovable(true)
f:EnableMouse(true)
f:RegisterForDrag("LeftButton")
f:SetBackdrop({
    bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true,
    tileSize = 16,
    edgeSize = 16,
    insets = { left = 6, right = 6, top = 6, bottom = 6 },
})
f:SetScript("OnDragStart", f.StartMoving)
f:SetScript("OnDragStop", f.StopMovingOrSizing)
f:Hide()
tinsert(UISpecialFrames, ADDON .. "Frame")

CreateFrame("Button", nil, f, "UIPanelCloseButton"):SetPoint("TOPRIGHT", -4, -4)

local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOP", 0, -12)
title:SetText(
    ADDON
        .. "   /esoteric_slots dump | wipe | restore | load (Ctrl-A, Ctrl-C to copy)"
)

-- keep the scroll frame NAMED: the template looks up self:GetName() .. "ScrollBar"
local sf = CreateFrame(
    "ScrollFrame",
    ADDON .. "Scroll",
    f,
    "UIPanelScrollFrameTemplate"
)
sf:SetPoint("TOPLEFT", 12, -60)
sf:SetPoint("BOTTOMRIGHT", -34, 12)
sf:EnableMouseWheel(true)
sf:SetScript("OnMouseWheel", function(s, d)
    s:SetVerticalScroll(math.max(0, s:GetVerticalScroll() - d * 40))
end)

local eb = CreateFrame("EditBox", nil, sf)
eb:SetMultiLine(true)
eb:SetAutoFocus(false)
eb:SetFontObject(ChatFontNormal)
eb:SetWidth(548)
eb:SetTextInsets(2, 2, 2, 2)
eb:SetScript("OnEscapePressed", function(s)
    s:ClearFocus()
end)
sf:SetScrollChild(eb)

local function ShowText(txt)
    eb:SetText(txt)
    eb:SetHeight(
        (select(2, txt:gsub("\n", "")) + 2) * select(2, eb:GetFont()) + 8
    )
    sf:SetVerticalScroll(0)
    eb:SetFocus()
    eb:HighlightText() -- selected, so Ctrl-C works right away
end

------------------------------------------------------------------ actions
-- the dropdown template finds its children by name (_G[dropdown:GetName().."Button"..i]),
-- so the menu frame MUST keep a global name
local menu =
    CreateFrame("Frame", ADDON .. "Menu", UIParent, "UIDropDownMenuTemplate")
local ShowSet -- forward: a non-string argument opens the menu

local function Menu()
    local sets = type(cfg.SETS) == "table" and cfg.SETS or {}
    local labels = {}
    for label in pairs(sets) do
        labels[#labels + 1] = label
    end
    if #labels == 0 then
        return msg(
            "|cffff5555cfg.SETS is empty - edit config.lua, then /reload|r"
        )
    end
    table.sort(labels)

    local list = {}
    for i, label in ipairs(labels) do
        local comment = type(sets[label]) == "table" and sets[label].comment
        list[i] = {
            text = (
                type(comment) == "string"
                and comment ~= ""
                and label .. "  -  " .. comment
            ) or label,
            func = function()
                ShowSet(label)
            end,
        }
    end
    EasyMenu(list, menu, "cursor", 0, 0, "MENU")
end

local function Dump()
    f:Show()
    local data, skipped = Grab()
    ShowText(Serialize(data))
    msg(
        "dumped"
            .. (skipped > 0 and (" - " .. skipped .. " action(s) could not be resolved") or "")
            .. " - text is selected, hit Ctrl-C"
    )
end

local function Wipe()
    if blocked() then
        return
    end
    ClearAll()
    msg("wiped all " .. MAXSLOT .. " action slots")
end

local function RestoreFromBox()
    local txt = eb:GetText()
    if not txt or txt == "" then
        return msg("|cffff5555the box is empty|r")
    end
    local fn = loadstring("return " .. txt)
    if not fn then
        return msg("|cffff5555could not parse the text|r")
    end
    local ok, data = pcall(fn)
    if not ok or type(data) ~= "table" then
        return msg("|cffff5555text did not produce a table|r")
    end
    Restore(data)
end

ShowSet = function(label)
    if type(label) ~= "string" then
        return Menu()
    end
    local set = type(cfg.SETS) == "table" and cfg.SETS[label]
    if type(set) ~= "table" then
        return msg('|cffff5555no set named "' .. label .. '"|r')
    end
    f:Show()
    ShowText(Serialize(set, label))
    msg('set "' .. label .. '" is in the box - press Restore to apply it')
end

local x = 10
for _, b in ipairs({
    { "dump", 74, Dump },
    { "wipe", 74, Wipe },
    { "restore", 84, RestoreFromBox },
    { "load set", 84, ShowSet }, -- no label -> opens the menu
}) do
    local btn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    btn:SetSize(b[2], 22)
    btn:SetPoint("TOPLEFT", x, -32)
    btn:SetText(b[1])
    btn:SetScript("OnClick", b[3])
    x = x + b[2] + 4
end

------------------------------------------------------------------ slash
SLASH_ESOTERICSLOTS1 = "/esl" -- avoid conflict with esoteric_shelf
SLASH_ESOTERICSLOTS2 = "/eslots"
SLASH_ESOTERICSLOTS3 = "/esoteric_slots"
local CMD = { dump = Dump, wipe = Wipe, restore = RestoreFromBox }
SlashCmdList.ESOTERICSLOTS = function(input)
    local cmd, rest = strsplit(" ", strtrim(input or ""), 2)
    cmd = (cmd or ""):lower()
    if cmd == "load" then
        return ShowSet(rest)
    end
    local act = CMD[cmd]
    if act then
        act()
    else
        f:Show()
    end
end
