local _, addon = ...

local function GetCharacterDisplay()
    local level = UnitLevel("player") or "—"
    local className = UnitClass("player")
    return {
        labelText = "Level ",
        valueText = tostring(level) .. (className and className ~= "" and (" " .. className) or ""),
        status = "neutral",
    }
end

addon.Modules = addon.Modules or {}
addon.Modules[#addon.Modules + 1] = {
    id = "character",
    label = "Character",
    updateEvents = { "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD" },
    getTextStatus = function() return "neutral" end,
    getDisplay = GetCharacterDisplay,
    getText = function()
        local level = UnitLevel("player") or "—"
        local className = UnitClass("player")
        if className and className ~= "" then
            return string.format("Level %s %s", tostring(level), className)
        end
        return "Level " .. tostring(level)
    end,
}
