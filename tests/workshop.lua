-- Lua 5.4. Set USEDPLUS_ROOT to exercise the actual UsedPlus quote, payment
-- and degradation code with stand-ins for the FS25 GUI and event transport.
local function noop() end
local function read(path)
    local f=assert(io.open(path))
    local data=f:read("*a")
    f:close()
    return data
end
local function widget()
    return {
        setDisabled=function(self,v) self.disabled=v end,
        setSelected=function(self,v) self.selected=v end,
        setVisible=function(self,v) self.visible=v end,
        setText=function(self,v) self.text=v end,
        getText=function(self) return self.text end,
        getIsDisabled=function(self) return self.disabled end,
        getIsActive=function(self) return self.visible~=false and not self.disabled end,
        setTextColor=noop,setImageFilename=noop,draw=noop
    }
end

local strings={}
for key,value in read("modDesc.xml"):gmatch('<text name="(.-)"><en>(.-)</en>') do strings[key]=value end
g_i18n={getText=function(_,k)
    if k:match("^upeui_") then return assert(strings[k],k) end
    return k
end,formatMoney=function(_,n)return "$"..n end}
local host,listener,order,finance,confirm,tires
local requests=0
local farm={money=51500}
local spec={maxReliabilityCeiling=.99,workhorseLemonScale=.5,
    maxEngineDurability=1,maxHydraulicDurability=1,maxElectricalDurability=1,
    engineReliability=.99,hydraulicReliability=.35,electricalReliability=.99,
    oilLevel=.82,hydraulicFluidLevel=.69,tireCondition=.48,tireQuality=2,
    failureCount=0,repairCount=1,totalRepairCost=100,purchasedUsed=false}
local v={ownerFarmId=1,spec_wheels={wheels={1,2}},spec_usedPlusMaintenance=spec,id=42,
    getName=function()return "Test tractor" end,getDamageAmount=function()return .24 end,
    getWearTotalAmount=function()return .36 end}
local dealer={vehicle=v,repairButton=widget(),repaintButton=widget(),usedPlusInspectButton=widget(),usedPlusTiresButton=widget()}
local entry={name="WorkshopScreen",target=dealer}
g_farmManager={getFarmById=function()return farm end}
g_currentMission={getFarmId=function()return 1 end,environment={dayTime=0},addIngameNotification=noop,
    getMoney=function()return farm.money end,removeUpdateable=noop,
    addUpdateable=function(_,o)o:update(16);o:update(16) end}
g_storeManager={getItemByXMLFilename=function()return {price=11000,name="Test tractor"} end}
StoreItemUtil={getDefaultPrice=function()return 11000 end}
Wearable={calculateRepairPrice=function()return 720 end,calculateRepaintPrice=function()return 600 end}
UIHelper={Vehicle={getFullName=v.getName},Text={formatMoney=tostring}}
FSBaseMission={}
Gui,MessageDialog={}, {new=function(_,mt)return setmetatable({},mt) end,onOpen=noop,onClose=noop}
function Class(class) return {__index=class} end
function addModEventListener(o) listener=o end
function fileExists() return false end
Logging={warning=function(fmt,msg)error(fmt:format(msg))end}
g_currentModDirectory=""
local focus
FocusManager={setGui=noop,setFocus=function(_,el)focus=el end,getFocusedElement=function()return focus end}
EnhancedNavigation={openWorkshop=function(_,el)focus=el end,attachWorkshop=function(_,_,list)assert(#list==15);return {} end}
EnhancedLayouts={scaleAddonDialog=noop}
g_gui={currentGui=entry,currentListener=entry,guis={}}
function g_gui:loadGui(path,name,target)
    local root={target=target,name=name,elements={}}
    host=target
    local seen={}
    for tag in read(path):gmatch('<[^>]+>') do
        local id=tag:match('id="(.-)"')
        if id then
            assert(not seen[id],id)
            seen[id]=true
            local el=widget()
            el.id=id
            local click=tag:match('onClick="(.-)"')
            if click then el.click=assert(target[click],click) end
            table.insert(root.elements,el)
        end
        local key=tag:match('%$l10n_(.-)"')
        if key then assert(strings[key],key) end
    end
    self.guis[name]=root
    return root
end
function g_gui:showDialog(name)
    self.currentListener=self.guis[name]
    host:onOpen()
    return host.view
end
function g_gui:closeDialogByName()
    host:onClose()
    self.currentListener=self.currentGui
end
UsedPlus={MOD_DIR="",logDebug=noop,logTrace=noop,logInfo=noop,logError=error,logWarn=noop}
UsedPlusSettings={get=noop,isSystemEnabled=function()return true end}
RepairVehicleEvent={sendToServer=function(...)order={...} end}
ReplaceTiresEvent={sendToServer=function(...)tires={...} end}
InfoDialog={show=noop}
YesNoDialog={show=function(cb,target)confirm=function(yes)cb(target,yes)end end}
DialogLoader={show=function(name,method,...)
    if name=="RepairFinanceDialog" then finance={...} end
    return "original"
end}
WorkshopScreenExtension={tryCreateInspectButton=noop,onInspectClick=function()requests=requests+1 end}
local source=os.getenv("USEDPLUS_ROOT")
if source then
    for _,file in ipairs({"specializations/maintenance/MaintenanceConfig","specializations/maintenance/MaintenanceWarnings",
        "specializations/maintenance/MaintenanceReliability","gui/RepairDialog","gui/TiresDialog","gui/MaintenanceReportDialog"}) do
        dofile(source.."/src/"..file..".lua")
    end
    RepairDialog.refreshWorkshopScreen=noop
else
    -- The standalone test still exercises the XML, Dealer and report gate.
    MaintenanceReportDialog={show=noop}
    UsedPlusMaintenance={CONFIG={}}
    RepairDialog={new=function()return {setVehicle=function(self,o)self.vehicle=o;self.currentDamage=.24;self.currentWear=.36;self.repairPercent=50;self.repaintPercent=50 end,
        calculateCosts=function(self)self.totalCost=360 end,getConditionAfterRepair=function()return .88 end,
        getPaintAfterRepaint=function()return .82 end}end}
    TiresDialog={new=function()return {setVehicle=function(self,o)self.vehicle=o;self.currentQuality=2 end,
        getCostForQuality=function()return 550 end}end}
end
EnhancedStyle={caption=function(t)return t end}
FS25_UsedPlus=_G
dofile("scripts/VehicleWorkshop.lua")
listener:loadMap()
local launcher,inspect=dealer.usedPlusTiresButton,dealer.usedPlusInspectButton
launcher.text,launcher.onClickCallback,inspect.inputActionName="Tires",noop,"MENU_EXTRA_1"
for i=1,2 do WorkshopScreenExtension:tryCreateInspectButton(dealer) end
assert(launcher.text=="Workshop" and not inspect.visible and not inspect.inputActionName)
local launch=launcher.onClickCallback
launch()
assert(host.session.key=="repair" and host.wsCost.text=="$360" and host.wsResult.text=="76% → 88%")
assert(host.inspectionGate.visible and not host.reportPanel.visible)
host.repaint2.click(host)
assert(host.session.key=="repaint" and host.wsResult.text=="64% → 82%")
host.tires2.click(host)
host.inspection1.click(host)
assert(requests==0 and not order and not finance and not tires and not host.wsFinance.visible)
host:pay()
assert(requests==1 and not host.reportPanel.visible)
if source then
    MaintenanceReportDialog:show(v)
    assert(host.reportPanel.visible and not host.inspectionGate.visible and host.session.key=="repair")
    assert(host.after2.text=="↑ 50%" and host.limit2.text=="98%" and host.after1.text=="↓ 98%")
    assert(spec.hydraulicReliability==.35 and spec.repairCount==1)
    host:stepSelection(host.repair2,1)
    assert(host.wsPay.disabled and host.wsFinance.disabled and focus==host.repair3)
    host:pay()
    assert(not confirm and host.wsCost.text=="$360")
    host:chooseRepair3()
    assert(not host.wsPay.disabled and not host.wsFinance.disabled)
    assert(host.wsCost.text=="$540" and host.wsResult.text=="76% → 94%")
    host:chooseRepair4()
    assert(host.wsResult.text=="76% → 100%" and host.after2.text=="↑ 50%")
    host:chooseRepaint2()
    assert(host.wsCost.text=="$300" and host.after2.text=="35%")
    host:pay()
    confirm(false)
    assert(not order and host.session)
    host:pay()
    confirm(true)
    assert(not host.session and order[3]==0 and order[4]==.5 and order[5]==300)
    launch()
    host:chooseRepair1()
    host:finance()
    assert(not host.session and finance[3]==180 and finance[4]==25 and finance[5]==0 and finance[6]=="repair")
    launch()
    host:chooseTires3()
    host:finance()
    assert(host.session and not tires)
    host:pay()
    assert(not host.session and tires[2]==42 and tires[3]==3 and tires[4]==825)
    -- Compare predicted limits and results with a repair on a separate test vehicle.
    for _,dna in ipairs({0,.5,.9,1}) do
        spec.workhorseLemonScale=dna
        spec.maxHydraulicDurability=.46
        launch()
        MaintenanceReportDialog:show(v)
        local copy={}
        for k,val in pairs(spec) do copy[k]=val end
        UsedPlusMaintenance.onVehicleRepaired({spec_usedPlusMaintenance=copy,getName=v.getName},360)
        for j,system in ipairs({"engine","hydraulic","electrical"}) do
            local expected=math.floor(copy[system.."Reliability"]*100+.5).."%"
            assert(host["after"..j].text:match("%d+%%")==expected)
        end
        host:leave()
    end
    farm.money=10
    CreditScore={canFinance=function()return false,600,520 end}
    launch()
    assert(host.wsPay.disabled and host.wsFinance.disabled and host.wsOrderLabel.text:find("520"))
    host:leave()
    farm.money=51500
    CreditScore=nil
    spec.hasFuelLeak,spec.hasFlatTire=true,true
    launch()
    assert(host.session.cost>360 and host.repairHelp.text:find("Fuel leak"))
    host:chooseRepaint2()
    assert(host.session.cost==300)
    host:leave()
    spec.hasFuelLeak,spec.hasFlatTire=false,false
    UsedPlusMaintenance.isInspectionCacheValid=function()return true end
    launch()
    host:chooseInspection1()
    assert(host.session.cost==0 and not host.wsPay.disabled and requests==1)
    host:leave()
    g_gui.currentGui={name="InGameMenu",target={}}
    g_gui.currentListener=g_gui.currentGui
    MaintenanceReportDialog:show(v)
    assert(not host.wsPay.visible and host.repair1.disabled and host.tires1.disabled)
    host:leave()
    g_gui.currentGui,g_gui.currentListener=entry,entry
    print("UsedPlus service isolation, payment, financing, cached report and forecast parity passed.")
else host:leave() end
dealer.repairButton.disabled=true
launch()
assert(host.repair1.disabled and host.session.key=="repaint")
host:leave()
dealer.repaintButton.disabled=true
launch()
assert(host.session.key=="tires")
host:leave()
v.spec_wheels.wheels={}
launch()
assert(host.session.key=="inspection" and host.tires1.disabled and requests==1)
host:leave()
assert(DialogLoader.show("RepairDialog","setVehicle",v,1,"repair",425)=="original")
v.ownerFarmId=2
assert(DialogLoader.show("RepairDialog","setVehicle",v,1,"repair")=="original")
listener:deleteMap()
assert(launcher.text=="Tires" and launcher.onClickCallback==noop and inspect.visible and inspect.inputActionName=="MENU_EXTRA_1")
print("Workshop XML, Dealer entry, service eligibility, inspection gate and lifecycle passed.")
