local _, addon = ...

local INTERNAL_PREFIX = "__HUDCRAFT_GROUP_OVERRIDE_"
local CUSTOM_STYLE_NAME = "Custom Style"
local DEFAULT_GROUP_STYLE = "default"
local CUSTOM_PRESET_NAME = INTERNAL_PREFIX .. "CUSTOM_STYLE"
local COLOR_FIELDS = {
    "text", "notepadText", "border", "interaction", "hover", "background",
    "moduleHoverHighlight",
}
local BASE_FAMILY_BY_FIELD = {
    border = "neutralAccent",
    interaction = "interactionAccent",
    background = "canvas",
}
local FAMILY_BY_OVERRIDE = {
    border = "neutralAccent",
    interaction = "interactionAccent",
    background = "canvas",
}

local function ValidHex(value)
    return type(value) == "string" and value:match("^#%x%x%x%x%x%x$") ~= nil
end

local function Opacity(palette, field)
    local value = tonumber(palette and palette.opacity and palette.opacity[field])
    if not value or value ~= value then return 1 end
    return math.max(0, math.min(100, value)) / 100
end

local function CopyRGBA(factory, value, alpha)
    local red, green, blue = factory.ToRGBA(value)
    if not red then return nil end
    return { red, green, blue, alpha }
end

local function GetBaseColor(styles, factory, baseStyle, family)
    local bases = baseStyle.colorFactoryBases
    if type(bases) == "table" and ValidHex(bases[family]) then
        return bases[family]:upper()
    end

    local color
    if family == "baseText" then
        local slot = baseStyle.textMainColor
        color = baseStyle.colorFactoryColors and baseStyle.colorFactoryColors[slot] or slot
    elseif family == "neutralAccent" then
        color = styles:GetWindowBorderColor(baseStyle)
    elseif family == "interactionAccent" then
        color = styles:GetWindowInteractionColor(baseStyle)
    else
        color = styles:GetMainCanvasColor(baseStyle)
    end
    return factory.ToHex(color) or factory.ToHex(factory.white)
end

local function GetPresetColor(styles, factory, preset, field)
    local color
    if field == "text" then
        color = styles:ResolveColor(preset.textInteractionAccentColor, preset)
    elseif field == "notepadText" then
        color = styles:ResolveColor(preset.textMainColor, preset)
    elseif field == "border" then
        color = styles:GetWindowBorderColor(preset)
    elseif field == "interaction" then
        color = styles:GetWindowInteractionColor(preset)
    elseif field == "hover" then
        color = styles:GetWindowHighlightColor(preset)
    elseif field == "moduleHoverHighlight" then
        color = factory.white
    else
        color = styles:GetMainCanvasColor(preset)
    end
    return factory.ToHex(color) or factory.ToHex(factory.white)
end

function addon:IsGroupStyleOverridePreset(name)
    return type(name) == "string" and name:sub(1, #INTERNAL_PREFIX) == INTERNAL_PREFIX
end

function addon:IsGroupStyleChoice(name)
    if name == CUSTOM_STYLE_NAME then return true end
    if name ~= "Brushfire" and name ~= "Embersteel" and name ~= "Warm Warcraft" then
        return false
    end
    return self.UI and self.UI.WindowStyles and self.UI.WindowStyles.Presets[name] ~= nil or false
end

function addon:GetGroupStyleSelection(config)
    if type(config) ~= "table" then return DEFAULT_GROUP_STYLE end
    if config.style == DEFAULT_GROUP_STYLE then return DEFAULT_GROUP_STYLE end
    if self:IsGroupStyleChoice(config.style) then return config.style end
    if config.useGlobalStyle == false and self:IsGroupStyleChoice(config.customStyle) then
        return config.customStyle
    end
    return DEFAULT_GROUP_STYLE
end

function addon:GetGroupStyleName(config)
    local selection = self:GetGroupStyleSelection(config)
    if selection ~= DEFAULT_GROUP_STYLE then return selection end
    return HUDCraftDB.styles.groups
end

function addon:GetCustomStyleDefaultColors()
    local styles = self.UI and self.UI.WindowStyles
    local factory = self.UI and self.UI.ColorFactory
    local brushfire = styles and styles.Presets and styles.Presets.Brushfire
    if not styles or not factory or not brushfire then return nil end
    local colors = {}
    for _, field in ipairs(COLOR_FIELDS) do
        local family = BASE_FAMILY_BY_FIELD[field]
        local familyBase = family and brushfire.colorFactoryBases
            and brushfire.colorFactoryBases[family]
        colors[field] = ValidHex(familyBase) and familyBase:upper()
            or GetPresetColor(styles, factory, brushfire, field)
    end
    return colors
end

function addon:InitializeCustomStyle()
    local styles = HUDCraftDB and HUDCraftDB.styles
    local defaults = self:GetCustomStyleDefaultColors()
    if not styles or not defaults then return false end

    local palette = type(styles.customStyle) == "table" and styles.customStyle or nil
    if not palette or palette.initialized ~= true then
        local legacy = type(styles.groupOverrides) == "table" and styles.groupOverrides or {}
        local legacyColors = type(legacy.colors) == "table" and legacy.colors or {}
        local legacyOpacity = type(legacy.opacity) == "table" and legacy.opacity or {}
        palette = { colors = {}, opacity = {}, initialized = true }
        for _, field in ipairs(COLOR_FIELDS) do
            local color = legacyColors[field]
            palette.colors[field] = ValidHex(color) and color:upper() or defaults[field]
            local opacity = tonumber(legacyOpacity[field])
            if opacity and opacity == opacity then
                palette.opacity[field] = math.floor(math.max(0, math.min(100, opacity)) + 0.5)
            else
                palette.opacity[field] = 100
            end
        end
    else
        palette.colors = type(palette.colors) == "table" and palette.colors or {}
        palette.opacity = type(palette.opacity) == "table" and palette.opacity or {}
        for _, field in ipairs(COLOR_FIELDS) do
            if not ValidHex(palette.colors[field]) then
                palette.colors[field] = defaults[field]
            else
                palette.colors[field] = palette.colors[field]:upper()
            end
            local opacity = tonumber(palette.opacity[field])
            palette.opacity[field] = opacity and opacity == opacity
                and math.floor(math.max(0, math.min(100, opacity)) + 0.5) or 100
        end
    end
    styles.customStyle = palette
    return true
end

function addon:ResetCustomStyle()
    local defaults = self:GetCustomStyleDefaultColors()
    if not defaults then return false end
    HUDCraftDB.styles.customStyle = { colors = defaults, opacity = {}, initialized = true }
    for _, field in ipairs(COLOR_FIELDS) do
        HUDCraftDB.styles.customStyle.opacity[field] = 100
    end
    return true
end

function addon:GetCustomStyleColor(field)
    local defaults = self:GetCustomStyleDefaultColors() or {}
    local palette = HUDCraftDB and HUDCraftDB.styles and HUDCraftDB.styles.customStyle
    local color = palette and palette.colors and palette.colors[field]
    if ValidHex(color) then return color:upper() end
    return defaults[field]
end

function addon:SetCustomStyleColor(field, value)
    if not ValidHex(value) or not self:IsCustomStyleColorField(field) then return false end
    self:InitializeCustomStyle()
    HUDCraftDB.styles.customStyle.colors[field] = value:upper()
    return true
end

function addon:IsCustomStyleColorField(field)
    for _, validField in ipairs(COLOR_FIELDS) do
        if field == validField then return true end
    end
    return false
end

function addon:GetCustomStyleOpacity(field)
    if not self:IsCustomStyleColorField(field) then return 100 end
    self:InitializeCustomStyle()
    return math.max(0, math.min(100,
        tonumber(HUDCraftDB.styles.customStyle.opacity[field]) or 100))
end

function addon:SetCustomStyleOpacity(field, value)
    if not self:IsCustomStyleColorField(field) then return false end
    value = tonumber(value)
    if not value or value < 0 or value > 100 then return false end
    self:InitializeCustomStyle()
    HUDCraftDB.styles.customStyle.opacity[field] = math.floor(value + 0.5)
    return true
end

function addon:GetGroupStylePreset(baseName)
    if baseName ~= CUSTOM_STYLE_NAME then return baseName end

    local styles = self.UI and self.UI.WindowStyles
    local factory = self.UI and self.UI.ColorFactory
    local baseStyle = styles and styles.Presets and styles.Presets.Brushfire
    if not styles or not factory or not baseStyle then return "Brushfire" end
    self:InitializeCustomStyle()

    local preset = styles.Presets[CUSTOM_PRESET_NAME]
    if not preset then
        preset = styles:RegisterPreset(CUSTOM_PRESET_NAME,
            baseStyle.allEverythingTestVariable, "Brushfire")
    end
    if not preset then return "Brushfire" end

    local palette = HUDCraftDB.styles.customStyle
    local bases = {}
    for key, value in pairs(baseStyle.colorFactoryBases or {}) do bases[key] = value end
    for field, family in pairs(FAMILY_BY_OVERRIDE) do
        local selected = palette.colors[field]
        bases[family] = ValidHex(selected) and selected:upper()
            or GetBaseColor(styles, factory, baseStyle, family)
    end

    local colors, families = factory.BuildFamilies(bases)
    if not colors then return "Brushfire" end
    for field, family in pairs(FAMILY_BY_OVERRIDE) do
        local alpha = Opacity(palette, field)
        local familyTable = families[family]
        if familyTable then
            familyTable.base = CopyRGBA(factory, colors[family .. "_base"], alpha)
            colors[family .. "_base"] = familyTable.base
            for index = 1, 5 do
                local token = family .. "_" .. index
                familyTable[index] = CopyRGBA(factory, colors[token], alpha)
                colors[token] = familyTable[index]
            end
        end
    end

    preset.colorFactoryBases = bases
    preset.colorFactoryColors = colors
    preset.colorFactoryFamilies = families
    preset.windowInteractionColor = "interactionAccent_4"
    preset.windowHighlightColor = CopyRGBA(factory, palette.colors.hover, Opacity(palette, "hover"))
    preset.mainCanvasColor = "canvas_1"
    preset.textColorRoleMap = {}
    for role, slot in pairs(baseStyle.textColorRoleMap or {}) do
        preset.textColorRoleMap[role] = slot
    end
    preset.textInteractionAccentColor = styles:ResolveColor(
        baseStyle.textInteractionAccentColor, baseStyle)
    preset.groupContentTextColor = CopyRGBA(factory,
        palette.colors.text, Opacity(palette, "text"))
    preset.notepadTextColor = CopyRGBA(factory,
        palette.colors.notepadText, Opacity(palette, "notepadText"))
    preset.moduleHoverHighlightColor = CopyRGBA(factory,
        palette.colors.moduleHoverHighlight, Opacity(palette, "moduleHoverHighlight"))

    return CUSTOM_PRESET_NAME
end
