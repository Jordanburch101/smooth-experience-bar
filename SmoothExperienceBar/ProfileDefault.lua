-- The default layout new characters start from. "Save" in the settings page's Profile group keeps this character's
-- current settings (position and size included) in the account's saved data, SmoothExperienceBarDB.newCharacterDefault,
-- and lays them over the addon's built-in DEFAULTS, so everything that reads DEFAULTS follows: the settings a new
-- character's profile copies, Reset Position & Size, and the validators' fallbacks. At login the main file
-- calls ProfileDefault.Apply before any profile is made or filled in. Characters that already exist are not changed;
-- they can copy this one's settings like any other.
--
-- "Lock Bar" is excluded, so a new character does not start with an unlocked bar.

local ADDON_NAME, ns = ...

local B = ns.Bar
local PD = {}
ns.ProfileDefault = PD

local KEEP_OUT = { locked = true }

local builtin -- the addon's original DEFAULTS, copied before any saved default is laid over them

local function Copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, value in pairs(v) do out[k] = Copy(value) end
    return out
end

local function Say(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffa070ffSmoothXP|r " .. msg)
end

-- Saved values over DEFAULTS.
local function Overlay(saved)
    local D = B.defaults
    for k, v in pairs(saved) do
        local default = D[k]
        if not KEEP_OUT[k] and default ~= nil and type(v) == type(default)
            and (type(v) ~= "table" or #v == #default) then
            D[k] = Copy(v)
        end
    end
end

-- At login, with the account's saved table: before the character's profile is made.
function PD.Apply(root)
    builtin = builtin or Copy(B.defaults)
    if type(root.newCharacterDefault) == "table" then Overlay(root.newCharacterDefault) end
end

-- True once a custom default has been saved (and not reset since).
function PD.HasCustom()
    local account = ns.Core.Account()
    return account ~= nil and type(account.newCharacterDefault) == "table"
end

-- Keeps this character's current settings as the default for new characters.
function PD.Save()
    local db, account = B.DB(), ns.Core.Account()
    if not (db and account) then return end
    local saved = {}
    for k in pairs(builtin or B.defaults) do
        if not KEEP_OUT[k] and db[k] ~= nil then saved[k] = Copy(db[k]) end
    end
    account.newCharacterDefault = saved
    Overlay(saved)
    Say("Saved this character's settings as the default for new characters.")
end

-- Back to the addon's original settings for new characters.
function PD.Clear()
    local account = ns.Core.Account()
    if account then account.newCharacterDefault = nil end
    if builtin then
        for k, v in pairs(builtin) do B.defaults[k] = Copy(v) end
    end
    Say("New characters start from the addon's original settings again.")
end
