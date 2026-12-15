local addonDirectory, addonName = g_currentModDirectory, g_currentModName
local REFERENCE_HEIGHT = 1080
local PAGE_NAME = "usedPlusManager"
local DIALOG_ENLARGEMENT = 1.35
local DIALOG_SAFE_FRACTION = 0.96
local PAGE_GUTTER = 10
local PAGE_RAIL_CLEARANCE = 16
local PAGE_TEXT_ENLARGEMENT = 1.35
local patchedViews = setmetatable({}, {__mode = "k"})

local TEXT_HEIGHT_FIELDS = {
    "textSize", "defaultTextSize", "text2Size", "defaultText2Size", "textMinSize"
}
local TEXT_WIDTH_FIELDS = {"textMinWidth", "textMaxWidth", "firstLineIndentation"}
local TEXT_OFFSET_FIELDS = {
    "textOffset", "textFocusedOffset", "textSelectedOffset", "textHighlightedOffset",
    "textPressedOffset", "text2Offset", "text2FocusedOffset"
}
local VECTOR_FIELDS = {
    "margin", "hotspot", "frameThickness", "iconSize", "gamepadIconSize",
    "keyGlyphSize", "iconTextOffset", "startSize", "endSize", "sliderSize"
}

local function isPositive(value)
    return type(value) == "number" and value > 0 and value < math.huge
end

local function captureElement(layout, element, isPanel)
    local position, size = element.position, element.size
    if position == nil or size == nil or element.setPosition == nil or element.setSize == nil then
        return false
    end

    local kind = string.lower(element.typeName or "")
    -- Convert the live GUI's normalized geometry back to its authored reference pixels.
    local entry = {
        element = element,
        x = position[1] / layout.positionUnit[1],
        y = position[2] / layout.positionUnit[2],
        width = size[1] / layout.widthUnit,
        height = size[2] / layout.heightUnit,
        isPanel = isPanel,
        isTextInput = kind == "textinput" or kind == "textinputelement",
        vectors = {}
    }
    for _, field in ipairs(VECTOR_FIELDS) do
        local vector = element[field]
        if type(vector) == "table" then
            local values = {}
            for index, value in ipairs(vector) do
                local unit = index % 2 == 1 and layout.widthUnit or layout.heightUnit
                values[index] = value / unit
            end
            entry.vectors[field] = values
        end
    end
    if element.elementSpacing ~= nil then
        local horizontal = element.flowDirection == BoxLayoutElement.FLOW_HORIZONTAL
        local flowUnit = horizontal and layout.widthUnit or layout.heightUnit
        local lateralUnit = horizontal and layout.heightUnit or layout.widthUnit
        entry.horizontalFlow = horizontal
        entry.spacing = element.elementSpacing / flowUnit
        entry.lateralFlowSize = element.lateralFlowSize / lateralUnit
    end
    if element.defaultTextSize ~= nil then
        entry.textHeights, entry.textWidths, entry.textOffsets = {}, {}, {}
        for _, field in ipairs(TEXT_HEIGHT_FIELDS) do
            if element[field] ~= nil then
                entry.textHeights[field] = element[field] / layout.textUnit
            end
        end
        for _, field in ipairs(TEXT_WIDTH_FIELDS) do
            if element[field] ~= nil then
                entry.textWidths[field] = element[field] / layout.widthUnit
            end
        end
        for _, field in ipairs(TEXT_OFFSET_FIELDS) do
            local offset = element[field]
            if offset ~= nil then
                entry.textOffsets[field] = {offset[1] / layout.positionUnit[1], offset[2] / layout.positionUnit[2]}
            end
        end
    end

    -- A native profile may have already fitted the button to its first glyph.
    -- Retain the intended hit area without calling setSize during preloading.
    if element.upeWorkshopSlot then
        entry.x, entry.y = element.upeWorkshopSlot[1], 0
        entry.width, entry.height = element.upeWorkshopSlot[2], 38
        -- Glyphs are loaded on open. A preloaded zero size would erase Esc.
        entry.vectors.keyGlyphSize = nil
    elseif kind == "button" and element.parent and element.parent.name == "upeFooterActions" then
        local sizes = layout.root.upeFooterSizes
        local authored = sizes and sizes[element.id]
        if authored then
            entry.width, entry.height = authored.width, authored.height
            layout.footer = element.parent
        end
    end
    if element.id == "upeNavigationHint" or element.id == "workshopHint" then
        layout.hint = entry
    end
    EnhancedButtonText.collect(layout, entry)
    table.insert(layout.entries, entry)
    if (kind == "button" and element.onClickCallback ~= nil) or kind == "multitextoption" or kind == "slider" or entry.isTextInput then
        table.insert(layout.buttons, element)
        layout.buttonSet[element] = true
    end

    for _, child in ipairs(element.elements) do
        if not captureElement(layout, child, false) then
            return false
        end
    end
    return true
end

local function newLayout(root)
    local layout = {
        root = root,
        entries = {},
        captions = {},
        buttons = {},
        buttonSet = {},
        width = 0,
        height = 0,
        positionUnit = GuiUtils.getNormalizedScreenValues("1px 1px"),
        widthUnit = GuiUtils.getNormalizedValue("1px", true),
        heightUnit = GuiUtils.getNormalizedValue("1px", false),
        textUnit = GuiUtils.getNormalizedYValue("1px")
    }
    if layout.positionUnit == nil or not isPositive(layout.positionUnit[1])
        or not isPositive(layout.positionUnit[2]) or not isPositive(layout.widthUnit)
        or not isPositive(layout.heightUnit) or not isPositive(layout.textUnit) then
        return nil
    end
    return layout
end

local function arrangeOverview(layout, panel, panelEntry)
    local groups, group = {}, nil
    for _, entry in ipairs(layout.entries) do
        local element = entry.element
        if element.parent == panel and element.typeName == "Text" then
            if element.textBold then
                group = {heading = entry, paragraphs = {}}
                table.insert(groups, group)
            elseif group ~= nil then
                table.insert(group.paragraphs, entry)
            end
        end
    end
    if #groups ~= 3 and #groups ~= 5 then
        return
    end

    local padding, rowGap, headingHeight = 6, 6, 14
    local rowCount = #groups > 3 and 2 or 1
    local rowHeight = (panelEntry.height - padding * 2 - rowGap * (rowCount - 1)) / rowCount
    for index, slot in ipairs(groups) do
        local rowTop = panelEntry.height - padding
        if index > 3 then
            rowTop = rowTop - rowHeight - rowGap
        end
        local heading = slot.heading
        heading.y, heading.height = rowTop - headingHeight, headingHeight
        heading.textBox = true
        if #slot.paragraphs > 0 then
            local paragraphHeight = (rowHeight - headingHeight - 2) / #slot.paragraphs
            for line, entry in ipairs(slot.paragraphs) do
                entry.y = heading.y - 2 - paragraphHeight * line
                entry.height = paragraphHeight
                entry.width = math.min(entry.width, panelEntry.width - entry.x - 12)
                entry.textBox = true
            end
        end
    end
end

local function fitRow(layout, parent, row)
    table.sort(row, function(a, b) return a.x < b.x end)
    for index, entry in ipairs(row) do
        local nextEntry = row[index + 1]
        local right = nextEntry and nextEntry.x or parent.size[1] / layout.widthUnit
        entry.width = right - entry.x - 6
        local font = entry.textHeights.defaultTextSize
        entry.height = math.min(font * 1.65, parent.size[2] / layout.heightUnit - entry.y)
        entry.fitSingleLine = true
    end
end

local function arrangeFinanceDetails(layout, page)
    local financeColumn = page.financeTableContainer.parent
    local rows, stats, byId = {}, {}, {}
    -- Column, bottom and height within the Search Tier Information panel.
    local tierInfo = {
        localSearch={1,85,17}, regionalSearch={1,40,17}, nationalSearch={2,85,17},
        localStats={1,60,23}, regionalStats={1,15,23}, nationalStats={2,60,23}, startFromShop={2,19,36}
    }
    for _, entry in ipairs(layout.entries) do
        local element = entry.element
        if element.id ~= nil then
            byId[element.id] = entry
        end
        if element.typeName == "Text" then
            local parent = element.parent
            local id = element.id or ""
            local rowLabel = (parent.id or ""):match("^financeRow%d+$")
            local isFinanceHeader = parent.parent == financeColumn
            local rowHeader = (isFinanceHeader or parent.parent == page.searchTableContainer
                or parent.parent == page.saleTableContainer) and EnhancedDashboard.textKey(element):match("usedplus_fmf_header")
            if rowLabel or rowHeader then
                if id:match("^financeRow%d+Item$") or (isFinanceHeader and EnhancedDashboard.textKey(element) == "usedplus_fmf_headerItem") then
                    entry.x = entry.x + 10
                end
                rows[parent] = rows[parent] or {}
                table.insert(rows[parent], entry)
            elseif id:match("^lifetime%w+Text$") then
                entry.x = entry.x + 13
                stats[parent] = {}
            else
                local slot = tierInfo[EnhancedDashboard.textKey(element):match("^usedplus_fmf_(%w+)$")]
                if slot then
                    local columnWidth = parent.size[1] / layout.widthUnit / 2
                    entry.x = slot[1] == 1 and 20 or columnWidth + 8
                    entry.width, entry.y, entry.height = columnWidth-28, slot[2], slot[3]
                    entry.textBox, entry.fitSingleLine = slot[3] > 17, slot[3] == 17
                end
            end
        end
    end

    -- Use the actual label and its cell to position the current tier marker.
    -- The row below Very Poor also contains the assets figure.
    for _, name in ipairs({"Excellent", "Good", "Fair", "Poor", "VeryPoor"}) do
        local label, marker = byId["tier" .. name .. "Text"], byId["tier" .. name .. "Bg"]
        if label and marker then
            local nextColumn = name == "Excellent" or name == "Good" or name == "Fair"
            local right = nextColumn and byId.tierPoorText and byId.tierPoorText.x - 10
                or label.element.parent.size[1] / layout.widthUnit - 14
            label.width, label.height, label.fitSingleLine = right-label.x, 15, true
            marker.x, marker.y, marker.width, marker.height = label.x-6, label.y+1, 3, 13
        end
    end
    local assets = byId.assetsText
    if assets then
        assets.width = assets.element.parent.size[1] / layout.widthUnit - assets.x - 14
        assets.height, assets.fitSingleLine = 15, true
    end

    for parent, row in pairs(rows) do
        fitRow(layout, parent, row)
    end
    for _, entry in ipairs(layout.entries) do
        local statRows = stats[entry.element.parent]
        if statRows ~= nil and entry.element.typeName == "Text" then
            statRows[entry.y] = statRows[entry.y] or {}
            table.insert(statRows[entry.y], entry)
        end
    end
    for parent, statRows in pairs(stats) do
        for _, row in pairs(statRows) do
            fitRow(layout, parent, row)
        end
    end

    local payBackground, infoBackground = byId.payBtnBg, byId.infoBtnBg
    if payBackground ~= nil and infoBackground ~= nil then
        local width = infoBackground.element.parent.size[1] / layout.widthUnit
        local shift = math.max(0, width - infoBackground.x - infoBackground.width - 10)
        for _, action in ipairs({
            {background = payBackground, button = byId.paySelectedBtn, label = byId.payBtnText},
            {background = infoBackground, button = byId.infoSelectedBtn, label = byId.infoBtnText}
        }) do
            local background, button, label = action.background, action.button, action.label
            if button ~= nil and label ~= nil then
                background.x, button.x = background.x + shift, button.x + shift
                label.x, label.y = background.x + 4, background.y
                label.width, label.height = background.width - 8, background.height
                label.centerInButton, label.fitSingleLine = true, true
            end
        end
    end
end

local function capturePage(page, root)
    local container = root and root.elements[1]
    local header = container and container.elements[1]

    -- The shipped layouts use a native header above three authored panels.
    if header == nil or #container.elements ~= 4 or page.financeTableContainer == nil
        or page.financeRows == nil or page.financeRows[0] == nil or page.financeRows[0].hit == nil then
        return nil
    end

    local layout = newLayout(root)
    if layout == nil then
        return nil
    end
    layout.container, layout.header = container, header
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge

    for index = 2, #container.elements do
        local panel = container.elements[index]
        local entryIndex = #layout.entries + 1
        if not captureElement(layout, panel, true) then
            return nil
        end
        local panelEntry = layout.entries[entryIndex]
        minX, minY = math.min(minX, panelEntry.x), math.min(minY, panelEntry.y)
        maxX, maxY = math.max(maxX, panelEntry.x + panelEntry.width), math.max(maxY, panelEntry.y + panelEntry.height)
        if index == 2 then
            arrangeOverview(layout, panel, panelEntry)
        end
    end
    layout.minX, layout.minY = minX, minY
    layout.width, layout.height = maxX - minX, maxY - minY
    if not isPositive(layout.width) or not isPositive(layout.height) or #layout.buttons == 0 then
        return nil
    end
    arrangeFinanceDetails(layout, page)
    EnhancedDashboard.arrange(layout, page)
    return layout
end

local function captureDialog(root, panel)
    local layout = newLayout(root)
    if layout == nil or not captureElement(layout, panel, false) then
        return nil
    end
    layout.panel = panel

    -- The native frame and the button bar can extend beyond the dialog panel.
    local panelX, panelY, right, top = panel:getBorders()
    local left, bottom = panelX, panelY
    for _, child in ipairs(panel.elements) do
        if child.visible ~= false and (child.typeName == "ThreePartBitmap" or child.typeName == "BoxLayout") then
            local x1, y1, x2, y2 = child:getBorders()
            left, bottom = math.min(left, x1), math.min(bottom, y1)
            right, top = math.max(right, x2), math.max(top, y2)
        end
    end
    layout.width = (right - left) / layout.widthUnit
    layout.height = (top - bottom) / layout.heightUnit
    layout.centerX = ((left + right) / 2 - panelX) / layout.widthUnit
    layout.centerY = ((bottom + top) / 2 - panelY) / layout.heightUnit
    if not isPositive(layout.width) or not isPositive(layout.height) then
        return nil
    end
    return layout
end

local function getUiScale()
    local scale = g_gameSettings:getValue("uiScale")
    return isPositive(scale) and scale or 1
end

local function resize(layout, xScale, yScale, fontScale, offsetX, offsetY, extra)
    if layout.xScale == xScale and layout.yScale == yScale and layout.fontScale == fontScale
        and layout.offsetX == offsetX and layout.offsetY == offsetY and layout.footerExtra == extra then
        return false
    end

    for _, entry in ipairs(layout.entries) do
        local element = entry.element
        local x, y = entry.x * xScale, entry.y * yScale
        local width, height = entry.width * xScale, entry.height * yScale
        if extra > 0 then
            -- Extend only the hint slot and its containers. The actions either
            -- follow the slot or share its vertical center.
            local id = element.id
            if element == layout.panel or entry == layout.hint or element == layout.hint.element.parent
                or id == "workshopSurface" or id == "workshopFooter" then
                height = height + extra
            elseif element == layout.footer then
                y = y - (layout.panel.name == "upeStandardFooter" and extra or extra/2)
            elseif id == "repairActions" or id == "tiresActions" or id == "inspectionActions" or id == "gateActions" then
                y = y - extra
            end
        end
        if entry.isPanel then
            x, y = x + offsetX, y + offsetY
        end

        -- Tab hit areas use fixed local geometry. Dialogs retain their native anchors.
        if layout.header ~= nil and layout.xScale == nil then
            element.anchors = {0, 0, 0, 0}
        end
        if layout.header ~= nil and type(element.profile) == "string" and element.profile:match("^iconProfile%d+$") then
            local factor = math.min(xScale / g_pixelSizeX, yScale / g_pixelSizeY)
            local iconWidth, iconHeight = entry.width * factor * g_pixelSizeX, entry.height * factor * g_pixelSizeY
            x, y = x + (width - iconWidth) / 2, y + (height - iconHeight) / 2
            width, height = iconWidth, iconHeight
        end
        for field, values in pairs(entry.vectors) do
            local scaled = {}
            for index, value in ipairs(values) do
                scaled[index] = value * (index % 2 == 1 and xScale or yScale)
            end
            element[field] = scaled
        end
        if entry.spacing ~= nil then
            element.elementSpacing = entry.spacing * (entry.horizontalFlow and xScale or yScale)
            element.lateralFlowSize = entry.lateralFlowSize * (entry.horizontalFlow and yScale or xScale)
        end
        if entry.textHeights ~= nil then
            for field, value in pairs(entry.textHeights) do
                element[field] = value * fontScale
            end
            for field, value in pairs(entry.textWidths) do
                element[field] = value * xScale
            end
            for field, value in pairs(entry.textOffsets) do
                element[field] = {value[1] * xScale, value[2] * yScale}
            end
        end
        if entry.textBox or entry.fitSingleLine then
            element.textAutoWidth, element.textAutoHeight, element.clipping = false, false, true
        end
        if entry.textBox and TextElement ~= nil then
            element.textMaxWidth = width
            element.textVerticalAlignment = entry.wrapRowName and TextElement.VERTICAL_ALIGNMENT.MIDDLE or TextElement.VERTICAL_ALIGNMENT.TOP
            element.textLayoutMode = TextElement.LAYOUT_MODE.RESIZE
            element.textMinSize = element.defaultTextSize * 0.5
            element.textMaxNumLines = math.max(1, math.floor(height / (element.defaultTextSize * (element.textLineHeightScale or 1.1))))
            if entry.wrapRowName then element.textMaxNumLines = math.min(2, element.textMaxNumLines) end
        elseif entry.fitSingleLine and TextElement ~= nil then
            element.textMaxWidth = width
            element.textLayoutMode = TextElement.LAYOUT_MODE.RESIZE
            element.textMinSize = element.defaultTextSize * 0.5
            element.textMaxNumLines = 1
            element.textVerticalAlignment = TextElement.VERTICAL_ALIGNMENT.MIDDLE
            if entry.centerInButton then
                element.textAlignment = RenderText.ALIGN_CENTER
                element.textVerticalAlignment = TextElement.VERTICAL_ALIGNMENT.MIDDLE
            end
        end
        if entry.isCaption and width > 0 and height > 0 then
            -- A fixed hit area must not contract each time its caption is fitted.
            element.fitToContent, element.textAutoWidth, element.textAutoHeight = false, false, false
            EnhancedButtonText.center(element)
        end
        element:setPosition(x, y)
        element:setSize(width, height)

        -- Editable fields keep their native text, caret and input handling.
        if not entry.isTextInput and entry.textHeights ~= nil and element.sourceText ~= nil and element.setTextInternal ~= nil then
            element:setTextInternal(element.sourceText, nil, true)
        end
    end
    if layout.footer then layout.footer:invalidateLayout() end
    if layout.root.upeWorkshopScope then layout.root.upeWorkshopScope.pad = nil end
    if layout.panel ~= nil then
        local panel = layout.panel
        local x, y = panel:getBorders()
        panel:setPosition(panel.position[1] + offsetX - x - layout.centerX * xScale,
            panel.position[2] + offsetY - y - layout.centerY * yScale)
    end
    layout.xScale, layout.yScale, layout.fontScale = xScale, yScale, fontScale
    layout.footerExtra = extra
    layout.offsetX, layout.offsetY = offsetX, offsetY
    return true
end

local function pageBounds(layout, pixelX, pixelY)
    local screen = g_gui.currentGui
    local menu = screen and screen.target
    local pageCanvas = menu and menu.pagingElement
    local left, bottom, right, top = (pageCanvas or layout.root):getBorders()
    if screen ~= nil and screen.getBorders ~= nil then
        local screenLeft, screenBottom, screenRight, screenTop = screen:getBorders()
        left, bottom = math.max(left, screenLeft), math.max(bottom, screenBottom)
        right, top = math.min(right, screenRight), math.min(top, screenTop)
    end

    local tabs = menu and (menu.header or menu.pagingTabList)
    if tabs ~= nil then
        local tabsLeft, tabsBottom, tabsRight, tabsTop = tabs:getBorders()
        if tabsLeft <= left + 0.02 and tabsRight - tabsLeft < 0.25 and tabsTop - tabsBottom > 0.5 then
            left = math.max(left, tabsRight + PAGE_RAIL_CLEARANCE / REFERENCE_HEIGHT / pixelY * pixelX)
        end
    end

    local buttons = menu and menu.buttonsPanel
    if buttons ~= nil then
        local _, _, _, buttonsTop = buttons:getBorders()
        if buttons.parent ~= nil then
            local barLeft, barBottom, barRight, barTop = buttons.parent:getBorders()
            if barRight - barLeft >= (right - left) * 0.8 and barBottom <= bottom + 0.02 and barTop < 0.15 then
                buttonsTop = math.max(buttonsTop, barTop)
            end
        end
        if buttonsTop < 0.15 then
            bottom = math.max(bottom, buttonsTop)
        end
    end

    local gutterX, gutterY = PAGE_GUTTER / REFERENCE_HEIGHT / pixelY * pixelX, PAGE_GUTTER / REFERENCE_HEIGHT
    return math.max(left, 0) + gutterX, math.max(bottom, 0) + gutterY,
        math.min(right, 1) - gutterX, math.min(top, 1) - gutterY
end

local function applyLayout(layout)
    local pixelX, pixelY = g_pixelSizeX, g_pixelSizeY
    if not isPositive(pixelX) or not isPositive(pixelY) then
        return
    end

    local left, bottom, right, top = layout.root:getBorders()
    left, bottom = math.max(left, 0), math.max(bottom, 0)
    right, top = math.min(right, 1), math.min(top, 1)
    local uiScale = getUiScale()
    local referenceScale = uiScale / (REFERENCE_HEIGHT * pixelY)
    local xScale, yScale, fontScale, shiftX, shiftY
    local extra = 0

    if layout.panel ~= nil then
        local scale = math.min(referenceScale * DIALOG_ENLARGEMENT,
            DIALOG_SAFE_FRACTION * (right - left) / (layout.width * pixelX),
            DIALOG_SAFE_FRACTION * (top - bottom) / (layout.height * pixelY))
        if layout.hint then
            layout.hintMode = g_inputBinding:getInputHelpMode()
            scale, extra = EnhancedNavigation.fitFooter(layout, scale, DIALOG_SAFE_FRACTION * (top-bottom))
        end
        xScale, yScale = scale * pixelX, scale * pixelY
        fontScale, shiftX, shiftY = yScale, (left + right) / 2, (bottom + top - extra) / 2
    else
        left, bottom, right, top = pageBounds(layout, pixelX, pixelY)
        local panelLeft, panelBottom = layout.container:getBorders()
        xScale, yScale = (right - left) / layout.width, (top - bottom) / layout.height
        fontScale = math.min(yScale, xScale / pixelX * pixelY * 1.4,
            referenceScale * PAGE_TEXT_ENLARGEMENT * pixelY)
        shiftX = left - panelLeft - layout.minX * xScale
        shiftY = bottom - panelBottom - layout.minY * yScale
    end
    if not isPositive(xScale) or not isPositive(yScale) then
        return
    end

    layout.pixelX, layout.pixelY, layout.uiScale = pixelX, pixelY, uiScale
    if layout.header ~= nil then
        layout.header:setVisible(false)
    end
    if resize(layout, xScale, yScale, fontScale, shiftX, shiftY, extra) and not layout.logged then
        Logging.info("[UsedPlus Enhanced UI] %s layout applied (UI %.0f%%, content %.0f x %.0f px)",
            layout.root.name, uiScale * 100, layout.width * xScale / pixelX, (layout.height * yScale + extra) / pixelY)
        layout.logged = true
    end
end

local function enableButtons(layout)
    for _, button in ipairs(layout.buttons) do
        local kind = string.lower(button.typeName or "")
        if kind == "button" or kind == "multitextoption" then
            button:setHandleFocus(true)
        end
    end
end

local function patchPage(page, layout)
    EnhancedForms.installPriceEntry(page)
    EnhancedCredit.attach(layout.root, page)
    local scope = EnhancedNavigation.attach(layout.root, page, layout, page)
    local previousFocus
    local keyboardNavigation = false
    local mouseX, mouseY
    local onFrameOpen, update, inputEvent, draw = page.onFrameOpen, page.update, page.inputEvent, page.draw
    local originalMouseEvent = page.mouseEvent

    local function isActive()
        local screen = g_gui.currentGui
        local menu = screen and screen.target
        return menu ~= nil and g_gui.currentListener == screen and menu.currentPage == page and page:getIsVisible()
    end

    local function canFocus(button)
        return layout ~= nil and button ~= nil and layout.buttonSet[button] and button:canReceiveFocus()
    end

    local function restoreFocus()
        if FocusManager.currentGui ~= page.name then
            -- GIANTS restores focus to the parent menu when it closes the last dialog.
            if FocusManager.currentGui ~= g_gui.currentGui.name then
                return
            end
            FocusManager:setGui(page.name)
        end
        local focused = FocusManager:getFocusedElement()
        if canFocus(focused) then
            previousFocus = focused
            if not focused:getIsFocused() then
                FocusManager:setFocus(focused)
            end
            return
        end
        if canFocus(previousFocus) then
            FocusManager:setFocus(previousFocus)
            return
        end
        for _, button in ipairs(layout.buttons) do
            if canFocus(button) then
                FocusManager:setFocus(button)
                return
            end
        end
    end

    enableButtons(layout)

    function page:onFrameOpen(...)
        if layout == nil or layout.root ~= self.elements[1] or layout.container ~= self.elements[1].elements[1] then
            layout = capturePage(self, self.elements[1])
            previousFocus = nil
            if layout ~= nil then
                EnhancedCredit.attach(layout.root, self)
                enableButtons(layout)
                scope = EnhancedNavigation.attach(layout.root, page, layout, page)
            end
        end
        if layout ~= nil then
            applyLayout(layout)
        end
        if scope then EnhancedNavigation.reset(scope) end
        onFrameOpen(self, ...)
        if layout ~= nil and isActive() then
            restoreFocus()
        end
    end

    function page:update(dt)
        update(self, dt)
        if layout ~= nil and isActive() then
            if layout.pixelX ~= g_pixelSizeX or layout.pixelY ~= g_pixelSizeY or layout.uiScale ~= getUiScale() then
                applyLayout(layout)
            end
            restoreFocus()
            EnhancedNavigation.refresh(scope)
            EnhancedDashboard.attachFooter(g_gui.currentGui, scope)
        end
    end

    function page:inputEvent(action, value, eventUsed)
        if not eventUsed and (action == InputAction.MENU_AXIS_UP_DOWN or action == InputAction.MENU_AXIS_LEFT_RIGHT)
            and value ~= 0 then
            keyboardNavigation = true
        end
        return inputEvent(self, action, value, eventUsed)
    end

    function page:draw(...)
        if layout and isActive() then EnhancedButtonText.apply(layout) end
        draw(self, ...)
        if layout == nil or not isActive() or FocusManager.currentGui ~= self.name then
            return
        end
        EnhancedButtonText.drawOverflow(layout)
        local focused = FocusManager:getFocusedElement()
        local usingGamepad = g_inputBinding:getInputHelpMode() == GS_INPUT_HELP_MODE_GAMEPAD
        if canFocus(focused) and not focused.upeDressed and (keyboardNavigation or usingGamepad) then
            EnhancedStyle.focusOutline(focused)
        end
    end

    function page:mouseEvent(x, y, isDown, isUp, button, eventUsed)
        if layout == nil then
            return originalMouseEvent(self, x, y, isDown, isUp, button, eventUsed)
        end
        if x ~= mouseX or y ~= mouseY or isDown or isUp then
            keyboardNavigation = false
            mouseX, mouseY = x, y
        end

        local used = TabbedMenuFrameElement.mouseEvent(self, x, y, isDown, isUp, button, eventUsed)
        if used or not isUp or button ~= Input.MOUSE_BUTTON_LEFT or self.activeDeals == nil or not isActive() then
            return used
        end

        -- Keep UsedPlus's release fallback, using the scaled row bounds and only unhandled clicks.
        for index, row in pairs(self.financeRows) do
            if self.activeDeals[index + 1] ~= nil and row.hit ~= nil and row.hit:getIsActive() then
                local left, bottom, right, top = row.hit:getBorders()
                if x >= left and x <= right and y >= bottom and y <= top then
                    self:selectFinanceRow(index)
                    return true
                end
            end
        end
        return used
    end
end

local function adaptDialogPositions(layout, dialog)
    -- These two UsedPlus controls are also repositioned in reference pixels by Lua.
    for _, entry in ipairs(layout.entries) do
        local element = entry.element
        if element == dialog.payoffSection or element == dialog.creditPriceGroup then
            local setPosition = element.setPosition
            function element:setPosition(x, y)
                if y ~= nil and math.abs(y) > 1 then
                    entry.x, entry.y = x or entry.x, y
                    x = entry.x * (layout.xScale or layout.positionUnit[1])
                    y = entry.y * (layout.yScale or layout.positionUnit[2])
                end
                return setPosition(self, x, y)
            end
        end
    end
end

local function offerFocus(dialog)
    for _, button in ipairs({dialog.tierQuickButton, dialog.tierStandardButton, dialog.tierComprehensiveButton,
        dialog.inspectButton, dialog.cancelButton}) do
        if button:getIsActive() and button:canReceiveFocus() then return button end
    end
end

local function patchDialog(root, dialog, layout)
    -- dialogBg draws its own frame after its children, including any replacement
    -- footer. The keypad uses the same profile without the three background slices.
    layout.panel.hasFrame = false
    enableButtons(layout)
    adaptDialogPositions(layout, dialog)
    local scope
    if root:getDescendantById("upeNavigationHint") then
        EnhancedForms.install(root, dialog, root.name)
        scope = EnhancedNavigation.attach(root, dialog, layout)
    end
    if scope or layout.panel.name == "upeMaintenancePanel" then
        local panelDraw = layout.panel.draw
        function layout.panel:draw(...)
            local l,b,r,t = self:getBorders()
            drawFilledRect(l,b,r-l,t-b,.020,.025,.021,1)
            local footerHeight = self.name == "upeStandardFooter" and 76 or scope and scope.tank and 53 or 44
            drawFilledRect(l,b,r-l,footerHeight * (layout.yScale or layout.heightUnit) + (layout.footerExtra or 0),.013,.017,.014,1)
            panelDraw(self, ...)
        end
    end

    local onOpen = root.onOpen
    function root:onOpen(...)
        if scope then EnhancedNavigation.reset(scope) end
        onOpen(self, ...)
        applyLayout(layout)
        if scope and g_inputBinding:getInputHelpMode() == GS_INPUT_HELP_MODE_GAMEPAD then
            local first = dialog.modeSelector or dialog.upeLoanAmount or dialog.fluidTypeOption or dialog.backButton
            if scope.offer then first = offerFocus(dialog) end
            if first and first:canReceiveFocus() then FocusManager:setFocus(first) end
        end
    end

    local update = root.update
    function root:update(dt)
        update(self, dt)
        if g_gui.currentListener == root and FocusManager.currentGui == root.name then
            EnhancedNavigation.refresh(scope)
            if layout.pixelX ~= g_pixelSizeX or layout.pixelY ~= g_pixelSizeY or layout.uiScale ~= getUiScale()
                or layout.hint and layout.hintMode ~= g_inputBinding:getInputHelpMode() then
                applyLayout(layout)
            end
            if g_inputBinding:getInputHelpMode() == GS_INPUT_HELP_MODE_GAMEPAD then
                local focused = FocusManager:getFocusedElement()
                if scope and scope.offer and (not focused or not focused:getIsActive() or not focused:canReceiveFocus()) then
                    local nextButton = offerFocus(dialog)
                    if nextButton then FocusManager:setFocus(nextButton) end
                elseif focused == nil or not focused:canReceiveFocus() then
                    for _, button in ipairs(layout.buttons) do
                        if button:canReceiveFocus() and FocusManager:setFocus(button) then
                            break
                        end
                    end
                end
            end
        end
    end

    local draw = root.draw
    function root:draw(...)
        EnhancedButtonText.apply(layout)
        draw(self, ...)
        if g_gui.currentListener == root and layout.uiScale then EnhancedButtonText.drawOverflow(layout) end
        if g_gui.currentListener == root and FocusManager.currentGui == root.name
            and (root.upeWorkshopScope or g_inputBinding:getInputHelpMode() == GS_INPUT_HELP_MODE_GAMEPAD) then
            local focused = FocusManager:getFocusedElement()
            if layout.buttonSet[focused] and focused:canReceiveFocus() and not focused.upeDressed then
                EnhancedStyle.focusOutline(focused)
            end
        end
    end
end

function EnhancedLayouts.scaleAddonDialog(root, dialog)
    local panel = root:getDescendantById("dialogElement")
    if panel then
        local layout = captureDialog(root, panel)
        if layout then patchDialog(root, dialog, layout) end
    end
end

local function isUsedPlusGui(path)
    if type(path) ~= "string" then
        return false
    end
    local normalized = path:gsub("\\", "/"):lower()
    local modDirectory = g_modNameToDirectory and g_modNameToDirectory.FS25_UsedPlus
    if type(modDirectory) == "string" then
        local prefix = modDirectory:gsub("\\", "/"):lower():gsub("/+$", "") .. "/gui/"
        if normalized:sub(1, #prefix) == prefix then
            return true
        end
    end
    return ("/" .. normalized):match("/fs25_usedplus%.zip/gui/[^/]+%.xml$") ~= nil
        or ("/" .. normalized):match("/fs25_usedplus/gui/[^/]+%.xml$") ~= nil
end

local function patchView(root, controller, name)
    if patchedViews[root] then
        return
    end
    if root.isFrame and name == PAGE_NAME then
        if patchedViews[controller] then
            return
        end
        local layout = capturePage(controller, root)
        if layout ~= nil then
            patchPage(controller, layout)
            patchedViews[controller] = true
        else
            Logging.warning("[UsedPlus Enhanced UI] Could not identify the finance page layout")
        end
        return
    end
    local panel = root:getDescendantById("dialogElement")
    if panel ~= nil and panel.parent == root then
        EnhancedCredit.attach(root, controller)
        local layout = captureDialog(root, panel)
        if layout ~= nil then
            patchDialog(root, controller, layout)
            patchedViews[root] = true
        else
            Logging.warning("[UsedPlus Enhanced UI] Could not identify the %s dialog layout", name)
        end
    end
end

if Gui ~= nil and Gui.loadGui ~= nil and not g_dedicatedServer then
    local loadRec = Gui.loadGuiRec
    if loadRec then
        function Gui:loadGuiRec(xml, key, parent, target, ...)
            if key == "GUI" and isUsedPlusGui(parent.xmlFilename) then
                parent.upeFooterSizes = EnhancedLayouts.apply(xml, parent.xmlFilename:gsub("\\", "/"))
                EnhancedStyle.prepare(xml,key,"FS25_UsedPlus")
            elseif key == "GUI" and parent.xmlFilename and (parent.xmlFilename == addonDirectory.."gui/AmountEntry.xml" or parent.xmlFilename == addonDirectory.."gui/VehicleWorkshop.xml") then
                EnhancedStyle.prepare(xml,key,addonName)
            end
            return loadRec(self, xml, key, parent, target, ...)
        end
    end
    local loadGui = Gui.loadGui
    function Gui:loadGui(path, name, controller, ...)
        if not isUsedPlusGui(path) then return loadGui(self, path, name, controller, ...) end
        local root = loadGui(self, path, name, controller, ...)
        if root ~= nil then
            local ok, err = pcall(patchView, root, controller, name)
            if not ok then
                Logging.warning("[UsedPlus Enhanced UI] Could not adapt %s: %s", name, tostring(err))
            end
        end
        return root
    end
end
