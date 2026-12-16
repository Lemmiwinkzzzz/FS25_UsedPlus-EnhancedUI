-- The workshop owns the view. UsedPlus owns the quotes, confirmation dialogs,
-- inspection cache and transactions. No vehicle state is changed by a preview.
if g_dedicatedServer or not MessageDialog or not Gui then return end

local directory = g_currentModDirectory
local guiName = "UsedPlusEnhancedVehicleWorkshop"
local rows = {"repair", "repaint", "tires", "inspection"}
local counts = {repair=4, repaint=4, tires=3, inspection=1}
local grades = {"Retread","Normal","Quality"}
local systems = {"Engine","Hydraulic","Electrical"}
local Workshop = {}
local workshopMt = Class(Workshop, MessageDialog)
local host, environment, incompatible, requestInspection
local installed, dealers = {}, {}
local edge = {.24,.30,.32}
local mint, pink, gold = {.48,1,.74}, {1,.48,.46}, {1,.86,.32}

local function tr(key,...)
    local value = g_i18n:getText("upeui_workshop_"..key)
    if select("#",...) == 0 then return value end
    return string.format(value,...)
end

local function money(value)
    return g_i18n:formatMoney(value,0,true,true)
end

local function pct(v)
    return v and string.format("%d%%",math.floor(v*100 + .5)) or "—"
end

local function ownerMatches(s)
    local v = s.vehicle
    return g_currentMission and s.farmId == g_currentMission:getFarmId()
        and (v.getOwnerFarmId and v:getOwnerFarmId() or v.ownerFarmId) == s.farmId
end

local function allowed(key)
    local settings = environment.UsedPlusSettings
    if not settings then return true end
    if key == "tires" then return settings:isSystemEnabled("TireWear") end
    if key == "inspection" then return true end
    return settings:get("enableRepairSystem") ~= false and
        settings:get(key == "repair" and "enablePartialRepair" or "enablePartialRepaint") ~= false
end

local function sourceSession(entry, vehicle, farm, dealerScreen)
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
        return button and button.getIsActive and button:getIsActive()
    end
    local merged = screen and dealers[screen]
    local wheels = vehicle.spec_wheels and vehicle.spec_wheels.wheels
    local inspect = screen and screen.usedPlusInspectButton
    local tires = screen and allowedButton(screen.usedPlusTiresButton)
    local canInspect = allowedButton(inspect)
    if merged and merged.inspect == inspect then
        canInspect = tires and not inspect:getIsDisabled()
    end
    local services = {
        repair = screen and allowedButton(screen.repairButton or screen.buttonRepair or screen.btnRepair),
        repaint = screen and allowedButton(screen.repaintButton or screen.buttonRepaint or screen.btnRepaint or screen.usedPlusRepaintButton),
        tires = tires and wheels and #wheels > 0,
        inspection = canInspect
    }
    -- Outside the Dealer the caller only grants its specific action.
    if counts[entry] then services[entry] = true end
    for key in pairs(services) do services[key] = services[key] and allowed(key) end
    return {vehicle=vehicle, farmId=farm, entry=entry, services=services, reportReady=entry=="report",
        forms={}, prices={}, defaults={}}
end

local function balance(s)
    local farm = g_farmManager:getFarmById(s.farmId)
    return farm and farm.money or 0
end

local function cached(s)
    local maintenance = environment.UsedPlusMaintenance
    return maintenance.isInspectionCacheValid and maintenance.isInspectionCacheValid(s.vehicle)
end

local function quote(form, key, index)
    if key == "tires" then
        form.selectedQuality = index
        return form:getCostForQuality(index)
    end
    -- Clear the inactive percentage, including in UsedPlus completion notices.
    form.repairPercent = key=="repair" and index*25 or 0
    form.repaintPercent = key=="repaint" and index*25 or 0
    form:calculateCosts()
    return form.totalCost
end

local function prepareService(s,key)
    local tires = key=="tires"
    local form = (tires and environment.TiresDialog or environment.RepairDialog).new()
    -- Bind only the model and the original checkout callbacks to this order.
    form.updateDisplay = function() end
    form.close = function()
        if host.session == s then g_gui:closeDialogByName(guiName) end
    end
    if not tires then
        local confirmed = form.onPayCashConfirmed
        function form:onPayCashConfirmed(yes,...)
            if host.session ~= s or s.finishing then return end
            if yes and not ownerMatches(s) then yes = false end
            if yes then s.finishing = true end -- some releases defer close
            return confirmed(self,yes,...)
        end
    end
    form:setVehicle(s.vehicle,s.farmId,key)
    assert(form.vehicle == s.vehicle, "Missing UsedPlus service quote")
    s.forms[key],s.prices[key] = form,{}
    s.defaults[key] = tires and 2 or math.floor((key=="repair" and form.repairPercent or form.repaintPercent)/25)
    for i=1,counts[key] do s.prices[key][i] = quote(form,key,i) end
end

local function text(self,id,value,color)
    local el = self[id]
    el:setText(value)
    if color then el:setTextColor(color[1],color[2],color[3],1) end
end

local function vehicleInfo(self,s)
    local v = s.vehicle
    local spec = v.spec_usedPlusMaintenance or {}
    local store = g_storeManager:getItemByXMLFilename(v.configFileName)
    local helper = environment.UIHelper
    local name = store and helper and helper.Vehicle and helper.Vehicle.getFullName(store)
    self.wsVehicle:setVisible(store ~= nil and store.imageFilename ~= nil)
    if store and store.imageFilename then self.wsVehicle:setImageFilename(store.imageFilename) end
    text(self,"wsName",name or v:getName())
    text(self,"wsBalance",tr("Balance",money(balance(s))))
    local hours = v.getOperatingTime and v:getOperatingTime() or 0
    text(self,"wsDetails",tr("Age",math.floor(hours/3600000),math.floor((v.age or 0)/12)))
    local damage = v.getDamageAmount and v:getDamageAmount()
    local wear = v.getWearTotalAmount and v:getWearTotalAmount()
    local tires = s.forms.tires
    local condition = tires and tires.hasUYT and tires.worstCondition or spec.tireCondition
    local origin = spec.purchasedUsed == nil and "" or tr(spec.purchasedUsed and "Used" or "New").."  ·  "
    text(self,"wsOrigin",origin..tr("Damage",pct(damage)))
    local levels = {damage and 1-damage,wear and 1-wear,condition,spec.oilLevel,spec.hydraulicFluidLevel}
    for i=1,5 do
        local level = levels[i]
        local color = not level and {1,1,1} or level < .25 and pink or level < .75 and gold or mint
        local meter = self["meter"..i]
        meter.level,meter.tint = level,color
        text(self,"meterValue"..i,pct(level),color)
    end
    local repair = s.forms.repair
    local extra = {}
    if repair and repair.hasFuelLeak then table.insert(extra,tr("Fuel",money(repair.fuelLeakRepairCost))) end
    if repair and repair.hasFlatTire then table.insert(extra,tr("Flat",money(repair.flatTireRepairCost))) end
    text(self,"repairHelp",not repair and tr("Unavailable") or #extra>0 and tr("Includes",table.concat(extra,", ")) or tr("RepairHelp"))
    text(self,"repaintHelp",tr(s.forms.repaint and "PaintHelp" or "Unavailable"))
    local tireHelp = tr("Unavailable")
    if tires then
        tireHelp = tr("TireHelp",tr(grades[tires.currentQuality] or "Normal"))
        if tires.hasUYT then tireHelp = tr("Worst",tires.worstWheel or "—",pct(tires.worstCondition)) end
        if tires.hasFlatTire then tireHelp = tr("FlatWarning").."  "..tireHelp end
    end
    text(self,"tiresHelp",tireHelp)
end

-- Mirror the read-only arithmetic of UsedPlus 2.14.2.5 MaintenanceWarnings.lua.
-- Never call the live repair/degradation functions to obtain an estimate.
local function estimate(s)
    local spec = s.vehicle.spec_usedPlusMaintenance
    local config = environment.UsedPlusMaintenance.CONFIG
    local repair = s.key=="repair"
    if not spec or not config or spec.pendingHydraulicRepair then return end
    local ceiling, dna = spec.maxReliabilityCeiling, spec.workhorseLemonScale
    local bonus = repair and config.reliabilityRepairBonus or 0
    if not ceiling or not bonus or (repair and config.enableLemonScale and not dna) then return end
    local loss = repair and config.enableLemonScale and dna < .9 and (1-dna)*.01 or 0
    if loss>0 then ceiling = math.max(.30,ceiling*(1-2*loss)) end
    local r = {average=0,ceiling=ceiling,bonus=bonus}
    for i,key in ipairs(systems) do
        local durability = spec["max"..key.."Durability"]
        if not durability then return end
        if loss>0 then durability = math.max(.30,durability*(1-loss)) end
        local limit = math.min(ceiling,durability)
        local now = s.values[i]
        local after = repair and math.min(limit,now+bonus) or now
        r[i] = {limit=limit,after=after}
        r.average = r.average + after
    end
    r.average = r.average / 3
    r.resale = .7 + r.average*.3
    return r
end

local function impact(modifier)
    return modifier and string.format("%+d%%",math.floor((modifier-1)*100)) or "—"
end

local function rating(v)
    local label = environment.MaintenanceReportDialog:getRatingText(v)
    return EnhancedStyle.caption(label)
end

local function readReport(self,s)
    local m = environment.UsedPlusMaintenance
    local data = m.getReliabilityData and m.getReliabilityData(s.vehicle)
    if not data or not data.engineReliability or not data.hydraulicReliability or not data.electricalReliability then return false end
    s.data = data
    s.values = {data.engineReliability,data.hydraulicReliability,data.electricalReliability}
    s.weakest = 1
    for i,v in ipairs(s.values) do
        if v<s.values[s.weakest] then s.weakest=i end
        text(self,"rating"..i,rating(v),v<.5 and pink or v<.7 and gold or mint)
        text(self,"now"..i,pct(v))
    end
    for i=1,3 do self["shade"..i]:setVisible(i==s.weakest and s.values[i]<.7) end
    s.avg = (s.values[1]+s.values[2]+s.values[3])/3
    text(self,"wsHistory",tr("History",data.failureCount or 0,data.repairCount or 0,tr(data.wasInspected and "Yes" or "No")))
    text(self,"wsQuote",m.getInspectorQuote and m.getInspectorQuote(s.avg) or "")
    local weak = s.values[s.weakest]<.7 and systems[s.weakest] or "Stable"
    text(self,"symptomKey",tr(weak))
    text(self,"symptomInfo",tr(weak.."Hint"))
    return true
end

local function forecast(self,s,order)
    local result = estimate(s)
    local repair = s.key=="repair"
    text(self,"forecastName",s.key and tr("Estimate",order) or tr("Current"))
    for i,now in ipairs(s.values) do
        local row = result and result[i]
        local delta = row and math.floor(row.after*100+.5)-math.floor(now*100+.5) or 0
        local sign = delta>0 and "↑ " or delta<0 and "↓ " or ""
        text(self,"after"..i,sign..pct(row and row.after),delta>0 and mint or delta<0 and pink or {1,1,1})
        text(self,"limit"..i,pct(row and row.limit))
    end
    local diff = repair and result
    text(self,"wsOverall",tr("Overall",pct(s.avg),rating(s.avg))..(diff and " → "..pct(result.average) or ""))
    text(self,"wsResale",tr("Resale",impact(s.data.resaleModifier))..(diff and " → "..impact(result.resale) or ""))
    text(self,"effectKey",tr("Effect"))
    text(self,"effectInfo",not result and tr("NoEstimate") or repair and tr("Bonus",result.bonus*100) or tr(s.key and "Unchanged" or "Current"))
    text(self,"restorationKey",tr("Restoration"))
    text(self,"restorationInfo",result and tr("Ceiling",pct(s.data.maxReliabilityCeiling),pct(result.ceiling)) or tr("NoLimit"))
    if diff then
        local i=s.weakest
        text(self,"wsDetailLabel",tr(systems[i].."Reliability"))
        text(self,"wsDetail",pct(s.values[i]).." → "..pct(result[i].after))
    end
end

local function canFinance(s)
    local credit = environment.CreditScore
    if credit and credit.canFinance then return credit.canFinance(s.farmId,"REPAIR") end
    return true
end

-- A keyboard or stick move previews another choice. Require Select before
-- allowing either payment shortcut to act on that choice.
function Workshop:syncActions(el)
    local s = self.session
    if not s then return end
    local mismatch = el and el.upeRow and el.upeRow~=4 and el~=s.selection
    self.wsPay:setDisabled(s.finishing or mismatch or not s.payAllowed)
    self.wsFinance:setDisabled(s.finishing or mismatch or not s.financeAllowed)
end

local function summary(self,s)
    local key,i = s.key,s.index
    local form = s.forms[key]
    local service, label, result = tr("None"),"", ""
    local standard = key=="repair" or key=="repaint"
    local fee = s.free and 0 or (environment.UsedPlusMaintenance.INSPECTION_FEE or 500)
    s.cost = form and quote(form,key,i) or key=="inspection" and fee or 0
    if standard then
        service = tr(key.."Label").."  ·  "..(i*25).."%"
        if key=="repair" then
            label = tr("meterLabel1")
            result = pct(1-form.currentDamage).." → "..pct(form:getConditionAfterRepair())
        else
            label = tr("meterLabel2")
            result = pct(1-form.currentWear).." → "..pct(form:getPaintAfterRepaint())
        end
    elseif key=="tires" then
        service = tr("tiresLabel").."  ·  "..tr(grades[i])
        label = tr("meterLabel3")
        result = pct(form.hasUYT and form.worstCondition or form.currentCondition).." → 100%"
    elseif key=="inspection" then
        service,label,result = tr("inspectTitle"),tr("Report"),tr("Status")
    end
    text(self,"wsOrder",service)
    text(self,"wsResultLabel",label)
    text(self,"wsResult",result)
    text(self,"wsDetailLabel","")
    text(self,"wsDetail","")
    text(self,"wsCost",money(s.cost))
    if s.data then
        forecast(self,s,service)
    elseif standard then
        text(self,"wsGuide",tr(key=="repair" and "RepairPreview" or "PaintPreview",i*25,result))
    elseif key=="tires" then
        text(self,"wsGuide",tr("TirePreview"))
    else
        text(self,"wsGuide",tr("Guide"))
    end
    local finance,min,score = true
    if standard then finance,min,score = canFinance(s) end
    local funds = balance(s)
    text(self,"wsBalance",tr("Balance",money(funds)))
    text(self,"wsCostLabel",s.cost>funds and tr("Funds") or tr("Total"))
    text(self,"wsOrderLabel",not finance and min and score and tr("Credit",score,min) or tr("Selected"))
    self.wsFinance:setVisible(standard)
    s.financeAllowed = standard and finance and s.cost>0
    self.wsPay:setVisible(key~=nil)
    s.payAllowed = key and s.cost<=funds and (key=="inspection" or s.cost>0)
    self:syncActions(s.selection)
    self.wsPay:setText(tr(key=="inspection" and (s.free and "View" or "Inspect") or key=="tires" and "BuyTires" or "wsPay"))
end

function Workshop:choose(key,i)
    local s = self.session
    if not s or s.finishing or not s.services[key] or (key=="inspection" and s.reportReady) then return end
    local button = self[key..i]
    if button:getIsDisabled() then return end
    if s.key then self[s.key..s.index]:setSelected(false) end
    s.key,s.index,s.selection = key,i,button
    button:setSelected(true)
    summary(self,s)
    if g_gui.currentListener==self.view then FocusManager:setFocus(button) end
end

-- Each button is a native FS25 mouse and focus target. Only an explicit
-- selection updates the order. Stick movement does not place an order.
for _,key in ipairs(rows) do
    for i=1,counts[key] do
        local service,index = key,i
        Workshop["choose"..key:sub(1,1):upper()..key:sub(2)..i] = function(self) self:choose(service,index) end
    end
end

function Workshop:stepSelection(el,direction)
    local key = el.upeChoice
    for step=1,counts[key]-1 do
        local i = 1+(el.upeIndex-1+step*direction)%counts[key]
        local nextChoice = self[key..i]
        if nextChoice:getIsActive() then
            FocusManager:setFocus(nextChoice)
            self:syncActions(nextChoice)
            return
        end
    end
end

local function populate(self,s)
    vehicleInfo(self,s)
    local config = environment.UsedPlusMaintenance.CONFIG or {}
    local first
    for _,key in ipairs(rows) do
        if key~="inspection" then
            for i=1,counts[key] do
                local id = key..i
                local cost = s.prices[key] and s.prices[key][i]
                local enabled = cost and cost>0
                self[id]:setSelected(false)
                self[id]:setDisabled(not enabled)
                if enabled and not first then first=key end
                if key=="tires" then
                    local prefix = "tire"..grades[i]
                    local traction, risk = config[prefix.."TractionMult"],config[prefix.."FailureMult"]
                    text(self,id.."Spec",traction and risk and tr("TireSpec",pct(traction),risk) or "")
                end
                text(self,id.."Name",key=="tires" and tr(grades[i]) or (i*25).."%",enabled and {1,1,1} or {.42,.43,.45})
                text(self,id.."Price",enabled and money(cost) or "—")
            end
        end
    end
    local gate = not s.reportReady
    self.inspectionGate:setVisible(gate)
    self.reportPanel:setVisible(not gate)
    self.inspection1:setSelected(false)
    self.inspection1:setDisabled(not gate or not s.services.inspection)
    self.inspection1:setVisible(gate)
    if gate then
        s.free = cached(s)
        local fee = money(environment.UsedPlusMaintenance.INSPECTION_FEE or 500)
        self.inspection1:setText(not s.services.inspection and tr("Unavailable") or s.free and tr("Free") or tr("SelectInspect",fee))
        text(self,"wsFee",tr(s.free and "Cache" or "Fee"))
        text(self,"wsGuide",tr("Guide"))
        if not first and s.services.inspection then first="inspection" end
    end
    if s.key then self[s.key..s.index]:setSelected(false) end
    s.key,s.index,s.selection=nil,nil,nil
    local key = s.entry
    if key=="report" then first=nil
    elseif s.services[key] and (key~="inspection" or gate) then first=key end
    if first and not self[first..counts[first]]:getIsDisabled() then
        local index = s.defaults[first] or 1
        if self[first..index]:getIsDisabled() then index=counts[first] end
        self:choose(first,index)
    end
    if not s.key then summary(self,s) end
    EnhancedNavigation.openWorkshop(self.navigation,s.key and self[s.key..s.index] or self.wsBack)
end

function Workshop:onOpen()
    MessageDialog.onOpen(self)
    populate(self,self.session)
end

function Workshop:onClose()
    MessageDialog.onClose(self)
    self.session = nil
end

function Workshop:leave()
    if self.session and not self.session.finishing then g_gui:closeDialogByName(guiName) end
end

local function checkout(self,finance)
    local s = self.session
    if not s or not s.key or s.finishing or g_gui.currentListener~=self.view or not ownerMatches(s) or not allowed(s.key) then return end
    local key = s.key
    if not s.services[key] then return end
    local focused = FocusManager:getFocusedElement()
    if focused and focused.upeRow and focused.upeRow~=4 and focused~=s.selection then return end
    if (finance and self.wsFinance or self.wsPay):getIsDisabled() then return end
    if key=="inspection" then
        if (not not cached(s)) ~= (not not s.free) then
            populate(self,s)
            return
        end
        if not finance and not s.reportReady then
            requestInspection(environment.WorkshopScreenExtension,{vehicle=s.vehicle})
        end
        return
    end
    local form = s.forms[key]
    if not form or s.cost<=0 or quote(form,key,s.index)~=s.cost then return end
    if finance then
        if key~="tires" and canFinance(s) then form:onFinanceRepair() end
    elseif balance(s)<s.cost then
        summary(self,s)
    elseif key=="tires" then form:onConfirm()
    else form:onPayCash() end
end

function Workshop:pay() checkout(self,false) end
function Workshop:finance() checkout(self,true) end

local icons = {repairLabelIcon="fsk_repair",repaintLabelIcon="percentage",tiresLabelIcon="fsk_tire",
    inspectTitleIcon="inspect",reportTitleIcon="inspect",guideTitleIcon="lightbulb",historyTitleIcon="calendar",
    paymentIcon="cash",systemIcon1="sys_engine",systemIcon2="sys_hydraulic",systemIcon3="sys_electrical"}

local function connect(controller,root)
    controller.view = root
    local function bind(parent)
        for _,el in ipairs(parent.elements or {}) do
            if el.id and el.id~="" then controller[el.id]=el end
            bind(el)
        end
    end
    bind(root)
    for id,name in pairs(icons) do
        local path = environment.UsedPlus.MOD_DIR.."gui/icons/"..name..".dds"
        if fileExists(path) then controller[id]:setImageFilename(path) else controller[id]:setVisible(false) end
    end
    for i=1,5 do
        local meter = controller["meter"..i]
        local draw = meter.draw
        function meter:draw(...)
            draw(self,...)
            if self.level and self.level>0 then
                local l,b,r,t = self:getBorders()
                drawFilledRect(l,b,(r-l)*math.min(1,self.level),t-b,self.tint[1],self.tint[2],self.tint[3],1)
            end
        end
    end
    local controls = {}
    for row,key in ipairs(rows) do
        for i=1,counts[key] do
            local btn=controller[key..i]
            btn.upeRow = key=="inspection" and 2 or row
            if key~="inspection" then
                btn.upeChoice,btn.upeIndex=key,i
                local draw = btn.draw
                function btn:draw(...)
                    draw(self,...)
                    local l,b,r,t=self:getBorders()
                    local active=controller.session and controller.session.selection==self
                    local c=active and mint or edge
                    local px=active and 2 or 1
                    drawOutlineRect(l,b,r-l,t-b,px*g_pixelSizeX,px*g_pixelSizeY,c[1],c[2],c[3],1)
                end
            end
            table.insert(controls,btn)
        end
    end
    local slots = {{0,272},{275,189},{466,154}}
    for i,id in ipairs({"wsPay","wsFinance","wsBack"}) do
        local el=controller[id]
        el.upeRow,el.upeWorkshopSlot = 4,slots[i]
        table.insert(controls,el)
    end
    EnhancedLayouts.scaleAddonDialog(root,controller)
    controller.navigation=EnhancedNavigation.attachWorkshop(root,controller,controls)
    controller.workshopEnvironment=environment
end

local function loadHost()
    local existing=g_gui.guis[guiName]
    if existing and existing.target.workshopEnvironment==environment then return existing.target end
    local controller=MessageDialog.new(nil,workshopMt)
    local focusGui=FocusManager.currentGui
    local ok,err=pcall(function()
        local root=assert(g_gui:loadGui(directory.."gui/VehicleWorkshop.xml",guiName,controller))
        connect(controller,root)
    end)
    if focusGui then FocusManager:setGui(focusGui) end
    if ok then return controller end
    incompatible=true
    Logging.warning("[UsedPlus Enhanced UI] Workshop unavailable: %s",tostring(err))
end

local function open(entry,vehicle,farm,mode,quote,dealerScreen)
    if not vehicle or not g_currentMission or incompatible then return false end
    -- RVB controls its own selected parts and callback. Keep its complete dialog.
    if quote or (environment.ModCompatibility and environment.ModCompatibility.rvbInstalled) then return false end
    if entry=="repair" then
        mode=mode or "repair"
        if mode~="repair" and mode~="repaint" then return false end
        entry=mode
    end
    if host and host.session then
        local s=host.session
        if entry~="report" or s.vehicle~=vehicle or not ownerMatches(s) then return false end
        local ok,ready=pcall(readReport,host,s)
        if not ok or not ready then return false end
        s.reportReady=true
        if g_gui.currentListener==host.view then FocusManager:setGui(guiName) end
        populate(host,s)
        return true
    end
    local s=sourceSession(entry,vehicle,farm or g_currentMission:getFarmId(),dealerScreen)
    if not ownerMatches(s) or (counts[entry] and not s.services[entry]) then return false end
    host=host or loadHost()
    if not host then return false end
    local ok,err=pcall(function()
        for _,key in ipairs(rows) do
            if s.services[key] and key~="inspection" then prepareService(s,key) end
        end
        if s.reportReady then assert(readReport(host,s),"No maintenance data") end
    end)
    if not ok then
        Logging.warning("[UsedPlus Enhanced UI] Using original service dialog: %s",tostring(err))
        return false
    end
    host.session=s
    if g_gui:showDialog(guiName) then return true end
    host.session=nil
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
    if not screen or incompatible or (environment.ModCompatibility and environment.ModCompatibility.rvbInstalled) then return end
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
        if not open("workshop", vehicle, nil, nil, nil, screen) then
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
