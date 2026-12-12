-- Let the native construction cursor pick the UsedPlus tank and let FS25 handle the sale.
local function isOilTank(placeable)
    if not placeable.spec_oilServicePoint or not placeable.configFileName then return false end
    local filename = placeable.configFileName:gsub("\\", "/"):lower()
    local dir = g_modNameToDirectory and g_modNameToDirectory.FS25_UsedPlus
    if dir and filename == dir:gsub("\\", "/"):lower():gsub("/+$", "") .. "/placeables/oiltank.xml" then return true end
    return ("/" .. filename):match("/fs25_usedplus/placeables/oiltank%.xml$") ~= nil
        or ("/" .. filename):match("/fs25_usedplus%.zip/placeables/oiltank%.xml$") ~= nil
end

local function prepareTank(tank)
    if not isOilTank(tank) then return end

    -- When this flag is set, finalizePlacement replaces the recorded owner with
    -- the owner of the land. Preserve an actual purchasing/saved farm.
    if not tank.isPreplaced and tank.boughtWithFarmland and tank.boughtWithFarmlandSavegameOverwrite == nil then
        local owner = tank:getOwnerFarmId()
        if owner and owner > 0 and owner ~= AccessHandler.EVERYONE and owner ~= FarmManager.SPECTATOR_FARM_ID then
            tank.boughtWithFarmland = false
        end
    end

    -- Use the tank body's own shape and transform for picking. A zero contact
    -- mask leaves vehicle, player and fluid-trigger collisions on the original.
    -- FS25 adds the child to physics, registers it in pickObjects, and removes it
    -- with the tank through the usual placeable lifecycle.
    if not tank.isClient or not tank.rootNode or tank.rootNode == 0 then return end
    local model = getChild(tank.rootNode, "TankSmall")
    local collisions = getChild(model ~= 0 and model or tank.rootNode, "collisions")
    if collisions == 0 or getChild(collisions, "upeConstructionPick") ~= 0 then return end
    local body = getChild(collisions, "Col")
    if body == 0 or getRigidBodyType(body) ~= RigidBodyType.STATIC then return end
    local pick = clone(body, true, false, false)
    if pick ~= 0 and pick ~= nil then
        setName(pick, "upeConstructionPick")
        setCollisionFilter(pick, CollisionFlag.ROAD, 0)
    end
end

if Placeable and Placeable.finalizePlacement then
    Placeable.finalizePlacement = Utils.prependedFunction(Placeable.finalizePlacement, prepareTank)
end
