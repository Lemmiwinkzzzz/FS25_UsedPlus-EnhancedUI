EnhancedForms = {}
local directory = g_currentModDirectory
local keypadName = "UsedPlusEnhancedAmount"
local minimum = 1000

-- Accept whole currency units and ordinary thousands separators. Reject partial
-- numbers and decimals instead of silently changing the amount the player typed.
local function amountValue(raw, maximum)
    local s = tostring(raw or ""):match("^%s*%$?%s*(.-)%s*$")
    if s:find(",", 1, true) then
        local head, tail = s:match("^(%d%d?%d?)(,.*)$")
        if not head or #tail % 4 ~= 0 or tail:gsub(",%d%d%d", "") ~= "" then return nil end
        s = s:gsub(",", "")
    end
    if not s:match("^%d+$") or #s > 12 then return nil end
    local n = tonumber(s)
    if n >= minimum and n <= (maximum or 0) then return n end
end
EnhancedForms.amountValue = amountValue

local function setAmount(dialog, raw)
    dialog.upeAmountRaw = raw
    dialog.loanAmount = amountValue(raw, dialog.maxLoanAmount) or 0
    dialog:calculatePayments()
    dialog:updateDisplay()
end

-- The upstream dialog has no hard credit-score cutoff. Explain the limit that
-- it actually calculated, including the effects of collateral and existing debt.
local function loanReason(dialog, raw)
    local limit = dialog.maxLoanAmount or 0
    local function money(n) return g_i18n:formatMoney(n, 0, true, true) end
    if not dialog.selectedCollateral or #dialog.selectedCollateral == 0 then
        if dialog.eligibleAssets and #dialog.eligibleAssets == 0 then return g_i18n:getText("upeui_noAssets") end
        return nil -- UsedPlus already shows the select-collateral instruction.
    end
    if limit < minimum then
        if dialog.isCreditSystemEnabled and dialog.isCreditSystemEnabled() and dialog.creditMultiplier then
            local key = (dialog.existingDebt or 0) > 0 and "upeui_creditDebtLimit" or "upeui_creditLimit"
            return string.format(g_i18n:getText(key), dialog.creditMultiplier*100, money(minimum))
        end
        return string.format(g_i18n:getText("upeui_capacity"), money(minimum))
    end
    if not amountValue(raw, limit) then
        return string.format(g_i18n:getText("upeui_amountRange"), money(minimum), money(limit))
    end
end

local function installLoan(root, dialog)
    local field = root:getDescendantById("upeLoanAmount")
    if not field or not dialog.populateLoanAmountOptions or not dialog.calculatePayments then return end
    dialog.upeLoanAmount = field
    dialog.upeLimitLabel = root:getDescendantById("upeMaxLoanLabel")
    local notice = root:getDescendantById("upeLoanNotice")
    local reason = root:getDescendantById("upeLoanReason")
    local populate, display, setFarm = dialog.populateLoanAmountOptions, dialog.updateDisplay, dialog.setFarmId
    function dialog:setFarmId(...)
        self.upeAmountRaw = nil
        return setFarm(self, ...)
    end
    function dialog:populateLoanAmountOptions(...)
        populate(self, ...)
        if self.upeAmountRaw ~= nil then
            self.loanAmount = amountValue(self.upeAmountRaw, self.maxLoanAmount) or 0
        end
    end
    function dialog:updateDisplay(...)
        display(self, ...)
        local raw = self.upeAmountRaw or tostring(self.loanAmount or 0)
        if field:getText() ~= raw then field:setText(raw) end
        if self.acceptButton and not amountValue(raw, self.maxLoanAmount) then
            self.acceptButton:setDisabled(true)
        end
        if notice and reason then
            local message = loanReason(self, raw)
            notice:setVisible(message ~= nil)
            if message then reason:setText(message) end
        end
    end
    field.onTextChangedCallback = function(owner, _, raw) setAmount(owner, raw) end
    field:setHandleFocus(true)
end

local function installLease(root, dialog)
    local selector = dialog.modeSelector
    if not selector or not dialog.onModeChanged or not dialog.isModeAvailable or not dialog.confirmButton then return end
    local change, available, confirm = dialog.onModeChanged, dialog.isModeAvailable, dialog.onConfirmPurchase
    -- Replace the cached XML callback as well as the instance method.
    function dialog:onModeChanged(...)
        if selector:getState() == 3 and self.itemType ~= "placeable" and self.leaseSystemEnabled and self.canLease == false then
            self.currentMode = 3
            self:updateSectionVisibility()
            self:updateDisplay()
            return
        end
        return change(self, ...)
    end
    selector.onClickCallback = dialog.onModeChanged
    function dialog:isModeAvailable(...)
        -- Some UsedPlus releases change the controller mode but query the older
        -- PurchaseContext mode for eligibility. Ask about the mode being displayed.
        if self.context and self.currentMode then self.context.currentMode = self.currentMode end
        local ok, warning = available(self, ...)
        if self.currentMode == 3 and (self.canLease == false or self.leaseSystemEnabled == false) then
            return false, warning
        end
        return ok, warning
    end
    function dialog:onConfirmPurchase(...)
        if not self:isModeAvailable() or self.confirmButton:getIsDisabled() then return end
        return confirm(self, ...)
    end
    dialog.confirmButton.onClickCallback = dialog.onConfirmPurchase
end

local keypad
function EnhancedForms.openNumber(spec)
    if g_inputBinding:getInputHelpMode() ~= GS_INPUT_HELP_MODE_GAMEPAD then return false end
    if keypad == nil or not g_gui.guis[keypadName] then
        local class = {}
        local mt = Class(class, MessageDialog)
        function class:enterDigit(digit)
            if digit == "." and (not self.spec.decimal or (not self.replace and self.raw:find(".",1,true))) then return end
            if self.replace then self.raw = "" end
            self.replace = false
            if #self.raw < (self.spec.maxCharacters or 12) then self.raw = self.raw .. digit end
            self:refresh()
        end
        for number = 0, 9 do
            local digit = tostring(number)
            class["onDigit" .. digit] = function(self) self:enterDigit(digit) end
        end
        function class:onDecimal() self:enterDigit(".") end
        function class:erase()
            self.raw = self.replace and "" or self.raw:sub(1, -2)
            self.replace = false
            self:refresh()
        end
        function class:refresh()
            self.upeReadout:setText(self.raw)
            self.upeApply:setDisabled(not self.spec.valid(self.raw))
        end
        function class:apply()
            if self.spec and self.spec.valid(self.raw) then
                local commit, raw = self.spec.commit, self.raw
                self:close()
                commit(raw)
            end
        end
        function class:cancel() self:close() end
        function class:onOpen()
            EnhancedNavigation.reset(self.navigation)
            MessageDialog.onOpen(self)
            self:refresh()
            FocusManager:setFocus(self.upeDigit1)
        end
        function class:onClose()
            MessageDialog.onClose(self)
            self.spec = nil
        end
        keypad = MessageDialog.new(nil, mt)
        local root = g_gui:loadGui(directory .. "gui/AmountEntry.xml", keypadName, keypad)
        if not root then keypad = nil; return false end
        for _, id in ipairs({"upeReadout","upeApply","upeDigit1","upeErase","upeBack","upeCaption","upeLimit","upeDecimal"}) do
            keypad[id] = root:getDescendantById(id)
        end
        EnhancedLayouts.scaleAddonDialog(root, keypad)
        keypad.navigation = EnhancedNavigation.attachKeypad(root, keypad)
    end
    keypad.spec, keypad.replace = spec, true
    keypad.raw = tostring(spec.initial or "")
    keypad.upeCaption:setText(spec.caption)
    keypad.upeLimit:setText(spec.context or "")
    keypad.upeDecimal:setVisible(spec.decimal == true)
    g_gui:showDialog(keypadName)
    return true
end

function EnhancedForms.openAmount(dialog)
    if not dialog.upeLoanAmount then return end
    local raw = tostring(dialog.upeAmountRaw or dialog.loanAmount or "")
    local limit = dialog.upeLimitLabel and dialog.maxLoanText
    return EnhancedForms.openNumber({
        initial=amountValue(raw, dialog.maxLoanAmount) or raw,
        caption=g_i18n:getText("upeui_amount"),
        context=limit and (dialog.upeLimitLabel:getText() .. " " .. limit:getText()),
        valid=function(text) return amountValue(text, dialog.maxLoanAmount) ~= nil end,
        commit=function(text) setAmount(dialog, text) end
    })
end

-- Use the field's declared input type. A vehicle name containing digits is
-- still a text field. The loan uses its own validation and quote callbacks.
function EnhancedForms.bindNumberField(field)
    local kind = (field.typeName or ""):lower()
    if kind ~= "textinput" and kind ~= "textinputelement" then return end
    local numeric = field.imeKeyboardType
    if field.upeNumberField or field.id == "upeLoanAmount" or
        (numeric ~= "number" and numeric ~= "numeric" and numeric ~= "decimal") then return end
    local native = field.onFocusActivate
    field.upeNumberField = true
    function field:onFocusActivate(...)
        if g_inputBinding:getInputHelpMode() ~= GS_INPUT_HELP_MODE_GAMEPAD then return native(self, ...) end
        local decimal = numeric == "decimal"
        return EnhancedForms.openNumber({
            initial=self:getText(), caption=self.imeTitle or g_i18n:getText("upeui_number"),
            decimal=decimal, maxCharacters=self.maxCharacters,
            valid=function(raw)
                if not raw:match(decimal and "^%d*%.?%d+$" or "^%d+$") then return false end
                for i = 1, #raw do
                    if self.getIsUnicodeAllowed and not self:getIsUnicodeAllowed(raw:byte(i)) then return false end
                end
                return true
            end,
            commit=function(raw)
                self:setText(raw)
                self:raiseCallback("onTextChangedCallback", self, self:getText())
                self:raiseCallback("onEnterPressedCallback", self)
            end
        })
    end
end

-- SalesPanel supplies this editor in both supported releases. Keep the native
-- keyboard editor and the original completion callback (including MP dispatch).
function EnhancedForms.installPriceEntry(page)
    local original = page.onEditSaleClick
    if not original or not page.onEditPriceInputComplete then return end
    function page:onEditSaleClick(index)
        local listing = self.activeSaleListings and self.activeSaleListings[index+1]
        if not listing or listing.status ~= "searching" then return original(self, index) end
        local function current()
            for _, item in ipairs(self.activeSaleListings or {}) do
                if item.id == listing.id and item.status == "searching" then return item end
            end
        end
        local function commit(raw)
            local item = current()
            if item then
                self.pendingEditListing = item
                self:onEditPriceInputComplete(raw)
            end
        end
        if g_inputBinding:getInputHelpMode() == GS_INPUT_HELP_MODE_GAMEPAD then
            local opened = EnhancedForms.openNumber({
                initial=listing.askingPrice, decimal=true, caption=g_i18n:getText("upeui_askingPrice"), context=listing.vehicleName,
                valid=function(raw)
                    local n = tonumber(raw)
                    return raw:match("^%d*%.?%d+$") and n and n > 0 and n <= 100000000 and current() ~= nil
                end,
                commit=commit
            })
            if opened then return end
        end
        if TextInputDialog and TextInputDialog.show then
            local price = listing.askingPrice or 0
            local prompt = string.format(g_i18n:getText("usedplus_sp_editPricePrompt"),
                listing.vehicleName or g_i18n:getText("usedplus_common_unknown"), g_i18n:formatMoney(price, 0, true, true))
            return TextInputDialog.show(function(text, confirmed)
                if confirmed then commit(text) end
            end, nil, tostring(price), prompt)
        end
        return original(self, index)
    end
end

local function installUsedOffer(dialog)
    local original = dialog.updateDisplay
    if not original or not dialog.warningText or not dialog.expirationText then return end
    local normalWarning = dialog.warningText:getText()
    function dialog:updateDisplay(...)
        local listing = self.listing
        if not listing then return original(self, ...) end
        -- The same controller serves implements, powered vehicles and unrelated
        -- searches. Upstream only writes the expiry when a search is supplied.
        self.warningText:setText(normalWarning)
        self.expirationText:setText("—")
        local previous = self.search
        if previous == nil and listing.foundMonth ~= nil and listing.expirationMonths ~= nil then
            local id = listing.searchId or (listing.usedPlusData and listing.usedPlusData.searchId)
            local caller = self.callbackTarget
            local search = caller and caller.search
            if id and caller and caller.getSearchById then search = caller:getSearchById(id) end
            if id and search and search.id == id and search.farmId == self.farmId then
                self.search = search
            end
        end
        -- Make the actual search available for this synchronous display update
        -- only. Leave payment, ordering and navigation callbacks as supplied.
        local ok, result = pcall(original, self, ...)
        self.search = previous
        if not ok then error(result) end
        if self.isPoweredVehicle == false and self.warningText.visible then
            self.warningBg:setVisible(true)
        end
        return result
    end
end

function EnhancedForms.install(root, controller, name)
    if name == "TakeLoanDialog" then installLoan(root, controller)
    elseif name == "UnifiedPurchaseDialog" then installLease(root, controller)
    elseif name == "UsedVehiclePreviewDialog" then installUsedOffer(controller) end
end
