local FOCUS_RETRY_MS = 250
local pendingFocus = setmetatable({}, {__mode = "k"})
local loggedFocus = setmetatable({}, {__mode = "k"})

local function activeMap()
    local screen = g_gui and g_gui.currentGui
    if screen ~= nil and g_gui.currentListener == screen and screen.target ~= nil then
        return screen.target.currentPage
    end
end

local function isGamepad()
    return g_inputBinding:getInputHelpMode() == GS_INPUT_HELP_MODE_GAMEPAD
end

local function actionList(frame, box)
    if box == frame.contextBoxFarmland then
        return frame.contextButtonListFarmland or box:getDescendantById("contextButtonListFarmland")
    elseif box == frame.contextBoxPlayer then
        return frame.contextButtonListPlayer or box:getDescendantById("contextButtonListPlayer")
    elseif box == frame.contextBox then
        return frame.contextButtonList or box:getDescendantById("contextButtonList")
    end
end

local function containsFocus(list)
    local focused = FocusManager:getFocusedElement()
    if focused == nil or not focused:getIsFocused() then
        return false
    end
    while focused ~= nil do
        if focused == list then
            return true
        end
        focused = focused.parent
    end
    return false
end

local function focusActionList(frame, list)
    if list == nil or not list:getIsVisible() or not list:canReceiveFocus() then
        return false
    end

    local owner = list.target
    if owner ~= frame or owner.name == nil then
        return false
    end
    if FocusManager.currentGui ~= owner.name then
        -- The native focus manager accepts controls only in their owning GUI.
        FocusManager:setGui(owner.name)
    end
    if not containsFocus(list) then
        FocusManager:setFocus(list)
    end
    if not containsFocus(list) then
        return false
    end
    if not loggedFocus[frame] then
        Logging.info("[UsedPlus Enhanced UI] Controller focus moved to map actions (%s)", list.id or list.name or "context list")
        loggedFocus[frame] = true
    end
    return true
end

local function queueFocus(frame, box)
    if box == nil or not isGamepad() or activeMap() ~= frame then
        return
    end
    local list = actionList(frame, box)
    if list ~= nil then
        pendingFocus[frame] = {list = list, remaining = FOCUS_RETRY_MS}
        focusActionList(frame, list)
    end
end

local function afterMapSelection(frame, hotspot)
    if hotspot == nil then
        pendingFocus[frame] = nil
        return
    end
    local box = frame.selectedFarmland ~= nil and frame.contextBoxFarmland or frame.currentContextBox
    queueFocus(frame, box)
end

local function afterMapUpdate(frame, dt)
    local pending = pendingFocus[frame]
    if pending == nil then
        return
    end
    pending.remaining = pending.remaining - dt
    if activeMap() ~= frame or not isGamepad()
        or focusActionList(frame, pending.list) or pending.remaining <= 0 then
        pendingFocus[frame] = nil
    end
end

if InGameMenuMapFrame ~= nil and InGameMenuMapFrame.setMapSelectionItem ~= nil and not g_dedicatedServer then
    InGameMenuMapFrame.setMapSelectionItem = Utils.appendedFunction(InGameMenuMapFrame.setMapSelectionItem, afterMapSelection)
    InGameMenuMapFrame.update = Utils.appendedFunction(InGameMenuMapFrame.update, afterMapUpdate)

    if InGameMenuMapUtil ~= nil and InGameMenuMapUtil.showContextBox ~= nil then
        InGameMenuMapUtil.showContextBox = Utils.appendedFunction(InGameMenuMapUtil.showContextBox, function(box)
            local frame = activeMap()
            if frame ~= nil then
                queueFocus(frame, box)
            end
        end)
    end
end
