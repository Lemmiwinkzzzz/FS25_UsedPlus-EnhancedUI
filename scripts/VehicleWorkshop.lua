-- One GIANTS dialog hosts the installed UsedPlus controls. UsedPlus continues
-- to calculate quotes, validate eligibility, and submit the original transactions.
if g_dedicatedServer or not MessageDialog or not Gui then return end

local directory = g_currentModDirectory
local guiName = "UsedPlusEnhancedVehicleWorkshop"
local pages = {"repair", "tires", "inspection"}
local formNames = {repair = "RepairDialog", tires = "TiresDialog", inspection = "MaintenanceReportDialog"}
local footerSlots = {
    payCashButton = {0,292}, financeButton = {304,250}, confirmButton = {228,326},
    cancelButton = {566,222}, closeButton = {566,222}
}
local choices = {repair = {"quickButton25","quickButton50","quickButton75","quickButton100"},
                 tires = {"retreadButton","normalButton","qualityButton"}}
local Workshop = {}
local workshopMt = Class(Workshop, MessageDialog)
local host, environment, incompatible, requestInspection
local installed, dealers = {}, {}

local function children(xml, path)
    local index, count = -1, getXMLNumOfChildren(xml, path)
    return function()
        index = index + 1
        if index < count then return string.format("%s.*(%d)", path, index) end
    end
end

local function find(xml, path, attribute, value)
    for child in children(xml, path) do
        if getXMLString(xml, child .. "#" .. attribute) == value then return child end
    end
end

local function place(xml, path, x, y, w, h)
    setXMLString(xml, path .. "#anchors", "0 0 1 1")
    setXMLString(xml, path .. "#pivot", "0 1")
    setXMLString(xml, path .. "#position", string.format("%dpx %dpx", x, -y))
    setXMLString(xml, path .. "#size", string.format("%dpx %dpx", w, h))
    setXMLString(xml, path .. "#absoluteSizeOffset", "0px 0px")
end

local function textBox(xml, path, x, y, w, h)
    if not path then return end
    place(xml, path, x, y, w, h)
    setXMLString(xml, path .. "#textAlignment", "left")
    setXMLString(xml, path .. "#textVerticalAlignment", "middle")
    setXMLString(xml, path .. "#textMaxWidth", w .. "px")
    setXMLString(xml, path .. "#textLayoutMode", "resize")
end

-- Align the vehicle thumbnail and its labels to the same columns on each page.
local function vehicleCard(xml, section)
    local row = find(xml, section, "profile", "rpVehicleRow") or find(xml, section, "profile", "tiresVehicleRow")
    if not row then
        local image = find(xml, section, "id", "vehicleImage")
        if image then
            place(xml, image, 80, 29, 108, 108)
            textBox(xml, find(xml, section, "id", "vehicleNameText"), 278, 34, 490, 26)
            textBox(xml, find(xml, section, "id", "vehicleDetailsText"), 278, 64, 490, 22)
            textBox(xml, find(xml, section, "id", "originText"), 278, 91, 490, 20)
        end
        return
    end
    place(xml, row, 0, 27, 792, 116)
    local image = find(xml, row, "id", "vehicleImageElement")
    if image then place(xml, image, 80, 2, 108, 108) end
    textBox(xml, find(xml, row, "id", "vehicleNameText"), 278, 3, 490, 23)
    local function field(id, x, y, w, h) textBox(xml, find(xml, row, "id", id), x, y, w, h) end
    field("rvbStatusText", 278, 40, 490, 25)
    local status = find(xml, row, "id", "repairStatusSection")
    if status then
        place(xml, status, 278, 38, 492, 25)
        textBox(xml, status .. ".*(0)", 0, 0, 142, 22)
        local bar = find(xml, status, "id", "currentConditionBar")
        if bar then place(xml, bar, 148, 7, 148, 9) end
        textBox(xml, find(xml, status, "id", "currentConditionText"), 309, 0, 166, 22)
        local paint = find(xml, row, "id", "repaintStatusSection")
        if paint then
            place(xml, paint, 278, 38, 492, 25)
            textBox(xml, paint .. ".*(0)", 0, 0, 142, 22)
            textBox(xml, find(xml, paint, "id", "currentPaintText"), 148, 0, 319, 22)
        end
    else
        textBox(xml, find(xml, row, "text", "$l10n_usedplus_tires_currentQuality"), 278, 28, 140, 19)
        field("currentQualityText", 427, 28, 340, 19)
        field("conditionLabel", 278, 48, 140, 19)
        field("currentConditionText", 427, 48, 340, 19)
        field("worstTireText", 278, 69, 490, 17)
        field("flatTireWarningText", 278, 88, 490, 18)
    end
end

-- Adapt only private XML handles. Native widgets, translations, images,
-- conditional fields and upstream click handlers are mounted together.
local function prepare(xml, name)
    local panel = assert(find(xml, "GUI", "id", "dialogElement"), name)
    local body = assert(find(xml, panel, "profile", "fs25_dialogContentContainer"), name)
    local actions = assert(find(xml, panel, "profile", "fs25_dialogButtonBox"), name)
    local profiles, sizes = nil, {}
    for child in children(xml, "GUI") do
        if getXMLElementName(xml, child):lower() == "guiprofiles" then profiles = child; break end
    end
    for profile in children(xml, assert(profiles, name)) do
        local key = getXMLString(xml, profile .. "#name")
        if key then sizes[key] = getXMLString(xml, profile .. ".size#value") end
    end
    local depth = 0
    for section in children(xml, body) do
        local tag = getXMLElementName(xml, section)
        local id = getXMLString(xml, section .. "#id")
        local size = sizes[getXMLString(xml, section .. "#profile")]
        local height = size and tonumber(size:match("%s+(%d+)px$"))
        local position = getXMLString(xml, section .. "#position") or ""
        local top = tonumber(position:match("%s+%-(%d+)px$")) or 0
        depth = math.max(depth, top + (height or 24))
        if id == "dialogTitleElement" or id == "titleText" then
            place(xml, section, 14, 4, 792, 38)
            setXMLString(xml, section .. "#textAlignment", "left")
            setXMLString(xml, section .. "#textVerticalAlignment", "middle")
            setXMLString(xml, section .. "#textSize", "21px")
        elseif tag == "GuiElement" then
            local bg = section .. ".*(0)"
            if height and getXMLElementName(xml, bg) == "Bitmap" then
                setXMLString(xml, section .. "#size", "792px " .. height .. "px")
                place(xml, bg, 0, 0, 792, height)
                vehicleCard(xml, section)
                local title = section .. ".*(1)"
                if getXMLElementName(xml, title) == "Text" then
                    place(xml, title, 12, 3, 768, 22)
                    setXMLString(xml, title .. "#textAlignment", "left")
                    setXMLString(xml, title .. "#textSize", "15px")
                end
            end
        end
    end
    for child in children(xml, actions) do
        if getXMLElementName(xml, child) == "Button" then
            local slot = assert(footerSlots[getXMLString(xml, child .. "#id")], "Unknown workshop footer control")
            place(xml, child, slot[1], 0, slot[2], 38)
            setXMLString(xml, child .. "#margin", "0px 0px 0px 0px")
            setXMLString(xml, child .. "#textAutoWidth", "false")
            setXMLString(xml, child .. "#fitToContent", "false")
            setXMLString(xml, child .. "#textAutoHeight", "false")
            setXMLString(xml, child .. "#textLayoutMode", "overflow")
            setXMLString(xml, child .. "#textMaxNumLines", "1")
            setXMLString(xml, child .. "#hideKeyboardGlyph", "false")
        else
            setXMLBool(xml, child .. "#visible", false)
        end
    end
    -- The original dialogs may be loaded before or after this one. Register
    -- private profile names so loading either never redefines the other's style.
    local names = {}
    for profile in children(xml, profiles) do
        local key = getXMLString(xml, profile .. "#name")
        if key then names[key] = "upeWorkshop_" .. key end
    end
    local function qualify(path)
        for _, attr in ipairs({"profile","extends","name"}) do
            local key = getXMLString(xml, path .. "#" .. attr)
            if key and names[key] then setXMLString(xml, path .. "#" .. attr, names[key]) end
        end
        for child in children(xml, path) do qualify(child) end
    end
    EnhancedStyle.prepare(xml,"GUI","FS25_UsedPlus")
    qualify("GUI")
    g_gui:loadProfileSet(xml, profiles, g_gui.presets)
    return {Body = body, Actions = actions, depth = depth}
end

local function bindChildren(parent, delegate, prefix)
    for _, el in ipairs(parent.elements) do
        if el.id then
            delegate[el.id] = el
            el.upeWorkshopSlot = footerSlots[el.id]
            -- Each page has a vehicleNameText and a few other shared IDs.
            -- The screen controller's native field exposure must see unique names.
            el.id = prefix .. el.id
        end
        bindChildren(el, delegate, prefix)
    end
end

function Workshop:mountFragment(parent)
    local page, part = parent.id:match("^(%l+)(%u%l+)$")
    local fragment = self.fragments[page]
    g_gui:loadGuiRec(fragment.xml, fragment[part], parent, self.forms[page])
    bindChildren(parent, self.forms[page], page .. "_")
end

local function available(session, page)
    local env, vehicle = environment, session.vehicle
    local settings = env.UsedPlusSettings
    if session.farmId ~= g_currentMission:getFarmId() then return false end
    local owner = vehicle.getOwnerFarmId and vehicle:getOwnerFarmId() or vehicle.ownerFarmId
    if owner ~= session.farmId then return false end
    if page == "inspection" then return session.reportReady or session.inspectAllowed end
    if page == "repair" then
        return session.repairAllowed and (not settings or settings:get("enableRepairSystem") ~= false)
    end
    return session.tiresAllowed and (not settings or settings:isSystemEnabled("TireWear"))
end

local function sourceSession(page, vehicle, farm, mode, quote, reportReady, dealerScreen)
    local env = environment
    -- WorkshopScreen is a screen in some flows and a stacked dialog in others.
    -- Only promote actions offered for this vehicle by the current workshop.
    local function dealer(root)
        local screen = root and root.target
        if screen and screen.vehicle == vehicle and
            (screen == g_workshopScreen or root.name == "WorkshopScreen" or screen.usedPlusInspectButton) then
            return screen
        end
    end
    local screen = dealerScreen or dealer(g_gui.currentListener) or dealer(g_gui.currentGui)
    if not screen then
        for _, root in ipairs(g_gui.dialogs or {}) do
            screen = dealer(root)
            if screen then break end
        end
    end
    local function allowedButton(button)
        return button ~= nil and button:getIsActive()
    end
    local settings = env.UsedPlusSettings
    local rvb = env.ModCompatibility and env.ModCompatibility.rvbInstalled
    local tiresHere = screen and allowedButton(screen.usedPlusTiresButton)
    local inspectHere = screen and allowedButton(screen.usedPlusInspectButton)
    local merged = screen and dealers[screen]
    if merged and merged.inspect == screen.usedPlusInspectButton then
        inspectHere = tiresHere and not merged.inspect:getIsDisabled()
    end
    local repairHere = screen and not rvb and allowedButton(screen.repairButton or screen.buttonRepair)
        and (not settings or settings:get("enablePartialRepair") ~= false)
    -- RVB supplies its selected parts, quote and completion callback when it
    -- opens Repair. Enter that form only through its actual repair action.
    local wheels = vehicle.spec_wheels and vehicle.spec_wheels.wheels
    return {
        vehicle = vehicle, farmId = farm, mode = mode or (page == "repair" and "both" or "repair"), quote = quote,
        repairAllowed = page == "repair" or repairHere,
        tiresAllowed = page == "tires" or (tiresHere and wheels and #wheels > 0),
        inspectAllowed = page == "inspection" or inspectHere,
        reportReady = reportReady, initialized = {}
    }
end

function Workshop:select(page)
    local s = self.session
    if not s or s.finishing or not available(s, page) then return end
    self.page = page
    local gated = page == "inspection" and not s.reportReady
    for _, key in ipairs(pages) do
        local current = key == page
        self[key .. "Tab"]:setDisabled(not available(s, key))
        self[key .. "Tab"]:setSelected(current)
        self[key .. "Body"]:setVisible(current and not gated)
        self[key .. "Actions"]:setVisible(current and not gated)
    end
    self.inspectionGate:setVisible(gated)
    self.gateActions:setVisible(gated)
    local form = self.forms[page]
    if gated then
        local maintenance = environment.UsedPlusMaintenance
        if maintenance.isInspectionCacheValid and maintenance.isInspectionCacheValid(s.vehicle) then
            self.inspectionQuote:setText(g_i18n:getText("upeui_workshopCached"))
        else
            local fee = g_i18n:formatMoney(maintenance.INSPECTION_FEE or 500, 0, true, true)
            self.inspectionQuote:setText(string.format(g_i18n:getText("upeui_workshopQuote"), fee))
        end
    elseif not s.initialized[page] then
        if page == "inspection" then
            form.vehicle = s.vehicle
            form:updateDisplay()
        elseif page == "tires" then
            form:setVehicle(s.vehicle, s.farmId)
            form:highlightButton(form.selectedQuality)
            form:updateDisplay()
        else
            form:setVehicle(s.vehicle, s.farmId, s.mode, s.quote)
        end
        s.initialized[page] = true
    end
    local primary = gated and self.requestInspection or form.payCashButton or form.confirmButton
    local back = gated and self.gateBack or form.cancelButton or form.closeButton
    EnhancedNavigation.workshopPage(self.navigation, primary, form.financeButton, back, self[page .. "Tab"])
end

function Workshop:selectRepair() self:select("repair") end
function Workshop:selectTires() self:select("tires") end
function Workshop:selectInspection() self:select("inspection") end

function Workshop:changeTab(direction)
    for i, page in ipairs(pages) do
        if self.page == page then
            for step = 1, #pages - 1 do
                local nextPage = pages[1 + (i - 1 + direction * step) % #pages]
                if available(self.session, nextPage) then
                    self:select(nextPage)
                    return
                end
            end
        end
    end
end

function Workshop:inspect()
    local s = self.session
    if s and self.page == "inspection" and not s.reportReady and available(s, "inspection") and g_gui.currentListener == self.view then
        requestInspection(environment.WorkshopScreenExtension, {vehicle = s.vehicle})
    end
end

function Workshop:leave()
    if self.session and not self.session.finishing then g_gui:closeDialogByName(guiName) end
end

function Workshop:onOpen()
    MessageDialog.onOpen(self)
    self.repairBody:setDisabled(false)
    self.repairActions:setDisabled(false)
    self:select(self.page)
end

function Workshop:onClose()
    MessageDialog.onClose(self)
    self.session = nil
end

-- D-pad left/right adjusts the current row of presets or tire grades. Left stick
-- moves focus without changing a quote. Activating a preset never pays for it.
function Workshop:stepSelection(element, direction)
    local group = choices[self.page]
    if not group then return false end
    local form = self.forms[self.page]
    for i, id in ipairs(group) do
        if form[id] == element then
            local nextButton = form[group[math.max(1, math.min(#group, i + direction))]]
            if nextButton ~= element and nextButton:getIsActive() then
                if FocusManager:setFocus(nextButton) then nextButton:onFocusActivate() end
            end
            return true
        end
    end
    return false
end

-- Newer UsedPlus builds have an additional component grid. Reserve its actual
-- authored height before the usual safe-frame / UI-scale calculation.
local function fitBodies(root, forms)
    local extra = 0
    for _, form in pairs(forms) do extra = math.max(extra, form.depth + 4 - 580) end
    if extra == 0 then return end
    local dh = extra * GuiUtils.getNormalizedValue("1px", false)
    local dy = extra * GuiUtils.getNormalizedScreenValues("1px 1px")[2]
    for _, id in ipairs({"dialogElement","workshopSurface","repairBody","tiresBody","inspectionBody","inspectionGate"}) do
        local el = root:getDescendantById(id)
        el:setSize(el.size[1], el.size[2] + dh)
    end
    for _, id in ipairs({"workshopFooter","workshopHint","repairActions","tiresActions","inspectionActions","gateActions"}) do
        local el = root:getDescendantById(id)
        el:setPosition(el.position[1], el.position[2] - dy)
    end
end

local function loadHost()
    if incompatible then return nil end
    local existing = g_gui.guis[guiName]
    if existing and existing.target.workshopEnvironment == environment then
        host = existing.target
        return host
    end
    local controller = MessageDialog.new(nil, workshopMt)
    local files = {}
    local focusGui = FocusManager.currentGui
    local ok, err = pcall(function()
        controller.forms, controller.fragments = {}, {}
        for _, page in ipairs(pages) do
            local name = formNames[page]
            local xml = loadXMLFile(name, environment.UsedPlus.MOD_DIR .. "gui/" .. name .. ".xml")
            assert(xml and xml ~= 0, name)
            table.insert(files, xml)
            local fragment = prepare(xml, name)
            fragment.xml = xml
            controller.fragments[page] = fragment
            local form = environment[name].new()
            -- FocusManager rejects any target whose name differs from the active
            -- GUI. Keep each form as callback target inside the shared window.
            form.name = guiName
            controller.forms[page] = form
            form.close = function()
                if controller.session and controller.page == page then g_gui:closeDialogByName(guiName) end
            end
            if page == "inspection" then form.onClickClose, form.onClickBack = form.close, form.close end
            if page == "repair" then
                local confirmed = form.onPayCashConfirmed
                function form:onPayCashConfirmed(yes, ...)
                    local session = controller.session
                    if not session or session.finishing or controller.page ~= "repair" then return end
                    -- Some versions close two frames after sending the repair.
                    -- Keep the current vehicle and quote until that callback closes us.
                    if yes then
                        session.finishing = true
                        controller.repairBody:setDisabled(true)
                        controller.repairActions:setDisabled(true)
                    end
                    return confirmed(self, yes, ...)
                end
            end
        end
        local root = assert(g_gui:loadGui(directory .. "gui/VehicleWorkshop.xml", guiName, controller))
        controller.view = root
        for _, page in ipairs(pages) do
            for _, suffix in ipairs({"Tab", "Body", "Actions"}) do
                local id = page .. suffix
                controller[id] = assert(root:getDescendantById(id), id)
            end
        end
        for _, id in ipairs({"inspectionGate","gateActions","requestInspection","gateBack","workshopHint","inspectionQuote"}) do
            controller[id] = assert(root:getDescendantById(id), id)
        end
        controller.requestInspection.upeWorkshopSlot = footerSlots.confirmButton
        controller.gateBack.upeWorkshopSlot = footerSlots.cancelButton
        local controls = {controller.repairTab, controller.tiresTab, controller.inspectionTab}
        for _, page in ipairs(pages) do
            local form = controller.forms[page]
            assert(form.vehicleNameText and (form.cancelButton or form.closeButton), formNames[page])
            for _, id in ipairs(choices[page] or {}) do table.insert(controls, assert(form[id])) end
            for _, id in ipairs({"payCashButton","financeButton","confirmButton","cancelButton","closeButton"}) do
                if form[id] then table.insert(controls, form[id]) end
            end
        end
        table.insert(controls, controller.requestInspection)
        table.insert(controls, controller.gateBack)
        fitBodies(root, controller.fragments)
        EnhancedLayouts.scaleAddonDialog(root, controller)
        controller.navigation = EnhancedNavigation.attachWorkshop(root, controller, controls)
        controller.workshopEnvironment = environment
    end)
    controller.fragments = nil
    for _, xml in ipairs(files) do delete(xml) end
    if focusGui then FocusManager:setGui(focusGui) end
    if not ok then
        incompatible = true
        Logging.warning("[UsedPlus Enhanced UI] Could not mount vehicle workshop: %s", tostring(err))
        return nil
    end
    host = controller
    return host
end

local function open(entry, vehicle, farm, mode, quote, dealerScreen)
    local reportReady = entry == "report"
    local page = reportReady and "inspection" or entry
    if not vehicle or not g_currentMission then return false end
    if host and host.session then
        if not reportReady or host.session.vehicle ~= vehicle then return false end
        if g_gui.currentListener == host.view then FocusManager:setGui(guiName) end
        host.session.reportReady = true
        host:select(page)
        return true
    end
    local s = sourceSession(page, vehicle, farm or g_currentMission:getFarmId(), mode, quote, reportReady, dealerScreen)
    if entry == "workshop" then
        for _, key in ipairs(pages) do
            if available(s, key) then page = key; break end
        end
        if page == entry then return false end
    end
    if not available(s, page) then return false end
    local controller = loadHost()
    if not controller then return false end
    controller.session, controller.page = s, page
    if g_gui:showDialog(guiName) then return true end
    controller.session = nil
    return false
end

local function hook(object, key, callback)
    local prior = object[key]
    local record = {object = object, key = key, prior = prior, active = true}
    record.next = function(...)
        if record.active then return callback(prior, ...) end
        return prior(...)
    end
    object[key] = record.next
    table.insert(installed, record)
end

-- Only the Dealer's two UsedPlus clones share this entry. Keep the native
-- repair and paint quotes and the separate shop configuration controls.
local function restoreDealer(screen)
    local pair = dealers[screen]
    if not pair then return end
    pair.launcher.onClickCallback = pair.click
    pair.launcher:setText(pair.text)
    pair.inspect.inputActionName = pair.action
    pair.inspect:setVisible(true)
    dealers[screen] = nil
end

local function mergeDealer(screen)
    if not screen or incompatible then return end
    local launcher, inspect = screen.usedPlusTiresButton, screen.usedPlusInspectButton
    local pair = dealers[screen]
    if pair and pair.launcher == launcher and pair.inspect == inspect then return end
    if pair then restoreDealer(screen) end
    if not launcher or not inspect or launcher.parent ~= inspect.parent
        or launcher.visible == false or inspect.visible == false then return end
    dealers[screen] = {launcher=launcher, inspect=inspect, click=launcher.onClickCallback,
        text=launcher:getText(), action=inspect.inputActionName}
    inspect:setVisible(false)
    inspect.inputActionName = nil
    launcher:setText(g_i18n:getText("upeui_dealerWorkshop"))
    launcher.onClickCallback = function()
        local vehicle = screen.vehicle
        if not vehicle or host and host.session then return end
        if not open("workshop", vehicle, nil, nil, nil, screen) and incompatible then
            restoreDealer(screen)
        end
    end
end

local lifecycle = {}
function lifecycle:loadMap()
    local globals = getmetatable(_G)
    local env = _G.FS25_UsedPlus or (globals and type(globals.__index) == "table" and globals.__index.FS25_UsedPlus)
    if not env or #installed > 0 or not env.DialogLoader or not env.MaintenanceReportDialog or
        not env.RepairDialog or not env.TiresDialog or not env.WorkshopScreenExtension or not env.UsedPlusMaintenance then return end
    environment = env
    if env.WorkshopScreenExtension.tryCreateInspectButton then
        hook(env.WorkshopScreenExtension, "tryCreateInspectButton", function(original, extension, screen, ...)
            original(extension, screen, ...)
            mergeDealer(screen)
        end)
    end
    hook(env.DialogLoader, "show", function(original, name, method, ...)
        if method == "setVehicle" then
            if name == "TiresDialog" and open("tires", ...) then return true end
            if name == "RepairDialog" and open("repair", ...) then return true end
        end
        return original(name, method, ...)
    end)
    requestInspection = env.WorkshopScreenExtension.onInspectClick
    hook(env.WorkshopScreenExtension, "onInspectClick", function(original, extension, screen, ...)
        local dealer = screen and screen.vehicle and screen or g_workshopScreen
        if dealer and open("inspection", dealer.vehicle, nil, nil, nil, dealer) then return end
        return original(extension, screen, ...)
    end)
    -- Upstream calls show only after its paid/cached inspection flow, or from
    -- an existing entry point that explicitly grants access to the owned report.
    hook(env.MaintenanceReportDialog, "show", function(original, dialog, vehicle, ...)
        if open("report", vehicle) then return end
        return original(dialog, vehicle, ...)
    end)

end

function lifecycle:deleteMap()
    for _, h in ipairs(installed) do
        h.active = false
        if h.object[h.key] == h.next then h.object[h.key] = h.prior end
    end
    for screen in pairs(dealers) do restoreDealer(screen) end
    installed, environment, incompatible, requestInspection = {}, nil, nil, nil
    if host then host.session = nil end
    host = nil
end
addModEventListener(lifecycle)
