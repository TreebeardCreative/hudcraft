local addonName, addon = ...
local SIDEBAR_SECTION_TITLE_FONT_SIZE = 14
local SETTINGS_SIDEBAR_HEADER_FONT_SIZE = 18
local SETTINGS_SIDEBAR_PAGE_FONT_SIZE = 16
local HUDCRAFT_SETTINGS_SECTION_WIDTH_PIXELS = 600
local SETTINGS_PAGE_BOTTOM_INSET_PIXELS = 10
local HUDCRAFT_SETTINGS_LEGACY_BORDERS_ENABLED = false

local function ScreenPixelsToUIUnits(pixels, region)
    return addon.UI.PixelLayout:ToUIUnits(region, pixels)
end

local PAGES = {
    {
        id = "main",
        title = "Main",
        subpages = {
            { id = "welcome", title = "Welcome" },
            { id = "global-styles", title = "Global Styles" },
        },
    },
    { id = "style", title = "Style", subpages = { { id = "overrides", title = "Style Overrides" } } },
    { id = "groups", title = "Groups", subpages = {
        { id = "group-creation", title = "Group Creation" },
        { id = "group-management", title = "Group Management" },
        { id = "module-settings", title = "Module Settings" },
    } },
}

-- SettingsPageHost owns the scroll frame, content measurement, popup reserve,
-- and scrollbar lifecycle. Keep a small body Section around each consumer flow
-- so the host can measure every existing page layout through its normal API.
local function CreateHostedPage(ui, parent, layout, pageId, opts)
    local host = ui.SettingsPageHost:CreateEmbedded(parent, pageId)
    if opts and opts.deferViewportMeasureUntilResizeEnd then
        host.deferViewportMeasureUntilResizeEnd = true
    end
    host.scroll:SetClipsChildren(true)
    local body = layout:Section(host.content, pageId .. "-body", { border = false })
    local row = layout:Row(body, pageId .. "-body-row", { flow = true })
    layout:AddContent(body, row, { fillWidth = true })
    local flow = layout:Container(row, pageId .. "-body-flow")
    layout:AddContent(row, flow, { fillWidth = true })
    return host, flow
end

local function BindHostedPage(ui, host)
    ui.SettingsPageHost:BindSections(host)
    if host.ScheduleMeasure then host.ScheduleMeasure() end
end

local function CreateRoundedSettingsSection(ui, layout, parent, id)
    -- Rounded sections in hosted pages start at the page's top-left and stack
    -- downward; future migrated pages should use this helper for that layout.
    parent.layoutHorizontalAlign = "LEFT"
    local sectionFrame = CreateFrame("Frame", nil, parent)
    sectionFrame:SetHeight(1)
    layout:AddContent(parent, sectionFrame, { fillWidth = false })
    sectionFrame.layoutPreferredWidth = ScreenPixelsToUIUnits(
        HUDCRAFT_SETTINGS_SECTION_WIDTH_PIXELS, sectionFrame)

    local section = layout:Section(sectionFrame, id, {
        border = false,
        borderGeometry = {
            contentInsets = { left = 5, right = 5, top = 5, bottom = 10 },
        },
    })
    section:SetPoint("TOPLEFT", sectionFrame, "TOPLEFT")
    sectionFrame.layoutMeasureHeight = function()
        sectionFrame:SetWidth(sectionFrame.layoutPreferredWidth)
        section:SetWidth(sectionFrame.layoutPreferredWidth)
        layout:ReflowSection(section)
        local height = math.max(1, section:GetHeight())
        sectionFrame:SetHeight(height)
        return height
    end

    local surface = ui.NineSlice:CreateFrameSurface(section, section, {
        treatment = "rounded",
        borderTreatment = "pixel2RoundedBorder",
        canvasTreatment = "pixel12RoundedCanvas",
        borderOpacity = 100,
        canvasOpacity = 100,
    })
    local function RefreshSurfaceTint(target)
        local canvas = ui.WindowStyles:GetMainCanvasColor(target)
        local border = ui.WindowStyles:ResolveColor("interactionAccent_4", target)
        surface:SetCanvasTint(canvas[1], canvas[2], canvas[3])
        surface:SetBorderTint(border[1], border[2], border[3])
    end
    RefreshSurfaceTint(section)
    ui.WindowStyles:RegisterVisual(section, RefreshSurfaceTint)
    return section
end

StaticPopupDialogs["HUDCRAFT_DELETE_GROUP"] = {
    text = "Delete the group \"%s\"?",
    button1 = YES,
    button2 = NO,
    OnAccept = function(_, groupId)
        if addon:DeleteGroup(groupId) then
            if addon.groupCreationRefresh then addon.groupCreationRefresh() end
            if addon.groupManagementRefresh then addon.groupManagementRefresh() end
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

function addon:CreateSettingsWindow()
    local ui = self.UI
    local geometry = ui.WindowStyles.GeometryDefaults or {}
    local navGap = tonumber(geometry.navigationGap) or 10
    local subpageHeight = tonumber(geometry.navigationItemHeight) or 28
    local function UseSquareActionButtonSurface(content)
        local button = content and content.Button
        local surface = button and button.nineSliceSurface
        if surface and surface.SetTreatments then
            surface:SetTreatments("pixel2SquareBorder", "pixel12SquareCanvas")
            if button._tbuVisualStateApplier then
                button._tbuVisualStateApplier(button, button:IsMouseOver())
            end
        end
        return content
    end
    ui.WindowStyles:SetConsumerPreset(self.name, HUDCraftDB.styles.settings)
    ui.WindowStyles:SetConsumerLegacyBordersEnabled(
        self.name, HUDCRAFT_SETTINGS_LEGACY_BORDERS_ENABLED)
    local window = ui.WindowFrame:Create({
        id = "settings",
        title = "hudcraft",
        owner = self.name,
        sizing = {
            initial = { width = 620, height = 440 },
            minimum = {
                width = ScreenPixelsToUIUnits(650, UIParent),
                height = ScreenPixelsToUIUnits(600, UIParent),
            },
            position = {
                x = 220, y = -80,
                anchor = { point = "TOPLEFT", relativePoint = "TOPLEFT" },
                settleToTopLeft = true,
            },
        },
        interaction = { resize = { corner = true } },
        frameHeader = {
            placement = "inside",
            collapseMode = "resize",
            height = 50,
            collapsedWidth = ScreenPixelsToUIUnits(225, UIParent),
            collapsedHeight = 50,
            collapsedMinimum = { width = ScreenPixelsToUIUnits(225, UIParent), height = 50 },
            collapsedSurfaceTreatments = {
                border = "pixel2RoundedBorder",
                canvas = "pixel12RoundedCanvas",
            },
            buttonOptions = {
                visualSizePixels = 25,
                hitWidthPixels = 28,
                hitHeightPixels = 28,
            },
            controls = { close = true, minimize = true },
        },
        surface = {
            frameBorder = "none",
            background = { color = { 0, 0, 0 }, opacity = 0 },
            nineSlice = {
                treatment = "rounded",
                borderTreatment = "pixel2RoundedBorder",
                canvasTreatment = "pixel12RoundedCanvas",
                cornerWidth = 25,
                cornerHeight = 25,
                edgeThickness = 25,
                borderOpacity = 100,
                canvasOpacity = 98,
            },
        },
    })
    local title = window.frameHeader and window.frameHeader.label
    if title then
        local fontPath, _, fontFlags = title:GetFont()
        if fontPath then title:SetFont(fontPath, 20, fontFlags or "") end
    end
    self.settingsWindow = window
    local settingsBodyWasShown
    local motionNotice = window:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    motionNotice:SetPoint("CENTER", window, "CENTER", 0, 0)
    motionNotice:SetText("Under Construction")
    local motionNoticeFont, _, motionNoticeFlags = motionNotice:GetFont()
    if motionNoticeFont then
        motionNotice:SetFont(motionNoticeFont, 20, motionNoticeFlags or "")
    end
    motionNotice:SetTextColor(unpack(ui.WindowStyles:GetTextColor("textInteractionAccentColor", window)))
    motionNotice:Hide()
    if window.AddMotionStateListener then
        window:AddMotionStateListener(function(_, isMoving, isResizing)
            local motionActive = isMoving or isResizing
            if motionActive then
                if settingsBodyWasShown == nil then
                    settingsBodyWasShown = window.content:IsShown()
                end
                if settingsBodyWasShown then
                    window.content:Hide()
                    motionNotice:Show()
                end
            elseif settingsBodyWasShown ~= nil then
                motionNotice:Hide()
                if settingsBodyWasShown then window.content:Show() end
                settingsBodyWasShown = nil
            end
        end)
    end
    self.settingsLayoutMode = "sidebar"

    local escapeFrameName = "HUDCraftSettingsWindow"
    _G[escapeFrameName] = window
    if type(UISpecialFrames) == "table" then
        local alreadyRegistered = false
        for _, registeredName in ipairs(UISpecialFrames) do
            if registeredName == escapeFrameName then
                alreadyRegistered = true
                break
            end
        end
        if not alreadyRegistered then
            UISpecialFrames[#UISpecialFrames + 1] = escapeFrameName
        end
    end

    local sidebarNavigation = CreateFrame("Frame", nil, window.content)
    sidebarNavigation:SetPoint("TOPLEFT", window.content, "TOPLEFT", 0, 0)
    sidebarNavigation:SetPoint("BOTTOMLEFT", window.content, "BOTTOMLEFT", 0, 0)
    sidebarNavigation:SetWidth(ScreenPixelsToUIUnits(250, sidebarNavigation))
    local sidebarDivider = ui.NineSlice:CreateBorderEdge(sidebarNavigation, "right", {
        treatment = "pixel2SquareBorder",
        edgeThickness = 2,
        layer = "BORDER",
    })
    if sidebarDivider then
        ui.WindowStyles:RegisterVisual(sidebarDivider, function(target)
            target:SetVertexColor(unpack(ui.WindowStyles:GetSubpageUnderlineColor(window.content)))
        end)
        sidebarDivider:SetVertexColor(unpack(ui.WindowStyles:GetSubpageUnderlineColor(window.content)))
    end

    local pageArea = CreateFrame("Frame", nil, window.content)
    pageArea:SetPoint("TOPLEFT", sidebarNavigation, "TOPRIGHT", navGap, 0)
    local function ApplyPageAreaBottomInset()
        pageArea:SetPoint("BOTTOMRIGHT", window.content, "BOTTOMRIGHT", 0,
            ScreenPixelsToUIUnits(SETTINGS_PAGE_BOTTOM_INSET_PIXELS, pageArea))
    end
    ApplyPageAreaBottomInset()
    window.content:HookScript("OnSizeChanged", ApplyPageAreaBottomInset)

    local pageFrames = {}
    local sidebarButtons = {}
    for _, page in ipairs(PAGES) do
        local pageId = page.id
        pageFrames[pageId] = {}
        for _, subpage in ipairs(page.subpages) do
            local subpageId = subpage.id
            local content = CreateFrame("Frame", nil, pageArea)
            content:SetAllPoints(pageArea)
            content:Hide()
            if pageId == "main" and subpageId == "welcome" then
                local layout = ui.SettingsLayout
                local controls = ui.SettingsControls
                local host, flow = CreateHostedPage(ui, content, layout, "hudcraft-welcome")
                flow.layoutHorizontalAlign = "LEFT"
                local function AddAreaHeader(parent, text, centered)
                    local label
                    if centered then
                        label = layout:AreaHeader(parent, text, { justifyH = "CENTER" })
                    else
                        label = layout:AreaHeader(parent, text)
                    end
                    if not label then return end
                    return label
                end
                local function AddHeader(parent, text)
                    return AddAreaHeader(parent, text, false)
                end
                local function AddCenteredHeader(parent, text)
                    return AddAreaHeader(parent, text, true)
                end
                local function AddText(parent, text, isNote, justifyH)
                    local item
                    if isNote then
                        item = layout:Note(parent, text, { justifyH = justifyH })
                    else
                        item = layout:Text(parent, text, { justifyH = justifyH })
                    end
                    layout:AddContent(parent, item, { fillWidth = true, wrap = true })
                    return item
                end
                local function AddAction(parent, label, callback)
                    local actionRow = layout:Row(parent, "hudcraft-discord-action-row", { flow = true })
                    local actionColumn = layout:Columns(actionRow, 1, { "discord-action" }, {
                        horizontalAlign = "CENTER",
                    })[1]
                    local item = controls.AddActionButtonContent(actionColumn, label, callback, {
                        widthMode = "auto",
                        autoHeight = true,
                    })
                    UseSquareActionButtonSurface(item)
                    layout:AddContent(actionColumn, item, {
                        role = "button",
                        fillWidth = false,
                    })
                    return item
                end
                local function AddTwoColumns(parent, id, leftId, rightId)
                    local row = layout:Row(parent, id, { flow = true })
                    local columns = layout:Columns(row, 2, { leftId, rightId })
                    return columns[1], columns[2]
                end
                local function NewRoundedSection(id, title, summary, centered)
                    local section = CreateRoundedSettingsSection(ui, layout, flow, id)
                    local titleHeader
                    if centered then
                        titleHeader = AddCenteredHeader(section, title)
                    else
                        titleHeader = AddHeader(section, title)
                    end
                    if summary then
                        AddText(section, summary, true, centered and "CENTER" or nil)
                    end
                    return section, titleHeader
                end

                local addonInfo = NewRoundedSection("addon-information", "Addon Information", nil, true)
                AddText(addonInfo,
                    "hudcraft is a lightweight information HUD for WoW Forever. It works " ..
                    "alongside your existing interface, focusing on useful information " ..
                    "without replacing your UI.\n\n", false)
                local brushfire = ui.WindowStyles.Presets["Brushfire"]
                local authorColor = brushfire
                    and ui.WindowStyles:ResolveColor("interactionAccent_4", brushfire)
                if type(authorColor) == "table" then
                    local red = math.floor((tonumber(authorColor[1]) or 1) * 255 + 0.5)
                    local green = math.floor((tonumber(authorColor[2]) or 0) * 255 + 0.5)
                    local blue = math.floor((tonumber(authorColor[3]) or 0) * 255 + 0.5)
                    AddText(addonInfo, string.format("Developed by |cff%02x%02x%02xTreebeardCreative|r.\n\n",
                        red, green, blue), false)
                else
                    AddText(addonInfo, "Developed by TreebeardCreative.\n\n", false)
                end

                local settingsColumn, groupsColumn = AddTwoColumns(addonInfo,
                    "addon-information-row", "settings-characters", "groups-modules")
                AddHeader(settingsColumn, "Settings and Characters")
                AddText(settingsColumn,
                    "Group definitions are shared across your account. Visibility and " ..
                    "positions are saved per character. Notepads can keep text account-wide " ..
                    "or per character.\n\n")
                AddHeader(groupsColumn, "Groups and Modules")
                AddText(groupsColumn,
                    "Groups are compact HUD displays for selected information. Choose " ..
                    "modules, arrange their order, and set each Group's layout and behavior.\n\n")

                local feedbackColumn, communityColumn = AddTwoColumns(addonInfo,
                    "support-row", "feedback-bugs", "community")
                AddHeader(feedbackColumn, "Feedback and Bugs")
                AddText(feedbackColumn,
                    "If something looks wrong or behaves unexpectedly, report what you were " ..
                    "doing and what you expected to happen.\n\n")
                AddHeader(communityColumn, "Community")
                AddText(communityColumn,
                    "Join the hudcraft Discord to share suggestions, report issues, and " ..
                    "follow development.\n\n")
                local discordUrl = "https://discord.gg/q3ey4Bbqeh"
                local discordBrowser = {
                    OpenExternalLink = function() LaunchURL(discordUrl) end,
                    CopyExternalLink = function() CopyToClipboard(discordUrl) end,
                }
                AddAction(communityColumn, "Join the Discord", function()
                    StaticPopup_Show("EXTERNAL_LINK", discordUrl, nil, {
                        url = discordUrl,
                        browser = discordBrowser,
                    })
                end)

                local whatsNew = NewRoundedSection("whats-new", "What's New", nil, true)
                AddText(whatsNew,
                    "- Custom color picker accessed by clicking the color swatch on color inputs.\n" ..
                    "- Group overrides expanded to include custom hover and interaction colors.\n" ..
                    "- Settings respond more naturally to user changes.\n" ..
                    "- Text size changes to account for lower resolutions (Future update for more customization on this).",
                    false, "LEFT")

                local versionSection = NewRoundedSection("version-installation",
                    "hudcraft Version", "Current build information for troubleshooting.", true)
                AddCenteredHeader(versionSection, "Installed Build")
                local installedVersion = C_AddOns.GetAddOnMetadata(addonName, "Version") or "Unknown"
                AddText(versionSection,
                    "Current hudcraft version: " .. tostring(installedVersion) .. "\n" ..
                    "Client: WoW Forever 1.60.1\n" ..
                    "When reporting a bug or sharing feedback, include your installed version.",
                    false, "CENTER")

                local commandSection, commandHeader = NewRoundedSection("chat-commands", "Chat Commands",
                    nil, true)
                AddText(commandSection, table.concat(self.commandHelpLines or {}, "\n"), false, "LEFT")

                BindHostedPage(ui, host)
            elseif pageId == "main" and subpageId == "global-styles" then
                local layout = ui.SettingsLayout
                local controls = ui.SettingsControls
                local styles = ui.WindowStyles
                local host, flow = CreateHostedPage(ui, content, layout, "hudcraft-global-styles")
                local scroll, pageContent, scrollbar = host.scroll, host.content, host.scrollbar

                local function AddHeader(parent, text)
                    return layout:AreaHeader(parent, text)
                end
                local function AddControl(parent, control, role)
                    layout:AddContent(parent, control, { role = role, fillWidth = true, wrap = true })
                    return control
                end
                local function AddColumns(parent, id, leftId, rightId)
                    local row = layout:Row(parent, id, { flow = true })
                    return layout:Columns(row, 2, { leftId, rightId })
                end
                local function NewSection(id, title)
                    local section = CreateRoundedSettingsSection(ui, layout, flow,
                        "hudcraft-global-styles-" .. id)
                    AddHeader(section, title)
                    return section
                end
                local styleNames, seenStyles = {}, {}
                for _, name in ipairs({ "Brushfire", "Embersteel", "Warm Warcraft" }) do
                    if styles.Presets[name] then
                        styleNames[#styleNames + 1] = name
                        seenStyles[name] = true
                    end
                end
                local additionalStyles = {}
                for name in pairs(styles.Presets) do
                    if not seenStyles[name] and not self:IsGroupStyleOverridePreset(name) then
                        additionalStyles[#additionalStyles + 1] = name
                    end
                end
                table.sort(additionalStyles)
                for _, name in ipairs(additionalStyles) do styleNames[#styleNames + 1] = name end
                local styleOptions = {}
                for _, name in ipairs(styleNames) do
                    styleOptions[#styleOptions + 1] = { name = name, value = name }
                end

                local styleSection = NewSection("styles", "Styles")
                AddControl(styleSection, controls.AddDropdownContent(styleSection,
                    "Settings panel style", styleOptions,
                    function()
                        local current = HUDCraftDB.styles.settings
                        return styles.Presets[current] and current or styles.DefaultPreset
                    end,
                    function(value)
                        if not styles.Presets[value] then return end
                        HUDCraftDB.styles.settings = value
                        styles:SetConsumerPreset(self.name, value)
                    end), "dropdown")

                local framesSection = NewSection("frames", "Frames")
                local framesRow = layout:Row(framesSection, "hudcraft-global-frames-row", { flow = true })
                layout:AddContent(framesSection, framesRow, { fillWidth = true })
                local frameColumns = layout:Columns(framesRow, 3, {
                    "hudcraft-global-frames-group-style",
                    "hudcraft-global-frames-size",
                    "hudcraft-global-frames-shape",
                })
                AddControl(frameColumns[1], controls.AddDropdownContent(frameColumns[1],
                    "Group style", styleOptions,
                    function()
                        local current = HUDCraftDB.styles.groups
                        return styles.Presets[current] and current or styles.DefaultPreset
                    end,
                    function(value)
                        if not styles.Presets[value] then return end
                        HUDCraftDB.styles.groups = value
                        self:ApplyAllGroupAppearances()
                        ui:RefreshAll()
                    end), "dropdown")

                local frameSizeOptions = {
                    { name = "1 pixel", value = 1 },
                    { name = "2 pixels", value = 2 },
                    { name = "6 pixels", value = 6 },
                }
                AddControl(frameColumns[2], controls.AddDropdownContent(frameColumns[2],
                    "Frame size", frameSizeOptions,
                    function() return HUDCraftDB.styles.frames.size end,
                    function(value)
                        value = tonumber(value)
                        if value ~= 1 and value ~= 2 and value ~= 6 then return end
                        HUDCraftDB.styles.frames.size = value
                        self:ApplyAllGroupAppearances()
                    end), "dropdown")

                local frameShapeOptions = {
                    { name = "Square", value = "square" },
                    { name = "Rounded", value = "rounded" },
                    { name = "Chamfered", value = "chamfered" },
                }
                AddControl(frameColumns[3], controls.AddDropdownContent(frameColumns[3],
                    "Corner style", frameShapeOptions,
                    function() return HUDCraftDB.styles.frames.shape end,
                    function(value)
                        if value ~= "square" and value ~= "rounded" and value ~= "chamfered" then return end
                        HUDCraftDB.styles.frames.shape = value
                        self:ApplyAllGroupAppearances()
                    end), "dropdown")

                local controlsSection = NewSection("groups", "Groups")
                local controlsColumns = AddColumns(controlsSection, "control-options",
                    "frame-layer", "group-text-size")

                local frameLayers = {
                    { name = "1 — Background", value = 1 },
                    { name = "2 — Low", value = 2 },
                    { name = "3 — Medium", value = 3 },
                    { name = "4 — High", value = 4 },
                    { name = "5 — Dialog", value = 5 },
                }
                AddControl(controlsColumns[1], controls.AddDropdownContent(controlsColumns[1],
                    "Group frame level", frameLayers,
                    function() return HUDCraftDB.general.groupFrameLayer or 3 end,
                    function(value)
                        HUDCraftDB.general.groupFrameLayer = value
                        self:ApplyAllGroupFrameLayers()
                    end), "dropdown")

                local fontSizes = {}
                for _, size in ipairs({ 10, 11, 12, 13, 14, 16, 18, 20, 22, 24 }) do
                    fontSizes[#fontSizes + 1] = { name = tostring(size), value = size }
                end
                AddControl(controlsColumns[2], controls.AddDropdownContent(controlsColumns[2],
                    "Group text size", fontSizes,
                    function() return HUDCraftDB.general.fontSize or 14 end,
                    function(value)
                        HUDCraftDB.general.fontSize = value
                        self:RefreshAllGroups()
                    end), "dropdown")

                local clockSources = {
                    { name = "Local time", value = "local" },
                    { name = "Realm time", value = "realm" },
                }
                AddControl(controlsSection, controls.AddDropdownContent(controlsSection,
                    "Clock time source", clockSources,
                    function() return HUDCraftDB.general.clockSource or "local" end,
                    function(value)
                        if value ~= "local" and value ~= "realm" then return end
                        HUDCraftDB.general.clockSource = value
                        self:RefreshAllGroups({ "clock" })
                    end), "dropdown")

                local separatorSection = NewSection("separators", "Separators")
                local separatorColumns = AddColumns(separatorSection, "separator-options",
                    "horizontal-separator", "vertical-separator")
                local separatorStyles = {
                    { name = "None", value = "" },
                    { name = "Dash (-)", value = "-" },
                    { name = "Bar (|)", value = "|" },
                }
                AddControl(separatorColumns[1], controls.AddDropdownContent(separatorColumns[1],
                    "Horizontal separator", separatorStyles,
                    function() return HUDCraftDB.general.horizontalSeparator end,
                    function(value)
                        HUDCraftDB.general.horizontalSeparator = value
                        self:RefreshAllGroups()
                    end), "dropdown")
                AddControl(separatorColumns[2], controls.AddDropdownContent(separatorColumns[2],
                    "Vertical separator", separatorStyles,
                    function() return HUDCraftDB.general.verticalSeparator end,
                    function(value)
                        HUDCraftDB.general.verticalSeparator = value
                        self:RefreshAllGroups()
                    end), "dropdown")

                BindHostedPage(ui, host)
            elseif pageId == "style" and subpageId == "overrides" then
                local layout = ui.SettingsLayout
                local controls = ui.SettingsControls
                local styles = ui.WindowStyles
                local colorFactory = ui.ColorFactory
                local host, flow = CreateHostedPage(ui, content, layout, "hudcraft-style-overrides")
                local scroll, pageContent, scrollbar = host.scroll, host.content, host.scrollbar
                flow.layoutHorizontalAlign = "LEFT"

                local function AddHeader(parent, text)
                    return layout:AreaHeader(parent, text)
                end
                local section = CreateRoundedSettingsSection(ui, layout, flow,
                    "hudcraft-group-style-overrides")
                AddHeader(section, "Group Style Overrides")

                local overrides = HUDCraftDB.styles.groupOverrides
                local function GetCurrentGroupBaseColor(key)
                    local base = styles.Presets[HUDCraftDB.styles.groups]
                        or styles.Presets[styles.DefaultPreset]
                    if not base then return colorFactory.ToHex(colorFactory.white) end
                    local value
                    if key == "text" then
                        value = styles:ResolveColor(base.textInteractionAccentColor, base)
                    elseif key == "notepadText" then
                        value = styles:ResolveColor(base.textMainColor, base)
                    elseif key == "border" then
                        value = styles:GetWindowBorderColor(base)
                    elseif key == "interaction" then
                        value = styles:GetWindowInteractionColor(base)
                    elseif key == "hover" then
                        value = styles:GetWindowHighlightColor(base)
                    else
                        value = styles:GetMainCanvasColor(base)
                    end
                    return colorFactory.ToHex(value) or colorFactory.ToHex(colorFactory.white)
                end
                local function GetOverrideColor(key)
                    local saved = overrides.colors[key]
                    if type(saved) == "string" and saved:match("^#%x%x%x%x%x%x$") then
                        return saved
                    end
                    return GetCurrentGroupBaseColor(key)
                end
                local function SetOverrideColor(key, value)
                    if type(value) ~= "string" or not value:match("^#%x%x%x%x%x%x$") then
                        return false
                    end
                    overrides.colors[key] = value:upper()
                    return true
                end
                local function GetOverrideOpacity(key)
                    return math.max(0, math.min(100, tonumber(overrides.opacity[key]) or 100))
                end
                local function SetOverrideOpacity(key, value)
                    value = tonumber(value)
                    if not value or value < 0 or value > 100 then return false end
                    overrides.opacity[key] = math.floor(value + 0.5)
                    self:ApplyAllGroupAppearances()
                    return true
                end

                local overrideRows = {
                    { key = "text", colorLabel = "Group text color" },
                    { key = "notepadText", colorLabel = "Notepad text color" },
                    { key = "border", colorLabel = "Border color" },
                    { key = "interaction", colorLabel = "Interaction color" },
                    { key = "hover", colorLabel = "Hover color" },
                    { key = "background", colorLabel = "Background color" },
                }
                for _, rowDefinition in ipairs(overrideRows) do
                    local row = layout:Row(section,
                        "hudcraft-group-style-override-" .. rowDefinition.key, {
                            flow = true,
                            padding = 2,
                        })
                    local colorInput = controls.AddHexColorContent(row, rowDefinition.colorLabel,
                        function() return GetOverrideColor(rowDefinition.key) end,
                        function(value) return SetOverrideColor(rowDefinition.key, value) end,
                        function() self:ApplyAllGroupAppearances() end,
                        {
                            get = function() return GetOverrideOpacity(rowDefinition.key) end,
                            set = function(value) return SetOverrideOpacity(rowDefinition.key, value) end,
                        })
                    colorInput.editBox:SetMaxLetters(7)
                    layout:AddContent(row, colorInput, { role = "color", fillWidth = true })
                end

                local resetRow = layout:Row(section, "hudcraft-clear-group-overrides-row", {
                    flow = true,
                    padding = 2,
                })
                local resetColumns = layout:Columns(resetRow, 1, {
                    "hudcraft-clear-group-overrides-button",
                }, {
                    horizontalAlignments = { "CENTER" },
                    verticalAlignments = { "CENTER" },
                })
                local clearOverridesButton = controls.AddActionButtonContent(
                    resetColumns[1], "Clear Group Overrides", function()
                        for key in pairs(overrides.colors) do overrides.colors[key] = nil end
                        for key in pairs(overrides.opacity) do overrides.opacity[key] = nil end
                        self:ApplyAllGroupAppearances()
                        ui:RefreshAll()
                    end, { widthMode = "auto" })
                UseSquareActionButtonSurface(clearOverridesButton)
                layout:AddContent(resetColumns[1], clearOverridesButton, { role = "button" })

                BindHostedPage(ui, host)
            elseif pageId == "groups" and subpageId == "group-creation" then
                local layout = ui.SettingsLayout
                local controls = ui.SettingsControls
                local metrics = layout.Metrics
                local host, flow = CreateHostedPage(ui, content, layout, "hudcraft-group-creation", {
                    deferViewportMeasureUntilResizeEnd = true,
                })
                local scroll, pageContent, scrollbar = host.scroll, host.content, host.scrollbar
                flow.layoutHorizontalAlign = "LEFT"

                local groupsSection = CreateRoundedSettingsSection(ui, layout, flow,
                    "hudcraft-group-creation-list")
                local notepadsSection = CreateRoundedSettingsSection(ui, layout, flow,
                    "hudcraft-notepad-creation-list")
                layout:AreaHeader(groupsSection, "Groups")
                layout:AreaHeader(notepadsSection, "Notepads")
                local groupRowsContainer = layout:Container(groupsSection,
                    "hudcraft-group-creation-rows")
                layout:AddContent(groupsSection, groupRowsContainer, { fillWidth = true })
                local notepadRowsContainer = layout:Container(notepadsSection,
                    "hudcraft-notepad-creation-rows")
                layout:AddContent(notepadsSection, notepadRowsContainer, { fillWidth = true })
                local groupRows, groupInputs = {}, {}
                local notepadRows, notepadInputs = {}, {}

                local function CreateGroupRow(groupId, group)
                    local isNotepad = group.kind == "notepad"
                    local parent = isNotepad and notepadRowsContainer or groupRowsContainer
                    local row = layout:Row(parent, (isNotepad and "hudcraft-notepad-row-" or "hudcraft-group-row-") .. tostring(groupId), {
                        flow = true,
                    })
                    local scopeLabel = isNotepad
                        and (group.noteScope == "account" and "[Account-Wide]" or "[Per-Character]") or ""
                    local scopeText
                    local columnIds, widths, horizontalAlignments, verticalAlignments, minHeights
                    if isNotepad then
                        scopeText = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                        scopeText:SetJustifyH("LEFT")
                        scopeText:SetText(scopeLabel)
                        columnIds = { "notepad-scope-" .. tostring(groupId),
                            "notepad-name-" .. tostring(groupId), "notepad-delete-" .. tostring(groupId) }
                        widths = { math.max(1, math.ceil(scopeText:GetStringWidth() or 1)), nil, 22 }
                        horizontalAlignments = { "LEFT", "LEFT", "CENTER" }
                        verticalAlignments = { "CENTER", "CENTER", "CENTER" }
                        minHeights = { 24, 24, 24 }
                    else
                        columnIds = { "group-name-" .. tostring(groupId), "group-delete-" .. tostring(groupId) }
                        widths = { nil, 22 }
                        horizontalAlignments = { "LEFT", "CENTER" }
                        verticalAlignments = { "CENTER", "CENTER" }
                        minHeights = { 24, 24 }
                    end
                    local entryColumns = layout:Columns(row, #columnIds, columnIds, {
                        widths = widths,
                        horizontalAlignments = horizontalAlignments,
                        verticalAlignments = verticalAlignments,
                        minHeights = minHeights,
                    })
                    local nameColumn = isNotepad and entryColumns[2] or entryColumns[1]
                    local deleteColumn = isNotepad and entryColumns[3] or entryColumns[2]
                    if scopeText then
                        layout:AddContent(entryColumns[1], scopeText, { role = "notes" })
                    end

                    local nameInput = controls.AddTextInputContent(nameColumn, "",
                        function() return self:GetGroupName(groupId) end,
                        function(value)
                            local current = HUDCraftDB.groups.byId[groupId]
                            if not current then return false end
                            local name = tostring(value or ""):gsub("^%s*(.-)%s*$", "%1")
                            current.name = name
                            self:RenameGroupFrame(groupId)
                            if self.groupManagementRefresh then self.groupManagementRefresh() end
                            if host.ScheduleMeasure then host.ScheduleMeasure() end
                            return true
                        end)
                    nameInput.label:Hide()
                    -- Preserve the helper's fixed field height and normal top
                    -- anchor; hiding the label needn't stretch into its slot.
                    nameInput.editBox:SetText(self:GetGroupName(groupId))
                    nameInput.editBox:HookScript("OnTextChanged", function(editBox, userInput)
                        if not userInput then return end
                        local current = HUDCraftDB.groups.byId[groupId]
                        if not current then return end
                        current.name = editBox:GetText()
                        self:RenameGroupFrame(groupId)
                        if self.groupManagementRefresh then self.groupManagementRefresh() end
                    end)
                    layout:AddContent(nameColumn, nameInput, { role = "text-input", fillWidth = true })

                    local headerClose = self.settingsWindow and self.settingsWindow.closeButton
                    local iconScale = 0.75
                    local iconOptions = {
                        hitWidth = ((headerClose and headerClose:GetWidth()) or 25) * iconScale,
                        hitHeight = nameInput:GetHeight(),
                        visualSize = (((headerClose and headerClose.visualFrame
                            and headerClose.visualFrame:GetWidth()) or 20) * iconScale),
                        glyphSize = (((headerClose and headerClose.icon
                            and headerClose.icon:GetWidth()) or 18) * iconScale),
                    }
                    local deleteButton = ui.WindowStyles:CreateIconButton(deleteColumn, "exit_icon", function()
                        local current = HUDCraftDB.groups.byId[groupId]
                        if current then StaticPopup_Show("HUDCRAFT_DELETE_GROUP", current.name, nil, groupId) end
                    end, nil, iconOptions)
                    layout:AddContent(deleteColumn, deleteButton, { role = "button" })
                    if isNotepad then
                        notepadRows[groupId] = row
                        nameInput.scopeLabel = scopeText
                        nameInput.scopeLabelColumn = entryColumns[1]
                        notepadInputs[groupId] = nameInput
                    else
                        groupRows[groupId] = row
                        groupInputs[groupId] = nameInput
                    end
                    return row
                end

                local emptyGroupsText = groupsSection:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                emptyGroupsText:SetJustifyH("LEFT")
                emptyGroupsText:SetText("No Groups have been added.")
                layout:AddContent(groupRowsContainer, emptyGroupsText, { role = "notes" })

                local createGroupRow = layout:Row(groupsSection,
                    "hudcraft-add-group-row", { flow = true })
                layout:AddContent(groupsSection, createGroupRow, { fillWidth = true })
                local createGroupColumn = layout:Columns(createGroupRow, 1,
                    { "hudcraft-add-group-column" }, { horizontalAlign = "CENTER" })[1]
                local createGroupButton = controls.AddActionButtonContent(createGroupColumn,
                    "Add Group", function()
                        local newId = self:CreateGroup()
                        if self.groupCreationRefresh then self.groupCreationRefresh() end
                        if self.groupManagementRefresh then self.groupManagementRefresh() end
                        local input = newId and groupInputs[newId]
                        if input and input.editBox then
                            input.editBox:SetFocus()
                            input.editBox:HighlightText()
                        end
                    end, { widthMode = "auto" })
                UseSquareActionButtonSurface(createGroupButton)
                layout:AddContent(createGroupColumn, createGroupButton, {
                    role = "button",
                    fillWidth = false,
                })

                local notepadButtonRow = layout:Row(notepadsSection,
                    "hudcraft-add-notepad-buttons", { flow = true })
                layout:AddContent(notepadsSection, notepadButtonRow, { fillWidth = true })
                local notepadButtonColumns = layout:Columns(notepadButtonRow, 2, {
                    "hudcraft-add-account-notepad-column",
                    "hudcraft-add-character-notepad-column",
                }, { horizontalAlign = "CENTER" })
                local function AddNotepadButton(parent, label, scope)
                    local button = controls.AddActionButtonContent(parent, label, function()
                        local newId = self:CreateNotepad(scope)
                        if self.groupCreationRefresh then self.groupCreationRefresh() end
                        if self.groupManagementRefresh then self.groupManagementRefresh() end
                        local input = newId and notepadInputs[newId]
                        if input and input.editBox then
                            input.editBox:SetFocus()
                            input.editBox:HighlightText()
                        end
                    end, { widthMode = "auto" })
                    UseSquareActionButtonSurface(button)
                    layout:AddContent(parent, button, { role = "button", fillWidth = false })
                    return button
                end
                AddNotepadButton(notepadButtonColumns[1],
                    "Add Account-Wide Notepad", "account")
                AddNotepadButton(notepadButtonColumns[2],
                    "Add Per-Character Notepad", "character")

                local function RefreshGroupCreation()
                    local order = HUDCraftDB.groups.order or {}
                    local present = {}
                    local groupCount = 0
                    for _, groupId in ipairs(order) do
                        local group = HUDCraftDB.groups.byId[groupId]
                        if group then
                            present[groupId] = true
                            if group.kind == "notepad" then
                                local notepadRow = notepadRows[groupId] or CreateGroupRow(groupId, group)
                                notepadRow:Show()
                                if notepadInputs[groupId] then
                                    notepadInputs[groupId].scopeLabel:SetText(group.noteScope == "account"
                                        and "[Account-Wide]" or "[Per-Character]")
                                    notepadInputs[groupId]:Refresh()
                                end
                            else
                                groupCount = groupCount + 1
                                local row = groupRows[groupId] or CreateGroupRow(groupId, group)
                                row:Show()
                                if groupInputs[groupId] then groupInputs[groupId]:Refresh() end
                            end
                        end
                    end
                    for groupId, row in pairs(groupRows) do
                        if not present[groupId] then row:Hide() end
                    end
                    for groupId, row in pairs(notepadRows) do
                        if not present[groupId] then row:Hide() end
                    end
                    emptyGroupsText:SetShown(groupCount == 0)

                    -- Adding/removing rows and toggling the empty-state note
                    -- changes both rounded section heights. Re-measure the
                    -- hosted page so the section borders and following section
                    -- track their updated content, as in ordered-list refreshes.
                    if host.ScheduleMeasure then host.ScheduleMeasure() end
                end
                self.groupCreationRefresh = RefreshGroupCreation
                RefreshGroupCreation()

                BindHostedPage(ui, host)
            elseif pageId == "groups" and subpageId == "group-management" then
                local layout = ui.SettingsLayout
                local controls = ui.SettingsControls
                local metrics = layout.Metrics
                -- The hosted body Section supplies the second shared padding unit.
                local sidebarContentGap = metrics.SECTION_PADDING
                local sidebarHost = CreateFrame("Frame", nil, content)
                sidebarHost:SetAllPoints(content)
                local scroll
                local host, flow = CreateHostedPage(ui, content, layout, "hudcraft-group-management")
                scroll = host.scroll
                local pageContent = host.content
                flow.layoutHorizontalAlign = "CENTER"
                local sidebarColumn = CreateFrame("Frame", nil, sidebarHost)
                sidebarColumn:SetPoint("TOPLEFT", sidebarHost, "TOPLEFT", 0, 0)
                sidebarColumn:SetPoint("BOTTOMLEFT", sidebarHost, "BOTTOMLEFT", 0, 0)
                local sidebarViewport = CreateFrame("ScrollFrame", nil, sidebarColumn)
                sidebarViewport:EnableMouseWheel(true)
                sidebarViewport:SetClipsChildren(true)
                sidebarViewport:SetPoint("TOPLEFT", sidebarColumn, "TOPLEFT", 0, 0)
                sidebarViewport:SetPoint("BOTTOMLEFT", sidebarColumn, "BOTTOMLEFT", 0, 0)
                sidebarViewport:SetWidth(15)
                local sidebarScrollContent = CreateFrame("Frame", nil, sidebarViewport)
                sidebarScrollContent:SetSize(15, 1)
                sidebarViewport:SetScrollChild(sidebarScrollContent)
                local sidebarScrollbar = controls.AttachScrollbar
                    and controls:AttachScrollbar(sidebarHost, sidebarViewport, "inherit", { variant = "slim" })
                local groupTabViewport = CreateFrame("ScrollFrame", nil, content)
                groupTabViewport:SetPoint("TOPLEFT", content, "TOPLEFT", 20, 0)
                groupTabViewport:SetPoint("TOPRIGHT", content, "TOPRIGHT", -20, 0)
                groupTabViewport:SetHeight(tonumber(ui.WindowStyles.GeometryDefaults.navigationItemHeight) or 28)
                groupTabViewport:EnableMouseWheel(true)
                groupTabViewport:SetClipsChildren(true)
                groupTabViewport:Hide()
                local groupTabSeparator = ui.NineSlice:CreateBorderEdge(
                    groupTabViewport, "bottom", {
                        treatment = "pixel2SquareBorder",
                        edgeThickness = 2,
                        layer = "BORDER",
                    })
                local function RefreshGroupTabSeparator(target)
                    target:SetVertexColor(unpack(
                        ui.WindowStyles:GetSubpageUnderlineColor(content)))
                end
                RefreshGroupTabSeparator(groupTabSeparator)
                ui.WindowStyles:RegisterVisual(groupTabSeparator, RefreshGroupTabSeparator)
                local groupTabContent = CreateFrame("Frame", nil, groupTabViewport)
                groupTabContent:SetSize(1, groupTabViewport:GetHeight())
                groupTabViewport:SetScrollChild(groupTabContent)
                local groupTabButtons, groupTabOffsets = {}, {}
                local function CreateGroupTabArrow(label, direction)
                    local button = CreateFrame("Button", nil, content)
                    button:SetSize(18, groupTabViewport:GetHeight())
                    local text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                    text:SetPoint("CENTER", button, "CENTER", 0, 0)
                    text:SetText(label)
                    ui.WindowStyles:RegisterVisual(text, function(target)
                        target:SetTextColor(unpack(ui.WindowStyles:GetTextColor("primary", content)))
                    end)
                    button:SetScript("OnClick", function()
                        local maximum = groupTabViewport:GetHorizontalScrollRange() or 0
                        local current = groupTabViewport:GetHorizontalScroll() or 0
                        groupTabViewport:SetHorizontalScroll(math.max(0, math.min(maximum,
                            current + direction * math.max(80, groupTabViewport:GetWidth() - 32))))
                    end)
                    button:Hide()
                    return button
                end
                local groupTabLeft = CreateGroupTabArrow("<", -1)
                local groupTabRight = CreateGroupTabArrow(">", 1)
                groupTabLeft:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
                groupTabRight:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, 0)
                local function RefreshGroupTabArrows()
                    local maximum = groupTabViewport:GetHorizontalScrollRange() or 0
                    local current = groupTabViewport:GetHorizontalScroll() or 0
                    groupTabLeft:SetShown(maximum > 1 and current > 0)
                    groupTabRight:SetShown(maximum > 1 and current < maximum)
                end
                groupTabViewport:SetScript("OnMouseWheel", function(_, delta)
                    local maximum = groupTabViewport:GetHorizontalScrollRange() or 0
                    local current = groupTabViewport:GetHorizontalScroll() or 0
                    groupTabViewport:SetHorizontalScroll(math.max(0, math.min(maximum,
                        current - delta * 60)))
                    RefreshGroupTabArrows()
                end)
                groupTabViewport:HookScript("OnHorizontalScroll", RefreshGroupTabArrows)
                local sidebarDivider = ui.WindowStyles:CreateFlatTexture(sidebarHost, "BORDER",
                    ui.WindowStyles:GetSubpageUnderlineColor(content))
                if sidebarDivider then
                    sidebarDivider:SetWidth(1)
                    sidebarDivider:SetPoint("TOPRIGHT", sidebarColumn, "TOPRIGHT", 0, 0)
                    sidebarDivider:SetPoint("BOTTOMRIGHT", sidebarColumn, "BOTTOMRIGHT", 0, 0)
                    ui.WindowStyles:RegisterVisual(sidebarDivider, function(target)
                        target:SetVertexColor(unpack(ui.WindowStyles:GetSubpageUnderlineColor(content)))
                    end)
                end
                local managementPanel = layout:Container(flow, "hudcraft-group-settings-panel")
                layout:AddContent(flow, managementPanel, { fillWidth = true, maxWidth = 1000 })

                local emptyGroupsText = layout:Note(managementPanel,
                    "Create a Group or Notepad on the Group Creation page to configure it.", {
                        justifyH = "LEFT",
                    })
                layout:AddContent(managementPanel, emptyGroupsText, { fillWidth = true, wrap = true })

                local entries, selectedGroupId = {}, nil
                local RefreshGroupManagement
                local SyncGroupTabs
                local navigation, notepadNavigation, groupsNavigationHeader, notepadNavigationHeader
                local navigationOrderSignature
                local navigationContentHeight = 0
                local function GetSidebarMaximumWidth()
                    local scrollbarGutter = controls.GetScrollbarGutterWidth
                        and controls:GetScrollbarGutterWidth("slim") or 12
                    local dividerClearance = 4
                    return math.max(15,
                        (window:GetWidth() or 1) * 0.30 - scrollbarGutter - dividerClearance)
                end

                local function ApplySidebarWidth()
                    local scrollbarGutter = controls.GetScrollbarGutterWidth
                        and controls:GetScrollbarGutterWidth("slim") or 12
                    local dividerClearance = 4
                    local maximumWidth = GetSidebarMaximumWidth()
                    if navigation then navigation:SetMaxWidth(maximumWidth) end
                    if notepadNavigation then notepadNavigation:SetMaxWidth(maximumWidth) end
                    local sharedWidth = navigation and (navigation:GetWidth() or 15) or 15
                    if notepadNavigation then
                        sharedWidth = math.max(sharedWidth, notepadNavigation:GetWidth() or 15)
                    end
                    if navigation then navigation:SetDisplayWidth(sharedWidth) end
                    if notepadNavigation then notepadNavigation:SetDisplayWidth(sharedWidth) end
                    local railWidth = navigation and (navigation:GetWidth() or 15) or 15
                    sidebarViewport:SetWidth(railWidth)
                    sidebarScrollContent:SetWidth(railWidth)
                    -- Flush scroll-child bounds before the lower Notepad rail is queried or painted.
                    sidebarViewport:UpdateScrollChildRect()
                    sidebarColumn:SetWidth(railWidth + scrollbarGutter)
                    if sidebarDivider then
                        sidebarDivider:ClearAllPoints()
                        sidebarDivider:SetPoint("TOPLEFT", sidebarViewport, "TOPRIGHT",
                            scrollbarGutter + dividerClearance, 0)
                        sidebarDivider:SetPoint("BOTTOMLEFT", sidebarColumn, "BOTTOMRIGHT",
                            dividerClearance, 0)
                    end
                    scroll:ClearAllPoints()
                    if self.settingsLayoutMode == "sidebar" then
                        scroll:SetPoint("TOPLEFT", groupTabViewport, "BOTTOMLEFT", 0, -sidebarContentGap)
                    else
                        scroll:SetPoint("TOPLEFT", sidebarColumn, "TOPRIGHT", sidebarContentGap, 0)
                    end
                    scroll:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT",
                        -(tonumber(controls.ScrollbarGutterWidth) or 12), 0)
                    if sidebarScrollbar and sidebarScrollbar.RefreshVisibility then
                        sidebarScrollbar:RefreshVisibility()
                    end
                    if self.settingsLayoutMode == "sidebar" then
                        groupTabContent:SetHeight(groupTabViewport:GetHeight())
                        groupTabViewport:UpdateScrollChildRect()
                        RefreshGroupTabArrows()
                    end
                end

                local function ApplyGroupLayoutMode(mode)
                    local useSidebar = mode == "sidebar"
                    sidebarHost:SetShown(not useSidebar)
                    groupTabViewport:SetShown(useSidebar)
                    if not useSidebar then
                        groupTabLeft:Hide()
                        groupTabRight:Hide()
                    end
                    ApplySidebarWidth()
                end
                content.SetLayoutMode = function(_, mode) ApplyGroupLayoutMode(mode) end

                local function ScrollSidebar(_, delta)
                    local current = sidebarViewport:GetVerticalScroll() or 0
                    local range = sidebarViewport:GetVerticalScrollRange() or 0
                    sidebarViewport:SetVerticalScroll(math.max(0, math.min(range, current - delta * 35)))
                    if sidebarScrollbar and sidebarScrollbar.Update then sidebarScrollbar:Update() end
                end
                sidebarViewport:SetScript("OnMouseWheel", ScrollSidebar)
                local function EnableSidebarWheel(region)
                    if not region or not region.EnableMouseWheel then return end
                    region:EnableMouseWheel(true)
                    region:SetScript("OnMouseWheel", ScrollSidebar)
                end
                local function ClearNavigationSelection(target)
                    if not target then return end
                    target.selectedIndex = nil
                    for _, button in ipairs(target.buttons or {}) do
                        button:SetSelected(false)
                    end
                end
                local moduleOptions, moduleById = {}, {}
                for _, module in ipairs(self.Modules or {}) do
                    moduleById[module.id] = module
                    moduleOptions[#moduleOptions + 1] = module
                end
                table.sort(moduleOptions, function(left, right)
                    return tostring(left.label or left.id) < tostring(right.label or right.id)
                end)

                local styleOptions = {}
                local styleNames = {}
                for name in pairs(ui.WindowStyles.Presets or {}) do
                    if not self:IsGroupStyleOverridePreset(name) then
                        styleNames[#styleNames + 1] = name
                    end
                end
                table.sort(styleNames)
                for _, name in ipairs(styleNames) do
                    styleOptions[#styleOptions + 1] = { name = name, value = name }
                end

                local function SelectGroup(groupId)
                    selectedGroupId = groupId
                    if RefreshGroupManagement then RefreshGroupManagement() end
                end

                local groupTabActiveSegment = CreateFrame("Frame", nil, groupTabContent)
                groupTabActiveSegment:Hide()
                local groupTabActiveEdge = ui.NineSlice:CreateBorderEdge(
                    groupTabActiveSegment, "bottom", {
                        treatment = "pixel2SquareBorder",
                        edgeThickness = 2,
                        layer = "BORDER",
                    })
                local function RefreshGroupTabActiveSegment()
                    local button = groupTabButtons[selectedGroupId]
                    local offset = groupTabOffsets[selectedGroupId]
                    if not button or not offset or not button.label then
                        groupTabActiveSegment:Hide()
                        return
                    end

                    -- Match the interaction accent used for emphasized settings text.
                    local width = button.GetLabelWidth and button:GetLabelWidth() or 0
                    local inset = tonumber(button._tbuLabelHorizontalInset) or 3
                    groupTabActiveSegment:ClearAllPoints()
                    groupTabActiveSegment:SetPoint("TOPLEFT", groupTabContent, "TOPLEFT",
                        offset.left + inset, 0)
                    groupTabActiveSegment:SetSize(math.max(1, width), groupTabViewport:GetHeight())
                    groupTabActiveEdge:SetVertexColor(unpack(
                        ui.WindowStyles:GetTextColor("textInteractionAccentColor", button.label)))
                    groupTabActiveSegment:Show()
                end
                ui.WindowStyles:RegisterVisual(groupTabActiveSegment, RefreshGroupTabActiveSegment)

                local function LayoutGroupTabs(groupIds, notepadIds)
                    local tabHeight = groupTabViewport:GetHeight()
                    local firstGroupId = groupIds[1]
                    local firstTabId = firstGroupId or notepadIds[1]
                    local sampleButton = firstTabId and groupTabButtons[firstTabId]
                    local labelInset = sampleButton
                        and tonumber(sampleButton._tbuLabelHorizontalInset) or 3
                    -- NavigationControls labels have equal side insets. Subtract
                    -- those from the target text gap so labels stay about 15px apart.
                    local gap = math.max(0,
                        ScreenPixelsToUIUnits(15, groupTabViewport) - labelInset * 2)
                    local x = 0
                    local function PlaceTab(groupId)
                        local button = groupTabButtons[groupId]
                        if not button then return end
                        local width = math.max(1, button:GetContentWidth())
                        button:SetSize(width, tabHeight)
                        button:ClearAllPoints()
                        button:SetPoint("TOPLEFT", groupTabContent, "TOPLEFT", x, 0)
                        groupTabOffsets[groupId] = { left = x, width = width }
                        x = x + width + gap
                    end
                    for _, groupId in ipairs(groupIds) do PlaceTab(groupId) end
                    for _, groupId in ipairs(notepadIds) do PlaceTab(groupId) end
                    if x > 0 then x = x - gap end
                    groupTabContent:SetSize(math.max(1, x), tabHeight)
                    groupTabViewport:UpdateScrollChildRect()
                end

                SyncGroupTabs = function(groupIds, notepadIds, rebuild)
                    if rebuild then
                        for _, button in pairs(groupTabButtons) do button:Hide() end
                        groupTabButtons, groupTabOffsets = {}, {}
                        local tabHeight = groupTabViewport:GetHeight()
                        local function AddGroupTab(groupId)
                            local button = ui.NavigationControls:AddSubpageNavigationButton(
                                groupTabContent, self:GetGroupName(groupId), {
                                    width = 1,
                                    height = tabHeight,
                                    showIndicator = false,
                                    onClick = function() SelectGroup(groupId) end,
                                })
                            local fontPath, _, fontFlags = button.label:GetFont()
                            if fontPath then
                                button.label:SetFont(fontPath, SETTINGS_SIDEBAR_PAGE_FONT_SIZE,
                                    fontFlags or "")
                            end
                            groupTabButtons[groupId] = button
                        end
                        for _, groupId in ipairs(groupIds) do AddGroupTab(groupId) end
                        for _, groupId in ipairs(notepadIds) do AddGroupTab(groupId) end
                        groupTabViewport:SetHorizontalScroll(0)
                    else
                        for _, groupId in ipairs(groupIds) do
                            local button = groupTabButtons[groupId]
                            if button then button:SetLabel(self:GetGroupName(groupId)) end
                        end
                        for _, groupId in ipairs(notepadIds) do
                            local button = groupTabButtons[groupId]
                            if button then button:SetLabel(self:GetGroupName(groupId)) end
                        end
                    end

                    LayoutGroupTabs(groupIds, notepadIds)

                    for groupId, button in pairs(groupTabButtons) do
                        button:SetSelected(groupId == selectedGroupId)
                    end
                    RefreshGroupTabActiveSegment()
                    local target = groupTabOffsets[selectedGroupId]
                    if target then
                        local current = groupTabViewport:GetHorizontalScroll() or 0
                        local viewportWidth = groupTabViewport:GetWidth() or 1
                        if target.width >= viewportWidth then
                            groupTabViewport:SetHorizontalScroll(target.left)
                        elseif target.left < current then
                            groupTabViewport:SetHorizontalScroll(target.left)
                        elseif target.left + target.width > current + viewportWidth then
                            groupTabViewport:SetHorizontalScroll(target.left + target.width - viewportWidth)
                        end
                    end
                    RefreshGroupTabArrows()
                end

                self.SelectGroupManagementGroup = function(_, groupId)
                    if not HUDCraftDB.groups.byId[groupId] then return false end
                    SelectGroup(groupId)
                    return true
                end

                local function CreateMultiDropdownOptions(groupId, updateOrderList)
                    local options = {}
                    for _, module in ipairs(moduleOptions) do
                        local moduleId = module.id
                        options[#options + 1] = {
                            name = module.label or moduleId,
                            getter = function()
                                local group = HUDCraftDB.groups.byId[groupId]
                                return group and group.selectedModules[moduleId] == true or false
                            end,
                            setter = function(enabled)
                                local group = HUDCraftDB.groups.byId[groupId]
                                if not group then return end
                                group.selectedModules[moduleId] = enabled and true or nil
                                local order, seen = {}, {}
                                for _, orderedId in ipairs(group.moduleOrder or {}) do
                                    if orderedId ~= moduleId and group.selectedModules[orderedId] == true
                                        and moduleById[orderedId] and not seen[orderedId] then
                                        order[#order + 1] = orderedId
                                        seen[orderedId] = true
                                    end
                                end
                                if enabled and not seen[moduleId] then
                                    order[#order + 1] = moduleId
                                    seen[moduleId] = true
                                end
                                for _, availableModule in ipairs(moduleOptions) do
                                    if group.selectedModules[availableModule.id] == true
                                        and not seen[availableModule.id] then
                                        order[#order + 1] = availableModule.id
                                        seen[availableModule.id] = true
                                    end
                                end
                                group.moduleOrder = order
                                self:RefreshGroup(groupId)
                                if updateOrderList then updateOrderList(order) end
                                if host.ScheduleMeasure then host.ScheduleMeasure() end
                            end,
                        }
                    end
                    return options
                end

                local function CreateGroupManagementPage(groupId, groupPage, group)
                    local settingsSection = CreateRoundedSettingsSection(ui, layout, groupPage,
                        "hudcraft-group-settings-general-" .. tostring(groupId))
                    layout:AreaHeader(settingsSection,
                        group.kind == "notepad" and "Notepad Settings" or "Group Settings")

                    local visibility = controls.AddCheckbox(settingsSection,
                        group.kind == "notepad" and "Show Notepad for This Character"
                            or "Show Group for This Character",
                        function() return HUDCraftCharDB.groupsEnabled[groupId] ~= false end,
                        function(enabled)
                            HUDCraftCharDB.groupsEnabled[groupId] = enabled and true or false
                            local window = self.groupFrames and self.groupFrames[groupId]
                            if window then window:SetShown(enabled) end
                        end)
                    layout:AddContent(settingsSection, visibility, { role = "control", fillWidth = true })

                    if group.kind ~= "notepad" then
                    layout:AreaHeader(settingsSection, "Layout")
                    local orientationOptions = {
                        { name = "Horizontal", value = "row" },
                        { name = "Vertical", value = "column" },
                    }
                    local detailsPositionPicker
                    local orientationPicker = controls.AddDropdownContent(settingsSection,
                        "Group orientation", orientationOptions,
                        function()
                            return self:GetGroupDirection(groupId)
                        end,
                        function(value)
                            if value ~= "row" and value ~= "column" then return end
                            local current = HUDCraftDB.groups.byId[groupId]
                            if not current then return end
                            current.orientation = value
                            self:RefreshGroup(groupId)
                            if detailsPositionPicker and current.detailsPosition == nil then
                                detailsPositionPicker:RefreshDisplay()
                            end
                        end)
                    layout:AddContent(settingsSection, orientationPicker,
                        { role = "control", fillWidth = true })

                    layout:AreaHeader(settingsSection, "Details Panel")
                    local detailsEnabled = controls.AddCheckbox(settingsSection,
                        "Show Details panel",
                        function()
                            local current = HUDCraftDB.groups.byId[groupId]
                            return not current or current.detailsEnabled ~= false
                        end,
                        function(enabled)
                            local current = HUDCraftDB.groups.byId[groupId]
                            if not current then return end
                            current.detailsEnabled = enabled == true
                            if not enabled then
                                local details = self.groupDetails and self.groupDetails[groupId]
                                if details then
                                    if details.hideTimer then details.hideTimer:Hide() end
                                    details:Hide()
                                    details.detailSource = nil
                                    details.detailModule = nil
                                end
                            end
                            self:RefreshGroup(groupId)
                        end)
                    layout:AddContent(settingsSection, detailsEnabled,
                        { role = "control", fillWidth = true })
                    local detailsPositionOptions = {
                        { name = "Below", value = "bottom" },
                        { name = "Right", value = "right" },
                        { name = "Above", value = "top" },
                        { name = "Left", value = "left" },
                    }
                    detailsPositionPicker = controls.AddDropdownContent(settingsSection,
                        "Details panel position", detailsPositionOptions,
                        function()
                            return self:GetGroupDetailsPosition(groupId)
                        end,
                        function(value)
                            if value ~= "bottom" and value ~= "right"
                                and value ~= "top" and value ~= "left" then return end
                            local current = HUDCraftDB.groups.byId[groupId]
                            if not current then return end
                            current.detailsPosition = value
                            local details = self.groupDetails and self.groupDetails[groupId]
                            if details and details:IsShown() and details.detailModule then
                                self:ShowGroupModuleDetails(groupId, details.detailModule, details.detailSource)
                            end
                        end)
                    layout:AddContent(settingsSection, detailsPositionPicker,
                        { role = "control", fillWidth = true })
                    end

                    local styleControlSection = CreateRoundedSettingsSection(ui, layout, groupPage,
                        "hudcraft-group-settings-style-controls-" .. tostring(groupId))
                    layout:AreaHeader(styleControlSection, "Style")
                    local styleChoices = {
                        { name = "Global style", value = "global" },
                        { name = "Custom style", value = "custom" },
                    }
                    local stylePicker
                    local styleMode = controls.AddRadioSelectorContent(styleControlSection,
                        "", styleChoices,
                        function()
                            local current = HUDCraftDB.groups.byId[groupId]
                            return current and current.useGlobalStyle ~= false and "global" or "custom"
                        end,
                        function(value)
                            local current = HUDCraftDB.groups.byId[groupId]
                            if not current then return end
                            current.useGlobalStyle = value == "global"
                            if value == "custom" and not ui.WindowStyles.Presets[current.customStyle] then
                                current.customStyle = HUDCraftDB.styles.groups
                            end
                            if stylePicker then stylePicker:SetShown(value == "custom") end
                            self:ApplyGroupAppearance(groupId)
                            if host.ScheduleMeasure then host.ScheduleMeasure() end
                        end)
                    layout:AddContent(styleControlSection, styleMode, { role = "control", fillWidth = true })

                    stylePicker = controls.AddDropdownContent(styleControlSection, "Style", styleOptions,
                        function()
                            local current = HUDCraftDB.groups.byId[groupId]
                            local value = current and current.customStyle
                            return ui.WindowStyles.Presets[value] and value or HUDCraftDB.styles.groups
                        end,
                        function(value)
                            local current = HUDCraftDB.groups.byId[groupId]
                            if not current or not ui.WindowStyles.Presets[value] then return end
                            current.customStyle = value
                            self:ApplyGroupAppearance(groupId)
                        end)
                    stylePicker:SetShown(group.useGlobalStyle == false)
                    layout:AddContent(styleControlSection, stylePicker, { role = "control", fillWidth = true })

                    if group.kind == "notepad" then
                        local textSizeValues = { 10, 12, 14, 16, 18, 20 }
                        local function FormatNotepadTextSize(value)
                            return tostring(value) .. " pt"
                        end
                        local textSizeSlider = controls.AddSteppedSlider(styleControlSection,
                            "Text size", textSizeValues, 0, 0,
                            function()
                                local current = HUDCraftDB.groups.byId[groupId]
                                return current and tonumber(current.notepadTextSize) or 12
                            end,
                            function(value)
                                local current = HUDCraftDB.groups.byId[groupId]
                                local window = self.groupFrames and self.groupFrames[groupId]
                                if not current or not window or not window.SetNotepadTextSize then return end
                                value = tonumber(value)
                                if not value or value < 10 or value > 20 or value % 2 ~= 0 then return end
                                current.notepadTextSize = value
                                window:SetNotepadTextSize(value)
                            end,
                            FormatNotepadTextSize)
                        layout:AddContent(styleControlSection, textSizeSlider,
                            { role = "slider", fillWidth = true })
                    end

                    layout:AreaHeader(styleControlSection, "Control Panel")
                    local controlPanelOptions = {
                        { name = "No control panel", value = "never" },
                        { name = "Show control panel on hover", value = "hover" },
                        { name = "Always show control panel", value = "always" },
                    }
                    local controlPanelPicker = controls.AddDropdownContent(styleControlSection,
                        "Control panel", controlPanelOptions,
                        function()
                            local current = HUDCraftDB.groups.byId[groupId]
                            local value = current and current.controlPanelVisibility
                            if value == "never" or value == "hover" or value == "always" then return value end
                            return "always"
                        end,
                        function(value)
                            if value ~= "never" and value ~= "hover" and value ~= "always" then return end
                            local current = HUDCraftDB.groups.byId[groupId]
                            if not current then return end
                            current.controlPanelVisibility = value
                            local window = self.groupFrames and self.groupFrames[groupId]
                            if window then window:SetFrameHeaderVisibility(value) end
                        end)
                    layout:AddContent(styleControlSection, controlPanelPicker, { role = "control", fillWidth = true })

                    local controlPanelPositionOptions = {
                        { name = "Above", value = "top" },
                        { name = "Below", value = "bottom" },
                        { name = "Left", value = "left" },
                        { name = "Right", value = "right" },
                    }
                    local controlPanelPositionPicker = controls.AddDropdownContent(styleControlSection,
                        "Control Panel Location", controlPanelPositionOptions,
                        function()
                            local current = HUDCraftDB.groups.byId[groupId]
                            local position = current and current.controlPanelPosition
                            if position == "top" or position == "bottom"
                                or position == "left" or position == "right" then
                                return position
                            end
                            local fallback = HUDCraftDB.general.groupHeaderPosition
                            if fallback == "top" or fallback == "bottom"
                                or fallback == "left" or fallback == "right" then
                                return fallback
                            end
                            return "top"
                        end,
                        function(value)
                            if value ~= "top" and value ~= "bottom"
                                and value ~= "left" and value ~= "right" then return end
                            local current = HUDCraftDB.groups.byId[groupId]
                            if not current then return end
                            current.controlPanelPosition = value
                            local window = self.groupFrames and self.groupFrames[groupId]
                            if window then
                                local anchors = { top = "right", left = "top", bottom = "left", right = "top" }
                                window:SetFrameHeaderPosition(value, anchors[value])
                            end
                        end)
                    layout:AddContent(styleControlSection, controlPanelPositionPicker,
                        { role = "control", fillWidth = true })

                    if group.kind ~= "notepad" then
                    local modulesSection = CreateRoundedSettingsSection(ui, layout, groupPage,
                        "hudcraft-group-settings-modules-" .. tostring(groupId))
                    layout:AreaHeader(modulesSection, "Modules")
                    local row = layout:Row(modulesSection,
                        "hudcraft-group-module-row-" .. tostring(groupId), { flow = true })
                    layout:AddContent(modulesSection, row, { fillWidth = true })
                    local columns = layout:Columns(row, 2, {
                        "hudcraft-group-module-list-" .. tostring(groupId),
                        "hudcraft-group-module-order-" .. tostring(groupId),
                    })

                    local orderControl
                    local modulePicker = controls.AddMultiDropdownContent(columns[1],
                        "Module List", CreateMultiDropdownOptions(groupId, function(order)
                            if orderControl then orderControl:SetValues(order) end
                        end), 206, { emptyText = "None" })
                    layout:AddContent(columns[1], modulePicker, { role = "control", fillWidth = true })

                    local orderedIds = {}
                    local seen = {}
                    for _, moduleId in ipairs(group.moduleOrder or {}) do
                        if group.selectedModules[moduleId] == true and moduleById[moduleId] and not seen[moduleId] then
                            orderedIds[#orderedIds + 1] = moduleId
                            seen[moduleId] = true
                        end
                    end
                    for _, module in ipairs(moduleOptions) do
                        if group.selectedModules[module.id] == true and not seen[module.id] then
                            orderedIds[#orderedIds + 1] = module.id
                            seen[module.id] = true
                        end
                    end
                    orderControl = controls.AddDraggableOrderedListContent(columns[2],
                        "Module Order", orderedIds,
                        function(moduleId)
                            local module = moduleById[moduleId]
                            return module and (module.label or moduleId) or tostring(moduleId)
                        end,
                        function(values)
                            local current = HUDCraftDB.groups.byId[groupId]
                            if not current then return end
                            local order, ordered = {}, {}
                            for _, moduleId in ipairs(values or {}) do
                                if moduleById[moduleId] and current.selectedModules[moduleId] == true
                                    and not ordered[moduleId] then
                                    order[#order + 1] = moduleId
                                    ordered[moduleId] = true
                                end
                            end
                            for _, module in ipairs(moduleOptions) do
                                if current.selectedModules[module.id] == true and not ordered[module.id] then
                                    order[#order + 1] = module.id
                                    ordered[module.id] = true
                                end
                            end
                            current.moduleOrder = order
                            self:RefreshGroup(groupId)
                            if host.ScheduleMeasure then host.ScheduleMeasure() end
                        end, {
                            showHeader = false,
                            topInset = modulePicker.ControlTopInset,
                        })
                    layout:AddContent(columns[2], orderControl, { role = "control", fillWidth = true })
                    end

                    return { stylePicker = stylePicker }
                end

                local function CreateGroupManagementEntry(groupId, group)
                    local groupPage = layout:Container(managementPanel,
                        "hudcraft-group-settings-" .. tostring(groupId))
                    layout:AddContent(managementPanel, groupPage, { fillWidth = true })
                    local controlsForGroup = CreateGroupManagementPage(groupId, groupPage, group)
                    groupPage:Hide()
                    entries[groupId] = {
                        page = groupPage,
                        stylePicker = controlsForGroup.stylePicker,
                    }
                    return entries[groupId]
                end

                local function SyncGroupNavigation(groupIds, notepadIds)
                    local signatureParts = {}
                    for _, groupId in ipairs(groupIds) do
                        signatureParts[#signatureParts + 1] = tostring(groupId) .. "=" .. self:GetGroupName(groupId)
                    end
                    signatureParts[#signatureParts + 1] = "\002"
                    for _, groupId in ipairs(notepadIds) do
                        signatureParts[#signatureParts + 1] = tostring(groupId) .. "=" .. self:GetGroupName(groupId)
                    end
                    local signature = table.concat(signatureParts, "\001")
                    if not navigation or signature ~= navigationOrderSignature then
                        if navigation then
                            navigation:Hide()
                            if navigation.host then navigation.host:Hide() end
                        end
                        if groupsNavigationHeader then
                            groupsNavigationHeader:Hide()
                            if groupsNavigationHeader.underline then groupsNavigationHeader.underline:Hide() end
                        end
                        if notepadNavigation then
                            notepadNavigation:Hide()
                            if notepadNavigation.host then notepadNavigation.host:Hide() end
                        end
                        if notepadNavigationHeader then
                            notepadNavigationHeader:Hide()
                            if notepadNavigationHeader.underline then
                                notepadNavigationHeader.underline:Hide()
                            end
                        end

                        local metrics = layout.Metrics
                        local sectionPadding = tonumber(metrics.SECTION_PADDING) or 5
                        local contentGap = tonumber(metrics.CONTENT_GAP) or 2
                        local sectionGap = tonumber(metrics.SECTION_GAP) or contentGap
                        local navigationHeight = tonumber(ui.WindowStyles.GeometryDefaults.navigationItemHeight) or 28
                        local groupHeaderHeight = #groupIds > 0
                            and (sectionPadding + SIDEBAR_SECTION_TITLE_FONT_SIZE + 4) or 0
                        local groupNavHeight = #groupIds > 0
                            and (sectionPadding * 2 + #groupIds * navigationHeight
                                + math.max(0, #groupIds - 1) * contentGap) or 0
                        if #groupIds > 0 then
                            local header = sidebarScrollContent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                            local fontPath, _, fontFlags = header:GetFont()
                            if fontPath then
                                header:SetFont(fontPath, SIDEBAR_SECTION_TITLE_FONT_SIZE, fontFlags or "")
                            end
                            header:SetJustifyH("LEFT")
                            header:SetText("Groups")
                            header:SetPoint("TOPLEFT", sidebarScrollContent, "TOPLEFT",
                                sectionPadding, -sectionPadding)
                            EnableSidebarWheel(header)
                            local function RepaintGroupsNavigationHeader(target)
                                local color = ui.WindowStyles:GetTextColor("textInteractionAccentColor", content)
                                if color then target:SetTextColor(unpack(color)) end
                            end
                            ui.WindowStyles:RegisterVisual(header, RepaintGroupsNavigationHeader)
                            RepaintGroupsNavigationHeader(header)
                            local underline = ui.WindowStyles:CreateFlatTexture(sidebarScrollContent, "BORDER",
                                ui.WindowStyles:GetTextColor("textNeutralAccentColor", content))
                            if underline then
                                underline:SetHeight(2)
                                underline:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
                                underline:SetWidth(math.max(1, header:GetStringWidth() or 1))
                                ui.WindowStyles:RegisterVisual(underline, function(target)
                                    target:SetVertexColor(unpack(ui.WindowStyles:GetTextColor(
                                        "textNeutralAccentColor", content)))
                                end)
                            end
                            header.underline = underline
                            groupsNavigationHeader = header
                        else
                            groupsNavigationHeader = nil
                        end
                        local groupNavHost = CreateFrame("Frame", nil, sidebarScrollContent)
                        groupNavHost:SetPoint("TOPLEFT", sidebarScrollContent, "TOPLEFT", 0,
                            -(groupHeaderHeight + (groupHeaderHeight > 0 and contentGap or 0)))
                        groupNavHost:SetPoint("TOPRIGHT", sidebarScrollContent, "TOPRIGHT", 0,
                            -(groupHeaderHeight + (groupHeaderHeight > 0 and contentGap or 0)))
                        groupNavHost:SetHeight(math.max(1, groupNavHeight))
                        local items = {}
                        for _, groupId in ipairs(groupIds) do
                            items[#items + 1] = {
                                label = self:GetGroupName(groupId),
                                groupId = groupId,
                            }
                        end
                        navigation = ui.NavigationControls:CreateVerticalSubpageNavigation(
                            groupNavHost, items, {
                                maxWidth = GetSidebarMaximumWidth(),
                                onSelect = function(_, item)
                                    if item then SelectGroup(item.groupId) end
                                end,
                            })
                        navigation.host = groupNavHost
                        navigation.separator:Hide()
                        EnableSidebarWheel(navigation)
                        for _, button in ipairs(navigation.buttons or {}) do
                            EnableSidebarWheel(button)
                        end
                        navigationContentHeight = groupHeaderHeight + groupNavHeight

                        if #notepadIds > 0 then
                            local header = sidebarScrollContent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                            local fontPath, _, fontFlags = header:GetFont()
                            if fontPath then
                                header:SetFont(fontPath, SIDEBAR_SECTION_TITLE_FONT_SIZE, fontFlags or "")
                            end
                            header:SetJustifyH("LEFT")
                            header:SetText("Notepads")
                            header:SetPoint("TOPLEFT", sidebarScrollContent, "TOPLEFT",
                                sectionPadding, -(groupHeaderHeight + groupNavHeight + sectionGap))
                            EnableSidebarWheel(header)
                            local function RepaintNotepadNavigationHeader(target)
                                local color = ui.WindowStyles:GetTextColor("textInteractionAccentColor", content)
                                if color then target:SetTextColor(unpack(color)) end
                            end
                            ui.WindowStyles:RegisterVisual(header, RepaintNotepadNavigationHeader)
                            RepaintNotepadNavigationHeader(header)
                            local underline = ui.WindowStyles:CreateFlatTexture(sidebarScrollContent, "BORDER",
                                ui.WindowStyles:GetTextColor("textNeutralAccentColor", content))
                            if underline then
                                underline:SetHeight(2)
                                underline:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
                                underline:SetWidth(math.max(1, header:GetStringWidth() or 1))
                                ui.WindowStyles:RegisterVisual(underline, function(target)
                                    target:SetVertexColor(unpack(ui.WindowStyles:GetTextColor(
                                        "textNeutralAccentColor", content)))
                                end)
                            end
                            header.underline = underline
                            notepadNavigationHeader = header

                            local noteHeaderHeight = math.max(header:GetStringHeight() or
                                SIDEBAR_SECTION_TITLE_FONT_SIZE, SIDEBAR_SECTION_TITLE_FONT_SIZE) + 4
                            local notepadNavigationHeight = sectionPadding * 2
                                + #notepadIds * navigationHeight
                                + math.max(0, #notepadIds - 1) * contentGap
                            local noteHost = CreateFrame("Frame", nil, sidebarScrollContent)
                            noteHost:SetPoint("TOPLEFT", sidebarScrollContent, "TOPLEFT", 0,
                                -(groupHeaderHeight + groupNavHeight + sectionGap + noteHeaderHeight + contentGap))
                            noteHost:SetPoint("TOPRIGHT", sidebarScrollContent, "TOPRIGHT", 0,
                                -(groupHeaderHeight + groupNavHeight + sectionGap + noteHeaderHeight + contentGap))
                            noteHost:SetHeight(math.max(1, notepadNavigationHeight))
                            local noteItems = {}
                            for _, groupId in ipairs(notepadIds) do
                                noteItems[#noteItems + 1] = {
                                    label = self:GetGroupName(groupId),
                                    groupId = groupId,
                                }
                            end
                            notepadNavigation = ui.NavigationControls:CreateVerticalSubpageNavigation(
                                noteHost, noteItems, {
                                    maxWidth = GetSidebarMaximumWidth(),
                                    onSelect = function(_, item)
                                        if item then SelectGroup(item.groupId) end
                                    end,
                                })
                            notepadNavigation.host = noteHost
                            notepadNavigation.separator:Hide()
                            EnableSidebarWheel(notepadNavigation)
                            for _, button in ipairs(notepadNavigation.buttons or {}) do
                                EnableSidebarWheel(button)
                            end
                            navigationContentHeight = groupHeaderHeight + groupNavHeight + sectionGap
                                + noteHeaderHeight + contentGap + notepadNavigationHeight
                        else
                            notepadNavigation = nil
                            notepadNavigationHeader = nil
                        end

                        sidebarScrollContent:SetHeight(math.max(1, navigationContentHeight))
                        -- The Notepad rail sits below the top Group rail, so its bounds depend on this update.
                        sidebarViewport:UpdateScrollChildRect()
                        local scrollRange = sidebarViewport:GetVerticalScrollRange() or 0
                        sidebarViewport:SetVerticalScroll(math.min(
                            sidebarViewport:GetVerticalScroll() or 0, scrollRange))
                        if sidebarScrollbar and sidebarScrollbar.RefreshVisibility then
                            sidebarScrollbar:RefreshVisibility()
                        end
                        ApplySidebarWidth()
                        if sidebarDivider then sidebarDivider:SetShown(#groupIds > 0 or #notepadIds > 0) end
                        SyncGroupTabs(groupIds, notepadIds, true)
                        navigationOrderSignature = signature
                    else
                        for index, groupId in ipairs(groupIds) do
                            navigation:SetLabel(index, self:GetGroupName(groupId))
                        end
                        for index, groupId in ipairs(notepadIds) do
                            notepadNavigation:SetLabel(index, self:GetGroupName(groupId))
                        end
                        ApplySidebarWidth()
                        SyncGroupTabs(groupIds, notepadIds, false)
                    end

                    local selectedIndex
                    for index, groupId in ipairs(groupIds) do
                        if groupId == selectedGroupId then selectedIndex = index break end
                    end
                    local selectedNotepadIndex
                    for index, groupId in ipairs(notepadIds) do
                        if groupId == selectedGroupId then selectedNotepadIndex = index break end
                    end
                    if selectedNotepadIndex and notepadNavigation then
                        ClearNavigationSelection(navigation)
                        notepadNavigation:SetSelected(selectedNotepadIndex)
                    elseif selectedIndex then
                        navigation:SetSelected(selectedIndex)
                        ClearNavigationSelection(notepadNavigation)
                    else
                        ClearNavigationSelection(navigation)
                        ClearNavigationSelection(notepadNavigation)
                    end
                    SyncGroupTabs(groupIds, notepadIds, false)
                end

                RefreshGroupManagement = function()
                    local order = HUDCraftDB.groups.order or {}
                    local present, validOrder, validNotepads = {}, {}, {}
                    for _, groupId in ipairs(order) do
                        local group = HUDCraftDB.groups.byId[groupId]
                        if group then
                            present[groupId] = true
                            if group.kind == "notepad" then
                                validNotepads[#validNotepads + 1] = groupId
                            else
                                validOrder[#validOrder + 1] = groupId
                            end
                            entries[groupId] = entries[groupId] or CreateGroupManagementEntry(groupId, group)
                        end
                    end
                    if not selectedGroupId or not present[selectedGroupId] then
                        selectedGroupId = validOrder[1] or validNotepads[1]
                    end
                    SyncGroupNavigation(validOrder, validNotepads)
                    for groupId, entry in pairs(entries) do
                        if not present[groupId] then
                            entry.page:Hide()
                        end
                    end
                    for groupId, entry in pairs(entries) do
                        local selected = groupId == selectedGroupId and present[groupId] == true
                        entry.page:SetShown(selected)
                    end
                    emptyGroupsText:SetShown(#validOrder == 0)
                    if host.ScheduleMeasure then host.ScheduleMeasure() end
                end
                self.groupManagementRefresh = RefreshGroupManagement
                content:HookScript("OnShow", RefreshGroupManagement)

                RefreshGroupManagement()
                ApplyGroupLayoutMode(self.settingsLayoutMode)
                BindHostedPage(ui, host)
            elseif pageId == "groups" and subpageId == "module-settings" then
                content:HookScript("OnShow", function()
                if content.moduleSettingsBuilt then return end
                local layout = ui.SettingsLayout
                local controls = ui.SettingsControls
                local metrics = layout.Metrics
                -- The hosted body Section supplies the second shared padding unit.
                local sidebarContentGap = metrics.SECTION_PADDING
                local sidebarHost = CreateFrame("Frame", nil, content)
                sidebarHost:SetAllPoints(content)
                local modulePages = {}
                local moduleNavigation
                local moduleTabRows = {}
                local moduleTabButtons = {}
                local function CreateModuleSettingsSection(parent, id)
                    return CreateRoundedSettingsSection(ui, layout, parent, id)
                end

                local function ShowModuleSettings(index)
                    for pageIndex, pageFrame in ipairs(modulePages) do
                        pageFrame:SetShown(pageIndex == index)
                    end
                    for pageIndex, button in ipairs(moduleTabButtons) do
                        button:SetSelected(pageIndex == index)
                    end
                end

                local moduleNavigationItems = {
                    { id = "weaponSkills", label = "Weapon Skills" },
                    { id = "professions", label = "Professions" },
                    { id = "reputation", label = "Reputation" },
                    { id = "gold", label = "Gold" },
                    { id = "durability", label = "Durability" },
                    {
                        id = "notepads",
                        label = "Notepads",
                        buildPage = function(flow)
                            local section = CreateModuleSettingsSection(
                                flow, "hudcraft-notepad-help")
                            layout:AreaHeader(section, "Notepads")
                            local paragraphs = {
                                {
                                    label = "Standalone Windows:",
                                    description = "Notepads are standalone, resizable windows. They are managed separately from Groups and cannot be added as modules to a Group.",
                                },
                                {
                                    label = "Text Scope:",
                                    description = "Each Notepad's text scope is chosen when it is created. Account-Wide Notepads share the same text across your characters on this WoW account. Per-Character Notepads keep separate text for each character.",
                                },
                                {
                                    label = "Visibility and Position:",
                                    description = "Both types follow the usual per-character visibility and position settings. A new Notepad is enabled on the character that creates it; enable it manually on other characters in Group Management.",
                                },
                                {
                                    label = "Editing:",
                                    description = "Unlock a Notepad to edit, move, or resize it. Its text saves as you type. Lock it when you want to prevent accidental edits or movement.",
                                },
                            }
                            local function ColorText(role, text, frame)
                                local color = ui.WindowStyles:GetTextColor(role, frame)
                                local red = math.floor(math.max(0, math.min(1, color[1] or 1)) * 255 + 0.5)
                                local green = math.floor(math.max(0, math.min(1, color[2] or 1)) * 255 + 0.5)
                                local blue = math.floor(math.max(0, math.min(1, color[3] or 1)) * 255 + 0.5)
                                return string.format("|cff%02X%02X%02X%s|r", red, green, blue, text or "")
                            end
                            local function AddLabeledParagraph(parent, labelText, noteText,
                                labelColorRole, noteColorRole, gapBefore)
                                local paragraph = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
                                paragraph:SetJustifyH("LEFT")
                                paragraph:SetJustifyV("TOP")
                                paragraph:SetWordWrap(true)
                                if paragraph.SetNonSpaceWrap then paragraph:SetNonSpaceWrap(true) end
                                local function RefreshParagraphColors()
                                    paragraph:SetText(ColorText(labelColorRole, labelText, paragraph) .. " "
                                        .. ColorText(noteColorRole, noteText, paragraph))
                                end
                                ui.WindowStyles:RegisterVisual(paragraph, RefreshParagraphColors)
                                RefreshParagraphColors()
                                layout:AddContent(parent, paragraph, {
                                    role = "content",
                                    fillWidth = true,
                                    wrap = true,
                                    gapBefore = gapBefore,
                                })
                            end
                            for index, paragraph in ipairs(paragraphs) do
                                AddLabeledParagraph(section, paragraph.label, paragraph.description,
                                    "primary", "notes",
                                    index == 1 and layout.Metrics.CONTENT_GAP
                                        or layout.Metrics.SECTION_BODY_GAP)
                            end
                        end,
                    },
                }
                moduleNavigation = ui.NavigationControls:CreateVerticalSubpageNavigation(
                    sidebarHost, moduleNavigationItems, {
                        onSelect = function(index) ShowModuleSettings(index) end,
                    })

                for rowIndex = 1, 2 do
                    local row = CreateFrame("Frame", nil, content)
                    row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -((rowIndex - 1) * (subpageHeight + 2)))
                    row:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -((rowIndex - 1) * (subpageHeight + 2)))
                    row:SetHeight(subpageHeight)
                    row:Hide()
                    moduleTabRows[rowIndex] = row
                end
                for index, item in ipairs(moduleNavigationItems) do
                    local selectedIndex = index
                    local rowIndex = math.ceil(index / 3)
                    local button = ui.NavigationControls:AddSubpageNavigationButton(
                        moduleTabRows[rowIndex], item.label, {
                            width = 1,
                            height = subpageHeight,
                            onClick = function() ShowModuleSettings(selectedIndex) end,
                        })
                    moduleTabButtons[index] = button
                end
                for rowIndex, row in ipairs(moduleTabRows) do
                    local buttons = {}
                    local firstIndex = (rowIndex - 1) * 3 + 1
                    for index = firstIndex, math.min(firstIndex + 2, #moduleTabButtons) do
                        buttons[#buttons + 1] = moduleTabButtons[index]
                    end
                    ui.NavigationControls:LayoutHorizontalButtons(row, buttons, {
                        kind = "subpage",
                        height = subpageHeight,
                        gap = navGap,
                    })
                end

                local function ApplyModuleLayoutMode(mode)
                    local useSidebar = mode == "sidebar"
                    moduleNavigation:SetShown(not useSidebar)
                    for _, row in ipairs(moduleTabRows) do row:SetShown(useSidebar) end
                    for _, modulePage in ipairs(modulePages) do
                        modulePage:ClearAllPoints()
                        if useSidebar then
                            modulePage:SetPoint("TOPLEFT", moduleTabRows[2], "BOTTOMLEFT", 0, -2)
                        else
                            modulePage:SetPoint("TOPLEFT", moduleNavigation, "TOPRIGHT", sidebarContentGap, 0)
                        end
                        modulePage:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT",
                            -(tonumber(controls.ScrollbarGutterWidth) or 12), 0)
                    end
                end
                content.SetLayoutMode = function(_, mode) ApplyModuleLayoutMode(mode) end

                self.SelectModuleSettings = function(_, moduleId)
                    for index, item in ipairs(moduleNavigationItems) do
                        if item.id == moduleId then
                            moduleNavigation:SetSelected(index)
                            ShowModuleSettings(index)
                            return true
                        end
                    end
                    return false
                end

                for pageIndex, navigationItem in ipairs(moduleNavigationItems) do
                    local moduleId = navigationItem.id
                    local module
                    for _, candidate in ipairs(self.Modules or {}) do
                        if candidate.id == moduleId then module = candidate break end
                    end

                    local modulePage = CreateFrame("Frame", nil, content)
                    modulePage:SetPoint("TOPLEFT", moduleNavigation, "TOPRIGHT", sidebarContentGap, 0)
                    modulePage:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT",
                        -(tonumber(controls.ScrollbarGutterWidth) or 12), 0)
                    modulePage:Hide()
                    modulePages[pageIndex] = modulePage

                    local host, flow = CreateHostedPage(ui, modulePage, layout,
                        "hudcraft-module-settings-" .. moduleId)
                    local scroll, pageContent, scrollbar = host.scroll, host.content, host.scrollbar

                    local settingsEntries = module and type(module.getSettingsEntries) == "function"
                        and module.getSettingsEntries()
                    if type(navigationItem.buildPage) == "function" then
                        navigationItem.buildPage(flow)
                    elseif module and type(module.buildSettingsPage) == "function" then
                        module.buildSettingsPage(flow, {
                            addon = self,
                            layout = layout,
                            controls = controls,
                            createRoundedSection = CreateModuleSettingsSection,
                        })
                    elseif type(settingsEntries) == "table" then
                        local entries = settingsEntries
                    local moduleSettings = HUDCraftCharDB.moduleSettings
                    local config = moduleSettings[moduleId]
                    if type(config) ~= "table" then
                        config = {}
                        moduleSettings[moduleId] = config
                    end
                    if type(config.selected) ~= "table" then config.selected = {} end
                    if type(config.order) ~= "table" then config.order = {} end
                    if config.initialized ~= true and #entries > 0 then
                        if next(config.selected) == nil and #config.order == 0 then
                            for _, entry in ipairs(entries) do
                                config.selected[entry.id] = true
                                config.order[#config.order + 1] = entry.id
                            end
                        end
                        config.initialized = true
                    end
                    local known = {}
                    for _, entry in ipairs(entries) do known[entry.id] = entry end
                    local selectedOrder, seen = {}, {}
                    for _, id in ipairs(config.order) do
                        if known[id] and config.selected[id] == true and not seen[id] then
                            selectedOrder[#selectedOrder + 1] = id
                            seen[id] = true
                        end
                    end
                    for _, entry in ipairs(entries) do
                        if config.selected[entry.id] == true and not seen[entry.id] then
                            selectedOrder[#selectedOrder + 1] = entry.id
                            seen[entry.id] = true
                        end
                    end
                    config.order = selectedOrder
                    local orderControl
                    local function selectedOrderForCurrentEntries()
                        local result = {}
                        for _, entry in ipairs(entries) do
                            if config.selected[entry.id] == true then result[#result + 1] = entry.id end
                        end
                        local position = {}
                        for index, id in ipairs(config.order) do position[id] = index end
                        table.sort(result, function(left, right)
                            return (position[left] or math.huge) < (position[right] or math.huge)
                        end)
                        return result
                    end

                    local section = CreateModuleSettingsSection(flow,
                        "hudcraft-module-tracking-" .. moduleId)
                    layout:AreaHeader(section, navigationItem.label)
                    local description = layout:Note(section,
                        module.settingsDescription or "Choose which learned entries appear in each Group, then drag to set their display order. Untracked learned entries remain available in the Details pane when its module label is shown.", {
                            justifyH = "LEFT",
                        })
                    layout:AddContent(section, description, { fillWidth = true, wrap = true })

                    if module.showLabelSetting ~= false then
                        local showLabelControl = controls.AddCheckbox(section,
                            "Show " .. navigationItem.label .. " label",
                            function() return HUDCraftCharDB.moduleLabels[moduleId] ~= false end,
                            function(enabled)
                                HUDCraftCharDB.moduleLabels[moduleId] = enabled and true or false
                                self:RefreshAllGroups({ moduleId })
                            end)
                        layout:AddContent(section, showLabelControl, { role = "control", fillWidth = true })
                    end

                    local row = layout:Row(section, "hudcraft-module-tracking-row-" .. moduleId, { flow = true })
                    layout:AddContent(section, row, { fillWidth = true })
                    local columns = layout:Columns(row, 2, {
                        "hudcraft-module-tracking-picker-" .. moduleId,
                        "hudcraft-module-tracking-order-" .. moduleId,
                    })
                    local options = {}
                    for _, entry in ipairs(entries) do
                        local entryId = entry.id
                        options[#options + 1] = {
                            name = entry.name,
                            getter = function() return config.selected[entryId] == true end,
                            setter = function(enabled)
                                config.selected[entryId] = enabled and true or nil
                                local order, ordered = {}, {}
                                for _, id in ipairs(config.order) do
                                    if config.selected[id] == true and not ordered[id] then
                                        order[#order + 1] = id
                                        ordered[id] = true
                                    end
                                end
                                if enabled and not ordered[entryId] then
                                    order[#order + 1] = entryId
                                    ordered[entryId] = true
                                end
                                config.order = order
                                if orderControl then orderControl:SetValues(selectedOrderForCurrentEntries()) end
                                self:RefreshAllGroups({ moduleId })
                                -- Selection changes the ordered-list height. Re-measure
                                -- this hosted page so the containing Section follows it.
                                if host.ScheduleMeasure then host.ScheduleMeasure() end
                            end,
                        }
                    end

                    local picker = controls.AddMultiDropdownContent(columns[1],
                        navigationItem.label,
                        options, 206, { emptyText = "None" })
                    layout:AddContent(columns[1], picker, { role = "control", fillWidth = true })
                    orderControl = controls.AddDraggableOrderedListContent(columns[2],
                        "Display Order", selectedOrderForCurrentEntries(),
                        function(id)
                            local entry = known[id]
                            return entry and entry.name or tostring(id)
                        end,
                        function(values)
                            local ordered, order = {}, {}
                            for _, id in ipairs(values or {}) do
                                if known[id] and config.selected[id] == true and not ordered[id] then
                                    order[#order + 1] = id
                                    ordered[id] = true
                                end
                            end
                            for _, entry in ipairs(entries) do
                                if config.selected[entry.id] == true and not ordered[entry.id] then
                                    order[#order + 1] = entry.id
                                    ordered[entry.id] = true
                                end
                            end
                            config.order = order
                            self:RefreshAllGroups({ moduleId })
                        end, {
                            showHeader = false,
                            topInset = picker.ControlTopInset,
                        })
                    layout:AddContent(columns[2], orderControl, { role = "control", fillWidth = true })
                    self:RefreshAllGroups({ moduleId })
                    else
                        local section = CreateModuleSettingsSection(flow,
                            "hudcraft-module-unavailable-" .. moduleId)
                        local note = layout:Note(section,
                            "Module settings are unavailable.", { justifyH = "LEFT" })
                        layout:AddContent(section, note, { fillWidth = true, wrap = true })
                    end

                    BindHostedPage(ui, host)
                    modulePage.MeasureModuleSettings = host.ScheduleMeasure
                end

                moduleNavigation:SetSelected(1)
                ShowModuleSettings(1)
                content.moduleSettingsBuilt = true
                ApplyModuleLayoutMode(self.settingsLayoutMode)
                end)
            end
            pageFrames[pageId][subpageId] = content
        end
    end

    local sidebarY = 0
    local sidebarHeaderTextX = 8
    local sidebarPageTextInset = 3
    local sidebarPageRightInset = 6
    local sidebarPageIndent = ScreenPixelsToUIUnits(15, sidebarNavigation)
    local sidebarPageButtonX = sidebarHeaderTextX + sidebarPageIndent - sidebarPageTextInset
    for _, page in ipairs(PAGES) do
        local header = sidebarNavigation:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        header:SetPoint("TOPLEFT", sidebarNavigation, "TOPLEFT", sidebarHeaderTextX, -sidebarY)
        header:SetText(page.title)
        local headerFontPath, _, headerFontFlags = header:GetFont()
        if headerFontPath then
            header:SetFont(headerFontPath, SETTINGS_SIDEBAR_HEADER_FONT_SIZE, headerFontFlags or "")
        end
        local function RefreshHeaderColor(target)
            target:SetTextColor(unpack(ui.WindowStyles:GetWindowInteractionColor(sidebarNavigation)))
        end
        RefreshHeaderColor(header)
        ui.WindowStyles:RegisterVisual(header, RefreshHeaderColor)
        sidebarY = sidebarY + 24
        sidebarButtons[page.id] = {}
        for _, subpage in ipairs(page.subpages) do
            local pageId = page.id
            local subpageId = subpage.id
            local button = ui.NavigationControls:AddSubpageNavigationButton(
                sidebarNavigation, subpage.title, {
                    width = 1,
                    height = subpageHeight,
                    showIndicator = false,
                    onClick = function() self:ShowSettingsPage(pageId, subpageId) end,
                })
            local pageFontPath, _, pageFontFlags = button.label:GetFont()
            if pageFontPath then
                button.label:SetFont(pageFontPath, SETTINGS_SIDEBAR_PAGE_FONT_SIZE, pageFontFlags or "")
            end
            button:ClearAllPoints()
            button:SetSize(math.max(1, sidebarNavigation:GetWidth() - sidebarPageButtonX - sidebarPageRightInset),
                subpageHeight)
            button:SetPoint("TOPLEFT", sidebarNavigation, "TOPLEFT", sidebarPageButtonX, -sidebarY)
            sidebarButtons[pageId][subpageId] = button
            sidebarY = sidebarY + subpageHeight + 2
        end
        sidebarY = sidebarY + navGap
    end

    window:HookScript("OnSizeChanged", function()
        if self.groupManagementRefresh then self.groupManagementRefresh() end
    end)
    self.settingsSidebarButtons = sidebarButtons
    self.settingsPageFrames = pageFrames
    self:ShowSettingsPage("main", "welcome")
end

function addon:ShowSettingsPage(pageId, subpageId)
    local selectedPage
    for _, page in ipairs(PAGES) do
        if page.id == pageId then selectedPage = page break end
    end
    if not selectedPage then selectedPage = PAGES[1] end
    local selectedSubpage
    for _, subpage in ipairs(selectedPage.subpages) do
        if subpage.id == subpageId then selectedSubpage = subpage break end
    end
    if not selectedSubpage then selectedSubpage = selectedPage.subpages[1] end
    self.selectedSettingsPage = selectedPage

    for _, page in ipairs(PAGES) do
        local selectedMain = page == selectedPage
        for _, subpage in ipairs(page.subpages) do
            local selectedSub = selectedMain and subpage == selectedSubpage
            self.settingsPageFrames[page.id][subpage.id]:SetShown(selectedSub)
        end
    end
    HUDCraftCharDB.lastSettingsPage = selectedPage.id
    HUDCraftCharDB.lastSettingsSubpage = selectedSubpage.id
    for _, page in ipairs(PAGES) do
        for _, subpage in ipairs(page.subpages) do
            local button = self.settingsSidebarButtons[page.id]
                and self.settingsSidebarButtons[page.id][subpage.id]
            if button then button:SetSelected(page == selectedPage and subpage == selectedSubpage) end
        end
    end
    return true
end

function addon:ShowSettings()
    if not self.settingsWindow then return end
    self:ShowSettingsPage(HUDCraftCharDB.lastSettingsPage, HUDCraftCharDB.lastSettingsSubpage)
    self.settingsWindow:Show()
end

function addon:ShowModuleSettings(moduleId)
    if not self.settingsWindow then return false end
    self.settingsWindow:Show()
    self:ShowSettingsPage("groups", "module-settings")
    return type(self.SelectModuleSettings) == "function" and self:SelectModuleSettings(moduleId) or false
end
