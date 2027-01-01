-- Click bindings for the Standalone bar, each the same switch as in the settings menu:
--   repToggleClick   swaps between tracking experience and tracking reputation
--   lockToggleClick  locks and unlocks the bar
-- Each is Off (the default), Middle-click, or Shift/Ctrl/Alt + left click. Both may use the same binding, and
-- then one click does both. The bar's own left-drag and right-click are not touched; a left click that ended
-- a drag does not count.
--
-- It will not switch to reputation while no faction is watched (the bar would hide with nothing to click), and that
-- switch does nothing while the setup wizard is open or about to open. A click sets Standalone Bar Tracks to
-- Experience or Reputation, so an "auto" choice has to be picked again in the settings.

local ADDON_NAME, ns = ...

local B = ns.Bar
local RT = {}
ns.RepToggle = RT

local OPTIONS = {
    { "off",    "Off" },
    { "middle", "Middle-click" },
    { "shift",  "Shift + Left-click" },
    { "ctrl",   "Ctrl + Left-click" },
    { "alt",    "Alt + Left-click" },
}
local CLICKS = { -- how each binding reads at the start of a tooltip hint
    middle = "Middle-click",
    shift = "Shift + left-click",
    ctrl = "Ctrl + left-click",
    alt = "Alt + left-click",
}
local KEYS = { "repToggleClick", "lockToggleClick" }

local D = B.defaults
D.repToggleClick = "off"
D.lockToggleClick = "off"

B.AddValidator(function(profile)
    local fixed = {}
    for _, key in ipairs(KEYS) do
        local v = profile[key]
        if v ~= nil and v ~= "off" and not CLICKS[v] then fixed[key] = D[key] end
    end
    return fixed
end)

-- The settings page's choices.
function RT.Options()
    local container = Settings.CreateControlTextContainer()
    for _, o in ipairs(OPTIONS) do container:Add(o[1], o[2]) end
    return container:GetData()
end

-- A faction is watched in the game's Reputation panel.
local function Watched()
    if C_Reputation and C_Reputation.GetWatchedFactionData then
        return C_Reputation.GetWatchedFactionData() ~= nil
    end
    if GetWatchedFactionInfo then
        local name = GetWatchedFactionInfo()
        return name ~= nil and name ~= ""
    end
    return true -- cannot tell: leave it to the setting's own hint
end

-- The brief red text at the top of the screen, not a popup.
local function Warn(text)
    if UIErrorsFrame then
        UIErrorsFrame:AddMessage(text, 1, 0.1, 0.1, 1)
    else
        B.Print(text)
    end
end

local function Toggle()
    local db = B.DB()
    if not db.standaloneBar or ns.Core.SetupWanted() then return end
    local mode = db.separateTracks
    if mode == "rep" or (mode == "auto" and B.Maxed()) then
        ns.Core.SetSetting("separateTracks", "xp")
    elseif Watched() then
        ns.Core.SetSetting("separateTracks", "rep")
    else
        Warn("Track a faction first.")
    end
end

RT.Toggle = Toggle -- for the checkbox in Options.lua

local bar = B.main.frame
local dragged = false

-- Whether this mouse button, with the keys held now, is the chosen binding. "off" matches nothing.
local function Matches(mode, button)
    if mode == "middle" then return button == "MiddleButton" end
    if button ~= "LeftButton" or dragged then return false end
    return (mode == "shift" and IsShiftKeyDown())
        or (mode == "ctrl" and IsControlKeyDown())
        or (mode == "alt" and IsAltKeyDown())
end

local function ToggleLock()
    ns.Core.SetSetting("locked", not B.DB().locked)
    -- Locked and unlocked have different tooltips: redraw it under the mouse.
    GameTooltip:Hide()
    bar:GetScript("OnEnter")(bar)
end

bar:HookScript("OnMouseDown", function() dragged = false end)
bar:HookScript("OnDragStart", function() dragged = true end)
bar:HookScript("OnMouseUp", function(self, button)
    if not self:IsMouseOver() then return end
    local db = B.DB()
    if Matches(db.repToggleClick, button) then Toggle() end
    if Matches(db.lockToggleClick, button) then ToggleLock() end
end)

-- Adds the hint lines, only on the Standalone Bar's tooltip.
function RT.AddHint(owner)
    if owner ~= B.main.frame then return end
    local db = B.DB()
    local rep, lock = CLICKS[db.repToggleClick], CLICKS[db.lockToggleClick]
    if rep then GameTooltip:AddLine(rep .. " to toggle xp/rep", 1, 1, 1) end
    if lock then
        GameTooltip:AddLine(lock .. (db.locked and " to unlock" or " to lock"), 1, 1, 1)
    end
end

-- The unlocked bar's tooltip is drawn once, so add the hint on mouse-over.
-- The locked bar's tooltips add it themselves each time they redraw.
bar:HookScript("OnEnter", function(self)
    if not B.DB().locked and GameTooltip:IsShown() and GameTooltip:IsOwned(self) then
        RT.AddHint(self)
        GameTooltip:Show()
    end
end)
