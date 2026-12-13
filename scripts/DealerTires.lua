-- UsedPlus clones this button into the workshop, owned-vehicle configuration,
-- and supported workshop integrations. Its shipped shortcut has only a keyboard binding.
if Gui == nil or not Gui.update or not Gui.onMenuInput or g_dedicatedServer then return end

local tiresAction, bumperAction = "USEDPLUS_TIRES", "MENU_PAGE_NEXT"
local button, eventId, context, lastMode, padNeedsBumper

local shopActions = {usedPlusInspectButton="MENU_EXTRA_1", usedPlusSearchButton="MENU_EXTRA_1",
    usedPlusFinanceButton="MENU_EXTRA_2"}
local deviceModes = setmetatable({}, {__mode="k"})

local function shopOwner(gui)
    local root = gui.currentListener
    return root and (root.target or root)
end

-- These controls are cloned from Buy or Repair. Reload the glyph for the
-- UsedPlus action and dispatch to the currently visible clone's click handler.
local function freeAction(btn, name)
    for _, other in ipairs(btn.parent.elements) do
        if other ~= btn and other.inputActionName == name and other:getIsVisible() then return false end
    end
    return true
end

local repaintActions = {"MENU_EXTRA_2", "MENU_ACTIVATE", "MENU_EXTRA_1"}
local function styleButton(btn)
    EnhancedStyle.bind(btn,true)
    if btn.getTextOffset then EnhancedButtonText.center(btn) end
end

local function refreshShop(owner, mode)
    if not owner or not (owner.usedPlusInspectButton or owner.usedPlusSearchButton or owner.usedPlusFinanceButton or owner.usedPlusRepaintButton) then return end
    for id, action in pairs(shopActions) do
        local btn = owner[id]
        if btn and InputAction[action] and btn:getIsVisible() and (deviceModes[btn] ~= mode or btn.inputActionName ~= action) then
            styleButton(btn)
            btn.hideKeyboardGlyph = false
            btn:setInputAction(action)
            deviceModes[btn] = mode
        end
    end
    local repaint = owner.usedPlusRepaintButton
    if repaint and repaint:getIsVisible() then
        for _, action in ipairs(repaintActions) do
            if InputAction[action] and freeAction(repaint, action) then
                if repaint.inputActionName ~= action or deviceModes[repaint] ~= mode then
                    styleButton(repaint)
                    repaint.hideKeyboardGlyph = false
                    repaint:setInputAction(action)
                    deviceModes[repaint] = mode
                end
                break
            end
        end
    end
end

local function visibleButton(gui)
    local root = gui.currentListener
    if not root then return end
    local owner = root.target
    local btn = (owner and owner.usedPlusTiresButton) or root.usedPlusTiresButton
    if btn and btn:getIsVisible() then return btn, owner or root end
end

local function bumperFree(btn, owner)
    if owner.pageSelector and owner.pageSelector:getIsVisible() then return false end
    for _, sibling in ipairs(btn.parent.elements) do
        if sibling ~= btn and sibling.inputActionName == bumperAction and sibling:getIsVisible() then return false end
    end
    return true
end

local function hasTiresPadBinding()
    if g_inputDisplayManager and g_inputDisplayManager.getFirstBindingAxisAndDeviceForActionName then
        local axis = g_inputDisplayManager:getFirstBindingAxisAndDeviceForActionName(tiresAction, nil, true)
        return axis ~= nil and axis ~= ""
    end
    local action = g_inputBinding.nameActions and g_inputBinding.nameActions[tiresAction]
    if action and action.getBindings then
        for _, binding in ipairs(action:getBindings() or {}) do
            if binding.isActive and binding.isGamepad then return true end
        end
    end
    return false
end

local function shortcut(btn, owner, mode)
    if mode ~= lastMode then
        lastMode, padNeedsBumper = mode, false
        if mode == GS_INPUT_HELP_MODE_GAMEPAD and InputAction[bumperAction] then
            padNeedsBumper = not hasTiresPadBinding()
        end
    end
    return padNeedsBumper and bumperFree(btn, owner) and bumperAction or tiresAction
end

local function activate(gui, value)
    local btn = visibleButton(gui)
    if not btn or btn ~= button or value == 0 or not gui.isInputListening or gui.frameInputHandled
        or not btn:getIsActive() then return false end
    gui.frameInputHandled = true
    btn:onFocusActivate() -- same callback as clicking this dealer's Tires button
    return true
end

local update = Gui.update
function Gui:update(...)
    update(self, ...)
    refreshShop(shopOwner(self), g_inputBinding:getInputHelpMode())
    local btn, owner = visibleButton(self)
    local activeContext = btn and (g_inputBinding.getContextName and g_inputBinding:getContextName() or self.currentListener)
    if btn ~= button or context ~= activeContext then
        if eventId then g_inputBinding:removeActionEvent(eventId) end
        eventId, lastMode, button, context = nil, nil, btn, activeContext
        if btn and InputAction[tiresAction] and not (self.actionEventIds or {})[tiresAction] then
            local _, id = g_inputBinding:registerActionEvent(tiresAction, self, function(gui, _, value)
                activate(gui, value)
            end, false, true, false, true)
            eventId = id
            if id then g_inputBinding:setActionEventTextVisibility(id, false) end
        end
    end
    if btn then
        local refresh = lastMode == nil
        local wanted = shortcut(btn, owner, g_inputBinding:getInputHelpMode())
        if refresh or btn.inputActionName ~= wanted then
            styleButton(btn)
            btn.hideKeyboardGlyph = false
            btn:setInputAction(wanted)
        end
    end
end

local menuInput = Gui.onMenuInput
function Gui:onMenuInput(action, value, ...)
    if button and (action == tiresAction or action == bumperAction) then
        local btn, owner = visibleButton(self)
        local mode = g_inputBinding:getInputHelpMode()
        if btn == button and (action == tiresAction or shortcut(btn, owner, mode) == bumperAction)
            and activate(self, value) then return end
    end
    if value ~= 0 and self.isInputListening and not self.frameInputHandled and
        (action == InputAction.MENU_EXTRA_1 or action == InputAction.MENU_EXTRA_2 or action == InputAction.MENU_ACTIVATE) then
        local owner = shopOwner(self)
        local repaint = owner and owner.usedPlusRepaintButton
        if repaint and repaint:getIsActive() and repaint.inputActionName == action and freeAction(repaint, action) then
            self.frameInputHandled = true
            repaint:onFocusActivate()
            return
        end
        for id, name in pairs(shopActions) do
            local btn = owner and owner[id]
            if btn and action == InputAction[name] and btn:getIsActive() then
                -- Another integration can occupy this key. Let the host arbitrate
                -- a shared binding instead of invoking a different dealer action.
                if not freeAction(btn, name) then return menuInput(self, action, value, ...) end
                self.frameInputHandled = true
                btn:onFocusActivate()
                return
            end
        end
    end
    return menuInput(self, action, value, ...)
end

if addModEventListener then
    local listener = {}
    function listener:invalidate()
        lastMode = nil
        deviceModes = setmetatable({}, {__mode="k"})
    end
    function listener:loadMap()
        g_messageCenter:subscribe(MessageType.INPUT_BINDINGS_CHANGED, self.invalidate, self)
        g_messageCenter:subscribe(MessageType.INPUT_DEVICES_CHANGED, self.invalidate, self)
    end
    function listener:deleteMap()
        g_messageCenter:unsubscribeAll(self)
        self:invalidate()
    end
    addModEventListener(listener)
end
