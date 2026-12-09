local F = CreateFrame("Frame")
-- 4.x renamed GetSpellName to GetSpellBookItemName; 3.3.5a only has the former.
local SpellName = GetSpellBookItemName or GetSpellName
local EMPTY = {}

-- ================================= CONFIG ===================================
-- Defaults for esoteric_fortified.cfg; anything set in the cfg file wins.
local cfg = esoteric_fortified.cfg or {}

-- =================================== DATA ===================================
-- Spells handed out to other players (key = YOUR class). Nothing for warrior /
-- rogue / hunter / death knight / shaman / warlock (pet auras only).
local BUFFS = {
    PRIEST = { "Power Word: Fortitude", "Divine Spirit", "Shadow Protection" },
    MAGE = { "Arcane Intellect" },
    DRUID = { "Mark of the Wild", "Thorns" },
}
-- Who gains something from a buff; missing entry means everybody. Space
-- separated class list, so the lookup is a plain substring find.
local USES = {
    ["Divine Spirit"] = "PRIEST SHAMAN MAGE WARLOCK DRUID", -- priest = leveling
    ["Blessing of Might"] = "PRIEST SHAMAN WARRIOR ROGUE PALADIN HUNTER DEATHKNIGHT DRUID",
    ["Blessing of Wisdom"] = "SHAMAN PRIEST MAGE WARLOCK PALADIN DRUID HUNTER",
    ["Blessing of Sanctuary"] = "WARRIOR PALADIN DRUID DEATHKNIGHT",
}
-- Buffs kept on yourself. One list = one slot of mutually exclusive buffs: the
-- first one you know is cast, but only while none of them is up.
local SELF = {
    PRIEST = { { "Inner Fire" } },
    MAGE = { { "Molten Armor", "Mage Armor", "Ice Armor", "Frost Armor" } },
    WARLOCK = { { "Fel Armor", "Demon Armor", "Demon Skin" } },
    DRUID = { { "Omen of Clarity" } },
    DEATHKNIGHT = {
        { "Frost Presence", "Blood Presence", "Unholy Presence" },
        { "Horn of Winter" },
    },
    -- TODO SHAMAN: Lightning Shield / Water Shield
}
local BANTER = {
    PRIEST = { "Levitate" },
    MAGE = { "Slow Fall" },
    WARLOCK = { "Unending Breath" },
}
local PALA_AURAS = {
    "Devotion Aura",
    "Retribution Aura",
    "Concentration Aura",
    "Crusader Aura",
    "Shadow Resistance Aura",
    "Frost Resistance Aura",
    "Fire Resistance Aura",
}

-- ================================== STATE ===================================
local myClass, scanned, pending
local known, blocked, maxStacks = {}, {}, {}
local selfGroups, lateGroups, blessings = {}, {}, EMPTY

local function L(v) -- config values may be a string or a list
    return type(v) == "table" and v or { v }
end

-- ================================ AURA CACHE ================================
-- One UnitAura pass per unit per refresh instead of one per spell:
-- counts[name] = charges, left[name] = seconds left, dur[name] = full duration.
local cache = {}
local function Auras(unit)
    local c = cache[unit]
    if not c then
        c = { counts = {}, left = {}, dur = {} }
        cache[unit] = c
    end
    wipe(c.counts)
    wipe(c.left)
    wipe(c.dur)
    for i = 1, 40 do
        local name, _, _, count, _, duration, expires =
            UnitAura(unit, i, "HELPFUL")
        if not name then
            break
        end
        c.counts[name] = count or 0
        if expires and expires > 0 then
            c.left[name] = expires - GetTime()
            c.dur[name] = duration or 0
        end
    end
    return c
end

-- ================================= HELPERS ==================================
local function ScanSpellbook()
    known, scanned = {}, false
    for tab = 1, GetNumSpellTabs() do
        local _, _, offset, num = GetSpellTabInfo(tab)
        if offset and num then
            scanned = true
            for i = offset + 1, offset + num do
                local name = SpellName(i, "spell")
                if name then
                    known[name] = true
                end
            end
        end
    end
end

-- Unreadable spellbook -> we simply try everything and blacklist whatever fails.
local function Known(spell)
    return not scanned or known[spell]
end

local function Uses(spell, class)
    local list = USES[spell]
    return not list or list:find(class, 1, true) ~= nil
end

-- Missing, running out, or almost out of charges?
local function Needs(c, unit, spell)
    local key = unit .. spell
    local b = blocked[key]
    if b and b > GetTime() then
        return false
    end
    local count = c.counts[spell]
    if not count then
        return true
    end -- not up at all
    local left = c.left[spell]
    if left and left < cfg.REBUFF_AT * c.dur[spell] then
        return true
    end
    if count > 1 then
        local m = maxStacks[key]
        if not m or count > m then
            m = count
            maxStacks[key] = m
        end
        if count < cfg.REBUFF_AT_STACKS * m then
            return true
        end
    end
    return false
end

-- First self-buff slot that still needs something, using the first spell known.
local function FirstSelfGroup(groups, c)
    for _, group in ipairs(groups) do
        local up = false
        for _, spell in ipairs(group) do
            if c.counts[spell] then
                up = true
                break
            end
        end
        if not up then
            for _, spell in ipairs(group) do
                if Known(spell) then
                    return { { unit = "player", spell = spell } }
                end
            end
        end
    end
end

local function Add(list, c, unit, class, spell)
    if Known(spell) and Uses(spell, class) and Needs(c, unit, spell) then
        list[#list + 1] = { unit = unit, spell = spell }
    end
end

-- Every (unit, spell) we could cast right now. A player outside the group as
-- target means: only buff that player. Second return value is the banter list;
-- it is kept apart so flavour buffs only come up when nothing else is left.
local function PartyList(selfBuffs)
    local outside = UnitExists("target")
        and UnitIsPlayer("target")
        and not UnitIsDeadOrGhost("target")
        and UnitCanAssist("player", "target")
        and not UnitInParty("target")
        and not UnitInRaid("target")
    local units = { "player" }
    if outside then
        units = { "target" }
    elseif IsInRaid() then
        for i = 1, GetNumRaidMembers() do
            units[i + 1] = "raid" .. i
        end
    else
        for i = 1, GetNumPartyMembers() do
            units[i + 1] = "party" .. i
        end
    end
    local banter = cfg.BANTER and (outside or cfg.BANTER_IN_GROUP)
    local list, extra = {}, {}
    for _, unit in ipairs(units) do
        local _, class = UnitClass(unit)
        if class and not UnitIsDeadOrGhost(unit) then
            local c = (unit == "player") and selfBuffs or Auras(unit)
            if myClass == "PALADIN" then
                for _, spell in ipairs(blessings) do -- one blessing per player
                    if Known(spell) and Uses(spell, class) then
                        Add(list, c, unit, class, spell)
                        break
                    end
                end
            end
            for _, spell in ipairs(BUFFS[myClass] or EMPTY) do
                Add(list, c, unit, class, spell)
            end
            if banter then
                for _, spell in ipairs(BANTER[myClass] or EMPTY) do
                    Add(extra, c, unit, class, spell)
                end
            end
        end
    end
    return list, extra
end

-- Self slots first (they short-circuit the whole group scan), then group buffs,
-- then the late slots (Righteous Fury) once everything else is done, and only
-- then banter, so Levitate / Slow Fall / Unending Breath never eat a click that
-- could have handed out a real buff.
local function Pick(c)
    local list = FirstSelfGroup(selfGroups, c)
    local extra
    if not list then
        list, extra = PartyList(c)
    end
    if #list == 0 then
        list = FirstSelfGroup(lateGroups, c) or extra or EMPTY
    end
    if #list > 0 then
        return list[math.random(#list)]
    end
end

-- =============================== SECURE BUTTONS =============================
-- Hidden 1x1 buttons; no on-screen widget, trigger them from macros.
local btn = CreateFrame(
    "Button",
    "esoteric_fortifiedButton",
    UIParent,
    "SecureActionButtonTemplate"
)
btn:SetSize(1, 1)
btn:RegisterForClicks("AnyUp")
btn:SetAttribute("type", "macro")

local cbtn = CreateFrame(
    "Button",
    "esoteric_fortifiedCancelButton",
    UIParent,
    "SecureActionButtonTemplate"
)
cbtn:SetSize(1, 1)
cbtn:RegisterForClicks("AnyUp")
cbtn:SetAttribute("type", "macro")

-- ================================ CANCEL SET ================================
-- Everything this addon can put on us is something we may strip again.
local cancelSet = {}
do
    local function add(v)
        if type(v) == "table" then
            for _, x in ipairs(v) do
                add(x)
            end
        elseif type(v) == "string" then
            cancelSet[v] = true
        end
    end
    for _, t in pairs(BUFFS) do
        add(t)
    end
    for _, t in pairs(SELF) do
        add(t)
    end
    for _, t in pairs(BANTER) do
        add(t)
    end
    for _, t in pairs(cfg.PALADIN_BY_NAME) do
        add(t)
    end
    for _, t in pairs(cfg.PALADIN_AURA_BY_NAME) do
        add(t)
    end
    add(PALA_AURAS)
    add(cfg.PALADIN_DEFAULT)
    add(cfg.PALADIN_SEAL)
    add(cfg.PALADIN_AURA_DEFAULT)
    for spell in pairs(USES) do
        cancelSet[spell] = true
    end
    cancelSet["Righteous Fury"] = true
end

-- ================================= REFRESH ==================================
local function SetText(b, text)
    if b:GetAttribute("macrotext") ~= text then
        b:SetAttribute("macrotext", text)
    end
end

local function RefreshPick(c)
    pending = Pick(c)
    SetText(
        btn,
        pending and ("/cast [target=%s] %s"):format(pending.unit, pending.spell)
            or ""
    )
end

-- Macro text is length capped; anything that does not fit goes with the next
-- click (the set shrinks as we strip, so every click makes progress).
local CANCEL_MAX = 250
local function RefreshCancel(c)
    local lines, len = {}, 0
    for name in pairs(c.counts) do
        if cancelSet[name] then
            local line = "/cancelaura " .. name
            if len + #line + 1 > CANCEL_MAX then
                break
            end
            len = len + #line + 1
            lines[#lines + 1] = line
        end
    end
    SetText(cbtn, table.concat(lines, "\n"))
end

-- Attributes cannot be touched in combat, so nothing is rebuilt in a fight.
local function Update()
    if InCombatLockdown() then
        return
    end
    local c = Auras("player")
    RefreshPick(c)
    RefreshCancel(c)
end

-- ================================== INIT ====================================
local function Init()
    myClass = select(2, UnitClass("player"))
    local name = UnitName("player")
    ScanSpellbook()
    selfGroups, lateGroups = {}, {}
    for i, group in ipairs(SELF[myClass] or EMPTY) do
        selfGroups[i] = group
    end
    if myClass == "PALADIN" then
        selfGroups[#selfGroups + 1] =
            L(cfg.PALADIN_AURA_BY_NAME[name] or cfg.PALADIN_AURA_DEFAULT)
        selfGroups[#selfGroups + 1] = L(cfg.PALADIN_SEAL)
        blessings = L(cfg.PALADIN_BY_NAME[name] or cfg.PALADIN_DEFAULT)
        if cfg.PALADIN_RF_BY_NAME[name] then
            lateGroups[1] = { "Righteous Fury" }
        end
    else
        blessings = EMPTY
    end
    Update()
end

-- ================================= EVENTS ===================================
F:RegisterEvent("PLAYER_LOGIN")
F:RegisterEvent("PLAYER_ENTERING_WORLD")
F:RegisterEvent("SPELLS_CHANGED")
F:RegisterEvent("UNIT_SPELLCAST_FAILED")
F:RegisterEvent("UNIT_SPELLCAST_FAILED_QUIET")

F:SetScript("OnEvent", function(_, event, unit)
    if
        event == "UNIT_SPELLCAST_FAILED"
        or event == "UNIT_SPELLCAST_FAILED_QUIET"
    then
        -- blacklist real failures (range / line of sight), not GCD spam
        if
            unit == "player"
            and pending
            and GetSpellCooldown(pending.spell) == 0
        then
            blocked[pending.unit .. pending.spell] = GetTime() + cfg.RETRY_AFTER
        end
    else
        Init()
    end
end)

local acc = 0
F:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.25 then
        return
    end
    acc = 0
    if not UnitCastingInfo("player") and not UnitChannelInfo("player") then
        Update()
    end
end)

btn:SetScript("PostClick", Update)
cbtn:SetScript("PostClick", Update)

-- Instant full strip, out of combat, no macro length cap: /run esoteric_fortifiedCancel()
function esoteric_fortifiedCancel()
    if InCombatLockdown() or not CancelUnitBuff then
        return
    end
    for i = 40, 1, -1 do
        local name = UnitAura("player", i, "HELPFUL")
        if name and cancelSet[name] then
            pcall(CancelUnitBuff, "player", i)
        end
    end
    Update()
end
