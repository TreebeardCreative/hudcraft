local _, addon = ...

local function GetBalance()
    return type(GetMoney) == "function" and (GetMoney() or 0) or 0
end

local DISPLAY_TYPES = {
    gold_silver_copper = true,
    gold_silver = true,
    gold = true,
}

local function GetConfig()
    if type(HUDCraftCharDB) ~= "table" then return nil end
    HUDCraftCharDB.moduleSettings = type(HUDCraftCharDB.moduleSettings) == "table"
        and HUDCraftCharDB.moduleSettings or {}
    local config = HUDCraftCharDB.moduleSettings.gold
    if type(config) ~= "table" then
        config = {}
        HUDCraftCharDB.moduleSettings.gold = config
    end
    if not DISPLAY_TYPES[config.displayType] then config.displayType = "gold_silver" end
    return config
end

local function ColorText(hex, text, enabled)
    if enabled then
        if #hex == 6 then hex = "ff" .. hex end
        return "|c" .. hex .. text .. "|r"
    end
    return text
end

local function GetCoinTexture(kind)
    local x = kind == "gold" and 0 or (kind == "silver" and 16 or 32)
    local fontSize = HUDCraftDB and HUDCraftDB.general
        and tonumber(HUDCraftDB.general.fontSize) or 14
    fontSize = math.max(10, math.min(22, math.floor(fontSize + 0.5)))
    return string.format("|TInterface\\MoneyFrame\\UI-MoneyIcons.blp:%d:%d:2:0:64:16:%d:%d:0:16|t",
        fontSize, fontSize, x, x + 16)
end

local function FormatDenomination(amount, suffix, kind, color, dynamicColors, useCoinIcons)
    local amountText = tostring(amount)
    if dynamicColors then amountText = ColorText(color, amountText, true) end
    if useCoinIcons then return amountText .. GetCoinTexture(kind) end
    return ColorText(color, amountText .. suffix, dynamicColors)
end

local function FormatBalance(copper, displayType, dynamicColors, useCoinIcons)
    copper = math.max(0, math.floor(tonumber(copper) or 0))
    local gold = math.floor(copper / 10000)
    local silver = math.floor(copper / 100) % 100
    local remainder = copper % 100
    if displayType == "gold" then
        return FormatDenomination(gold, "g", "gold", "ffd700", dynamicColors, useCoinIcons)
    end
    local parts = {}
    if gold > 0 then
        parts[#parts + 1] = FormatDenomination(gold, "g", "gold", "ffd700", dynamicColors, useCoinIcons)
    end
    if silver > 0 then
        parts[#parts + 1] = FormatDenomination(silver, "s", "silver", "c0c0c0", dynamicColors, useCoinIcons)
    end
    if displayType == "gold_silver_copper" and remainder > 0 then
        parts[#parts + 1] = FormatDenomination(remainder, "c", "copper", "b87333", dynamicColors, useCoinIcons)
    end
    return table.concat(parts, " ")
end

local function GetGoldText(showLabel, dynamicColors, useCoinIcons)
    local config = GetConfig()
    local displayType = config and config.displayType or "gold_silver"
    local balance = FormatBalance(GetBalance(), displayType, dynamicColors, useCoinIcons)
    if balance == "" then return "" end
    local label = showLabel == false and "" or ColorText("ffffffff", "Gold: ", dynamicColors)
    return label .. balance
end

local function GetGoldGroupItems(_, showLabel, displayMode)
    local dynamicColors = HUDCraftDB and HUDCraftDB.general
        and HUDCraftDB.general.moduleTextColorMode == "dynamic"
    local text = GetGoldText(showLabel, dynamicColors, displayMode ~= "label")
    return {
        {
            key = "balance",
            text = text,
            showDetails = text ~= "",
        },
    }
end

local function GetGoldDetails()
    local copper = GetBalance()
    local gold = math.floor(copper / 10000)
    local silver = math.floor(copper / 100) % 100
    local remainder = copper % 100
    return { string.format("%d gold, %d silver, %d copper", gold, silver, remainder) }
end

local function BuildSettings(flow, services)
    local layout, controls = services.layout, services.controls
    local config = GetConfig()
    local section = services.createRoundedSection(flow, "hudcraft-module-gold")
    layout:AreaHeader(section, "Gold")

    local displayTypeOptions = {
        { name = "Gold Silver Copper", value = "gold_silver_copper" },
        { name = "Gold Silver", value = "gold_silver" },
        { name = "Gold", value = "gold" },
    }
    local displayType = controls.AddDropdownContent(section, "Display type", displayTypeOptions,
        function() return config.displayType end,
        function(value)
            if not DISPLAY_TYPES[value] then return end
            config.displayType = value
            services.addon:RefreshAllGroups({ "gold" })
        end)
    layout:AddContent(section, displayType, { role = "control", fillWidth = true })
end

addon.Modules = addon.Modules or {}
addon.Modules[#addon.Modules + 1] = {
    id = "gold",
    label = "Gold",
    groupDisplayModes = true,
    updateEvents = { "PLAYER_MONEY", "PLAYER_ENTERING_WORLD" },
    getText = GetGoldText,
    getGroupItems = GetGoldGroupItems,
    interaction = { getDetails = GetGoldDetails },
    hasSettingsPage = true,
    buildSettingsPage = BuildSettings,
}
