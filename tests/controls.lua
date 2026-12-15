-- Run from the repository root with Lua 5.1+.
local keys = {"MENU_AXIS_LEFT_RIGHT","MENU_AXIS_UP_DOWN","MENU_ACCEPT","MENU_ACTIVATE","MENU_CANCEL","MENU_BACK"}
InputAction = {}
for _, key in ipairs(keys) do InputAction[key] = key end
Input = {KEY_lctrl=1, KEY_rctrl=2, isKeyPressed=function() return false end}
GS_INPUT_HELP_MODE_GAMEPAD = 1
local inputMode = 1
g_inputBinding = {getInputHelpMode=function() return inputMode end}
g_pixelSizeX, g_pixelSizeY, g_time = 1/1920, 1/1080, 1000
local focus
FocusManager = {getFocusedElement=function() return focus end, setFocus=function(_,el) focus=el;return true end}
local forwarded = 0
Gui = {onMenuInput=function() forwarded=forwarded+1 end, onReleaseMovement=function() end, keyEvent=function() end}
dofile("scripts/FormControls.lua")
dofile("scripts/ButtonTypography.lua")
dofile("scripts/Navigation.lua")
local function el(id, kind, x, y)
    return {id=id,typeName=kind,text="",state=1,texts={"one","two","three"},
        getBorders=function() return x,y,x+.12,y+.04 end,
        setText=function(self,t) self.text=t end, getText=function(self) return self.text end,
        canReceiveFocus=function(self) return not self.disabled and not self.hidden end,
        getIsVisible=function(self) return not self.hidden end, getIsDisabled=function(self) return self.disabled end,
        setVisible=function(self,v) self.hidden=not v end, setDisabled=function(self,v) self.disabled=v end, setHandleFocus=function() end,
        setState=function(self,n,notify) self.state=n;if notify and self.onClickCallback then self.onClickCallback(self.owner,self) end end,
        getState=function(self) return self.state end, onFocusActivate=function(self) self.hits=(self.hits or 0)+1 end}
end
local value = EnhancedForms.amountValue
assert(value("$12,345",27000)==12345 and value("1000",1000)==1000)
for _,raw in ipairs({"", "-2000", "999", "1000.50", "1,00,0", "123,45", "2e3", "27001", "NaN"}) do assert(not value(raw,27000),raw) end

local field = el("upeLoanAmount","TextInput",.12,.60)
local term = el("termSlider","MultiTextOption",.42,.60)
local row = el("assetBtn1","Button",.12,.79)
local loan = {loanAmount=8000,maxLoanAmount=27000,pageOffset=0,eligibleAssets={{selected=true}},
    acceptButton=el("acceptButton","Button",.78,.22), updateDisplay=function() end,
    populateLoanAmountOptions=function(self) self.loanAmount=5000 end,
    setFarmId=function(self) self:populateLoanAmountOptions();self:updateDisplay() end,
    calculatePayments=function(self) self.quoted=self.loanAmount end,
    toggleAsset=function(self,i) self.eligibleAssets[i].selected=not self.eligibleAssets[i].selected end}
loan.acceptButton.parent = {name="upeFooterActions"}
loan.acceptButton.inputActionName = "MENU_CANCEL"
local root = {getDescendantById=function(_,id) if id=="upeLoanAmount" then return field end end}
EnhancedForms.install(root,loan,"TakeLoanDialog")
field.onTextChangedCallback(loan,field,"12,345")
assert(loan.quoted==12345 and loan.loanAmount==12345 and field.text=="12,345")
loan:populateLoanAmountOptions()
assert(loan.loanAmount==12345)
loan.maxLoanAmount=9000
loan:populateLoanAmountOptions();loan:updateDisplay()
assert(loan.loanAmount==0 and loan.acceptButton.disabled and field.text=="12,345")
loan:setFarmId(2)
assert(loan.upeAmountRaw==nil and field.text=="5000")
g_gui = setmetatable({currentListener=root,isInputListening=true},{__index=Gui})
EnhancedNavigation.attach(root,loan,{buttons={row,field,term,loan.acceptButton}})
local function press(key,v,analog)
    g_gui.frameInputHandled=false
    g_gui:onMenuInput(key,v or 1,nil,analog or false)
end
local function tap(key,v,analog)
    press(key,v,analog)
    g_gui:onReleaseMovement(key)
end
focus=field
press("MENU_AXIS_LEFT_RIGHT",.20,true)
assert(focus==field)
tap("MENU_AXIS_LEFT_RIGHT",.9,true)
assert(focus==term and term.state==1)
tap("MENU_AXIS_UP_DOWN",-1,false)
assert(focus==term and term.state==1)
tap("MENU_AXIS_LEFT_RIGHT",1,false)
assert(focus==term and term.state==2)
tap("MENU_AXIS_LEFT_RIGHT",-1,true)
assert(focus==field)
tap("MENU_AXIS_UP_DOWN",1,false)
assert(focus==field)
press("MENU_AXIS_LEFT_RIGHT",.15,true)
assert(not g_gui.frameInputHandled)
g_gui:onMenuInput("MENU_AXIS_UP_DOWN",1,nil,true)
assert(focus==row and loan.eligibleAssets[1].selected)
g_gui:onReleaseMovement("MENU_AXIS_UP_DOWN")
tap("MENU_AXIS_LEFT_RIGHT",-1,false)
assert(not loan.eligibleAssets[1].selected)
tap("MENU_AXIS_LEFT_RIGHT",1,false)
assert(loan.eligibleAssets[1].selected)
tap("MENU_AXIS_UP_DOWN",-1,false)
assert(focus==row and loan.eligibleAssets[1].selected)
tap("MENU_AXIS_UP_DOWN",-1,true)
assert(focus==field)
local opened
local originalAmount=EnhancedForms.openAmount
EnhancedForms.openAmount=function(owner) opened=owner end
tap("MENU_ACCEPT")
assert(opened==loan and not loan.acceptButton.hits)
EnhancedForms.openAmount=originalAmount
loan.acceptButton:setDisabled(false);tap("MENU_CANCEL")
assert(loan.acceptButton.hits==1)
loan.acceptButton:setDisabled(true);tap("MENU_CANCEL")
assert(loan.acceptButton.hits==1)

local confirm = el("confirmButton","Button",.7,.1)
local selector = el("modeSelector","MultiTextOption",.13,.7)
local purchase = {itemType="vehicle",canLease=false,leaseSystemEnabled=true,context={currentMode=1},
    currentMode=1,modeSelector=selector,confirmButton=confirm,
    onModeChanged=function(self) self.nativeChange=true; self.currentMode=selector.state; self:updateDisplay() end,
    onConfirmPurchase=function(self) self.confirmed=(self.confirmed or 0)+1 end,
    updateSectionVisibility=function(self) self.visibleMode=self.currentMode end,
    updateDisplay=function(self) confirm:setDisabled(not self:isModeAvailable()) end,
    isModeAvailable=function(self) return self.context.currentMode~=3 or self.canLease end}
EnhancedForms.install(root,purchase,"UnifiedPurchaseDialog")
selector.state=3
selector.onClickCallback(purchase)
assert(not purchase.nativeChange and purchase.visibleMode==3 and purchase.context.currentMode==3 and confirm.disabled)
confirm.onClickCallback(purchase)
assert(not purchase.confirmed)
purchase.canLease=true
selector.onClickCallback(purchase);confirm.onClickCallback(purchase)
assert(purchase.nativeChange and not confirm.disabled and purchase.confirmed==1)
purchase.canLease=false;selector.state=1
selector.onClickCallback(purchase);confirm.onClickCallback(purchase)
assert(purchase.currentMode==1 and purchase.confirmed==2)

-- Other menus, nested dialogs and irrelevant actions always reach the game.
g_gui.currentListener={}
local before=forwarded
tap("MENU_AXIS_LEFT_RIGHT",1,true)
assert(forwarded==before+1)
g_gui.currentListener=root
tap("MENU_PAGE_NEXT")
assert(forwarded==before+2)
inputMode=0;focus=field;field.forcePressed=true
tap("MENU_AXIS_LEFT_RIGHT",-1,false)
assert(focus==field and term.state==2)
-- The dashboard uses currentPage inside the shared FS25 menu.
local dashboard={}
local menu={target={currentPage=dashboard}}
local cells={el("topLeft","Button",.1,.8),el("topRight","Button",.4,.8),
    el("bottomRight","Button",.4,.3),el("bottomLeft","Button",.1,.3)}
EnhancedNavigation.attach(root,dashboard,{buttons=cells},dashboard)
inputMode,focus,g_gui.currentListener,g_gui.currentGui=1,cells[1],menu,menu
for i,dir in ipairs({1,-1,-1,1}) do
    local axis=i%2==1 and "MENU_AXIS_LEFT_RIGHT" or "MENU_AXIS_UP_DOWN"
    tap(axis,dir,false)
    assert(focus==cells[i])
    tap(axis,dir,true)
    assert(focus==cells[i%4+1] and not focus.hits)
end
menu.target.currentPage={}
local count=forwarded
tap("MENU_AXIS_UP_DOWN",-1,true)
assert(forwarded==count+1 and focus==cells[1])
g_gui.currentGui=nil

-- The inspection quotes are individual actions. Browsing cannot order one.
local offer={name="UsedVehiclePreviewDialog",getDescendantById=function()end}
local quick=el("tierQuickButton","Button",.1,.5)
local standard=el("tierStandardButton","Button",.4,.5)
local scope=EnhancedNavigation.attach(offer,{}, {buttons={quick,standard}})
g_gui.currentListener,focus,inputMode=offer,quick,1
EnhancedNavigation.refresh(scope)
assert(#scope.prompts==2 and scope.prompts[1].key=="LS" and scope.prompts[1].label=="Move focus")
tap("MENU_AXIS_LEFT_RIGHT",1,false)
assert(focus==quick)
tap("MENU_AXIS_LEFT_RIGHT",1,true)
assert(focus==standard)
inputMode=0
tap("MENU_AXIS_LEFT_RIGHT",-1,false)
assert(focus==quick and not quick.hits and not standard.hits)
g_gui.currentListener=root
print("Passed amount entry, collateral, stick/D-pad separation, offer browsing, modal isolation and lease eligibility.")

-- Exercise the actual keypad controller and the same cached view on its second open.
local padView, padRoot, hint
local scale = 1
g_gameSettings={getValue=function() return scale end}
g_currentModDirectory = "./"
dofile("scripts/FormControls.lua")
Class=function(c,base) setmetatable(c,{__index=base});return {__index=c} end
MessageDialog={new=function(_,mt)return setmetatable({},mt)end,onOpen=function()end,onClose=function()end,
    close=function(self) self:onClose();g_gui.currentListener=root end}
EnhancedLayouts={scaleAddonDialog=function()end}
g_i18n={getText=function(_,key)return key end}
g_gui.guis={}
function g_gui:loadGui(filename,name,owner)
    local file=assert(io.open(filename,"r"))
    local xml=file:read("*a");file:close()
    local elements={}
    for id, x, y in xml:gmatch('id="(upeDigit%d)".-position="(%d+)px %-(%d+)px"') do
        elements[id] = el(id, "Button", tonumber(x)/460, 1-tonumber(y)/460)
    end
    for id in xml:gmatch('id="([%w]+)"') do
        elements[id] = elements[id] or el(id,"Button",.2,.4)
        elements[id].setInputAction = function(button,action) button.inputActionName=action end
    end
    for id, callback in xml:gmatch('<Button [^>]-id="([%w]+)"[^>]-onClick="([%w]+)"') do
        elements[id].onFocusActivate=function() owner[callback](owner) end
    end
    hint=elements.upeKeypadHint
    hint.draw=function()end
    local x,y,w,h=xml:match('id="upeKeypadHint".-position="(%d+)px %-(%d+)px" size="(%d+)px (%d+)px"')
    local zero, keyHeight=xml:match('id="upeDigit0".-position="%d+px %-(%d+)px" size="%d+px (%d+)px"')
    local actions=xml:match('id="upeApply".-position="%d+px %-(%d+)px"')
    assert(tonumber(y)>=zero+keyHeight and y+h<=tonumber(actions))
    hint.getBorders=function()
        local factor=scale*1.35/(1080*g_pixelSizeY)
        local left=.5+(x-230)*factor*g_pixelSizeX
        local top=.5+(230-y)*factor*g_pixelSizeY
        return left,top-h*factor*g_pixelSizeY,left+w*factor*g_pixelSizeX,top
    end
    local r={draw=function() hint:draw() end,getDescendantById=function(_,id)return elements[id]end}
    self.guis[name]=r;padView,padRoot=owner,r
    return r
end
function g_gui:showDialog() self.currentListener=padRoot;padView:onOpen() end
inputMode=1;loan.maxLoanAmount=27000
loan.upeAmountRaw="1000.5"
EnhancedForms.openAmount(loan)
assert(padView.upeApply.disabled)
press("MENU_AXIS_LEFT_RIGHT",1,true)
assert(focus == padView.upeDigit1 and not g_gui.frameInputHandled)
g_gui:onMenuInput("MENU_AXIS_LEFT_RIGHT",1,nil,false)
assert(focus.id == "upeDigit2")
tap("MENU_AXIS_UP_DOWN",-1,true)
assert(focus.id == "upeDigit2")
tap("MENU_AXIS_UP_DOWN",-1,false)
assert(focus.id == "upeDigit5")
-- Draw the real help row with a remapped confirm button and keyboard binding.
local labels={}
local glyphCenter
local function drawn(key,x,y,width,height)
    local l,b,r,t=hint:getBorders()
    assert(x>=l-1e-7 and x+width<=r+1e-7 and y>=b-1e-7 and y+height<=t+1e-7,key)
    if #labels%2==0 then glyphCenter=y+height/2
    else assert(math.abs(glyphCenter-y-height/2)<1e-7,key) end
    table.insert(labels,key)
end
RenderText={ALIGN_LEFT=0,VERTICAL_ALIGN_MIDDLE=1,VERTICAL_ALIGN_BASELINE=0}
setTextAlignment=function() end
setTextBold=function() end
setTextColor=function() end
setTextVerticalAlignment=function() end
g_screenAspectRatio=16/9
getTextWidth=function(size,label) return size*#label*.5/g_screenAspectRatio end
renderText=function(x,y,size,label)
    local height = 1/g_pixelSizeY
    assert(math.abs(size*height - math.max(18, height/60)*scale)<1e-8)
    drawn(label,x,y-size/2,getTextWidth(size,label),size)
end
ButtonOverlay={new=function() return {
    setColor=function()end,
    getButtonWidth=function(_,key,h)return h*(.7+.3*#key)/g_screenAspectRatio end,
    renderButton=function(self,key,x,y,h)drawn(key,x,y,self:getButtonWidth(key,h),h) end
} end}
Binding={AXIS_COMPONENT={POSITIVE=1}}
g_inputDisplayManager={
    getControllerSymbolOverlays=function(_,action)
        assert(action=="MENU_ACCEPT")
        return {buttons={{renderCustom=function(_,x,y,w,h) drawn("bound icon",x,y,w,h) end}}}
    end,
    getKeyboardInputActionKey=function(_,action)
        assert(action=="MENU_ACTIVATE")
        return "F9"
    end}
press("MENU_AXIS_LEFT_RIGHT",1,false)
assert(focus.id=="upeDigit5","direction repeated before the initial delay")
g_gui:onReleaseMovement("MENU_AXIS_LEFT_RIGHT")
press("MENU_AXIS_LEFT_RIGHT",1,false)
assert(focus.id=="upeDigit6")
padRoot:draw()
assert(padView.upeApply.inputActionName == "MENU_CANCEL" and padView.upeErase.inputActionName == "MENU_ACTIVATE")
assert(table.concat(labels,",")=="D-pad,Choose key,bound icon,Enter digit")
labels={}
inputMode=0
padRoot:draw()
assert(table.concat(labels,",")=="Arrows,Choose key,Tab / Shift+Tab,Focus,0–9,Type,F9,Enter digit")
assert(padView.upeApply.inputActionName == "MENU_ACCEPT" and padView.upeErase.inputActionName == "MENU_CANCEL")
focus=padView.upeDigit1
tap("MENU_AXIS_LEFT_RIGHT",1,false)
assert(focus.id=="upeDigit2","keyboard inherited a held D-pad direction")
for _,res in ipairs({{1280,800},{1920,1080},{3440,1440},{3840,2160}}) do
    g_pixelSizeX,g_pixelSizeY,g_screenAspectRatio=1/res[1],1/res[2],res[1]/res[2]
    for _,ui in ipairs({.75,1,1.1,1.25}) do
        scale=ui
        for _,mode in ipairs({1,0}) do
            inputMode=mode; labels={}; padRoot:draw()
            assert(#labels==(mode==1 and 4 or 8))
        end
    end
end
print("Passed keypad hint bounds and centering at four resolutions and four UI scales.")
g_pixelSizeX,g_pixelSizeY,g_screenAspectRatio,scale=1/1920,1/1080,16/9,1
inputMode=1
padView:onDigit1();padView:onDigit2()
padView:onDigit3();padView:onDigit4();padView:onDigit5()
padView:erase();assert(padView.raw=="1234")
press("MENU_AXIS_LEFT_RIGHT",1,false)
padView:apply()
g_gui:onReleaseMovement("MENU_AXIS_LEFT_RIGHT")
assert(loan.loanAmount==1234 and padView.spec==nil and g_gui.currentListener==root)
EnhancedForms.openAmount(loan)
tap("MENU_AXIS_LEFT_RIGHT",1,false)
assert(focus.id=="upeDigit2","reopened keypad inherited a held direction")
padView:onDigit9();padView:cancel()
assert(loan.loanAmount==1234)
loan.maxLoanAmount = 0
EnhancedForms.openAmount(loan)
padView:onDigit1(); padView:onDigit0(); padView:onDigit0(); padView:onDigit0()
assert(padView.upeReadout:getText()=="1000" and padView.upeApply.disabled)
padView:apply()
assert(padView.spec~=nil and loan.loanAmount==1234)
padView:cancel()
print("Passed keypad replace, erase, apply, cancel and repeat-open checks.")

-- One registered modal serves two independent numeric editors. Changing the
-- current listing while it is open must not redirect a price edit to another row.
local listing = {id="tractor", status="searching", askingPrice=1500, vehicleName="Tractor"}
local sales = {activeSaleListings={listing}, onEditSaleClick=function(self) self.native=true end,
    onEditPriceInputComplete=function(self,text) self.edited=self.pendingEditListing.id; self.price=text end}
EnhancedForms.installPriceEntry(sales)
inputMode=0
sales:onEditSaleClick(0)
assert(sales.native and g_gui.currentListener==root)
inputMode=1
sales:onEditSaleClick(0)
assert(g_gui.currentListener==padRoot and padView.upeCaption.text=="upeui_askingPrice" and not padView.upeDecimal.hidden)
g_pixelSizeX,g_pixelSizeY,g_screenAspectRatio=1/1280,1/800,1.6
inputMode=0;labels={};padRoot:draw()
assert(labels[5]=="0–9 / .","listing still shows whole-number shortcuts")
inputMode=1;padRoot:draw()
g_pixelSizeX,g_pixelSizeY,g_screenAspectRatio=1/1920,1/1080,16/9
padView:onDigit1(); padView:onDecimal(); padView:onDecimal(); padView:onDigit5()
assert(padView.raw=="1.5")
padView:apply()
assert(sales.edited=="tractor" and sales.price=="1.5" and loan.loanAmount==1234)
sales:onEditSaleClick(0)
listing.status="pending"
padView:onDigit9(); padView:apply()
assert(padView.upeApply.disabled and sales.price=="1.5")
padView:cancel()
EnhancedForms.openAmount(loan)
assert(padView.upeDecimal.hidden)
padView:cancel()

local numeric=el("editable","TextInput",0,0)
numeric.imeKeyboardType="numeric"
numeric.raiseCallback=function(self,key) self[key]=true end
EnhancedForms.bindNumberField(numeric)
inputMode=0; numeric:onFocusActivate()
assert(numeric.hits==1 and padView.spec==nil)
inputMode=1; numeric:onFocusActivate()
padView:onDigit6(); padView:apply()
assert(numeric.text=="6" and numeric.onTextChangedCallback and numeric.onEnterPressedCallback)

local notice=el("upeLoanNotice","GuiElement",0,0)
local reason=el("upeLoanReason","Text",0,0)
local noticeRoot={getDescendantById=function(_,id)
    return ({upeLoanAmount=field,upeLoanNotice=notice,upeLoanReason=reason})[id]
end}
local quote={acceptButton=loan.acceptButton, populateLoanAmountOptions=function()end, calculatePayments=function()end,
    setFarmId=function()end,updateDisplay=function()end,eligibleAssets={{}}, selectedCollateral={{}},
    maxLoanAmount=0, creditMultiplier=.2, existingDebt=118228, isCreditSystemEnabled=function()return true end}
local strings={upeui_creditDebtLimit="Debt %.0f%% %s", upeui_creditLimit="Credit %.0f%% %s",
    upeui_capacity="Capacity %s",upeui_amountRange="Range %s %s",upeui_noAssets="No eligible assets"}
g_i18n.getText=function(_,key)return strings[key] or key end
g_i18n.formatMoney=function(_,n)return "$"..n end
EnhancedForms.install(noticeRoot,quote,"TakeLoanDialog")
quote:updateDisplay();assert(not notice.hidden and reason.text=="Debt 20% $1000")
quote.existingDebt=0;quote:updateDisplay();assert(reason.text=="Credit 20% $1000")
quote.isCreditSystemEnabled=function()return false end;quote:updateDisplay();assert(reason.text=="Capacity $1000")
quote.maxLoanAmount=5000;field.onTextChangedCallback(quote,field,"6666")
assert(reason.text=="Range $1000 $5000" and not notice.hidden)
field.onTextChangedCallback(quote,field,"5000");assert(notice.hidden)
quote.selectedCollateral={};quote.eligibleAssets={};quote:updateDisplay()
assert(not notice.hidden and reason.text=="No eligible assets")
print("Passed shared numeric entry, per-field validation, stale listing and loan notice checks.")
