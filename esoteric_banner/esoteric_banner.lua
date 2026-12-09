local cfg = esoteric_banner.cfg

local panel = CreateFrame("Frame", "esoteric_bannerFrame", UIParent)
panel:SetFrameStrata("BACKGROUND") -- behind the action bars, above the 3D world
panel:SetPoint("BOTTOMLEFT") -- no relativeTo = parent (UIParent)
panel:SetPoint("BOTTOMRIGHT")
panel:SetHeight(159 / UIParent:GetEffectiveScale())

local bg = panel:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints() -- no arg = all points of the parent

local function ApplyClassTint()
    -- UnitName and UnitClass are both nil before login, so this degrades to plain black
    local tint = cfg.NO_TINT[UnitName("player")] and 0 or cfg.TINT
    local c = RAID_CLASS_COLORS[select(2, UnitClass("player"))]
    if c and tint > 0 then
        bg:SetTexture(c.r * tint, c.g * tint, c.b * tint, cfg.ALPHA)
    else
        bg:SetTexture(0, 0, 0, cfg.ALPHA)
    end
end

-- class colour only exists once you're in the world: recolour on login, then stop listening
panel:RegisterEvent("PLAYER_LOGIN")
panel:SetScript("OnEvent", function(self, event)
    ApplyClassTint()
    self:UnregisterEvent(event)
end)

SLASH_ESOTERICBANNER1 = "/eb"
SLASH_ESOTERICBANNER2 = "/ebanner"
SLASH_ESOTERICBANNER3 = "/esoteric_banner"
SlashCmdList.ESOTERICBANNER = function()
    if panel:IsShown() then
        panel:Hide()
    else
        panel:Show()
    end
end
