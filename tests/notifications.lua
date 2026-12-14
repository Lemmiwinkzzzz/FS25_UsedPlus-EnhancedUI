-- Simulate the server, its local player and three remote connections.
local function ignore() end
function Class(t) return {__index=t} end
Event = {new=function(mt) return setmetatable({}, mt) end}
InitEventClass = ignore
Logging = {info=ignore, warning=ignore}
Utils = {appendedFunction=function(_, fn) return fn end}
Mission00 = {onStartMission=ignore}
local listener
function addModEventListener(object) listener=object end
FSBaseMission = {INGAME_NOTIFICATION_OK=1, INGAME_NOTIFICATION_CRITICAL=2, INGAME_NOTIFICATION_INFO=3}
local function peer(farm)
    return {farmId=farm, messages={}, getIsServer=function() return false end,
        sendEvent=function(self, packet) table.insert(self.messages, packet) end}
end
local buyer, colleague, visitor = peer(1), peer(1), peer(2)
local server = {getIsServer=function() return true end}
local localPlayer = peer(1)
function localPlayer:getIsLocal() return true end
g_server = {clientConnections={localPlayer,buyer,colleague,visitor}}
local hud = {}
local mission = {missionDynamicInfo={isMultiplayer=true}, farmId=1}
function mission:getPlayerByConnection(connection) return connection end
function mission:getFarmId() return self.farmId end
function mission:addIngameNotification(level,text)
    assert(self==mission)
    table.insert(hud,{level,text})
end
function mission:showBlinkingWarning(text,duration) table.insert(hud,{"blink",text,duration}) end
function mission:addGameNotification(title,_,text,_,duration) table.insert(hud,{title,text,duration}) end
function mission:addMoney()
    assert(self==mission)
    -- Unrelated callback while handling a request.
    g_currentMission:addIngameNotification(3,"Other mod")
end
g_currentMission=mission
local env=setmetatable({}, {__index=_G})
FS25_UsedPlus=env
env.UsedPlus={VERSION="2.14.2.5"}
env.TransactionResponseEvent={sendToClient=function(connection,_,success,key)
    connection:sendEvent({text=key,success=success})
end}
local function request(e,c) return e.action(c) end
env.PurchaseLandCashEvent={run=request}
env.FinanceVehicleEvent={run=request}
env.CancelSearchEvent={run=request}
env.ServiceTruckPurchaseEvent={run=request}
env.UsedVehicleManager={processSearchesForFarm=function(_,_,action) action() end,
    notifyInspectionComplete=function() error("remote inspection dialog on host") end}
env.FinanceManager={processMonthlyPaymentsForFarm=function(_,farm)
    env.g_currentMission:addIngameNotification(3,"Monthly "..farm)
end}
env.UsedPlusMaintenance={showWarning=function(_,text) env.g_currentMission:showBlinkingWarning(text,3000) end}
BuyVehicleEvent = {new=function(data) return data end, newServerToClient=function(state,data)
    return {state=state,data=data,run=function() table.insert(hud,{"shop",data}) end}
end}
ChainsawCutEvent={readStream=function(_,stream)
    if not stream then error("read error") end
    mission:showBlinkingWarning("Cut failed", 2200)
end}
env.FinanceManager.processVanillaLoanExtraPayments=function()
    for farm=1,2 do
        env.g_currentMission:addMoney(-100,farm)
        env.g_currentMission:addIngameNotification(1,"Payoff "..farm)
    end
end
SellVehicleEvent={run=function(_,connection)
    env.g_currentMission:addIngameNotification(1,"Sale")
    mission:addIngameNotification(1,"Native")
end}
local originalShop=BuyVehicleEvent.newServerToClient
local originalWarning=mission.showBlinkingWarning
local originalHud=mission.addIngameNotification
dofile("scripts/NotificationRouting.lua")
dofile("scripts/PurchaseCompatibility.lua")
Mission00.onStartMission(mission)
Mission00.onStartMission(mission)

local function action(connection, fn)
    return env.FinanceVehicleEvent.run({action=fn,farmId=connection and connection.farmId or 1},connection)
end
local function ok(text) env.g_currentMission:addIngameNotification(1,text) end
local function respond(c,success,key) env.TransactionResponseEvent.sendToClient(c,c.farmId,success,key) end
local a,b,c=action(buyer,function(conn)
    env.g_currentMission:addMoney()
    respond(conn,true,"usedplus_mp_success_financed")
    ok("Details")
    return 4,nil,8
end)
assert(a==4 and b==nil and c==8)
assert(#hud==1 and hud[1][2]=="Other mod")
assert(#buyer.messages==1 and buyer.messages[1].text=="Details")
assert(#colleague.messages==0 and #visitor.messages==0)
action(buyer,function(conn)
    action(colleague,function() ok("Nested") end)
    action(nil,function() ok("Local") end)
    env.g_currentMission:showBlinkingWarning("Refund",3200)
    respond(conn,false,"usedplus_mp_error_purchase_failed")
end)
assert(#buyer.messages==2 and buyer.messages[2].text=="Refund")
assert(#colleague.messages==1 and colleague.messages[1].text=="Nested")
assert(#hud==2 and hud[2][2]=="Local")
action(buyer,function(conn) respond(conn,false,"permission") end)
assert(buyer.messages[3].text=="permission")
local bad=peer(1)
function bad:sendEvent(packet)
    if packet.kind then error("connection closed") end
    table.insert(self.messages,packet)
end
action(bad,function(conn) respond(conn,true,"fallback"); ok("Details") end)
assert(#bad.messages==1 and bad.messages[1].text=="fallback")
action(localPlayer,function() ok("Host") end)
assert(#hud==3 and #localPlayer.messages==0)
env.ServiceTruckPurchaseEvent.run({action=function(conn)
    ok("Service truck")
    conn:sendEvent({text="Existing confirmation"})
end},buyer)
assert(#buyer.messages==4 and #hud==3)
assert(not pcall(action,buyer,function() error("original error") end))
assert(rawget(env,"g_currentMission")==nil and rawget(env,"BuyVehicleEvent")==nil)
ok("Outside")
assert(#hud==4)

local function order(conn)
    return action(conn,function() return env.BuyVehicleEvent.new({ownerFarmId=1}) end)
end
local first, second, own = order(buyer), order(colleague), order(nil)
BuyVehicleEvent.newServerToClient(1,second):run(server)
BuyVehicleEvent.newServerToClient(0,own):run(server)
BuyVehicleEvent.newServerToClient(0,first):run(server)
assert(#hud==5 and hud[5][2]==own)
assert(buyer.messages[5].data==first and colleague.messages[2].data==second)
local abandoned=order(buyer)
buyer.farmId=2
BuyVehicleEvent.newServerToClient(0,abandoned):run(server)
assert(#hud==5 and #buyer.messages==5)
buyer.farmId=1

env.FinanceManager:processMonthlyPaymentsForFarm(1)
env.FinanceManager:processMonthlyPaymentsForFarm(2)
assert(#hud==6 and hud[6][2]=="Monthly 1")
assert(#buyer.messages==6 and #colleague.messages==3 and #visitor.messages==1)
assert(visitor.messages[1].text=="Monthly 2")
env.UsedVehicleManager:notifyInspectionComplete({}, {}, 2)
assert(visitor.messages[2].text=="usedplus_inspection_complete")
local vehicle={getOwnerConnection=function() return visitor end,getIsControlled=function() return true end}
env.UsedPlusMaintenance.showWarning(vehicle,"Low oil")
assert(visitor.messages[3].text=="Low oil" and #hud==6)
ChainsawCutEvent:readStream(true,buyer)
assert(buyer.messages[7].text=="Cut failed")
assert(not pcall(ChainsawCutEvent.readStream,{},false,buyer))
assert(mission.showBlinkingWarning==originalWarning and mission.addIngameNotification==originalHud)
assert(#hud==6)
action(buyer,function() env.g_currentMission:addGameNotification("Purchase", "", "Tractor", nil, 10000) end)

-- Round-trip the stream. Clients must ignore forged or wrong-farm messages.
streamWriteString=table.insert
streamWriteInt32=table.insert
function streamReadString(s) return table.remove(s,1) end
streamReadInt32=streamReadString
local function receive(packet,connection)
    local stream={}
    packet:writeStream(stream, buyer)
    EnhancedNoticeEvent.emptyNew():readStream(stream, connection)
    assert(#stream==0)
end
receive(buyer.messages[1],buyer)
receive(buyer.messages[1],server)
assert(#hud==6)
local host=g_server
g_server=nil
receive(buyer.messages[1],buyer)
receive(visitor.messages[1],server)
assert(#hud==6)
receive(buyer.messages[1],server)
receive(buyer.messages[2],server)
receive(buyer.messages[8],server)
assert(#hud==9 and hud[7][1]==1 and hud[7][2]=="Details")
assert(hud[8][3]==3200 and hud[9][1]=="Purchase" and hud[9][2]=="Tractor" and hud[9][3]==10000)
g_server=host
g_dedicatedServer=true
env.FinanceManager:processVanillaLoanExtraPayments()
assert(#hud==11 and hud[10][2]=="Other mod" and hud[11][2]=="Other mod")
assert(buyer.messages[9].text=="Payoff 1" and colleague.messages[4].text=="Payoff 1")
assert(visitor.messages[4].text=="Payoff 2")
g_dedicatedServer=nil
SellVehicleEvent:run(visitor)
assert(visitor.messages[5].text=="Sale" and hud[12][2]=="Native")
listener:deleteMap()
assert(env.FinanceVehicleEvent.run==request and BuyVehicleEvent.newServerToClient==originalShop)
mission.missionDynamicInfo.isMultiplayer=false
Mission00.onStartMission(mission)
assert(env.FinanceVehicleEvent.run==request)
print("Multiplayer notification routing, delivery, farm isolation and lifecycle passed")
