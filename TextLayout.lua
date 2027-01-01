-- Text layout and full-width-toggle for the Standalone Bar. An add-on to the main files: calling
-- ns.TextLayout.Place (ApplyTextSize in SmoothExperienceBar.lua) and ns.TextLayout.TextRow, SizeRows, WidthRows (Options.lua);
-- the rest goes through what ns.Bar exports.
--
-- The Standalone bar has nine anchors for text. Each has an XP choice and a Reputation choice (what it shows while the
-- bar tracks experience and while it tracks reputation; an empty choice hides the text), and its own alignment/justification, X position and Y
-- offset. Refresh draws the texts; the main file and Reputation.lua call it after they draw their own. The settings
-- page shows one choice per anchor, depending on what the bar currently tracks.
--
--   X position   -110 .. +110 (percentage of half the bar's width, from the bar's middle), saved as that percent so
--                it scales with the bar: -100 is the left end, 0 the middle, +100 the right end (110: just past). The page shows
--                it in pixels at the bar's current width, and stores the percent.
--   Alignment    Left/Right/Center Text alignment/justification.
--   Y offset     pixels up (negative: down), from the bar's top edge, middle or bottom edge (see LINES).
--
-- Full width: clamps the bar's left/right edges to the edges of the window, whatever its Width setting. Scale still sets its
-- height and text size. Dragging and the resize grip are off while it is on; Distance from Top enables.
--
-- Settings (all per profile): fullWidth, fullWidthTop, and for each anchor <name>Xp, <name>Rep, <name>Align, <name>X
-- and <name>Y, where <name> is the line's name in SmoothExperienceBar.lua's TEXTS.

local ns = select(2, ...)

local B = ns.Bar
local TA = {}
ns.TextLayout = TA

local floor, min, max = math.floor, math.min, math.max

-- name, its Text Size setting, alignment, X (percent), Y (pixels), its XP choice, its Reputation choice, and its
-- place in the settings page's 3x3 grid: column (1 to 3) and row ("top", "middle" or "bottom" of the bar).
-- Top texts sit on the bar's top edge, bottom texts hang from its bottom edge, middle texts are centered in it.
local LINES = {
    { "levelText",   "levelSize",        "right",  -24, 0,  "level",       "repLeft",     1, "middle" },
    { "xpText",      "xpSize",           "center", 0,   0,  "xp",          "repCentre",   2, "middle" },
    { "pctText",     "pctSize",          "left",   24,  0,  "percent",     "repRight",    3, "middle" },
    { "levelTime",   "levelTimeSize",    "left",   -60, 2,  "levelTime",   "gained",      1, "top" },
    { "sessionTime", "sessionTimeSize",  "left",   -60, -2, "session",     "sessionTime", 1, "bottom" },
    { "levelInText", "xpHourSize",       "right",  60,  2,  "toLevel",     "nextTime",    3, "top" },
    { "qrText",      "questRestedSize",  "right",  60,  -2, "questRested", "toExalted",   3, "bottom" },
    { "topText",     "topTextSize",      "center", 0,   2,  "none",        "none",        2, "top" },
    { "bottomText",  "bottomTextSize",   "center", 0,   -2, "none",        "none",        2, "bottom" },
}
local BY_SIZE_KEY, BY_NAME = {}, {}
for _, line in ipairs(LINES) do BY_SIZE_KEY[line[2]], BY_NAME[line[1]] = line, line end
-- The X slider's range in each column, as parts of half the bar's width. Typed and wheeled values may go past it.
local X_RANGE = { { -1, 0 }, { -0.5, 0.5 }, { 0, 1 } }
-- Extend the range of the text anchor's x position, to reach slightly beyond the ends of the bar - unless dragging the slider.
local X_MAX = 105
local EMPTY = ns.EMPTY -- the label when nothing is selected to display. Distinct at a glance without words/letters.

-- What the text anchors show: key, name. The XP ones are the Standalone bar's own lines; the Reputation ones are the
-- reputation bar's Left/Centre/Right choices plus the lines that were around the bar.
local XP_OPTIONS = { -- value, label, and the menu entry's tool-tip
    { "none", EMPTY, "Don't display text here." },
    { "level", "Level", "Display your current level." },
    { "xp", "XP", "Current XP#/Quota# and (the deficit)." },
    { "percent", "Percentage", "How far through the level you are." },
    { "levelTime", "Time at This Level", "Played time at this level \n(total played at max level)." },
    { "session", "Session Time", "Time since you logged in." },
    { "toLevel", "Leveling Time & XP/Hour", "Estimated time to level from this session's XP rate." },
    { "questRested", "Completed & Rested XP",
        "Completed-quest XP and rested XP, each as a percentage of the level quota. (100% = the entire level)" },
}
local REP_OPTIONS = {
    { "none", EMPTY, "Don't display text here." }, { "name", "Faction", "Name of the faction being tracked." }, { "standing", "Standing", "Your reputation level with the tracked faction." }, { "nameStanding", "Faction & Standing", "The name of the tracked faction along with your level of reputation with them." },
    { "value", "Reputation", "Your current Rep#/Quota#." }, { "percent", "Percentage", "Progress through your current standing with the tracked faction."}, { "remaining", "To Next Standing", "Reputation needed to reach the next standing." },
    { "gained", "Gained This Session", "Reputation gained within this play session." }, { "sessionTime", "Session Duration", "Time since you logged in." },
    { "nextTime", "Next Standing Time & Rep/Hour", "Rep gains per hour and estimated time to achieve the next standing." }, { "toExalted", "To Exalted", "How many points you are from Exalted." },
}
local XP_SET, REP_SET = {}, {}
for _, o in ipairs(XP_OPTIONS) do XP_SET[o[1]] = true end
for _, o in ipairs(REP_OPTIONS) do REP_SET[o[1]] = true end

-- The same tool-tips by key, for the default bars' dropdowns.
local function TipsByKey(options)
    local tips = {}
    for _, o in ipairs(options) do tips[o[1]] = o[3] end
    return tips
end
local XP_TIPS, REP_TIPS = TipsByKey(XP_OPTIONS), TipsByKey(REP_OPTIONS)
-- Keys that only the default bars use.
XP_TIPS.xpHour = "XP earned per hour this session."
XP_TIPS.rested = "Rested XP as a percentage of the level quota."
REP_TIPS.session = REP_TIPS.gained

local ALIGN_OPTIONS = { { "left", "Left" }, { "center", "Centered" }, { "right", "Right" } }
local ALIGN = {
    left   = { point = "LEFT",  justify = "LEFT" },
    center = { point = "",      justify = "CENTER" },
    right  = { point = "RIGHT", justify = "RIGHT" },
}

--------------------------------------------------------------------------------
-- Defaults, validation, and applying changes
--------------------------------------------------------------------------------

local D = B.defaults
D.fullWidth, D.fullWidthTop = false, 40
for _, line in ipairs(LINES) do
    D[line[1] .. "Align"], D[line[1] .. "X"], D[line[1] .. "Y"] = line[3], line[4], line[5]
    D[line[1] .. "Xp"] = line[6]
    -- The reputation bar's own default for the first three; the reputation bar calls "Gained This Session" "session".
    local repChoice = D[line[7]] or line[7] -- "none" has no entry in D, so stays "none"
    D[line[1] .. "Rep"] = repChoice == "session" and "gained" or repChoice
end

-- Saved values that are not what they should be are set back (or into range): at load and when copying a profile.
B.AddValidator(function(profile)
    local fixed = {}
    local function Number(key, lo, hi)
        local v = profile[key]
        if v == nil then return end
        if type(v) ~= "number" or v ~= v then
            fixed[key] = D[key]
        elseif v < lo then
            fixed[key] = lo
        elseif v > hi then
            fixed[key] = hi
        end
    end
    Number("fullWidthTop", 0, 2000)
    if profile.fullWidth ~= nil and type(profile.fullWidth) ~= "boolean" then fixed.fullWidth = D.fullWidth end
    for _, line in ipairs(LINES) do
        local align = profile[line[1] .. "Align"]
        if align ~= nil and not ALIGN[align] then fixed[line[1] .. "Align"] = D[line[1] .. "Align"] end
        Number(line[1] .. "X", -X_MAX, X_MAX) -- Text anchor horizontal range
        Number(line[1] .. "Y", -99, 99) -- Text anchor vertical offset range
        local xp, rep = profile[line[1] .. "Xp"], profile[line[1] .. "Rep"]
        if xp ~= nil and not XP_SET[xp] then fixed[line[1] .. "Xp"] = D[line[1] .. "Xp"] end
        if rep ~= nil and not REP_SET[rep] then fixed[line[1] .. "Rep"] = D[line[1] .. "Rep"] end
    end
    return fixed
end)

local function Relayout()
    if B.main then B.ApplyTextSize(B.main) end
end

--------------------------------------------------------------------------------
-- Drawing the texts
--------------------------------------------------------------------------------

-- The bar tracks reputation now (not just set to: it is the reputation bar's owner).
local function RepMode()
    return ns.Core.StandaloneRepActive and ns.Core.StandaloneRepActive() and true or false
end

-- What the settings page's rows do when the bar changes between experience and reputation, and the title of the
-- column of choices; set up by TextRow.
local modeRows, ddTitles, shownRep = {}, {}, nil
local COLUMN_NAMES = { "Left", "Middle", "Right" }
local function SetTitles(rep)
    for column, title in ipairs(ddTitles) do
        title:SetText(COLUMN_NAMES[column] .. (rep and " Rep Text" or " XP Text"))
    end
end

-- Sets each anchor's text and whether it shows, from its XP or Reputation choice, whichever the bar tracks now. The
-- main file and Reputation.lua call it after they write the bar's text, so it has the last word.
function TA.Refresh()
    local db, v = B.DB(), B.main
    if not (db and v and v.levelText and B.StandaloneXPTexts) then return end
    local rep = RepMode()
    if rep ~= shownRep then
        shownRep = rep
        SetTitles(rep)
        for _, fn in ipairs(modeRows) do fn() end
    end
    local texts
    if rep then
        texts = ns.Core.StandaloneRepTexts()
    else
        texts = B.StandaloneXPTexts(v)
    end
    for _, line in ipairs(LINES) do
        local name = line[1]
        local key = db[name .. (rep and "Rep" or "Xp")]
        local fs = v[name]
        fs:SetText(texts and texts[key] or "")
        fs:SetShown(texts ~= nil and key ~= "none")
    end
end

for _, line in ipairs(LINES) do
    B.settingApply[line[1] .. "Align"] = Relayout
    B.settingApply[line[1] .. "X"] = Relayout
    B.settingApply[line[1] .. "Y"] = Relayout
    B.settingApply[line[1] .. "Xp"] = TA.Refresh
    B.settingApply[line[1] .. "Rep"] = TA.Refresh
end

--------------------------------------------------------------------------------
-- Placing a text (called from ApplyTextSize)
--------------------------------------------------------------------------------

-- Anchors the text of view v's line t. False (nothing touched) for any view but the Standalone bar's and for a
-- setting that is not an alignment, so the caller's own anchoring runs instead.
function TA.Place(v, t)
    if v ~= B.main then return false end
    local db = B.DB()
    local name = t.spec.name
    local align = ALIGN[db[name .. "Align"]]
    if not align then return false end

    local percent = min(X_MAX, max(-X_MAX, tonumber(db[name .. "X"]) or 0))
    local x = percent / 100 * ((v.width or 0) / 2)
    local y = tonumber(db[name .. "Y"]) or 0

    -- Middle: centered in the bar. Top: standing on its top edge. Bottom: hanging from its bottom edge.
    local line = BY_NAME[name]
    local pivot, rel = "", "CENTER"
    if line and line[9] == "top" then
        pivot, rel = "BOTTOM", "TOP"
    elseif line and line[9] == "bottom" then
        pivot, rel = "TOP", "BOTTOM"
    end
    local point = pivot .. align.point
    if point == "" then point = "CENTER" end
    t.fs:ClearAllPoints()
    t.fs:SetPoint(point, v.frame, rel, x, y)
    t.fs:SetJustifyH(align.justify)
    return true
end

--------------------------------------------------------------------------------
-- Full width
--------------------------------------------------------------------------------

local fullApplied = false -- the bar is anchored to both screen edges now
local grip

-- The resize grip is the bar's grandchild with the mouse on and a 16 x 16 size (SmoothExperienceBar.lua's grip).
local function FindGrip()
    if grip then return grip end
    local bar = B.main.frame
    for _, child in ipairs({ bar:GetChildren() }) do
        for _, g in ipairs({ child:GetChildren() }) do
            if g:IsMouseEnabled() and floor(g:GetWidth() + 0.5) == 16 and floor(g:GetHeight() + 0.5) == 16 then
                grip = g
                return g
            end
        end
    end
end

-- Tells the bar its real size, as the game does when the size changes; its own handler ignores what it already knows.
local function SyncSize()
    local bar = B.main.frame
    local onSize = bar:GetScript("OnSizeChanged")
    local w, h = bar:GetWidth(), bar:GetHeight()
    if onSize and w and w > 0 then onSize(bar, w, h) end
end

function TA.ApplyFullWidth()
    local db = B.DB()
    local bar = B.main.frame
    if db.fullWidth then
        -- The offset is in the bar's own scale, so the distance is in screen units whatever the Scale.
        local top = -(db.fullWidthTop or 0) / bar:GetScale()
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, top)
        bar:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", 0, top)
        bar:SetHeight(db.height)
        fullApplied = true
        bar:SetResizable(false)
        bar:RegisterForDrag() -- no buttons: it cannot be dragged
        local g = FindGrip()
        if g then g:Hide() end
        SyncSize()
        C_Timer.After(0, SyncSize) -- in case the width was not worked out yet
    elseif fullApplied then
        fullApplied = false
        local p = db.point
        bar:ClearAllPoints()
        bar:SetPoint(p[1], _G[p[2]] or UIParent, p[3], p[4], p[5])
        bar:SetSize(db.width, db.height)
        bar:SetResizable(true)
        bar:RegisterForDrag("LeftButton")
        local g = FindGrip()
        if g then g:Show() end
        SyncSize()
        C_Timer.After(0, SyncSize)
    end
end

B.settingApply.fullWidth = TA.ApplyFullWidth
B.settingApply.fullWidthTop = TA.ApplyFullWidth
-- Scale, Width and Height changes re-anchor the bar and size it themselves; full width goes back on over them.
for _, key in ipairs({ "scale", "width", "height" }) do
    local original = B.settingApply[key]
    B.settingApply[key] = function(...)
        if original then original(...) end
        if B.DB().fullWidth then TA.ApplyFullWidth() end
    end
end

local Core = ns.Core
local resetPosition, copyProfile = Core.ResetPosition, Core.CopyProfile
function Core.ResetPosition()
    resetPosition()
    TA.ApplyFullWidth()
end
function Core.CopyProfile(key)
    copyProfile(key)
    TA.ApplyFullWidth()
end

-- After the main file has placed and sized the bar at login.
B.OnWorld(function() TA.ApplyFullWidth() end)

--------------------------------------------------------------------------------
-- Settings page rows (built by Options.lua at login, while the page is hidden)
--------------------------------------------------------------------------------

local function Tip(frame, title, text)
    frame:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(type(title) == "function" and title() or title, 1, 1, 1)
        GameTooltip:AddLine(type(text) == "function" and text() or text, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end
TA.Tip = Tip -- Options.lua's buttons and profile dropdown use it too

-- The text colour of a choice another dropdown already shows.
local TAKEN_COLOR = "ffffd100" -- gold

-- A dropdown of ours: the game's own menu button where there is one, otherwise a button that steps through the
-- choices. options: { { value, label }, ... }.
-- Taken(value), if given, says whether another dropdown holds that choice; its row is then coloured.
local function ChoiceDropdown(parent, width, choices, Get, Set, Taken)
    local function Options() -- choices is a list, or a function that gives the list for now
        return type(choices) == "function" and choices() or choices
    end
    local function LabelOf(value)
        for _, o in ipairs(Options()) do
            if o[1] == value then return o[2] end
        end
        return tostring(value)
    end

    local dd
    for _, template in ipairs({ "WowStyle2DropdownTemplate", "WowStyle1DropdownTemplate" }) do
        local ok, made = pcall(CreateFrame, "DropdownButton", nil, parent, template)
        if ok and made and made.SetupMenu then dd = made break end
    end
    if dd then
        dd:SetWidth(width)
        dd:SetupMenu(function(_, root)
            for _, o in ipairs(Options()) do
                local entry = root:CreateHighlightRadio(o[2], function() return Get() == o[1] end, function() Set(o[1]) end)
                -- Runs as each row is drawn, so the colour is current every time the menu opens.
                if Taken and entry.AddInitializer then
                    entry:AddInitializer(function(row)
                        -- A colour code inside the text, so the menu's hover colours cannot undo it.
                        if row.Text and Get() ~= o[1] and Taken(o[1]) then
                            row.Text:SetText("|c" .. TAKEN_COLOR .. o[2] .. "|r")
                        end
                    end)
                end
                if o[3] and entry.SetTooltip then
                    entry:SetTooltip(function(tooltip)
                        GameTooltip_SetTitle(tooltip, o[2])
                        GameTooltip_AddNormalLine(tooltip, o[3])
                    end)
                end
            end
        end)
        dd.Sync = function()
            if dd.GenerateMenu then dd:GenerateMenu() end
        end
        return dd
    end

    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button.Sync = function() button:SetText(LabelOf(Get())) end
    button:SetScript("OnClick", function()
        local current, list = Get(), Options()
        for i, o in ipairs(list) do
            if o[1] == current then
                Set(list[i % #list + 1][1])
                break
            end
        end
        button.Sync()
    end)
    button.Sync()
    return button
end

-- Dropdowns that share choices form a group: keys lists their settings, own is the one being used.
-- Whether another dropdown in the group holds value. The empty choice is never taken.
local function IsTaken(h, keys, own, value)
    if value == "none" then return false end
    for _, key in ipairs(keys) do
        if key ~= own and h.db[key] == value and h.registered[key] then return true end
    end
    return false
end

-- A choice another dropdown already shows swaps places with this one's. The empty choice may repeat, so
-- choosing it changes no other dropdown. Only a click swaps; copying or resetting settings does not.
local function SwapPick(h, keys, own, setting, value)
    local old = h.db[own]
    if value ~= "none" and value ~= old then
        for _, key in ipairs(keys) do
            if key ~= own and h.db[key] == value and h.registered[key] then
                h.registered[key]:SetValue(old)
            end
        end
    end
    setting:SetValue(value)
end

-- Text sizes step by 10%: a font's size is a whole number, so smaller steps often change nothing.
local SIZE_STEP = 10

-- Dropdown button tints: the game's own button background, dimmed (alpha, 0 to 1) and multiplied by a colour
-- ({1, 1, 1} leaves its colours unchanged). Its hover/press art still swaps in, just as tinted.
local UI_TINT1 = { alpha = 1, color = { 0.92, 0.92, 0.92 } } -- subtle dim for buttons - XP/Rep Text dropdowns under Text Layout

local function TintDropdown(dd, tint)
    local bg = dd.Background
    if not (tint and bg and bg.SetAlpha) then return end
    bg:SetAlpha(tint.alpha)
    bg:SetVertexColor(unpack(tint.color))
end

-- Mouse-wheel input over a frame works only while Ctrl (one unit) or Shift (ten) is held. With neither held the wheel
-- is off for the frame, so it scrolls the page instead of changing the value. onStep(direction, units).
local wheelFrames = {}
local modifierWatcher = CreateFrame("Frame")
modifierWatcher:RegisterEvent("MODIFIER_STATE_CHANGED")
modifierWatcher:SetScript("OnEvent", function()
    local on = (IsControlKeyDown() or IsShiftKeyDown()) and true or false
    for frame in pairs(wheelFrames) do frame:EnableMouseWheel(on) end
end)
local function ModWheel(frame, onStep)
    wheelFrames[frame] = true
    frame:SetScript("OnMouseWheel", function(_, delta)
        local direction = delta > 0 and 1 or -1
        if IsShiftKeyDown() then
            onStep(direction, 10)
        elseif IsControlKeyDown() then
            onStep(direction, 1)
        end
    end)
    -- Must come after SetScript to avoid scrollwheel hijacking, which switches wheel input on by itself.
    frame:EnableMouseWheel((IsControlKeyDown() or IsShiftKeyDown()) and true or false)
end

local ARROW_W, ARROW_H = 18, 16 -- the game's standard scroll arrows, shrunk so the pair stacks inside one row
local BOX_W = 32
local HOLD_DELAY, HOLD_RATE = 0.4, 0.06
local STEPPER_W = ARROW_W + 4 + BOX_W + 4 + 14 -- arrows, box, unit: what a stepper takes in a row

-- Up and down arrows stacked, an edit box beside them and the unit label after it. Click: one step. Hold: repeats. Shift
-- takes bigger steps, the mouse wheel over the box steps too, and any whole number can be typed (within min and max).
-- c: get, set, min, max, step, shift, unit, tipTitle, tipText, width (of the box; optional).
local function Stepper(parent, c)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(c.width or BOX_W, 20)
    box:SetAutoFocus(false)
    box:SetJustifyH("CENTER")
    box:SetMaxLetters(4)
    local unit = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    unit:SetText(c.unit)

    local function Sync() box:SetText(tostring(c.get())) end
    local function Apply(n)
        n = min(c.max, max(c.min, floor(n + 0.5)))
        if n ~= c.get() then c.set(n) end
        Sync()
    end
    local function Step(dir)
        local current = c.get()
        if c.snap then
            -- To the next multiple of snap in that direction (from 85 with a snap of 10: 90 up, 80 down).
            local n = dir > 0 and (floor(current / c.snap) + 1) * c.snap or (math.ceil(current / c.snap) - 1) * c.snap
            Apply(n)
        else
            Apply(current + dir * (IsShiftKeyDown() and c.shift or c.step))
        end
    end

    local function Hold(self, elapsed)
        self.held = self.held + elapsed
        if self.held < HOLD_DELAY then return end
        self.since = self.since + elapsed
        while self.since >= HOLD_RATE do
            self.since = self.since - HOLD_RATE
            Step(self.dir)
        end
    end
    local function Arrow(template, dir, fallbackText)
        local ok, b = pcall(CreateFrame, "Button", nil, parent, template)
        if not (ok and b) then
            b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
            b:SetText(fallbackText)
        end
        b:SetSize(ARROW_W, ARROW_H)
        b.dir = dir
        b:SetScript("OnMouseDown", function(self, button)
            if button ~= "LeftButton" or not self:IsEnabled() then return end
            Step(dir)
            self.held, self.since = 0, 0
            self:SetScript("OnUpdate", Hold)
        end)
        local function Stop(self) self:SetScript("OnUpdate", nil) end
        b:SetScript("OnMouseUp", Stop)
        b:SetScript("OnLeave", Stop)
        b:SetScript("OnHide", Stop)
        Tip(b, c.tipTitle, c.tipText)
        return b
    end
    local up = Arrow("UIPanelScrollUpButtonTemplate", 1, "+")
    local down = Arrow("UIPanelScrollDownButtonTemplate", -1, "-")

    ModWheel(box, function(direction, units)
        if not box:IsEnabled() then return end
        if c.snap then
            Step(direction) -- one step with Ctrl or Shift
        else
            Apply(c.get() + direction * units)
        end
    end)
    box:SetScript("OnEnterPressed", function(self)
        local typed = tonumber(self:GetText())
        self:ClearFocus()
        if typed then Apply(typed) else Sync() end
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        Sync()
    end)
    box:SetScript("OnEditFocusLost", Sync)
    Tip(box, c.tipTitle, c.tipText)

    local stepper = { Sync = Sync, up = up, down = down, box = box, unit = unit }
    -- x from the row's left edge to the arrows' left edge; the pair is centered on the row's middle line.
    function stepper.Place(row, x)
        up:SetPoint("BOTTOMLEFT", row, "LEFT", x, 5)
        down:SetPoint("TOPLEFT", row, "LEFT", x, 5)
        box:SetPoint("LEFT", row, "LEFT", x + ARROW_W + 8, 0)
        unit:SetPoint("LEFT", box, "RIGHT", 2, 0)
    end
    function stepper.SetShown(shown) -- "shown" false: greyed out and unusable
        up:SetEnabled(shown)
        down:SetEnabled(shown)
        box:SetEnabled(shown)
        if not shown then box:ClearFocus() end
        up:SetAlpha(shown and 1 or 0.45)
        down:SetAlpha(shown and 1 or 0.45)
        box:SetAlpha(shown and 1 or 0.45)
        unit:SetAlpha(shown and 1 or 0.45)
    end
    Sync()
    return stepper
end

-- Full width, in the Size & Position group.
function TA.SizeRows(h)
    h.layoutKeys.fullWidth = true
    h.Checkbox("fullWidth", "Match Screen Width", "Clamp the ends of the bar to the edges of the game window, "
        .. "regardless of Width. \n\n(Scale and Height still control bar and text size.)")
end

-- Distance-from-Top swaps with the Width row while Match Screen Width is on, and Width is
-- hidden, as it has no effect.
function TA.WidthRows(h)
    h.Row(Settings.CreateSliderInitializer(h.Register("fullWidthTop", "Distance from Top"),
        h.SliderOptions(0, 1200, 1, "%d"), "How far below the top of the screen the Full-Width bar sits."),
        nil, function() return h.db.fullWidth end)

    for _, row in ipairs(h.rows) do
        local data = row.initializer and row.initializer.data
        if data and data.setting and data.setting == h.registered.width then
            local shown = row.when
            row.when = function() return shown() and not h.db.fullWidth end
            break
        end
    end
end

local xRows, shownHalf, firstFrame = {}, nil, nil -- each X slider's set-up function, and what they were set up for
local tiers -- the grid's three rows of kits (top, middle, bottom), made with the first kit

-- Each column of the grid, and each of the three lines in a kit. KIT_W is the column width to tweak.
local KIT_W, KIT_GAP, LINE_H = 200, 10, 26
local LABEL_FONT = "GameFontNormalSmall" -- the "Size", "Align", "X Pos." and "Y Pos." labels

-- A small label held against the control it names: point is the label's side, relPoint the control's.
local function Caption(parent, text, point, subject, relPoint, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", LABEL_FONT)
    fs:SetPoint(point, subject, relPoint, 0, y)
    fs:SetText(text)
    return fs
end

local function KitX(column)
    return (column - 1) * (KIT_W + KIT_GAP)
end

-- The title over the grid, then one page row for each of the top, middle and bottom texts.
local function MakeTiers(h)
    local head = CreateFrame("Frame", nil, h.parent)
	local WHERE = { "on the left side of", "in the middle of", "on the right side of" }
    for column = 1, 3 do
        local title = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("CENTER", head, "LEFT", KitX(column) + KIT_W / 2, 2)
        ddTitles[column] = title
        local hit = CreateFrame("Frame", nil, head) -- an invisible frame over the text, to catch the mouse
        hit:SetAllPoints(title)
        hit:EnableMouse(true)
		Tip(hit, function() return title:GetText() end, "Select up to 3 stats to display " .. WHERE[column]
		.. " the Standalone Bar. \n\n(Toggle the Standalone Bar between XP/Rep to edit the other stats here.)")
    end
    SetTitles(RepMode())
    h.AddRow({ frame = head, height = 20 })

    local made = {}
    for _, key in ipairs({ "top", "middle", "bottom" }) do
        local frame = CreateFrame("Frame", nil, h.parent)
        local tier = { frame = frame, refreshers = {} }
        h.AddRow({ frame = frame, height = LINE_H * 3.5}).refresh = function()
            SetTitles(RepMode())
            for _, refresh in ipairs(tier.refreshers) do refresh() end
        end
        made[key] = tier
    end
    return made
end

local function Half()
    return max(1, floor((B.main.width or 600) / 2 + 0.5))
end

-- The game's slider keeps the range it was set up with, so the X sliders are set up again when the bar's width
-- changes while the page is open (the Width slider, the grip, full width). Closed, the page does it on opening.
local hooked = false
local function HookBarWidth()
    if hooked then return end
    hooked = true
    B.main.frame:HookScript("OnSizeChanged", function()
        if not xRows[1] or not firstFrame:IsVisible() then return end
        if Half() == shownHalf then return end
        for _, setup in ipairs(xRows) do setup() end
    end)
end

-- A small button that steps through the alignments: L, C, R.
local function AlignButton(parent, Get, Set)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(28, 23)
    button.Sync = function()
        local v = Get()
        button:SetText(v == "left" and "L" or v == "right" and "R" or "C")
    end
    button:SetScript("OnClick", function()
        for i, o in ipairs(ALIGN_OPTIONS) do
            if o[1] == Get() then
                Set(ALIGN_OPTIONS[i % #ALIGN_OPTIONS + 1][1])
                break
            end
        end
        button.Sync()
    end)
    Tip(button, "Text Alignment", "Which part of "
        .. "the text to anchor to.\n\nClick to cycle the 3 alignments: Left, Centered, or Right.")
    button.Sync()
    return button
end

-- The X position: an edit box in pixels and a slider over the column's part of the bar. Returns Sync and
-- SetEnabled.
local function XControl(h, f, boxRow, line, xKey, xSetting)
    local db = h.db
    local ok, slider = pcall(CreateFrame, "Frame", nil, f, "MinimalSliderWithSteppersTemplate")
    if not (ok and slider and slider.Init and Settings.CreateSliderOptions and MinimalSliderWithSteppersMixin
        and MinimalSliderWithSteppersMixin.Event) then
        -- A client without this slider: the arrows and number box, in percent.
        local stepper = Stepper(f, {
            get = function() return floor((tonumber(db[xKey]) or 0) + 0.5) end,
            set = function(n) xSetting:SetValue(n) end,
            min = -X_MAX, max = X_MAX, step = 1, shift = 10, unit = "%",
            tipTitle = "X Position", tipText = "Position along the bar: -100 left end, 0 middle, +100 right end.",
        })
        stepper.Place(f, 0)
        return stepper.Sync, stepper.SetShown
    end

    local box = CreateFrame("EditBox", nil, boxRow, "InputBoxTemplate")
    box:SetSize(40, 20)
    box:SetPoint("LEFT", boxRow, "LEFT", 80, 0)
    box:SetAutoFocus(false)
    box:SetJustifyH("CENTER")
    box:SetMaxLetters(6)
    local label = Caption(boxRow, "X Pos.", "BOTTOM", box, "TOP", 4)
	slider:SetWidth(KIT_W)
    slider:SetPoint("LEFT", f, "LEFT", 0, 0)

    local half = Half()
    local syncing, enabled = false, true
    local target = slider.Slider or slider -- what the pointer is over, for the tooltip
    local ShowSliderTip, ShowBoxTip -- made below
    -- The hitbox on the template's slider is 40px high, much taller than its appearance: cut 10 off the top and bottom,
    -- so it does not catch clicks meant for the controls around it.
    target:SetHitRectInsets(0, 0, 10, 10)
    -- Holding an arrow repeats its step, after the same pause and at the same rate as the other arrows here. The
    -- arrow's own click still makes the first step.
    local function Stop(self) self:SetScript("OnUpdate", nil) end
    local function Hold(self, elapsed)
        if not self:IsEnabled() then return Stop(self) end
        self.held = self.held + elapsed
        while self.held >= HOLD_DELAY + HOLD_RATE do
            self.held = self.held - HOLD_RATE
            target:SetValue(target:GetValue() + self.dir)
        end
    end
    for dir, arrow in pairs({ [-1] = slider.Back, [1] = slider.Forward }) do
        arrow.dir = dir
        arrow:HookScript("OnMouseDown", function(self, button)
            if button ~= "LeftButton" or not self:IsEnabled() then return end
            self.held = 0
            self:SetScript("OnUpdate", Hold)
        end)
        arrow:HookScript("OnMouseUp", Stop)
        arrow:HookScript("OnHide", Stop)
    end
    local range = X_RANGE[line[8]]

    local function Percent()
        return min(X_MAX, max(-X_MAX, tonumber(db[xKey]) or 0))
    end
    local function Pixels()
        return floor(Percent() / 100 * half + 0.5)
    end
    -- From a pixel position: saved as a percent of the bar's half width. Limited by X_MAX only.
    local function Commit(px)
        local limit = floor(half * X_MAX / 100 + 0.5)
        px = min(limit, max(-limit, px))
        local percent = floor(px / half * 100 * 1000 + 0.5) / 1000
        if percent ~= db[xKey] then xSetting:SetValue(percent) end
    end
    local function SetEnabled(on)
        enabled = on
        slider:SetEnabled(on)
        box:SetEnabled(on)
        if not on then box:ClearFocus() end
        slider:SetAlpha(on and 1 or 0.45)
        box:SetAlpha(on and 1 or 0.45)
        label:SetAlpha(on and 1 or 0.45)
    end
    local function Sync()
        local px = Pixels()
        syncing = true
        slider:SetValue(px) -- a value past the slider's range leaves the thumb at that end; nothing is saved
        syncing = false
        box:SetText(tostring(px))
        if GameTooltip:IsOwned(box) then ShowBoxTip() end
    end
    local function Setup()
        half = Half()
        shownHalf = half
        local options = Settings.CreateSliderOptions(floor(range[1] * half + 0.5), floor(range[2] * half + 0.5), 1)
        syncing = true
        slider:Release()
        slider:Init(Pixels(), options.minValue, options.maxValue, options.steps, options.formatters)
        syncing = false
        box:SetText(tostring(Pixels()))
        SetEnabled(enabled)
    end

    local BEYOND = "Go beyond the slider's range by typing a value or scrolling with Ctrl/Shift over the box."
    ShowSliderTip = function()
        GameTooltip:SetOwner(target, "ANCHOR_TOP")
        GameTooltip:AddLine(("X Position: %d"):format(Pixels()), 1, 1, 1)
        GameTooltip:AddLine("Text placement along the bar, in pixels from its middle. \n\n" .. BEYOND,
            nil, nil, nil, true)
        GameTooltip:Show()
    end
    ShowBoxTip = function()
        GameTooltip:SetOwner(box, "ANCHOR_RIGHT")
        GameTooltip:AddLine(("X Position: %.1f%%"):format(Percent()), 1, 1, 1)
        GameTooltip:AddLine(Pixels() .. " pixels from the middle(0) of the bar; (-left, +right). \n\n" .. BEYOND,
            nil, nil, nil, true)
        GameTooltip:Show()
    end
    for _, part in pairs({ target, slider.Back, slider.Forward }) do
        part:HookScript("OnEnter", ShowSliderTip)
        part:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end
    box:HookScript("OnEnter", ShowBoxTip)
    box:HookScript("OnLeave", function() GameTooltip:Hide() end)

    slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
        if syncing then return end
        Commit(value)
        if GameTooltip:IsOwned(target) then ShowSliderTip() end
    end, f)
    box:SetScript("OnEnterPressed", function(self)
        local typed = tonumber(self:GetText())
        self:ClearFocus()
        if typed then Commit(floor(typed + 0.5)) end
        Sync()
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        Sync()
    end)
    box:SetScript("OnEditFocusLost", Sync)
    -- Ctrl + wheel: 1 pixel; Shift + wheel: 10 (unmodified scroll reserved for UI menu).
    local function Nudge(direction, units)
        if not enabled then return end
        Commit(Pixels() + direction * units)
        Sync()
    end
    ModWheel(box, Nudge)
    ModWheel(target, Nudge)

    xRows[#xRows + 1] = Setup
    Setup()
    HookBarWidth()
    return Sync, SetEnabled
end

-- One kit for each of the Standalone bar's text anchors (Options.lua's TextRow calls this first and
-- stops if it returns true). The XP or Reputation choice shows, whichever the bar tracks now; with none chosen the
-- rest of the kit is greyed out:
--     Size      X Pos.      Y Pos.
--   [Size ^v]  [X pixels]  [Y ^v]
--   <----------- slider ----------->
--   [Align]  [XP or Reputation text v]
function TA.TextRow(h, _showKey, title, _tooltip, sizeKey)
    local line = BY_SIZE_KEY[sizeKey]
    if not line then return false end
    tiers = tiers or MakeTiers(h)
    local name, column, place = line[1], line[8], line[9]
    local xpKey, repKey = name .. "Xp", name .. "Rep"
    local alignKey, xKey, yKey = name .. "Align", name .. "X", name .. "Y"
    local db, watchers = h.db, h.watchers
    local tier = tiers[place]

    local xpSetting = h.Register(xpKey, title .. " XP Text")
    local repSetting = h.Register(repKey, title .. " Reputation Text")
    local sizeSetting = h.Register(sizeKey, title .. " Size")
    local alignSetting = h.Register(alignKey, title .. " Alignment")
    local xSetting = h.Register(xKey, title .. " X Position")
    local ySetting = h.Register(yKey, title .. " Height")

    local function Line(number)
        local f = CreateFrame("Frame", nil, tier.frame)
        f:SetSize(KIT_W, LINE_H)
        f:SetPoint("TOPLEFT", tier.frame, "TOPLEFT", KitX(column), -(number - 1) * LINE_H)
        return f
    end
    local KR1, KR2, KR3 = Line(1.25), Line(2.36), Line(3.4)

    -- The same setting on every kit: one group for XP stats, one for reputation.
    local xpKeys, repKeys = {}, {}
    for _, other in ipairs(LINES) do
        xpKeys[#xpKeys + 1] = other[1] .. "Xp"
        repKeys[#repKeys + 1] = other[1] .. "Rep"
    end

    -- Two dropdowns in the same place, one for each choice; which one is shown is what the bar is tracking.
    local xpDD = ChoiceDropdown(KR3, KIT_W - 30, XP_OPTIONS, function() return db[xpKey] end,
        function(value) SwapPick(h, xpKeys, xpKey, xpSetting, value) end,
        function(value) return IsTaken(h, xpKeys, xpKey, value) end)
    local repDD = ChoiceDropdown(KR3, KIT_W - 30, REP_OPTIONS, function() return db[repKey] end,
        function(value) SwapPick(h, repKeys, repKey, repSetting, value) end,
        function(value) return IsTaken(h, repKeys, repKey, value) end)
    for _, d in ipairs({ xpDD, repDD }) do
        TintDropdown(d, UI_TINT1)
        d:SetPoint("LEFT", KR3, "LEFT", 30, 0)
    end
    Tip(xpDD, "XP Text", "Select XP stats to display, or " .. EMPTY .. " to hide text at this position. "
        .. "\n\n(Track reputation on the bar to edit reputation stats instead.)")
    Tip(repDD, "Reputation Text", "Select Rep stats to display while tracking reputation, or " .. EMPTY
        .. " to hide text at this position. \n\n(You can't edit XP stats while the bar shows reputation.)")

    local SyncX, EnableX = XControl(h, KR2, KR1, line, xKey, xSetting)
    local size = Stepper(KR1, {
        get = function() return tonumber(db[sizeKey]) or 100 end,
        set = function(n) sizeSetting:SetValue(n) end,
        min = h.sizeMin, max = h.sizeMax, snap = SIZE_STEP, unit = "%",
        tipTitle = "Text Size", tipText = "Size of the chosen text, after the bar scaling settings, "
            .. "above. \n\nClick/Hold the arrows, or Ctrl/Shift+Scroll on the box to adjust.",
    })
    size.Place(KR1, 0)
    local sizeLabel = Caption(KR1, "Size", "BOTTOM", size.box, "TOP", 4)

    local align = AlignButton(KR3, function() return db[alignKey] end,
        function(value) alignSetting:SetValue(value) end)
    align:SetPoint("LEFT", KR3, "LEFT", 0, 0)
    local alignLabel = Caption(KR3, "Align", "BOTTOM", align, "TOP", 3)
    alignLabel:Hide() -- would overlap the slider above

    local from = place == "top" and "the bar's top edge. " or place == "bottom" and "the bar's bottom edge. "
        or "the middle of the bar. "
    local height = Stepper(KR1, {
        get = function() return tonumber(db[yKey]) or 0 end,
        set = function(n) ySetting:SetValue(n) end,
        min = -99, max = 99, step = 1, shift = 10, unit = "px", width = 28, -- fits "-99"
        tipTitle = "Y Offset", tipText = "Vertical position of the text, relative to " .. from
            .. "(+Up, -Down). \n\nType a #, Click/Hold the arrows, or Ctrl/Shift+Scroll on the #box.",
    })
    height.Place(KR1, KIT_W - 72)
    local yLabel = Caption(KR1, "Y Pos.", "BOTTOM", height.box, "TOP", 4)

    local function SyncActive()
        local on = db[RepMode() and repKey or xpKey] ~= "none"
        size.SetShown(on)
        height.SetShown(on)
        align:SetEnabled(on)
        align:SetAlpha(on and 1 or 0.45)
        EnableX(on)
        for _, caption in ipairs({ sizeLabel, alignLabel, yLabel }) do
            caption:SetAlpha(on and 1 or 0.45)
        end
    end
    local function SyncMode()
        local rep = RepMode()
        xpDD:SetShown(not rep)
        repDD:SetShown(rep)
        xpDD.Sync()
        repDD.Sync()
        SyncActive()
    end
    local function Refresh()
        for _, d in ipairs({ xpDD, repDD }) do -- put back each time the page opens, as before
            d:ClearAllPoints()
            d:SetPoint("LEFT", KR3, "LEFT", 30, 0)
            d:SetWidth(KIT_W - 30)
        end
        SyncMode()
        SyncX()
        size.Sync()
        align.Sync()
        height.Sync()
    end

    tier.refreshers[#tier.refreshers + 1] = Refresh
    modeRows[#modeRows + 1] = SyncMode
    watchers[xpKey] = SyncMode
    watchers[repKey] = SyncMode
    watchers[sizeKey] = size.Sync
    watchers[alignKey] = align.Sync
    watchers[xKey] = SyncX
    watchers[yKey] = height.Sync
    firstFrame = firstFrame or KR1
    Refresh()
    return true
end

--------------------------------------------------------------------------------
-- The default bars' text: experience and reputation side by side
--------------------------------------------------------------------------------

-- A grid: row labels down the left, then a Left, Center and Right column.
--                  Left          Center        Right
--   Rep Text Size  [slider]      [slider]      [slider]
--   Rep Bar Text   [text v]      [text v]      [text v]
--   XP Bar Text    [text v]      [text v]      [text v]
--   XP Text Size   [slider]      [slider]      [slider]
--   XP Text Labels [x]
local DB_LABEL_X, DB_COL_X, DB_COL_W, DB_COL_GAP = 14, 112, 158, 8
local DB_SIZE_ROW_H = 40 -- the slider, with its number above it
local DB_VALUE_Y = 16 -- how far the number sits above the middle of the slider

-- The experience bar's setting -> its column and the reputation bar's setting in the same column.
local SLOT_ROWS = {
    defaultLeft = { 1, "repLeft", "Left" },
    defaultCentre = { 2, "repCentre", "Center" },
    defaultRight = { 3, "repRight", "Right" },
}
local REP_ROWS = { repLeft = "defaultLeft", repCentre = "defaultCentre", repRight = "defaultRight" }
-- The default bars' two swap groups.
local XP_GROUP = { "defaultLeft", "defaultCentre", "defaultRight" }
local REP_GROUP = { "repLeft", "repCentre", "repRight" }

local slotRows = {}
local grid -- the grid's frames, made with the first column

local function ColumnX(column)
    return DB_COL_X + (column - 1) * (DB_COL_W + DB_COL_GAP)
end

-- A row's name, against the left edge, with its tool-tip. y: from the row's bottom, for the size rows.
local function RowLabel(f, text, y, tip)
    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if y then
        fs:SetPoint("LEFT", f, "BOTTOMLEFT", DB_LABEL_X, y)
    else
        fs:SetPoint("LEFT", f, "LEFT", DB_LABEL_X, 0)
    end
    fs:SetText(text)
    local hit = CreateFrame("Frame", nil, f) -- an invisible frame over the text, to catch the mouse
    hit:SetAllPoints(fs)
    hit:EnableMouse(true)
    Tip(hit, text, tip)
    return fs
end

-- The column titles and the four rows under them, in page order.
local function MakeGrid(h)
    local function NewRow(height)
        local f = CreateFrame("Frame", nil, h.parent)
        return f, h.AddRow({ frame = f, height = height })
    end
    local head, headRow = NewRow(20)
    for column, text in ipairs({ "Left", "Middle", "Right" }) do
        local fs = head:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetPoint("CENTER", head, "LEFT", ColumnX(column) + DB_COL_W / 2, -2)
        fs:SetText(text)
    end
    local g = {}
    g.repSize, g.repText = NewRow(DB_SIZE_ROW_H), NewRow(26) -- on top, as the game stacks its bars
    g.xpText, g.xpSize = NewRow(26), NewRow(DB_SIZE_ROW_H)
    -- Each time the page opens, every dropdown and slider in the grid reads its setting again.
    g.sides = {}
    headRow.refresh = function()
        for _, side in ipairs(g.sides) do side.Refresh() end
    end
    RowLabel(g.xpSize, "XP Text Size", 12, "Size of each text on the Default Experience Bar.")
    RowLabel(g.xpText, "XP Bar Stats", nil, "Choose up to 3 XP stats to display on the Default Experience Bar."
        .. "\n\n(The timed stats are based on your current logged-in Session.)")
    RowLabel(g.repText, "Rep Bar Stats", nil, "Choose up to 3 Rep stats to display on the Default Reputation Bar."
        .. "\n\n(At Level cap, certain stats are naturally hidden.)")
    RowLabel(g.repSize, "Rep Text Size", 12, "Size of each text on the Default Reputation Bar.")
    return g
end

-- The game's slider for a Text Size, its number above the middle. Returns Sync (set up again from the setting),
-- Set (move to the setting's value) and SetEnabled, or nil on a client without the slider.
local function SizeSlider(h, parent, x, sizeKey, sizeSetting, title)
    local ok, slider = pcall(CreateFrame, "Frame", nil, parent, "MinimalSliderWithSteppersTemplate")
    if not (ok and slider and slider.Init and MinimalSliderWithSteppersMixin
        and MinimalSliderWithSteppersMixin.Event) then
        return
    end
    slider:SetSize(DB_COL_W, 20)
    slider:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, 2)

    local options = Settings.CreateSliderOptions(h.sizeMin, h.sizeMax, SIZE_STEP)
    local labels = MinimalSliderWithSteppersMixin.Label
    options:SetLabelFormatter(labels.Top or labels.Right, function(value) return ("%d%%"):format(value) end)

    -- The template's own spot for the number overlaps the thumb here.
    if slider.TopText then
        slider.TopText:ClearAllPoints()
        slider.TopText:SetPoint("CENTER", slider, "CENTER", 0, DB_VALUE_Y)
    end

    local syncing = false
    local function Value() return tonumber(h.db[sizeKey]) or 100 end
    local function Sync()
        syncing = true
        slider:Release()
        slider:Init(Value(), options.minValue, options.maxValue, options.steps, options.formatters)
        syncing = false
    end
    slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
        if not syncing then sizeSetting:SetValue(value) end
    end, parent)

    local target = slider.Slider or slider
    for _, part in pairs({ target, slider.Back, slider.Forward }) do
        Tip(part, title, "Size of this text.\n\nDrag, click the arrows, or Ctrl/Shift+Scroll on the slider.")
    end
    -- To the next multiple of the step, as the old arrows did.
    ModWheel(target, function(direction)
        if not target:IsEnabled() then return end
        local n = direction > 0 and (floor(Value() / SIZE_STEP) + 1) * SIZE_STEP
            or (math.ceil(Value() / SIZE_STEP) - 1) * SIZE_STEP
        sizeSetting:SetValue(min(h.sizeMax, max(h.sizeMin, n)))
    end)

    -- Only moves the thumb: setting the slider up again in the middle of a drag would interrupt it.
    local function Set()
        syncing = true
        slider:SetValue(Value())
        syncing = false
    end

    Sync()
    return { Sync = Sync, Set = Set, SetEnabled = function(on) slider:SetEnabled(on) end }
end

-- One bar's half of a column: its text dropdown and its size slider. tip: a function giving the tooltip, as it is filled in later.
local function SlotSide(h, textRow, sizeRow, column, key, name, tip, sizeKey, choices, group)
    local db = h.db
    local setting = h.Register(key, name)
    local sizeSetting = h.Register(sizeKey, name .. " Size")
    local x = ColumnX(column)
    local dd = ChoiceDropdown(textRow, DB_COL_W, choices, function() return db[key] end,
        function(value) SwapPick(h, group, key, setting, value) end,
        function(value) return IsTaken(h, group, key, value) end)
    TintDropdown(dd, UI_TINT1)
    local function Place()
        dd:ClearAllPoints()
        dd:SetPoint("LEFT", textRow, "LEFT", x, 0)
        dd:SetWidth(DB_COL_W)
    end
    Place()
    Tip(dd, name, tip)

    local size = SizeSlider(h, sizeRow, x, sizeKey, sizeSetting, name .. " Size")
    if not size then
        -- No slider on this client: the arrows and number box.
        local stepper = Stepper(sizeRow, {
            get = function() return tonumber(db[sizeKey]) or 100 end,
            set = function(n) sizeSetting:SetValue(n) end,
            min = h.sizeMin, max = h.sizeMax, snap = SIZE_STEP, unit = "%",
            tipTitle = name .. " Size", tipText = "Size of this text.",
        })
        stepper.Place(sizeRow, x + (DB_COL_W - STEPPER_W) / 2)
        size = { Sync = stepper.Sync, Set = stepper.Sync, SetEnabled = stepper.SetShown }
    end

    local side = {}
    function side.Sync()
        size.SetEnabled(db[key] ~= "none")
    end
    function side.Refresh()
        Place()
        dd.Sync()
        size.Sync()
        side.Sync()
    end
    h.watchers[key] = function()
        dd.Sync()
        side.Sync()
    end
    h.watchers[sizeKey] = size.Set
    side.Sync()
    return side
end

-- Options.lua's SlotRow calls this first and stops if it returns true. Each position (Left, Center, Right) is one
-- column of the grid. The experience bar's call fills the whole column; the reputation bar's call, which follows,
-- only gives its tool-tip.
function TA.SlotRow(h, key, name, tooltip, sizeKey)
    local slot = SLOT_ROWS[key]
    if slot then
        grid = grid or MakeGrid(h)
        local column, repKey, title = slot[1], slot[2], slot[3]
        local entry = { xpTip = tooltip, repTip = "" }
        local function Choices(list, tips)
            return function()
                local out = {}
                for _, choice in ipairs(list()) do out[#out + 1] = { choice.key, choice.name, tips[choice.key] } end
                return out
            end
        end
        local xpSide = SlotSide(h, grid.xpText, grid.xpSize, column, key, "Experience Bar " .. title .. " Text",
            function() return entry.xpTip end, sizeKey, Choices(ns.Core.SkinSlots, XP_TIPS), XP_GROUP)
        local repSide = SlotSide(h, grid.repText, grid.repSize, column, repKey, "Reputation Bar " .. title .. " Text",
            function() return entry.repTip end, repKey .. "Size", Choices(ns.Core.RepSlots, REP_TIPS), REP_GROUP)
        grid.sides[#grid.sides + 1] = xpSide
        grid.sides[#grid.sides + 1] = repSide
        slotRows[key] = entry
        return true
    end
    local xpKey = REP_ROWS[key]
    if xpKey and slotRows[xpKey] then
        slotRows[xpKey].repTip = tooltip
        return true
    end
    return false
end

-- Options.lua's Checkbox calls this first and stops if it returns true. XP Text Labels lines up with the grid's row
-- names, with its box right after the name.
function TA.Checkbox(h, key, name, tooltip)
    if key ~= "defaultLabels" then return false end
    local f = CreateFrame("Frame", nil, h.parent)
    local label = RowLabel(f, name, nil, tooltip)

    local setting = h.Register(key, name)
    local check = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("LEFT", label, "RIGHT", 8, 0)
    Tip(check, name, tooltip)
    check:SetScript("OnClick", function(self) setting:SetValue(self:GetChecked() and true or false) end)
    local function Sync() check:SetChecked(h.db[key] and true or false) end
    Sync()
    h.watchers[key] = Sync
    h.AddRow({ frame = f, height = 26 }).refresh = Sync
    return true
end

--------------------------------------------------------------------------------
-- Mousewheel input on the sliders
--------------------------------------------------------------------------------

-- The page's sliders from the game: Ctrl + wheel moves one step, Shift + wheel ten; the wheel alone scrolls the page.
-- Called once, after the page's rows are made.
function TA.WheelRows(h)
    for _, row in ipairs(h.rows) do
        local data = row.initializer and row.initializer.data
        local frame = row.frame
        local control = frame and (frame.SliderWithSteppers or (frame.Control and frame.Control.SliderWithSteppers))
        local slider = control and control.Slider
        if data and data.options and slider and slider.GetValue and slider.GetMinMaxValues then
            ModWheel(slider, function(direction, units)
                local low, high = slider:GetMinMaxValues()
                local step = slider.GetValueStep and slider:GetValueStep() or 0
                if not step or step <= 0 then step = (high - low) / max(1, data.options.steps or 100) end
                local value = min(high, max(low, slider:GetValue() + direction * units * step))
                if control.SetValue then
                    control:SetValue(value)
                else
                    slider:SetValue(value)
                end
            end)
        end
    end
end
