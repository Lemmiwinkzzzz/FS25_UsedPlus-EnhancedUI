-- Keep GIANTS' device bindings and focus manager. Its menu axis callback also tells
-- us whether the physical binding was analog, before it merges stick and D-pad input.
EnhancedNavigation = {}
local screens = setmetatable({}, {__mode = "k"})

local function active()
    if not g_gui then return end
    local listener = g_gui.currentListener
    if not listener then return end
    if screens[listener] then return screens[listener] end
    if listener == g_gui.currentGui and listener.target then return screens[listener.target.currentPage] end
end

local function isPad()
    return g_inputBinding:getInputHelpMode() == GS_INPUT_HELP_MODE_GAMEPAD
end

local function enabled(el)
    return el and el:getIsVisible() and not el:getIsDisabled() and el:canReceiveFocus()
end

local function move(s, dx, dy)
    local from = FocusManager:getFocusedElement()
    if not enabled(from) or not s.members[from] then
        for _, el in ipairs(s.controls) do
            if enabled(el) then FocusManager:setFocus(el); return end
        end
        return
    end
    local l, b, r, t = from:getBorders()
    local x, y = (l+r)/2, (b+t)/2
    local best, bestScore
    for _, el in ipairs(s.controls) do
        if el ~= from and enabled(el) then
            local l2,b2,r2,t2 = el:getBorders()
            local ex, ey = (l2+r2)/2, (b2+t2)/2
            local axial = dx ~= 0 and (ex-x)*dx/g_pixelSizeX or (ey-y)*dy/g_pixelSizeY
            local lateral = dx ~= 0 and math.abs(ey-y)/g_pixelSizeY or math.abs(ex-x)/g_pixelSizeX
            local overlap = dx ~= 0 and math.min(t,t2) > math.max(b,b2) or dx == 0 and math.min(r,r2) > math.max(l,l2)
            if axial > 1 and (overlap or lateral < axial*1.6) then
                local score = axial + lateral*2.2 + (overlap and 0 or 10000)
                if not bestScore or score < bestScore then best, bestScore = el, score end
            end
        end
    end
    if best then FocusManager:setFocus(best) end
end

local function cycle(el, sign)
    if el and (el.typeName or ""):lower() == "multitextoption" and enabled(el) then
        local count = #(el.texts or {})
        if count > 1 then el:setState(1+(el:getState()-1+sign)%count, true) end
        return true
    end
end

local function adjust(s, el, direction)
    if s.workshop then return s.dialog:stepSelection(el, direction) end
    if s.offer and el and (el.id or ""):match("^tier%a+Button$") then
        move(s, direction, 0) -- browsing an inspection quote must never order it
        return
    end
    local row = tonumber(((el and el.id) or ""):match("^assetBtn(%d+)$"))
    if row and s.dialog.eligibleAssets then
        local asset = s.dialog.eligibleAssets[(s.dialog.pageOffset or 0)+row]
        if asset and asset.selected ~= (direction > 0) then s.dialog:toggleAsset(row) end
    else
        cycle(el, direction)
    end
end

local function activate(s, el)
    if not enabled(el) or not s.members[el] then return end
    if el == s.dialog.upeLoanAmount and isPad() then EnhancedForms.openAmount(s.dialog)
    elseif not cycle(el, 1) then el:onFocusActivate() end
end

local function runButton(el)
    if el and el:getIsVisible() and not el:getIsDisabled() then el:onFocusActivate() end
end

local function process(s, action, value, analog)
    local pad = isPad()
    local el = FocusManager:getFocusedElement()
    local horizontal = action == InputAction.MENU_AXIS_LEFT_RIGHT
    local vertical = action == InputAction.MENU_AXIS_UP_DOWN
    if horizontal or vertical then
        if not pad and el == s.dialog.upeLoanAmount and el and el.forcePressed and horizontal then
            return true -- raw TextInput key events own the caret
        end
        if math.abs(value) < 0.45 then s.held[action] = nil; return true end
        local dir = value > 0 and 1 or -1
        local now = g_time or (g_currentMission and g_currentMission.time) or 0
        local held = s.held[action]
        if held and held.dir == dir and now < held.nextTime then return true end
        s.held[action] = {dir = dir, nextTime = now + (held and 160 or 360)}
        if s.keypad then
            if not analog or horizontal then move(s, horizontal and dir or 0, vertical and dir or 0) end
        elseif horizontal then
            if pad and analog then move(s, dir, 0) else adjust(s, el, dir) end
        elseif not (pad and analog) then move(s, 0, dir) end
        return true
    end
    if value == 0 then return false end
    if s.keypad then
        if action == InputAction.MENU_ACCEPT then
            if pad then activate(s, el) else s.dialog:apply() end
        elseif action == InputAction.MENU_CANCEL then
            if pad then s.dialog:apply() else s.dialog:erase() end
        elseif action == InputAction.MENU_ACTIVATE then
            if pad then s.dialog:erase() else activate(s, el) end
        elseif action == InputAction.MENU_BACK then s.dialog:cancel()
        else return false end
        return true
    end
    if s.workshop or s.offer then
        if action == InputAction.MENU_BACK then
            if s.workshop then s.dialog:leave() else runButton(s.dialog.cancelButton) end
            return true
        end
        if action == InputAction.MENU_ACTIVATE then runButton(s.secondary); return true end
        if pad and action == InputAction.MENU_CANCEL then runButton(s.primary); return true end
    end
    if s.page then
        if pad and action == InputAction.MENU_CANCEL then
            for _, info in ipairs(s.page:getMenuButtonInfo() or {}) do
                if info == s.page.btnTakeLoan and info.callback then info.callback(); break end
            end
            return true
        end
        if action == InputAction.MENU_ACCEPT then activate(s, el); return true end
        return false
    end
    if action == InputAction.MENU_ACCEPT then
        if not pad and s.primary and (Input.isKeyPressed(Input.KEY_lctrl) or Input.isKeyPressed(Input.KEY_rctrl)) then
            runButton(s.primary)
        elseif not pad and el and el == s.dialog.upeLoanAmount and el.forcePressed then
            el:setForcePressed(false)
            move(s, 1, 0)
        else activate(s, el) end
        return true
    end
    if pad and action == InputAction.MENU_CANCEL and s.primary then runButton(s.primary); return true end
    if not pad and action == InputAction.MENU_ACTIVATE and s.primary then activate(s, el); return true end
    return false
end

local function hint(s, pad, el)
    if s.keypad then return pad and "LS ↔  Move across     D-pad  Choose key     A  Enter digit" or "Arrows  Choose key     0–9  Type     Space  Enter digit" end
    if s.tank then
        if pad then return "Left stick left/right  Switch field     D-pad up/down  Move\nD-pad left/right  Change value     A  Select" end
        return "Tab / Shift+Tab  Focus     Up / Down  Move\nLeft / Right  Change value     Enter  Select"
    end
    if s.workshop or s.offer then
        local text = pad and "LS ↔  Focus across     D-pad ↕  Move" or "Tab / Shift+Tab  Focus     ↑↓  Move"
        local id = el and el.id or ""
        if s.workshop and (id:match("^repair_quickButton") or id:match("^tires_.*Button$") and el ~= s.primary and el ~= s.dialog.forms.tires.cancelButton) then
            text = text .. (pad and "     D-pad ↔  Change choice" or "     ←→  Change choice")
        elseif s.offer and id:match("^tier%a+Button$") then
            text = text .. (pad and "     D-pad ↔  Browse" or "     ←→  Browse")
        end
        return text .. (pad and "     A  Select" or "     Enter  Select")
    end
    if not s.primary and not s.page then return "" end
    local text = pad and "LS ↔  Move across     D-pad ↕  Move" or "Tab / Shift+Tab  Focus     ↑↓  Move"
    if not el or not s.members[el] then return text end
    local id = el.id or ""
    if el == s.dialog.upeLoanAmount then
        return text .. (pad and "     A  Edit amount" or "     ←→  Caret     0–9  Type")
    elseif (el.typeName or ""):lower() == "multitextoption" then
        return text .. (pad and "     D-pad ↔  Change value" or "     ←→  Change value")
    elseif id:match("^assetBtn%d+$") then
        return text .. (pad and "     D-pad ↔  Off / On     A  Toggle" or "     Enter  Toggle")
    end
    return text .. (pad and "     A  Select" or "     Enter  Select")
end

local function refresh(s)
    local pad, el = isPad(), FocusManager:getFocusedElement()
    if pad == s.pad and el == s.focus then return end
    local deviceChanged = s.pad ~= pad
    s.pad, s.focus = pad, el
    s.help = hint(s, pad, el)
    if s.hint then s.hint:setText(s.help) end
    if not deviceChanged then return end
    if s.page and s.page.btnTakeLoan then
        local binding = pad and InputAction.MENU_CANCEL or InputAction.MENU_EXTRA_1
        if s.page.btnTakeLoan.inputAction ~= binding then
            s.page.btnTakeLoan.inputAction = binding
            s.page:setMenuButtonInfoDirty()
        end
    elseif s.primary then
        if pad then
            s.primary.hideKeyboardGlyph = false
            s.primary:setInputAction("MENU_CANCEL")
            s.primary:setText(s.primaryText)
        else
            s.primary.hideKeyboardGlyph = true
            s.primary.inputActionName, s.primary.keyDisplayText = nil, nil
            s.primary.hasLoadedInputGlyph = false
            s.primary:setText("Ctrl+Enter  " .. s.primaryText)
        end
    end
    if s.keypad then
        s.dialog.upeApply:setInputAction(pad and "MENU_CANCEL" or "MENU_ACCEPT")
        s.dialog.upeErase:setInputAction(pad and "MENU_ACTIVATE" or "MENU_CANCEL")
    end
end

-- A flat tint and a single outline identify independent hit targets. Full-row
-- hit overlays keep their transparent fill so dynamic labels underneath stay legible.
local function dress(el)
    if el.upeDressed or not el.draw then return end
    local id = el.id or ""
    local discrete = (el.typeName or ""):lower() == "multitextoption"
    local hit = id:match("Row%d+Hit$") or id:match("^assetBtn%d+$") or id:match("^tier%a+Button$")
        or id:match("^repair_quickButton") or id == "tires_retreadButton"
        or id == "tires_normalButton" or id == "tires_qualityButton"
    local face = id:match("Btn$") or id:match("^upeDigit%d$") or id == "upeLoanAmount"
    if not (hit or face or discrete) then return end
    el.upeDressed = true
    local draw = el.draw
    function el:draw(...)
        local l,b,r,t = self:getBorders()
        local hot = self:getIsFocused() or self:getIsHighlighted()
        if face and id ~= "upeLoanAmount" and not id:match("^upeDigit%d$") then
            local red, green, blue = .052,.071,.061
            if id:find("Accept") or id == "paySelectedBtn" then red,green,blue = .039,.115,.071
            elseif id:find("Decline") or id:find("Cancel") then red,green,blue = .12,.058,.054 end
            local light = self:getIsDisabled() and .67 or hot and 1.5 or 1
            drawFilledRect(l,b,r-l,t-b,red*light,green*light,blue*light,1)
        end
        draw(self,...)
        local red,green,blue = .34,.42,.37
        if hot then red,green,blue = .66,.91,.02 end
        drawOutlineRect(l,b,r-l,t-b,g_pixelSizeX,g_pixelSizeY,red,green,blue,hit and .55 or .9)
    end
end

local function createScope(root, dialog, buttons, page)
    local list, members = {}, {}
    for _, el in ipairs(buttons) do
        -- MultiTextOptions contain implementation buttons, sometimes focusable.
        -- Their parent is one logical field.
        local parent, inner = el.parent, false
        while parent and parent ~= root do
            if (parent.typeName or ""):lower() == "multitextoption" then inner = true; break end
            parent = parent.parent
        end
        if not inner and not members[el] then
            table.insert(list, el)
            members[el] = true
            dress(el)
        end
    end
    local s = {root = root, dialog = dialog, page = page, controls = list, members = members, held = {}}
    screens[page or root] = s
    return s
end

function EnhancedNavigation.attach(root, dialog, layout, page)
    local s = createScope(root, dialog, layout.buttons, page)
    s.hint = root:getDescendantById("upeNavigationHint")
    if not page then
        s.offer = root.name == "UsedVehiclePreviewDialog"
        s.secondary = s.offer and dialog.inspectButton or nil
        s.primary = dialog.buyAsIsButton or dialog.confirmButton or dialog.acceptButton
        if root.name == "FluidPurchaseDialog" then
            s.tank, s.primary = true, dialog.purchaseButton
        end
        s.primaryText = s.primary and s.primary:getText()
    end
    return s
end

function EnhancedNavigation.attachWorkshop(root, dialog, controls)
    for _, el in ipairs(controls) do el:setHandleFocus(true) end
    local scope = createScope(root, dialog, controls)
    scope.workshop, scope.hint, scope.captions = true, dialog.workshopHint, {}
    local update = root.update
    function root:update(dt)
        update(self, dt)
        EnhancedNavigation.refresh(scope)
    end
    return scope
end

function EnhancedNavigation.workshopPage(scope, primary, secondary)
    scope.primary, scope.secondary = primary, secondary
    if primary then
        scope.captions[primary] = scope.captions[primary] or primary:getText()
        scope.primaryText = scope.captions[primary]
    end
    scope.pad = nil
    refresh(scope)
end

function EnhancedNavigation.attachKeypad(root, dialog)
    local controls = {}
    for _, key in ipairs({"1","2","3","4","5","6","7","8","9","0"}) do
        local btn = root:getDescendantById("upeDigit"..key)
        btn:setHandleFocus(true)
        table.insert(controls, btn)
    end
    local s = createScope(root, dialog, controls)
    s.keypad, s.hint = true, root:getDescendantById("upeKeypadHint")
    local draw = root.draw
    function root:draw(...)
        refresh(s)
        draw(self, ...)

    end
end

function EnhancedNavigation.refresh(s)
    if s and active() == s then refresh(s) end
end

-- GIANTS registers onMenuInput in enterMenuContext, passing the original
-- isAnalog flag from InputBinding. All other screens keep the original dispatch.
if Gui and Gui.onMenuInput and not g_dedicatedServer then
    local menuInput, release = Gui.onMenuInput, Gui.onReleaseMovement
    function Gui:onMenuInput(action, value, state, analog, ...)
        local s = active()
        if s and self.isInputListening and not self.frameInputHandled and process(s, action, value, analog) then
            self.frameInputHandled = true
            return
        end
        return menuInput(self, action, value, state, analog, ...)
    end
    function Gui:onReleaseMovement(action, ...)
        local s = active()
        if s then s.held[action] = nil end
        return release(self, action, ...)
    end
    local keyEvent = Gui.keyEvent
    function Gui:keyEvent(unicode, sym, modifier, isDown, ...)
        local s = active()
        if s then
            if sym == Input.KEY_tab and #s.controls > 0 then
                if isDown then
                    local dir = (Input.isKeyPressed(Input.KEY_lshift) or Input.isKeyPressed(Input.KEY_rshift)) and -1 or 1
                    local index = 0
                    for i, el in ipairs(s.controls) do if el == FocusManager:getFocusedElement() then index = i; break end end
                    for _ = 1, #s.controls do
                        index = 1+(index-1+dir)%#s.controls
                        if enabled(s.controls[index]) then FocusManager:setFocus(s.controls[index]); break end
                    end
                end
                return true
            elseif s.keypad and unicode and unicode >= 48 and unicode <= 57 then
                if isDown then s.dialog:enterDigit(string.char(unicode)) end
                return true
            end
        end
        return keyEvent(self, unicode, sym, modifier, isDown, ...)
    end
end
