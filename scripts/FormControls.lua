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

local function installLoan(root, dialog)
    local field = root:getDescendantById("upeLoanAmount")
    if not field or not dialog.populateLoanAmountOptions or not dialog.calculatePayments then return end
    dialog.upeLoanAmount = field
    dialog.upeLimitLabel = root:getDescendantById("upeMaxLoanLabel")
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
function EnhancedForms.openAmount(dialog)
    if not dialog.upeLoanAmount then return end
    if keypad == nil or not g_gui.guis[keypadName] then
        local class = {}
        local mt = Class(class, MessageDialog)
        function class:enterDigit(digit)
            if self.replace then self.raw = "" end
            self.replace = false
            if #self.raw < 12 then self.raw = self.raw .. digit end
            self:refresh()
        end
        for number = 0, 9 do
            local digit = tostring(number)
            class["onDigit" .. digit] = function(self) self:enterDigit(digit) end
        end
        function class:erase()
            self.raw = self.replace and "" or self.raw:sub(1, -2)
            self.replace = false
            self:refresh()
        end
        function class:refresh()
            self.upeReadout:setText(self.raw)
            self.upeApply:setDisabled(not amountValue(self.raw, self.owner.maxLoanAmount))
        end
        function class:apply()
            if self.owner and amountValue(self.raw, self.owner.maxLoanAmount) then
                setAmount(self.owner, self.raw)
                self:close()
            end
        end
        function class:cancel() self:close() end
        function class:onOpen()
            MessageDialog.onOpen(self)
            self:refresh()
            FocusManager:setFocus(self.upeDigit1)
        end
        function class:onClose()
            MessageDialog.onClose(self)
            self.owner = nil
        end
        keypad = MessageDialog.new(nil, mt)
        local root = g_gui:loadGui(directory .. "gui/AmountEntry.xml", keypadName, keypad)
        if not root then keypad = nil; return end
        for _, id in ipairs({"upeReadout","upeApply","upeDigit1","upeErase","upeBack","upeCaption","upeLimit"}) do
            keypad[id] = root:getDescendantById(id)
        end
        EnhancedLayouts.scaleAddonDialog(root, keypad)
        EnhancedNavigation.attachKeypad(root, keypad)
    end
    keypad.owner, keypad.replace = dialog, true
    local raw = tostring(dialog.upeAmountRaw or dialog.loanAmount or "")
    keypad.raw = tostring(amountValue(raw, dialog.maxLoanAmount) or raw)
    keypad.upeCaption:setText(g_i18n:getText("upeui_amount"))
    local limit = dialog.upeLimitLabel and dialog.maxLoanText
    keypad.upeLimit:setText(limit and (dialog.upeLimitLabel:getText() .. " " .. limit:getText()) or "")
    g_gui:showDialog(keypadName)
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
