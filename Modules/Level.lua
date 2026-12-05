local _, addon = ...

addon.Modules = addon.Modules or {}
addon.Modules[#addon.Modules + 1] = {
    id = "level",
    label = "Level",
    updateEvents = { "PLAYER_LEVEL_UP", "PLAYER_ENTERING_WORLD" },
    getText = function()
        return "Level " .. tostring(UnitLevel("player") or "—")
    end,
    getDisplay = function()
        local level = tonumber(UnitLevel("player")) or 0
        local maximum = tonumber(MAX_PLAYER_LEVEL)
        if (not maximum or maximum <= 0) and type(GetMaxPlayerLevel) == "function" then
            maximum = tonumber(GetMaxPlayerLevel())
        end
        return {
            labelText = "Level ",
            valueText = level > 0 and tostring(level) or "—",
            status = maximum and maximum > 0 and level / maximum or "neutral",
        }
    end,
}
