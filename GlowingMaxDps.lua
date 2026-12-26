-- Glowing MaxDps - 1:1 Glowing Bars visual skin for MaxDps (Zero external libraries)

local ADDON_NAME = ...

local DEFAULTS = {
    enabled         = true,
    style           = "circling", -- "circling" | "clean" | "breathing" | "classic"
    scale           = 1.45,       -- Glowing Bars GLOW_SCALE = 1.45
    colorMode       = "smart",    -- "maxdps" | "smart"
    startAnim       = true,       -- Play ProcStartAnim flash once on new button highlight
    enemyTargetOnly = true,       -- Hide glows out of combat unless targeting a living enemy
    shimmerOverlay  = false,      -- Layer diagonal shimmer sweep on top of any other glow style
    missingBuffs    = true,       -- Show blue Glowing Bars-style reminders for missing self-buffs
    weaponBuffs     = true,       -- Show orange reminders for missing weapon buffs (Spellstone, Firestone, Imbues, Poisons)
    rangeIndicator  = true,       -- Freeze & pulse red when current target is out of range
    forceOutOfCombat = true,      -- Force MaxDps onCombatEnter=false and auto-start rotation out of combat
}

local VALID_STYLES = {
    circling  = true,
    clean     = true,
    breathing = true,
    classic   = true,
    brackets  = true,
    pixel     = true,
    ring      = true,
    solid     = true,
    starburst = true,
    shimmer   = true,
}

local VALID_COLOR_MODES = {
    maxdps = true,
    smart  = true,
}

-- Exact Glowing Bars art constants
local GLOW_ALPHA         = 0.95
local LOOP_ATLAS         = "UI-HUD-ActionBar-Proc-Loop-Flipbook"
local CLEAN_ATLAS        = "rotationhelper_ants_flipbook"
local BREATHING_TEX      = "Interface\\TargetingFrame\\UI-TargetingFrame-Stealable"
local BORDER_TRIM        = 1 / 32
local BORDER_SCALE       = 24 / 21
local BORDER_OFFSET_X    = -1
local BORDER_OFFSET_Y    = 1
local CLASSIC_BORDER_TEX = "Interface\\SpellActivationOverlay\\IconAlert"
local CLASSIC_COORDS     = { 0.0078125, 0.5078125, 0.27734375, 0.52734375 }
local CLASSIC_ANTS_TEX   = "Interface\\SpellActivationOverlay\\IconAlertAnts"
local CLASSIC_ANTS_SHEET = 256
local CLASSIC_ANTS_CELL  = 48
local CLASSIC_ANTS_CNT   = 22
local CLASSIC_ANTS_STEP  = 0.017
local CLASSIC_ANTS_SCALE = 0.85
local CLASSIC_BASE_SCALE = 1.4
local RING_ATLAS         = "gamepad-actionbar-circleslot-border-hover"
local HALO_ATLAS         = "gamepad-hud-actionbar-casting-complete-glow"
local STAR_TEX           = "Interface\\Cooldown\\star4"
local WHITE_TEX          = "Interface\\Buttons\\WHITE8x8"
local RING_BASE_SCALE    = 1.2
local HALO_REL_SCALE     = 1.35

-- Default Glowing Bars-inspired Smart palette (customizable via Options -> Smart Colors)
local DEFAULT_SMART_COLORS = {
    default  = { 1.00, 0.85, 0.20 }, -- Gold (Rotation)
    proc     = { 1.00, 0.12, 0.08 }, -- Red (Proc)
    cooldown = { 1.00, 1.00, 1.00 }, -- White (Cooldown)
    debuff   = { 0.65, 0.30, 1.00 }, -- Purple (Debuff / DoT)
    buff     = { 0.20, 0.55, 1.00 }, -- Blue (Buff / Missing Self-Buff)
    weapon   = { 1.00, 0.55, 0.10 }, -- Orange (Missing Weapon Buff)
    oor      = { 0.95, 0.16, 0.16 }, -- Crimson Red (Out of Range)
}
local WEAPON_REMAIN_WARN_SEC = 30

-- Locale-independent exclusion table for Warlock Create Spellstone / Create Firestone ranks
local WEAPON_CREATE_SPELL_IDS = {
    [2362]  = true, -- Create Spellstone (Rank 1)
    [17727] = true, -- Create Greater Spellstone
    [17728] = true, -- Create Major Spellstone
    [28172] = true, -- Create Master Spellstone
    [6366]  = true, -- Create Firestone (Rank 1)
    [17951] = true, -- Create Lesser Firestone
    [17952] = true, -- Create Greater Firestone
    [17953] = true, -- Create Major Firestone
    [27250] = true, -- Create Master Firestone
}

-- Cached global lookups (avoid repeated rawget(_G, ...) in hot paths)
local issecretvalueFn           = rawget(_G, "issecretvalue")
local canaccessvalueFn          = rawget(_G, "canaccessvalue")
local legacyGetSpellInfo        = rawget(_G, "GetSpellInfo")
local legacyIsSpellOverlayed    = rawget(_G, "IsSpellOverlayed")
local legacyGetBaseCd           = rawget(_G, "GetSpellBaseCooldown")
local legacyIsHarmful           = rawget(_G, "IsHarmfulSpell")
local legacyIsHelpful           = rawget(_G, "IsHelpfulSpell")
local legacyIsActionInRange     = rawget(_G, "IsActionInRange")
local legacyIsSpellInRange      = rawget(_G, "IsSpellInRange")
local legacyGetWeaponEnchantInfo = rawget(_G, "GetWeaponEnchantInfo")

local BLIZZ_BAR_PREFIXES = {
    "ActionButton",
    "MultiBarBottomLeftButton",
    "MultiBarBottomRightButton",
    "MultiBarRightButton",
    "MultiBarLeftButton",
    "MultiBar5Button",
    "MultiBar6Button",
    "MultiBar7Button",
    "MultiBarBottomLeftActionButton",
    "MultiBarBottomRightActionButton",
    "MultiBarRightActionButton",
    "MultiBarLeftActionButton",
    "MultiBar5ActionButton",
    "MultiBar6ActionButton",
    "MultiBar7ActionButton",
}

local spellNameCache      = {}
local normalizedNameCache = {}
local knownActionButtons  = {}
local knownButtonsDirty   = true
local cachedBuffButtonMap = nil
local buffBtnCacheDirty   = true
local cachedWeaponButtonMap = nil
local weaponBtnCacheDirty = true
local barRefreshTimer     = nil
local auraRefreshTimer    = nil
local GetButtonActionSlot

local function WipeTable(t)
    if type(wipe) == "function" then
        wipe(t)
        return
    end
    for k in pairs(t) do
        t[k] = nil
    end
end

local function PlayLayerAnims(layer)
    if not layer then return end
    if layer.groups then
        for i = 1, #layer.groups do
            local grp = layer.groups[i]
            if grp and not grp:IsPlaying() then
                grp:Play()
            end
        end
    elseif layer.group and not layer.group:IsPlaying() then
        layer.group:Play()
    end
end

local function IsLayerAnimPlaying(layer)
    if not layer then return false end
    if layer.groups then
        for i = 1, #layer.groups do
            local grp = layer.groups[i]
            if grp and grp:IsPlaying() then return true end
        end
        return false
    end
    return (layer.group and layer.group:IsPlaying()) and true or false
end

local db = nil
local allOverlays = {}
local activeMap   = {} -- [overlay] = { button, id, overlayType, color, alpha, spellId, r, g, b, a }
local hooked      = false
local origGlow, origHideGlow, origDestroyAll, origGlowSpell = nil, nil, nil, nil
local targetMaxDps = nil
local currentNextSpellId = nil
local lastNextButton = nil
local lastNextTime   = 0

local function ClampColorChannel(v, fallback)
    local n = tonumber(v)
    if not n then return fallback end
    if n < 0 then return 0 end
    if n > 1 then return 1 end
    return n
end

local function GetSmartColor(key)
    local def = DEFAULT_SMART_COLORS[key] or DEFAULT_SMART_COLORS.default
    local sc = db and db.smartColors
    local c = sc and sc[key]
    if type(c) == "table" then
        return ClampColorChannel(c[1], def[1]), ClampColorChannel(c[2], def[2]), ClampColorChannel(c[3], def[3])
    end
    return def[1], def[2], def[3]
end

local function SetSmartColor(key, r, g, b)
    if not DEFAULT_SMART_COLORS[key] then return end
    if type(db) ~= "table" then return end
    if type(db.smartColors) ~= "table" then db.smartColors = {} end
    local def = DEFAULT_SMART_COLORS[key]
    local entry = db.smartColors[key]
    if type(entry) ~= "table" then
        entry = {}
        db.smartColors[key] = entry
    end
    entry[1] = ClampColorChannel(r, def[1])
    entry[2] = ClampColorChannel(g, def[2])
    entry[3] = ClampColorChannel(b, def[3])
end

local function ResetSmartColors()
    if type(db) ~= "table" then return end
    local out = {}
    for k, def in pairs(DEFAULT_SMART_COLORS) do
        out[k] = { def[1], def[2], def[3] }
    end
    db.smartColors = out
end

local function GetPlayerClassFile()
    if not UnitClass then return nil end
    local _, classFile = UnitClass("player")
    return classFile
end

local function Print(msg)
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("|cffE5B842[Glowing MaxDps]|r " .. tostring(msg))
    end
end

local function EnsureDB()
    if type(_G.GlowingMaxDpsDB) ~= "table" then
        _G.GlowingMaxDpsDB = {}
    end
    db = _G.GlowingMaxDpsDB
    if db.enabled == nil then db.enabled = DEFAULTS.enabled end
    if db.startAnim == nil then db.startAnim = DEFAULTS.startAnim end
    if db.enemyTargetOnly == nil then db.enemyTargetOnly = DEFAULTS.enemyTargetOnly end
    if db.shimmerOverlay == nil then db.shimmerOverlay = DEFAULTS.shimmerOverlay end
    if db.missingBuffs == nil then db.missingBuffs = DEFAULTS.missingBuffs end
    if db.weaponBuffs == nil then db.weaponBuffs = DEFAULTS.weaponBuffs end
    if db.rangeIndicator == nil then db.rangeIndicator = DEFAULTS.rangeIndicator end
    if db.forceOutOfCombat == nil then db.forceOutOfCombat = DEFAULTS.forceOutOfCombat end
    if not VALID_STYLES[db.style] then db.style = DEFAULTS.style end
    if not VALID_COLOR_MODES[db.colorMode] then db.colorMode = DEFAULTS.colorMode end
    local sc = tonumber(db.scale)
    if not sc or sc < 0.8 or sc > 2.0 then sc = DEFAULTS.scale end
    db.scale = sc
    if type(db.smartColors) ~= "table" then
        db.smartColors = {}
    end
    for k, def in pairs(DEFAULT_SMART_COLORS) do
        local c = db.smartColors[k]
        if type(c) ~= "table" then
            db.smartColors[k] = { def[1], def[2], def[3] }
        else
            c[1] = ClampColorChannel(c[1], def[1])
            c[2] = ClampColorChannel(c[2], def[2])
            c[3] = ClampColorChannel(c[3], def[3])
        end
    end
    return db
end

local function FindMaxDps()
    local ls = rawget(_G, "LibStub")
    if ls then
        local okAce, ace = pcall(ls, "AceAddon-3.0", true)
        if okAce and ace and ace.GetAddon then
            local okAdd, addon = pcall(ace.GetAddon, ace, "MaxDps", true)
            if okAdd and type(addon) == "table" then
                return addon
            end
        end
    end
    local g = rawget(_G, "MaxDps")
    if type(g) == "table" then return g end
    return nil
end

local function ResolveSpellId(button, id)
    if type(id) == "number" then return id end
    if id == "next" and type(currentNextSpellId) == "number" then
        return currentNextSpellId
    end
    if button and button.action and GetActionInfo then
        local ok, aType, aId = pcall(GetActionInfo, button.action)
        if ok and aType == "spell" and type(aId) == "number" then
            return aId
        end
    end
    return nil
end

local function IsSpellProcced(spellId)
    if type(spellId) ~= "number" then return false end
    if C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed then
        local ok, res = pcall(C_SpellActivationOverlay.IsSpellOverlayed, spellId)
        if ok and res == true then return true end
    end
    if type(legacyIsSpellOverlayed) == "function" then
        local ok, res = pcall(legacyIsSpellOverlayed, spellId)
        if ok and res == true then return true end
    end
    return false
end

local function GetBaseCooldownMs(spellId)
    if type(spellId) ~= "number" then return 0 end
    if C_Spell and C_Spell.GetSpellBaseCooldown then
        local ok, ms = pcall(C_Spell.GetSpellBaseCooldown, spellId)
        if ok and type(ms) == "number" then return ms end
    end
    if type(legacyGetBaseCd) == "function" then
        local ok, ms = pcall(legacyGetBaseCd, spellId)
        if ok and type(ms) == "number" then return ms end
    end
    return 0
end

local function IsHarmful(spellId)
    if type(spellId) ~= "number" then return false end
    if C_Spell and C_Spell.IsSpellHarmful then
        local ok, res = pcall(C_Spell.IsSpellHarmful, spellId)
        if ok and res ~= nil then return res == true end
    end
    if type(legacyIsHarmful) == "function" then
        local ok, res = pcall(legacyIsHarmful, spellId)
        if ok and res ~= nil then return res == true end
    end
    return false
end

local function IsHelpful(spellId)
    if type(spellId) ~= "number" then return false end
    if C_Spell and C_Spell.IsSpellHelpful then
        local ok, res = pcall(C_Spell.IsSpellHelpful, spellId)
        if ok and res ~= nil then return res == true end
    end
    if type(legacyIsHelpful) == "function" then
        local ok, res = pcall(legacyIsHelpful, spellId)
        if ok and res ~= nil then return res == true end
    end
    return false
end

local function IsTrackedDotOrDebuff(maxDps, spellId)
    if not spellId or not maxDps then return false end
    if type(maxDps.DOTS) == "table" and maxDps.DOTS[spellId] then
        return true
    end
    if not IsHarmful(spellId) then return false end
    local entry = (type(maxDps.spellDurations) == "table" and maxDps.spellDurations[spellId])
        or (type(maxDps.SpellDurations) == "table" and maxDps.SpellDurations[spellId])
    if type(entry) == "table" then
        return (tonumber(entry.duration) or 0) >= 6
    elseif type(entry) == "number" then
        return entry >= 6
    end
    return false
end

local function ResolveColor(maxDps, overlayType, color, alpha, spellId)
    local cfg = EnsureDB()

    if cfg.colorMode == "smart" then
        local key = "default"
        if IsSpellProcced(spellId) then
            key = "proc"
        elseif overlayType == "cooldown" or GetBaseCooldownMs(spellId) >= 20000 then
            key = "cooldown"
        elseif IsTrackedDotOrDebuff(maxDps, spellId) then
            key = "debuff"
        elseif spellId and (
            (maxDps and type(maxDps.SHORT_BUFFS) == "table" and maxDps.SHORT_BUFFS[spellId]) or
            (IsHelpful(spellId) and not IsHarmful(spellId))
        ) then
            key = "buff"
        end
        local r, g, b = GetSmartColor(key)
        return r, g, b, GLOW_ALPHA
    end

    -- "maxdps" mode: follow MaxDps's own colors
    if type(color) == "table" then
        local a = (type(alpha) == "number") and alpha or color.a or GLOW_ALPHA
        return color.r or 1, color.g or 0.85, color.b or 0.2, a
    end
    local g = maxDps and maxDps.db and maxDps.db.global
    if g then
        if overlayType == "cooldown" and type(g.cooldownColor) == "table" then
            local c = g.cooldownColor
            return c.r or 1, c.g or 0.85, c.b or 0.2, (type(alpha) == "number") and alpha or c.a or GLOW_ALPHA
        elseif type(g.highlightColor) == "table" then
            local c = g.highlightColor
            return c.r or 1, c.g or 0.85, c.b or 0.2, (type(alpha) == "number") and alpha or c.a or GLOW_ALPHA
        end
    end
    return 1, 0.85, 0.2, (type(alpha) == "number") and alpha or GLOW_ALPHA
end

local function ApplyStyleGeometry(overlay, button, style, scale)
    local bw = (button and button.GetWidth and button:GetWidth()) or 36
    local bh = (button and button.GetHeight and button:GetHeight()) or 36
    if bw <= 0 then bw = 36 end
    if bh <= 0 then bh = 36 end
    local relScale = scale / DEFAULTS.scale

    overlay:ClearAllPoints()
    if style == "breathing" then
        local mult = BORDER_SCALE * relScale
        overlay:SetSize(bw * mult, bh * mult)
        local anchor = (button and button.icon) or button
        overlay:SetPoint("CENTER", anchor, "CENTER", BORDER_OFFSET_X, BORDER_OFFSET_Y)
    elseif style == "classic" then
        local mult = CLASSIC_BASE_SCALE * relScale
        overlay:SetSize(bw * mult, bh * mult)
        overlay:SetPoint("CENTER", button, "CENTER", 0, 0)
        local layer = overlay.layers and overlay.layers.classic
        if layer and layer.ants then
            layer.ants:SetSize(bw * mult * CLASSIC_ANTS_SCALE, bh * mult * CLASSIC_ANTS_SCALE)
        end
    elseif style == "ring" then
        local mult = RING_BASE_SCALE * relScale
        local rw, rh = bw * mult, bh * mult
        overlay:SetSize(rw, rh)
        overlay:SetPoint("CENTER", button, "CENTER", 0, 0)
        local layer = overlay.layers and overlay.layers.ring
        if layer and layer.halo then
            layer.halo:SetSize(rw * HALO_REL_SCALE, rh * HALO_REL_SCALE)
        end
    elseif style == "brackets" then
        local mult = 1.08 * relScale
        local w, h = bw * mult, bh * mult
        overlay:SetSize(w, h)
        overlay:SetPoint("CENTER", button, "CENTER", 0, 0)
        local layer = overlay.layers and overlay.layers.brackets
        if layer and layer.hBars and layer.vBars then
            local armW = math.max(6, math.floor(w * 0.28 + 0.5))
            local armH = math.max(6, math.floor(h * 0.28 + 0.5))
            for i = 1, #layer.hBars do
                layer.hBars[i]:SetSize(armW, 2)
            end
            for i = 1, #layer.vBars do
                layer.vBars[i]:SetSize(2, armH)
            end
        end
    elseif style == "pixel" then
        local mult = 1.04 * relScale
        local w, h = bw * mult, bh * mult
        overlay:SetSize(w, h)
        overlay:SetPoint("CENTER", button, "CENTER", 0, 0)
        local layer = overlay.layers and overlay.layers.pixel
        if layer then
            layer._w = w
            layer._h = h
        end
    elseif style == "solid" or style == "shimmer" then
        local mult = 1.04 * relScale
        local w, h = bw * mult, bh * mult
        overlay:SetSize(w, h)
        overlay:SetPoint("CENTER", button, "CENTER", 0, 0)
        local layer = overlay.layers and overlay.layers[style]
        if layer and layer.sheen then
            layer.sheen:SetSize(w * 0.55, h * 2.2)
            if layer.sweepAnim then
                layer.sweepAnim:SetOffset(w * 1.9, 0)
            end
        end
    elseif style == "starburst" then
        local mult = 1.55 * relScale
        overlay:SetSize(bw * mult, bh * mult)
        overlay:SetPoint("CENTER", button, "CENTER", 0, 0)
    else
        overlay:SetSize(bw * scale, bh * scale)
        overlay:SetPoint("CENTER", button, "CENTER", 0, 0)
    end
end

-- 1:1 Glowing Bars "circling" (ActionButtonSpellAlertTemplate)
local function BuildCirclingLayer(overlay)
    local ok, alert = pcall(CreateFrame, "Frame", nil, overlay, "ActionButtonSpellAlertTemplate")
    if not ok or not alert or not alert.ProcStartAnim or not alert.ProcLoop then
        return nil
    end
    alert:SetAllPoints(overlay)
    if alert.ProcAltGlow then
        alert.ProcAltGlow:Hide()
    end
    alert:SetScript("OnHide", function(self)
        if self.ProcStartAnim then self.ProcStartAnim:Stop() end
        if self.ProcLoop then self.ProcLoop:Stop() end
    end)
    alert.isAlert = true
    alert.parts = { alert.ProcStartFlipbook, alert.ProcLoopFlipbook }
    alert:Hide()
    return alert
end

local function StartCirclingAlert(alert, playStartAnim)
    if not alert or not alert.isAlert then return end
    if playStartAnim and alert.ProcStartAnim then
        if alert.ProcLoop then alert.ProcLoop:Stop() end
        if alert.ProcStartAnim then alert.ProcStartAnim:Stop() end
        if alert.ProcStartFlipbook then
            alert.ProcStartFlipbook:SetShown(true)
        end
        if alert.ProcLoopFlipbook then
            if not alert._gmdLoopAtlasSet then
                alert.ProcLoopFlipbook:SetAtlas(LOOP_ATLAS)
                alert._gmdLoopAtlasSet = true
            end
            alert.ProcLoopFlipbook:SetAlpha(0)
        end
        alert.ProcStartAnim:Play()
    else
        if alert.ProcStartAnim then alert.ProcStartAnim:Stop() end
        if alert.ProcStartFlipbook then
            alert.ProcStartFlipbook:SetShown(false)
        end
        if alert.ProcLoopFlipbook then
            if not alert._gmdLoopAtlasSet then
                alert.ProcLoopFlipbook:SetAtlas(LOOP_ATLAS)
                alert._gmdLoopAtlasSet = true
            end
            alert.ProcLoopFlipbook:SetAlpha(1)
            alert.ProcLoopFlipbook:Show()
        end
        if alert.ProcLoop and not alert.ProcLoop:IsPlaying() then
            alert.ProcLoop:Play()
        end
    end
end

-- 1:1 Glowing Bars "clean" (rotationhelper_ants_flipbook)
local function BuildCleanLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)
    local tex = f:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints(f)
    if tex.SetAtlas then
        tex:SetAtlas(CLEAN_ATLAS, false, nil, true)
    end
    tex:SetDesaturated(true)

    local group = f:CreateAnimationGroup()
    local fb = group and group:CreateAnimation("FlipBook")
    if group and fb then
        fb:SetTarget(tex)
        fb:SetFlipBookRows(6)
        fb:SetFlipBookColumns(5)
        fb:SetFlipBookFrames(30)
        fb:SetFlipBookFrameWidth(0)
        fb:SetFlipBookFrameHeight(0)
        fb:SetDuration(1.0)
        group:SetLooping("REPEAT")
        f:SetScript("OnShow", function() group:Play() end)
        f:SetScript("OnHide", function() group:Stop() end)
    end
    f.isFlipbook = true
    f.parts = { tex }
    f.group = group
    f:Hide()
    return f
end

-- 1:1 Glowing Bars "breathingClean" (UI-TargetingFrame-Stealable)
local function BuildBreathingLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)
    local tex = f:CreateTexture(nil, "OVERLAY")
    tex:SetAllPoints(f)
    tex:SetTexture(BREATHING_TEX)
    tex:SetTexCoord(BORDER_TRIM, 1 - BORDER_TRIM, BORDER_TRIM, 1 - BORDER_TRIM)
    tex:SetBlendMode("ADD")
    tex:SetDesaturated(true)
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end

    local group = f:CreateAnimationGroup()
    if group then
        local outA = group:CreateAnimation("Alpha")
        outA:SetOrder(1)
        outA:SetTarget(tex)
        outA:SetFromAlpha(1.0)
        outA:SetToAlpha(0.45)
        outA:SetDuration(0.5)
        outA:SetSmoothing("IN_OUT")

        local inA = group:CreateAnimation("Alpha")
        inA:SetOrder(2)
        inA:SetTarget(tex)
        inA:SetFromAlpha(0.45)
        inA:SetToAlpha(1.0)
        inA:SetDuration(0.5)
        inA:SetSmoothing("IN_OUT")

        group:SetLooping("REPEAT")
        f:SetScript("OnShow", function() group:Play() end)
        f:SetScript("OnHide", function() group:Stop() end)
    end
    f.parts = { tex }
    f.group = group
    f:Hide()
    return f
end

-- 1:1 Glowing Bars "circlingClassic" (IconAlert soft square + IconAlertAnts 48px cell march)
local function BuildClassicLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)

    local border = f:CreateTexture(nil, "OVERLAY")
    border:SetTexture(CLASSIC_BORDER_TEX)
    border:SetTexCoord(unpack(CLASSIC_COORDS))
    border:SetBlendMode("ADD")
    border:SetDesaturated(true)
    border:SetAllPoints(f)

    local ants = f:CreateTexture(nil, "OVERLAY")
    ants:SetTexture(CLASSIC_ANTS_TEX)
    ants:SetBlendMode("ADD")
    ants:SetDesaturated(true)
    ants:SetPoint("CENTER", f, "CENTER", 0, 0)

    local columns = math.floor(CLASSIC_ANTS_SHEET / CLASSIC_ANTS_CELL)
    local cell = CLASSIC_ANTS_CELL / CLASSIC_ANTS_SHEET
    local step, carried = 0, 0
    local function draw()
        local left = (step % columns) * cell
        local top  = math.floor(step / columns) * cell
        ants:SetTexCoord(left, left + cell, top, top + cell)
    end
    draw()
    f:SetScript("OnUpdate", function(self, elapsed)
        if self._gmdPaused then return end
        carried = carried + elapsed
        if carried < CLASSIC_ANTS_STEP then return end
        local advance = math.floor(carried / CLASSIC_ANTS_STEP)
        carried = carried - advance * CLASSIC_ANTS_STEP
        step = (step + advance) % CLASSIC_ANTS_CNT
        draw()
    end)

    f.ants = ants
    f.parts = { border, ants }
    f:Hide()
    return f
end

-- Weak-keyed alpha multiplier table (avoids injecting custom fields onto Texture objects)
local texAlphaMult = setmetatable({}, { __mode = "k" })

-- Helper: crisp 4-edge WHITE8x8 border inside parent frame
local function CreateEdgeBorder(parent, thickness, alphaMult)
    local top = parent:CreateTexture(nil, "OVERLAY")
    top:SetTexture(WHITE_TEX)
    top:SetHeight(thickness)
    top:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)

    local bot = parent:CreateTexture(nil, "OVERLAY")
    bot:SetTexture(WHITE_TEX)
    bot:SetHeight(thickness)
    bot:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
    bot:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)

    local left = parent:CreateTexture(nil, "OVERLAY")
    left:SetTexture(WHITE_TEX)
    left:SetWidth(thickness)
    left:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)

    local right = parent:CreateTexture(nil, "OVERLAY")
    right:SetTexture(WHITE_TEX)
    right:SetWidth(thickness)
    right:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, 0)
    right:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)

    if alphaMult then
        texAlphaMult[top] = alphaMult
        texAlphaMult[bot] = alphaMult
        texAlphaMult[left] = alphaMult
        texAlphaMult[right] = alphaMult
    end
    return top, bot, left, right
end

-- New Style 1: Corner Brackets ("brackets") - 4 minimal L-corners with subtle GPU scale+alpha breathing
local function BuildBracketsLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)

    local hBars, vBars, parts = {}, {}, {}
    local corners = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
    for i = 1, 4 do
        local pt = corners[i]
        local h = f:CreateTexture(nil, "OVERLAY")
        h:SetTexture(WHITE_TEX)
        h:SetSize(10, 2)
        h:SetPoint(pt, f, pt, 0, 0)
        hBars[i] = h
        parts[#parts + 1] = h

        local v = f:CreateTexture(nil, "OVERLAY")
        v:SetTexture(WHITE_TEX)
        v:SetSize(2, 10)
        v:SetPoint(pt, f, pt, 0, 0)
        vBars[i] = v
        parts[#parts + 1] = v
    end

    local group = f:CreateAnimationGroup()
    if group then
        local sOut = group:CreateAnimation("Scale")
        sOut:SetOrder(1)
        if sOut.SetScaleFrom then
            sOut:SetScaleFrom(1.0, 1.0)
            sOut:SetScaleTo(1.09, 1.09)
        else
            sOut:SetScale(1.09, 1.09)
        end
        sOut:SetDuration(0.55)
        sOut:SetSmoothing("IN_OUT")

        local aOut = group:CreateAnimation("Alpha")
        aOut:SetOrder(1)
        aOut:SetFromAlpha(1.0)
        aOut:SetToAlpha(0.72)
        aOut:SetDuration(0.55)
        aOut:SetSmoothing("IN_OUT")

        local sIn = group:CreateAnimation("Scale")
        sIn:SetOrder(2)
        if sIn.SetScaleFrom then
            sIn:SetScaleFrom(1.09, 1.09)
            sIn:SetScaleTo(1.0, 1.0)
        else
            sIn:SetScale(1 / 1.09, 1 / 1.09)
        end
        sIn:SetDuration(0.55)
        sIn:SetSmoothing("IN_OUT")

        local aIn = group:CreateAnimation("Alpha")
        aIn:SetOrder(2)
        aIn:SetFromAlpha(0.72)
        aIn:SetToAlpha(1.0)
        aIn:SetDuration(0.55)
        aIn:SetSmoothing("IN_OUT")

        group:SetLooping("REPEAT")
        f:SetScript("OnShow", function() group:Play() end)
        f:SetScript("OnHide", function() group:Stop() end)
    end

    f.hBars = hBars
    f.vBars = vBars
    f.parts = parts
    f.group = group
    f:Hide()
    return f
end

-- New Style 2: Pixel Runner ("pixel") - crisp dim 1px base + 8 orbiting bright dashes (zero per-frame alloc)
local function BuildPixelLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)

    local tB, bB, lB, rB = CreateEdgeBorder(f, 1, 0.28)
    local parts = { tB, bB, lB, rB }
    local segs = {}
    local segCount = 8
    for i = 1, segCount do
        local s = f:CreateTexture(nil, "OVERLAY")
        s:SetTexture(WHITE_TEX)
        s:SetSize(8, 2)
        segs[i] = s
        parts[#parts + 1] = s
    end

    local phase = 0
    local thick = 2
    f._w = 38
    f._h = 38
    f:SetScript("OnUpdate", function(self, elapsed)
        if self._gmdPaused then return end
        phase = (phase + elapsed * 0.55) % 1
        local w = self._w or 38
        local h = self._h or 38
        local perim = 2 * (w + h)
        if perim <= 0 then return end
        local dashLen = math.max(5, math.floor(math.min(w, h) * 0.24 + 0.5))
        for i = 1, segCount do
            local d = ((phase + (i - 1) / segCount) % 1) * perim
            local seg = segs[i]
            seg:ClearAllPoints()
            if d < w then
                local len = math.min(dashLen, w - d)
                seg:SetSize(math.max(1, len), thick)
                seg:SetPoint("TOPLEFT", self, "TOPLEFT", d, 0)
            elseif d < w + h then
                local dy = d - w
                local len = math.min(dashLen, h - dy)
                seg:SetSize(thick, math.max(1, len))
                seg:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, -dy)
            elseif d < 2 * w + h then
                local dx = d - (w + h)
                local len = math.min(dashLen, w - dx)
                seg:SetSize(math.max(1, len), thick)
                seg:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -dx, 0)
            else
                local dy = d - (2 * w + h)
                local len = math.min(dashLen, h - dy)
                seg:SetSize(thick, math.max(1, len))
                seg:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 0, dy)
            end
        end
    end)

    f.parts = parts
    f:Hide()
    return f
end

-- New Style 3: Round Ring ("ring") - native Blizzard round button border + halo breathing
local function BuildRingLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)

    local halo = f:CreateTexture(nil, "ARTWORK")
    halo:SetPoint("CENTER", f, "CENTER", 0, 0)
    halo:SetSize(48, 48)
    if halo.SetAtlas then
        halo:SetAtlas(HALO_ATLAS, false, nil, true)
    else
        halo:SetTexture(STAR_TEX)
    end
    halo:SetBlendMode("ADD")
    halo:SetDesaturated(true)
    texAlphaMult[halo] = 0.72

    local ring = f:CreateTexture(nil, "OVERLAY")
    ring:SetAllPoints(f)
    if ring.SetAtlas then
        ring:SetAtlas(RING_ATLAS, false, nil, true)
    else
        ring:SetTexture(BREATHING_TEX)
    end
    ring:SetBlendMode("ADD")
    ring:SetDesaturated(true)

    local group = f:CreateAnimationGroup()
    if group then
        local outA = group:CreateAnimation("Alpha")
        outA:SetOrder(1)
        outA:SetFromAlpha(1.0)
        outA:SetToAlpha(0.45)
        outA:SetDuration(0.5)
        outA:SetSmoothing("IN_OUT")

        local inA = group:CreateAnimation("Alpha")
        inA:SetOrder(2)
        inA:SetFromAlpha(0.45)
        inA:SetToAlpha(1.0)
        inA:SetDuration(0.5)
        inA:SetSmoothing("IN_OUT")

        group:SetLooping("REPEAT")
        f:SetScript("OnShow", function() group:Play() end)
        f:SetScript("OnHide", function() group:Stop() end)
    end

    f.halo = halo
    f.parts = { halo, ring }
    f.group = group
    f:Hide()
    return f
end

-- New Style 4: Solid Pulse Frame ("solid") - clean crisp 2px border with gentle alpha pulse
local function BuildSolidLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)

    local tB, bB, lB, rB = CreateEdgeBorder(f, 2, 1.0)

    local group = f:CreateAnimationGroup()
    if group then
        local outA = group:CreateAnimation("Alpha")
        outA:SetOrder(1)
        outA:SetFromAlpha(1.0)
        outA:SetToAlpha(0.55)
        outA:SetDuration(0.75)
        outA:SetSmoothing("IN_OUT")

        local inA = group:CreateAnimation("Alpha")
        inA:SetOrder(2)
        inA:SetFromAlpha(0.55)
        inA:SetToAlpha(1.0)
        inA:SetDuration(0.75)
        inA:SetSmoothing("IN_OUT")

        group:SetLooping("REPEAT")
        f:SetScript("OnShow", function() group:Play() end)
        f:SetScript("OnHide", function() group:Stop() end)
    end

    f.parts = { tB, bB, lB, rB }
    f.group = group
    f:Hide()
    return f
end

-- New Style 5: Starburst ("starburst") - dual counter-rotating soft star4 halos
local function BuildStarburstLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)

    local s1 = f:CreateTexture(nil, "OVERLAY")
    s1:SetAllPoints(f)
    s1:SetTexture(STAR_TEX)
    s1:SetBlendMode("ADD")
    s1:SetDesaturated(true)
    texAlphaMult[s1] = 0.85

    local s2 = f:CreateTexture(nil, "OVERLAY")
    s2:SetAllPoints(f)
    s2:SetTexture(STAR_TEX)
    s2:SetBlendMode("ADD")
    s2:SetDesaturated(true)
    texAlphaMult[s2] = 0.65

    local gRot1 = f:CreateAnimationGroup()
    if gRot1 then
        local r1 = gRot1:CreateAnimation("Rotation")
        r1:SetTarget(s1)
        r1:SetDegrees(-360)
        r1:SetDuration(6.0)
        gRot1:SetLooping("REPEAT")
    end

    local gRot2 = f:CreateAnimationGroup()
    if gRot2 then
        local r2 = gRot2:CreateAnimation("Rotation")
        r2:SetTarget(s2)
        r2:SetDegrees(360)
        r2:SetDuration(9.0)
        gRot2:SetLooping("REPEAT")
    end

    local gPulse = f:CreateAnimationGroup()
    if gPulse then
        local aOut = gPulse:CreateAnimation("Alpha")
        aOut:SetOrder(1)
        aOut:SetFromAlpha(0.95)
        aOut:SetToAlpha(0.55)
        aOut:SetDuration(1.0)
        aOut:SetSmoothing("IN_OUT")

        local aIn = gPulse:CreateAnimation("Alpha")
        aIn:SetOrder(2)
        aIn:SetFromAlpha(0.55)
        aIn:SetToAlpha(0.95)
        aIn:SetDuration(1.0)
        aIn:SetSmoothing("IN_OUT")

        gPulse:SetLooping("REPEAT")
    end

    local groups = {}
    if gRot1 then groups[#groups + 1] = gRot1 end
    if gRot2 then groups[#groups + 1] = gRot2 end
    if gPulse then groups[#groups + 1] = gPulse end
    if #groups > 0 then
        f:SetScript("OnShow", function()
            for i = 1, #groups do groups[i]:Play() end
        end)
        f:SetScript("OnHide", function()
            for i = 1, #groups do groups[i]:Stop() end
        end)
    end

    f.parts = { s1, s2 }
    f.groups = groups
    f:Hide()
    return f
end

-- New Style 6: Card Shimmer ("shimmer") - crisp 1.5px border + diagonal light sheen sweeping across
local function BuildShimmerLayer(overlay)
    local f = CreateFrame("Frame", nil, overlay)
    f:SetAllPoints(overlay)

    local tB, bB, lB, rB = CreateEdgeBorder(f, 1.5, 0.88)

    local clip = CreateFrame("Frame", nil, f)
    clip:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    clip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
    if clip.SetClipsChildren then
        clip:SetClipsChildren(true)
    end

    local sheen = clip:CreateTexture(nil, "OVERLAY")
    sheen:SetTexture(STAR_TEX)
    sheen:SetBlendMode("ADD")
    sheen:SetDesaturated(true)
    sheen:SetSize(22, 82)
    sheen:SetPoint("CENTER", clip, "LEFT", -18, 0)
    if sheen.SetRotation then
        sheen:SetRotation(-0.45)
    end
    texAlphaMult[sheen] = 0.85

    local group = clip:CreateAnimationGroup()
    local sweep = nil
    if group then
        sweep = group:CreateAnimation("Translation")
        sweep:SetTarget(sheen)
        sweep:SetOrder(1)
        sweep:SetOffset(76, 0)
        sweep:SetDuration(0.65)
        sweep:SetSmoothing("IN_OUT")

        local aIn = group:CreateAnimation("Alpha")
        aIn:SetTarget(sheen)
        aIn:SetOrder(1)
        aIn:SetFromAlpha(0.0)
        aIn:SetToAlpha(0.95)
        aIn:SetDuration(0.28)

        local aOut = group:CreateAnimation("Alpha")
        aOut:SetTarget(sheen)
        aOut:SetOrder(1)
        aOut:SetStartDelay(0.28)
        aOut:SetFromAlpha(0.95)
        aOut:SetToAlpha(0.0)
        aOut:SetDuration(0.37)

        local pause = group:CreateAnimation("Alpha")
        pause:SetTarget(sheen)
        pause:SetOrder(2)
        pause:SetFromAlpha(0.0)
        pause:SetToAlpha(0.0)
        pause:SetDuration(0.95)

        group:SetLooping("REPEAT")
        f:SetScript("OnShow", function() group:Play() end)
        f:SetScript("OnHide", function() group:Stop() end)
    end

    f.sheen = sheen
    f.sweepAnim = sweep
    f.parts = { tB, bB, lB, rB, sheen }
    f.group = group
    f:Hide()
    return f
end

local STYLE_BUILDERS = {
    circling  = BuildCirclingLayer,
    clean     = BuildCleanLayer,
    breathing = BuildBreathingLayer,
    classic   = BuildClassicLayer,
    brackets  = BuildBracketsLayer,
    pixel     = BuildPixelLayer,
    ring      = BuildRingLayer,
    solid     = BuildSolidLayer,
    starburst = BuildStarburstLayer,
    shimmer   = BuildShimmerLayer,
}

local function ApplyLayerColor(layer, r, g, b, a)
    if layer.isAlert then
        for _, tex in ipairs(layer.parts) do
            if tex then
                tex:SetDesaturated(true)
                tex:SetVertexColor(r, g, b)
            end
        end
    else
        local baseA = a or GLOW_ALPHA
        for _, tex in ipairs(layer.parts) do
            if tex then
                tex:SetDesaturated(true)
                local mult = texAlphaMult[tex] or 1
                tex:SetVertexColor(r, g, b, baseA * mult)
            end
        end
    end
end

local function GetOrCreateStyleLayer(overlay, style)
    if not overlay.layers then overlay.layers = {} end
    if overlay.layers[style] then return overlay.layers[style] end
    local builder = STYLE_BUILDERS[style] or BuildCleanLayer
    local layer = builder(overlay)
    if not layer and style == "circling" then
        layer = overlay.layers.clean or BuildCleanLayer(overlay)
        overlay.layers.clean = layer
    end
    overlay.layers[style] = layer
    return layer
end

local function GetOrCreateOverlay(button, id)
    if not button._gmdOverlays then
        button._gmdOverlays = {}
    end
    local key = (id ~= nil) and id or "_default"
    local overlay = button._gmdOverlays[key]
    if overlay then return overlay end

    overlay = CreateFrame("Frame", nil, button)
    local strata = (button and button.GetFrameStrata and button:GetFrameStrata()) or "HIGH"
    overlay:SetFrameStrata(strata)
    local baseLevel = (button.GetFrameLevel and button:GetFrameLevel()) or 1
    overlay:SetFrameLevel(baseLevel + 8)
    overlay.layers = {}
    overlay:Hide()

    button._gmdOverlays[key] = overlay
    allOverlays[#allOverlays + 1] = overlay
    return overlay
end

-- Mixable Shimmer Sweep Overlay: clipped directly to button icon so it works cleanly with any style/scale
local function BuildShimmerFx(overlay, button)
    local clip = CreateFrame("Frame", nil, overlay)
    clip:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
    clip:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
    clip:SetFrameLevel(((overlay.GetFrameLevel and overlay:GetFrameLevel()) or 1) + 1)
    if clip.SetClipsChildren then
        clip:SetClipsChildren(true)
    end

    local sheen = clip:CreateTexture(nil, "OVERLAY")
    sheen:SetTexture(STAR_TEX)
    sheen:SetBlendMode("ADD")
    sheen:SetDesaturated(true)
    sheen:SetSize(22, 82)
    sheen:SetPoint("CENTER", clip, "LEFT", -18, 0)
    if sheen.SetRotation then
        sheen:SetRotation(-0.45)
    end
    texAlphaMult[sheen] = 0.85

    local group = clip:CreateAnimationGroup()
    local sweep = nil
    if group then
        sweep = group:CreateAnimation("Translation")
        sweep:SetTarget(sheen)
        sweep:SetOrder(1)
        sweep:SetOffset(76, 0)
        sweep:SetDuration(0.65)
        sweep:SetSmoothing("IN_OUT")

        local aIn = group:CreateAnimation("Alpha")
        aIn:SetTarget(sheen)
        aIn:SetOrder(1)
        aIn:SetFromAlpha(0.0)
        aIn:SetToAlpha(0.95)
        aIn:SetDuration(0.28)

        local aOut = group:CreateAnimation("Alpha")
        aOut:SetTarget(sheen)
        aOut:SetOrder(1)
        aOut:SetStartDelay(0.28)
        aOut:SetFromAlpha(0.95)
        aOut:SetToAlpha(0.0)
        aOut:SetDuration(0.37)

        local pause = group:CreateAnimation("Alpha")
        pause:SetTarget(sheen)
        pause:SetOrder(2)
        pause:SetFromAlpha(0.0)
        pause:SetToAlpha(0.0)
        pause:SetDuration(0.95)

        group:SetLooping("REPEAT")
        clip:SetScript("OnShow", function() group:Play() end)
        clip:SetScript("OnHide", function() group:Stop() end)
    end

    clip.sheen = sheen
    clip.sweepAnim = sweep
    clip.group = group
    clip:Hide()
    return clip
end

local IsOverlayOutOfRange, ApplyOutOfRangeVisual, UpdateOutOfRangeStates

local function ShowOverlay(button, id, overlayType, color, alpha, spellId, forceColor, overrides)
    local cfg = EnsureDB()
    local overlay = GetOrCreateOverlay(button, id)
    local style = (overrides and overrides.style and VALID_STYLES[overrides.style]) and overrides.style or cfg.style
    local scale = cfg.scale
    if overrides and overrides.scale ~= nil then
        local ovScale = tonumber(overrides.scale)
        if ovScale then
            scale = math.max(0.8, math.min(2.0, ovScale))
        end
    end
    local useShimmer = cfg.shimmerOverlay
    if overrides and overrides.shimmer ~= nil then
        useShimmer = overrides.shimmer and true or false
    end
    local allowFlash = cfg.startAnim
    if overrides and overrides.startFlash ~= nil then
        allowFlash = overrides.startFlash and true or false
    end
    local checkRange = not (overrides and overrides.rangeCheck == false)
    local targetLayer = GetOrCreateStyleLayer(overlay, style)
    local r, g, b, a
    if type(forceColor) == "table" then
        r, g, b, a = forceColor[1] or 1, forceColor[2] or 0.85, forceColor[3] or 0.2, forceColor[4] or GLOW_ALPHA
    else
        r, g, b, a = ResolveColor(targetMaxDps, overlayType, color, alpha, spellId)
    end

    local isOor = false
    if checkRange and IsOverlayOutOfRange then
        isOor = IsOverlayOutOfRange(button, spellId, id)
    end

    ApplyStyleGeometry(overlay, button, style, scale)
    if not (isOor and overlay.oorAnim and overlay.oorAnim:IsPlaying()) then
        overlay:SetAlpha(targetLayer.isAlert and GLOW_ALPHA or 1)
    end
    overlay:Show()

    local now = GetTime()
    for _, layer in pairs(overlay.layers) do
        if layer == targetLayer then
            if not isOor then
                ApplyLayerColor(layer, r, g, b, a)
            end
            if layer.isAlert then
                local wasShown = layer:IsShown()
                if not wasShown then
                    local sameNext = (id == "next" and button == lastNextButton and (now - lastNextTime) < 4.0)
                    local recentBlink = (overlay._lastHiddenAt ~= nil and (now - overlay._lastHiddenAt) < 1.2)
                    local shouldFlash = allowFlash and (not isOor) and (id ~= "_gmd_missing_buff") and (id ~= "_gmd_missing_weapon_buff") and (not sameNext) and (not recentBlink)
                    layer:Show()
                    StartCirclingAlert(layer, shouldFlash)
                elseif not (isOor and layer._gmdPaused) then
                    local startPlaying = layer.ProcStartAnim and layer.ProcStartAnim:IsPlaying()
                    local loopPlaying  = layer.ProcLoop and layer.ProcLoop:IsPlaying()
                    if not startPlaying and not loopPlaying then
                        StartCirclingAlert(layer, false)
                    end
                end
            else
                if not layer:IsShown() then
                    layer:Show()
                elseif (not (isOor and layer._gmdPaused)) and not IsLayerAnimPlaying(layer) then
                    PlayLayerAnims(layer)
                end
            end
        else
            layer._gmdPaused = false
            if layer:IsShown() then
                layer:Hide()
            end
        end
    end

    if useShimmer and style ~= "shimmer" then
        local fx = overlay.shimmerFx
        if not fx then
            fx = BuildShimmerFx(overlay, button)
            overlay.shimmerFx = fx
        end
        local bw = (button and button.GetWidth and button:GetWidth()) or 36
        local bh = (button and button.GetHeight and button:GetHeight()) or 36
        if bw <= 0 then bw = 36 end
        if bh <= 0 then bh = 36 end
        if fx._bw ~= bw or fx._bh ~= bh then
            fx._bw = bw
            fx._bh = bh
            fx.sheen:SetSize(bw * 0.55, bh * 2.2)
            fx.sheen:ClearAllPoints()
            fx.sheen:SetPoint("CENTER", fx, "LEFT", -bw * 0.5, 0)
            if fx.sweepAnim then
                fx.sweepAnim:SetOffset(bw * 1.9, 0)
            end
        end
        fx.sheen:SetVertexColor(r, g, b, (a or GLOW_ALPHA) * 0.85)
        if not fx:IsShown() then
            fx:Show()
        elseif fx.group and not fx.group:IsPlaying() then
            fx.group:Play()
        end
    elseif overlay.shimmerFx and overlay.shimmerFx:IsShown() then
        overlay.shimmerFx:Hide()
    end

    if id == "next" then
        lastNextButton = button
        lastNextTime = now
    end

    if ApplyOutOfRangeVisual then
        ApplyOutOfRangeVisual(overlay, targetLayer, isOor, r, g, b, a)
    end

    local entry = activeMap[overlay]
    if not entry then
        entry = {}
        activeMap[overlay] = entry
    end
    entry.button      = button
    entry.id          = id
    entry.overlayType = overlayType
    entry.color       = color
    entry.alpha       = alpha
    entry.spellId     = spellId
    entry.forceColor  = forceColor
    entry.overrides   = overrides
    entry.layer       = targetLayer
    entry.r           = r
    entry.g           = g
    entry.b           = b
    entry.a           = a
    entry.isOor       = isOor
end

local function HideOverlay(button, id)
    if not button or not button._gmdOverlays then return end
    local key = (id ~= nil) and id or "_default"
    local overlay = button._gmdOverlays[key]
    if not overlay then return end
    overlay._lastHiddenAt = GetTime()
    if overlay.oorAnim and overlay.oorAnim:IsPlaying() then
        overlay.oorAnim:Stop()
    end
    for _, layer in pairs(overlay.layers) do
        layer._gmdPaused = false
        layer:Hide()
    end
    if overlay.shimmerFx then
        overlay.shimmerFx:Hide()
    end
    overlay:Hide()
    activeMap[overlay] = nil
end

local BUFF_OVERLAY_ID = "_gmd_missing_buff"
local WEAPON_BUFF_OVERLAY_ID = "_gmd_missing_weapon_buff"
local activeBuffButtons = {} -- [button] = true
local activeWeaponBuffButtons = {} -- [button] = true
local UpdateMissingBuffGlows
local UpdateMissingWeaponBuffGlows

local function ClearMissingBuffGlows()
    if next(activeBuffButtons) == nil then return end
    for btn in pairs(activeBuffButtons) do
        HideOverlay(btn, BUFF_OVERLAY_ID)
    end
    activeBuffButtons = {}
end

local function ClearMissingWeaponBuffGlows()
    if next(activeWeaponBuffButtons) == nil then return end
    for btn in pairs(activeWeaponBuffButtons) do
        HideOverlay(btn, WEAPON_BUFF_OVERLAY_ID)
    end
    activeWeaponBuffButtons = {}
end

local function HideAllOverlays(includeBuffs, includeExternal)
    local now = GetTime()
    local nextActive = {}
    for i = 1, #allOverlays do
        local ov = allOverlays[i]
        local info = activeMap[ov]
        local isExt = info and type(info.id) == "string" and string.sub(info.id, 1, 4) == "ext:"
        local keepBuff = (not includeBuffs) and info and (info.id == BUFF_OVERLAY_ID or info.id == WEAPON_BUFF_OVERLAY_ID)
        local keepExt  = (not includeExternal) and isExt
        if keepBuff or keepExt then
            nextActive[ov] = info
        else
            ov._lastHiddenAt = now
            if ov.oorAnim and ov.oorAnim:IsPlaying() then
                ov.oorAnim:Stop()
            end
            for _, layer in pairs(ov.layers) do
                layer._gmdPaused = false
                layer:Hide()
            end
            if ov.shimmerFx then
                ov.shimmerFx:Hide()
            end
            ov:Hide()
        end
    end
    activeMap = nextActive
    if includeBuffs then
        activeBuffButtons = {}
        activeWeaponBuffButtons = {}
    end
end

local function RefreshActiveOverlays()
    local cfg = EnsureDB()
    if not cfg.enabled then
        HideAllOverlays(true)
        return
    end
    local snapshot = {}
    for _, info in pairs(activeMap) do
        if info.id ~= BUFF_OVERLAY_ID and info.id ~= WEAPON_BUFF_OVERLAY_ID then
            snapshot[#snapshot + 1] = info
        end
    end
    for i = 1, #snapshot do
        local info = snapshot[i]
        ShowOverlay(info.button, info.id, info.overlayType, info.color, info.alpha, info.spellId, info.forceColor, info.overrides)
    end
    if UpdateMissingBuffGlows then
        UpdateMissingBuffGlows(true)
    end
    if UpdateMissingWeaponBuffGlows then
        UpdateMissingWeaponBuffGlows(true)
    end
end

-- ============================================================================
-- Missing Self-Buff Reminders (Glowing Bars logic, Forever 16001 safe)
-- ============================================================================
local function IsSecretValue(v)
    if v == nil then return false end
    if type(issecretvalueFn) == "function" then
        local ok, res = pcall(issecretvalueFn, v)
        if ok and res then return true end
    end
    if type(canaccessvalueFn) == "function" then
        local ok, res = pcall(canaccessvalueFn, v)
        if ok and res == false then return true end
    end
    return false
end

local function GetSpellNameSafe(spellId)
    if type(spellId) ~= "number" then return nil end
    local cached = spellNameCache[spellId]
    if cached ~= nil then return cached end
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, spellId)
        if ok and type(name) == "string" and name ~= "" and not IsSecretValue(name) then
            spellNameCache[spellId] = name
            return name
        end
    end
    if type(legacyGetSpellInfo) == "function" then
        local ok, name = pcall(legacyGetSpellInfo, spellId)
        if ok and type(name) == "string" and name ~= "" and not IsSecretValue(name) then
            spellNameCache[spellId] = name
            return name
        end
    end
    return nil
end

-- ============================================================================
-- Out-of-Range Animation Indicator (secret-safe, pauses motion & pulses red)
-- ============================================================================
local function EnsureOorAnim(overlay)
    if overlay.oorAnim then return overlay.oorAnim end
    local grp = overlay:CreateAnimationGroup()
    if grp then
        local outA = grp:CreateAnimation("Alpha")
        outA:SetOrder(1)
        outA:SetFromAlpha(0.90)
        outA:SetToAlpha(0.28)
        outA:SetDuration(0.38)
        outA:SetSmoothing("IN_OUT")

        local inA = grp:CreateAnimation("Alpha")
        inA:SetOrder(2)
        inA:SetFromAlpha(0.28)
        inA:SetToAlpha(0.90)
        inA:SetDuration(0.38)
        inA:SetSmoothing("IN_OUT")

        grp:SetLooping("REPEAT")
    end
    overlay.oorAnim = grp
    return grp
end

local function PauseAnimGroup(grp)
    if not grp then return end
    if grp.IsPlaying and grp:IsPlaying() then
        if grp.Pause then
            grp:Pause()
        else
            grp:Stop()
        end
    end
end

IsOverlayOutOfRange = function(button, spellId, id)
    local cfg = EnsureDB()
    if not cfg.rangeIndicator then return false end
    if id == BUFF_OVERLAY_ID or id == WEAPON_BUFF_OVERLAY_ID or id == "_gmd_panel_preview" or id == "_gmd_bar_preview" then
        return false
    end
    if not (UnitExists and UnitExists("target")) then return false end
    if UnitIsDead and UnitIsDead("target") then return false end
    if UnitCanAttack then
        local okA, canAtk = pcall(UnitCanAttack, "player", "target")
        if not okA or IsSecretValue(canAtk) or not canAtk then return false end
    end

    local action = GetButtonActionSlot and GetButtonActionSlot(button) or nil
    if action then
        if C_ActionBar and C_ActionBar.IsActionInRange then
            local ok, inRange = pcall(C_ActionBar.IsActionInRange, action)
            if ok and not IsSecretValue(inRange) and inRange ~= nil then
                return (inRange == false or inRange == 0)
            end
        end
        if type(legacyIsActionInRange) == "function" then
            local ok, inRange = pcall(legacyIsActionInRange, action)
            if ok and not IsSecretValue(inRange) and inRange ~= nil then
                return (inRange == false or inRange == 0)
            end
        end
    end

    if type(spellId) == "number" then
        if C_Spell and C_Spell.IsSpellInRange then
            local ok, inRange = pcall(C_Spell.IsSpellInRange, spellId, "target")
            if ok and not IsSecretValue(inRange) and inRange ~= nil then
                return (inRange == false or inRange == 0)
            end
        end
        local nm = GetSpellNameSafe(spellId)
        if nm and type(legacyIsSpellInRange) == "function" then
            local ok, inRange = pcall(legacyIsSpellInRange, nm, "target")
            if ok and not IsSecretValue(inRange) and inRange ~= nil then
                return (inRange == false or inRange == 0)
            end
        end
    end
    return false
end

ApplyOutOfRangeVisual = function(overlay, layer, isOor, r, g, b, a)
    if not overlay or not layer then return end
    layer._gmdPauseToken = (layer._gmdPauseToken or 0) + 1
    local tok = layer._gmdPauseToken
    if isOor then
        local wasPaused = (layer._gmdPaused == true)
        local orR, orG, orB = GetSmartColor("oor")
        ApplyLayerColor(layer, orR, orG, orB, a or GLOW_ALPHA)
        if overlay.shimmerFx and overlay.shimmerFx.sheen then
            overlay.shimmerFx.sheen:SetVertexColor(orR, orG, orB, (a or GLOW_ALPHA) * 0.85)
            if overlay.shimmerFx:IsShown() and overlay.shimmerFx.group and not overlay.shimmerFx.group:IsPlaying() then
                overlay.shimmerFx.group:Play()
            end
        end
        layer._gmdPaused = true
        if layer.isAlert then
            local startPlaying = layer.ProcStartAnim and layer.ProcStartAnim:IsPlaying()
            local startShown   = layer.ProcStartFlipbook and layer.ProcStartFlipbook:IsShown()
            local loopPlaying  = layer.ProcLoop and layer.ProcLoop:IsPlaying()
            if startPlaying or startShown then
                StartCirclingAlert(layer, false)
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function()
                        if layer._gmdPauseToken == tok and layer._gmdPaused and layer:IsShown() then
                            PauseAnimGroup(layer.ProcLoop)
                        end
                    end)
                end
            elseif not (wasPaused and not loopPlaying) then
                if layer:IsShown() and not loopPlaying then
                    StartCirclingAlert(layer, false)
                end
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function()
                        if layer._gmdPauseToken == tok and layer._gmdPaused and layer:IsShown() then
                            PauseAnimGroup(layer.ProcLoop)
                        end
                    end)
                end
            end
        elseif layer.isFlipbook then
            if not (wasPaused and layer.group and not layer.group:IsPlaying()) then
                if layer:IsShown() and layer.group and not layer.group:IsPlaying() then
                    layer.group:Play()
                end
                if C_Timer and C_Timer.After then
                    C_Timer.After(0, function()
                        if layer._gmdPauseToken == tok and layer._gmdPaused and layer:IsShown() then
                            PauseAnimGroup(layer.group)
                        end
                    end)
                end
            end
        elseif layer.sheen then
            if layer:IsShown() then
                PlayLayerAnims(layer)
            end
        else
            if layer.groups then
                for i = 1, #layer.groups do
                    PauseAnimGroup(layer.groups[i])
                end
            else
                PauseAnimGroup(layer.group)
            end
        end
        local oor = EnsureOorAnim(overlay)
        if oor and not oor:IsPlaying() then
            oor:Play()
        end
    else
        if overlay.oorAnim and overlay.oorAnim:IsPlaying() then
            overlay.oorAnim:Stop()
        end
        overlay:SetAlpha(layer.isAlert and GLOW_ALPHA or 1)
        layer._gmdPaused = false
        ApplyLayerColor(layer, r, g, b, a or GLOW_ALPHA)
        if layer.isAlert then
            if layer:IsShown() then
                local sp = layer.ProcStartAnim and layer.ProcStartAnim:IsPlaying()
                local lp = layer.ProcLoop and layer.ProcLoop:IsPlaying()
                if not sp and not lp then
                    StartCirclingAlert(layer, false)
                end
            end
        elseif layer:IsShown() then
            PlayLayerAnims(layer)
        end
        if overlay.shimmerFx and overlay.shimmerFx:IsShown() then
            overlay.shimmerFx.sheen:SetVertexColor(r, g, b, (a or GLOW_ALPHA) * 0.85)
            if overlay.shimmerFx.group and not overlay.shimmerFx.group:IsPlaying() then
                overlay.shimmerFx.group:Play()
            end
        end
    end
end

UpdateOutOfRangeStates = function()
    local cfg = EnsureDB()
    if next(activeMap) == nil then return end
    for ov, info in pairs(activeMap) do
        local isExt = type(info.id) == "string" and string.sub(info.id, 1, 4) == "ext:"
        if cfg.enabled or isExt then
            local skipRange = info.overrides and info.overrides.rangeCheck == false
            if (not skipRange) and info.id ~= BUFF_OVERLAY_ID and info.id ~= WEAPON_BUFF_OVERLAY_ID and info.id ~= "_gmd_panel_preview" and info.id ~= "_gmd_bar_preview" then
                local oor = IsOverlayOutOfRange(info.button, info.spellId, info.id)
                if oor ~= info.isOor then
                    info.isOor = oor
                    ApplyOutOfRangeVisual(ov, info.layer, oor, info.r, info.g, info.b, info.a)
                end
            end
        end
    end
end

local function NormalizeSpellName(name)
    if type(name) ~= "string" or name == "" then return nil end
    local cached = normalizedNameCache[name]
    if cached ~= nil then return cached end
    local base = string.match(name, "^(.-)%s*%(") or name
    local norm = string.lower(string.gsub(base, "^%s*(.-)%s*$", "%1"))
    normalizedNameCache[name] = norm
    return norm
end

local CLASS_BUFF_GROUPS = {
    WARLOCK = {
        { ids = { 706, 687 }, dur = 1800 },                                 -- Demon Armor / Demon Skin
        { ids = { 19028 }, petOnly = true, dur = 0 },                       -- Soul Link
        { ids = { 5697 }, swimOnly = true, dur = 600 },                     -- Unending Breath
    },
    MAGE = {
        { ids = { 1459, 23028 }, dur = 1800 },                              -- Arcane Intellect / Brilliance
        { ids = { 6117, 7302, 168 }, dur = 1800 },                          -- Mage / Ice / Frost Armor
    },
    PRIEST = {
        { ids = { 1243, 21562 }, dur = 1800 },                              -- Power Word: Fortitude / Prayer
        { ids = { 588 }, dur = 600 },                                       -- Inner Fire
        { ids = { 14752, 27681 }, dur = 1800 },                             -- Divine Spirit / Prayer
        { ids = { 976, 27683 }, dur = 600 },                                -- Shadow Protection / Prayer
        { ids = { 15473 }, dur = 0 },                                       -- Shadowform
    },
    DRUID = {
        { ids = { 1126, 21849 }, dur = 1800 },                              -- Mark / Gift of the Wild
        { ids = { 467 }, dur = 600 },                                       -- Thorns
    },
    PALADIN = {
        { ids = { 465, 7294, 19746, 20218, 19891, 19888, 19876 }, dur = 0 }, -- Auras
        { ids = { 20217, 19740, 19742, 1038, 19977, 25898, 25782, 25894, 25895, 25890 }, dur = 300 }, -- Blessings
    },
    SHAMAN = {
        { ids = { 324, 408510 }, dur = 600 },                               -- Lightning / Water Shield
    },
    HUNTER = {
        { ids = { 13165, 13163, 20043, 5118, 13159, 13161 }, dur = 0 },     -- Aspects
        { ids = { 19506 }, dur = 1800 },                                    -- Trueshot Aura
    },
    WARRIOR = {
        { ids = { 6673 }, dur = 120 },                                      -- Battle Shout
    },
    ROGUE = {},
}

-- Out-of-combat expirationTime cache + UNIT_SPELLCAST_SUCCEEDED in-combat tracking
local buffExpiryByGroup = {} -- [groupIndex] = expirationTime (GetTime() clock, or math.huge)
local buffCacheReady    = false
local weaponExpiryMH    = 0
local weaponExpiryOH    = 0
local weaponCacheReady  = false

local function ButtonHasActiveMaxDpsGlow(btn)
    if not btn or not btn._gmdOverlays then return false end
    for k, ov in pairs(btn._gmdOverlays) do
        if k ~= BUFF_OVERLAY_ID and k ~= WEAPON_BUFF_OVERLAY_ID and k ~= "_gmd_panel_preview" and k ~= "_gmd_bar_preview" then
            if not (type(k) == "string" and string.sub(k, 1, 4) == "ext:") then
                if ov and ov:IsShown() then
                    return true
                end
            end
        end
    end
    return false
end

GetButtonActionSlot = function(btn)
    if not btn or type(btn) ~= "table" then return nil end
    if btn.GetPagedID then
        local ok, val = pcall(btn.GetPagedID, btn)
        if ok and not IsSecretValue(val) and type(val) == "number" and val > 0 then
            return val
        end
    end
    if btn.CalculateAction then
        local ok, val = pcall(btn.CalculateAction, btn)
        if ok and not IsSecretValue(val) and type(val) == "number" and val > 0 then
            return val
        end
    end
    if not IsSecretValue(btn.action) and type(btn.action) == "number" and btn.action > 0 then
        return btn.action
    end
    if btn.GetAttribute then
        local ok, val = pcall(btn.GetAttribute, btn, "action")
        local num = ok and not IsSecretValue(val) and tonumber(val) or nil
        if num and num > 0 then
            return num
        end
    end
    return nil
end

local function GetKnownActionButtons(force)
    if not knownButtonsDirty and not force then
        return knownActionButtons
    end
    local list = {}
    local seen = {}
    local function add(btn)
        if btn and not seen[btn] and type(btn) == "table" then
            seen[btn] = true
            list[#list + 1] = btn
        end
    end
    for p = 1, #BLIZZ_BAR_PREFIXES do
        local prefix = BLIZZ_BAR_PREFIXES[p]
        for i = 1, 12 do
            add(rawget(_G, prefix .. i))
        end
    end
    for i = 1, 120 do
        add(rawget(_G, "BT4Button" .. i))
        add(rawget(_G, "DominosActionButton" .. i))
    end
    for b = 1, 10 do
        for i = 1, 12 do
            add(rawget(_G, "ElvUI_Bar" .. b .. "Button" .. i))
        end
    end
    knownActionButtons = list
    knownButtonsDirty = false
    return list
end

local function ScanBuffButtons(force)
    if cachedBuffButtonMap and not buffBtnCacheDirty and not force then
        return cachedBuffButtonMap
    end
    local map = {} -- [normalizedSpellName] = { btn1, btn2, ... }
    local seen = {}

    local function recordButtonSpell(btn, spellName)
        local key = NormalizeSpellName(spellName)
        if not key then return end
        local list = map[key]
        if not list then
            list = {}
            map[key] = list
        end
        for i = 1, #list do
            if list[i] == btn then return end
        end
        list[#list + 1] = btn
    end

    local function recordMacro(btn, macroRef)
        if not macroRef or not GetMacroSpell then return end
        local okM, mSpell = pcall(GetMacroSpell, macroRef)
        if okM and not IsSecretValue(mSpell) then
            if type(mSpell) == "number" then
                local nm = GetSpellNameSafe(mSpell)
                if nm then recordButtonSpell(btn, nm) end
            elseif type(mSpell) == "string" and mSpell ~= "" then
                recordButtonSpell(btn, mSpell)
            end
        end
    end

    local function inspectButton(btn)
        if not btn or seen[btn] or type(btn) ~= "table" then return end
        seen[btn] = true
        if btn.IsShown and not btn:IsShown() then return end

        local action = GetButtonActionSlot(btn)
        if action and GetActionInfo then
            local ok, aType, aId = pcall(GetActionInfo, action)
            if ok and not IsSecretValue(aType) and not IsSecretValue(aId) then
                if aType == "spell" and type(aId) == "number" then
                    local nm = GetSpellNameSafe(aId)
                    if nm then recordButtonSpell(btn, nm) end
                elseif aType == "macro" and aId then
                    recordMacro(btn, aId)
                end
            end
            return
        end

        if btn.GetAttribute then
            local okT, bType = pcall(btn.GetAttribute, btn, "type")
            if okT and not IsSecretValue(bType) then
                if bType == "spell" then
                    local okS, spRef = pcall(btn.GetAttribute, btn, "spell")
                    if okS and not IsSecretValue(spRef) then
                        if type(spRef) == "number" then
                            local nm = GetSpellNameSafe(spRef)
                            if nm then recordButtonSpell(btn, nm) end
                        elseif type(spRef) == "string" and spRef ~= "" then
                            recordButtonSpell(btn, spRef)
                        end
                    end
                elseif bType == "macro" then
                    local okM, mRef = pcall(btn.GetAttribute, btn, "macro")
                    if okM and not IsSecretValue(mRef) and mRef then
                        recordMacro(btn, mRef)
                    end
                end
            end
        end
    end

    local btns = GetKnownActionButtons(force)
    for i = 1, #btns do
        inspectButton(btns[i])
    end
    if targetMaxDps and type(targetMaxDps.Spells) == "table" then
        for spId, spBtns in pairs(targetMaxDps.Spells) do
            if type(spId) == "number" and type(spBtns) == "table" then
                local nm = GetSpellNameSafe(spId)
                if nm then
                    for _, btn in pairs(spBtns) do
                        if type(btn) == "table" and (not btn.IsShown or btn:IsShown()) then
                            recordButtonSpell(btn, nm)
                        end
                    end
                end
            end
        end
    end
    cachedBuffButtonMap = map
    buffBtnCacheDirty = false
    return map
end

local auraNamesScratch     = {}
local auraIdsScratch       = {}
local auraExpByIdScratch   = {}
local auraExpByNameScratch = {}
local auraScanResult       = {
    names     = auraNamesScratch,
    ids       = auraIdsScratch,
    expById   = auraExpByIdScratch,
    expByName = auraExpByNameScratch,
    count     = 0,
}

local function ScanPlayerAurasSafe()
    WipeTable(auraNamesScratch)
    WipeTable(auraIdsScratch)
    WipeTable(auraExpByIdScratch)
    WipeTable(auraExpByNameScratch)
    local activeNames = auraNamesScratch
    local activeIds = auraIdsScratch
    local expById = auraExpByIdScratch
    local expByName = auraExpByNameScratch
    local hasHidden = false
    local readableCount = 0

    local function recordExp(sid, key, rawExp)
        local exp = nil
        if not IsSecretValue(rawExp) and type(rawExp) == "number" then
            exp = (rawExp == 0) and math.huge or rawExp
        end
        if exp then
            if sid and ((not expById[sid]) or exp > expById[sid]) then
                expById[sid] = exp
            end
            if key and ((not expByName[key]) or exp > expByName[key]) then
                expByName[key] = exp
            end
        end
    end

    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 60 do
            local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok then
                hasHidden = true
                break
            end
            if not aura then break end
            if IsSecretValue(aura) or type(aura) ~= "table" then
                hasHidden = true
            else
                local sid = aura.spellId
                local nm  = aura.name
                local rawExp = aura.expirationTime
                local sidSec = IsSecretValue(sid)
                local nmSec  = IsSecretValue(nm)
                if sidSec or nmSec then
                    hasHidden = true
                end
                local safeSid = ((not sidSec) and type(sid) == "number") and sid or nil
                local key = nil
                if safeSid then
                    readableCount = readableCount + 1
                    activeIds[safeSid] = true
                    local resolved = GetSpellNameSafe(safeSid)
                    key = NormalizeSpellName(resolved)
                    if key then activeNames[key] = true end
                    recordExp(safeSid, key, rawExp)
                end
                if (not nmSec) and type(nm) == "string" and nm ~= "" then
                    local nKey = NormalizeSpellName(nm)
                    if nKey then
                        activeNames[nKey] = true
                        recordExp(safeSid, nKey, rawExp)
                    end
                end
            end
        end
    elseif rawget(_G, "UnitBuff") then
        local legacyUnitBuff = rawget(_G, "UnitBuff")
        for i = 1, 60 do
            local ok, nm, _, _, _, _, rawExp, _, _, _, sid = pcall(legacyUnitBuff, "player", i)
            if not ok then
                hasHidden = true
                break
            end
            if nm == nil and sid == nil then break end
            local sidSec = IsSecretValue(sid)
            local nmSec  = IsSecretValue(nm)
            if sidSec or nmSec then
                hasHidden = true
            end
            local safeSid = ((not sidSec) and type(sid) == "number") and sid or nil
            if safeSid then
                readableCount = readableCount + 1
                activeIds[safeSid] = true
                recordExp(safeSid, nil, rawExp)
            end
            if (not nmSec) and type(nm) == "string" and nm ~= "" then
                local nKey = NormalizeSpellName(nm)
                if nKey then
                    activeNames[nKey] = true
                    recordExp(safeSid, nKey, rawExp)
                end
            end
        end
    end
    auraScanResult.count = readableCount
    return auraScanResult, hasHidden
end

local function GetGroupBuffExpiry(grp, auras)
    local now = GetTime()
    local fallbackExp = (grp.dur == 0) and math.huge or (now + (grp.dur or 600))
    for i = 1, #grp.ids do
        local sid = grp.ids[i]
        if auras.ids[sid] then
            return true, auras.expById[sid] or fallbackExp
        end
        local nm = GetSpellNameSafe(sid)
        local key = NormalizeSpellName(nm)
        if key and auras.names[key] then
            return true, auras.expByName[key] or fallbackExp
        end
        if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
            local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, sid)
            if ok and aura ~= nil and not IsSecretValue(aura) and type(aura) == "table" then
                local rawExp = aura.expirationTime
                if not IsSecretValue(rawExp) and type(rawExp) == "number" then
                    return true, (rawExp == 0) and math.huge or rawExp
                end
                return true, fallbackExp
            end
        end
    end
    return false, 0
end

local function IsGroupBuffActive(grp, auras)
    local isUp = GetGroupBuffExpiry(grp, auras)
    return isUp
end

UpdateMissingBuffGlows = function(forceRedraw)
    local cfg = EnsureDB()
    if (not cfg.enabled) or (not cfg.missingBuffs) then
        ClearMissingBuffGlows()
        return
    end
    if (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
        or (UnitOnTaxi and UnitOnTaxi("player"))
        or (IsMounted and IsMounted())
        or (UnitInVehicle and UnitInVehicle("player"))
    then
        ClearMissingBuffGlows()
        return
    end

    local classFile = GetPlayerClassFile()
    local groups = classFile and CLASS_BUFF_GROUPS[classFile]
    if not groups or #groups == 0 then
        ClearMissingBuffGlows()
        return
    end

    local now = GetTime()
    local inCombat = (UnitAffectingCombat and UnitAffectingCombat("player")) or false
    local auras, hasHidden = ScanPlayerAurasSafe()
    local trustLive = (auras ~= nil) and (not inCombat) and (not hasHidden)

    if trustLive then
        buffCacheReady = true
        for g = 1, #groups do
            local isUp, exp = GetGroupBuffExpiry(groups[g], auras)
            buffExpiryByGroup[g] = isUp and exp or 0
        end
    elseif not buffCacheReady then
        ClearMissingBuffGlows()
        return
    end

    -- Check which buff groups are actually missing before scanning buttons
    local missingGroups = nil
    for g = 1, #groups do
        local grp = groups[g]
        local condOk = true
        if grp.petOnly then
            condOk = (UnitExists and UnitExists("pet")) and (not (UnitIsDead and UnitIsDead("pet"))) or false
        elseif grp.swimOnly then
            condOk = (IsSwimming and IsSwimming()) or false
        end

        local isUp = false
        if trustLive then
            isUp = (buffExpiryByGroup[g] or 0) > now
        else
            if auras and IsGroupBuffActive(grp, auras) then
                isUp = true
            else
                isUp = (buffExpiryByGroup[g] or 0) > now
            end
        end

        if condOk and not isUp then
            if not missingGroups then missingGroups = {} end
            missingGroups[#missingGroups + 1] = grp
        end
    end

    if not missingGroups then
        ClearMissingBuffGlows()
        return
    end

    local buttonMap = ScanBuffButtons()
    local desiredButtons = {}
    for m = 1, #missingGroups do
        local grp = missingGroups[m]
        for i = 1, #grp.ids do
            local sid = grp.ids[i]
            local nm = GetSpellNameSafe(sid)
            local key = NormalizeSpellName(nm)
            local btns = key and buttonMap[key]
            if btns and #btns > 0 then
                for b = 1, #btns do
                    local btn = btns[b]
                    if not ButtonHasActiveMaxDpsGlow(btn) then
                        desiredButtons[btn] = sid
                    end
                end
                break
            end
        end
    end

    for btn in pairs(activeBuffButtons) do
        if not desiredButtons[btn] then
            HideOverlay(btn, BUFF_OVERLAY_ID)
            activeBuffButtons[btn] = nil
        end
    end

    if next(desiredButtons) == nil then return end
    local br, bg, bb = GetSmartColor("buff")
    local buffColor = { br, bg, bb, GLOW_ALPHA }

    for btn, sid in pairs(desiredButtons) do
        local ov = btn._gmdOverlays and btn._gmdOverlays[BUFF_OVERLAY_ID]
        if forceRedraw or activeBuffButtons[btn] ~= sid or not (ov and ov:IsShown()) then
            ShowOverlay(btn, BUFF_OVERLAY_ID, "normal", nil, nil, sid, buffColor)
            activeBuffButtons[btn] = sid
        end
    end
end

-- ============================================================================
-- Missing Weapon Buff Reminders (Spellstone, Firestone, Imbues, Poisons)
-- ============================================================================
local CLASS_WEAPON_BUFFS = {
    WARLOCK = {
        {
            key    = "Spellstone",
            dur    = 1800,
            spells = { 2362, 1237152, 1237156, 1237159 },
            items  = { 5522, 13602, 13603 },
            match  = { "spellstone" },
        },
        {
            key    = "Firestone",
            dur    = 1800,
            spells = { 6366, 758, 17945, 17947, 17949 },
            items  = { 1254, 13699, 13700, 13701 },
            match  = { "firestone" },
        },
    },
    SHAMAN = {
        {
            key    = "Flametongue",
            dur    = 1800,
            spells = { 8024, 8027, 8030, 16339, 16341, 16342, 461634 },
            items  = {},
            match  = { "flametongue" },
        },
        {
            key    = "Rockbiter",
            dur    = 1800,
            spells = { 8017, 8018, 8019, 10399, 16314, 16315, 16316, 461635 },
            items  = {},
            match  = { "rockbiter" },
        },
        {
            key    = "Frostbrand",
            dur    = 1800,
            spells = { 8033, 8038, 10456, 16355, 16356, 461633 },
            items  = {},
            match  = { "frostbrand" },
        },
        {
            key    = "Windfury",
            dur    = 1800,
            spells = { 8232, 8235, 10486, 16362, 439431, 461636 },
            items  = {},
            match  = { "windfury" },
        },
    },
    ROGUE = {
        {
            key    = "InstantPoison",
            dur    = 1800,
            spells = { 8679, 8686, 8688, 11338, 11339, 11340 },
            items  = { 6947, 6949, 6950, 8926, 8927, 8928 },
            match  = { "instant poison" },
        },
        {
            key    = "DeadlyPoison",
            dur    = 1800,
            spells = { 2823, 2824, 11355, 11356, 25351 },
            items  = { 2892, 2893, 8984, 8985, 20844 },
            match  = { "deadly poison" },
        },
        {
            key    = "WoundPoison",
            dur    = 1800,
            spells = { 13219, 13225, 13226, 13227 },
            items  = { 10918, 10920, 10921, 10922 },
            match  = { "wound poison" },
        },
        {
            key    = "CripplingPoison",
            dur    = 1800,
            spells = { 3408, 11202 },
            items  = { 3775, 3776 },
            match  = { "crippling" },
        },
        {
            key    = "MindNumbingPoison",
            dur    = 1800,
            spells = { 5761, 8693, 11399 },
            items  = { 5237, 6951, 9186 },
            match  = { "mind-numbing", "mind numbing" },
        },
    },
}

local function IsWeaponEquippedInSlot(slotId)
    if not (GetInventoryItemID) then return false end
    local ok, itemId = pcall(GetInventoryItemID, "player", slotId)
    if not ok or IsSecretValue(itemId) or not itemId then return false end
    if slotId == 17 then
        if C_Item and C_Item.GetItemInfoInstant then
            local okI, _, _, _, _, _, classID = pcall(C_Item.GetItemInfoInstant, itemId)
            if okI and not IsSecretValue(classID) and type(classID) == "number" then
                return classID == 2 -- Enum.ItemClass.Weapon (skip shields / off-hand frills)
            end
        end
        return false
    end
    return true
end

local function ReadWeaponImbueState(isOffhand)
    local slotId = isOffhand and 17 or 16
    if not IsWeaponEquippedInSlot(slotId) then
        return { equipped = false, has = true, remainSec = 0 }
    end

    -- Primary WoW: Forever (16001) API separating Imbue from Temporary oils/stones
    if C_Item and C_Item.GetWeaponEnchantInfo and Enum and Enum.WeaponSlot and Enum.ItemEnchantType then
        local wSlot = isOffhand and Enum.WeaponSlot.OffHand or Enum.WeaponSlot.MainHand
        local ok, list = pcall(C_Item.GetWeaponEnchantInfo, wSlot)
        if ok and not IsSecretValue(list) and type(list) == "table" then
            local wantedType = Enum.ItemEnchantType.Imbue
            for i = 1, #list do
                local entry = list[i]
                if type(entry) == "table" then
                    local kind = entry.enchantType
                    local has  = entry.hasEnchant
                    if IsSecretValue(kind) or IsSecretValue(has) then
                        return { equipped = true, has = nil, remainSec = 0 }
                    end
                    if kind == wantedType and has == true then
                        local tLeft = entry.timeLeft
                        local rem = 999999
                        if not IsSecretValue(tLeft) and type(tLeft) == "number" and tLeft > 0 then
                            rem = tLeft / 1000
                        end
                        return { equipped = true, has = true, remainSec = rem }
                    end
                end
            end
            return { equipped = true, has = false, remainSec = 0 }
        end
    end

    -- Fallback 1: C_PaperDollInfo.GetTemporaryEnchantmentInfo
    if C_PaperDollInfo and C_PaperDollInfo.GetTemporaryEnchantmentInfo then
        local ok, info = pcall(C_PaperDollInfo.GetTemporaryEnchantmentInfo, slotId)
        if ok then
            if info == nil then
                return { equipped = true, has = false, remainSec = 0 }
            end
            if not IsSecretValue(info) and type(info) == "table" then
                local rMs = info.remainingTimeMs
                local rem = 999999
                if not IsSecretValue(rMs) and type(rMs) == "number" and rMs > 0 then
                    rem = rMs / 1000
                end
                return { equipped = true, has = true, remainSec = rem }
            end
        end
    end

    -- Fallback 2: Legacy GetWeaponEnchantInfo()
    if type(legacyGetWeaponEnchantInfo) == "function" then
        local ok, hasMH, mhExp, _, _, hasOH, ohExp = pcall(legacyGetWeaponEnchantInfo)
        if ok then
            local has = isOffhand and hasOH or hasMH
            local exp = isOffhand and ohExp or mhExp
            if IsSecretValue(has) then
                return { equipped = true, has = nil, remainSec = 0 }
            end
            if has then
                local rem = 999999
                if not IsSecretValue(exp) and type(exp) == "number" and exp > 0 then
                    rem = exp / 1000
                end
                return { equipped = true, has = true, remainSec = rem }
            end
            return { equipped = true, has = false, remainSec = 0 }
        end
    end

    return { equipped = true, has = nil, remainSec = 0 }
end

local function MatchEntryTokens(text, entry)
    if type(text) ~= "string" or text == "" or not entry or not entry.match then return false end
    local low = string.lower(text)
    for j = 1, #entry.match do
        if string.find(low, entry.match[j], 1, true) then
            return true
        end
    end
    return false
end

local function MatchTextTokens(text, entries)
    if type(text) ~= "string" or text == "" then return nil end
    for i = 1, #entries do
        local entry = entries[i]
        if MatchEntryTokens(text, entry) then
            return entry
        end
    end
    return nil
end

local function ScanWeaponBuffButtons(entries, force)
    if cachedWeaponButtonMap and not weaponBtnCacheDirty and not force then
        return cachedWeaponButtonMap
    end
    local bySpell = {}
    local byItem  = {}
    for i = 1, #entries do
        local entry = entries[i]
        if entry.spells then
            for j = 1, #entry.spells do bySpell[entry.spells[j]] = entry end
        end
        if entry.items then
            for j = 1, #entry.items do byItem[entry.items[j]] = entry end
        end
    end

    local matched = {} -- [button] = entry
    local seen = {}

    local function checkMacro(btn, macroRef)
        if not macroRef then return end
        if GetMacroSpell then
            local okS, sp = pcall(GetMacroSpell, macroRef)
            if okS and not IsSecretValue(sp) then
                if type(sp) == "number" and bySpell[sp] then
                    matched[btn] = bySpell[sp]
                    return
                elseif type(sp) == "number" then
                    local nm = GetSpellNameSafe(sp)
                    local e = MatchTextTokens(nm, entries)
                    if e then matched[btn] = e; return end
                elseif type(sp) == "string" then
                    local e = MatchTextTokens(sp, entries)
                    if e then matched[btn] = e; return end
                end
            end
        end
        if GetMacroInfo then
            local okI, mName, _, mBody = pcall(GetMacroInfo, macroRef)
            if okI then
                if not IsSecretValue(mName) then
                    local e = MatchTextTokens(mName, entries)
                    if e then matched[btn] = e; return end
                end
                if not IsSecretValue(mBody) then
                    local e = MatchTextTokens(mBody, entries)
                    if e then matched[btn] = e; return end
                end
            end
        end
    end

    local function inspectButton(btn)
        if not btn or seen[btn] or type(btn) ~= "table" then return end
        seen[btn] = true
        if btn.IsShown and not btn:IsShown() then return end

        local action = GetButtonActionSlot(btn)
        if action and GetActionInfo then
            local ok, aType, aId = pcall(GetActionInfo, action)
            if ok and not IsSecretValue(aType) and not IsSecretValue(aId) then
                if aType == "spell" and type(aId) == "number" then
                    if bySpell[aId] then
                        matched[btn] = bySpell[aId]
                    else
                        local nm = GetSpellNameSafe(aId)
                        local e = MatchTextTokens(nm, entries)
                        if e then matched[btn] = e end
                    end
                elseif aType == "item" and type(aId) == "number" then
                    if byItem[aId] then
                        matched[btn] = byItem[aId]
                    elseif C_Item and C_Item.GetItemNameByID then
                        local okN, nm = pcall(C_Item.GetItemNameByID, aId)
                        if okN and not IsSecretValue(nm) then
                            local e = MatchTextTokens(nm, entries)
                            if e then matched[btn] = e end
                        end
                    end
                elseif aType == "macro" and aId then
                    checkMacro(btn, aId)
                end
            end
            return
        end

        if btn.GetAttribute then
            local okT, bType = pcall(btn.GetAttribute, btn, "type")
            if okT and not IsSecretValue(bType) then
                if bType == "spell" then
                    local okS, spRef = pcall(btn.GetAttribute, btn, "spell")
                    if okS and not IsSecretValue(spRef) then
                        if type(spRef) == "number" and bySpell[spRef] then
                            matched[btn] = bySpell[spRef]
                        elseif type(spRef) == "number" then
                            local e = MatchTextTokens(GetSpellNameSafe(spRef), entries)
                            if e then matched[btn] = e end
                        elseif type(spRef) == "string" then
                            local e = MatchTextTokens(spRef, entries)
                            if e then matched[btn] = e end
                        end
                    end
                elseif bType == "item" then
                    local okI, itRef = pcall(btn.GetAttribute, btn, "item")
                    if okI and not IsSecretValue(itRef) then
                        if type(itRef) == "number" and byItem[itRef] then
                            matched[btn] = byItem[itRef]
                        elseif type(itRef) == "string" then
                            local e = MatchTextTokens(itRef, entries)
                            if e then matched[btn] = e end
                        end
                    end
                elseif bType == "macro" then
                    local okM, mRef = pcall(btn.GetAttribute, btn, "macro")
                    if okM and not IsSecretValue(mRef) and mRef then
                        checkMacro(btn, mRef)
                    end
                end
            end
        end
    end

    local btns = GetKnownActionButtons(force)
    for i = 1, #btns do
        inspectButton(btns[i])
    end
    if targetMaxDps and type(targetMaxDps.Spells) == "table" then
        for spId, spBtns in pairs(targetMaxDps.Spells) do
            if type(spId) == "number" and type(spBtns) == "table" then
                local e = bySpell[spId] or MatchTextTokens(GetSpellNameSafe(spId), entries)
                if e then
                    for _, btn in pairs(spBtns) do
                        if type(btn) == "table" and (not btn.IsShown or btn:IsShown()) then
                            matched[btn] = e
                        end
                    end
                end
            end
        end
    end
    cachedWeaponButtonMap = matched
    weaponBtnCacheDirty = false
    return matched
end

UpdateMissingWeaponBuffGlows = function(forceRedraw)
    local cfg = EnsureDB()
    if (not cfg.enabled) or (not cfg.weaponBuffs) then
        ClearMissingWeaponBuffGlows()
        return
    end
    if (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
        or (UnitOnTaxi and UnitOnTaxi("player"))
        or (IsMounted and IsMounted())
        or (UnitInVehicle and UnitInVehicle("player"))
    then
        ClearMissingWeaponBuffGlows()
        return
    end

    local classFile = GetPlayerClassFile()
    local entries = classFile and CLASS_WEAPON_BUFFS[classFile]
    if not entries or #entries == 0 then
        ClearMissingWeaponBuffGlows()
        return
    end

    local now = GetTime()
    local mh = ReadWeaponImbueState(false)
    local needMH = false
    if not mh.equipped then
        weaponExpiryMH = 0
        needMH = false
    elseif mh.has ~= nil then
        weaponCacheReady = true
        weaponExpiryMH = mh.has and (now + (mh.remainSec or 0)) or 0
        needMH = (not mh.has) or ((mh.remainSec or 0) <= WEAPON_REMAIN_WARN_SEC)
    elseif weaponCacheReady then
        needMH = (weaponExpiryMH <= now + WEAPON_REMAIN_WARN_SEC)
    end

    local needOH = false
    if classFile == "ROGUE" then
        local oh = ReadWeaponImbueState(true)
        if not oh.equipped then
            weaponExpiryOH = 0
            needOH = false
        elseif oh.has ~= nil then
            weaponCacheReady = true
            weaponExpiryOH = oh.has and (now + (oh.remainSec or 0)) or 0
            needOH = (not oh.has) or ((oh.remainSec or 0) <= WEAPON_REMAIN_WARN_SEC)
        elseif weaponCacheReady then
            needOH = (weaponExpiryOH <= now + WEAPON_REMAIN_WARN_SEC)
        end
    end

    if (not needMH) and (not needOH) then
        ClearMissingWeaponBuffGlows()
        return
    end

    local matched = ScanWeaponBuffButtons(entries)
    local desiredButtons = {}
    for btn, entry in pairs(matched) do
        if not ButtonHasActiveMaxDpsGlow(btn) then
            desiredButtons[btn] = (entry.spells and entry.spells[1]) or true
        end
    end

    for btn in pairs(activeWeaponBuffButtons) do
        if not desiredButtons[btn] then
            HideOverlay(btn, WEAPON_BUFF_OVERLAY_ID)
            activeWeaponBuffButtons[btn] = nil
        end
    end

    if next(desiredButtons) == nil then return end
    local wr, wg, wb = GetSmartColor("weapon")
    local wpColor = { wr, wg, wb, GLOW_ALPHA }

    for btn, val in pairs(desiredButtons) do
        local sid = (type(val) == "number") and val or nil
        local ov = btn._gmdOverlays and btn._gmdOverlays[WEAPON_BUFF_OVERLAY_ID]
        if forceRedraw or activeWeaponBuffButtons[btn] ~= val or not (ov and ov:IsShown()) then
            ShowOverlay(btn, WEAPON_BUFF_OVERLAY_ID, "normal", nil, nil, sid, wpColor)
            activeWeaponBuffButtons[btn] = val
        end
    end
end

local function ShouldShowGlow()
    local cfg = EnsureDB()
    if not cfg.enemyTargetOnly then return true end
    if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
    if not (UnitExists and UnitExists("target")) then return false end
    if UnitIsDead and UnitIsDead("target") then return false end
    if UnitCanAttack then
        local ok, canAtk = pcall(UnitCanAttack, "player", "target")
        return ok and (canAtk and true or false) or false
    end
    return true
end

local function HookMaxDps()
    if hooked then return true end
    local md = FindMaxDps()
    if not md or type(md.Glow) ~= "function" or type(md.HideGlow) ~= "function" then
        return false
    end

    targetMaxDps   = md
    origGlow       = md.Glow
    origHideGlow   = md.HideGlow
    origDestroyAll = md.DestroyAllOverlays
    origGlowSpell  = md.GlowSpell

    if type(origGlowSpell) == "function" then
        md.GlowSpell = function(self, spellId, ...)
            local prev = currentNextSpellId
            currentNextSpellId = spellId
            local r1, r2, r3 = origGlowSpell(self, spellId, ...)
            currentNextSpellId = prev
            return r1, r2, r3
        end
    end

    md.Glow = function(self, button, id, texture, overlayType, color, alpha)
        local cfg = EnsureDB()
        if not cfg.enabled then
            HideOverlay(button, id)
            return origGlow(self, button, id, texture, overlayType, color, alpha)
        end
        if type(button) ~= "table" then return end
        if origHideGlow then
            pcall(origHideGlow, self, button, id)
        end
        if not ShouldShowGlow() then
            HideOverlay(button, id)
            return
        end
        if activeBuffButtons[button] then
            HideOverlay(button, BUFF_OVERLAY_ID)
            activeBuffButtons[button] = nil
        end
        if activeWeaponBuffButtons[button] then
            HideOverlay(button, WEAPON_BUFF_OVERLAY_ID)
            activeWeaponBuffButtons[button] = nil
        end
        local spellId = ResolveSpellId(button, id)
        ShowOverlay(button, id, overlayType, color, alpha, spellId)
    end

    md.HideGlow = function(self, button, id)
        HideOverlay(button, id)
        if origHideGlow then
            return origHideGlow(self, button, id)
        end
    end

    if type(origDestroyAll) == "function" then
        md.DestroyAllOverlays = function(self, ...)
            HideAllOverlays(false)
            local r1, r2, r3 = origDestroyAll(self, ...)
            if UpdateMissingBuffGlows then UpdateMissingBuffGlows() end
            return r1, r2, r3
        end
    end

    hooked = true
    return true
end

local function ApplyForceOutOfCombat(allowDisable)
    local cfg = EnsureDB()
    if not cfg.enabled then return end
    if not (targetMaxDps and targetMaxDps.db and targetMaxDps.db.global) then return end
    if targetMaxDps.db.global.enabled == false then return end

    if cfg.forceOutOfCombat then
        targetMaxDps.db.global.onCombatEnter = false
        if not targetMaxDps.rotationEnabled then
            if targetMaxDps.UpdateSpellsAndTalents then
                pcall(targetMaxDps.UpdateSpellsAndTalents, targetMaxDps)
            end
            if targetMaxDps.InitRotations then
                pcall(targetMaxDps.InitRotations, targetMaxDps, true)
            end
            if targetMaxDps.EnableRotation then
                pcall(targetMaxDps.EnableRotation, targetMaxDps)
            end
        end
        if not ShouldShowGlow() then
            HideAllOverlays(false)
        elseif targetMaxDps.rotationEnabled and targetMaxDps.InvokeNextSpell then
            pcall(targetMaxDps.InvokeNextSpell, targetMaxDps)
        end
    elseif allowDisable then
        targetMaxDps.db.global.onCombatEnter = true
        if not (UnitAffectingCombat and UnitAffectingCombat("player")) then
            if targetMaxDps.rotationEnabled and targetMaxDps.DisableRotation then
                pcall(targetMaxDps.DisableRotation, targetMaxDps)
            end
            HideAllOverlays(false)
        end
    end
end

local optionsPanel = nil
local blizzCategoryID = nil
local updatingOptionsUI = false

local function GetMaxDpsStatus()
    if hooked then return "hooked" end
    local exists = nil
    if C_AddOns and C_AddOns.DoesAddOnExist then
        local ok, res = pcall(C_AddOns.DoesAddOnExist, "MaxDps")
        if ok then exists = res end
    else
        local legacyGetAddOnInfo = rawget(_G, "GetAddOnInfo")
        if legacyGetAddOnInfo then
            local ok, name = pcall(legacyGetAddOnInfo, "MaxDps")
            if ok then exists = (name ~= nil) end
        end
    end
    if exists == false then return "missing" end

    local enableState = nil
    if C_AddOns and C_AddOns.GetAddOnEnableState then
        local player = UnitName and UnitName("player") or nil
        local ok, st = pcall(C_AddOns.GetAddOnEnableState, "MaxDps", player)
        if ok and type(st) == "number" then
            enableState = st
        else
            local ok2, st2 = pcall(C_AddOns.GetAddOnEnableState, player, "MaxDps")
            if ok2 and type(st2) == "number" then enableState = st2 end
        end
    else
        local legacyGetAddOnEnableState = rawget(_G, "GetAddOnEnableState")
        if legacyGetAddOnEnableState then
            local player = UnitName and UnitName("player") or nil
            local ok, st = pcall(legacyGetAddOnEnableState, player, "MaxDps")
            if ok and type(st) == "number" then enableState = st end
        end
    end
    if enableState == 0 then return "disabled" end

    local loaded = false
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        local ok, res = pcall(C_AddOns.IsAddOnLoaded, "MaxDps")
        if ok then loaded = (res == true) end
    else
        local legacyIsAddOnLoaded = rawget(_G, "IsAddOnLoaded")
        if legacyIsAddOnLoaded then
            local ok, res = pcall(legacyIsAddOnLoaded, "MaxDps")
            if ok then loaded = (res == true) end
        end
    end
    if exists == nil and not loaded then return "missing" end
    return "unloaded"
end

local PREVIEW_CYCLE = {
    { key = "default",  label = "Rotation" },
    { key = "proc",     label = "Proc" },
    { key = "cooldown", label = "Cooldown" },
    { key = "debuff",   label = "Debuff/DoT" },
    { key = "buff",     label = "Buff" },
    { key = "weapon",   label = "Weapon" },
    { key = "oor",      label = "Out of Range" },
}
local SMART_COLOR_DEFS = {
    { key = "default",  label = "Rotation" },
    { key = "proc",     label = "Proc" },
    { key = "cooldown", label = "Cooldown" },
    { key = "debuff",   label = "Debuff / DoT" },
    { key = "buff",     label = "Buff" },
    { key = "weapon",   label = "Weapon" },
    { key = "oor",      label = "Out of Range" },
}
local previewCycleIndex  = 1
local previewOverrideKey = nil
local barPreviewTimer    = nil
local barPreviewButtons  = {}

local function ClearBarPreview()
    if barPreviewTimer and barPreviewTimer.Cancel then
        pcall(barPreviewTimer.Cancel, barPreviewTimer)
    end
    barPreviewTimer = nil
    for i = 1, #barPreviewButtons do
        HideOverlay(barPreviewButtons[i], "_gmd_bar_preview")
    end
    barPreviewButtons = {}
end

local function CollectPreviewButtons(maxCount)
    local found, seen = {}, {}
    local function add(btn)
        if not btn or seen[btn] or type(btn) ~= "table" then return end
        if btn.IsShown and not btn:IsShown() then return end
        if btn.GetWidth and (btn:GetWidth() or 0) <= 0 then return end
        seen[btn] = true
        found[#found + 1] = btn
    end
    if targetMaxDps and type(targetMaxDps.Spells) == "table" then
        for _, btns in pairs(targetMaxDps.Spells) do
            if type(btns) == "table" then
                for _, btn in pairs(btns) do
                    add(btn)
                    if #found >= maxCount then return found end
                end
            end
        end
    end
    for i = 1, 12 do
        local btn = rawget(_G, "ActionButton" .. i)
        if btn then
            add(btn)
            if #found >= maxCount then return found end
        end
    end
    return found
end

local function TriggerBarPreview()
    ClearBarPreview()
    local cfg = EnsureDB()
    local btns = CollectPreviewButtons(5)
    if #btns == 0 then
        Print("No visible action buttons found to preview.")
        return
    end
    local g = targetMaxDps and targetMaxDps.db and targetMaxDps.db.global
    local dr, dg, db_ = GetSmartColor("default")
    local cr, cg, cb_ = GetSmartColor("cooldown")
    local mdNormal = (g and type(g.highlightColor) == "table") and { g.highlightColor.r or 1, g.highlightColor.g or 0.85, g.highlightColor.b or 0.2, GLOW_ALPHA } or { dr, dg, db_, GLOW_ALPHA }
    local mdCD     = (g and type(g.cooldownColor) == "table")  and { g.cooldownColor.r or 1, g.cooldownColor.g or 1, g.cooldownColor.b or 1, GLOW_ALPHA } or { cr, cg, cb_, GLOW_ALPHA }

    for i = 1, #btns do
        local btn = btns[i]
        local forceCol
        if cfg.colorMode == "smart" then
            local p = PREVIEW_CYCLE[((i - 1) % 5) + 1]
            local r, gg, b = GetSmartColor(p.key)
            forceCol = { r, gg, b, GLOW_ALPHA }
        else
            forceCol = (i == 3) and mdCD or mdNormal
        end
        ShowOverlay(btn, "_gmd_bar_preview", (i == 3) and "cooldown" or "normal", nil, nil, nil, forceCol)
        barPreviewButtons[#barPreviewButtons + 1] = btn
    end
    Print("Previewing |cff38D975" .. cfg.style .. "|r on " .. #btns .. " bar button(s) for 5s.")
    barPreviewTimer = C_Timer.NewTimer(5, ClearBarPreview)
end

local function RefreshEmbeddedPreview()
    if not optionsPanel or not optionsPanel.previewBtn then return end
    local btn = optionsPanel.previewBtn
    if not optionsPanel:IsShown() then
        HideOverlay(btn, "_gmd_panel_preview")
        return
    end
    local cfg = EnsureDB()
    local tex = btn.iconTex
    if tex then
        local actTex = (GetActionTexture and GetActionTexture(1)) or nil
        tex:SetTexture(actTex or "Interface\\Icons\\Spell_Shadow_ShadowBolt")
    end
    local forceCol
    local capText
    local previewKey = nil
    if previewOverrideKey and DEFAULT_SMART_COLORS[previewOverrideKey] then
        previewKey = previewOverrideKey
        local r, g, b = GetSmartColor(previewOverrideKey)
        local lbl = previewOverrideKey
        for i = 1, #SMART_COLOR_DEFS do
            if SMART_COLOR_DEFS[i].key == previewOverrideKey then
                lbl = SMART_COLOR_DEFS[i].label
                break
            end
        end
        forceCol = { r, g, b, GLOW_ALPHA }
        capText = "Live Preview\n|cff94A3B8(" .. lbl .. " - click)|r"
    elseif cfg.colorMode == "smart" then
        local p = PREVIEW_CYCLE[previewCycleIndex] or PREVIEW_CYCLE[1]
        previewKey = p.key
        local r, g, b = GetSmartColor(p.key)
        forceCol = { r, g, b, GLOW_ALPHA }
        capText = "Live Preview\n|cff94A3B8(" .. p.label .. " - click)|r"
    else
        local g = targetMaxDps and targetMaxDps.db and targetMaxDps.db.global
        if g and type(g.highlightColor) == "table" then
            forceCol = { g.highlightColor.r or 1, g.highlightColor.g or 0.85, g.highlightColor.b or 0.2, GLOW_ALPHA }
        else
            local dr, dg, db_ = GetSmartColor("default")
            forceCol = { dr, dg, db_, GLOW_ALPHA }
        end
        capText = "Live Preview\n|cff94A3B8(MaxDps Color)|r"
    end
    if optionsPanel.previewHint then
        optionsPanel.previewHint:SetText(capText)
    end
    if cfg.enabled then
        ShowOverlay(btn, "_gmd_panel_preview", "normal", nil, nil, nil, forceCol)
        local ov = btn._gmdOverlays and btn._gmdOverlays["_gmd_panel_preview"]
        local info = ov and activeMap[ov]
        if ov and info and ApplyOutOfRangeVisual then
            ApplyOutOfRangeVisual(ov, info.layer, previewKey == "oor", info.r, info.g, info.b, info.a)
        end
    else
        HideOverlay(btn, "_gmd_panel_preview")
    end
end

local function OpenSmartColorPicker(colorKey)
    if not ColorPickerFrame or not DEFAULT_SMART_COLORS[colorKey] then return end
    EnsureDB()
    local prevR, prevG, prevB = GetSmartColor(colorKey)
    previewOverrideKey = colorKey
    RefreshEmbeddedPreview()

    local function applyColor(r, g, b)
        SetSmartColor(colorKey, r, g, b)
        RefreshActiveOverlays()
        if optionsPanel and optionsPanel:IsShown() then
            if optionsPanel.colorSwatches and optionsPanel.colorSwatches[colorKey] and optionsPanel.colorSwatches[colorKey].swatch then
                optionsPanel.colorSwatches[colorKey].swatch:SetColorTexture(GetSmartColor(colorKey))
            end
            RefreshEmbeddedPreview()
        end
    end

    if ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow({
            r          = prevR,
            g          = prevG,
            b          = prevB,
            opacity    = 1.0,
            hasOpacity = false,
            swatchFunc = function()
                local r, g, b = ColorPickerFrame:GetColorRGB()
                applyColor(r, g, b)
            end,
            cancelFunc = function()
                applyColor(prevR, prevG, prevB)
            end,
        })
    else
        local setColorRGB = rawget(ColorPickerFrame, "SetColorRGB")
        if setColorRGB then
            setColorRGB(ColorPickerFrame, prevR, prevG, prevB)
        end
        ColorPickerFrame.hasOpacity = false
        ColorPickerFrame.previousValues = { prevR, prevG, prevB }
        ColorPickerFrame.func = function()
            local r, g, b = ColorPickerFrame:GetColorRGB()
            applyColor(r, g, b)
        end
        ColorPickerFrame.opacityFunc = nil
        ColorPickerFrame.cancelFunc = function(restore)
            local rr = restore and restore[1] or prevR
            local rg = restore and restore[2] or prevG
            local rb = restore and restore[3] or prevB
            applyColor(rr, rg, rb)
        end
        ColorPickerFrame:Hide()
        ColorPickerFrame:Show()
    end
end

local function RefreshOptionsPanel()
    if not optionsPanel then return end
    local cfg = EnsureDB()
    updatingOptionsUI = true

    if optionsPanel.hookStatus then
        local st = GetMaxDpsStatus()
        local label = "|cffF56565MaxDps not loaded|r"
        if st == "hooked" then
            label = "|cff38D975Hooked to MaxDps|r"
        elseif st == "missing" then
            label = "|cffF56565MaxDps not installed|r"
        elseif st == "disabled" then
            label = "|cffF56565MaxDps disabled|r"
        end
        optionsPanel.hookStatus:SetText("Status: " .. label)
    end

    if optionsPanel.enableCB then
        optionsPanel.enableCB:SetChecked(cfg.enabled and true or false)
    end
    if optionsPanel.startAnimCB then
        optionsPanel.startAnimCB:SetChecked(cfg.startAnim and true or false)
    end
    if optionsPanel.enemyTargetCB then
        optionsPanel.enemyTargetCB:SetChecked(cfg.enemyTargetOnly and true or false)
    end
    if optionsPanel.shimmerOverlayCB then
        optionsPanel.shimmerOverlayCB:SetChecked(cfg.shimmerOverlay and true or false)
    end
    if optionsPanel.missingBuffsCB then
        optionsPanel.missingBuffsCB:SetChecked(cfg.missingBuffs and true or false)
    end
    if optionsPanel.weaponBuffsCB then
        optionsPanel.weaponBuffsCB:SetChecked(cfg.weaponBuffs and true or false)
    end
    if optionsPanel.rangeCB then
        optionsPanel.rangeCB:SetChecked(cfg.rangeIndicator and true or false)
    end
    if optionsPanel.forceOutOfCombatCB then
        optionsPanel.forceOutOfCombatCB:SetChecked(cfg.forceOutOfCombat and true or false)
    end

    if optionsPanel.styleButtons then
        for id, btn in pairs(optionsPanel.styleButtons) do
            if id == cfg.style then
                btn:SetBackdropColor(0.24, 0.19, 0.08, 0.96)
                btn:SetBackdropBorderColor(0.95, 0.78, 0.28, 1.0)
                if btn.lbl then btn.lbl:SetTextColor(1.0, 0.88, 0.35) end
            else
                btn:SetBackdropColor(0.08, 0.10, 0.15, 0.92)
                btn:SetBackdropBorderColor(0.28, 0.33, 0.42, 0.85)
                if btn.lbl then btn.lbl:SetTextColor(0.82, 0.86, 0.92) end
            end
        end
    end

    if optionsPanel.colorButtons then
        for id, btn in pairs(optionsPanel.colorButtons) do
            if id == cfg.colorMode then
                btn:SetBackdropColor(0.24, 0.19, 0.08, 0.96)
                btn:SetBackdropBorderColor(0.95, 0.78, 0.28, 1.0)
                if btn.lbl then btn.lbl:SetTextColor(1.0, 0.88, 0.35) end
            else
                btn:SetBackdropColor(0.08, 0.10, 0.15, 0.92)
                btn:SetBackdropBorderColor(0.28, 0.33, 0.42, 0.85)
                if btn.lbl then btn.lbl:SetTextColor(0.82, 0.86, 0.92) end
            end
        end
    end

    if optionsPanel.colorSwatches then
        for key, btn in pairs(optionsPanel.colorSwatches) do
            if btn.swatch then
                btn.swatch:SetColorTexture(GetSmartColor(key))
            end
        end
    end

    if optionsPanel.scaleSlider then
        optionsPanel.scaleSlider:SetValue(cfg.scale)
    end
    if optionsPanel.scaleVal then
        optionsPanel.scaleVal:SetText(string.format("%.2fx", cfg.scale))
    end

    updatingOptionsUI = false
    RefreshEmbeddedPreview()
end

local function CreateOptionToggleBtn(parent, width, height, labelText, onClick)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width, height)
    b:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    b:SetBackdropColor(0.08, 0.10, 0.15, 0.92)
    b:SetBackdropBorderColor(0.28, 0.33, 0.42, 0.85)

    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 1, -1)
    hl:SetPoint("BOTTOMRIGHT", -1, 1)
    hl:SetColorTexture(0.95, 0.78, 0.28, 0.16)

    local lbl = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("CENTER")
    lbl:SetText(labelText)
    b.lbl = lbl

    b:SetScript("OnClick", onClick)
    return b
end

local function OpenOptionsPanel()
    if _G.Settings and _G.Settings.OpenToCategory and blizzCategoryID then
        pcall(_G.Settings.OpenToCategory, blizzCategoryID)
    else
        local openLegacy = rawget(_G, "InterfaceOptionsFrame_OpenToCategory")
        if openLegacy and optionsPanel then
            pcall(openLegacy, optionsPanel)
            pcall(openLegacy, optionsPanel)
        end
    end
end

local function RegisterOptionsPanel()
    if optionsPanel then return end

    local panel = CreateFrame("Frame", "GlowingMaxDpsOptionsPanel")
    panel.name = "Glowing MaxDps"

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("|cffE5B842Glowing MaxDps|r  |cff94A3B8v1.1.1|r")

    local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    sub:SetWidth(560)
    sub:SetJustifyH("LEFT")
    sub:SetText("|cffA0AEC01:1 Glowing Bars-style GPU animations for MaxDps action bar highlights.|r")

    local statusFS = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    statusFS:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -6)
    panel.hookStatus = statusFS

    local div = panel:CreateTexture(nil, "ARTWORK")
    div:SetHeight(1)
    div:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -80)
    div:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -80)
    div:SetColorTexture(0.90, 0.72, 0.26, 0.55)

    -- Enable checkbox
    local cb = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    cb:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -96)
    local cbLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    cbLbl:SetPoint("LEFT", cb, "RIGHT", 6, 0)
    cbLbl:SetText("Enable Glowing MaxDps")
    local cbHit = CreateFrame("Button", nil, panel)
    cbHit:SetPoint("LEFT", cb, "RIGHT", 0, 0)
    cbHit:SetSize(180, 26)
    cbHit:SetScript("OnClick", function() cb:Click() end)
    cb:SetScript("OnClick", function(self)
        local cfg = EnsureDB()
        cfg.enabled = self:GetChecked() and true or false
        if cfg.enabled then
            if targetMaxDps and targetMaxDps.DestroyAllOverlays then
                pcall(targetMaxDps.DestroyAllOverlays, targetMaxDps)
            end
            ApplyForceOutOfCombat(false)
        else
            HideAllOverlays(true)
        end
        RefreshOptionsPanel()
    end)
    panel.enableCB = cb

    -- Out-of-Range Indicator checkbox (second column, row 1 - clean 2x3 grid)
    local rangeCB = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    rangeCB:SetSize(26, 26)
    rangeCB:SetPoint("TOPLEFT", panel, "TOPLEFT", 280, -96)
    local rangeLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    rangeLbl:SetPoint("LEFT", rangeCB, "RIGHT", 6, 0)
    rangeLbl:SetText("Out-of-Range Indicator")
    local rangeHit = CreateFrame("Button", nil, panel)
    rangeHit:SetPoint("LEFT", rangeCB, "RIGHT", 0, 0)
    rangeHit:SetSize(200, 26)
    rangeHit:SetScript("OnClick", function() rangeCB:Click() end)
    rangeCB:SetScript("OnClick", function(self)
        local cfg = EnsureDB()
        cfg.rangeIndicator = self:GetChecked() and true or false
        if UpdateOutOfRangeStates then
            UpdateOutOfRangeStates()
        end
        RefreshOptionsPanel()
    end)
    panel.rangeCB = rangeCB

    -- Start flash checkbox
    local flashCB = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    flashCB:SetSize(26, 26)
    flashCB:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -124)
    local flashLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    flashLbl:SetPoint("LEFT", flashCB, "RIGHT", 6, 0)
    flashLbl:SetText("Play Start Flash (Circling)")
    local flashHit = CreateFrame("Button", nil, panel)
    flashHit:SetPoint("LEFT", flashCB, "RIGHT", 0, 0)
    flashHit:SetSize(200, 26)
    flashHit:SetScript("OnClick", function() flashCB:Click() end)
    flashCB:SetScript("OnClick", function(self)
        local cfg = EnsureDB()
        cfg.startAnim = self:GetChecked() and true or false
        RefreshActiveOverlays()
        RefreshOptionsPanel()
    end)
    panel.startAnimCB = flashCB

    -- Mixable Shimmer Sweep Overlay checkbox (second column beside Start Flash)
    local shimCB = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    shimCB:SetSize(26, 26)
    shimCB:SetPoint("TOPLEFT", panel, "TOPLEFT", 280, -124)
    local shimLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    shimLbl:SetPoint("LEFT", shimCB, "RIGHT", 6, 0)
    shimLbl:SetText("Mix Shimmer Sweep Overlay")
    local shimHit = CreateFrame("Button", nil, panel)
    shimHit:SetPoint("LEFT", shimCB, "RIGHT", 0, 0)
    shimHit:SetSize(210, 26)
    shimHit:SetScript("OnClick", function() shimCB:Click() end)
    shimCB:SetScript("OnClick", function(self)
        local cfg = EnsureDB()
        cfg.shimmerOverlay = self:GetChecked() and true or false
        RefreshActiveOverlays()
        RefreshOptionsPanel()
    end)
    panel.shimmerOverlayCB = shimCB

    -- Missing self-buff reminders checkbox (second column beside Enemy Target filter)
    local buffCB = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    buffCB:SetSize(26, 26)
    buffCB:SetPoint("TOPLEFT", panel, "TOPLEFT", 280, -152)
    local buffLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    buffLbl:SetPoint("LEFT", buffCB, "RIGHT", 6, 0)
    buffLbl:SetText("Missing Self-Buff Reminders")
    local buffHit = CreateFrame("Button", nil, panel)
    buffHit:SetPoint("LEFT", buffCB, "RIGHT", 0, 0)
    buffHit:SetSize(210, 26)
    buffHit:SetScript("OnClick", function() buffCB:Click() end)
    buffCB:SetScript("OnClick", function(self)
        local cfg = EnsureDB()
        cfg.missingBuffs = self:GetChecked() and true or false
        if UpdateMissingBuffGlows then
            UpdateMissingBuffGlows()
        end
        RefreshOptionsPanel()
    end)
    panel.missingBuffsCB = buffCB

    -- Enemy target filter checkbox
    local tgtCB = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    tgtCB:SetSize(26, 26)
    tgtCB:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -152)
    local tgtLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    tgtLbl:SetPoint("LEFT", tgtCB, "RIGHT", 6, 0)
    tgtLbl:SetText("Only Show With Enemy Target")
    local tgtHit = CreateFrame("Button", nil, panel)
    tgtHit:SetPoint("LEFT", tgtCB, "RIGHT", 0, 0)
    tgtHit:SetSize(210, 26)
    tgtHit:SetScript("OnClick", function() tgtCB:Click() end)
    tgtCB:SetScript("OnClick", function(self)
        local cfg = EnsureDB()
        cfg.enemyTargetOnly = self:GetChecked() and true or false
        if not ShouldShowGlow() then
            HideAllOverlays()
        elseif targetMaxDps and targetMaxDps.rotationEnabled and targetMaxDps.InvokeNextSpell then
            pcall(targetMaxDps.InvokeNextSpell, targetMaxDps)
        end
        RefreshOptionsPanel()
    end)
    panel.enemyTargetCB = tgtCB

    -- Missing weapon buff reminders checkbox (row 4)
    local wpCB = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    wpCB:SetSize(26, 26)
    wpCB:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -180)
    local wpLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    wpLbl:SetPoint("LEFT", wpCB, "RIGHT", 6, 0)
    wpLbl:SetText("Missing Weapon Buff Reminders")
    local wpHit = CreateFrame("Button", nil, panel)
    wpHit:SetPoint("LEFT", wpCB, "RIGHT", 0, 0)
    wpHit:SetSize(210, 26)
    wpHit:SetScript("OnClick", function() wpCB:Click() end)
    wpCB:SetScript("OnClick", function(self)
        local cfg = EnsureDB()
        cfg.weaponBuffs = self:GetChecked() and true or false
        if UpdateMissingWeaponBuffGlows then
            UpdateMissingWeaponBuffGlows()
        end
        RefreshOptionsPanel()
    end)
    panel.weaponBuffsCB = wpCB

    -- Auto-Enable MaxDps Out of Combat checkbox (column 2, row 4)
    local oocCB = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    oocCB:SetSize(26, 26)
    oocCB:SetPoint("TOPLEFT", panel, "TOPLEFT", 280, -180)
    local oocLbl = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    oocLbl:SetPoint("LEFT", oocCB, "RIGHT", 6, 0)
    oocLbl:SetText("Auto-Enable MaxDps Out of Combat")
    local oocHit = CreateFrame("Button", nil, panel)
    oocHit:SetPoint("LEFT", oocCB, "RIGHT", 0, 0)
    oocHit:SetSize(230, 26)
    oocHit:SetScript("OnClick", function() oocCB:Click() end)
    oocCB:SetScript("OnClick", function(self)
        local cfg = EnsureDB()
        cfg.forceOutOfCombat = self:GetChecked() and true or false
        ApplyForceOutOfCombat(true)
        RefreshOptionsPanel()
    end)
    panel.forceOutOfCombatCB = oocCB

    -- Glow Style section (2 rows of 5)
    local styleLbl = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    styleLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -226)
    styleLbl:SetText("|cffE5B842Glow Style|r")

    local styleDefs = {
        { id = "circling",  label = "Circling" },
        { id = "clean",     label = "Clean" },
        { id = "breathing", label = "Breathing" },
        { id = "classic",   label = "Classic" },
        { id = "brackets",  label = "Brackets" },
        { id = "pixel",     label = "Pixel" },
        { id = "ring",      label = "Ring" },
        { id = "solid",     label = "Solid" },
        { id = "starburst", label = "Starburst" },
        { id = "shimmer",   label = "Shimmer" },
    }
    panel.styleButtons = {}
    for i, def in ipairs(styleDefs) do
        local col = (i - 1) % 5
        local row = math.floor((i - 1) / 5)
        local b = CreateOptionToggleBtn(panel, 104, 24, def.label, function()
            local cfg = EnsureDB()
            cfg.style = def.id
            RefreshActiveOverlays()
            RefreshOptionsPanel()
        end)
        b:SetPoint("TOPLEFT", panel, "TOPLEFT", 16 + col * 112, -250 - row * 30)
        panel.styleButtons[def.id] = b
    end

    -- Color Mode section
    local colorLbl = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    colorLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -328)
    colorLbl:SetText("|cffE5B842Color Mode|r")

    local colorDefs = {
        { id = "maxdps", label = "MaxDps Colors" },
        { id = "smart",  label = "Smart (Glowing Bars)" },
    }
    panel.colorButtons = {}
    for i, def in ipairs(colorDefs) do
        local b = CreateOptionToggleBtn(panel, 180, 26, def.label, function()
            local cfg = EnsureDB()
            cfg.colorMode = def.id
            previewOverrideKey = nil
            RefreshActiveOverlays()
            RefreshOptionsPanel()
        end)
        b:SetPoint("TOPLEFT", panel, "TOPLEFT", 16 + (i - 1) * 190, -352)
        panel.colorButtons[def.id] = b
    end

    local resetColorsBtn = CreateOptionToggleBtn(panel, 120, 26, "Reset Colors", function()
        EnsureDB()
        ResetSmartColors()
        previewOverrideKey = nil
        RefreshActiveOverlays()
        RefreshOptionsPanel()
        Print("Smart colors reset to defaults.")
    end)
    resetColorsBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 396, -352)

    -- Clickable Smart & Out-of-Range color swatches (2 rows: 4 + 3)
    panel.colorSwatches = {}
    for i, def in ipairs(SMART_COLOR_DEFS) do
        local col = (i - 1) % 4
        local row = math.floor((i - 1) / 4)
        local sb = CreateFrame("Button", nil, panel, "BackdropTemplate")
        sb:SetSize(134, 22)
        sb:SetPoint("TOPLEFT", panel, "TOPLEFT", 16 + col * 140, -386 - row * 28)
        sb:SetBackdrop({
            bgFile   = WHITE_TEX,
            edgeFile = WHITE_TEX,
            edgeSize = 1,
        })
        sb:SetBackdropColor(0.08, 0.10, 0.15, 0.92)
        sb:SetBackdropBorderColor(0.28, 0.33, 0.42, 0.85)

        local hl = sb:CreateTexture(nil, "HIGHLIGHT")
        hl:SetPoint("TOPLEFT", 1, -1)
        hl:SetPoint("BOTTOMRIGHT", -1, 1)
        hl:SetColorTexture(0.95, 0.78, 0.28, 0.14)

        local border = sb:CreateTexture(nil, "ARTWORK")
        border:SetSize(16, 16)
        border:SetPoint("LEFT", sb, "LEFT", 4, 0)
        border:SetColorTexture(0.0, 0.0, 0.0, 0.95)

        local sw = sb:CreateTexture(nil, "OVERLAY")
        sw:SetSize(14, 14)
        sw:SetPoint("CENTER", border, "CENTER", 0, 0)
        sw:SetColorTexture(GetSmartColor(def.key))
        sb.swatch = sw

        local slbl = sb:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        slbl:SetPoint("LEFT", border, "RIGHT", 6, 0)
        slbl:SetText(def.label)

        local key = def.key
        sb:SetScript("OnClick", function()
            OpenSmartColorPicker(key)
        end)
        panel.colorSwatches[key] = sb
    end

    -- Glow Scale slider (template-free BackdropTemplate Slider)
    local scaleLbl = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    scaleLbl:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -450)
    scaleLbl:SetText("|cffE5B842Glow Scale|r")

    local sl = CreateFrame("Slider", nil, panel, "BackdropTemplate")
    sl:SetSize(280, 14)
    sl:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -474)
    sl:SetOrientation("HORIZONTAL")
    sl:SetMinMaxValues(0.80, 2.00)
    sl:SetValueStep(0.05)
    if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
    sl:SetBackdrop({
        bgFile   = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Buttons\\WHITE8x8",
        edgeSize = 1,
    })
    sl:SetBackdropColor(0.07, 0.09, 0.14, 0.95)
    sl:SetBackdropBorderColor(0.32, 0.38, 0.48, 0.85)
    local thumb = sl:CreateTexture(nil, "ARTWORK")
    thumb:SetSize(12, 18)
    thumb:SetColorTexture(0.95, 0.78, 0.28, 0.95)
    sl:SetThumbTexture(thumb)

    local scaleVal = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    scaleVal:SetPoint("LEFT", sl, "RIGHT", 12, 0)
    panel.scaleSlider = sl
    panel.scaleVal = scaleVal

    local minLbl = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    minLbl:SetPoint("TOPLEFT", sl, "BOTTOMLEFT", 0, -4)
    minLbl:SetText("0.80x")

    local maxLbl = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    maxLbl:SetPoint("TOPRIGHT", sl, "BOTTOMRIGHT", 0, -4)
    maxLbl:SetText("2.00x")

    sl:SetScript("OnValueChanged", function(_, value)
        local rounded = math.floor(value * 20 + 0.5) / 20
        if rounded < 0.80 then rounded = 0.80 end
        if rounded > 2.00 then rounded = 2.00 end
        if scaleVal then scaleVal:SetText(string.format("%.2fx", rounded)) end
        if updatingOptionsUI then return end
        local cfg = EnsureDB()
        cfg.scale = rounded
        RefreshActiveOverlays()
        RefreshEmbeddedPreview()
    end)

    -- Live Embedded Preview box (to the right of Glow Scale slider)
    local pBtn = CreateFrame("Button", nil, panel, "BackdropTemplate")
    pBtn:SetSize(44, 44)
    pBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 390, -452)
    pBtn:SetBackdrop({
        bgFile   = WHITE_TEX,
        edgeFile = WHITE_TEX,
        edgeSize = 1,
    })
    pBtn:SetBackdropColor(0.05, 0.06, 0.09, 1)
    pBtn:SetBackdropBorderColor(0.32, 0.38, 0.48, 0.9)
    local pIcon = pBtn:CreateTexture(nil, "ARTWORK")
    pIcon:SetPoint("TOPLEFT", pBtn, "TOPLEFT", 2, -2)
    pIcon:SetPoint("BOTTOMRIGHT", pBtn, "BOTTOMRIGHT", -2, 2)
    pIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    pIcon:SetTexture((GetActionTexture and GetActionTexture(1)) or "Interface\\Icons\\Spell_Shadow_ShadowBolt")
    pBtn.iconTex = pIcon
    pBtn:SetScript("OnClick", function()
        local cfg = EnsureDB()
        previewOverrideKey = nil
        if cfg.colorMode == "smart" then
            previewCycleIndex = (previewCycleIndex % #PREVIEW_CYCLE) + 1
        end
        HideOverlay(pBtn, "_gmd_panel_preview")
        RefreshEmbeddedPreview()
    end)
    panel.previewBtn = pBtn

    local pHint = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    pHint:SetPoint("LEFT", pBtn, "RIGHT", 16, 0)
    pHint:SetJustifyH("LEFT")
    pHint:SetText("Live Preview")
    panel.previewHint = pHint

    -- Reset button
    local resetBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    resetBtn:SetSize(160, 24)
    resetBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -526)
    resetBtn:SetText("Reset to Defaults")
    resetBtn:SetScript("OnClick", function()
        local cfg = EnsureDB()
        cfg.enabled         = DEFAULTS.enabled
        cfg.style           = DEFAULTS.style
        cfg.scale           = DEFAULTS.scale
        cfg.colorMode       = DEFAULTS.colorMode
        cfg.startAnim       = DEFAULTS.startAnim
        cfg.enemyTargetOnly = DEFAULTS.enemyTargetOnly
        cfg.shimmerOverlay  = DEFAULTS.shimmerOverlay
        cfg.missingBuffs    = DEFAULTS.missingBuffs
        cfg.weaponBuffs     = DEFAULTS.weaponBuffs
        cfg.rangeIndicator   = DEFAULTS.rangeIndicator
        cfg.forceOutOfCombat = DEFAULTS.forceOutOfCombat
        ResetSmartColors()
        previewOverrideKey = nil
        ApplyForceOutOfCombat(true)
        if targetMaxDps and targetMaxDps.DestroyAllOverlays then
            pcall(targetMaxDps.DestroyAllOverlays, targetMaxDps)
        end
        RefreshActiveOverlays()
        RefreshOptionsPanel()
        Print("Settings reset to defaults.")
    end)

    local previewBarsBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    previewBarsBtn:SetSize(160, 24)
    previewBarsBtn:SetPoint("LEFT", resetBtn, "RIGHT", 12, 0)
    previewBarsBtn:SetText("Preview on Bars (5s)")
    previewBarsBtn:SetScript("OnClick", TriggerBarPreview)

    panel:SetScript("OnShow", RefreshOptionsPanel)
    panel:SetScript("OnHide", function()
        previewOverrideKey = nil
        if panel.previewBtn then
            HideOverlay(panel.previewBtn, "_gmd_panel_preview")
        end
    end)
    optionsPanel = panel

    if _G.Settings and _G.Settings.RegisterCanvasLayoutCategory and _G.Settings.RegisterAddOnCategory then
        local category = _G.Settings.RegisterCanvasLayoutCategory(panel, "Glowing MaxDps")
        category.ID = "GlowingMaxDps"
        _G.Settings.RegisterAddOnCategory(category)
        blizzCategoryID = category:GetID()
    else
        local addLegacy = rawget(_G, "InterfaceOptions_AddCategory")
        if addLegacy then
            addLegacy(panel)
        end
    end
end

local function HandleSlash(msg)
    local cfg = EnsureDB()
    local input = strtrim and strtrim(msg or "") or tostring(msg or "")
    local cmd, arg = string.match(string.lower(input), "^(%S*)%s*(.*)$")

    if cmd == "on" then
        cfg.enabled = true
        if targetMaxDps and targetMaxDps.DestroyAllOverlays then
            pcall(targetMaxDps.DestroyAllOverlays, targetMaxDps)
        end
        ApplyForceOutOfCombat(false)
        RefreshOptionsPanel()
        Print("Enabled (style: |cff38D975" .. cfg.style .. "|r, color: |cff38D975" .. cfg.colorMode .. "|r, scale: |cff38D975" .. string.format("%.2f", cfg.scale) .. "|r).")
    elseif cmd == "off" then
        cfg.enabled = false
        HideAllOverlays(true)
        RefreshOptionsPanel()
        Print("Disabled — reverted to default MaxDps glows.")
    elseif cmd == "style" then
        if VALID_STYLES[arg] then
            cfg.style = arg
            RefreshActiveOverlays()
            RefreshOptionsPanel()
            Print("Style set to: |cff38D975" .. arg .. "|r")
        else
            Print("Valid styles: circling, clean, breathing, classic, brackets, pixel, ring, solid, starburst, shimmer (current: " .. cfg.style .. ")")
        end
    elseif cmd == "color" then
        if VALID_COLOR_MODES[arg] then
            cfg.colorMode = arg
            RefreshActiveOverlays()
            RefreshOptionsPanel()
            Print("Color mode set to: |cff38D975" .. arg .. "|r")
        else
            Print("Valid color modes: maxdps, smart (current: " .. cfg.colorMode .. ")")
        end
    elseif cmd == "scale" then
        local num = tonumber(arg)
        if num and num >= 0.8 and num <= 2.0 then
            cfg.scale = num
            RefreshActiveOverlays()
            RefreshOptionsPanel()
            Print("Scale set to: |cff38D975" .. string.format("%.2f", num) .. "|r")
        else
            Print("Usage: /gmd scale <0.8-2.0> (current: " .. string.format("%.2f", cfg.scale) .. ")")
        end
    elseif cmd == "flash" then
        if arg == "on" then
            cfg.startAnim = true
            RefreshOptionsPanel()
            Print("Start flash: |cff38D975ON|r")
        elseif arg == "off" then
            cfg.startAnim = false
            RefreshOptionsPanel()
            Print("Start flash: |cffF56565OFF|r")
        else
            Print("Usage: /gmd flash on|off (current: " .. (cfg.startAnim and "on" or "off") .. ")")
        end
    elseif cmd == "target" then
        if arg == "on" then
            cfg.enemyTargetOnly = true
            if not ShouldShowGlow() then HideAllOverlays() end
            RefreshOptionsPanel()
            Print("Only show with enemy target: |cff38D975ON|r")
        elseif arg == "off" then
            cfg.enemyTargetOnly = false
            if targetMaxDps and targetMaxDps.rotationEnabled and targetMaxDps.InvokeNextSpell then
                pcall(targetMaxDps.InvokeNextSpell, targetMaxDps)
            end
            RefreshOptionsPanel()
            Print("Only show with enemy target: |cffF56565OFF|r")
        else
            Print("Usage: /gmd target on|off (current: " .. (cfg.enemyTargetOnly and "on" or "off") .. ")")
        end
    elseif cmd == "shimmer" then
        if arg == "on" then
            cfg.shimmerOverlay = true
            RefreshActiveOverlays()
            RefreshOptionsPanel()
            Print("Mix Shimmer Sweep Overlay: |cff38D975ON|r")
        elseif arg == "off" then
            cfg.shimmerOverlay = false
            RefreshActiveOverlays()
            RefreshOptionsPanel()
            Print("Mix Shimmer Sweep Overlay: |cffF56565OFF|r")
        else
            Print("Usage: /gmd shimmer on|off (current: " .. (cfg.shimmerOverlay and "on" or "off") .. ")")
        end
    elseif cmd == "buffs" then
        if arg == "on" then
            cfg.missingBuffs = true
            UpdateMissingBuffGlows()
            RefreshOptionsPanel()
            Print("Missing self-buff reminders: |cff38D975ON|r")
        elseif arg == "off" then
            cfg.missingBuffs = false
            ClearMissingBuffGlows()
            RefreshOptionsPanel()
            Print("Missing self-buff reminders: |cffF56565OFF|r")
        else
            Print("Usage: /gmd buffs on|off (current: " .. (cfg.missingBuffs and "on" or "off") .. ")")
        end
    elseif cmd == "weapon" then
        if arg == "on" then
            cfg.weaponBuffs = true
            UpdateMissingWeaponBuffGlows()
            RefreshOptionsPanel()
            Print("Missing weapon buff reminders: |cff38D975ON|r")
        elseif arg == "off" then
            cfg.weaponBuffs = false
            ClearMissingWeaponBuffGlows()
            RefreshOptionsPanel()
            Print("Missing weapon buff reminders: |cffF56565OFF|r")
        else
            Print("Usage: /gmd weapon on|off (current: " .. (cfg.weaponBuffs and "on" or "off") .. ")")
        end
    elseif cmd == "buffsdebug" then
        local classFile = GetPlayerClassFile()
        local inCombat = (UnitAffectingCombat and UnitAffectingCombat("player")) or false
        local auras, hasHidden = ScanPlayerAurasSafe()
        local btnMap = ScanBuffButtons(true)
        local auraCnt = (auras and auras.count) or 0
        Print(string.format("BuffsDebug: class=%s inCombat=%s hasHidden=%s readableAuras=%d cacheReady=%s", tostring(classFile), tostring(inCombat), tostring(hasHidden), auraCnt, tostring(buffCacheReady)))
        local now = GetTime()
        local groups = classFile and CLASS_BUFF_GROUPS[classFile] or {}
        for g = 1, #groups do
            local grp = groups[g]
            local names, btnTotal = {}, 0
            for i = 1, #grp.ids do
                local nm = GetSpellNameSafe(grp.ids[i]) or tostring(grp.ids[i])
                local key = NormalizeSpellName(nm)
                local bc = (key and btnMap[key] and #btnMap[key]) or 0
                btnTotal = btnTotal + bc
                names[#names + 1] = nm .. "(" .. bc .. ")"
            end
            local isUp = auras and IsGroupBuffActive(grp, auras) or false
            local cExp = buffExpiryByGroup[g] or 0
            local cRem = (cExp == math.huge) and "perm" or (cExp > now and string.format("%.0fs", cExp - now) or "0s")
            local stTxt = (isUp or cExp > now) and "|cff38D975UP|r" or "|cffF56565MISSING|r"
            Print(string.format("  Group %d [%s]: %s | totalBtns=%d cache=%s", g, stTxt, table.concat(names, ", "), btnTotal, cRem))
        end
        local wEntries = classFile and CLASS_WEAPON_BUFFS[classFile] or {}
        if #wEntries > 0 then
            local mh = ReadWeaponImbueState(false)
            local wMatch = ScanWeaponBuffButtons(wEntries, true)
            local wCnt = 0
            for _ in pairs(wMatch) do wCnt = wCnt + 1 end
            Print(string.format("  Weapon MH: equipped=%s has=%s remain=%.0fs matchedBtns=%d", tostring(mh.equipped), tostring(mh.has), mh.remainSec or 0, wCnt))
        end
    elseif cmd == "range" then
        if arg == "on" then
            cfg.rangeIndicator = true
            if UpdateOutOfRangeStates then UpdateOutOfRangeStates() end
            RefreshOptionsPanel()
            Print("Out-of-range indicator: |cff38D975ON|r")
        elseif arg == "off" then
            cfg.rangeIndicator = false
            if UpdateOutOfRangeStates then UpdateOutOfRangeStates() end
            RefreshOptionsPanel()
            Print("Out-of-range indicator: |cffF56565OFF|r")
        else
            Print("Usage: /gmd range on|off (current: " .. (cfg.rangeIndicator and "on" or "off") .. ")")
        end
    elseif cmd == "opener" or cmd == "autostart" or cmd == "ooc" then
        if arg == "on" then
            cfg.forceOutOfCombat = true
            ApplyForceOutOfCombat(true)
            RefreshOptionsPanel()
            Print("Auto-enable MaxDps out of combat: |cff38D975ON|r")
        elseif arg == "off" then
            cfg.forceOutOfCombat = false
            ApplyForceOutOfCombat(true)
            RefreshOptionsPanel()
            Print("Auto-enable MaxDps out of combat: |cffF56565OFF|r")
        else
            Print("Usage: /gmd opener on|off (current: " .. (cfg.forceOutOfCombat and "on" or "off") .. ")")
        end
    elseif cmd == "preview" then
        TriggerBarPreview()
    elseif cmd == "options" or cmd == "config" then
        OpenOptionsPanel()
    else
        local state = cfg.enabled and "|cff38D975ON|r" or "|cffF56565OFF|r"
        local flashTxt = cfg.startAnim and "|cff38D975ON|r" or "|cffF56565OFF|r"
        local tgtTxt = cfg.enemyTargetOnly and "|cff38D975ON|r" or "|cffF56565OFF|r"
        local shimTxt = cfg.shimmerOverlay and "|cff38D975ON|r" or "|cffF56565OFF|r"
        local buffTxt = cfg.missingBuffs and "|cff38D975ON|r" or "|cffF56565OFF|r"
        local wpTxt = cfg.weaponBuffs and "|cff38D975ON|r" or "|cffF56565OFF|r"
        local rangeTxt = cfg.rangeIndicator and "|cff38D975ON|r" or "|cffF56565OFF|r"
        local oocTxt = cfg.forceOutOfCombat and "|cff38D975ON|r" or "|cffF56565OFF|r"
        local hookTxt = hooked and "|cff38D975hooked|r" or "|cffF56565not found|r"
        Print("Status: " .. state .. " | MaxDps: " .. hookTxt .. " | Style: " .. cfg.style .. " | Color: " .. cfg.colorMode .. " | Flash: " .. flashTxt .. " | ShimmerMix: " .. shimTxt .. " | Buffs: " .. buffTxt .. " | Weapon: " .. wpTxt .. " | Range: " .. rangeTxt .. " | TargetOnly: " .. tgtTxt .. " | Opener: " .. oocTxt .. " | Scale: " .. string.format("%.2f", cfg.scale))
        Print("Commands: /gmd on | off | style <name> | color maxdps|smart | flash on|off | shimmer on|off | buffs on|off | weapon on|off | range on|off | target on|off | opener on|off | scale <0.8-2.0> | preview | options")
    end
end

_G.SLASH_GLOWINGMAXDPS1 = "/gmd"
_G.SLASH_GLOWINGMAXDPS2 = "/glowingmaxdps"
_G.SlashCmdList["GLOWINGMAXDPS"] = HandleSlash

local buffTicker = nil
local rangeTicker = nil
local function ScheduleAuraRefresh()
    if auraRefreshTimer then return end
    if C_Timer and C_Timer.NewTimer then
        auraRefreshTimer = C_Timer.NewTimer(0.15, function()
            auraRefreshTimer = nil
            UpdateMissingBuffGlows()
        end)
    else
        UpdateMissingBuffGlows()
    end
end

local function ScheduleBarCacheRefresh(rebuildKnown)
    if rebuildKnown then
        knownButtonsDirty = true
    end
    buffBtnCacheDirty = true
    weaponBtnCacheDirty = true
    if barRefreshTimer and barRefreshTimer.Cancel then
        pcall(barRefreshTimer.Cancel, barRefreshTimer)
    end
    if C_Timer and C_Timer.NewTimer then
        barRefreshTimer = C_Timer.NewTimer(0.15, function()
            barRefreshTimer = nil
            UpdateMissingBuffGlows()
            UpdateMissingWeaponBuffGlows()
        end)
    else
        UpdateMissingBuffGlows()
        UpdateMissingWeaponBuffGlows()
    end
end

local evFrame = CreateFrame("Frame")
evFrame:RegisterEvent("ADDON_LOADED")
evFrame:RegisterEvent("PLAYER_LOGIN")
evFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
evFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
evFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
if evFrame.RegisterUnitEvent then
    evFrame:RegisterUnitEvent("UNIT_AURA", "player")
    evFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    evFrame:RegisterUnitEvent("UNIT_PET", "player")
    evFrame:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
else
    evFrame:RegisterEvent("UNIT_AURA")
    evFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    evFrame:RegisterEvent("UNIT_PET")
    evFrame:RegisterEvent("UNIT_INVENTORY_CHANGED")
end
evFrame:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
evFrame:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
evFrame:RegisterEvent("UPDATE_BONUS_ACTIONBAR")
evFrame:RegisterEvent("SPELLS_CHANGED")
evFrame:RegisterEvent("PLAYER_DEAD")
evFrame:RegisterEvent("PLAYER_ALIVE")
evFrame:RegisterEvent("PLAYER_UNGHOST")
evFrame:SetScript("OnEvent", function(self, event, arg1, arg2, arg3)
    if event == "ADDON_LOADED" and arg1 == ADDON_NAME then
        EnsureDB()
    elseif event == "PLAYER_LOGIN" then
        EnsureDB()
        local ok = HookMaxDps()
        if not ok then
            local st = GetMaxDpsStatus()
            if st == "missing" then
                Print("|cffF56565Warning:|r MaxDps is not installed. Please install MaxDps for Glowing MaxDps to work.")
            elseif st == "disabled" then
                Print("|cffF56565Warning:|r MaxDps is disabled. Enable MaxDps in your AddOns list and /reload.")
            else
                Print("|cffF56565Warning:|r MaxDps could not be hooked — make sure MaxDps is enabled and up to date.")
            end
        else
            ApplyForceOutOfCombat(false)
            if C_Timer and C_Timer.After then
                C_Timer.After(1.5, function()
                    ApplyForceOutOfCombat(false)
                end)
            end
        end
        RegisterOptionsPanel()
        UpdateMissingBuffGlows()
        UpdateMissingWeaponBuffGlows()
        -- Catch late-loading action bar addons once after login
        if C_Timer and C_Timer.After then
            C_Timer.After(2.0, function()
                knownButtonsDirty = true
                buffBtnCacheDirty = true
                weaponBtnCacheDirty = true
                UpdateMissingBuffGlows()
                UpdateMissingWeaponBuffGlows()
            end)
        end
        if not buffTicker and C_Timer and C_Timer.NewTicker then
            buffTicker = C_Timer.NewTicker(2.0, function()
                UpdateMissingBuffGlows()
                UpdateMissingWeaponBuffGlows()
            end)
        end
        if not rangeTicker and C_Timer and C_Timer.NewTicker then
            rangeTicker = C_Timer.NewTicker(0.20, function()
                UpdateOutOfRangeStates()
            end)
        end
        self:UnregisterEvent("PLAYER_LOGIN")
    elseif event == "UNIT_AURA" then
        if arg1 == "player" then
            ScheduleAuraRefresh()
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if arg1 == "player" and not IsSecretValue(arg3) and type(arg3) == "number" then
            local classFile = GetPlayerClassFile()
            local now = GetTime()
            local castName = NormalizeSpellName(GetSpellNameSafe(arg3))
            local matchedBuff = false
            local groups = classFile and CLASS_BUFF_GROUPS[classFile]
            if groups then
                for g = 1, #groups do
                    local grp = groups[g]
                    local hit = false
                    for i = 1, #grp.ids do
                        local sid = grp.ids[i]
                        if sid == arg3 then
                            hit = true
                            break
                        end
                        if castName and NormalizeSpellName(GetSpellNameSafe(sid)) == castName then
                            hit = true
                            break
                        end
                    end
                    if hit then
                        buffExpiryByGroup[g] = (grp.dur == 0) and math.huge or (now + (grp.dur or 600))
                        buffCacheReady = true
                        matchedBuff = true
                    end
                end
            end
            if matchedBuff then
                UpdateMissingBuffGlows()
            end

            local matchedWeapon = false
            local wEntries = classFile and CLASS_WEAPON_BUFFS[classFile]
            if wEntries and not WEAPON_CREATE_SPELL_IDS[arg3] then
                for i = 1, #wEntries do
                    local entry = wEntries[i]
                    local hit = false
                    if entry.spells then
                        for j = 1, #entry.spells do
                            if entry.spells[j] == arg3 then hit = true; break end
                        end
                    end
                    if (not hit) and castName and (not string.find(castName, "^create ")) and MatchEntryTokens(castName, entry) then
                        hit = true
                    end
                    if hit then
                        local dur = entry.dur or 1800
                        if classFile == "ROGUE" and IsWeaponEquippedInSlot(17)
                            and weaponExpiryMH > now + WEAPON_REMAIN_WARN_SEC
                            and weaponExpiryOH <= weaponExpiryMH
                        then
                            weaponExpiryOH = now + dur
                        else
                            weaponExpiryMH = now + dur
                        end
                        weaponCacheReady = true
                        matchedWeapon = true
                        break
                    end
                end
            end
            if matchedWeapon then
                UpdateMissingWeaponBuffGlows()
            end
        end
    elseif event == "PLAYER_DEAD" then
        buffExpiryByGroup = {}
        buffCacheReady = false
        weaponExpiryMH = 0
        weaponExpiryOH = 0
        weaponCacheReady = false
        ClearMissingBuffGlows()
        ClearMissingWeaponBuffGlows()
    elseif event == "UNIT_INVENTORY_CHANGED" then
        if arg1 == "player" then
            UpdateMissingWeaponBuffGlows()
        end
    elseif event == "ACTIONBAR_SLOT_CHANGED" then
        ScheduleBarCacheRefresh(false)
    elseif event == "ACTIONBAR_PAGE_CHANGED" or event == "UPDATE_BONUS_ACTIONBAR" or event == "SPELLS_CHANGED" then
        ScheduleBarCacheRefresh(true)
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        UpdateMissingBuffGlows()
        UpdateMissingWeaponBuffGlows()
    elseif event == "UNIT_PET" then
        if arg1 == "player" then
            UpdateMissingBuffGlows()
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        ClearBarPreview()
        UpdateMissingBuffGlows()
        UpdateMissingWeaponBuffGlows()
    elseif event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_REGEN_ENABLED" then
        local cfg = EnsureDB()
        if cfg.enabled and cfg.enemyTargetOnly then
            if not ShouldShowGlow() then
                HideAllOverlays()
            elseif targetMaxDps and targetMaxDps.rotationEnabled and targetMaxDps.InvokeNextSpell then
                pcall(targetMaxDps.InvokeNextSpell, targetMaxDps)
            end
        end
        UpdateMissingBuffGlows()
        UpdateMissingWeaponBuffGlows()
    end
end)

-- ============================================================================
-- Public Developer API (_G.GlowingMaxDpsAPI)
-- Allows any rotation helper, WeakAura, or addon to reuse Glowing MaxDps glows
-- without requiring MaxDps to be installed.
-- ============================================================================
local API_VERSION   = 1
local ADDON_VERSION = "1.1.1"

local function NormalizeExtKey(key)
    if key == nil or key == "" then return "ext:default" end
    return "ext:" .. tostring(key)
end

local function ExtractColorTable(c)
    if type(c) ~= "table" then return nil end
    if type(c.r) == "number" or type(c.g) == "number" or type(c.b) == "number" then
        return { c.r or 1, c.g or 0.85, c.b or 0.2, c.a or GLOW_ALPHA }
    end
    if type(c[1]) == "number" or type(c[2]) == "number" or type(c[3]) == "number" then
        return { c[1] or 1, c[2] or 0.85, c[3] or 0.2, c[4] or GLOW_ALPHA }
    end
    return nil
end

local function ComputeSmartColor(spellId, overlayType)
    local key = "default"
    if IsSpellProcced(spellId) then
        key = "proc"
    elseif overlayType == "cooldown" or GetBaseCooldownMs(spellId) >= 20000 then
        key = "cooldown"
    elseif IsTrackedDotOrDebuff(targetMaxDps, spellId) then
        key = "debuff"
    elseif spellId and (
        (targetMaxDps and type(targetMaxDps.SHORT_BUFFS) == "table" and targetMaxDps.SHORT_BUFFS[spellId]) or
        (IsHelpful(spellId) and not IsHarmful(spellId))
    ) then
        key = "buff"
    end
    local r, g, b = GetSmartColor(key)
    return r, g, b, GLOW_ALPHA
end

local PublicAPI = {
    version      = API_VERSION,
    addonVersion = ADDON_VERSION,
}

function PublicAPI:GetVersion()
    return API_VERSION, ADDON_VERSION
end

function PublicAPI:GetStyles()
    return {
        "circling",
        "clean",
        "breathing",
        "classic",
        "brackets",
        "pixel",
        "ring",
        "solid",
        "starburst",
        "shimmer",
    }
end

function PublicAPI:GetSettings()
    local cfg = EnsureDB()
    local colorsCopy = {}
    for k in pairs(DEFAULT_SMART_COLORS) do
        local r, g, b = GetSmartColor(k)
        colorsCopy[k] = { r, g, b }
    end
    return {
        enabled          = cfg.enabled,
        style            = cfg.style,
        scale            = cfg.scale,
        colorMode        = cfg.colorMode,
        smartColors      = colorsCopy,
        startAnim        = cfg.startAnim,
        shimmerOverlay   = cfg.shimmerOverlay,
        enemyTargetOnly  = cfg.enemyTargetOnly,
        missingBuffs     = cfg.missingBuffs,
        weaponBuffs      = cfg.weaponBuffs,
        rangeIndicator   = cfg.rangeIndicator,
        forceOutOfCombat = cfg.forceOutOfCombat,
    }
end

function PublicAPI:ResolveSmartColor(spellId, overlayType)
    return ComputeSmartColor(spellId, overlayType)
end

function PublicAPI:ShowGlow(button, key, opts)
    if type(button) ~= "table" then return false end
    local extId = NormalizeExtKey(key)
    local o = (type(opts) == "table") and opts or nil
    local spellId     = o and tonumber(o.spellId) or nil
    local overlayType = o and o.overlayType or "normal"
    local forceColor  = o and ExtractColorTable(o.color) or nil

    if (not forceColor) and (o == nil or o.color == nil) then
        local r, g, b, a = ComputeSmartColor(spellId, overlayType)
        forceColor = { r, g, b, a }
    end

    local overrides = nil
    if o and (o.style ~= nil or o.scale ~= nil or o.shimmer ~= nil or o.startFlash ~= nil or o.rangeCheck ~= nil) then
        overrides = {
            style      = o.style,
            scale      = o.scale,
            shimmer    = o.shimmer,
            startFlash = o.startFlash,
            rangeCheck = o.rangeCheck,
        }
    end

    ShowOverlay(button, extId, overlayType, nil, nil, spellId, forceColor, overrides)
    return true
end

function PublicAPI:HideGlow(button, key)
    if type(button) ~= "table" then return end
    HideOverlay(button, NormalizeExtKey(key))
end

function PublicAPI:HideAll(key)
    local targetId = (key ~= nil and key ~= "") and ("ext:" .. tostring(key)) or nil
    local toHide = {}
    for _, info in pairs(activeMap) do
        if type(info.id) == "string" then
            if targetId then
                if info.id == targetId then
                    toHide[#toHide + 1] = info
                end
            elseif string.sub(info.id, 1, 4) == "ext:" then
                toHide[#toHide + 1] = info
            end
        end
    end
    for i = 1, #toHide do
        HideOverlay(toHide[i].button, toHide[i].id)
    end
end

function PublicAPI:IsGlowing(button, key)
    if type(button) ~= "table" or not button._gmdOverlays then return false end
    local ov = button._gmdOverlays[NormalizeExtKey(key)]
    return (ov and ov.IsShown and ov:IsShown()) and true or false
end

function PublicAPI:OpenOptions()
    OpenOptionsPanel()
end

_G.GlowingMaxDpsAPI = PublicAPI
