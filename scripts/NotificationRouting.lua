-- UsedPlus sends localized transaction results, but also writes details to the
-- server's HUD. Only the latter need a new, server-to-client event.
EnhancedNoticeEvent = {}
local noticeMt = Class(EnhancedNoticeEvent, Event)
InitEventClass(EnhancedNoticeEvent, "EnhancedNoticeEvent")

function EnhancedNoticeEvent.emptyNew()
    return Event.new(noticeMt)
end

function EnhancedNoticeEvent:writeStream(streamId, connection)
    streamWriteInt32(streamId, self.farmId)
    streamWriteString(streamId, self.kind)
    streamWriteString(streamId, self.text)
    streamWriteString(streamId, self.title)
    streamWriteInt32(streamId, self.duration)
end

function EnhancedNoticeEvent:readStream(streamId, connection)
    self.farmId = streamReadInt32(streamId)
    self.kind = streamReadString(streamId)
    self.text = streamReadString(streamId)
    self.title = streamReadString(streamId)
    self.duration = streamReadInt32(streamId)
    self:run(connection)
end

function EnhancedNoticeEvent:run(connection)
    local mission = g_currentMission
    if g_server or not connection or not connection:getIsServer() or not mission then return end
    if self.farmId > 0 and mission:getFarmId() ~= self.farmId then return end
    if self.kind == "warning" then
        mission:showBlinkingWarning(self.text, self.duration)
    elseif self.kind == "card" then
        if mission.addGameNotification then
            mission:addGameNotification(self.title, "", self.text, nil, self.duration)
        else
            mission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_OK, self.title .. " - " .. self.text)
        end
    else
        local level = FSBaseMission.INGAME_NOTIFICATION_INFO
        if self.kind == "ok" then level = FSBaseMission.INGAME_NOTIFICATION_OK end
        if self.kind == "error" then level = FSBaseMission.INGAME_NOTIFICATION_CRITICAL end
        mission:addIngameNotification(level, self.text)
    end
end

local function remote(connection)
    return connection and connection.sendEvent and connection.getIsServer and not connection:getIsServer()
        and not (connection.getIsLocal and connection:getIsLocal())
end

local function send(connection, packet)
    local ok, result = pcall(connection.sendEvent, connection, packet)
    if not ok or result == false then
        Logging.warning("[UsedPlus Enhanced UI] Could not deliver a multiplayer notification")
        return false
    end
    return true
end

local function member(mission, connection, farmId)
    local player = mission.getPlayerByConnection and mission:getPlayerByConnection(connection)
    if player and player.farmId then return player.farmId == farmId end
    local users = mission.userManager
    local id = users and users.getUserIdByConnection and users:getUserIdByConnection(connection)
    local farm = id and g_farmManager and g_farmManager:getFarmByUserId(id)
    return farm and farm.farmId == farmId
end

local function forFarm(mission, farmId, callback)
    for _, connection in pairs(g_server.clientConnections or {}) do
        if remote(connection) and member(mission, connection, farmId) then
            callback(connection)
        end
    end
end

local function localFarm(mission, farmId)
    return not g_dedicatedServer and mission:getFarmId() == farmId
end

local function deliver(route, kind, text, duration, title)
    if type(text) ~= "string" or text == "" then return end
    local packet = EnhancedNoticeEvent.emptyNew()
    packet.farmId = route.farmId or 0
    packet.kind, packet.text = kind, text
    packet.duration, packet.title = duration or 0, title or ""
    if route.connection then
        if send(route.connection, packet) then
            if kind == "ok" or kind == "card" or kind == "info" then route.success = true end
            if kind == "error" or kind == "warning" then route.failure = true end
        end
    else
        forFarm(g_currentMission, route.farmId, function(connection) send(connection, packet) end)
    end
end

local function noticeMethods(route)
    local function notify(_, level, text)
        -- ServiceTruckPurchaseEvent already sends the same result to the client.
        if route.serviceTruck and level == FSBaseMission.INGAME_NOTIFICATION_OK then return end
        local kind = "info"
        if level == FSBaseMission.INGAME_NOTIFICATION_OK then kind = "ok"
        elseif level == nil or level == FSBaseMission.INGAME_NOTIFICATION_CRITICAL
            or level == FSBaseMission.INGAME_NOTIFICATION_ERROR then kind = "error" end
        deliver(route, kind, text)
    end
    return {
        addIngameNotification = notify,
        showBlinkingWarning = function(_, text, duration)
            deliver(route, "warning", text, duration or 2500)
        end,
        addGameNotification = function(_, title, _, text, _, duration)
            deliver(route, "card", text, duration or 10000, title)
        end
    }
end

-- Shadow only UsedPlus's mission reference for the duration of a request.
-- Forward other methods with the real mission as self. Other mods, including
-- synchronous callbacks from addMoney, still see the original mission.
local function missionView(mission, route)
    local methods = noticeMethods(route)
    if not route.connection then
        for name, redirect in pairs(methods) do
            local original = mission[name]
            methods[name] = function(_, ...)
                if route.farmId then redirect(mission, ...) end
                if not route.farmId or localFarm(mission, route.farmId) then
                    return original(mission, ...)
                end
            end
        end
    end
    if route.extraPayments then
        -- This one manager loops over all farms. Each payoff notice immediately
        -- follows that farm's debit. Observe its ID without changing settlement.
        methods.addMoney = function(_, amount, farmId, ...)
            route.farmId = farmId
            return mission:addMoney(amount, farmId, ...)
        end
    end
    return setmetatable(methods, {
        __index = function(view, name)
            local value = mission[name]
            if type(value) ~= "function" then return value end
            return function(self, ...)
                if self == view then return value(mission, ...) end
                return value(self, ...)
            end
        end,
        __newindex = mission
    })
end

local pack = table.pack or function(...) return {n = select("#", ...), ...} end
local unpackValues = table.unpack or unpack
local function finish(result)
    if not result[1] then error(result[2], 0) end
    return unpackValues(result, 2, result.n)
end

local requests = {
    "FinanceVehicleEvent", "FinancePaymentEvent", "TakeLoanEvent", "VanillaLoanPaymentEvent",
    "PurchaseLandCashEvent", "LandLeaseEvent", "LandLeaseBuyoutEvent",
    "LeaseVehicleEvent", "LeaseEndEvent", "LeaseRenewalEvent", "TerminateLeaseEvent",
    "CreateSaleListingEvent", "SaleListingActionEvent", "ModifyListingPriceEvent", "TradeInVehicleEvent",
    "RequestUsedItemEvent", "CancelSearchEvent", "DeclineListingEvent", "PurchaseUsedVehicleEvent",
    "ServiceTruckPurchaseEvent", "FieldRepairEvent", "RefillFluidsEvent", "ReplaceTiresEvent",
    "RepairVehicleEvent", "SetPaymentConfigEvent"
}

-- UsedPlus sends some vehicle orders via the host's local shop connection.
-- Match the actual BuyVehicleData object, even if loading finishes later.
-- Redirect only the local reply. Never resubmit a purchase or change its owner.
local function shopReplies(env, mission, hook, active)
    local buyers = setmetatable({}, {__mode = "k"})
    local shop = env.BuyVehicleEvent
    if not shop or not shop.new then return end
    local installed = hook(shop, "newServerToClient", function(original, state, data, ...)
        local reply = original(state, data, ...)
        local buyer = buyers[data]
        if buyer and reply and type(reply.run) == "function" then
            buyers[data] = nil
            local run = reply.run
            reply.run = function(event, connection, ...)
                if active() and mission == g_currentMission and connection and connection:getIsServer() then
                    if member(mission, buyer, data.ownerFarmId) and send(buyer, event) then
                        Logging.info("[UsedPlus Enhanced UI] Sent local shop reply to the remote buyer")
                    end
                    return
                end
                return run(event, connection, ...)
            end
        end
        return reply
    end)
    if not installed then return end
    return function(route)
        return setmetatable({new = function(data, ...)
            local order = shop.new(data, ...)
            if data and data.ownerFarmId == route.farmId and member(mission, route.connection, route.farmId) then
                buyers[data] = route.connection
                Logging.info("[UsedPlus Enhanced UI] Tracking vehicle delivery for a remote buyer")
            end
            return order
        end}, {__index = shop})
    end
end

EnhancedNotifications = {}

function EnhancedNotifications.install(env, mission, hook, active)
    if not rawget(env, "TransactionResponseEvent") then return end
    local current
    local shop = shopReplies(env, mission, hook, active)
    local baseShop = rawget(env, "BuyVehicleEvent")
    local baseInfo = rawget(env, "InfoDialog")
    local function scoped(route, original, ...)
        local parent = current
        local previous = rawget(env, "g_currentMission")
        local previousShop = rawget(env, "BuyVehicleEvent")
        local previousInfo = rawget(env, "InfoDialog")
        local view = route and missionView(mission, route) or mission
        local purchase = shop and route and route.purchase
        local missed = route and route.monthly and env.InfoDialog and not localFarm(mission, route.farmId)
        current = route
        env.g_currentMission = view
        if parent then
            env.BuyVehicleEvent = baseShop
            env.InfoDialog = baseInfo
        end
        if purchase then env.BuyVehicleEvent = shop(route) end
        if missed then
            -- UsedPlus adds a second, information-only missed-payment dialog.
            env.InfoDialog = setmetatable({show = function(text)
                deliver(route, "error", text)
            end}, {__index = env.InfoDialog})
        end
        local result = pack(pcall(original, ...))
        if parent or missed then env.InfoDialog = previousInfo end
        if parent or purchase then env.BuyVehicleEvent = previousShop end
        env.g_currentMission = previous
        current = parent
        if route and route.response then
            local response = route.response
            if not (response.success and route.success or not response.success and route.failure) then
                response.send()
            end
        end
        return finish(result)
    end

    -- Some handlers send a generic result before the detailed message. Keep
    -- the translated response when there is no corresponding detail or delivery fails.
    hook(env.TransactionResponseEvent, "sendToClient", function(original, connection, farmId, success, key, a, b)
        if current and current.request and connection == current.connection and not current.response
            and key ~= "usedplus_mp_error_unauthorized" then
            current.response = {success = success, send = function()
                return original(connection, farmId, success, key, a, b)
            end}
            return
        end
        return original(connection, farmId, success, key, a, b)
    end)
    local function request(name, class)
        hook(class or rawget(env, name), "run", function(original, event, connection, ...)
            if not active() then return original(event, connection, ...) end
            if not remote(connection) then
                if current then return scoped(nil, original, event, connection, ...) end
                return original(event, connection, ...)
            end
            -- A native land sale can set farmId to the new owner.
            local route = {connection = connection, farmId = not class and event.farmId or nil, request = not class,
                serviceTruck = name == "ServiceTruckPurchaseEvent",
                purchase = name == "FinanceVehicleEvent" or name == "LeaseVehicleEvent"
                    or name == "PurchaseUsedVehicleEvent"}
            return scoped(route, original, event, connection, ...)
        end)
    end
    for _, name in ipairs(requests) do request(name) end

    -- Native transactions can call UsedPlus sale and placement extensions.
    -- Only UsedPlus sees the scoped HUD. The native event runs unchanged.
    request("SellVehicleEvent", SellVehicleEvent)
    request("SellPlaceableEvent", SellPlaceableEvent)
    request("BuyPlaceableEvent", BuyPlaceableEvent)
    request("FarmlandStateEvent", FarmlandStateEvent)

    local function farmTask(class, method)
        hook(class, method, function(original, manager, farm, ...)
            local id = type(farm) == "table" and farm.farmId or farm
            if not active() or type(id) ~= "number" or id <= 0 then return original(manager, farm, ...) end
            return scoped({farmId = id, monthly = method == "processMonthlyPaymentsForFarm"}, original, manager, farm, ...)
        end)
    end
    farmTask(env.FinanceManager, "processMonthlyPaymentsForFarm")
    farmTask(env.FarmExtension, "trackVanillaLoanPayment")
    farmTask(env.FarmExtension, "seedRetroactiveHPCredit")
    hook(env.FinanceManager, "processVanillaLoanExtraPayments", function(original, ...)
        return scoped({extraPayments = true}, original, ...)
    end)
    hook(env.FinanceManager, "checkStalePlaceableFinance", function(original, ...)
        local pending = env.UsedPlus.pendingPlaceableFinance
        if pending and pending.farmId then return scoped({farmId = pending.farmId}, original, ...) end
        return original(...)
    end)
    farmTask(env.VehicleSaleManager, "processListingsForFarm")
    farmTask(env.UsedVehicleManager, "processSearchesForFarm")

    -- These tasks run later, without an initiating connection. Keep shared
    -- alerts on the owning farm and leave action dialogs with UsedPlus.
    local function otherFarm()
        return current and not current.connection and not localFarm(mission, current.farmId)
    end
    hook(env.UsedVehicleManager, "showSearchResultDialog", function(original, ...)
        if not otherFarm() then return original(...) end
    end)
    hook(env.SearchExpiredDialog, "showWithData", function(original, ...)
        if otherFarm() then return false end -- use UsedPlus's notification fallback
        return original(...)
    end)
    hook(env.DialogLoader, "showInfoDialog", function(original, title, message, ...)
        if otherFarm() then return deliver(current, "info", message) end
        return original(title, message, ...)
    end)
    hook(env.UsedVehicleManager, "notifyInspectionComplete", function(original, manager, listing, search, farmId)
        if not active() or mission.isLoading or not farmId then return original(manager, listing, search, farmId) end
        -- The original returns early if the host is on another farm.
        local config = env.UsedPlusMaintenance and env.UsedPlusMaintenance.CONFIG
        local tiers = config and config.inspectionTiers
        local tier = tiers and tiers[listing.inspectionTier]
        forFarm(mission, farmId, function(connection)
            env.TransactionResponseEvent.sendToClient(connection, farmId, true, "usedplus_inspection_complete",
                tier and tier.name or "Standard", listing.storeItemName or search.storeItemName or "Vehicle")
        end)
        if localFarm(mission, farmId) then return original(manager, listing, search, farmId) end
    end)

    -- UsedPlus runs these checks on the server. Only route warnings if a
    -- player controls the root vehicle. Never choose a driver by farm ID.
    local function driverWarning(original, vehicle, ...)
        if active() and vehicle then
            local root = vehicle.getRootVehicle and vehicle:getRootVehicle() or vehicle
            if root.getIsControlled and root:getIsControlled() and root.getOwnerConnection then
                local driver = root:getOwnerConnection()
                if remote(driver) and mission.getPlayerByConnection and mission:getPlayerByConnection(driver) then
                    if current and current.connection == driver then return original(vehicle, ...) end
                    return scoped({connection = driver}, original, vehicle, ...)
                end
            end
        end
        return original(vehicle, ...)
    end
    for _, method in ipairs({"showWarning", "calculateSpeedLimit", "triggerEngineStall",
        "checkEngineMisfire", "updateEngineTemperature", "endRunaway", "checkHydraulicDrift",
        "checkImplementMalfunctions", "checkImplementCutout", "triggerImplementCutout", "seizeComponent"}) do
        hook(env.UsedPlusMaintenance, method, driverWarning)
    end

    -- The governor and steering input checks also run on individual clients.
    -- UsedPlus's getIsControlled fallback includes other players' vehicles.
    hook(env.UsedPlusMaintenance, "shouldShowWarning", function(original, vehicle, ...)
        if active() and not current and vehicle and vehicle.getOwnerConnection and remote(vehicle:getOwnerConnection()) then
            return false
        end
        return original(vehicle, ...)
    end)

    -- FS25 performs the cut inside readStream, not run. Only the synchronous
    -- cut has a known sender. Restore the original HUD even on a read error.
    hook(ChainsawCutEvent, "readStream", function(original, event, stream, connection, ...)
        if not active() or not remote(connection) then return original(event, stream, connection, ...) end
        local methods = noticeMethods({connection = connection})
        local previous = {}
        for name, redirect in pairs(methods) do
            previous[name] = rawget(mission, name)
            mission[name] = redirect
        end
        local result = pack(pcall(original, event, stream, connection, ...))
        for name, redirect in pairs(methods) do
            if mission[name] == redirect then mission[name] = previous[name] end
        end
        return finish(result)
    end)
    Logging.info("[UsedPlus Enhanced UI] Multiplayer notification routing active. Shop reply hook: %s", tostring(shop ~= nil))
end
