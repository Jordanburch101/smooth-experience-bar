-- Settings page in the game's AddOns options, built on the native Settings API.
-- Values live directly in the character's profile; changes are forwarded to ns.Core.OnSettingChanged.
--
-- The page is a canvas: one frame of ours, with every row drawn by the game's own row template on a
-- frame of ours, so it looks like the game's pages. It is not a vertical layout list. The game
-- reuses that list's row frames for every category, and on Forever rows set up by our code carried
-- our taint into the Social page, which then had its protected IsUserOAuthed blocked in our name.
-- So nothing is added to the game's lists, and every row is built once at login while the page is
-- hidden, never while the settings panel is open.

local ADDON_NAME, ns = ...

local Options = {}
ns.Options = Options

-- The settings list's own measurements (Blizzard_SettingsList.xml), so the page lines up with the
-- game's: the header strip, where the list sits under it, the row padding, and the row heights.
local HEADER_H, TITLE_X, TITLE_Y = 50, 7, -22
local LIST_X, LIST_Y, LIST_RIGHT, LIST_BOTTOM = -15, -2, -20, -2
local PAD, PAD_LEFT, SPACING = 10, 25, 9
local ROW_H, SECTION_H, SUBHEAD_H = 26, 45, 22
-- A row's controls start this far left of its centre, and its label ends just before them
-- (SettingsListElementMixin, SettingsSliderControlMixin).
local CONTROL_X = -80
-- The default bar's text rows: a narrower dropdown, and its size slider beside it.
local SLOT_DROPDOWN_W, SLOT_SLIDER_W, SLOT_GAP = 160, 180, 10
-- Text Size, in percent of the size the line has at the bar's height.
local SIZE_MIN, SIZE_MAX, SIZE_STEP = 50, 200, 5

local category, canvas, content, db, defaults
local rows = {} -- { frame, initializer, height, when, refresh }, in page order
local registered = {}
local layoutKit -- what TextLayout.lua's rows take from this file; made in Register
local watchers = {} -- setting key -> a function to call when it changes, for controls of our own
local LayoutRows

-- The section rows go in: a section for one of the bars shows only while that bar is used, so the
-- page follows the Experience Bar choice. when is a function saying whether its rows show.
local section
-- The settings that decide which rows show; changing one lays the page out again.
local LAYOUT_KEYS = { standaloneBar = true, defaultBars = true, separateTracks = true }

local function Register(key, name)
    local default = defaults[key]
    local setting = Settings.RegisterAddOnSetting(category, ADDON_NAME .. "_" .. key, key, db, type(default), name, default)
    setting:SetValueChangedCallback(function(_, value)
        ns.Core.OnSettingChanged(key, value)
        if LAYOUT_KEYS[key] then LayoutRows() end
        if watchers[key] then watchers[key](value) end
    end)
    registered[key] = setting
    return setting
end

-- A row: a frame of ours made from the initializer's template. The template's code finds its
-- initializer through GetElementData, as it does in the game's list. when, if given, narrows the
-- section's own condition for this row.
local function AddRow(row, when)
    local inSection = section
    row.height = row.height or ROW_H
    row.when = function() return (not inSection or inSection()) and (not when or when()) end
    rows[#rows + 1] = row
    return row
end

-- setup, if given, adjusts the frame before its first Init.
local function Row(initializer, height, when, setup)
    local frame = CreateFrame("Frame", nil, content, initializer:GetTemplate())
    frame.GetElementData = function() return initializer end
    if setup then setup(frame) end
    initializer:InitFrame(frame)
    return AddRow({ frame = frame, initializer = initializer, height = height }, when)
end

local function Header(text, when, tooltip)
    section = when
    Row(CreateSettingsListSectionHeaderInitializer(text, tooltip), SECTION_H)
end

-- A header that always shows, with a checkbox beside its text that shows or hides the rows under it.
local function ToggleHeader(key, name, used, tooltip, checkTip)
    section = nil -- so the header row itself never hides
    local row = Row(CreateSettingsListSectionHeaderInitializer(name, tooltip), SECTION_H)
    local setting = Register(key, name)
    local check = CreateFrame("CheckButton", nil, row.frame, "UICheckButtonTemplate")
    check:SetSize(30, 30)
    check:SetPoint("LEFT", row.frame.Title, "RIGHT", 4, 0)
    check:SetScript("OnClick", function(self) setting:SetValue(self:GetChecked() and true or false) end)
    local function Sync() check:SetChecked(db[key]) end
    row.refresh, watchers[key] = Sync, Sync
    Sync()
    if ns.TextLayout then ns.TextLayout.Tip(check, name, checkTip) end
    section = used -- the rows after this follow the checkbox
end

-- A group inside a section: white text, smaller than a section's, with a faint line after it.
local function SubHeader(text)
    local frame = CreateFrame("Frame", nil, content)
    local label = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("BOTTOMLEFT", 17, 4)
    label:SetText(text)
    local line = frame:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 1, 1, 0.15)
    line:SetPoint("LEFT", label, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", frame, "RIGHT", -20, 0)
    line:SetHeight(1)
    AddRow({ frame = frame, height = SUBHEAD_H })
end

local function Checkbox(key, name, tooltip, when)
    -- TextLayout.lua lines up XP Text Labels under the default bar's text column.
    if ns.TextLayout and layoutKit and ns.TextLayout.Checkbox(layoutKit, key, name, tooltip) then return end
    Row(Settings.CreateCheckboxInitializer(Register(key, name), nil, tooltip), nil, when)
end

local function SliderOptions(minValue, maxValue, step, format)
    local sliderOptions = Settings.CreateSliderOptions(minValue, maxValue, step)
    sliderOptions:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right, function(value)
        return format:format(value)
    end)
    return sliderOptions
end

local function Slider(key, name, tooltip, minValue, maxValue, step, format)
    Row(Settings.CreateSliderInitializer(Register(key, name), SliderOptions(minValue, maxValue, step, format), tooltip))
end

local SIZE_TOOLTIP = "Size of this text. 100% is normal size, also scaled by Bar Height above."
local sizeOptions -- shared by every Text Size slider; made on first use, once the Settings API is checked

local function SizeOptions()
    sizeOptions = sizeOptions or SliderOptions(SIZE_MIN, SIZE_MAX, SIZE_STEP, "%d%%")
    return sizeOptions
end

-- One of the Standalone Bar's text lines: whether it shows, and its size beside it.
local function TextRow(showKey, name, tooltip, sizeKey)
    -- TextLayout.lua draws the Standalone Bar's text rows (placement controls beside the size); the game's own
    -- checkbox-and-slider row below is the fallback.
    if ns.TextLayout and layoutKit and ns.TextLayout.TextRow(layoutKit, showKey, name, tooltip, sizeKey) then return end
    local show, size = Register(showKey, name), Register(sizeKey, name .. " Size")
    if CreateSettingsCheckboxSliderInitializer then
        Row(CreateSettingsCheckboxSliderInitializer(show, name, tooltip, size, SizeOptions(), name .. " Size", SIZE_TOOLTIP))
    else
        Row(Settings.CreateCheckboxInitializer(show, nil, tooltip))
        Row(Settings.CreateSliderInitializer(size, SizeOptions(), SIZE_TOOLTIP))
    end
end

local swatches = {} -- a function for each swatch, to show the colour in use

local function RefreshSwatches()
    for _, refresh in ipairs(swatches) do refresh() end
end

local function HexColour(r, g, b)
    return ("%02X%02X%02X"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- A colour: whether it is the player's own, and a swatch beside it that opens the game's colour picker, off
-- while the usual one is used (the game's own checkbox-and-swatch row). The swatch shows the colour in use
-- either way. what is what it colours, for Core.CurrentColour.
local function ColourRow(customKey, key, name, what, tooltip)
    if not (CreateSettingsCheckboxWithColorSwatchInitializer and ColorPickerFrame
        and ColorPickerFrame.SetupColorPickerAndShow) then
        return
    end
    local custom, colour = Register(customKey, "Custom " .. name), Register(key, name)
    local function Current() return CreateColor(ns.Core.CurrentColour(what)) end
    -- Opening the picker reports the colour it opened on, which leaves the setting as it was.
    local function OpenPicker()
        local before = colour:GetValue()
        local r, g, b = ns.Core.CurrentColour(what)
        local start = HexColour(r, g, b)
        ColorPickerFrame:SetupColorPickerAndShow({
            r = r, g = g, b = b, hasOpacity = false,
            swatchFunc = function()
                local hex = HexColour(ColorPickerFrame:GetColorRGB())
                colour:SetValue(hex == start and before or hex)
            end,
            cancelFunc = function() colour:SetValue(before) end,
        })
    end
    local row = Row(CreateSettingsCheckboxWithColorSwatchInitializer(custom, tooltip, OpenPicker, true, false, Current,
        name, "Click to pick the colour."))
    local swatch = row.frame.ColorSwatch
    row.refresh = function()
        swatch:SetColor(Current())
        swatch:SetAlpha(custom:GetValue() and 1 or 0.4)
    end
    row.refresh()
    swatches[#swatches + 1] = row.refresh
    watchers[customKey], watchers[key], watchers.theme = RefreshSwatches, RefreshSwatches, RefreshSwatches
end

local function Dropdown(setting, tooltip, getOptions, when)
    Row(Settings.CreateDropdownInitializer(setting, getOptions, tooltip), nil, when)
end

-- One of the default bar's texts: what shows there, and its size beside it, greyed out while the empty choice is selected.
local function SlotRow(key, name, tooltip, getOptions, sizeKey)
    -- TextLayout.lua draws the default bars' three text positions as one row each, experience and reputation together.
    if ns.TextLayout and layoutKit and ns.TextLayout.SlotRow(layoutKit, key, name, tooltip, sizeKey) then return end
    local sizeSetting = Register(sizeKey, name .. " Size")
    local options = SizeOptions()
    local row = Row(Settings.CreateDropdownInitializer(Register(key, name), getOptions, tooltip), nil, nil,
        function(frame) frame.forceSteppersHidden = true end)
    local frame = row.frame
    local control = frame.Control
    if not (control and control.Dropdown and MinimalSliderWithSteppersMixin.Event) then
        Row(Settings.CreateSliderInitializer(sizeSetting, options, SIZE_TOOLTIP))
        return
    end
    control:ClearAllPoints()
    control:SetPoint("LEFT", frame, "CENTER", CONTROL_X, 3)
    control:SetWidth(SLOT_DROPDOWN_W)
    control.Dropdown:SetWidth(SLOT_DROPDOWN_W)

    local slider = CreateFrame("Frame", nil, frame, "MinimalSliderWithSteppersTemplate")
    slider:SetWidth(SLOT_SLIDER_W)
    slider:SetPoint("LEFT", control, "RIGHT", SLOT_GAP, 0)
    slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
        sizeSetting:SetValue(value)
    end, frame)
    if Mixin and DefaultTooltipMixin and GenerateClosure and Settings.InitTooltip then
        Mixin(slider.Slider, DefaultTooltipMixin)
        slider.Slider:InitDefaultTooltipScriptHandlers()
        slider.Slider:SetCustomTooltipAnchoring(slider.Slider, "ANCHOR_RIGHT", 20, 0)
        slider.Slider:SetTooltipFunc(GenerateClosure(Settings.InitTooltip, name .. " Size", SIZE_TOOLTIP))
    end
    frame.SizeSlider = slider

    local function Enable() slider:SetEnabled(db[key] ~= "none") end
    -- As the game's rows do on each page open: release, then set up from the setting again.
    row.refresh = function()
        slider:Release()
        slider:Init(sizeSetting:GetValue(), options.minValue, options.maxValue, options.steps, options.formatters)
        Enable()
    end
    row.refresh()
    watchers[key] = Enable
    watchers[sizeKey] = function(value) slider:SetValue(value) end
end

-- Buttons sit in three columns. Each column's left edge is measured from the row's left edge.
local BUTTON_W, COLUMN_X = 180, { 30, 220, 410 }

-- A title over a dropdown, with an optional tooltip on the title.
local function DropdownLabel(dd, text, tip)
    local label = dd:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("BOTTOM", dd, "TOP", 0, 5) -- x, y nudge
    label:SetText(text)
    if tip and ns.TextLayout then
        local hit = CreateFrame("Frame", nil, dd) -- invisible, catches the mouse
        hit:SetAllPoints(label)
        hit:EnableMouse(true)
        ns.TextLayout.Tip(hit, text, tip)
    end
end

-- One row of up to three buttons. Each: { column, name, onClick, tooltip, when (optional) }.
local function ButtonRow(list, when)
    local frame = CreateFrame("Frame", nil, content)
    local buttons = {}
    for i, b in ipairs(list) do
        local column, name, onClick, tooltip = b[1], b[2], b[3], b[4]
        local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate") -- the game's red button art
        button:SetSize(BUTTON_W, 26)
        button:SetPoint("LEFT", frame, "LEFT", COLUMN_X[column], 0)
        button:SetText(name)
        button:SetScript("OnClick", function() onClick() end)
        if ns.TextLayout then ns.TextLayout.Tip(button, name, tooltip) end
        buttons[i] = button
    end
    local row = AddRow({ frame = frame }, when)
    -- LayoutRows calls this, so a button with its own condition can hide while the rest of its row stays.
    row.layout = function()
        for i, b in ipairs(list) do buttons[i]:SetShown(not b[5] or b[5]()) end
    end
end

local function SeparateUsed() return db.standaloneBar end
local function DefaultUsed() return db.defaultBars end
local function SeparateTracksRep() return SeparateUsed() and db.separateTracks ~= "xp" end
-- The reputation theme and text are for either reputation bar.
local function RepUsed() return db.defaultBars or SeparateTracksRep() end
-- A reputation bar shows now (the separate bar set to reputation at max level only counts there).
local function RepShowing() return ns.Core.RepShowing() end

-- What the separate bar tracks. -- auto is disabled now
local TRACKS = {
    { "xp", "Experience" },
    { "rep", "Reputation" },
    { "auto", "Experience, Reputation at Max Level" },
}

local function TrackOptions()
    local container = Settings.CreateControlTextContainer()
    for _, track in ipairs(TRACKS) do container:Add(track[1], track[2]) end
    return container:GetData()
end

-- Hovering a theme in the open menu shows it on the bar; the menu calls onEnter with the option.
local function PreviewOption(option)
    ns.Core.PreviewTheme(option.value)
end

local function ThemeOptions()
    local container = Settings.CreateControlTextContainer()
    for _, key in ipairs(ns.Themes.order) do
        local option = container:Add(key, ns.Themes.list[key].name)
        if option then option.onEnter = PreviewOption end
    end
    return container:GetData()
end

local function PreviewRepOption(option)
    ns.Core.PreviewRepTheme(option.value)
end

local function RepThemeOptions()
    local container = Settings.CreateControlTextContainer()
    for _, theme in ipairs(ns.Core.RepThemes()) do
        local option = container:Add(theme.key, theme.name)
        if option then option.onEnter = PreviewRepOption end
    end
    return container:GetData()
end

local function RepSlotOptions()
    local container = Settings.CreateControlTextContainer()
    for _, slot in ipairs(ns.Core.RepSlots()) do
        container:Add(slot.key, slot.name)
    end
    return container:GetData()
end

local function FontOptions()
    local container = Settings.CreateControlTextContainer()
    for _, font in ipairs(ns.Core.Fonts()) do
        container:Add(font.key, font.name)
    end
    return container:GetData()
end

local function SlotOptions()
    local container = Settings.CreateControlTextContainer()
    for _, slot in ipairs(ns.Core.SkinSlots()) do
        container:Add(slot.key, slot.name)
    end
    return container:GetData()
end

-- The page frame: the title and divider the game's list draws above its rows, and a scroll frame
-- for the rows where the list would be. The game parents and shows it when the category opens.
local function BuildPage(title)
    canvas = CreateFrame("Frame")
    canvas:Hide()

    local text = canvas:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
    text:SetPoint("TOPLEFT", TITLE_X, TITLE_Y)
    text:SetText(title)

    local divider = canvas:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(1, 1, 1, 0.15)
    divider:SetPoint("TOPLEFT", 0, -HEADER_H)
    divider:SetPoint("TOPRIGHT", LIST_RIGHT, -HEADER_H)
    divider:SetHeight(1)

    local scroll = CreateFrame("ScrollFrame", nil, canvas)
    scroll:SetPoint("TOPLEFT", LIST_X, -HEADER_H + LIST_Y)
    scroll:SetPoint("BOTTOMRIGHT", LIST_RIGHT, LIST_BOTTOM)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    scroll:SetScript("OnSizeChanged", function(_, width)
        if width and width > 0 then content:SetWidth(width) end
    end)

    if ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
        local bar = CreateFrame("EventFrame", nil, canvas, "MinimalScrollBar")
        ScrollUtil.InitScrollFrameWithScrollBar(scroll, bar)
        bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 0, -4)
        bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", -1, 7)
    else
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(self, delta)
            local offset = self:GetVerticalScroll() - delta * 30
            self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), offset)))
        end)
    end

    -- Each time the page opens every row reads its setting again, as the game's list does, so
    -- changes made elsewhere (/seb lock, dragging the grip, a copied profile) show.
    canvas:SetScript("OnShow", function()
        for _, row in ipairs(rows) do
            if row.initializer then
                row.initializer:Resetter(row.frame)
                row.initializer:InitFrame(row.frame)
            end
            if row.refresh then row.refresh() end
        end
        LayoutRows()
    end)
end

-- Places the rows that show, one under the other, and hides the rest (the sections of a bar not in
-- use). Only moves and hides frames of ours, so it is safe while the settings panel is open.
function LayoutRows()
    local y = PAD
    for _, row in ipairs(rows) do
        local shown = row.when()
        row.frame:SetShown(shown)
        if shown then
            row.frame:ClearAllPoints()
            row.frame:SetPoint("TOPLEFT", content, "TOPLEFT", PAD_LEFT, -y)
            row.frame:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -y)
            row.frame:SetHeight(row.height)
            y = y + row.height + SPACING
            if row.layout then row.layout() end
        end
    end
    content:SetHeight(y - SPACING + PAD)
end

function Options.Register(savedDB, defaultValues)
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.CreateCheckboxInitializer
        and CreateSettingsListSectionHeaderInitializer) then
        return
    end
    db, defaults = savedDB, defaultValues
    local Core = ns.Core
    local title = "Smooth Experience Bar"
    local repText = " (While you're tracking reputation, these options change)."
	
    BuildPage(title)
    category = Settings.RegisterCanvasLayoutCategory(canvas, title)

    -- Which bars show and what each tracks, then how they look, then each bar's own settings.
    Header("General Appearance",nil,"Select a Theme or adjust Fonts and Colors.")
    Dropdown(Register("theme", "XP Bars Theme"), "Colours and effects of the experience bars.", ThemeOptions)
    ColourRow("customQuestColor", "questColor", "Quest Colour", "quest", "Specify bar & text colour for your completed-quest XP. "
        .. "\n\n(Untick to apply the selected theme above).")
    ColourRow("customRestedColor", "restedColor", "Rested Colour", "rested", "Specify bar & text colour of your rested XP. "
        .. "\n\n(Untick to apply the selected theme above).")
    Dropdown(Register("repTheme", "Reputation Theme"), "Bar colours and effects "
        .. "while tracking reputation.\nStanding Colours = the game's "
        .. "reaction colours, red=Hated, yellow=Neutral, green=Friendly.", RepThemeOptions)
    Dropdown(Register("font", "Font"), "Pick a standard font for this addon's text.", FontOptions)
    Checkbox("fontOutline", "Font Outline", "A dark outline around the text. Untick for a plain drop shadow.")
    ColourRow("customTextColor", "textColor", "Text Colour", "text", "Specify colour of regular text "
        .. "(excluding quest/rested XP numbers). "
        .. "\nUntick for white.")

    Header("Stat Tracking",nil,"Controlling tracked stats.")
    Checkbox("trackedQuestsOnly", "Tracked Quests Only", "Only your tracked quests count towards Completed-Quest XP. "
        .. "\n\n(Era-Anniversary hint: the game untracks quests it automatically tracked for you, 5 minutes after "
        .. "their last update, and quests with no objectives can't be tracked.)")
    Checkbox("resetOnReload", "Reset Session on Reload", "/reload restarts the XP tracking session (Time passed, and XP/Rep gains), "
        .. "like you just logged in.")

    Checkbox("questBar", "Completed Quest Bar", "The XP of quests ready to complete, shown as an extension of your "
        .. "XP inside the XP bars.")
    Checkbox("restedBar", "Rested Bar", "Your rested XP, shown as the final extension of your XP inside the XP bars.")
    -- For both experience bars.
    Checkbox("showMaxLevel", "Show XP at Max", "Show XP bars with time-played instead of XP at max level."
        .. "\n\n(Irrelevant to Reputation tracking)")
    Checkbox("defaultTooltip", "XP Tooltip", "Mouse-over an XP bar to view all the XP stats together. "
        .. "\n\n(The Standalone Bar must be locked.)")
    Checkbox("repTooltip", "Reputation Tooltip", "Mouse-over a reputation bar to see all the Rep tracking stats together."
        .. "\n\n(The Standalone Bar must be locked.)")

    -- TextLayout.lua: its rows take what they need from here.
    layoutKit = { db = db, parent = content, Register = Register, Row = Row, AddRow = AddRow,
        Slider = Slider, Checkbox = Checkbox, SliderOptions = SliderOptions, watchers = watchers,
        layoutKeys = LAYOUT_KEYS, controlX = CONTROL_X, sizeMin = SIZE_MIN, sizeMax = SIZE_MAX, sizeStep = SIZE_STEP,
        rows = rows, registered = registered, slotOptions = SlotOptions, repSlotOptions = RepSlotOptions }

    ToggleHeader("defaultBars", "Enhanced Default Bars", DefaultUsed, "Modify the game's default XP/Rep bars with animations, effects, and more stats.",
        "Enhance the game's standard XP/Rep bars or leave them as default. "
        .. "\n\n(FlareUI's bar is controlled by FlareUI's own settings.)")
    local slotHelp = "\n\n(At max level, certain stats are naturally hidden.)"
    SlotRow("defaultLeft", "Left Text", "Text shown on the left end of the xp bar." .. slotHelp, SlotOptions, "defaultLeftSize")
    SlotRow("defaultCentre", "Centre Text", "Text shown in the middle of the xp bar." .. slotHelp, SlotOptions,
        "defaultCentreSize")
    SlotRow("defaultRight", "Right Text", "Text shown on the right end of the xp bar." .. slotHelp, SlotOptions, "defaultRightSize")
    Checkbox("defaultLabels", "XP Text Labels", "Label the values on the Default Bars: i.e. 'Rested:' in 'Rested: X%' "
        .. "\n\nUntick for unlabeled numbers (units unchanged).")
    -- The reputation bar's text rows are drawn with the experience bar's above (TextLayout.lua).
    local repSlotHelp = " of the default rep bar while tracking rep."
        .. "\n\n(Certain stats are naturally hidden at fully-Exalted.)"
    SlotRow("repLeft", "Left Text", "Text shown on the left end" .. repSlotHelp, RepSlotOptions, "repLeftSize")
    SlotRow("repCentre", "Centre Text", "Text shown in the middle"
        .. repSlotHelp, RepSlotOptions,
        "repCentreSize")
    SlotRow("repRight", "Right Text", "Text shown on the right end" .. repSlotHelp, RepSlotOptions, "repRightSize")

    ToggleHeader("standaloneBar", "Standalone Bar", SeparateUsed, "A fully customizable XP/Rep bar to place anywhere on screen.",
        "A resizable bar you can place anywhere you want for tracking experience or reputation.")

	local lockRow = Row(Settings.CreateCheckboxInitializer(Register("locked", "Lock Bar"), nil,
        "Untick, to move the bar by dragging it or to resize it from the corner-grip."))
    -- ClickToggle.lua: a dropdown beside the checkbox, for the click that locks and unlocks the bar. It is our
    -- own, so it stays usable whether the box is ticked or not.
    if ns.RepToggle then
        local setting = Register("lockToggleClick", "Toggle lock with click")
        local dd = CreateFrame("DropdownButton", nil, lockRow.frame, "WowStyle2DropdownTemplate")
        dd:SetPoint("LEFT", lockRow.frame, "CENTER", CONTROL_X + 44, 0)
        dd:SetWidth(BUTTON_W)
        DropdownLabel(dd, "Toggle Shortcut")
        dd:SetupMenu(function(_, root)
            for _, option in ipairs(ns.RepToggle.Options()) do
                root:CreateHighlightRadio(option.label, function() return db.lockToggleClick == option.value end,
                    function() setting:SetValue(option.value) end)
            end
        end)
        if ns.TextLayout then
            ns.TextLayout.Tip(dd, "Toggle lock with click", "Lock or unlock the Standalone Bar by clicking "
                .. "on it with this shortcut.\n(Same as checkbox)")
        end
        lockRow.refresh = function() dd:GenerateMenu() end
        watchers.lockToggleClick = lockRow.refresh
    end
    -- RepToggle.lua: a checkbox to show reputation on the Standalone Bar, and a click shortcut that does the same.
if ns.RepToggle then
    Register("separateTracks", "Track Reputation") -- so Copy Settings includes it
    local click = Register("repToggleClick", "Toggle XP/Rep")

    -- The box shows what the bar is doing now; ticking it runs the same toggle as the shortcut.
    local shown = Settings.RegisterProxySetting(category, ADDON_NAME .. "_repShown", "boolean",
        "Track Reputation", false,
        function() return ns.Core.StandaloneRepActive() and true or false end,
        function(value)
            if value ~= (ns.Core.StandaloneRepActive() and true or false) then ns.RepToggle.Toggle() end
        end)
    local row = Row(Settings.CreateCheckboxInitializer(shown, nil,
        "Manually toggle between XP/Rep on the Standalone Bar."), nil, SeparateUsed)

    local dd = CreateFrame("DropdownButton", nil, row.frame, "WowStyle2DropdownTemplate")
    dd:SetPoint("LEFT", row.frame, "CENTER", CONTROL_X + 44, 0)
    dd:SetWidth(BUTTON_W)
    dd:SetupMenu(function(_, root)
        for _, o in ipairs(ns.RepToggle.Options()) do
            root:CreateHighlightRadio(o.label, function() return db.repToggleClick == o.value end,
                function() click:SetValue(o.value) end)
        end
    end)
    if ns.TextLayout then
        ns.TextLayout.Tip(dd, "Toggle XP/Rep", "Swap between XP/Rep on the Standalone Bar by clicking on it "
            .. "with this shortcut.")
    end

    row.refresh = function() dd:GenerateMenu() end
    watchers.repToggleClick = row.refresh
    watchers.separateTracks = function() shown:NotifyUpdate() end
end
    SubHeader("Size & Position")
    if ns.TextLayout then ns.TextLayout.SizeRows(layoutKit) end
    Slider("scale", "Scale", "Size of everything: Bar, Text, Texture, and Animations.", 0.4, 1.5, 0.05, "%.2f")
    Slider("height", "Height", "Bar height \n(Text scales with it).", 16, 60, 1, "%d")
    Slider("width", "Width", "Bar width in pixels, before scaling.\n\nManually edit by dragging the corner-grip while unlocked.", 200, 1600, 10, "%d")
    if ns.TextLayout then ns.TextLayout.WidthRows(layoutKit) end
    ButtonRow({ { 2, "Reset Position & Size", Core.ResetPosition, "Move the bar back to the top of the screen at its default size." } })
    SubHeader("Standalone Bar Stats")
    TextRow("showLevelText", "Level", "Display your current level." .. repText, "levelSize")
    TextRow("showXPText", "XP", "Current/Max XP and the (Deficit)." .. repText, "xpSize")
    TextRow("showPctText", "Percentage", "How far through the level you are." .. repText, "pctSize")
    TextRow("showLevelTime", "Time This Level", "Played time at this level (total-played at max "
        .. "level). \n*(While tracking reputation: shows rep gained this session.)", "levelTimeSize")
    TextRow("showSessionTime", "Session Time", "Time since you logged in.", "sessionTimeSize")
    TextRow("showXPHour", "Leveling Time & XP/Hour", "Estimated time to level from this session's XP rate. "
        .. "*(While tracking reputation: shows rep/hr gains and estimated time to the next standing.)",
        "xpHourSize")
    TextRow("showQuestRested", "Completed & Rested", "Completed-quest XP and rested XP as a percentage of the "
        .. "level quota. (100% = the entire level) \n*(While tracking reputation: shows the deficit from Exalted.)", "questRestedSize")
    if ns.TextLayout then -- the two centre texts exist only with TextLayout.lua
        TextRow(nil, "Top Center", nil, "topTextSize")
        TextRow(nil, "Bottom Center", nil, "bottomTextSize")
    end
    SubHeader("Standalone Bar Extras")
    Checkbox("segments", "Segmented Bar", "Divide the bar into 20 segments, like the default experience bar.")
    Checkbox("rounding", "Pill-Shaped Bar", "Like the default bar; add depth by shading the top and bottom of the bar, and round-off the ends.")
	Checkbox("glass", "Glass Tube", "Reflections along the bar, as if it were a glass tube.")
	
    SubHeader("Fading")
    Slider("bgOpacity", "Background Opacity", "How visible the background of the bar is, including completed-quest and rested XP extensions.", 0, 100, 1, "%d%%")
    Slider("fgOpacity", "Foreground Opacity", "How visible the filled portion of the bar is, including animations and details. \nText unaffected.", 0, 100, 1, "%d%%")
    Checkbox("fadeIdle", "Fade When Idle", "Fade the standalone bar after a set delay. \nIt reappears on point-gain (xp/rep)"
        .. "or mouse-over.")
    Slider("fadeDelay", "Fade After", "Fade delay, following the last point-gain or mouse-over.",
        2, 30, 1, "%ds")
    Slider("fadeOpacity", "Faded Opacity", "Bar visibility once faded.",
        0, 90, 5, "%d%%")

    Header("Bar Effects",nil,"Effects and Animations for all modified bars." )
    Checkbox("flash", "Level-Up Flash", "Flash the bar when you level up or reach a new standing.")
	Checkbox("restedGlow", "Rested Glow", "A soft glow in the liquid while you have rested XP.")
    Checkbox("waves", "Liquid Waves", "Wobbling liquid surface that sloshes and ripples on point gains.")
    Checkbox("swirl", "Magic Swirl", "Glowing veins, clouds and light drifting inside the liquid.")
	Checkbox("lightning", "Lightning", "Faint flashes in the liquid at rest that build into a storm with big or rapid gains.")
    Checkbox("bubbles", "Bubbles", "Bubbles rising through the liquid.")
    Checkbox("sparkles", "Sparkles", "Motes cast off by point gains, quest turn-ins, level-ups and new standings.")
    Checkbox("ambient", "Ambient Particles", "Embers, snow, spores, stars and the like from themes that have them.")
    Slider("speed", "Fill Speed", "How quickly the liquid flows to its new level.", 0.5, 2, 0.1, "%.1fx")
	
    -- Settings are saved per character. Pick another character, then copy their settings onto this one.
    -- The first character starts out chosen: with no value in the list the game shows "Custom".
    Header("Profiles",nil,"Custom character profiles and Defaults.")
    local DEFAULT = Core.DEFAULT_PROFILE
    local function ProfileName(key) return key == DEFAULT and "Default Profile" or key end
    local function HasCustomDefault() return ns.ProfileDefault and ns.ProfileDefault.HasCustom() end

    local copy = { copyFrom = Core.OtherProfiles()[1] or "" }

    -- What the dropdown lists: the custom Default Profile once there is one, then the other characters.
    local function ProfileList()
        local keys = Core.OtherProfiles()
        if HasCustomDefault() then table.insert(keys, 1, DEFAULT) end
        return keys
    end

    -- The dropdown in the middle column, with its label over it.
    local pick = CreateFrame("Frame", nil, content)
    local dropdown = CreateFrame("DropdownButton", nil, pick, "WowStyle2DropdownTemplate")
    dropdown:SetPoint("BOTTOMLEFT", pick, "BOTTOMLEFT", COLUMN_X[2], 0)
    dropdown:SetWidth(BUTTON_W)
    DropdownLabel(dropdown, "Edit Profiles", "Pick the profile you want to copy or delete.")
    dropdown:SetDefaultText("No other profiles yet")
    dropdown:SetupMenu(function(_, root)
        for _, key in ipairs(ProfileList()) do
            root:CreateHighlightRadio(ProfileName(key), function() return copy.copyFrom == key end,
                function() copy.copyFrom = key end)
        end
    end)
    if ns.TextLayout then ns.TextLayout.Tip(dropdown, "Edit Profiles", "Settings are saved per character (You're on " .. Core.ProfileKey()
        .. " now).\n\nPick a profile here, then press Copy or Delete.") end

    -- Keeps the choice if it is still listed, otherwise takes the first that is.
    local function RefreshProfiles()
        local keys, found = ProfileList(), false
        for _, key in ipairs(keys) do
            if key == copy.copyFrom then found = true end
        end
        if not found then copy.copyFrom = Core.OtherProfiles()[1] or keys[1] or "" end
        dropdown:GenerateMenu()
    end
    AddRow({ frame = pick, height = 44 }).refresh = RefreshProfiles

    -- The game's own confirmation boxes.
    StaticPopupDialogs["SMOOTHXP_DELETE_PROFILE"] = {
        text = "Delete the profile for %s? This cannot be undone.",
        button1 = DELETE, button2 = CANCEL,
        OnAccept = function(_, key)
            Core.DeleteProfile(key)
            RefreshProfiles()
        end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }
    StaticPopupDialogs["SMOOTHXP_RESET_DEFAULT"] = {
        text = "Are you sure you want to reset the Default profile new characters start with?",
        button1 = RESET, button2 = CANCEL,
        OnAccept = function()
            ns.ProfileDefault.Clear()
            RefreshProfiles()
        end,
        timeout = 0, whileDead = true, hideOnEscape = true,
    }

    local profileButtons = {
        { 2, "Copy Settings", function()
            if copy.copyFrom ~= "" then Core.CopyProfile(copy.copyFrom) end
        end, "Apply the settings from the chosen profile, to your current character." },
        { 3, "Delete Profile", function()
            local key = copy.copyFrom
            if key == DEFAULT then
                StaticPopup_Show("SMOOTHXP_RESET_DEFAULT")
            elseif key ~= "" then
                StaticPopup_Show("SMOOTHXP_DELETE_PROFILE", key, nil, key)
            end
        end, "Delete the selected profile.\n\nDeleting 'Default Profile' resets the profile that new characters start with, "
            .. "to the addon's original settings." },
    }
    -- ProfileDefault.lua: the settings new characters start from.
    if ns.ProfileDefault then
        profileButtons[3] = { 1, "New Default Profile", function()
            ns.ProfileDefault.Save()
            RefreshProfiles()
        end, "Save your current settings, as the default for new "
            .. "characters to begin with.\n\nExisting character profiles are not changed.\n(can be easily undone.)" }
    end
    ButtonRow(profileButtons)

    -- Columns: Stop, the experience previews, the reputation previews.
    Header("Troubleshooting",nil,"Testing animations and more")
    ButtonRow({
        { 1, "Stop Preview", function() Core.Test("off") end, "Stop simulating effects and return to reality.\n\nOr don't.\nI don't tell you what to do." },
        { 2, "Preview XP Gain", function() Core.Test("gain") end, "Visually simulate XP gains.\n\nFor testing purposes; but it also feels good to press." },
        { 3, "Preview Reputation Gain", function() Core.Test("rep") end,
            "Visually simulate rep gains with the watched faction.\n\nIf only it were this easy.", RepShowing },
    })
    ButtonRow({
        { 2, "Preview Quest Turn-In", function() Core.Test("turnin") end, "Visually simulate completing and turning in a quest.\n\nWas that supposed to be hard??" },
        { 3, "Preview New Standing", function() Core.Test("standing") end, "Visually simulate reaching the next faction standing.\n\nPretend they love you already.",
            RepShowing },
    })
    ButtonRow({ { 2, "Preview Level-Up", function() Core.Test("level") end, "Simulate a level-up.\n\nDing!\n\nYou wish." } })
    AddRow({ frame = CreateFrame("Frame", nil, content) }) -- an empty row as a gap
    ButtonRow({
        { 1, "Reset Session", Core.ResetSession, "Restart this session's Time and XP/Rep rates.\n\nCan also be done via /reload with the setting enabled in Stat Tracking." },
        { 2, "Setup Wizard", function() ns.Wizard.Open() end,
            "Use the walk-through guide with live previews again, to choose which bars, themes, effects and displayed stats, are enabled." },
        { 3, "What's New", function() ns.WhatsNew.Open() end,
            "What changed in this version and the ones before it (/seb changes).\n\nThe human who typed this says hi.\nI hope you enjoy my new layout." },
    })

    if ns.TextLayout then ns.TextLayout.WheelRows(layoutKit) end -- Ctrl/Shift + wheel on the game's sliders
    LayoutRows()
    Settings.RegisterAddOnCategory(category)
end

-- Set every control from another profile's values, defaults where it has none. Going through the
-- control fires the same callbacks as the player changing it, so the bar and the page both follow.
function Options.SetAll(values)
    for key, setting in pairs(registered) do
        local v = values[key]
        if v == nil then v = defaults[key] end
        setting:SetValue(v)
    end
end

-- Change one setting through its control, as the player would. False when there is no control.
function Options.Set(key, value)
    local setting = registered[key]
    if not setting then return false end
    setting:SetValue(value)
    return true
end

function Options.Open()
    if category and Settings.OpenToCategory then
        Settings.OpenToCategory(category:GetID())
        return true
    end
end
