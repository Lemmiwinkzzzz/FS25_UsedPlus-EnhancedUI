local function focusFarmlandActions(frame)
    if frame.selectedFarmland == nil or frame.contextActions == nil
        or g_inputBinding:getInputHelpMode() ~= GS_INPUT_HELP_MODE_GAMEPAD then
        return
    end

    local actions = InGameMenuMapFrame.ACTIONS
    local finance = frame.contextActions[actions.FINANCE_LAND]
    local lease = frame.contextActions[actions.LEASE_LAND]
    if not ((finance ~= nil and finance.isActive) or (lease ~= nil and lease.isActive)) then
        return
    end

    local list = frame.contextButtonListFarmland
    if list ~= nil and FocusManager.currentGui == frame.name then
        -- Use the map frame's deferred focus handoff so GIANTS handles navigation and Back.
        frame.elementToFocus = list
    end
end

if InGameMenuMapFrame ~= nil and InGameMenuMapFrame.setMapSelectionItem ~= nil and not g_dedicatedServer then
    InGameMenuMapFrame.setMapSelectionItem = Utils.appendedFunction(
        InGameMenuMapFrame.setMapSelectionItem, focusFarmlandActions)
end
