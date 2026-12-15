-- Keep GIANTS' device bindings and focus manager. Its menu axis callback also tells
-- us whether the physical binding was analog, before it merges stick and D-pad input.
EnhancedNavigation = {}
local AXIS_DEAD_ZONE = 0.45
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
    return el and el:getIsVisible() and not el:getIsDisabled()
        and (not el.getIsActive or el:getIsActive()) and el:canReceiveFocus()
end

-- The tabs, presets and footer are distinct rows. Geometry alone can skip
-- the presets when a footer button is closer to the current column.
local function workshopMove(s, from, dx, dy)
    local row = s.rows[from]
    if not row or not enabled(from) then
        FocusManager:setFocus(s.tab)
        return
    end
    local left, _, right = from:getBorders()
    local best, rowGap, distance
    for _, el in ipairs(s.controls) do
        if el ~= from and enabled(el) then
            local delta = s.rows[el] - row
            local l, _, r = el:getBorders()
            local offset = (l+r-left-right)/2
            if (dx ~= 0 and delta == 0 and offset*dx > 0) or (dy ~= 0 and delta*dy < 0) then
                local gap, shift = math.abs(delta), math.abs(offset)
                if not best or gap < rowGap or (gap == rowGap and shift < distance) then
                    best, rowGap, distance = el, gap, shift
                end
            end
        end
    end
    if best then FocusManager:setFocus(best) end
end

local function move(s, dx, dy)
    local from = FocusManager:getFocusedElement()
    if s.workshop then return workshopMove(s, from, dx, dy) end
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
            if axial > 1 then
                local score = axial + lateral*2.2 + (overlap and 0 or 10000)
                    if lateral >= axial*1.6 and not overlap then score = score + 10000 end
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

local function adjust(s, el, direction, pad)
    -- The keyboard also uses the arrow keys to browse buttons. On a
    -- controller only the stick may leave the current field.
    if not pad and (s.workshop and s.rows[el] ~= 2 or
        s.offer and el and (el.id or ""):match("^tier%a+Button$")) then
        move(s, direction, 0)
        return
    end
    if not s.members[el] or not enabled(el) then return end
    if s.workshop then
        if s.rows[el] == 2 then s.dialog:stepSelection(el, direction) end
        return
    end
    local row = tonumber((el.id or ""):match("^assetBtn(%d+)$"))
    if row and s.dialog.eligibleAssets then
        local asset = s.dialog.eligibleAssets[(s.dialog.pageOffset or 0)+row]
        if asset and asset.selected ~= (direction > 0) then s.dialog:toggleAsset(row) end
    else
        cycle(el, direction)
    end
end

local function activate(s, el)
    if not enabled(el) or not s.members[el] then return end
    if el == s.dialog.upeLoanAmount and isPad() then
        if EnhancedForms.openAmount(s.dialog) == false then el:onFocusActivate() end
    elseif not cycle(el, 1) then el:onFocusActivate() end
end

local function runButton(el)
    if el and el:getIsVisible() and not el:getIsDisabled() and (not el.getIsActive or el:getIsActive()) then
        el:onFocusActivate()
    end
end

local function process(s, action, value, analog)
    local pad = isPad()
    local el = FocusManager:getFocusedElement()
    local horizontal = action == InputAction.MENU_AXIS_LEFT_RIGHT
    local vertical = action == InputAction.MENU_AXIS_UP_DOWN
    if horizontal or vertical then
        if not pad and el and (el == s.dialog.upeLoanAmount or el.upeNumberField) and el.forcePressed and horizontal then
            return true -- raw TextInput key events own the caret
        end
        if math.abs(value) < AXIS_DEAD_ZONE then s.held[action] = nil; return true end
        local dir = value > 0 and 1 or -1
        local now = g_time or (g_currentMission and g_currentMission.time) or 0
        local held = s.held[action]
        -- The stick, D-pad and keyboard share the same GIANTS axis actions.
        if held and (held.pad ~= pad or held.analog ~= analog) then held = nil end
        if held and held.dir == dir and now < held.nextTime then return true end
        s.held[action] = {dir = dir, pad = pad, analog = analog, nextTime = now + (held and 160 or 360)}
        if s.keypad or (pad and analog) then
            move(s, horizontal and dir or 0, vertical and dir or 0)
        elseif horizontal then
            adjust(s, el, dir, pad)
        elseif not pad then
            move(s, 0, dir)
        end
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
    if s.shortcuts and s.shortcuts[action] then
        runButton(s.shortcuts[action])
        return true
    end
    if s.workshop then
        if action == InputAction.MENU_PAGE_PREV or action == InputAction.MENU_PAGE_NEXT then
            s.dialog:changeTab(action == InputAction.MENU_PAGE_NEXT and 1 or -1)
            return true
        end
        if action == InputAction.MENU_BACK then
            s.dialog:leave()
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
        elseif not pad and el and (el == s.dialog.upeLoanAmount or el.upeNumberField) and el.forcePressed then
            el:setForcePressed(false)
            move(s, 1, 0)
        else activate(s, el) end
        return true
    end
    if pad and action == InputAction.MENU_CANCEL and s.primary then runButton(s.primary); return true end
    return false
end

-- A named keycap identifies a physical gesture (the two menu axes merge stick
-- and D-pad bindings). For logical actions use FS25's active binding symbols.
local function hints(s, pad, el)
    local prompts = {}
    local function add(key, label, action)
        local prompt = {key = key, label = label}
        if action and not pad and g_inputDisplayManager and g_inputDisplayManager.getKeyboardInputActionKey then
            prompt.key = g_inputDisplayManager:getKeyboardInputActionKey(action, Binding.AXIS_COMPONENT.POSITIVE) or key
        elseif action and g_inputDisplayManager and g_inputDisplayManager.getControllerSymbolOverlays then
            local symbols = g_inputDisplayManager:getControllerSymbolOverlays(InputAction[action], nil, "", false)
            if symbols then
                if pad and symbols.buttons and #symbols.buttons > 0 then
                    prompt.icons = {}
                    for i, icon in ipairs(symbols.buttons) do
                        if i > 1 then
                            local combo = symbols.separators[i-1] == InputHelpElement.SEPARATOR.COMBO_INPUT
                            table.insert(prompt.icons, combo and g_inputDisplayManager:getPlusOverlay() or g_inputDisplayManager:getOrOverlay())
                        end
                        table.insert(prompt.icons, icon)
                    end
                elseif not pad and symbols.keys and #symbols.keys > 0 then
                    prompt.key = table.concat(symbols.keys, "+")
                end
            end
        end
        table.insert(prompts, prompt)
    end
    if s.keypad then
        add(pad and "D-pad" or "Arrows", "Choose key")
        if not pad then
            add("Tab / Shift+Tab", "Focus")
            add(s.dialog.spec and s.dialog.spec.decimal and "0–9 / ." or "0–9", "Type")
        end
        add(pad and "Accept" or "Activate", "Enter digit", pad and "MENU_ACCEPT" or "MENU_ACTIVATE")
        return prompts
    end
    if #s.controls <= 1 and not s.workshop and not s.page then return prompts end
    if s.workshop and s.multipleTabs then
        add("Previous", "Prev tab", "MENU_PAGE_PREV")
        add("Next", "Next tab", "MENU_PAGE_NEXT")
    end
    if s.portfolio then
        add("Previous", "Previous vehicle", "MENU_PAGE_PREV")
        add("Next", "Next vehicle", "MENU_PAGE_NEXT")
    end
    add(pad and "LS" or "Tab / Shift+Tab", pad and "Move focus" or "Focus")
    if not pad and not s.footerOnly then add("Up/Down", "Move") end
    local id = el and el.id or ""
    local selectLabel = "Select"
    if el and (el.typeName or ""):lower() == "multitextoption" then
        add(pad and "D-pad L/R" or "Left/Right", "Change value")
    elseif s.workshop and s.rows[el] == 2 then
        add(pad and "D-pad L/R" or "Left/Right", "Change choice")
    elseif not pad and s.workshop then
        add("Left/Right", "Move")
    elseif not pad and s.offer and id:match("^tier%a+Button$") then
        add("Left/Right", "Browse")
    elseif el and (el == s.dialog.upeLoanAmount or el.upeNumberField) then
        if not pad then
            add("Left/Right", "Caret")
            add("0–9", "Type")
            return prompts
        end
        selectLabel = el.upeNumberField and "Edit number" or "Edit amount"
    elseif id:match("^assetBtn%d+$") then
        add(pad and "D-pad L/R" or "Left/Right", "Off / On")
        selectLabel = "Toggle"
    end
    if el and s.members[el] then add("Accept", selectLabel, "MENU_ACCEPT") end
    return prompts
end

local keycap
local lime = {0.68, 0.92, 0, 1}
local function arrangeHints(s, prompts, available)
    if not keycap then
        keycap = ButtonOverlay.new()
        keycap:setColor(lime[1], lime[2], lime[3], 1, 0.012, 0.025, 0.009, 1)
    end

    local size = EnhancedButtonText.size()
    local height = size / .74
    local unit = height / g_screenAspectRatio
    local gap, lineHeight = unit * .65, height * 1.12
    setTextBold(false)

    local rows = {{width = 0}}
    for i, prompt in ipairs(prompts) do
        local glyphWidth = prompt.icons and (#prompt.icons + (#prompt.icons-1)*.1)*unit
            or keycap:getButtonWidth(prompt.key, height)
        setTextBold(true)
        local width = glyphWidth + unit*.22 + getTextWidth(size,prompt.label)
        setTextBold(false)
        local row = rows[#rows]
        if #row > 0 and (row.width + gap + width > available or s.tank and i == 3) then
            row = {width = 0}
            table.insert(rows, row)
        end
        local offset = #row > 0 and row.width + gap or 0
        table.insert(row, {prompt=prompt, offset=offset, glyphWidth=glyphWidth})
        row.width = offset + width
    end
    return rows, height, lineHeight, unit, size
end

-- Reserve enough space for any focus target. Moving focus must not move
-- the controls. Measure only when a dialog opens or display/input settings change.
function EnhancedNavigation.fitFooter(layout, scale, limit)
    local s, slot = screens[layout.root], layout.hint
    if not s or not slot then return scale, 0 end
    local pad, sets = isPad(), {}
    for _, el in ipairs(s.controls) do
        local prompts = hints(s, pad, el)
        if #prompts > 0 then table.insert(sets, prompts) end
    end
    local required = 0
    -- A taller footer can reduce dialog width and force another wrap.
    -- Each pass adds at least one row or stops.
    while true do
        local width = slot.width * scale * g_pixelSizeX
        local previous = required
        for _, prompts in ipairs(sets) do
            local rows, height, step = arrangeHints(s, prompts, width)
            required = math.max(required, height + (#rows-1)*step)
        end
        if required == previous or required <= slot.height * scale * g_pixelSizeY then break end
        local fit = (limit-required) / ((layout.height-slot.height)*g_pixelSizeY)
        if fit <= 0 or fit >= scale then break end
        scale = fit
    end
    return scale, math.max(0, required-slot.height*scale*g_pixelSizeY)
end

-- Used by both the dialog footer slots and the dashboard's native menu bar.
function EnhancedNavigation.drawHints(s, left, bottom, right, top)
    if not s.prompts or #s.prompts == 0 or top <= bottom then return end
    setTextAlignment(RenderText.ALIGN_LEFT)
    local rows, height, lineHeight, unit, size = arrangeHints(s, s.prompts, right-left)
    if s.page and (#rows > 1 or rows[1].width > right-left) then
        -- When native actions fill the bottom bar, keep the legend immediately above it.
        bottom, right = top, 1-left
        rows = arrangeHints(s, s.prompts, right-left)
        top = bottom + #rows*lineHeight
        drawFilledRect(left,bottom,right-left,top-bottom,.055,.08,.07,1)
    end
    -- Only the gaps between rows take up extra space.
    local span = (#rows-1)*lineHeight
    local y = math.max(bottom, (bottom+top-height-span)/2) + span
    for _, row in ipairs(rows) do
        local origin = s.keypad and left + math.max(0,(right-left-row.width)/2) or left
        for _, item in ipairs(row) do
            local prompt = item.prompt
            local x = origin + item.offset
            if prompt.icons then
                for i, icon in ipairs(prompt.icons) do
                    icon:renderCustom(x+(i-1)*unit*1.1,y,unit,height,lime[1],lime[2],lime[3],1)
                end
            else
                keycap:renderButton(prompt.key,x,y,height,true)
            end
            setTextColor(1,1,1,1)
            setTextVerticalAlignment(RenderText.VERTICAL_ALIGN_MIDDLE)
            setTextBold(true)
            renderText(x+item.glyphWidth+unit*.22,y+height*.5,size,prompt.label)
            setTextBold(false)
            setTextVerticalAlignment(RenderText.VERTICAL_ALIGN_BASELINE)
        end
        y = y-lineHeight
    end
end

if addModEventListener and not g_dedicatedServer then
    local listener = {}
    function listener:invalidate()
        for _, scope in pairs(screens) do scope.pad = nil end
    end
    function listener:loadMap()
        g_messageCenter:subscribe(MessageType.INPUT_BINDINGS_CHANGED, self.invalidate, self)
        g_messageCenter:subscribe(MessageType.INPUT_DEVICES_CHANGED, self.invalidate, self)
    end
    function listener:deleteMap()
        g_messageCenter:unsubscribeAll(self)
        if keycap then keycap:delete(); keycap = nil end
    end
    addModEventListener(listener)
end

local function attachHint(s, hint)
    if not hint then return end
    local draw = hint.draw
    function hint:draw(...)
        draw(self, ...)
        local left,bottom,right,top = self:getBorders()
        EnhancedNavigation.drawHints(s,left,bottom,right,top)
    end
end

local function refresh(s)
    local pad, el = isPad(), FocusManager:getFocusedElement()
    if pad == s.pad and el == s.focus then return end
    local deviceChanged = s.pad ~= pad
    s.pad, s.focus = pad, el
    s.prompts = hints(s, pad, el)
    if not deviceChanged then return end
    if s.workshop and s.back then
        s.back.hideKeyboardGlyph = false
        s.back:setInputAction("MENU_BACK")
    end
    if s.workshop and s.secondary then
        s.secondary.hideKeyboardGlyph = false
        s.secondary:setInputAction("MENU_ACTIVATE")
    end
    if s.page and s.page.btnTakeLoan then
        local binding = pad and InputAction.MENU_CANCEL or InputAction.MENU_EXTRA_1
        if s.page.btnTakeLoan.inputAction ~= binding then
            s.page.btnTakeLoan.inputAction = binding
            s.page:setMenuButtonInfoDirty()
        end
    elseif s.primary then
        local button = s.primary
        if not button.upeChordGlyph then
            local loadGlyph = button.loadInputGlyph
            function button:loadInputGlyph(...)
                loadGlyph(self, ...)
                local key = self.keyDisplayText
                if self.inputActionName == "MENU_ACCEPT" and self.keyOverlay and key and not key:match("^Ctrl%+") then
                    self.keyDisplayText = "Ctrl+" .. key
                    self.keyGlyphSize[1] = self.keyOverlay:getButtonWidth(self.keyDisplayText, self.keyGlyphSize[2])
                    self.keyGlyphOffsetX = self.keyGlyphSize[1] - self.iconSize[1]
                end
            end
            button.upeChordGlyph = true
        end
        button.hideKeyboardGlyph = false
        button:setInputAction(pad and "MENU_CANCEL" or "MENU_ACCEPT")
    end
    for _, target in pairs(s.shortcuts or {}) do
        target.hideKeyboardGlyph = false
        target:setInputAction(target.inputActionName)
    end
    if s.keypad then
        s.dialog.upeBack:setInputAction("MENU_BACK")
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
    local face = id:match("Btn$") or id:match("^upeDigit%d$") or id == "upeLoanAmount" or id == "upeDecimal"
    if not (hit or face or discrete) then return end
    el.upeDressed = true
    local draw = el.draw
    function el:draw(...)
        local l,b,r,t = self:getBorders()
        local hot = self:getIsFocused() or self:getIsHighlighted()
        if face and id ~= "upeLoanAmount" and id ~= "upeDecimal" and not id:match("^upeDigit%d$") then
            local red, green, blue = .052,.071,.061
            if id:find("Accept") or id == "paySelectedBtn" then red,green,blue = .039,.115,.071
            elseif id:find("Decline") or id:find("Cancel") then red,green,blue = .12,.058,.054 end
            local light = self:getIsDisabled() and .67 or hot and 1.5 or 1
            drawFilledRect(l,b,r-l,t-b,red*light,green*light,blue*light,1)
        end
        draw(self,...)
        if hot and not self:getIsDisabled() then
            EnhancedStyle.focusOutline(self)
        else
            drawOutlineRect(l,b,r-l,t-b,g_pixelSizeX,g_pixelSizeY,.34,.42,.37,hit and .55 or .9)
        end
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
            EnhancedForms.bindNumberField(el)
            dress(el)
        end
    end
    local s = {root = root, dialog = dialog, page = page, controls = list, members = members, held = {}}
    screens[page or root] = s
    return s
end

function EnhancedNavigation.attach(root, dialog, layout, page)
    local s = createScope(root, dialog, layout.buttons, page)
    attachHint(s, root:getDescendantById("upeNavigationHint"))
    if not page then
        s.offer = root.name == "UsedVehiclePreviewDialog"
        s.shortcuts, s.footerOnly = {}, true
        for _, button in ipairs(s.controls) do
            local footer = button.parent and button.parent.name == "upeFooterActions"
            if not footer then s.footerOnly = false end
            local pager = root.name == "VehiclePortfolioDialog" and (button.id == "prevButton" or button.id == "nextButton")
            if footer or pager then
                local action = button.inputActionName
                if pager then s.portfolio = true end
                if action == "MENU_CANCEL" then
                    s.primary = button
                elseif action and InputAction[action] then
                    s.shortcuts[InputAction[action]] = button
                end
            end
        end
        if root.name == "FluidPurchaseDialog" then
            s.tank, s.primary = true, dialog.purchaseButton
        end
    end
    return s
end

function EnhancedNavigation.attachWorkshop(root, dialog, controls)
    for _, el in ipairs(controls) do el:setHandleFocus(true) end
    local scope = createScope(root, dialog, controls)
    scope.workshop, scope.rows = true, {}
    root.upeWorkshopScope = scope
    for _, el in ipairs(scope.controls) do
        scope.rows[el] = el.upeWorkshopSlot and 3 or el.id:match("Tab$") and 1 or 2
    end
    attachHint(scope, dialog.workshopHint)
    local update = root.update
    function root:update(dt)
        update(self, dt)
        if active() == scope and FocusManager.currentGui == root.name and scope.tab then
            local el = FocusManager:getFocusedElement()
            if not scope.members[el] or not enabled(el) then FocusManager:setFocus(scope.tab) end
            refresh(scope)
        end
    end
    return scope
end

-- A release can go to a different listener while a dialog is closed.
function EnhancedNavigation.reset(scope)
    scope.held = {}
    scope.pad = nil
end

function EnhancedNavigation.workshopPage(scope, primary, secondary, back, tab)
    scope.primary, scope.secondary, scope.back, scope.tab = primary, secondary, back, tab
    scope.multipleTabs = false
    for _, el in ipairs(scope.controls) do
        if scope.rows[el] == 1 and el ~= tab and enabled(el) then scope.multipleTabs = true; break end
    end
    if FocusManager.currentGui == scope.root.name then FocusManager:setFocus(tab) end
    EnhancedNavigation.reset(scope)
    refresh(scope)
end

function EnhancedNavigation.attachKeypad(root, dialog)
    local controls = {}
    for _, key in ipairs({"1","2","3","4","5","6","7","8","9","0"}) do
        local btn = root:getDescendantById("upeDigit"..key)
        btn:setHandleFocus(true)
        table.insert(controls, btn)
    end
    local decimal = root:getDescendantById("upeDecimal")
    if decimal then table.insert(controls, decimal) end
    local s = createScope(root, dialog, controls)
    s.keypad = true
    attachHint(s, root:getDescendantById("upeKeypadHint"))
    local draw = root.draw
    function root:draw(...)
        refresh(s)
        draw(self, ...)
    end
    return s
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
        if s and analog and (action == InputAction.MENU_AXIS_LEFT_RIGHT or
            action == InputAction.MENU_AXIS_UP_DOWN) and isPad() then
            -- The keypad uses the D-pad exclusively. Ignore stick input here
            -- without consuming a digit or a D-pad press in the same frame.
            if s.keypad then return end
            if math.abs(value) < AXIS_DEAD_ZONE then
                if s.held[action] and s.held[action].analog then s.held[action] = nil end
                return
            end
        end
        if s and self.isInputListening and not self.frameInputHandled
            and (self.frameInputTarget == nil or self.frameInputTarget == self.currentListener)
            and process(s, action, value, analog) then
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
            elseif s.keypad and unicode and ((unicode >= 48 and unicode <= 57)
                or (unicode == 46 and s.dialog.spec and s.dialog.spec.decimal)) then
                if isDown then s.dialog:enterDigit(string.char(unicode)) end
                return true
            end
        end
        return keyEvent(self, unicode, sym, modifier, isDown, ...)
    end
end
