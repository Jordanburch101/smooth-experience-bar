local ADDON_NAME, ns = ...

local UnitXP, UnitXPMax, UnitLevel, GetXPExhaustion = UnitXP, UnitXPMax, UnitLevel, GetXPExhaustion
local exp, min, max, abs, floor, ceil = math.exp, math.min, math.max, math.abs, math.floor, math.ceil

--------------------------------------------------------------------------------
-- Config (layout matches the Luxthos Experience Bar WeakAura; colours live in Themes.lua)
--------------------------------------------------------------------------------

local barWidth, barHeight = 600, 30 -- starting size of a view; each keeps its own (main follows db.width / db.height)
local BASE_HEIGHT = 30 -- text sizes and offsets below are for this height and scale with it
local MIN_WIDTH, MAX_WIDTH, MIN_HEIGHT, MAX_HEIGHT = 200, 1600, 16, 60
-- Game files by path are unreliable on Forever, so solid fills use SetColorTexture, textures are the
-- addon's own TGAs, and the font is taken from a game font object.
local MEDIA = "Interface\\AddOns\\SmoothExperienceBar\\Media\\"
local FONT = (GameFontNormal and GameFontNormal:GetFont()) or "Fonts\\FRIZQT__.TTF"
-- The fonts on offer for the text, each from a game font object and saved by that object's name.
-- Objects that share a file are offered once, under the file's name.
local FONT_OBJECTS = { "GameFontNormal", "NumberFontNormal", "ChatFontNormal", "QuestTitleFont", "NumberFont_Outline_Huge" }
local FONT_NAMES = { FRIZQT__ = "Friz Quadrata", ARIALN = "Arial Narrow", MORPHEUS = "Morpheus", SKURRI = "Skurri" }
local SEGMENTS = 20 -- Segmented Bar: as many as the game's experience bar has
local LAYOUT_VERSION = 2 -- bump to reset saved positions when the layout changes
ns.EMPTY = "\226\128\148" -- An em dash (using UTF-8 character encoding): Used as the label of the empty/nil choice in text dropdowns

local ANIM = {
    rate      = 6,      -- exponential approach rate, higher = snappier
    spring    = 1.7,    -- the fill and rested pour on a spring this many times the rate
    hold      = 0.20,   -- seconds the gain highlight shows before the fill chases it
    overshoot = 0.04,   -- aim past 100% on level-up so the ease-out does not crawl into the wrap
    epsilon   = 0.0005, -- snap threshold, in bar fractions
    flash     = 0.6,    -- level-up flash duration
    idleFPS   = 30,     -- update rate once the bar and liquid have settled (idle wobble only)
    bigGain   = 0.08,   -- gain (fraction of a level) that gets the full splash
}

local SESSION_MAX_AGE = 86400 * 3

-- Saved per character, as that character's profile in SmoothExperienceBarDB.profiles (keyed
-- "Name - Realm", or "First Last - Ruleset" on Forever), so any character can copy another's. Everything except point/layout is on the
-- settings page.
local DEFAULTS = {
    point = { "TOP", "UIParent", "TOP", 0, -40 },
    theme = "luxthos",
    -- The colours of completed quest and rested XP: the theme's, or the player's own as "RRGGBB" ("" until one
    -- is picked, which is still the theme's).
    customQuestColor = false,
    questColor = "",
    customRestedColor = false,
    restedColor = "",
    scale = 0.65,
    width = 600,
    height = 30,
    locked = true,
    showMaxLevel = false,
    fadeIdle = false,        -- the separate bar fades after a while, back on hover and XP gains
    fadeDelay = 10,          -- seconds before it fades
    fadeOpacity = 0,         -- percent it fades to (0: gone until hovered)
    bgOpacity = 100,         -- percent: the separate bar's background, completed quest and rested XP
    fgOpacity = 100,         -- percent: its fill, effects, shading and segment lines
    -- Which bars show: the Standalone Bar (the one you move and resize), and the game's own XP and reputation
    -- bars with the liquid drawn over them. With defaultBars off, the game's bars are left unmodified.
    standaloneBar = false,
    defaultBars = true,

    -- The default bar's own settings; the separate bar's lines are the show* below.
    -- What shows on its left, in the middle and on its right: a key from SKIN_SLOTS.
    defaultLeft = "levelTime",
    defaultCentre = "xp",
    defaultRight = "none",
    defaultLeftSize = 100,   -- Text Size of each, in percent
    defaultCentreSize = 100,
    defaultRightSize = 100,
    defaultLabels = true,    -- "Time this level: 2h 13m", or just "2h 13m"
    defaultTooltip = true,

    questBar = true,         -- the completed quest XP segment after the fill, on both XP bars
    restedBar = true,        -- and the rested XP segment
    trackedQuestsOnly = false, -- completed quest XP counts only quests on the quest tracker

    showLevelText = true,    -- the level on the left of the separate bar
    showXPText = true,       -- current and max XP in the middle of the separate bar
    showPctText = true,      -- the percentage on its right
    showLevelTime = true,
    showSessionTime = true,
    showXPHour = true,
    showQuestRested = true,
    -- The size of each of the separate bar's texts, in percent.
    levelSize = 100,
    xpSize = 100,
    pctSize = 100,
    levelTimeSize = 100,
    sessionTimeSize = 100,
    xpHourSize = 100,
    questRestedSize = 100,
    topTextSize = 100,
    bottomTextSize = 100,
    resetOnReload = false,
    font = "GameFontNormal", -- a name from FONT_OBJECTS
    fontOutline = true,
    customTextColor = false, -- the text's colour: white, or the player's own as questColor
    textColor = "",

    speed = 1,
    waves = true,
    swirl = true,
    bubbles = true,
    sparkles = true,
    ambient = true,
    lightning = true,
    restedGlow = false,
    glass = false,
    rounding = false,
    segments = false, -- lines dividing the separate bar
    flash = true,
}

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------

local function Round1(v)
    return floor(v * 10 + 0.5) / 10
end

local function FormatNumber(n)
    n = floor(n + 0.5)
    if FormatLargeNumber then return FormatLargeNumber(n) end
    local s = tostring(n)
    local k
    repeat
        s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
    until k == 0
    return s
end

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffa070ffSmoothXP|r " .. msg)
end

local function FormatTime(t)
    if t <= 59 then return "< 1m" end
    local d = floor(t / 86400)
    local h = floor(t % 86400 / 3600)
    local m = floor(t % 3600 / 60)
    if d > 0 then
        return string.format("%dd %dh %dm", d, h, m)
    elseif h > 0 then
        return string.format("%dh %dm", h, m)
    end
    return m .. "m"
end

--------------------------------------------------------------------------------
-- Frame
--------------------------------------------------------------------------------

local db, cdb = DEFAULTS, nil -- db is replaced by the saved variables on ADDON_LOADED
local theme = ns.Themes.Get(DEFAULTS.theme)

-- A view is one drawing of the bar: the separate bar (main), and the one drawn over the game's own XP
-- bar (skin, Experience Bar: Default Experience Bar). Either or both can be shown. They share the XP and the
-- animation state below; each has its own size, liquid and text.
local views = {}
-- Every view, those of other bars (the reputation bar, Reputation.lua) included: font, effect and
-- rounding settings apply to them all, while the XP above is drawn only on views.
local allViews = {}
local main, skin
-- The game's XP bar the skin view is drawn over, and the fill in it whose rect it covers.
local skinTarget, skinFill

-- The text lines. size and y offset are for BASE_HEIGHT; ApplyTextSize rescales them for the view's
-- height. around marks the lines outside the bar, which the skin view leaves out: the default bar has
-- the action bars right under it and its end caps over its ends. sizeKey is the line's Text Size
-- setting on the separate bar, skinSizeKey on the default bar. grow moves a line by that much of what
-- its size setting adds, so the lines above and below the bar grow away from it rather than into it.
local TEXTS = {
    { name = "levelText",   size = 16, point = "LEFT",     relPoint = "LEFT",        x = 5,  y = 0,
      sizeKey = "levelSize", skinSizeKey = "defaultLeftSize" },
    { name = "xpText",      size = 14, point = "CENTER",   relPoint = "CENTER",      x = 0,  y = 0,
      sizeKey = "xpSize", skinSizeKey = "defaultCentreSize" },
    { name = "pctText",     size = 16, point = "RIGHT",    relPoint = "RIGHT",       x = -5, y = 0,
      sizeKey = "pctSize", skinSizeKey = "defaultRightSize" },
    { name = "levelInText", size = 14, point = "LEFT",     relPoint = "BOTTOMLEFT",  x = 0,  y = -18, around = true,
      sizeKey = "xpHourSize", grow = -0.5 },
    { name = "qrText",      size = 14, point = "RIGHT",    relPoint = "BOTTOMRIGHT", x = 0,  y = -18, around = true,
      sizeKey = "questRestedSize", grow = -0.5 },
    { name = "levelTime",   size = 14, point = "TOPLEFT",  relPoint = "TOPLEFT",     x = 0,  y = 24,  around = true,
      sizeKey = "levelTimeSize", grow = 1 },
    { name = "sessionTime", size = 14, point = "TOPRIGHT", relPoint = "TOPRIGHT",    x = 0,  y = 24,  around = true,
      sizeKey = "sessionTimeSize", grow = 1 },
    -- TextLayout.lua's two extra texts, top and bottom centre; empty until chosen in the settings.
    { name = "topText",     size = 14, point = "BOTTOM",   relPoint = "TOP",         x = 0,  y = 2,   around = true,
      sizeKey = "topTextSize" },
    { name = "bottomText",  size = 14, point = "TOP",      relPoint = "BOTTOM",      x = 0,  y = -2,  around = true,
      sizeKey = "bottomTextSize" },
}
local MIN_TEXT_SIZE, MAX_TEXT_SIZE = 50, 200 -- percent, for the Text Size settings

-- A view may also carry its own look, for the setup wizard's previews: themeKey (a theme of its own),
-- opts (its own effect settings, rounding included) and textMode ("all" or "none": the lines around
-- the bar regardless of the settings). Without them it follows the settings. A detached view is
-- another bar's: it is left out of views, and its owner draws it.
local function NewView(frame, width, height, skinned, detached)
    local v = { frame = frame, width = width, height = height, skinned = skinned, rounded = false, texts = {},
                theme = theme }

    -- The separate bar keeps its background, foreground and text on frames of their own, stacked in
    -- that order, so each of the first two can be made see-through without touching the text.
    -- Views over the game's bars draw straight onto their own frame.
    local back, fg = frame, frame
    if not skinned then
        local function Child(level)
            local f = CreateFrame("Frame", nil, frame)
            f:SetAllPoints()
            f:SetFrameLevel(frame:GetFrameLevel() + level)
            return f
        end
        back, fg = Child(1), Child(2)
        v.textFrame = Child(3)
    end
    v.back, v.fg = back, fg

    v.bg = back:CreateTexture(nil, "BACKGROUND")
    v.bg:SetAllPoints()
    v.bg:SetColorTexture(1, 1, 1, 1)

    local function Segment(parent, sublevel)
        local t = parent:CreateTexture(nil, "ARTWORK", nil, sublevel)
        t:SetColorTexture(1, 1, 1, 1)
        t:SetPoint("TOPLEFT")
        t:SetPoint("BOTTOMLEFT")
        return t
    end

    v.restedTex = Segment(back, 0)
    v.questTex  = Segment(back, 1)
    v.leadTex   = Segment(fg, 2)
    v.liquid    = ns.Liquid.New(fg, width, height, theme, db)

    -- Rounded Liquid: shading that rounds off everything inside the bar, and masks that cut both ends
    -- into half circles so the bar is a capsule and nothing inside spills past the ends. Mask textures
    -- are a newer API; without them only the shading is used. The optional glass is drawn by the
    -- liquid, since it reflects what the liquid is doing.
    v.shade = fg:CreateTexture(nil, "OVERLAY", nil, 0)
    v.shade:SetAllPoints()
    v.shade:SetTexture(MEDIA .. "Shade")
    v.shade:SetVertexColor(0, 0, 0)
    v.shade:Hide()

    -- A mask only cuts textures of the frame that made it, so each frame gets its own pair.
    v.masks = {}
    if frame.CreateMaskTexture then
        local function Mask(owner, file, side)
            local m = owner:CreateMaskTexture()
            m:SetTexture(MEDIA .. file, "CLAMP", "CLAMP")
            m:SetPoint("TOP" .. side)
            m:SetPoint("BOTTOM" .. side)
            return m
        end
        for _, owner in ipairs(skinned and { frame } or { back, fg }) do
            v.masks[#v.masks + 1] = { frame = owner, left = Mask(owner, "RoundEndL", "LEFT"),
                                      right = Mask(owner, "RoundEndR", "RIGHT") }
        end
    end

    -- Segmented Bar: lines over the liquid and under the glass, on the separate bar only; the game's
    -- own bar has its lines already.
    if not skinned then
        v.segments = {}
        for i = 1, SEGMENTS - 1 do
            local line = fg:CreateTexture(nil, "ARTWORK", nil, 7)
            line:SetColorTexture(0, 0, 0, 0.55)
            line:Hide()
            v.segments[i] = line
        end
    end

    v.flash = fg:CreateTexture(nil, "OVERLAY", nil, 2)
    v.flash:SetAllPoints()
    v.flash:SetColorTexture(1, 1, 1, 1)
    v.flash:SetBlendMode("ADD")
    v.flash:SetAlpha(0)

    -- Over the default bar the text has a frame of its own, raised above the game's art there.
    if skinned then
        v.textFrame = CreateFrame("Frame", nil, frame)
        v.textFrame:SetAllPoints()
    end
    local textParent = v.textFrame
    -- Over the game's bars, sparkles and ambient particles get a frame of their own, so AttachView can
    -- raise them above the game's art and the other bar. It has no masks since they don't need to have rounded-ends.
    if skinned then
        v.moteFrame = CreateFrame("Frame", nil, frame)
        v.moteFrame:SetAllPoints()
        for _, m in ipairs(v.liquid.motes) do m.tex:SetParent(v.moteFrame) end
    end
    for _, spec in ipairs(TEXTS) do
        local fs = textParent:CreateFontString(nil, "OVERLAY")
        fs:SetDrawLayer("OVERLAY", 7)
        fs:SetShadowColor(0, 0, 0, 1)
        fs:SetShadowOffset(1, -1)
        v.texts[#v.texts + 1] = { fs = fs, spec = spec }
        v[spec.name] = fs
    end
    if not detached then views[#views + 1] = v end
    allViews[#allViews + 1] = v
    return v
end

local function FontFile(key)
    local obj
    for _, name in ipairs(FONT_OBJECTS) do
        if name == key then obj = _G[name] end
    end
    local file = obj and obj.GetFont and obj:GetFont()
    if type(file) == "string" and file ~= "" then return file end
end

-- A line's Text Size setting on this view, as a factor: 1 when unset or not a number, and on the
-- wizard's previews, which show the usual look whatever the settings say. A view's sizeKeys (line
-- name to setting) take the place of the lines' own, for another bar's settings.
local function TextSizeFactor(v, spec)
    if v.preview then return 1 end
    local key = v.sizeKeys and v.sizeKeys[spec.name] or (v.skinned and spec.skinSizeKey or spec.sizeKey)
    local pct = key and tonumber(db[key]) or 100
    return min(MAX_TEXT_SIZE, max(MIN_TEXT_SIZE, pct)) / 100
end

-- Numbers in a colour of their own (the separate bar's quest and rested XP) keep it.
local function ApplyTextColour(v)
    local c = ns.Themes.TextColour(db)
    for _, t in ipairs(v.texts) do t.fs:SetTextColor(c[1], c[2], c[3], 1) end
end

-- Text size, font, outline and colour. A font the client cannot load (SetFont gives false) falls back to the
-- game's normal one rather than leaving the text blank.
-- A view's insetL / insetR move its left and right text in, clear of the game's art over its ends.
local function ApplyTextSize(v)
    local k = min(1.6, max(0.6, v.height / BASE_HEIGHT))
    ApplyTextColour(v)
    local file, flags = FontFile(db.font) or FONT, db.fontOutline and "OUTLINE" or ""
    for _, t in ipairs(v.texts) do
        local s = t.spec
        local base = floor(s.size * k + 0.5)
        local size = max(1, floor(s.size * k * TextSizeFactor(v, s) + 0.5))
        if t.fs:SetFont(file, size, flags) == false then t.fs:SetFont(FONT, size, flags) end
        local x = s.x
        if s.point == "LEFT" then
            x = x + (v.insetL or 0)
        elseif s.point == "RIGHT" then
            x = x - (v.insetR or 0)
        end
        -- TextLayout.lua places the separate bar's text; the original anchoring is the fallback.
        if not (ns.TextLayout and ns.TextLayout.Place(v, t)) then
            t.fs:SetPoint(s.point, v.frame, s.relPoint, x, s.y * k + (size - base) * (s.grow or 0))
        end
    end
end

local function ApplySegments(v)
    if not v.segments then return end
    for i, line in ipairs(v.segments) do
        if db.segments then
            local x = floor(v.width * i / SEGMENTS + 0.5)
            line:SetPoint("TOPLEFT", x, 0)
            line:SetPoint("BOTTOMLEFT", x, 0)
            line:SetWidth(1)
        end
        line:SetShown(db.segments)
    end
end

local bar = CreateFrame("Frame", "SmoothExperienceBarFrame", UIParent)
bar:SetSize(barWidth, barHeight)
bar:SetScale(DEFAULTS.scale)
bar:SetFrameStrata("LOW")
bar:SetClampedToScreen(true)
bar:SetMovable(true)
bar:SetResizable(true)
if bar.SetResizeBounds then
    bar:SetResizeBounds(MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
end
bar:EnableMouse(true) -- right-click opens settings even while locked
bar:RegisterForDrag("LeftButton")

main = NewView(bar, barWidth, barHeight, false)
ApplyTextSize(main)
ApplySegments(main)

-- Hidden at max level (unless kept there); each view also has its own setting.
local barsWanted = true

local function SeparateWanted() return db.standaloneBar end
local function SkinWanted() return db.defaultBars end

-- The other bar drawing on the separate bar (Reputation.lua, while it tracks reputation), or nil
-- while it shows XP. Its Shown() says whether the bar shows; Fill() is how full it is.
local lentTo

local function ShowViews()
    local separate
    if lentTo then separate = lentTo.Shown() else separate = barsWanted end
    bar:SetShown(separate and SeparateWanted())
    if skin then skin.frame:SetShown(barsWanted and skinTarget ~= nil) end
end

-- Fade When Idle: the separate bar fades to fadeOpacity fadeDelay seconds after a hover or an XP
-- gain, and comes back to full for each of them. Combat alone does not bring it back. Only its alpha changes, so it still takes the mouse while
-- faded. Never while unlocked. The fader's OnUpdate runs only while it counts down or fades.
local FADE_OUT, FADE_IN = 1.5, 0.25 -- seconds
local fade = { alpha = 1, wait = 0 }
local hovered = false
local fader = CreateFrame("Frame")
fader:Hide()

local function FadeWanted()
    return db.fadeIdle and db.locked and not hovered
end

-- Show the bar now and start the countdown again.
local function WakeBar()
    fade.wait = db.fadeDelay
    fader:Show()
end

fader:SetScript("OnUpdate", function(self, dt)
    local wanted, target = FadeWanted(), 1
    local settled = not wanted
    if wanted then
        fade.wait = fade.wait - dt
        if fade.wait <= 0 then
            target, settled = min(1, max(0, db.fadeOpacity / 100)), true
        end
    end
    if fade.alpha < target then
        fade.alpha = min(target, fade.alpha + dt / FADE_IN)
    elseif fade.alpha > target then
        fade.alpha = max(target, fade.alpha - dt / FADE_OUT)
    end
    bar:SetAlpha(fade.alpha)
    if fade.alpha == target and settled then self:Hide() end
end)

-- A view to draw: shown, and not the separate bar faded all the way out.
local function InSight(v)
    return v.frame:IsVisible() and not (v == main and fade.alpha == 0)
end

-- Shown while unlocked: an outline and a corner grip for resizing.
local unlockFrame = CreateFrame("Frame", nil, bar)
unlockFrame:SetAllPoints()
unlockFrame:SetFrameLevel(bar:GetFrameLevel() + 5)
unlockFrame:Hide()

for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
                        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local line = unlockFrame:CreateTexture(nil, "OVERLAY")
    line:SetColorTexture(1, 0.82, 0, 0.8)
    line:SetPoint(side[1])
    line:SetPoint(side[2])
    if side[1]:find("TOP") and side[2]:find("TOP") or side[1]:find("BOTTOM") and side[2]:find("BOTTOM") then
        line:SetHeight(2)
    else
        line:SetWidth(2)
    end
end

local grip = CreateFrame("Frame", nil, unlockFrame)
grip:SetSize(16, 16)
grip:SetPoint("BOTTOMRIGHT", 2, -2)
grip:EnableMouse(true)
local gripTex = grip:CreateTexture(nil, "OVERLAY")
gripTex:SetAllPoints()
gripTex:SetTexture(MEDIA .. "Grip")
gripTex:SetVertexColor(0.8, 0.8, 0.8)
grip:SetScript("OnEnter", function() gripTex:SetVertexColor(1, 0.9, 0.4) end)
grip:SetScript("OnLeave", function() gripTex:SetVertexColor(0.8, 0.8, 0.8) end)

-- back, if given, stretches the segment left to there; it stays under the liquid until the front dips.
local function Place(tex, x, w, back)
    if w < 0.5 then
        tex:Hide()
        return
    end
    if back and back < x then
        x, w = back, w + x - back
    end
    tex:SetPoint("TOPLEFT", x, 0)
    tex:SetPoint("BOTTOMLEFT", x, 0)
    tex:SetWidth(w)
    tex:Show()
end

-- v.rounded is whether the masks are on the view's textures. The skin view is always rounded; the
-- setting is the separate bar's.
local function ApplyRounding(v)
    local on
    if v.skinned then
        on = true
    elseif v.opts then
        on = v.opts.rounding and true or false
    else
        on = db.rounding and true or false
    end
    v.shade:SetShown(on)
    -- The masks are 0.625 bar heights wide with the half circle in their outer part (RoundEnd.tga).
    for _, m in ipairs(v.masks) do
        m.left:SetWidth(v.height * 0.625)
        m.right:SetWidth(v.height * 0.625)
    end
    if #v.masks == 0 or on == v.rounded then return end
    v.rounded = on
    v.liquid:SetRoundEnds(on)
    for _, m in ipairs(v.masks) do
        for _, r in ipairs({ m.frame:GetRegions() }) do
            if r:GetObjectType() == "Texture" then
                if on then
                    r:AddMaskTexture(m.left)
                    r:AddMaskTexture(m.right)
                else
                    r:RemoveMaskTexture(m.left)
                    r:RemoveMaskTexture(m.right)
                end
            end
        end
    end
end

local function ApplyRoundingAll()
    for _, v in ipairs(allViews) do ApplyRounding(v) end
end

local function ApplyLiquidOptions()
    for _, v in ipairs(allViews) do v.liquid:ApplyOptions() end
end

local previewTheme -- theme hovered in the settings theme picker; shown on the bar but never saved

local function ResolveTheme(key)
    local t = ns.Themes.Get(key)
    if t.Resolve then
        t = t:Resolve() -- e.g. class or faction colours, known once the player has loaded
    end
    return t
end

local baseTheme -- the theme before the player's own colours; each view has its own in v.baseTheme

local function ApplySegmentColours(v)
    v.restedTex:SetVertexColor(unpack(v.theme.rested))
    v.questTex:SetVertexColor(unpack(v.theme.quest))
end

-- The separate bar's Background and Foreground Opacity.
local function ApplyOpacity()
    local function Alpha(value) return min(1, max(0, (tonumber(value) or 100) / 100)) end
    main.back:SetAlpha(Alpha(db.bgOpacity))
    main.fg:SetAlpha(Alpha(db.fgOpacity))
end

local function ApplyTheme()
    ApplyOpacity() -- here too, so it is set at login and after copying a profile
    baseTheme = ResolveTheme(previewTheme or db.theme)
    theme = ns.Themes.WithCustomColours(baseTheme, db)
    for _, v in ipairs(views) do
        v.baseTheme = v.themeKey and ResolveTheme(v.themeKey) or baseTheme
        local t = ns.Themes.WithCustomColours(v.baseTheme, db)
        v.theme = t
        v.bg:SetVertexColor(unpack(t.bg))
        ApplySegmentColours(v)
        v.leadTex:SetVertexColor(unpack(t.lead))
        v.flash:SetVertexColor(unpack(t.flash))
        v.liquid:SetTheme(t)
    end
end

--------------------------------------------------------------------------------
-- Data
--------------------------------------------------------------------------------

local questXP = 0
-- The quests counted in questXP at the last scan: quest ID to its XP.
local questsCounted = {}
local sim -- table while /seb test is active, nil for live data
local maxed = false -- at max level with "Show at Max Level" on

-- Forever runs the Midnight API, where the client can hand addons secret values (in combat, for
-- example): they can be shown but not compared or used in arithmetic. Era and Anniversary have no
-- issecretvalue, so nothing is ever secret there.
local function Secret(...)
    if not issecretvalue then return false end
    for i = 1, select("#", ...) do
        if issecretvalue((select(i, ...))) then return true end
    end
    return false
end

-- Returns nothing while the client keeps the XP values secret; callers try again later. Secret
-- rested XP alone only hides the rested segment.
local function GetData()
    if sim then
        return sim.level, sim.cur, sim.max, sim.quest, sim.rested
    end
    local level, cur, mx, rested = UnitLevel("player"), UnitXP("player"), UnitXPMax("player"), GetXPExhaustion()
    if Secret(level, cur, mx) then return end
    if Secret(rested) then rested = nil end
    return level, cur, max(mx or 1, 1), questXP, rested or 0
end

local function MaxLevel()
    return (GetMaxPlayerLevel and GetMaxPlayerLevel()) or MAX_PLAYER_LEVEL or 70
end

-- Forever may not report its own level cap (GetMaxPlayerLevel missing, or the retail cap), so a
-- level with no XP left to earn counts as max level too.
local function AtMaxLevel(level)
    if IsPlayerAtEffectiveMaxLevel and IsPlayerAtEffectiveMaxLevel() then return true end
    local mx = UnitXPMax("player")
    return level >= MaxLevel() or (not Secret(mx) and mx == 0)
end

local IsQuestComplete = (C_QuestLog and C_QuestLog.IsComplete) or IsQuestComplete

-- Selecting entries fires QUEST_LOG_UPDATE, so scans we trigger ourselves are ignored briefly.
local ignoreQuestUpdatesUntil = 0
local QueueQuestScan -- with the events

-- Tracked Quests Only: whether a quest is on the quest tracker. The watch functions are looked up
-- at each call, as Questie replaces IsQuestWatched on Era and Anniversary with its own tracker's.
local function QuestTracked(questID, logIndex)
    if logIndex and IsQuestWatched then return IsQuestWatched(logIndex) and true or false end
    if questID and C_QuestLog and C_QuestLog.GetQuestWatchType then
        return C_QuestLog.GetQuestWatchType(questID) ~= nil
    end
    return true -- no way to tell: count it
end

-- Adds a completed quest to a scan, or notes it as left out for not being tracked.
local function CountQuest(scan, key, xp, tracked)
    if tracked then
        scan.total = scan.total + (xp or 0)
        scan.counted[key] = xp or 0
    else
        scan.untracked[key] = true
    end
end

-- Forever runs the modern quest log API; the classic functions below are missing there.
local function ScanQuestXPModern(scan)
    for i = 1, C_QuestLog.GetNumQuestLogEntries() do
        local info = C_QuestLog.GetInfo(i)
        local questID = info and not info.isHeader and not info.isHidden and info.questID
        if questID and questID > 0 and (C_QuestLog.IsComplete(questID)
            or (C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(questID))) then
            CountQuest(scan, questID, GetQuestLogRewardXP(questID),
                not db.trackedQuestsOnly or QuestTracked(questID))
        end
    end
    return scan
end

-- The XP of the completed quests to show (total), the quests counted in it with their XP, and the
-- completed quests left out as untracked, keyed by quest ID.
local function ScanQuestXP()
    local scan = { total = 0, counted = {}, untracked = {} }
    if not GetQuestLogRewardXP then return scan end
    if not GetQuestLogTitle then
        if C_QuestLog and C_QuestLog.GetInfo then return ScanQuestXPModern(scan) end
        return scan
    end
    local reselected = false
    local previous = GetQuestLogSelection and GetQuestLogSelection()
    for i = 1, GetNumQuestLogEntries() do
        local _, _, _, isHeader, _, isComplete, _, questID = GetQuestLogTitle(i)
        local complete = isComplete == 1 or isComplete == true
            or (questID and questID > 0 and IsQuestComplete and IsQuestComplete(questID))
        if not isHeader and complete then
            local tracked = not db.trackedQuestsOnly or QuestTracked(questID, i)
            local xp = questID and GetQuestLogRewardXP(questID)
            if tracked and (not xp or xp == 0) then
                -- Older signature only reads the selected entry.
                SelectQuestLogEntry(i)
                reselected = true
                xp = GetQuestLogRewardXP()
            end
            CountQuest(scan, questID or i, xp, tracked)
        end
    end
    if reselected then
        if previous and previous > 0 then SelectQuestLogEntry(previous) end
        ignoreQuestUpdatesUntil = GetTime() + 0.5
    end
    return scan
end

--------------------------------------------------------------------------------
-- Session stats: time this level, time this session, XP/hour
--------------------------------------------------------------------------------

local played = { level = 0, total = 0, at = 0 } -- /played times and when we received them
local requestingPlayed, mutedChatFrames = false, {}
local xpPending = false -- an XP change arrived while the values were secret

local function ResetSession()
    cdb.startTime = time()
    cdb.gainedXP = 0
    local level, cur, mx = UnitLevel("player"), UnitXP("player"), UnitXPMax("player")
    if Secret(level, cur, mx) then
        -- The first readable XP becomes the baseline; the ticker takes it as soon as it can.
        cdb.lastLevel, cdb.lastXP, cdb.maxXP = nil, nil, nil
        xpPending = true
    else
        cdb.lastLevel, cdb.lastXP, cdb.maxXP = level, cur, mx
    end
end

-- Adds the XP gained since the last reading to the session total, for XP/hour. Several levels can
-- pass between readings while the values are secret.
local function CountGainedXP()
    local level, cur, mx = UnitLevel("player"), UnitXP("player"), UnitXPMax("player")
    xpPending = Secret(level, cur, mx)
    if xpPending then return end
    if not cdb.startTime then ResetSession() end
    if cdb.lastXP and cdb.maxXP then
        local last = cdb.lastLevel or level
        -- XP can wrap a frame before UnitLevel catches up: that is a level too.
        local levels = max(level - last, cur < cdb.lastXP and 1 or 0)
        local gained = cur - cdb.lastXP
        if levels > 0 then
            -- Levels in between are estimated at the current level's size.
            gained = cdb.maxXP - cdb.lastXP + cur + (levels - 1) * mx
        end
        cdb.gainedXP = cdb.gainedXP + gained
        level = max(level, last + levels) -- a wrap counted early is not counted again
    end
    cdb.lastLevel, cdb.lastXP, cdb.maxXP = level, cur, mx
end

local function RestoreChatFrames()
    for cf in pairs(mutedChatFrames) do
        cf:RegisterEvent("TIME_PLAYED_MSG")
    end
    wipe(mutedChatFrames)
end

-- Ask for /played without printing it to chat.
local function RequestPlayed()
    if requestingPlayed or not RequestTimePlayed then return end
    requestingPlayed = true
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local cf = _G["ChatFrame" .. i]
        if cf and cf:IsEventRegistered("TIME_PLAYED_MSG") then
            cf:UnregisterEvent("TIME_PLAYED_MSG")
            mutedChatFrames[cf] = true
        end
    end
    -- C_Timer rejects the bare C function, so wrap it.
    C_Timer.After(0.5, function() RequestTimePlayed() end)
    -- Never leave /played muted, even if no answer arrives.
    C_Timer.After(5, function()
        requestingPlayed = false
        RestoreChatFrames()
    end)
end

-- Sets one text line on every view.
local function SetText(name, text)
    for _, v in ipairs(views) do v[name]:SetText(text) end
end

-- The default bar's three texts, set after the animation state below.
local RenderSkinTexts

-- Time this level, time played, session time, XP/hour and the time to level, for the lines around the
-- separate bar and the default bar's tooltip.
local function SessionStats(cur, mx)
    local now = time()
    local since = played.at > 0 and now - played.at or 0
    local elapsed = now - cdb.startTime
    local hourly, toLevel = 0, 0
    if elapsed > 0 and cdb.gainedXP > 0 then
        hourly = ceil(cdb.gainedXP / (elapsed / 3600))
        toLevel = ceil((mx - cur) / hourly * 3600)
    end
    return {
        levelTime = FormatTime(played.at > 0 and since + played.level or 0),
        played = FormatTime(played.at > 0 and since + played.total or 0),
        session = FormatTime(elapsed),
        hourly = hourly > 10000 and (Round1(hourly / 1000) .. "K") or FormatNumber(hourly),
        toLevel = toLevel > 0 and FormatTime(toLevel) or "--",
    }
end

local function UpdateSessionTexts()
    if not (cdb and cdb.startTime) then return end
    local level, cur, mx = GetData()
    if not level then return end
    local stats = SessionStats(cur, mx)

    for _, v in ipairs(views) do
        -- A preview's textMode shows all the lines or none, whatever the settings say.
        local all, around = v.textMode == "all", not v.skinned
        if v.textMode then around = all end
        v.levelTime:SetShown(around and (all or db.showLevelTime))
        v.sessionTime:SetShown(around and (all or db.showSessionTime))
        v.levelInText:SetShown(around and (all or db.showXPHour) and not maxed)
        v.qrText:SetShown(around and (all or db.showQuestRested) and not maxed)
        if not v.skinned then
            v.levelText:SetShown(v.preview or db.showLevelText)
            v.xpText:SetShown(v.preview or db.showXPText)
            v.pctText:SetShown(v.preview or db.showPctText)
        end
    end

    SetText("levelTime", maxed and ("Time played: " .. stats.played) or ("Time this level: " .. stats.levelTime))
    SetText("sessionTime", "Time this session: " .. stats.session)
    SetText("levelInText", string.format("Leveling in: %s (%s XP/Hour)", stats.toLevel, stats.hourly))
    if ns.TextLayout then ns.TextLayout.Refresh() end -- draws the separate bar's texts over the above
    RenderSkinTexts()
end

--------------------------------------------------------------------------------
-- Animation
--------------------------------------------------------------------------------

-- Displayed state (A) chases target state (T). All bar values are fractions of the displayed level.
local A = { ready = false, fill = 0, lead = 0, quest = 0, rested = 0, wraps = 0, hold = 0, flash = 0, level = 0, maxXP = 1,
            fillVel = 0, restedVel = 0 }
local animating, idleAcc = false, 0
local T = { level = 0, cur = 0, max = 1, quest = 0, rested = 0 }

local function Approach(cur, target, dt, rate)
    local d = target - cur
    if abs(d) < ANIM.epsilon then return target end
    return cur + d * (1 - exp(-rate * dt))
end

-- Critically damped spring, exact for any dt: from rest it speeds up, then eases in without
-- overshooting. Returns the new value and velocity.
local function Spring(cur, vel, target, dt, w)
    local e = cur - target
    if abs(e) < ANIM.epsilon and abs(vel) < ANIM.epsilon * w then return target, 0 end
    local k = exp(-w * dt)
    local push = (vel + w * e) * dt
    local e2 = (e + push) * k
    if e2 * e < 0 then return target, 0 end -- a retarget can carry it past; stop there instead
    return target + e2, (vel - w * push) * k
end

local function FillTarget()
    if A.wraps > 0 then return 1 end
    return T.cur / T.max
end

local shown = {}

-- The XP and percentage as the liquid shows them, mid-pour included.
local function XPText()
    if maxed then return "Max Level" end
    local xp = floor(A.fill * A.maxXP + 0.5)
    return string.format("%s / %s (%s)", FormatNumber(xp), FormatNumber(A.maxXP), FormatNumber(A.maxXP - xp))
end

local function PctText()
    if maxed then return "" end
    if A.quest > 0 then
        return string.format("%s%% (%s%%)", Round1(A.fill * 100), Round1((A.fill + A.quest) * 100))
    end
    return string.format("%s%%", Round1(A.fill * 100))
end

-- The separate bar's experience texts for TextLayout.lua, which draws them: its choice -> the text, each as
-- UpdateSessionTexts and RenderText write it for a bar of their own. Empty before there is data to show.
local function StandaloneXPTexts(v)
    local texts = {}
    local level, cur, mx = GetData()
    if not level then return texts end
    texts.level = "Level " .. A.level
    texts.xp = XPText()
    texts.percent = PctText()
    texts.questRested = maxed and "" or string.format("Completed: |cFF%s%s%%|r - Rested: |cFF%s%s%%|r",
        v.theme.questText, Round1(T.quest / T.max * 100), v.theme.restedText, Round1(T.rested / T.max * 100))
    if cdb and cdb.startTime then
        local stats = SessionStats(cur, mx)
        texts.levelTime = maxed and ("Time played: " .. stats.played) or ("Time this level: " .. stats.levelTime)
        texts.session = "Time this session: " .. stats.session
        texts.toLevel = maxed and "" or string.format("Leveling in: %s (%s XP/Hour)", stats.toLevel, stats.hourly)
    end
    return texts
end

-- What the default bar can show on its left, in the middle and on its right (Left, Centre and Right
-- in its settings). text(v, stats, labels) gives the text; stats is nil before the session starts.
local function Labelled(labels, label, value)
    return labels and (label .. value) or value
end

local SKIN_SLOTS = {
    { key = "none", name = ns.EMPTY, text = function() return "" end },
    { key = "levelTime", name = "Time This Level", text = function(_, s, labels)
        if not s then return "" end
        if maxed then return Labelled(labels, "Time played: ", s.played) end
        return Labelled(labels, "Time this level: ", s.levelTime)
    end },
    { key = "xp", name = "XP", text = XPText },
    { key = "percent", name = "Percentage", text = PctText },
    { key = "xpHour", name = "XP/Hour", text = function(_, s, labels)
        if not s or maxed then return "" end
        return labels and ("XP/hour: " .. s.hourly) or (s.hourly .. "/h")
    end },
    { key = "toLevel", name = "Time to Level", text = function(_, s, labels)
        if not s or maxed then return "" end
        return Labelled(labels, "Leveling in: ", s.toLevel)
    end },
    { key = "session", name = "Session Time", text = function(_, s, labels)
        if not s then return "" end
        return Labelled(labels, "Session: ", s.session)
    end },
    -- In the text's colour: it can sit on the rested segment, which the rested number's colour elsewhere matches.
    { key = "rested", name = "Rested", text = function(_, _, labels)
        if maxed then return "" end
        return Labelled(labels, "Rested: ", Round1(T.rested / T.max * 100) .. "%")
    end },
}
local SKIN_SLOT_TEXT = {}
for _, slot in ipairs(SKIN_SLOTS) do SKIN_SLOT_TEXT[slot.key] = slot.text end

-- The wizard's previews of the default bar show its usual look, whatever the settings say.
local PREVIEW_SLOTS = { defaultLeft = "levelTime", defaultCentre = "xp", defaultRight = "none" }
local SKIN_TEXTS = { defaultLeft = "levelText", defaultCentre = "xpText", defaultRight = "pctText" }

-- The slots that follow the liquid as it pours; the rest change once a second at most.
local SKIN_ANIMATED = { xp = true, percent = true }

-- poured: only the slots that follow the liquid, on views in sight (each frame while it pours). The
-- 1 s ticker and setting changes redo everything, so a view coming into sight catches up.
function RenderSkinTexts(poured)
    local stats
    for _, v in ipairs(views) do
        if v.skinned and not (poured and not v.frame:IsVisible()) then
            local labels = v.preview or db.defaultLabels
            for setting, name in pairs(SKIN_TEXTS) do
                local key = v.preview and PREVIEW_SLOTS[setting] or db[setting]
                if not SKIN_SLOT_TEXT[key] then key = "none" end
                if not poured or SKIN_ANIMATED[key] then
                    if stats == nil and not SKIN_ANIMATED[key] and key ~= "none" then
                        stats = cdb and cdb.startTime and SessionStats(T.cur, T.max) or false
                    end
                    v[name]:SetText(SKIN_SLOT_TEXT[key](v, stats or nil, labels))
                    v[name]:Show()
                end
            end
        end
    end
end

-- A profile's value for one of the default bar's slots, or the default if it is not one we know
-- (hand-edited, or from a newer version).
local function ValidSlot(profile, setting)
    local key = profile[setting]
    if SKIN_SLOT_TEXT[key] then return key end
    return DEFAULTS[setting]
end

-- The game's own XP text is hidden while the default bar shows text in its middle, where the game's
-- sits, or our XP anywhere on it, so it does not show twice.
local function SkinHidesGameText()
    return db.defaultCentre ~= "none" or db.defaultLeft == "xp" or db.defaultRight == "xp"
end

local function RenderText(force)
    local fill, quest = A.fill, A.quest
    if not force and shown.fill == fill and shown.quest == quest and shown.level == A.level and shown.max == A.maxXP then
        return
    end
    shown.fill, shown.quest, shown.level, shown.max = fill, quest, A.level, A.maxXP

    local xpText, pctText = XPText(), PctText()
    for _, v in ipairs(views) do
        if not v.skinned then
            v.levelText:SetText("Level " .. A.level)
            v.xpText:SetText(xpText)
            v.pctText:SetText(pctText)
            v.qrText:SetText(string.format("Completed: |cFF%s%s%%|r - Rested: |cFF%s%s%%|r",
                v.theme.questText, Round1(T.quest / T.max * 100), v.theme.restedText, Round1(T.rested / T.max * 100)))
        end
    end
    if ns.TextLayout then ns.TextLayout.Refresh() end -- draws the separate bar's texts over the above
    RenderSkinTexts(not force)
end

local function RenderView(v)
    local w = v.width
    local fillW = A.fill * w
    -- When the front sloshes back, the segment after the fill shows there instead of the empty bar.
    local back = v.liquid:Back()
    Place(v.leadTex, fillW, (A.lead - A.fill) * w, back)

    -- Overlays sit after the fill and clip at the bar end. Each bar can leave either out (previews
    -- show both); without the quest segment the rested one starts at the fill.
    local showQuest, showRested = true, true
    if not v.preview then
        showQuest, showRested = db.questBar, db.restedBar
    end
    local quest = showQuest and A.quest or 0
    local questW = min(quest, 1 - A.fill) * w
    local restedW = showRested and min(A.rested, max(0, 1 - A.fill - quest)) * w or 0
    Place(v.questTex, fillW, questW, back)
    Place(v.restedTex, fillW + questW, restedW, questW < 0.5 and back or nil)

    if questW >= 0.5 then
        v.liquid:SetContact(v.theme.quest, fillW + questW)
    elseif restedW >= 0.5 then
        v.liquid:SetContact(v.theme.rested, fillW + restedW)
    else
        v.liquid:SetContact(nil)
    end

    v.flash:SetAlpha(A.flash * 0.35)
end

-- Views out of sight are skipped; they catch up on the next frame they are seen.
local function RenderBar()
    for _, v in ipairs(views) do
        if InSight(v) then RenderView(v) end
    end
    RenderText()
end

-- Advance the fill toward its target; the liquid reacts to however the fill moves.
local function StepFill(dt)
    local wrapping = A.wraps > 0
    local target = FillTarget()

    -- Several pending level-ups speed the sweep up so it never feels stuck.
    -- Slow themes still sweep through a level-up at normal speed so it never crawls.
    local themeSpeed = theme.fillSpeed or 1
    if wrapping then themeSpeed = max(1, themeSpeed) end
    local rate = ANIM.rate * db.speed * themeSpeed * (1 + max(0, A.wraps - 1) * 0.5)
    local w = rate * ANIM.spring
    local held = A.hold > 0
    if held then
        A.hold = A.hold - dt
    else
        A.fill, A.fillVel = Spring(A.fill, A.fillVel, wrapping and 1 + ANIM.overshoot or target, dt, w)
    end

    if wrapping and A.fill >= 1 then
        A.wraps = A.wraps - 1
        A.level = A.level + 1
        A.fill, A.flash, A.pourEnd = 0, db.flash and 1 or 0, nil
        A.fillVel, A.restedVel = 0, 0
        if A.wraps == 0 then
            A.level, A.maxXP = T.level, T.max
        end
        A.lead = FillTarget()
        A.hold = 0.08
        wrapping = A.wraps > 0
        target = FillTarget()
        for _, v in ipairs(views) do
            v.liquid:Snap(0)
            v.liquid:LevelUp()
        end
    end
    if A.fill > 1 then A.fill = 1 end
    if A.lead < A.fill then A.lead = A.fill end

    local questTarget = wrapping and 0 or T.quest / T.max
    if A.pourEnd then
        -- Turned-in quest XP: the orange is consumed exactly as the liquid flows into it.
        A.quest = max(questTarget, A.pourEnd - A.fill)
        A.pourTime = A.pourTime - dt
        if A.quest == questTarget or (A.pourTime <= 0 and A.fill == target) then A.pourEnd = nil end
    else
        A.quest = Approach(A.quest, questTarget, dt, ANIM.rate * db.speed)
    end
    -- Rested waits and pours on the same spring as the fill, so its far end never backs up.
    if not held then
        A.rested, A.restedVel = Spring(A.rested, A.restedVel, wrapping and 0 or T.rested / T.max, dt, w)
    end
    if A.flash > 0 then A.flash = max(0, A.flash - dt / ANIM.flash) end

    if not wrapping and A.hold <= 0 and A.fill == target and A.flash == 0
        and A.quest == T.quest / T.max and A.rested == T.rested / T.max then
        A.lead = A.fill
        animating = false
    end
end

-- Runs while a view is in sight. Once everything has settled only the idle wobble remains, so it
-- drops to ANIM.idleFPS.
local function OnUpdate(self, elapsed)
    local seen, quiet = false, true
    for _, v in ipairs(views) do
        if InSight(v) then
            seen = true
            quiet = quiet and v.liquid:IsQuiet()
        end
    end
    if not seen then return end
    if not animating and quiet then
        idleAcc = idleAcc + elapsed
        if idleAcc < 1 / ANIM.idleFPS then return end
        elapsed, idleAcc = idleAcc, 0
    end
    if elapsed <= 0 then return end
    local dt = min(elapsed, 0.1) -- loading-screen hitches should not teleport the bar

    if animating then StepFill(dt) end
    for _, v in ipairs(views) do
        if InSight(v) then v.liquid:Update(dt, A.fill * v.width) end
    end
    RenderBar()
end

local refreshPending = false -- XP values were secret; the 1-second ticker tries again

local function Refresh()
    local level, cur, mx, quest, rested = GetData()
    refreshPending = not level
    if refreshPending then return end

    local wasMaxed = maxed
    maxed = not sim and AtMaxLevel(level)
    barsWanted = not maxed or db.showMaxLevel
    ShowViews()
    if not barsWanted then return end
    if maxed then
        cur, mx, quest, rested = 1, 1, 0, 0 -- a full bottle
    end
    for _, v in ipairs(views) do v.liquid:SetRested(rested > 0) end
    if maxed ~= wasMaxed then UpdateSessionTexts() end

    if not A.ready or level < T.level or maxed ~= wasMaxed then
        T.level, T.cur, T.max, T.quest, T.rested = level, cur, mx, quest, rested
        A.level, A.maxXP, A.wraps, A.hold, A.flash = level, mx, 0, 0, 0
        A.fill, A.quest, A.rested = cur / mx, quest / mx, rested / mx
        A.fillVel, A.restedVel = 0, 0
        A.lead = A.fill
        A.ready, animating, A.pourEnd = true, false, nil
        for _, v in ipairs(views) do v.liquid:Snap(A.fill * v.width) end
        RenderBar()
        RenderText(true)
        return
    end

    -- XP already wrapped but UnitLevel has not caught up; the delayed PLAYER_LEVEL_UP refresh handles it.
    if level == T.level and cur < T.cur then return end

    local gained
    if level > T.level then
        gained = (T.max - T.cur) + cur + (level - T.level - 1) * mx
        A.wraps = A.wraps + (level - T.level)
    else
        gained = cur - T.cur
    end
    local questDrop = T.quest - quest
    local questBefore = A.quest

    T.level, T.cur, T.max, T.quest, T.rested = level, cur, mx, quest, rested
    if A.wraps == 0 then
        A.level, A.maxXP = level, mx
    end

    local target = FillTarget()
    if target > A.lead + ANIM.epsilon then
        A.lead = target
        -- Already pouring: carry on toward the new target rather than stopping dead to show it.
        if A.fillVel == 0 then A.hold = ANIM.hold end
    elseif target < A.lead then
        A.lead = max(target, A.fill)
    end

    if gained > 0 then
        if not lentTo then WakeBar() end -- lent, the bar shows another bar's gains
        -- sqrt so a single mob kill still ripples, while a big turn-in gets the full splash.
        local intensity = min(1, (gained / mx / ANIM.bigGain) ^ 0.5)
        for _, v in ipairs(views) do
            v.liquid:Splash(intensity, A.fill * v.width, A.lead * v.width)
        end
    end

    -- Turn-in XP and the quest log change arrive as separate events in either order, so hold the
    -- orange where it is until the liquid reaches it (or give up, e.g. for an abandoned quest).
    if questDrop > 0 and A.wraps == 0 then
        local intensity = min(1, questDrop / mx / ANIM.bigGain)
        for _, v in ipairs(views) do
            local edge = A.fill * v.width
            v.liquid:Absorb(edge, edge + questBefore * v.width, intensity)
        end
        A.pourEnd = A.pourEnd or (A.fill + A.quest)
        A.pourTime = 1.5
    end

    animating = true
    RenderText(true)
end

local function ResetAnimation()
    A.ready = false
    Refresh()
end

--------------------------------------------------------------------------------
-- Test mode, so the animation can be tuned without grinding
--------------------------------------------------------------------------------

local function SimGain(amount)
    sim.cur = sim.cur + amount
    sim.rested = max(0, sim.rested - amount)
    while sim.cur >= sim.max do
        sim.cur = sim.cur - sim.max
        sim.level = sim.level + 1
        sim.max = floor(sim.max * 1.08)
    end
    Refresh()
end

local function StartSim()
    if sim then return end
    local level, cur, mx, quest, rested = GetData()
    if not level then -- secret right now: start from what the bar last showed
        level, cur, mx, quest, rested = max(T.level, 1), T.cur, T.max, T.quest, T.rested
    end
    sim = { level = level, cur = cur, max = mx, quest = quest, rested = rested }
end

--------------------------------------------------------------------------------
-- Position / lock
--------------------------------------------------------------------------------

local function ApplyPosition()
    local p = db.point
    bar:ClearAllPoints()
    bar:SetPoint(p[1], _G[p[2]] or UIParent, p[3], p[4], p[5])
end

local function SavePosition()
    local point, _, relPoint, x, y = bar:GetPoint()
    db.point = { point, "UIParent", relPoint, x, y }
end

local function ApplyLock()
    unlockFrame:SetShown(not db.locked)
    if db.locked then GameTooltip:Hide() end
    WakeBar()
end

local function ApplyScale()
    bar:SetScale(db.scale)
end

-- Everything that depends on a view's size; also runs live while the grip is dragged.
local function OnViewResized(v, w, h)
    v.width, v.height = w, h
    v.liquid:SetSize(w, h)
    v.liquid:Snap((v.fillOf and v.fillOf() or A.fill) * w)
    ApplyTextSize(v)
    ApplySegments(v)
    ApplyRounding(v)
    RenderBar()
end

local function ApplyTextAll()
    for _, v in ipairs(allViews) do ApplyTextSize(v) end
end

local function ApplySegmentsAll()
    for _, v in ipairs(allViews) do ApplySegments(v) end
end

local function ApplySize()
    db.width = min(MAX_WIDTH, max(MIN_WIDTH, db.width))
    db.height = min(MAX_HEIGHT, max(MIN_HEIGHT, db.height))
    bar:SetSize(db.width, db.height)
    OnViewResized(main, db.width, db.height)
end

bar:SetScript("OnSizeChanged", function(_, w, h)
    if w ~= main.width or h ~= main.height then OnViewResized(main, w, h) end
end)

grip:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" then return end
    -- Pin the top-left corner so the bar grows toward the cursor instead of around its anchor.
    local left, top = bar:GetLeft(), bar:GetTop()
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    bar:StartSizing("BOTTOMRIGHT")
end)

grip:SetScript("OnMouseUp", function()
    bar:StopMovingOrSizing()
    db.width, db.height = floor(bar:GetWidth() + 0.5), floor(bar:GetHeight() + 0.5)
    ApplySize()
    SavePosition()
end)

-- The default XP bar differs between clients; hide whichever of these exist. Forever has only
-- StatusTrackingBarManager, and its bar containers are listed on it rather than named.
local BLIZZARD_BARS = { "MainMenuExpBar", "StatusTrackingBarManager", "MainStatusTrackingBarContainer" }
local hookedBars, hiddenBars = {}, {}

local function BlizzardBars()
    local list, seen = {}, {}
    local function add(f)
        if type(f) == "table" and f.Hide and not seen[f] then
            seen[f] = true
            list[#list + 1] = f
        end
    end
    for _, name in ipairs(BLIZZARD_BARS) do add(_G[name]) end
    local manager = StatusTrackingBarManager
    if manager and type(manager.barContainers) == "table" then
        for _, container in ipairs(manager.barContainers) do add(container) end
    end
    return list
end

-- TESTING: return false -never hide the default bars. Can remove this whole block if satisfied. -Was: return not db.defaultBars
local function HideWanted()
    return false
end

local function ApplyBlizzardBar()
    for _, f in ipairs(BlizzardBars()) do
        if not hookedBars[f] then
            hookedBars[f] = true
            -- Remember what the game wanted shown, so turning the option off brings it back.
            hooksecurefunc(f, "Show", function(self)
                if HideWanted() then
                    hiddenBars[self] = true
                    self:Hide()
                end
            end)
            -- The modern UI and Edit Mode show these with SetShown(true) rather than Show.
            if f.SetShown then
                hooksecurefunc(f, "SetShown", function(self, shown)
                    if not HideWanted() then return end
                    hiddenBars[self] = shown or nil
                    if shown then self:Hide() end
                end)
            end
        end
        if HideWanted() then
            if f:IsShown() then hiddenBars[f] = true end
            f:Hide()
        elseif hiddenBars[f] then
            hiddenBars[f] = nil
            f:Show()
        end
    end
end

-- The default experience bar: the skin view, drawn over the game's own XP bar. The game's frames are
-- only read, never changed: the view's frame becomes a child of the XP bar, so it shows, hides, moves
-- and scales with it (Edit Mode included), and covers its fill from a higher frame level.

-- One of the game's status bars ("Experience" or "Reputation"): the frame whose visibility we follow
-- and the fill whose rect we cover. The game keeps them in StatusTrackingBarManager.barContainers[i]
-- .bars, each with a StatusBar, told apart by their index (the XP one also by its rested-XP parts).
-- Every container has its own bar of each kind, and the game shows each kind in whichever container
-- its priorities give it: on Forever a watched faction ("Show as Experience Bar") takes the main one
-- and XP moves up to the second. So the bar the game is showing wins; with none shown, current (the
-- one in use), else the first. onShow runs when the game shows one of them, as it does on moving the
-- kind to another container. Without the manager, the XP bar is MainMenuExpBar, which is both.
local gameBarHooked = {}

-- FlareUI (Forever) hides the game's status bars for good and draws its own, FlareUI_XPBar: two
-- StatusBar sections, Left and Right, each with info.kind saying what it shows ("xp", "rep", "honor"
-- or "pet") and Text, its own text. XP is the left one whenever it shows; reputation moves between
-- them. A hidden section keeps its old info, so shown sections come first. In Edit Mode its sections
-- show samples with no kind, and the view stays where it was. Our frames on it (views) follow its
-- fade, as FlareUI lets the mouse through a faded bar (alphaHooked: the bar whose SetAlpha is hooked).
local Flare = { kinds = { Experience = "xp", Reputation = "rep" }, sections = {},
                views = setmetatable({}, { __mode = "k" }) }

function Flare.Bar()
    local f = _G.FlareUI_XPBar
    if type(f) == "table" and type(f.Left) == "table" and type(f.Right) == "table" and f.Left.IsShown
        and f.Right.IsShown then
        return f
    end
end

function Flare.Faded(flare)
    return (flare:GetAlpha() or 1) <= 0.05
end

-- FlareUI's Bubbles: dividers drawn on the section itself, each a dark line with a light one beside
-- it (section.Bubbles[i] = { dark, light }), so the liquid over the section covers them. A view on a
-- section draws the same lines where FlareUI has them, over the liquid and under the text; on any
-- other bar, none. Runs with the view's once-a-second check.
Flare.BUBBLE_COLOURS = { { 0, 0, 0, 0.85 }, { 1, 1, 1, 0.28 } }

function Flare.MirrorBubbles(v, target)
    local source = Flare.sections[target] and type(target.Bubbles) == "table" and target.Bubbles
    local lines = v.flareBubbles
    if not (source or lines) then return end
    lines = lines or {}
    v.flareBubbles = lines
    local n = 0
    for _, pair in ipairs(source or {}) do
        for i, tex in ipairs(type(pair) == "table" and pair or {}) do
            if type(tex) == "table" and tex.IsShown and tex:IsShown() then
                local _, _, _, x = tex:GetPoint(1)
                if type(x) == "number" then
                    n = n + 1
                    local line = lines[n]
                    if not line then
                        line = v.frame:CreateTexture(nil, "ARTWORK", nil, 7)
                        if v.rounded then
                            line:AddMaskTexture(v.masks[1].left)
                            line:AddMaskTexture(v.masks[1].right)
                        end
                        lines[n] = line
                    end
                    local c = Flare.BUBBLE_COLOURS[i] or Flare.BUBBLE_COLOURS[1]
                    line:SetColorTexture(c[1], c[2], c[3], c[4])
                    line:ClearAllPoints()
                    line:SetPoint("TOPLEFT", v.frame, "TOPLEFT", x, 0)
                    line:SetPoint("BOTTOMLEFT", v.frame, "BOTTOMLEFT", x, 0)
                    line:SetWidth(tex:GetWidth())
                    line:Show()
                end
            end
        end
    end
    for i = n + 1, #lines do lines[i]:Hide() end
end

function Flare.Section(flare, kind, current, onShow)
    Flare.hooked = Flare.hooked or {}
    if Flare.alphaHooked ~= flare then
        Flare.alphaHooked = flare
        hooksecurefunc(flare, "SetAlpha", function(f)
            if f ~= Flare.alphaHooked then return end
            local faded = Flare.Faded(f)
            for frame in pairs(Flare.views) do
                if Flare.sections[frame:GetParent()] then frame:EnableMouse(not faded) end
            end
        end)
    end
    local wanted, kept, hidden = Flare.kinds[kind], nil, nil
    -- Both kinds share the two sections, so each kind hooks them for itself. FlareUI shows each
    -- section again on every update; only a change in what it shows needs the bars moved (the
    -- once-a-second check follows sizes). hooked[kind][s] is the kind s showed last.
    local hooked = Flare.hooked[kind] or {}
    Flare.hooked[kind] = hooked
    for _, s in ipairs({ flare.Left, flare.Right }) do
        Flare.sections[s] = true
        if hooked[s] == nil then
            hooksecurefunc(s, "Show", function(self)
                local now = type(self.info) == "table" and self.info.kind or false
                if hooked[self] ~= now then
                    hooked[self] = now
                    onShow()
                end
            end)
        end
        hooked[s] = type(s.info) == "table" and s.info.kind or false
        local info = type(s.info) == "table" and s.info
        if info and info.kind == wanted then
            if s:IsShown() then return s, s end
            hidden = hidden or s
        elseif info and info.kind == nil and s == current then
            kept = s
        end
    end
    local s = kept or hidden
    if s then return s, s end
end

local function GameBar(kind, current, onShow)
    local flare = Flare.Bar()
    if flare then return Flare.Section(flare, kind, current, onShow) end
    -- Some other FlareUI_XPBar than we know: the game's bars are hidden under it all the same.
    if _G.FlareUI_XPBar then return end
    local manager = StatusTrackingBarManager
    if manager and type(manager.barContainers) == "table" then
        local enum = StatusTrackingBarInfo and StatusTrackingBarInfo.BarsEnum
        local wanted = enum and enum[kind]
        local first, inUse, shown
        for _, container in ipairs(manager.barContainers) do
            if type(container.bars) == "table" then
                for index, b in pairs(container.bars) do
                    local fill = type(b) == "table" and b.StatusBar
                    if fill and ((wanted and (index == wanted or b.barIndex == wanted))
                        or (kind == "Experience" and (b.ExhaustionTick or b.ExhaustionLevelFillBar))) then
                        if not gameBarHooked[b] then
                            gameBarHooked[b] = true
                            hooksecurefunc(b, "Show", onShow)
                        end
                        first = first or b
                        if b == current then inUse = b end
                        if not shown and b:IsShown() then shown = b end
                        break
                    end
                end
            end
        end
        local b = shown or inUse or first
        if b then return b, b.StatusBar end
        return
    end
    if kind == "Experience" and MainMenuExpBar then return MainMenuExpBar, MainMenuExpBar end
end

local ApplySkin

local function DefaultXPBar()
    return GameBar("Experience", skinTarget, function() if SkinWanted() then ApplySkin() end end)
end

-- What the game has, for when the XP bar is not found: each container's bars and their parts.
local function DescribeBars()
    local flare = Flare.Bar()
    if flare then
        local kinds = {}
        for _, s in ipairs({ flare.Left, flare.Right }) do
            local info = type(s.info) == "table" and s.info
            kinds[#kinds + 1] = tostring(info and info.kind or "nothing") .. (s:IsShown() and "" or " (hidden)")
        end
        return "FlareUI's XP bar shows " .. table.concat(kinds, " and ")
    end
    if _G.FlareUI_XPBar then return "FlareUI's XP bar is not as expected" end
    local manager = StatusTrackingBarManager
    if not (manager and type(manager.barContainers) == "table") then
        return "no StatusTrackingBarManager.barContainers, no MainMenuExpBar"
    end
    local out = {}
    for i, container in ipairs(manager.barContainers) do
        local bars = {}
        for index, b in pairs(type(container.bars) == "table" and container.bars or {}) do
            local parts = {}
            if type(b) == "table" then
                for k, v in pairs(b) do
                    if type(k) == "string" and type(v) == "table" and k:match("^%u") then parts[#parts + 1] = k end
                end
                if b.barIndex then parts[#parts + 1] = "barIndex=" .. tostring(b.barIndex) end
            end
            table.sort(parts)
            bars[#bars + 1] = tostring(index) .. "(" .. table.concat(parts, " ") .. ")"
        end
        out[#out + 1] = "container " .. i .. ": " .. (#bars > 0 and table.concat(bars, ", ") or "no bars")
    end
    return table.concat(out, "; ")
end

local STRATA_ORDER = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6,
                       FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }

-- Whether f is one of our views' frames. Our XP and reputation views can sit on the same bar
-- (FlareUI's two sections share one), and neither may count the other's frames as the bar's.
local function IsOurView(f)
    for _, v in ipairs(allViews) do
        if v.frame == f then return true end
    end
    return false
end

-- The highest strata and frame level in the game's frames around its XP bar (from the topmost parent
-- below UIParent), skipping ours, so the text can go above the segment lines and end caps there.
local function TopOfBarArt(target)
    local root = target
    while root:GetParent() and root:GetParent() ~= UIParent do root = root:GetParent() end
    local strata, level = root:GetFrameStrata(), root:GetFrameLevel()
    local function visit(f, depth)
        if IsOurView(f) or depth > 6 then return end
        local s, l = f:GetFrameStrata(), f:GetFrameLevel()
        if (STRATA_ORDER[s] or 0) > (STRATA_ORDER[strata] or 0) then
            strata, level = s, l
        elseif s == strata and l > level then
            level = l
        end
        for _, child in ipairs({ f:GetChildren() }) do visit(child, depth + 1) end
    end
    visit(root, 0)
    return strata, level, root
end

local function OpenSettingsOnRightClick(_, button)
    if button == "RightButton" then ns.Core.OpenSettings() end
end

-- The default bar's tooltip: everything the separate bar shows around itself, which the default bar
-- has no room for. Quest and rested XP take the theme's text colours, as on the separate bar.
local function TooltipRow(label, value)
    GameTooltip:AddDoubleLine(label, value, 1, 0.82, 0, 1, 1, 1)
end

local function ShowXPTooltip(frame)
    if not db.defaultTooltip then return end
    -- At the mouse cursor on the Standalone Bar, above the game's bar.
    GameTooltip:SetOwner(frame, frame == bar and "ANCHOR_CURSOR_LEFT" or "ANCHOR_TOP")
    GameTooltip:AddLine("Level " .. T.level, 1, 1, 1)
    if maxed then
        GameTooltip:AddLine("Max Level", 1, 0.82, 0)
    else
        local pct = function(xp) return Round1(xp / T.max * 100) .. "%" end
        TooltipRow("Experience", FormatNumber(T.cur) .. " / " .. FormatNumber(T.max) .. " (" .. pct(T.cur) .. ")")
        TooltipRow("Remaining", FormatNumber(T.max - T.cur))
        if T.quest > 0 then
            TooltipRow("Completed quests", string.format("|cFF%s%s|r (%s XP)", theme.questText, pct(T.quest),
                FormatNumber(T.quest)))
        end
        TooltipRow("Rested", T.rested > 0
            and string.format("|cFF%s%s|r (%s XP)", theme.restedText, pct(T.rested), FormatNumber(T.rested))
            or "None")
    end
    if cdb and cdb.startTime then
        local stats = SessionStats(T.cur, T.max)
        GameTooltip:AddLine(" ")
        if maxed then
            TooltipRow("Time played", stats.played)
        else
            TooltipRow("Time this level", stats.levelTime)
        end
        TooltipRow("Time this session", stats.session)
        if not maxed then
            TooltipRow("Leveling in", stats.toLevel)
            TooltipRow("XP per hour", stats.hourly)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Right-click for settings", 0.62, 0.62, 0.62)
    if ns.RepToggle then ns.RepToggle.AddHint(frame) end
    GameTooltip:Show()
end

-- The skin view is made the first time it is needed, so players who never use it pay nothing for it.
local function SkinView()
    if skin then return skin end
    local frame = CreateFrame("Frame", "SmoothExperienceBarDefaultFrame", UIParent)
    frame:SetSize(barWidth, barHeight)
    frame:Hide()
    frame:EnableMouse(true)
    frame:SetScript("OnMouseUp", OpenSettingsOnRightClick)
    frame:SetScript("OnEnter", ShowXPTooltip)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    skin = NewView(frame, barWidth, barHeight, true)
    frame:SetScript("OnSizeChanged", function(_, w, h)
        if w ~= skin.width or h ~= skin.height then OnViewResized(skin, w, h) end
    end)
    skin.liquid:SetOptions(db)
    ApplyTheme()
    ApplyRounding(skin)
    ApplyTextSize(skin)
    skin.liquid:SetRested(T.rested > 0)
    return skin
end

-- The game's own text on its XP bar: Forever shows it with Status Text set to always show (and on
-- hover), Era and Anniversary with Always Show XP Text, and it then sits under the default bar's XP as
-- a second copy. Faded out while the default bar shows its XP, and back as it was otherwise. The
-- game's XP text is known by where it is (Forever's OverlayFrame.Text, the bar's TextString, Era's
-- MainMenuBarExpText on another frame). Any other text under the XP bar, in case Forever keeps it
-- elsewhere, is faded only while it reads like XP numbers ("3,582 / 27,216"), so other addons' text
-- there is left alone. Only alpha is changed, which the game does not use for these. The same goes
-- for the reputation bar's text. Each bar keeps its own state: list ({ fs, known }) and muted (the
-- texts it has faded). FlareUI's sections carry XP or reputation by turns, so both bars can fade the
-- same text for a moment as they swap: textFades.by counts the bars fading each text, and its alpha
-- from before the first (textFades.alpha) comes back when the last lets go.
local xpTexts = { list = {}, muted = {} }
local textFades = { by = {}, alpha = {} }

-- Our own views on the bar, and their text, are left out.
local function FindGameTexts(target)
    local list, seen = {}, {}
    local function add(fs, known)
        if type(fs) == "table" and fs.GetObjectType and fs:GetObjectType() == "FontString" and not seen[fs] then
            seen[fs] = true
            list[#list + 1] = { fs = fs, known = known }
        end
    end
    add(target.OverlayFrame and target.OverlayFrame.Text, true)
    add(target.TextString, true)
    if target == MainMenuExpBar then add(MainMenuBarExpText, true) end
    if Flare.sections[target] then add(target.Text, true) end
    local function visit(f, depth)
        if IsOurView(f) or depth > 3 then return end
        for _, r in ipairs({ f:GetRegions() }) do add(r, false) end
        for _, child in ipairs({ f:GetChildren() }) do visit(child, depth + 1) end
    end
    visit(target, 0)
    return list
end

-- XP numbers: digits, a slash, digits. A secret text (Forever, XP in combat) can only be the XP.
local function LooksLikeXP(fs)
    local text = fs:GetText()
    if Secret(text) then return true end
    return type(text) == "string" and text:find("%d%s*/%s*%d") ~= nil
end

local function MuteGameTexts(state, on)
    local muted, fadedBy, alphaBefore = state.muted, textFades.by, textFades.alpha
    for _, entry in ipairs(state.list) do
        local fs = entry.fs
        if on and (entry.known or LooksLikeXP(fs)) then
            if not muted[fs] then
                muted[fs] = true
                if not fadedBy[fs] then alphaBefore[fs] = fs:GetAlpha() end
                fadedBy[fs] = (fadedBy[fs] or 0) + 1
            end
            if fs:GetAlpha() ~= 0 then fs:SetAlpha(0) end
        elseif muted[fs] then
            muted[fs] = nil
            fadedBy[fs] = fadedBy[fs] - 1
            if fadedBy[fs] == 0 then
                fs:SetAlpha(alphaBefore[fs])
                fadedBy[fs], alphaBefore[fs] = nil, nil
            end
        end
    end
end

-- Puts a skin view over a game bar's fill: a child of the bar, so it shows, hides, moves and scales
-- with it (Edit Mode included), above the fill, and its text above the game's art there. Returns
-- the strata and level the text went above and the topmost frame that art was found under.
local function AttachView(v, target, fill)
    local frame = v.frame
    frame:SetParent(target)
    frame:SetFrameStrata(fill:GetFrameStrata())
    -- FlareUI's border is one level above its sections and its pip (between the two) a little
    -- higher. The view goes one level above the section's own fill: under the pip, but level with
    -- the border, as there is no level between the two.
    local flare = Flare.sections[target]
    frame:SetFrameLevel(fill:GetFrameLevel() + (flare and 1 or 10))
    if flare then
        Flare.views[frame] = true
        frame:EnableMouse(not Flare.Faded(target:GetParent()))
    else
        frame:EnableMouse(true)
    end
    frame:SetScale(1)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
    local strata, level, root = TopOfBarArt(target)
    -- so the particles can be seen over all bar textures on the default bars; text still on top.
    local top = min(9990, max(level, frame:GetFrameLevel()) + 10)
    v.moteFrame:SetFrameStrata(strata)
    v.moteFrame:SetFrameLevel(top)
    v.textFrame:SetFrameStrata(strata)
    v.textFrame:SetFrameLevel(top + 5)
    return strata, level, root
end

-- The game's end caps (the gryphons or wyverns beside the action bars). A status bar placed above
-- the action bars, as the second one is, has its ends under them. Each is { region, trim }: trim is
-- how far in from the region's inner edge (the side towards the bars) its art stops, in the
-- region's units. Forever's caps are Edit Mode frames (they have a Selection) with empty space on
-- their inner side: their Edit Mode selection stops 34 short of the inner edge, but the gryphon's
-- beak curls out past it at the height of the bars above the action bars, to about 23 short, as
-- measured in game. Era and Anniversary's are textures, also under the older names.
local FOREVER_CAP_TRIM = 20

local function EndCaps()
    local list = {}
    local caps = MainActionBar and MainActionBar.EndCaps
    if type(caps) == "table" then
        for _, cap in ipairs({ caps.LeftEndCap or false, caps.RightEndCap or false }) do
            if cap then
                local frame = cap.GetObjectType and cap:GetObjectType() ~= "Texture"
                list[#list + 1] = { region = cap, trim = frame and cap.Selection and FOREVER_CAP_TRIM or 0 }
            end
        end
    end
    for _, cap in ipairs({ MainMenuBarLeftEndCap or false, MainMenuBarRightEndCap or false }) do
        if cap then list[#list + 1] = { region = cap, trim = 0 } end
    end
    return list
end

local CAP_PAD = 10 -- space between the art and the text

-- How far the game's end caps reach over the left and right ends of region, in its own units.
local function EndCapInsets(region)
    local s = region:GetEffectiveScale()
    local l, r, b, t = region:GetLeft(), region:GetRight(), region:GetBottom(), region:GetTop()
    if not (l and r and b and t) or Secret(l, r, b, t) then return 0, 0 end
    l, r, b, t = l * s, r * s, b * s, t * s
    local mid, insetL, insetR = (l + r) / 2, 0, 0
    for _, entry in ipairs(EndCaps()) do
        local cap = entry.region
        if type(cap) == "table" and cap.IsVisible and cap:IsVisible() then
            local owner = cap.GetEffectiveScale and cap or cap:GetParent()
            local cs = owner:GetEffectiveScale()
            local cl, cr, cb, ct = cap:GetLeft(), cap:GetRight(), cap:GetBottom(), cap:GetTop()
            if cl and cr and cb and ct and not Secret(cl, cr, cb, ct) then
                cl, cr, cb, ct = cl * cs, cr * cs, cb * cs, ct * cs
                local left, trim = (cl + cr) / 2 < mid, entry.trim * cs
                -- Where the art ends on the side towards the bar.
                if left then cr = cr - trim else cl = cl + trim end
                if cr > l and cl < r and ct > b and cb < t then
                    if left then
                        insetL = max(insetL, cr - l)
                    else
                        insetR = max(insetR, r - cl)
                    end
                end
            end
        end
    end
    -- Never more than a third of the bar each, whatever the caps' frames say.
    local third = (r - l) / 3
    insetL, insetR = min(insetL, third), min(insetR, third)
    return insetL > 0 and floor(insetL / s + CAP_PAD + 0.5) or 0, insetR > 0 and floor(insetR / s + CAP_PAD + 0.5) or 0
end

-- Moves a skin view's left and right text clear of the end caps over the fill it covers.
local function FitTextToCaps(v, fill)
    local l, r = EndCapInsets(fill)
    if l ~= (v.insetL or 0) or r ~= (v.insetR or 0) then
        v.insetL, v.insetR = l, r
        ApplyTextSize(v)
    end
end

-- Takes a skin view off its game bar, back to UIParent and hidden.
local function DetachView(v)
    v.frame:Hide()
    v.frame:ClearAllPoints()
    v.frame:SetParent(UIParent)
    v.frame:EnableMouse(true)
end

local function Unskin()
    if not skinTarget then return end
    MuteGameTexts(xpTexts, false)
    xpTexts.list = {}
    skinTarget, skinFill = nil, nil
    DetachView(skin)
end

-- Runs on login, when either bar option changes and every second while it is on, so the skin view
-- follows the game swapping or resizing its XP bar. verbose reports in chat why it could not be drawn.
function ApplySkin(verbose)
    ApplyBlizzardBar()
    if not SkinWanted() then
        Unskin()
        ShowViews()
        return
    end
    local target, fill = DefaultXPBar()
    if not target then
        Unskin()
        ShowViews()
        if verbose then Print("Could not find the default experience bar: " .. DescribeBars()) end
        return
    end
    local w, h = fill:GetWidth(), fill:GetHeight()
    if w < 1 or h < 1 then
        if verbose then Print("The default experience bar is not laid out yet; trying again every second.") end
        return
    end
    local v = SkinView()
    local frame = v.frame
    local root
    if target ~= skinTarget or fill ~= skinFill then
        MuteGameTexts(xpTexts, false)
        xpTexts.list = FindGameTexts(target)
        skinTarget, skinFill = target, fill
        root = select(3, AttachView(v, target, fill))
        ShowViews()
    end
    if w ~= v.width or h ~= v.height then frame:SetSize(w, h) end
    -- Every second too: Edit Mode can move the bar under the end caps or out from under them.
    FitTextToCaps(v, fill)
    Flare.MirrorBubbles(v, target)
    -- Every second too, in case the game shows its text again some other way.
    MuteGameTexts(xpTexts, SkinHidesGameText())
    if root then
        RenderBar()
        UpdateSessionTexts()
        RenderText(true)
    end
end

bar:SetScript("OnDragStart", function(self)
    if not db.locked then self:StartMoving() end
end)

bar:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SavePosition()
end)

--------------------------------------------------------------------------------
-- API for the settings page
--------------------------------------------------------------------------------

local Core = {}
ns.Core = Core

local openAfterCombat = false

-- The settings panel cannot be opened safely in combat, so wait for it to end.
function Core.OpenSettings()
    if InCombatLockdown() then
        if not openAfterCombat then
            openAfterCombat = true
            bar:RegisterEvent("PLAYER_REGEN_ENABLED")
            DEFAULT_CHAT_FRAME:AddMessage("|cffa070ffSmoothXP|r Settings will open after combat.")
        end
        return true
    end
    return ns.Options.Open()
end

bar:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then Core.OpenSettings() end
end)

bar:SetScript("OnEnter", function(self)
    hovered = true
    fader:Show()
    if db.locked then
        -- Lent to another bar (reputation): its tooltip.
        if lentTo then
            if lentTo.Tooltip then lentTo.Tooltip(self) end
        else
            ShowXPTooltip(self)
        end
        return
    end
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR_LEFT")
    GameTooltip:AddLine("Smooth Experience Bar")
    GameTooltip:AddLine("Drag to move", 1, 1, 1)
    GameTooltip:AddLine("Drag the corner to resize", 1, 1, 1)
    GameTooltip:AddLine("Right-click for settings", 1, 1, 1)
    GameTooltip:Show()
end)

bar:SetScript("OnLeave", function()
    hovered = false
    WakeBar()
    GameTooltip:Hide()
end)

-- Theme picker hover: the menu reports which option the mouse enters but not when it closes, so
-- watch for the close and go back to the saved theme if nothing was picked.
local previewWatch

local function EndThemePreview()
    if previewWatch then
        previewWatch:Cancel()
        previewWatch = nil
    end
    if previewTheme then
        previewTheme = nil
        ApplyTheme()
        RenderText(true)
    end
end

function Core.PreviewTheme(key)
    if not (Menu and Menu.GetManager) or not ns.Themes.list[key] then return end
    previewTheme = key ~= db.theme and key or nil
    WakeBar()
    ApplyTheme()
    RenderText(true)
    if not previewWatch then
        previewWatch = C_Timer.NewTicker(0.1, function()
            if not Menu.GetManager():IsAnyMenuOpen() then EndThemePreview() end
        end)
    end
end

local function ApplySkinTexts()
    RenderSkinTexts()
    if skinTarget then MuteGameTexts(xpTexts, SkinHidesGameText()) end
end

-- The choices for the default bar's Left, Centre and Right: { key, name } in menu order.
function Core.SkinSlots()
    local list = {}
    for _, slot in ipairs(SKIN_SLOTS) do list[#list + 1] = { key = slot.key, name = slot.name } end
    return list
end

-- Only the quest and rested colours, so the liquid carries on undisturbed while the player drags in the picker.
local function ApplyCustomColours()
    theme = ns.Themes.WithCustomColours(baseTheme, db)
    for _, v in ipairs(views) do
        v.theme = ns.Themes.WithCustomColours(v.baseTheme, db)
        ApplySegmentColours(v)
        v.liquid:SetSegmentColours(v.theme)
    end
    RenderBar()
    RenderText(true)
end

-- The colour a segment ("quest" or "rested") or the text ("text") has now, the usual one or the player's own.
function Core.CurrentColour(what)
    local c = what == "text" and ns.Themes.TextColour(db) or theme[what]
    return c[1], c[2], c[3]
end

local SETTING_APPLY = {
    bgOpacity = ApplyOpacity,
    fgOpacity = ApplyOpacity,
    customQuestColor = ApplyCustomColours,
    questColor = ApplyCustomColours,
    customRestedColor = ApplyCustomColours,
    restedColor = ApplyCustomColours,
    theme = function()
        previewTheme = nil -- picked from the menu: the saved theme takes over
        ApplyTheme()
        RenderText(true)
    end,
    scale = ApplyScale,
    width = ApplySize,
    height = ApplySize,
    locked = ApplyLock,
    showMaxLevel = function() Refresh() end,
    standaloneBar = function()
        ShowViews()
        RenderBar()
        UpdateSessionTexts()
    end,
    -- Says in chat why the default bar could not be drawn, when it is newly turned on.
    defaultBars = function()
        ApplySkin(SkinWanted() and not skinTarget)
        ShowViews()
        RenderBar()
        UpdateSessionTexts()
    end,
    defaultLeft = ApplySkinTexts,
    defaultCentre = ApplySkinTexts,
    defaultRight = ApplySkinTexts,
    defaultLabels = ApplySkinTexts,
    questBar = RenderBar,
    restedBar = RenderBar,
    trackedQuestsOnly = function() QueueQuestScan(true) end,
    defaultTooltip = function()
        if GameTooltip:IsOwned(bar) or (skin and GameTooltip:IsOwned(skin.frame)) then GameTooltip:Hide() end
    end,
    showLevelText = UpdateSessionTexts,
    showXPText = UpdateSessionTexts,
    showPctText = UpdateSessionTexts,
    showLevelTime = UpdateSessionTexts,
    showSessionTime = UpdateSessionTexts,
    showXPHour = UpdateSessionTexts,
    showQuestRested = UpdateSessionTexts,
    font = ApplyTextAll,
    fontOutline = ApplyTextAll,
    textColor = function()
        for _, v in ipairs(allViews) do ApplyTextColour(v) end
    end,
    waves = ApplyLiquidOptions,
    bubbles = ApplyLiquidOptions,
    sparkles = ApplyLiquidOptions,
    ambient = ApplyLiquidOptions,
    lightning = ApplyLiquidOptions,
    glass = ApplyLiquidOptions,
    rounding = ApplyRoundingAll,
    segments = ApplySegmentsAll,
}
SETTING_APPLY.customTextColor = SETTING_APPLY.textColor
-- Each text line's size settings, on either bar.
for _, spec in ipairs(TEXTS) do
    if spec.sizeKey then SETTING_APPLY[spec.sizeKey] = ApplyTextAll end
    if spec.skinSizeKey then SETTING_APPLY[spec.skinSizeKey] = ApplyTextAll end
end

-- Any change shows a faded bar again, so the change can be seen.
function Core.OnSettingChanged(key)
    local apply = SETTING_APPLY[key]
    if apply then apply() end
    WakeBar()
end

local function CopyValue(v)
    return type(v) == "table" and { unpack(v) } or v
end

function Core.ResetPosition()
    db.point = CopyValue(DEFAULTS.point)
    db.width, db.height, db.scale = DEFAULTS.width, DEFAULTS.height, DEFAULTS.scale
    ApplyScale()
    ApplySize()
    ApplyPosition()
end

-- Other bars' hooks (Reputation.lua). Validators take a profile and return the values to correct in it (each
-- setting of theirs it has that is not one they know, set back to its default): at load and when copying one.
-- onLoaded and onWorld run after this file's own ADDON_LOADED and PLAYER_ENTERING_WORLD handling, so they never
-- depend on which frame the client hands the event to first.
local validators, onLoaded, onWorld = {}, {}, {}

validators[1] = function(profile)
    local fixed = {}
    for _, key in ipairs({ "customQuestColor", "customRestedColor", "customTextColor" }) do
        if profile[key] ~= nil and type(profile[key]) ~= "boolean" then fixed[key] = DEFAULTS[key] end
    end
    for _, key in ipairs({ "questColor", "restedColor", "textColor" }) do
        local hex = profile[key]
        if hex ~= nil and hex ~= "" and not ns.Themes.ParseHex(hex) then fixed[key] = DEFAULTS[key] end
    end
    return fixed
end

local function Validated(profile)
    local out = {}
    for _, fn in ipairs(validators) do
        for k, v in pairs(fn(profile)) do out[k] = v end
    end
    return out
end

-- Profiles: every character's settings, keyed "Name - Realm", or "First Last - Ruleset" on Forever.
-- oldKeys holds Forever's keys from before surnames, which are kept but not listed.
local profiles, profileKey, oldKeys
-- The whole account's saved table (SmoothExperienceBarDB), and whether the account had the addon before this
-- login: for what is noted once per account, such as the What's New window (WhatsNew.lua).
local account, accountKnown

function Core.Account()
    return account
end

function Core.AccountKnown()
    return accountKnown
end

-- Forever has no realms: names are unique across the region, and a character plays under a
-- ruleset. GetRealmName there gave a server name, and "" since build 71037, so the ruleset names the
-- character instead.
local function RulesetName()
    local active, rules = C_GameRules and C_GameRules.IsGameRuleActive, Enum and Enum.GameRule
    if not (active and rules) then return end
    local function on(rule) return rule ~= nil and active(rule) end
    if on(rules.HardcoreRuleset) then return "Hardcore" end
    local rp, pvp = on(rules.RPRuleset), on(rules.PvPRuleset)
    if rp and pvp then return "RP-PVP" end
    if rp then return "RP" end
    if pvp then return "PVP" end
    return "Normal"
end

-- This character's key. With a surname (Forever), also what its key from before surnames starts with, and
-- the realm that key ends with if the client still gives one.
local function CharacterKeys()
    local name, surname = UnitName("player")
    name = name or "Unknown"
    local realm = GetRealmName()
    if realm == "" then realm = nil end
    local prefix = name .. " - "
    if type(surname) ~= "string" or surname == "" then return prefix .. (realm or "Unknown") end
    local consts = Constants and Constants.CharacterNameSeparatorConsts
    local sep = consts and consts.CHARACTERNAME_SURNAME_SEPARATOR or " "
    return name .. sep .. surname .. " - " .. (RulesetName() or realm or "Unknown"), prefix, realm
end

-- A character's profile from before surnames (Forever). Without a realm it is the one old profile with the
-- character's first name; with several there is no telling which is theirs.
local function OldProfile(prefix, realm)
    if realm then return profiles[prefix .. realm] end
    local found
    for key in pairs(oldKeys) do
        if profiles[key] and key:sub(1, #prefix) == prefix then
            if found then return end
            found = profiles[key]
        end
    end
    return found
end

function Core.ProfileKey()
    return profileKey
end

-- Other characters' profiles, sorted, for the settings page.
function Core.OtherProfiles()
    local keys = {}
    for key in pairs(profiles or {}) do
        if key ~= profileKey and not (oldKeys and oldKeys[key]) then keys[#keys + 1] = key end
    end
    table.sort(keys)
    return keys
end

-- Stands for the custom Default Profile in the settings page's list. No character key can match it.
Core.DEFAULT_PROFILE = "*default"

-- Removes another character's saved profile.
function Core.DeleteProfile(key)
    if key == profileKey or not profiles[key] then return end
    profiles[key] = nil
    DEFAULT_CHAT_FRAME:AddMessage("|cffa070ffSmoothXP|r Deleted the profile for " .. key .. ".")
end

-- Copy another profile's settings onto this character. Everything but the position goes through
-- its settings control, so the page and the bar follow as if the player had set each one.
function Core.CopyProfile(key)
    local isDefault = key == Core.DEFAULT_PROFILE
    -- DEFAULTS already has the custom default laid over it (ProfileDefault.lua).
    local src
    if isDefault then src = DEFAULTS else src = profiles[key] end
    if not src then return end
    db.point = CopyValue(src.point or DEFAULTS.point)
    ApplyPosition()
    local values = setmetatable({}, { __index = src })
    for setting in pairs(SKIN_TEXTS) do values[setting] = ValidSlot(src, setting) end
    for k, v in pairs(Validated(src)) do values[k] = v end
    ns.Options.SetAll(values)
    DEFAULT_CHAT_FRAME:AddMessage("|cffa070ffSmoothXP|r Copied settings from " .. (isDefault and "the Default Profile" or key) .. ".")
end

function Core.ResetSession()
    ResetSession()
    UpdateSessionTexts()
end

-- Preview animations on simulated XP: "gain", "turnin", "level", "multi", "quest", "rested" or "off".
function Core.Test(kind, amount)
    if kind == "off" then
        sim = nil
        ResetAnimation()
        return
    end
    StartSim()
    if kind == "level" then
        SimGain(sim.max - sim.cur + floor(sim.max * 0.25))
    elseif kind == "multi" then
        SimGain(floor(sim.max * 2.5))
    elseif kind == "quest" then
        sim.quest = sim.quest + floor(sim.max * 0.05)
        Refresh()
    elseif kind == "turnin" then
        -- Completes a quest first if there is nothing to hand in, then turns it in a moment later.
        if sim.quest <= 0 then
            sim.quest = floor(sim.max * 0.05)
            Refresh()
            C_Timer.After(0.6, function() if sim then Core.Test("turnin") end end)
            return
        end
        local q = sim.quest
        sim.quest = 0
        SimGain(q)
    elseif kind == "rested" then
        sim.rested = sim.rested + floor(sim.max * 0.1)
        Refresh()
    else
        SimGain(amount or floor(sim.max * 0.08))
    end
end

--------------------------------------------------------------------------------
-- API for the setup wizard
--------------------------------------------------------------------------------

function Core.Defaults()
    return DEFAULTS
end

function Core.Get(key)
    return db[key]
end

-- The fonts this client has, for the settings page: { key = font object name, name = label }.
function Core.Fonts()
    local list, seen = {}, {}
    for _, key in ipairs(FONT_OBJECTS) do
        local file = FontFile(key)
        local id = file and file:upper()
        if id and not seen[id] then
            seen[id] = true
            local stem = id:match("([^\\/]+)%.%w+$") or id
            list[#list + 1] = { key = key, name = FONT_NAMES[stem] or (stem:sub(1, 1) .. stem:sub(2):lower()) }
        end
    end
    return list
end

-- Through the settings control where there is one, so the settings page follows.
function Core.SetSetting(key, value)
    if not (ns.Options.Set and ns.Options.Set(key, value)) then
        db[key] = value
        Core.OnSettingChanged(key)
    end
end

-- A live bar for a preview, on parent: look "bar" is the separate bar, "skin" the bar over the game's
-- own, at width x height if given. It shows the same XP as the real bars (the wizard plays /seb test
-- gains on them).
function Core.NewPreview(parent, look, width, height)
    local skinned = look == "skin"
    local w, h = width or (skinned and 571 or 600), height or (skinned and 13 or 30)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(w, h)
    local v = NewView(frame, w, h, skinned)
    v.preview = true
    if not skinned then v.textMode = "none" end
    v.liquid:SetOptions(db)
    v.liquid:SetRested(T.rested > 0)
    v.liquid:Snap(A.fill * w)
    ApplyTheme()
    ApplyRounding(v)
    ApplyTextSize(v)
    ApplySegments(v)
    UpdateSessionTexts()
    RenderText(true)
    return v
end

-- A preview's own theme, effect settings (rounding included) and, for the separate bar, its lines
-- ("all" or "none").
function Core.StylePreview(v, themeKey, opts, textMode)
    v.themeKey = themeKey
    if opts ~= v.opts then
        v.opts = opts
        v.liquid:SetOptions(opts or db)
    end
    if not v.skinned then v.textMode = textMode or "none" end
    ApplyTheme()
    ApplyRounding(v)
    UpdateSessionTexts()
    RenderText(true)
end

-- Setup state: db.setupPending while the wizard is still to be done, db.setupSnoozed after Ask Me
-- Later until the next login. how: "later", "skip" or "done".
function Core.SetupWanted()
    return db.setupPending and not db.setupSnoozed
end

function Core.EndSetup(how)
    db.setupPending = how == "later" or nil
    db.setupSnoozed = how == "later" or nil
    if how ~= "later" then db.setupNew = nil end
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------

local questScanQueued = false

local function ScanQuests()
    questScanQueued = false
    local scan = ScanQuestXP()
    -- Quests counted before and now left out as untracked leave without a turn-in: their XP comes
    -- off what the bar last showed, so Refresh only sees quests handed in or abandoned as a drop,
    -- and off the end of a turn-in pour, so the orange can shrink during one.
    local untrackedXP = 0
    for key, xp in pairs(questsCounted) do
        if scan.untracked[key] then untrackedXP = untrackedXP + xp end
    end
    questXP, questsCounted = scan.total, scan.counted
    if untrackedXP > 0 and not sim and A.ready then
        T.quest = max(0, T.quest - untrackedXP)
        if A.pourEnd then A.pourEnd = max(A.fill, A.pourEnd - untrackedXP / T.max) end
    end
    Refresh()
end

-- watchChanged: the tracked quests or the setting changed, which our own scans never cause.
function QueueQuestScan(watchChanged)
    if questScanQueued or (not watchChanged and GetTime() < ignoreQuestUpdatesUntil) then return end
    questScanQueued = true
    C_Timer.After(0.25, ScanQuests)
end

-- Up to 1.3 the bars were two checkboxes, Show Separate Bar and Use Default Experience Bar, and the
-- default bar's time this level followed the separate bar's Time This Level. Neither bar ticked
-- showed nothing; it becomes the separate bar.
local function MigrateBars(profile)
    if profile.bars == nil and profile.skinDefaultBar then
        profile.bars = profile.showBar == false and "default" or "both"
    end
    if profile.defaultLevelTime == nil and profile.skinDefaultBar ~= nil then
        profile.defaultLevelTime = profile.showLevelTime
    end
    profile.showBar, profile.skinDefaultBar = nil, nil
    -- Up to 1.5 the default bar had two checkboxes, Time This Level (its left) and XP (its middle).
    if profile.defaultLeft == nil and profile.defaultLevelTime ~= nil then
        profile.defaultLeft = profile.defaultLevelTime and "levelTime" or "none"
    end
    if profile.defaultCentre == nil and profile.defaultXPText ~= nil then
        profile.defaultCentre = profile.defaultXPText and "xp" or "none"
    end
    profile.defaultLevelTime, profile.defaultXPText = nil, nil
    -- The Bar Selection dropdown and the two default bar checkboxes became two checkboxes. Someone who had
    -- either default bar modified gets Default Bars.
    if profile.bars ~= nil or profile.repBar ~= nil then
        if profile.standaloneBar == nil then profile.standaloneBar = profile.bars ~= "default" end
        if profile.defaultBars == nil then
            profile.defaultBars = profile.bars == "default" or profile.bars == "both" or profile.repBar == true
        end
    end
    -- A saved profile from before any bar setting existed had the Standalone Bar only: keep it, as the
    -- defaults for new players are different.
    if next(profile) and profile.standaloneBar == nil and profile.defaultBars == nil then
        profile.standaloneBar, profile.defaultBars = true, false
    end
    profile.bars, profile.repBar, profile.hideBlizzardBar = nil, nil, nil
end

bar:SetScript("OnEvent", function(self, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON_NAME then return end
        SmoothExperienceBarDB = SmoothExperienceBarDB or {}
        SmoothExperienceBarCharDB = SmoothExperienceBarCharDB or {}
        local root = SmoothExperienceBarDB
        -- Settings used to be shared by the whole account. Keep them as the starting point for each
        -- character's own profile, so nobody loses their setup on updating.
        if not root.profiles then
            root = { profiles = {}, legacy = next(root) and root or nil }
            SmoothExperienceBarDB = root
        end
        profiles = root.profiles
        for _, profile in pairs(profiles) do MigrateBars(profile) end
        if root.legacy then MigrateBars(root.legacy) end
        if type(root.newCharacterDefault) == "table" then MigrateBars(root.newCharacterDefault) end
        -- ProfileDefault.lua lays the account's saved new-character default over DEFAULTS, before any profile is made.
        if ns.ProfileDefault then ns.ProfileDefault.Apply(root) end
        local oldPrefix, realm
        profileKey, oldPrefix, realm = CharacterKeys()
        local newToAddon = not next(profiles) and not root.legacy
        account, accountKnown = root, not newToAddon
        -- Forever: profiles were keyed by first name and server before surnames. Note those keys once,
        -- to leave them off the copy list, and start each character from its old profile. They are
        -- kept, as two characters with the same first name shared one.
        if oldPrefix then
            if not root.oldKeys then
                root.oldKeys = {}
                for key in pairs(profiles) do root.oldKeys[key] = true end
            end
            oldKeys = root.oldKeys
            local old = OldProfile(oldPrefix, realm)
            if not profiles[profileKey] and old then
                local profile = {}
                for k, v in pairs(old) do profile[k] = CopyValue(v) end
                profiles[profileKey] = profile
            end
        end
        if not profiles[profileKey] then
            local profile = {}
            -- A custom default replaces the old account-wide settings, which stay saved as a fallback.
            local seed = type(root.newCharacterDefault) ~= "table" and root.legacy or {}
            for k, v in pairs(seed) do profile[k] = CopyValue(v) end
            profiles[profileKey] = profile
        end
        db, cdb = profiles[profileKey], SmoothExperienceBarCharDB
        -- The setup wizard opens once per account, on the first character logged in: for someone new
        -- to the addon, and for those who had it before the wizard, starting from their settings.
        -- Other characters can copy a setup from the settings, or open the wizard themselves.
        if not root.setupOffered then
            root.setupOffered = true
            db.setupPending = true
            db.setupNew = newToAddon or nil
        end
        if db.layout ~= LAYOUT_VERSION then
            db.point = nil
            db.layout = LAYOUT_VERSION
        end
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then db[k] = CopyValue(v) end
        end
        if not ns.Themes.list[db.theme] then db.theme = DEFAULTS.theme end
        for _, key in ipairs({ "standaloneBar", "defaultBars" }) do
            if type(db[key]) ~= "boolean" then db[key] = DEFAULTS[key] end
        end
        for setting in pairs(SKIN_TEXTS) do db[setting] = ValidSlot(db, setting) end
        for k, v in pairs(Validated(db)) do db[k] = v end
        for _, fn in ipairs(onLoaded) do fn(db) end
        main.liquid:SetOptions(db)
        ApplyTheme()
        ApplyRounding(main)
        ApplyScale()
        ApplySize()
        ApplyPosition()
        ApplyLock()
        ns.Options.Register(db, DEFAULTS)
        self:UnregisterEvent("ADDON_LOADED")

    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if openAfterCombat then
            openAfterCombat = false
            ns.Options.Open()
        end

    elseif event == "PLAYER_ENTERING_WORLD" then
        local isLogin, isReload = arg1, arg2
        if isLogin or (isReload and db.resetOnReload) or not cdb.startTime
            or time() - cdb.startTime >= SESSION_MAX_AGE then
            ResetSession()
        end
        if ns.Themes.Get(db.theme).Resolve then ApplyTheme() end
        WakeBar()
        ApplySkin()
        if isLogin or isReload then
            RequestPlayed()
        end
        if isLogin then db.setupSnoozed = nil end
        if Core.SetupWanted() and ns.Wizard then
            C_Timer.After(2, function() ns.Wizard.OpenWhenReady() end)
        end
        QueueQuestScan()
        Refresh()
        UpdateSessionTexts()
        for _, fn in ipairs(onWorld) do fn(isLogin, isReload) end

    elseif event == "TIME_PLAYED_MSG" then
        played.total, played.level, played.at = arg1 or 0, arg2 or 0, time()
        if requestingPlayed then
            requestingPlayed = false
            C_Timer.After(0.5, RestoreChatFrames)
        end
        UpdateSessionTexts()

    elseif event == "QUEST_TURNED_IN" then
        -- arg2 is the XP reward; drop it now rather than waiting for the quest log rescan. An
        -- untracked quest's XP was never on the bar.
        if arg2 and not Secret(arg2) and arg2 > 0 and questXP > 0
            and (not db.trackedQuestsOnly or (not Secret(arg1) and questsCounted[arg1])) then
            questXP = max(0, questXP - arg2)
            Refresh()
        end
        QueueQuestScan()

    elseif event == "QUEST_LOG_UPDATE" then
        QueueQuestScan()

    elseif event == "QUEST_WATCH_LIST_CHANGED" then
        if db.trackedQuestsOnly then QueueQuestScan(true) end

    elseif event == "PLAYER_LEVEL_UP" then
        if played.at > 0 then played.total = played.total + time() - played.at end
        played.level, played.at = 0, time()
        -- UnitLevel/UnitXPMax can lag the event by a frame.
        C_Timer.After(0.1, Refresh)

    elseif event == "PLAYER_XP_UPDATE" then
        CountGainedXP()
        Refresh()

    else
        Refresh()
    end
end)

bar:RegisterEvent("ADDON_LOADED")
bar:RegisterEvent("PLAYER_ENTERING_WORLD")
bar:RegisterEvent("PLAYER_XP_UPDATE")
bar:RegisterEvent("PLAYER_LEVEL_UP")
bar:RegisterEvent("UPDATE_EXHAUSTION")
bar:RegisterEvent("PLAYER_UPDATE_RESTING")
bar:RegisterEvent("QUEST_LOG_UPDATE")
bar:RegisterEvent("QUEST_TURNED_IN")
bar:RegisterEvent("QUEST_WATCH_LIST_CHANGED")
bar:RegisterEvent("TIME_PLAYED_MSG")
-- On a frame of its own, so the animation runs whichever views are shown.
local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", OnUpdate)

C_Timer.NewTicker(1, function()
    if not cdb then return end
    -- Catch up on XP that changed while its values were secret.
    if xpPending then CountGainedXP() end
    if refreshPending then Refresh() end
    if SkinWanted() then ApplySkin() end
    -- Keep an open tooltip's times and XP current.
    if skin and GameTooltip:IsShown() and GameTooltip:IsOwned(skin.frame) then ShowXPTooltip(skin.frame) end
    if not lentTo and db.locked and GameTooltip:IsShown() and GameTooltip:IsOwned(bar) then ShowXPTooltip(bar) end
    if bar:IsShown() or (skin and skin.frame:IsShown()) then UpdateSessionTexts() end
end)

--------------------------------------------------------------------------------
-- Slash commands
--------------------------------------------------------------------------------

local HELP = {
    "/seb - open settings",
    "/seb unlock | lock - move and resize the bar",
    "/seb reset - default position and size",
    "/seb session - reset session time and XP/hour",
    "/seb test [xp] - simulate an XP gain (default 8% of a level)",
    "/seb test level - simulate a level-up",
    "/seb test multi - simulate gaining 2.5 levels",
    "/seb test quest - add completed quest XP, /seb test turnin to hand it in",
    "/seb test rested - add rested XP",
    "/seb test off - back to live data",
    "/seb skin - enhance the game's default bars",
    "/seb setup - open the setup wizard",
    "/seb changes - what's new in this version and the ones before",
}

SLASH_SMOOTHEXPERIENCEBAR1 = "/seb"
SlashCmdList.SMOOTHEXPERIENCEBAR = function(input)
    local cmd, arg = strsplit(" ", strlower(strtrim(input or "")), 2)

    if cmd == "" or cmd == "config" or cmd == "options" then
        if not Core.OpenSettings() then
            for _, line in ipairs(HELP) do Print(line) end
        end
    elseif cmd == "unlock" or cmd == "lock" then
        db.locked = cmd == "lock"
        ApplyLock()
        Print(db.locked and "Locked." or "Unlocked: drag to move, drag the corner to resize.")
    elseif cmd == "reset" then
        Core.ResetPosition()
    elseif cmd == "session" then
        Core.ResetSession()
        Print("Session reset.")
    elseif cmd == "test" then
        local amount = tonumber(arg)
        Core.Test(amount and "gain" or arg or "gain", amount)
        if arg == "off" then Print("Test mode off.") end
    elseif cmd == "setup" then
        if ns.Wizard then ns.Wizard.Open() end
    elseif cmd == "changes" then
        if ns.WhatsNew then ns.WhatsNew.Open() end
    elseif cmd == "skin" then
        Core.SetSetting("defaultBars", not SkinWanted())
        Print(SkinWanted() and "Default bars on." or "Unmodified Default Bars.")
    else
        for _, line in ipairs(HELP) do Print(line) end
    end
end

--------------------------------------------------------------------------------
-- For the other bars (Reputation.lua): the view, animation and skin pieces they share with this one.
-- They add their defaults to DEFAULTS and their setting handlers to settingApply as they load,
-- before the saved settings do.
--------------------------------------------------------------------------------

-- Hands the separate bar to another bar (owner: { Shown, Fill }) or takes it back (nil). While lent it
-- is out of views, so nothing here draws XP on it; its owner draws on it instead. The lines around
-- it and the completed quest and rested segments are XP's, so they go while it is lent.
local function SetSeparateOwner(owner)
    if owner == lentTo then return end
    lentTo = owner
    for i, v in ipairs(views) do
        if v == main then
            table.remove(views, i)
            break
        end
    end
    main.fillOf = owner and owner.Fill or nil
    if owner then
        for _, t in ipairs(main.texts) do
            if t.spec.around then t.fs:Hide() end
        end
        main.questTex:Hide()
        main.restedTex:Hide()
        main.leadTex:Hide()
        main.liquid:SetContact(nil)
        main.liquid:SetRested(false)
    else
        table.insert(views, 1, main)
        main.sizeKeys = nil
        for _, t in ipairs(main.texts) do
            if t.spec.around then t.fs:Hide() end
        end
        ApplyTextSize(main)
        ApplySegments(main)
        ApplyTheme()
        main.liquid:SetRested(T.rested > 0)
        main.liquid:Snap(A.fill * main.width)
        UpdateSessionTexts()
        RenderBar()
        RenderText(true)
    end
    ShowViews()
end

ns.Bar = {
    DB = function() return db end,
    CharDB = function() return cdb end,
    FormatTime = FormatTime,
    main = main,
    Maxed = function() return maxed end,
    AddValidator = function(fn) validators[#validators + 1] = fn end,
    OnLoaded = function(fn) onLoaded[#onLoaded + 1] = fn end,
    OnWorld = function(fn) onWorld[#onWorld + 1] = fn end,
    SetSeparateOwner = SetSeparateOwner,
    ShowViews = ShowViews,
    WakeBar = WakeBar,
    defaults = DEFAULTS,
    settingApply = SETTING_APPLY,
    help = HELP,
    anim = ANIM,
    NewView = NewView,
    ApplyRounding = ApplyRounding,
    ApplyTextSize = ApplyTextSize,
    StandaloneXPTexts = StandaloneXPTexts,
    ResolveTheme = ResolveTheme,
    Place = Place,
    Spring = Spring,
    Secret = Secret,
    FormatNumber = FormatNumber,
    Round1 = Round1,
    Print = Print,
    GameBar = GameBar,
    AttachView = AttachView,
    DetachView = DetachView,
    FitTextToCaps = FitTextToCaps,
    MirrorBubbles = Flare.MirrorBubbles,
    FindGameTexts = FindGameTexts,
    MuteGameTexts = MuteGameTexts,
    TooltipRow = TooltipRow,
    OpenSettingsOnRightClick = OpenSettingsOnRightClick,
}
