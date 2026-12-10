local REFERENCE_HEIGHT = 1080
local PAGE_NAME = "usedPlusManager"
local patchedPages = setmetatable({}, {__mode = "k"})

local TEXT_HEIGHT_FIELDS = {
    "textSize", "defaultTextSize", "text2Size", "defaultText2Size", "textMinSize"
}
local TEXT_WIDTH_FIELDS = {"textMinWidth", "textMaxWidth", "firstLineIndentation"}
local TEXT_OFFSET_FIELDS = {
    "textOffset", "textFocusedOffset", "textSelectedOffset", "textHighlightedOffset",
    "textPressedOffset", "text2Offset", "text2FocusedOffset"
}

local function isPositive(value)
    return type(value) == "number" and value > 0 and value < math.huge
end

local function captureElement(layout, element, isPanel)
    local position, size = element.position, element.size
    if position == nil or size == nil or element.setPosition == nil or element.setSize == nil then
        return false
    end

    -- Convert the live GUI's normalized geometry back to its authored reference pixels.
    local entry = {
        element = element,
        x = position[1] / layout.positionUnit[1],
        y = position[2] / layout.positionUnit[2],
        width = size[1] / layout.widthUnit,
        height = size[2] / layout.heightUnit,
        isPanel = isPanel
    }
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

    table.insert(layout.entries, entry)
    if string.lower(element.typeName or "") == "button" and element.onClickCallback ~= nil then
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

local function captureLayout(page)
    local root = page.elements[1]
    local container = root and root.elements[1]
    local header = container and container.elements[1]

    -- All three inspected layouts have a native header and three authored panels.
    if page.name ~= PAGE_NAME or header == nil or #container.elements ~= 4
        or page.financeTableContainer == nil or page.financeRows == nil
        or page.financeRows[0] == nil or page.financeRows[0].hit == nil then
        return nil
    end

    local layout = {
        root = root,
        container = container,
        header = header,
        entries = {},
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

    for index = 2, #container.elements do
        local panel = container.elements[index]
        local entryIndex = #layout.entries + 1
        if not captureElement(layout, panel, true) then
            return nil
        end
        local panelEntry = layout.entries[entryIndex]
        layout.width = math.max(layout.width, panelEntry.x + panelEntry.width)
        layout.height = math.max(layout.height, panelEntry.y + panelEntry.height)
    end
    if not isPositive(layout.width) or not isPositive(layout.height) or #layout.buttons == 0 then
        return nil
    end
    return layout
end

local function applyLayout(layout)
    local pixelX, pixelY = g_pixelSizeX, g_pixelSizeY
    if not isPositive(pixelX) or not isPositive(pixelY) then
        return false
    end

    local scale = g_gameSettings:getValue("uiScale")
    if not isPositive(scale) then
        scale = 1
    end

    local left, bottom, right, top = layout.container:getBorders()
    local rootLeft, rootBottom, rootRight, rootTop = layout.root:getBorders()
    local _, headerBottom = layout.header:getBorders()
    local originX, originY = math.max(left, rootLeft, 0), math.max(bottom, rootBottom, 0)
    right = math.min(right, rootRight, 1)
    top = math.min(top, rootTop, 1)
    if headerBottom > originY then
        top = math.min(top, headerBottom)
    end

    -- Use one physical-pixel scale for both axes, capped by the tab's native content area.
    local factor = math.min(
        scale / (REFERENCE_HEIGHT * pixelY),
        (right - originX) / (layout.width * pixelX),
        (top - originY) / (layout.height * pixelY)
    )
    if not isPositive(factor) then
        return false
    end

    local xScale, yScale = factor * pixelX, factor * pixelY
    local offsetX, offsetY = originX - left, originY - bottom
    if layout.xScale == xScale and layout.yScale == yScale
        and layout.offsetX == offsetX and layout.offsetY == offsetY then
        layout.pixelX, layout.pixelY = pixelX, pixelY
        return true
    end

    for _, entry in ipairs(layout.entries) do
        local element = entry.element
        local x, y = entry.x * xScale, entry.y * yScale
        if entry.isPanel then
            x, y = x + offsetX, y + offsetY
        end

        -- Fixed local geometry keeps ButtonElement.size and absSize in agreement for mouse input.
        if layout.xScale == nil then
            element.anchors = {0, 0, 0, 0}
        end
        element:setPosition(x, y)
        element:setSize(entry.width * xScale, entry.height * yScale)
        if entry.textHeights ~= nil then
            for field, value in pairs(entry.textHeights) do
                element[field] = value * yScale
            end
            for field, value in pairs(entry.textWidths) do
                element[field] = value * xScale
            end
            for field, value in pairs(entry.textOffsets) do
                element[field] = {value[1] * xScale, value[2] * yScale}
            end

            -- Reflow the source string while retaining any localization key and formatted value.
            if element.sourceText ~= nil and element.setTextInternal ~= nil then
                element:setTextInternal(element.sourceText, nil, true)
            end
        end
    end
    layout.xScale, layout.yScale = xScale, yScale
    layout.offsetX, layout.offsetY = offsetX, offsetY
    layout.pixelX, layout.pixelY = pixelX, pixelY
    return true
end

local function enableButtons(layout)
    for _, button in ipairs(layout.buttons) do
        button:setHandleFocus(true)
    end
end

local function patchPage(menu, page, layout)
    local previousFocus
    local keyboardNavigation = false
    local mouseX, mouseY
    local onFrameOpen, update, inputEvent, draw = page.onFrameOpen, page.update, page.inputEvent, page.draw
    local originalMouseEvent = page.mouseEvent

    local function isActive()
        local screen = g_gui.currentGui
        return screen ~= nil and screen.target == menu and g_gui.currentListener == screen
            and menu.currentPage == page and page:getIsVisible()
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
            layout = captureLayout(self)
            previousFocus = nil
            if layout ~= nil then
                enableButtons(layout)
            end
        end
        if layout ~= nil then
            applyLayout(layout)
        end
        onFrameOpen(self, ...)
        if layout ~= nil and isActive() then
            restoreFocus()
        end
    end

    function page:update(dt)
        update(self, dt)
        if layout ~= nil and isActive() then
            if layout.pixelX ~= g_pixelSizeX or layout.pixelY ~= g_pixelSizeY then
                applyLayout(layout)
            end
            restoreFocus()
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
        draw(self, ...)
        if layout == nil or not isActive() or FocusManager.currentGui ~= self.name then
            return
        end
        local focused = FocusManager:getFocusedElement()
        local usingGamepad = g_inputBinding:getInputHelpMode() == GS_INPUT_HELP_MODE_GAMEPAD
        if canFocus(focused) and (keyboardNavigation or usingGamepad) then
            local left, bottom, right, top = focused:getBorders()
            drawOutlineRect(left, bottom, right - left, top - bottom,
                2 * g_pixelSizeX, 2 * g_pixelSizeY, 0.6, 0.8, 1, 1)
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

local function attach()
    local menu = g_gui.screenControllers[InGameMenu]
    local page = menu and menu.InGameMenuUsedPlus
    if page ~= nil and patchedPages[page] then
        return
    end
    local layout = page and captureLayout(page)
    if layout == nil then
        Logging.warning("[UsedPlus Enhanced UI] Could not identify a supported UsedPlus ESC menu tab")
        return
    end
    patchPage(menu, page, layout)
    patchedPages[page] = true
end

Mission00.onStartMission = Utils.appendedFunction(Mission00.onStartMission, function(mission)
    if g_gui == nil or g_dedicatedServer or not mission:getIsClient() then
        return
    end

    -- Wait until UsedPlus and other mission-start listeners have registered their pages.
    local startup = {}
    function startup:update()
        mission:removeUpdateable(self)
        attach()
    end
    mission:addUpdateable(startup)
end)
