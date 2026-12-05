local _, addon = ...

local Renderer = {}
Renderer.__index = Renderer

local DEFAULTS = {
    padding = 5,
    horizontalGap = 6,
    verticalGap = 2,
    iconSize = 14,
    iconTextGap = 4,
    fontSize = 14,
    fontObject = "GameFontNormal",
}

local STATUS_COLORS = {
    good = { 0.48, 0.86, 0.54, 1 },
    warning = { 1.00, 0.73, 0.34, 1 },
    critical = { 1.00, 0.36, 0.31, 1 },
    complete = { 0.48, 0.86, 0.54, 1 },
    neutral = { 1.00, 1.00, 1.00, 1 },
}

local function Clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

local function GetIconTexCoords(icon)
    if type(icon) == "table" and type(icon.texCoord) == "table" then
        return unpack(icon.texCoord)
    end
    local zoom = type(icon) == "table" and tonumber(icon.zoom) or 0
    zoom = Clamp(zoom or 0, 0, 1)
    local inset = (1 - (1 / (1 + zoom))) / 2
    return inset, 1 - inset, inset, 1 - inset
end

local function ProgressColor(progress)
    progress = Clamp(tonumber(progress) or 0, 0, 1)
    local red = { 0.96, 0.25, 0.22 }
    local yellow = { 1.00, 0.84, 0.24 }
    local green = { 0.34, 0.86, 0.38 }
    local first, second, fraction
    if progress <= 0.5 then
        first, second, fraction = red, yellow, progress * 2
    else
        first, second, fraction = yellow, green, (progress - 0.5) * 2
    end
    return {
        first[1] + (second[1] - first[1]) * fraction,
        first[2] + (second[2] - first[2]) * fraction,
        first[3] + (second[3] - first[3]) * fraction,
        1,
    }
end

local function ColorToHex(color)
    return string.format("%02x%02x%02x", math.floor(color[1] * 255 + 0.5),
        math.floor(color[2] * 255 + 0.5), math.floor(color[3] * 255 + 0.5))
end

local function ColorText(hex, text)
    if #hex == 6 then hex = "ff" .. hex end
    return "|c" .. hex .. tostring(text or "") .. "|r"
end

local REPUTATION_COLORS = {
    [1] = STATUS_COLORS.critical,
    [2] = { 1.00, 0.50, 0.31, 1 },
    [3] = STATUS_COLORS.warning,
    [4] = { 1.00, 0.83, 0.38, 1 },
    [5] = { 0.83, 0.88, 0.43, 1 },
    [6] = { 0.63, 0.87, 0.48, 1 },
    [7] = STATUS_COLORS.good,
    [8] = { 0.45, 0.82, 0.90, 1 },
}

local function GetDynamicTextColor(moduleId, status)
    if type(moduleId) ~= "string" then moduleId = nil end
    if moduleId and moduleId:match("^reputation%-faction%-") then moduleId = "reputation" end
    if moduleId == "reputation" and type(status) == "number" then
        return REPUTATION_COLORS[math.max(1, math.min(8, math.floor(status)))]
    end
    if type(status) == "number" then
        return ProgressColor(status)
    end
    if type(status) == "string" and STATUS_COLORS[status] then
        return STATUS_COLORS[status]
    end
    return STATUS_COLORS.neutral
end

local function GetDisplayText(display, moduleId)
    local dynamic = HUDCraftDB and HUDCraftDB.general
        and HUDCraftDB.general.moduleTextColorMode == "dynamic"
    if display.labelText ~= nil then
        local label = tostring(display.labelText or "")
        local value = tostring(display.valueText or "")
        if dynamic then
            local color = GetDynamicTextColor(moduleId, display.status)
            return ColorText("ffffffff", label) .. ColorText(ColorToHex(color), value)
        end
        return label .. value
    end
    local text = display.text == nil and "" or tostring(display.text)
    if dynamic and display.isLabel then return ColorText("ffffffff", text) end
    return text
end

local HIGHLIGHT_TEXTURES = {
    soft_white_band = {
        name = "Soft white band",
        effect = {
            fill = { texture = "Interface\\AddOns\\HUDCraft\\Textures\\ModuleHoverFill" },
            line = { texture = "Interface\\AddOns\\HUDCraft\\Textures\\ModuleHoverAccents" },
            fillBlendMode = "BLEND",
            lineBlendMode = "BLEND",
            fillOpacity = 0.9,
            lineOpacity = 0.7,
            sizeScale = 1.05,
            fillWidthScale = 1.05,
            lineWidthScale = 1.05,
            verticalPadding = 12,
            fillGap = 2,
        },
    },
}

local function ApplyModuleHighlight(frame, module, orientation)
    if not frame or not addon.UI or not addon.UI.HoverEffects then return end
    local function Repaint()
        local option = HIGHLIGHT_TEXTURES.soft_white_band
        local effectOptions = {}
        for key, value in pairs(option.effect) do effectOptions[key] = value end
        -- Modules may request orientation-specific adjustments while reusing the
        -- shared hover treatment and lifecycle.
        local moduleEffect = module and module.hoverEffect and module.hoverEffect[orientation]
        if type(moduleEffect) == "table" then
            for key, value in pairs(moduleEffect) do effectOptions[key] = value end
        end
        local styles = addon.UI.WindowStyles
        local style = styles:GetForFrame(frame)
        local tint = style and style.moduleHoverHighlightColor
            or styles:ResolveColor("white", frame)
        if tint then
            local opacity = math.max(0, math.min(1, tonumber(tint[4]) or 1))
            effectOptions.tint = { tint[1], tint[2], tint[3] }
            effectOptions.fillOpacity = (tonumber(effectOptions.fillOpacity) or 1) * opacity
            effectOptions.lineOpacity = (tonumber(effectOptions.lineOpacity) or 1) * opacity
        else
            effectOptions.tint = nil
        end
        if not frame.moduleHoverEffect then
            frame.moduleHoverEffect = addon.UI.HoverEffects:Attach(frame, effectOptions)
        else
            frame.moduleHoverEffect:SetOptions(effectOptions)
        end
    end
    addon.UI.WindowStyles:RegisterVisual(frame, Repaint)
    Repaint()
end

local function HasValidInteraction(module, showDetails)
    local interaction = module and module.interaction
    if type(interaction) == "function" then return true end
    if type(interaction) ~= "table" then return module and module.hasSettingsPage == true or false end
    return type(interaction.onClick) == "function"
        or type(interaction.onRightClick) == "function"
        or module.hasSettingsPage == true
        or (showDetails == true and type(interaction.getDetails) == "function")
end

local function MeasureText(fontString)
    return math.max(0, fontString:GetStringWidth() or 0),
        math.max(0, fontString:GetStringHeight() or 0)
end

local function CreateVisual(parent, options, isModule)
    local visual = CreateFrame(isModule and "Button" or "Frame", nil, parent)
    visual.text = visual:CreateFontString(nil, "ARTWORK", options.fontObject)
    local fontPath, _, fontFlags = visual.text:GetFont()
    if fontPath then visual.text:SetFont(fontPath, options.fontSize, fontFlags or "") end
    visual.text:SetPoint("LEFT", visual, "LEFT", 0, 0)
    visual.text:SetJustifyH("LEFT")
    visual.text:SetJustifyV("MIDDLE")
    visual.text:SetWordWrap(false)

    if addon.UI and addon.UI.WindowStyles then
        local function ApplyTextColor(target)
            local styles = addon.UI.WindowStyles
            local visual = target:GetParent()
            if visual and visual.moduleId and HUDCraftDB and HUDCraftDB.general
                and HUDCraftDB.general.moduleTextColorMode == "dynamic" then
                if visual.moduleTextIsLabel then
                    target:SetTextColor(1, 1, 1, 1)
                    return
                end
                local dynamicColor = GetDynamicTextColor(visual.moduleId, visual.moduleTextStatus)
                if dynamicColor then
                    target:SetTextColor(unpack(dynamicColor))
                    return
                end
            end
            local style = styles:GetForFrame(target)
            local color = style and style.groupContentTextColor
                and styles:ResolveColor(style.groupContentTextColor, style)
                or styles:GetTextColor("textInteractionAccentColor", target)
            target:SetTextColor(unpack(color))
        end
        visual.ApplyModuleTextColor = function() ApplyTextColor(visual.text) end
        addon.UI.WindowStyles:RegisterVisual(visual.text, ApplyTextColor)
        ApplyTextColor(visual.text)
    end
    return visual
end

local function SetVisualDisplay(visual, display, options)
    if type(display) == "string" then display = { text = display } end
    if type(display) ~= "table" then display = {} end

    local text = GetDisplayText(display, visual.moduleId)
    visual.moduleTextStatus = display.status
    visual.moduleTextIsLabel = display.isLabel == true
    if visual.ApplyModuleTextColor then visual.ApplyModuleTextColor() end
    local icon = display.icon
    local iconSize = math.max(1, tonumber(display.iconSize) or options.iconSize)
    local iconSizePixels = type(icon) == "table" and tonumber(icon.sizePixels)
    local iconTexture = icon
    if type(icon) == "table" then iconTexture = icon.texture end
    local textWidth, textHeight = 0, 0

    visual.text:SetText(text)
    if text ~= "" then textWidth, textHeight = MeasureText(visual.text) end

    if iconTexture then
        if not visual.icon then
            visual.icon = visual:CreateTexture(nil, "ARTWORK")
        end
        visual.icon:SetTexture(iconTexture)
        visual.icon:SetTexCoord(GetIconTexCoords(icon))
        visual.icon:ClearAllPoints()
        local pixelLayout = addon.UI and addon.UI.PixelLayout
        if iconSizePixels and pixelLayout and pixelLayout.SetSizeFromPixels then
            pixelLayout:SetSizeFromPixels(visual.icon, iconSizePixels, iconSizePixels)
            iconSize = visual.icon:GetWidth() or iconSize
        elseif iconSizePixels and pixelLayout and pixelLayout.ToUIUnits then
            iconSize = pixelLayout:ToUIUnits(visual.icon, iconSizePixels)
            visual.icon:SetSize(iconSize, iconSize)
        else
            visual.icon:SetSize(iconSize, iconSize)
        end
        visual.icon:SetPoint("LEFT", visual, "LEFT", 0, 0)
        visual.text:ClearAllPoints()
        if text ~= "" then
            visual.text:SetPoint("LEFT", visual.icon, "RIGHT", options.iconTextGap, 0)
        end
    else
        if visual.icon then visual.icon:Hide() end
        visual.text:ClearAllPoints()
        visual.text:SetPoint("LEFT", visual, "LEFT", 0, 0)
    end

    if visual.icon then
        if icon then visual.icon:Show() else visual.icon:Hide() end
    end
    local width = textWidth + (iconTexture and (iconSize + (text ~= "" and options.iconTextGap or 0)) or 0)
    local height = math.max(textHeight, iconTexture and iconSize or 0, 16)
    visual:SetSize(math.max(1, width), height)
    visual:Show()
    return width, height
end

local function CreateSeparator(parent, text, options)
    local visual = CreateVisual(parent, options)
    SetVisualDisplay(visual, text, options)
    return visual
end

local function SameDisplay(left, right)
    if left == right then return true end
    if type(left) == "string" then left = { text = left } end
    if type(right) == "string" then right = { text = right } end
    if type(left) ~= "table" or type(right) ~= "table" then return false end
    local leftIcon = left.icon
    local rightIcon = right.icon
    if type(leftIcon) == "table" then leftIcon = leftIcon.texture end
    if type(rightIcon) == "table" then rightIcon = rightIcon.texture end
    local leftCoords = type(left.icon) == "table" and left.icon.texCoord
    local rightCoords = type(right.icon) == "table" and right.icon.texCoord
    local leftZoom = type(left.icon) == "table" and left.icon.zoom
    local rightZoom = type(right.icon) == "table" and right.icon.zoom
    local leftIconSizePixels = type(left.icon) == "table" and left.icon.sizePixels
    local rightIconSizePixels = type(right.icon) == "table" and right.icon.sizePixels
    local sameCoords = leftCoords == rightCoords
    if type(leftCoords) == "table" and type(rightCoords) == "table" then
        sameCoords = true
        for index = 1, 4 do
            if leftCoords[index] ~= rightCoords[index] then sameCoords = false break end
        end
    end
    return left.text == right.text and leftIcon == rightIcon and sameCoords
        and leftZoom == rightZoom
        and leftIconSizePixels == rightIconSizePixels
        and left.iconSize == right.iconSize
        and left.status == right.status
        and left.labelText == right.labelText and left.valueText == right.valueText
        and left.isLabel == right.isLabel
end

function Renderer:Create(parent, options)
    options = options or {}
    local renderer = setmetatable({}, self)
    renderer.parent = parent
    renderer.options = {
        groupId = options.groupId,
        orientation = options.orientation == "column" and "column" or "row",
        padding = math.max(0, tonumber(options.padding) or DEFAULTS.padding),
        horizontalGap = math.max(0, tonumber(options.horizontalGap or options.gap) or DEFAULTS.horizontalGap),
        verticalGap = math.max(0, tonumber(options.verticalGap) or DEFAULTS.verticalGap),
        horizontalSeparator = options.horizontalSeparator or options.separator or "",
        verticalSeparator = options.verticalSeparator or "",
        iconSize = math.max(1, tonumber(options.iconSize) or DEFAULTS.iconSize),
        iconTextGap = math.max(0, tonumber(options.iconTextGap) or DEFAULTS.iconTextGap),
        fontSize = math.max(1, tonumber(options.fontSize) or DEFAULTS.fontSize),
        fontObject = options.fontObject or DEFAULTS.fontObject,
    }
    renderer.items = {}
    renderer.nodes = {}
    renderer.width = 0
    renderer.height = 0
    renderer.onSizeChanged = options.onSizeChanged
    renderer.onModuleEnter = options.onModuleEnter
    renderer.onModuleLeave = options.onModuleLeave
    return renderer
end

function Renderer:SetItems(items, options)
    items = items or {}
    options = options or {}
    if options.orientation ~= nil then
        self.options.orientation = options.orientation == "column" and "column" or "row"
    end
    if options.gap ~= nil then
        local gap = math.max(0, tonumber(options.gap) or 0)
        self.options.horizontalGap, self.options.verticalGap = gap, gap
    end
    if options.horizontalGap ~= nil then
        self.options.horizontalGap = math.max(0, tonumber(options.horizontalGap) or 0)
    end
    if options.verticalGap ~= nil then
        self.options.verticalGap = math.max(0, tonumber(options.verticalGap) or 0)
    end
    if options.fontSize ~= nil then
        self.options.fontSize = math.max(1, tonumber(options.fontSize) or DEFAULTS.fontSize)
    end
    if options.separator ~= nil then
        self.options.horizontalSeparator = tostring(options.separator)
        self.options.verticalSeparator = tostring(options.separator)
    end
    if options.horizontalSeparator ~= nil then
        self.options.horizontalSeparator = tostring(options.horizontalSeparator)
    end
    if options.verticalSeparator ~= nil then
        self.options.verticalSeparator = tostring(options.verticalSeparator)
    end
    for _, node in ipairs(self.nodes) do node.frame:Hide() end
    self.items = {}
    self.nodes = {}

    for index, item in ipairs(items or {}) do
        local interactive = HasValidInteraction(item.module, item.showDetails == true)
        local module = item.module
        local visual = CreateVisual(self.parent, self.options, interactive)
        local entry = {
            id = item.id,
            moduleId = item.moduleId or item.id,
            module = item.module,
            frame = visual,
            display = item.display,
            showDetails = item.showDetails == true,
        }
        visual.moduleId = entry.moduleId
        if interactive then
            ApplyModuleHighlight(visual, module, self.options.orientation)
            visual:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            visual:SetScript("OnClick", function(frame, button)
                local interaction = module and module.interaction
                if button == "RightButton" and addon.ShowModuleContextMenu then
                    addon:ShowModuleContextMenu(module, frame, self.options.groupId)
                elseif button == "LeftButton" then
                    local action = type(interaction) == "function" and interaction
                        or type(interaction) == "table" and interaction.onClick
                    if type(action) == "function" then action(frame) end
                end
            end)
        end
        if item.module and item.showDetails and self.onModuleEnter then
            visual:HookScript("OnEnter", function(frame)
                self.onModuleEnter(module, frame)
            end)
        end
        if item.module and item.showDetails and self.onModuleLeave then
            visual:HookScript("OnLeave", function(frame)
                self.onModuleLeave(module, frame)
            end)
        end
        if item.display ~= nil then
            entry.width, entry.height = SetVisualDisplay(visual, item.display, self.options)
        end
        self.items[#self.items + 1] = entry
        self.nodes[#self.nodes + 1] = { frame = visual, entry = entry }

        local separatorText = self.options.orientation == "row"
            and self.options.horizontalSeparator or self.options.verticalSeparator
        if index < #items and separatorText ~= "" then
            local separator = CreateSeparator(self.parent, separatorText, self.options)
            self.nodes[#self.nodes + 1] = { frame = separator, separator = true, display = separatorText }
        end
    end

    self:Draw(false)
end

function Renderer:SetOptions(options)
    options = options or {}
    local orientation = options.orientation == "column" and "column" or "row"
    local horizontalGap = options.horizontalGap == nil and self.options.horizontalGap
        or math.max(0, tonumber(options.horizontalGap) or 0)
    local verticalGap = options.verticalGap == nil and self.options.verticalGap
        or math.max(0, tonumber(options.verticalGap) or 0)
    if options.gap ~= nil then
        horizontalGap, verticalGap = math.max(0, tonumber(options.gap) or 0), math.max(0, tonumber(options.gap) or 0)
    end
    local horizontalSeparator = self.options.horizontalSeparator
    if options.horizontalSeparator ~= nil then horizontalSeparator = tostring(options.horizontalSeparator) end
    local verticalSeparator = self.options.verticalSeparator
    if options.verticalSeparator ~= nil then verticalSeparator = tostring(options.verticalSeparator) end
    local fontSize = options.fontSize == nil and self.options.fontSize
        or math.max(1, tonumber(options.fontSize) or self.options.fontSize)
    if options.separator ~= nil then
        horizontalSeparator, verticalSeparator = tostring(options.separator), tostring(options.separator)
    end
    local orientationChanged = orientation ~= self.options.orientation
    local separatorsChanged = horizontalSeparator ~= self.options.horizontalSeparator
        or verticalSeparator ~= self.options.verticalSeparator
    local fontSizeChanged = fontSize ~= self.options.fontSize
    if not orientationChanged and not separatorsChanged
        and not fontSizeChanged
        and horizontalGap == self.options.horizontalGap and verticalGap == self.options.verticalGap then
        return false
    end
    self.options.orientation = orientation
    self.options.horizontalGap, self.options.verticalGap = horizontalGap, verticalGap
    self.options.horizontalSeparator, self.options.verticalSeparator = horizontalSeparator, verticalSeparator
    self.options.fontSize = fontSize
    if fontSizeChanged then
        for _, node in ipairs(self.nodes) do
            local visual = node.frame
            local fontPath, _, fontFlags = visual.text:GetFont()
            if fontPath then visual.text:SetFont(fontPath, fontSize, fontFlags or "") end
            if node.entry then
                node.entry.width, node.entry.height = SetVisualDisplay(visual, node.entry.display, self.options)
            elseif node.separator then
                SetVisualDisplay(visual, node.display, self.options)
            end
        end
        self:Draw(false)
    end
    if orientationChanged or separatorsChanged then self:SetItems(self.items) else self:Draw(false) end
    return true
end

function Renderer:UpdateItem(id, display)
    return self:UpdateItems({ [id] = display })
end

function Renderer:SetPadding(padding)
    padding = math.max(0, tonumber(padding) or self.options.padding)
    if math.abs(padding - self.options.padding) < 0.01 then return false end
    self.options.padding = padding
    return self:Draw(true)
end

function Renderer:UpdateItems(updates)
    local sizeChanged = false
    for _, item in ipairs(self.items) do
        local display = updates[item.id]
        if display ~= nil and not SameDisplay(item.display, display) then
            local width, height = SetVisualDisplay(item.frame, display, self.options)
            if math.abs(width - (item.width or -1)) > 0.5
                or math.abs(height - (item.height or -1)) > 0.5 then
                sizeChanged = true
            end
            item.width, item.height, item.display = width, height, display
        end
    end
    if sizeChanged then self:Draw(false) end
    return sizeChanged
end

function Renderer:RefreshTextColors()
    local sizeChanged = false
    for _, node in ipairs(self.nodes) do
        if node.entry then
            local width, height = SetVisualDisplay(node.frame, node.entry.display, self.options)
            if math.abs(width - (node.entry.width or -1)) > 0.5
                or math.abs(height - (node.entry.height or -1)) > 0.5 then
                node.entry.width, node.entry.height = width, height
                sizeChanged = true
            end
        end
    end
    if sizeChanged then self:Draw(false) end
end

function Renderer:Draw(forceResize)
    local horizontal = self.options.orientation == "row"
    local padding = self.options.padding
    local gap = horizontal and self.options.horizontalGap or self.options.verticalGap
    local contentWidth, contentHeight = 0, 0

    for _, node in ipairs(self.nodes) do
        local frame = node.frame
        local width = math.max(1, node.entry and node.entry.width or frame:GetWidth() or 1)
        local height = math.max(1, node.entry and node.entry.height or frame:GetHeight() or 1)
        if horizontal then
            contentWidth = contentWidth + width
            contentHeight = math.max(contentHeight, height)
        else
            contentWidth = math.max(contentWidth, width)
            contentHeight = contentHeight + height
        end
    end

    local nodeCount = #self.nodes
    if nodeCount > 1 then
        if horizontal then contentWidth = contentWidth + gap * (nodeCount - 1)
        else contentHeight = contentHeight + gap * (nodeCount - 1) end
    end

    local width = contentWidth + padding * 2
    local height = contentHeight + padding * 2
    local sizeChanged = math.abs(width - self.width) > 0.5 or math.abs(height - self.height) > 0.5
    local cursor = padding

    for _, node in ipairs(self.nodes) do
        local frame = node.frame
        local nodeWidth = math.max(1, node.entry and node.entry.width or frame:GetWidth() or 1)
        local nodeHeight = math.max(1, node.entry and node.entry.height or frame:GetHeight() or 1)
        frame:ClearAllPoints()
        if horizontal then
            frame:SetPoint("TOPLEFT", self.parent, "TOPLEFT", cursor, -(padding + (contentHeight - nodeHeight) / 2))
            cursor = cursor + nodeWidth + gap
        else
            frame:SetPoint("TOPLEFT", self.parent, "TOPLEFT", padding + (contentWidth - nodeWidth) / 2, -cursor)
            cursor = cursor + nodeHeight + gap
        end
        frame:Show()
    end

    self.width, self.height = width, height
    if forceResize or sizeChanged then
        if self.onSizeChanged then self.onSizeChanged(width, height) end
    end
    return sizeChanged
end

addon.GroupRenderer = Renderer
