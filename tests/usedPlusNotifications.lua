-- Optional integration tests. Point USEDPLUS_ROOT at an extracted UsedPlus mod.
local root=os.getenv("USEDPLUS_ROOT")
if not root then return end
local manifest=assert(io.open(root.."/modDesc.xml"))
local version=assert(manifest:read("*a"):match("<version>(.-)</version>"))
manifest:close()
local function ignore() end
function Class(class) return {__index=class} end
Event={new=function(mt) return setmetatable({},mt) end}
InitEventClass=ignore
Utils={appendedFunction=function(_,extra) return extra end}
Logging={info=ignore,warning=ignore}
function addModEventListener(o) listener=o end
local function peer(farm)
    return {farmId=farm,getIsServer=function() return false end, sendEvent=function(self,event) table.insert(self,event) end}
end
local function test(path,version)
    local p1,p2,other=peer(1),peer(1),peer(2)
    local farm={money=100000}
    local owner=0
    local host=0
    local env=setmetatable({UsedPlus={VERSION=version,logInfo=ignore,logDebug=ignore,logWarn=ignore,logError=ignore,logTrace=ignore}},{__index=_G})
    FS25_UsedPlus=env
    Mission00={onStartMission=ignore}
    g_server={clientConnections={p1,p2,other}}
    g_currentMission={missionDynamicInfo={isMultiplayer=true},getIsServer=function() return true end,
        getPlayerByConnection=function(_,c) return c end,getFarmId=function() return 1 end,
        addMoney=function(self,amount,id) assert(self==g_currentMission and id==1);farm.money=farm.money+amount end,
        addIngameNotification=function() host=host+1 end}
    g_currentMission.addMoneyChange=g_currentMission.addMoney
    g_messageCenter={publish=ignore}
    MessageType={FARM_PROPERTY_CHANGED=3}
    MoneyType={PURCHASE_LAND=3,OTHER=4}
    FSBaseMission={INGAME_NOTIFICATION_OK=1,INGAME_NOTIFICATION_CRITICAL=2,INGAME_NOTIFICATION_INFO=3}
    g_farmManager={getFarmById=function()return farm end}
    g_farmlandManager={getFarmlandById=function()return {}end,getFarmlandOwner=function() return owner end,
        setLandOwnership=function(_,_,id) owner=id end}
    FarmlandManager={NO_OWNER_FARM_ID=0}
    g_i18n={formatMoney=function(_,n)return tostring(n)end,getText=function(_,key)
        local t={usedplus_notification_landPurchased="Purchased %s for %s",usedplus_notification_paymentProcessed="Paid %s for %s",usedplus_notification_dealPaidOff="Payoff %s",usedplus_notification_searchCancelled="Cancelled %s"}
        return t[key] or key end}
    SyncStatisticsEvent={broadcastForFarm=ignore}
    SyncFinanceDealsEvent={broadcastUpdateDeal=ignore,broadcastAddForFarm=ignore,broadcastForFarm=ignore}
    SyncSearchesEvent={broadcastFullForFarm=ignore,broadcastForFarm=ignore,broadcastAddForFarm=ignore}
    for _,file in ipairs({"utils/NetworkSecurity","events/TransactionResponseEvent","events/LandEvents","events/FinanceEvents","events/LeaseEvents","events/SaleEvents","events/UsedMarketEvents","events/RepairVehicleEvent","events/MaintenanceEvents","events/ServiceTruckDiscoveryEvent","events/SetPaymentConfigEvent","managers/UsedVehicleManager","managers/FinanceManager","managers/usedvehicle/VehicleSearchSystem","managers/usedvehicle/VehicleInspection","managers/VehicleSaleManager","specializations/maintenance/MaintenanceWarnings"}) do
        assert(loadfile(path.."/src/"..file..".lua","t",env))()
    end
    local before={}
    for name,class in pairs(env) do if type(class)=="table" and class.run then before[name]=class.run end end
    dofile("scripts/NotificationRouting.lua")
    dofile("scripts/PurchaseCompatibility.lua")
    Mission00.onStartMission(g_currentMission)
    local count=0
    for name,fn in pairs(before)do if env[name].run~=fn then count=count+1 end end
    assert(count==25,count)
    env.PurchaseLandCashEvent.new(1,5,20000,"Parcel 5",20000):run(p1)
    assert(farm.money==80000 and owner==1 and #p1==1 and p1[1].text=="Purchased Parcel 5 for 20000")
    env.PurchaseLandCashEvent.new(1,5,20000,"Parcel 5",20000):run(p2)
    assert(#p2==1 and p2[1].messageKey=="usedplus_mp_error_land_owned" and farm.money==80000)
    local deal={farmId=1,id="a",currentBalance=1000,interestRate=0,itemName="Tractor",totalInterestPaid=0}
    env.g_financeManager=setmetatable({isServer=true,deals={a=deal},dealsByFarm={{deal}},incrementStatistic=ignore},{__index=env.FinanceManager})
    env.FinancePaymentEvent.new("a",200,1):run(p1)
    assert(deal.currentBalance==800 and #p1==2 and p1[2].text=="Paid 200 for Tractor")
    env.FinancePaymentEvent.new("a",800,1):run(p2)
    assert(deal.currentBalance==0 and #p2==2 and p2[2].text=="Payoff Tractor")
    local search={farmId=1,id="b",status="active",storeItemName="Loader",cancel=ignore}
    env.g_usedVehicleManager=setmetatable({isServer=true,activeSearches={b=search}},{__index=env.UsedVehicleManager})
    env.CancelSearchEvent.new("b"):run(p1)
    assert(#p1==3 and p1[3].text=="Cancelled Loader")
    assert(host==0 and #other==0)
    env.g_usedVehicleManager:notifyInspectionComplete({storeItemName="Test"}, {}, 2)
    assert(#other==1 and other[1].messageKey=="usedplus_inspection_complete" and other[1].messageArg2=="Test" and host==0)
    local vehicle={spec_usedPlusMaintenance={},getIsControlled=function()return true end,getOwnerConnection=function() return p2 end}
    env.UsedPlusMaintenance.showWarning(vehicle,"Oil",1234)
    assert(#p2==3 and p2[3].duration==1234 and p2[3].text=="Oil")
    listener:deleteMap()
    for name,fn in pairs(before)do assert(env[name].run==fn) end
    print(version,count,"UsedPlus request handlers installed and removed. Land, payment, payoff, search, inspection and warning tests passed.")
end
test(root,version)
