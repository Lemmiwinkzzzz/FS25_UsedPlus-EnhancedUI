-- Exercise the addon at the native placeable lifecycle boundary. The fixture
-- uses the node names and original collision filters in UsedPlus OilTank.i3d.
CollisionFlag = {ROAD = 0x2000}
RigidBodyType = {STATIC = 1, NONE = 0}
FarmManager = {SPECTATOR_FARM_ID = 0}
AccessHandler = {EVERYONE = 15}
g_modNameToDirectory = {FS25_UsedPlus = "D:/Mods/FS25_UsedPlus/"}

local nodes, nodeOwner = {}, {}
local function node(parent, name, group, mask)
    local id = #nodes + 1
    nodes[id] = {name = name, parent = parent, group = group, mask = mask, children = {}}
    if parent then table.insert(nodes[parent].children, id) end
    return id
end
function getChild(id, name)
    for _, child in ipairs(nodes[id].children) do
        if nodes[child].name == name then return child end
    end
    return 0
end
function getRigidBodyType(id)
    return nodes[id].group and RigidBodyType.STATIC or RigidBodyType.NONE
end
function clone(id, sameParent, callbacks, physics)
    assert(sameParent and callbacks == false and physics == false)
    local original = nodes[id]
    local copy = node(original.parent, original.name, original.group, original.mask)
    nodes[copy].shapeSource = id
    return copy
end
function setName(id, name) nodes[id].name = name end
function setCollisionFilter(id, group, mask) nodes[id].group, nodes[id].mask = group, mask end
Utils = {prependedFunction = function(original, prepend)
    return function(...) prepend(...); return original(...) end
end}

local function collect(placeable, id)
    if getRigidBodyType(id) ~= RigidBodyType.NONE then
        table.insert(placeable.pickObjects, id)
        nodeOwner[id] = placeable
    end
    for _, child in ipairs(nodes[id].children) do collect(placeable, child) end
end
Placeable = {}
function Placeable:finalizePlacement()
    self.pickObjects = {}
    collect(self, self.rootNode)
    if self.boughtWithFarmlandSavegameOverwrite == true or
        (self.boughtWithFarmlandSavegameOverwrite == nil and self.boughtWithFarmland) then
        self.owner = self.landOwner
    end
end
dofile("scripts/OilTank.lua")

local function tank(properties)
    local root = node(nil, "TankSmall")
    local group = node(root, "collisions")
    local body = node(group, "Col", 0x3e, 0xfffffbff)
    local t = {rootNode = root, spec_oilServicePoint = {}, isClient = true, boughtWithFarmland = true,
        configFileName = "D:/Mods/FS25_UsedPlus/placeables/OilTank.xml", owner = 1, landOwner = 2,
        getOwnerFarmId = function(self) return self.owner end}
    for k, v in pairs(properties or {}) do t[k] = v end
    return t, group, body
end

for _, filename in ipairs({"D:/Mods/FS25_UsedPlus/placeables/OilTank.xml",
        "D:\\Steam\\Mods\\FS25_UsedPlus.zip\\placeables\\OilTank.xml"}) do
    local placed, group, body = tank({configFileName = filename})
    Placeable.finalizePlacement(placed)
    local pick = getChild(group, "upeConstructionPick")
    assert(pick ~= 0 and nodes[pick].shapeSource == body and nodes[pick].group == CollisionFlag.ROAD)
    assert(nodes[pick].mask == 0 and nodes[body].group == 0x3e and nodes[body].mask == 0xfffffbff)
    assert(placed.owner == 1 and not placed.boughtWithFarmland)
    assert(nodeOwner[pick] == placed and nodeOwner[body] == placed)
    Placeable.finalizePlacement(placed)
    assert(#nodes[group].children == 2 and #placed.pickObjects == 2)
    for _, id in ipairs(placed.pickObjects) do nodeOwner[id] = nil end
    assert(nodeOwner[pick] == nil and nodeOwner[body] == nil)
end

local remote = tank({owner = 2, landOwner = 1})
Placeable.finalizePlacement(remote)
assert(remote.owner == 2)
local wrapped, wrappedGroup = tank()
local model = wrapped.rootNode
wrapped.rootNode = node(nil, "OilTank.i3d")
nodes[model].parent = wrapped.rootNode
table.insert(nodes[wrapped.rootNode].children, model)
Placeable.finalizePlacement(wrapped)
assert(nodeOwner[getChild(wrappedGroup, "upeConstructionPick")] == wrapped)
local dedicated, group = tank({isClient = false})
Placeable.finalizePlacement(dedicated)
assert(dedicated.owner == 1 and getChild(group, "upeConstructionPick") == 0)
for _, props in ipairs({{isPreplaced = true}, {boughtWithFarmlandSavegameOverwrite = true},
        {owner = FarmManager.SPECTATOR_FARM_ID}, {owner = AccessHandler.EVERYONE}}) do
    local t = tank(props)
    Placeable.finalizePlacement(t)
    assert(t.owner == t.landOwner and t.boughtWithFarmland)
end
local explicit = tank({boughtWithFarmlandSavegameOverwrite = false})
Placeable.finalizePlacement(explicit)
assert(explicit.owner == 1 and explicit.boughtWithFarmland)
for _, props in ipairs({{configFileName = "D:/Mods/OtherMod/placeables/OilTank.xml"},
        {configFileName = "FS25_UsedPlus/placeables/OtherTank.xml"}, {spec_oilServicePoint = false}}) do
    local t, group = tank(props)
    Placeable.finalizePlacement(t)
    assert(getChild(group, "upeConstructionPick") == 0 and t.owner == t.landOwner)
end
local changed, group, body = tank()
nodes[body].name = "unknownBody"
Placeable.finalizePlacement(changed)
assert(#nodes[group].children == 1 and changed.owner == 1)
print("Oil tank pick registration, ownership and lifecycle checks passed.")
