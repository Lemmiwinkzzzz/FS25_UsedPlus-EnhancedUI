local LOG_PREFIX = "[UsedPlus Enhanced UI] "
local SUPPORTED_USED_PLUS_VERSION = "2.14.2.5"
local LAND_ASSIGNMENT_FAILED = {}
local pack = table.pack or function(...) return {n = select("#", ...), ...} end
local unpackValues = table.unpack or unpack

local activeMission
local hooks = {}
local pendingLandOwners = {}
local announcedLandOwners = {}
local nativeLandEventDepth = 0
local cashLandPurchase

local function isActive()
    return activeMission ~= nil and activeMission == g_currentMission and g_server ~= nil
end

local function hook(target, name, wrapper)
    if type(target) ~= "table" or type(target[name]) ~= "function" then
        return false
    end
    local original = target[name]
    local installed = {target = target, name = name, previous = rawget(target, name), active = true}
    installed.replacement = function(...)
        if installed.active then
            return wrapper(original, ...)
        end
        return original(...)
    end
    hooks[#hooks + 1] = installed
    target[name] = installed.replacement
    return true
end

local function getUsedPlusEnvironment()
    -- FS25 keeps each mod in a named environment on the game globals table.
    local metatable = getmetatable(_G)
    local gameGlobals = type(metatable) == "table" and metatable.__index or nil
    local environment = type(gameGlobals) == "table" and gameGlobals.FS25_UsedPlus or _G.FS25_UsedPlus
    return type(environment) == "table" and environment or nil
end

local function normalizeFilename(filename)
    return filename:gsub("\\", "/"):lower()
end

local function packageFilename(filename, packageName)
    local path = "/" .. filename
    local directory = "/" .. packageName
    local _, last = path:find(directory .. "/", 1, true)
    if last == nil then
        _, last = path:find(directory .. ".zip/", 1, true)
    end
    if last ~= nil then
        return path:sub(last + 1)
    end
end

local function resolveStoreItem(original, manager, filename)
    local item = original(manager, filename)
    if item ~= nil or not isActive() or type(filename) ~= "string" then
        return item
    end

    local requested = normalizeFilename(filename)
    if not requested:match("^%a:/") and requested:sub(1, 1) ~= "/" then
        return nil
    end

    -- Resolve the same installed package and XML path when the sender uses another mods directory.
    local match
    for _, candidate in ipairs(manager:getItems()) do
        if candidate.isMod and type(candidate.customEnvironment) == "string" and type(candidate.xmlFilename) == "string" then
            local packageName = candidate.customEnvironment:lower()
            local requestedFile = packageFilename(requested, packageName)
            if requestedFile ~= nil and requestedFile == packageFilename(normalizeFilename(candidate.xmlFilename), packageName) then
                if match ~= nil and match ~= candidate then
                    return nil
                end
                match = candidate
            end
        end
    end
    if match ~= nil then
        Logging.info(LOG_PREFIX .. "Resolved a store item from another mods directory (%s)", match.customEnvironment)
    end
    return match
end

local function getStoreItem(filename)
    if type(filename) == "string" and filename ~= "" then
        return g_storeManager:getItemByXMLFilename(filename)
    end
end

local function getDeliverableVehicle(filename)
    -- This UsedPlus version dispatches financed, leased and searched vehicles via the host's shop connection.
    if BuyVehicleData ~= nil and BuyVehicleEvent ~= nil and g_client ~= nil and g_client:getServerConnection() ~= nil then
        return getStoreItem(filename)
    end
end

local function getLandOwner(farmlandId)
    if type(farmlandId) == "number" and g_farmlandManager:getFarmlandById(farmlandId) ~= nil then
        return g_farmlandManager:getFarmlandOwner(farmlandId)
    end
end

local function isAvailableLand(farmlandId)
    local owner = getLandOwner(farmlandId)
    return owner ~= nil and (owner == 0 or owner == FarmlandManager.NO_OWNER_FARM_ID)
end

local function setLandOwnership(original, manager, farmlandId, farmId, ...)
    if not isActive() then
        return original(manager, farmlandId, farmId, ...)
    end

    local before = getLandOwner(farmlandId)
    local result = pack(original(manager, farmlandId, farmId, ...))
    local after = getLandOwner(farmlandId)
    if cashLandPurchase ~= nil and cashLandPurchase.farmlandId == farmlandId and cashLandPurchase.farmId == farmId and after ~= farmId then
        -- Stop UsedPlus's cash handler before it applies the debit.
        error(LAND_ASSIGNMENT_FAILED, 0)
    end
    if nativeLandEventDepth == 0 and after ~= nil and after ~= before then
        pendingLandOwners[farmlandId] = after
    end
    return unpackValues(result, 1, result.n)
end

local function runNativeLandEvent(original, event, ...)
    if not isActive() then
        return original(event, ...)
    end

    nativeLandEventDepth = nativeLandEventDepth + 1
    local result = pack(pcall(original, event, ...))
    nativeLandEventDepth = nativeLandEventDepth - 1
    if not result[1] then
        error(result[2], 0)
    end
    return unpackValues(result, 2, result.n)
end

local function broadcastEvent(original, server, event, sendLocal, ignoredConnection, object, ...)
    local eventType = type(event) == "table" and getmetatable(event)
    if isActive() and ignoredConnection == nil and object == nil and type(eventType) == "table" and eventType.__index == FarmlandStateEvent then
        local result = pack(original(server, event, sendLocal, ignoredConnection, object, ...))
        if event.id ~= nil then
            announcedLandOwners[event.id] = event.farmId
        end
        return unpackValues(result, 1, result.n)
    end
    return original(server, event, sendLocal, ignoredConnection, object, ...)
end

local function installUsedPlusChecks(environment, landSyncInstalled)
    local response = environment.TransactionResponseEvent
    local function reject(connection, farmId, description)
        Logging.warning(LOG_PREFIX .. "Purchase declined for farm %s (%s)", tostring(farmId), description)
        if response ~= nil and type(response.sendToClient) == "function" then
            response.sendToClient(connection, farmId, false, "usedplus_mp_error_purchase_failed")
        end
    end

    hook(environment.FinanceManager, "createFinanceDeal", function(original, manager, farmId, itemType, itemId, ...)
        if isActive() then
            if itemType == "vehicle" then
                local item = getDeliverableVehicle(itemId)
                if item == nil then
                    Logging.warning(LOG_PREFIX .. "Vehicle finance declined for farm %s because delivery is unavailable", tostring(farmId))
                    return nil
                end
                itemId = item.xmlFilename
            elseif itemType == "land" and not isAvailableLand(itemId) then
                Logging.warning(LOG_PREFIX .. "Land finance declined because parcel %s is unavailable", tostring(itemId))
                return nil
            end
        end
        return original(manager, farmId, itemType, itemId, ...)
    end)

    hook(environment.FinanceManager, "createLeaseDeal", function(original, manager, farmId, filename, ...)
        if isActive() then
            local item = getDeliverableVehicle(filename)
            if item == nil then
                Logging.warning(LOG_PREFIX .. "Vehicle lease declined for farm %s because delivery is unavailable", tostring(farmId))
                return nil
            end
            filename = item.xmlFilename
        end
        return original(manager, farmId, filename, ...)
    end)

    hook(environment.UsedVehicleManager, "purchaseUsedVehicle", function(original, manager, listing, farmId)
        if isActive() and (listing == nil or getDeliverableVehicle(listing.storeItemIndex) == nil) then
            Logging.warning(LOG_PREFIX .. "Used vehicle purchase declined for farm %s because delivery is unavailable", tostring(farmId))
            return false
        end
        return original(manager, listing, farmId)
    end)

    if landSyncInstalled then
        hook(environment.PurchaseLandCashEvent, "run", function(original, event, connection)
            if not isActive() then
                return original(event, connection)
            end
            local previous = cashLandPurchase
            cashLandPurchase = event
            local result = pack(pcall(original, event, connection))
            cashLandPurchase = previous
            if result[1] then
                return unpackValues(result, 2, result.n)
            end
            if result[2] == LAND_ASSIGNMENT_FAILED then
                reject(connection, event.farmId, string.format("parcel %s could not be assigned", tostring(event.farmlandId)))
                return
            end
            error(result[2], 0)
        end)
    end

    hook(environment.LeaseRenewalEvent, "processBuyout", function(original, event, deal, farm, isLandLease, connection)
        if isActive() then
            local owner
            if isLandLease then
                owner = getLandOwner(deal.farmlandId)
            else
                local vehicle = event:findVehicle(deal)
                owner = vehicle and vehicle:getOwnerFarmId()
            end
            if owner ~= deal.farmId then
                reject(connection, deal.farmId, "leased asset is unavailable")
                return
            end
        end
        return original(event, deal, farm, isLandLease, connection)
    end)

    hook(environment.LandLeaseBuyoutEvent, "run", function(original, event, connection)
        if isActive() and (connection == nil or not connection:getIsServer()) then
            local manager = environment.g_financeManager
            local deal = manager and manager:getDealById(event.dealId)
            local security = environment.NetworkSecurity
            if deal ~= nil and deal.dealType == 3 and deal.status == "active" and getLandOwner(deal.farmlandId) ~= deal.farmId
                and security ~= nil and type(security.validateFarmOwnership) == "function" and security.validateFarmOwnership(connection, deal.farmId) then
                reject(connection, deal.farmId, "leased parcel is unavailable")
                return
            end
        end
        return original(event, connection)
    end)
end

local PurchaseCompatibility = {}

function PurchaseCompatibility:update()
    if not isActive() then
        return
    end
    for id, owner in pairs(pendingLandOwners) do
        pendingLandOwners[id] = nil
        if announcedLandOwners[id] ~= owner and getLandOwner(id) == owner then
            -- This packet carries the owner only. The host's purchase handler manages payment.
            local success, err = pcall(function()
                g_server:broadcastEvent(FarmlandStateEvent.new(id, owner, 0), false)
            end)
            if not success then
                Logging.warning(LOG_PREFIX .. "Could not send the owner of parcel %s (%s)", tostring(id), tostring(err))
            else
                Logging.info(LOG_PREFIX .. "Synchronized parcel %s for farm %s", tostring(id), tostring(owner))
            end
        end
    end
    if next(announcedLandOwners) ~= nil then
        announcedLandOwners = {}
    end
end

function PurchaseCompatibility:deleteMap()
    activeMission = nil
    pendingLandOwners = {}
    announcedLandOwners = {}
    cashLandPurchase = nil
    nativeLandEventDepth = 0
    for i = #hooks, 1, -1 do
        local installed = hooks[i]
        installed.active = false
        if installed.target[installed.name] == installed.replacement then
            installed.target[installed.name] = installed.previous
        end
        hooks[i] = nil
    end
end

local function startMultiplayerChecks(mission)
    if activeMission == mission or g_server == nil or mission.missionDynamicInfo == nil or not mission.missionDynamicInfo.isMultiplayer then
        return
    end

    activeMission = mission
    local storeHook = g_storeManager ~= nil and type(g_storeManager.getItems) == "function"
        and hook(g_storeManager, "getItemByXMLFilename", resolveStoreItem)
    local landSync = FarmlandStateEvent ~= nil and type(FarmlandStateEvent.new) == "function"
        and type(FarmlandStateEvent.run) == "function" and type(g_server.broadcastEvent) == "function"
        and hook(g_farmlandManager, "setLandOwnership", setLandOwnership)
    if landSync then
        hook(FarmlandStateEvent, "run", runNativeLandEvent)
        hook(g_server, "broadcastEvent", broadcastEvent)
    end

    local environment = getUsedPlusEnvironment()
    local usedPlus = environment and rawget(environment, "UsedPlus")
    if environment and EnhancedNotifications then
        EnhancedNotifications.install(environment, mission, hook, isActive)
    end
    if type(usedPlus) == "table" and usedPlus.VERSION == SUPPORTED_USED_PLUS_VERSION then
        local existingHookCount = #hooks
        installUsedPlusChecks(environment, landSync)
        Logging.info(LOG_PREFIX .. "%d purchase hooks active for UsedPlus %s", #hooks - existingHookCount, usedPlus.VERSION)
    else
        Logging.warning(LOG_PREFIX .. "UsedPlus-specific purchase checks require a visible UsedPlus %s environment", SUPPORTED_USED_PLUS_VERSION)
    end
    Logging.info(LOG_PREFIX .. "Multiplayer store resolution: %s, farmland synchronization: %s", tostring(storeHook == true), tostring(landSync == true))
end

if Mission00 ~= nil and type(Mission00.onStartMission) == "function" then
    Mission00.onStartMission = Utils.appendedFunction(Mission00.onStartMission, startMultiplayerChecks)
    addModEventListener(PurchaseCompatibility)
end
