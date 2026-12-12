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
dofile("scripts/Navigation.lua")
local function el(id, kind, x, y)
    return {id=id,typeName=kind,text="",state=1,texts={"one","two","three"},
        getBorders=function() return x,y,x+.12,y+.04 end,
        setText=function(self,t) self.text=t end, getText=function(self) return self.text end,
        canReceiveFocus=function(self) return not self.disabled and not self.hidden end,
        getIsVisible=function(self) return not self.hidden end, getIsDisabled=function(self) return self.disabled end,
        setDisabled=function(self,v) self.disabled=v end, setHandleFocus=function() end,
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
tap("MENU_AXIS_LEFT_RIGHT",1,false)
assert(focus==term and term.state==2)
tap("MENU_AXIS_LEFT_RIGHT",-1,true)
assert(focus==field)
tap("MENU_AXIS_UP_DOWN",1,true)
assert(focus==field)
tap("MENU_AXIS_UP_DOWN",1,false)
assert(focus==row)
tap("MENU_AXIS_LEFT_RIGHT",-1,false)
assert(not loan.eligibleAssets[1].selected)
tap("MENU_AXIS_LEFT_RIGHT",1,false)
assert(loan.eligibleAssets[1].selected)
tap("MENU_AXIS_UP_DOWN",-1,false)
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
print("Passed amount entry, collateral, stick/D-pad separation, modal isolation and lease eligibility.")

-- Exercise the actual keypad controller and the same cached view on its second open.
local padView, padRoot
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
    for id in xml:gmatch('id="([%w]+)"') do elements[id]=el(id,"Button",.2,.4) end
    local r={draw=function()end,getDescendantById=function(_,id)return elements[id]end}
    self.guis[name]=r;padView,padRoot=owner,r
    return r
end
function g_gui:showDialog() self.currentListener=padRoot;padView:onOpen() end
inputMode=1;loan.maxLoanAmount=27000
loan.upeAmountRaw="1000.5"
EnhancedForms.openAmount(loan)
assert(padView.upeApply.disabled)
padView:onDigit1();padView:onDigit2()
padView:onDigit3();padView:onDigit4();padView:onDigit5()
padView:erase();assert(padView.raw=="1234");padView:apply()
assert(loan.loanAmount==1234 and padView.owner==nil and g_gui.currentListener==root)
EnhancedForms.openAmount(loan);padView:onDigit9();padView:cancel()
assert(loan.loanAmount==1234)
loan.maxLoanAmount = 0
EnhancedForms.openAmount(loan)
padView:onDigit1(); padView:onDigit0(); padView:onDigit0(); padView:onDigit0()
assert(padView.upeReadout:getText()=="1000" and padView.upeApply.disabled)
padView:apply()
assert(padView.owner==loan and loan.loanAmount==1234)
padView:cancel()
print("Passed keypad replace, erase, apply, cancel and repeat-open checks.")
