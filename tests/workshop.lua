-- Run from the repo root with Lua. Opening a section must never authorize
-- an inspection or post a transaction.
local function noop() end
local function widget()
    return {
        setDisabled = function(self, value) self.disabled = value end,
        setSelected = function(self, value) self.selected = value end,
        setVisible = function(self, value) self.visible = value end,
        setText = function(self, value) self.text = value end,
        getIsActive = function(self) return self.visible ~= false and not self.disabled end
    }
end

local workshopClass, listener
Gui, MessageDialog = {}, {onOpen = noop, onClose = noop}
function Class(class) workshopClass = class; return {__index = class} end
function addModEventListener(value) listener = value end
FocusManager = {setGui = noop, setFocus = noop}
EnhancedNavigation = {workshopPage = noop}
g_currentModDirectory = ""
g_currentMission = {getFarmId = function() return 1 end}
g_i18n = {getText = function(_, k) return k == "upeui_workshopQuote" and "Inspection fee %s" or k end,
    formatMoney = function(_, n) return tostring(n) end}

local requests, reports = 0, 0
local env = {
    DialogLoader = {show = function() return "original" end},
    MaintenanceReportDialog = {show = noop}, RepairDialog = {}, TiresDialog = {},
    UsedPlusMaintenance = {INSPECTION_FEE = 500},
    WorkshopScreenExtension = {onInspectClick = function() requests = requests + 1 end}
}
FS25_UsedPlus = env
dofile("scripts/VehicleWorkshop.lua")
local vehicle = {ownerFarmId = 1, spec_wheels = {wheels = {1, 2}}}
local dealer = {vehicle = vehicle, usedPlusInspectButton = widget(), usedPlusTiresButton = widget(), repairButton = widget()}
local host = setmetatable({workshopEnvironment = env, forms = {}}, {__index = workshopClass})
for _, key in ipairs({"repair", "tires", "inspection"}) do
    for _, suffix in ipairs({"Tab", "Body", "Actions"}) do host[key .. suffix] = widget() end
end
for _, key in ipairs({"inspectionGate", "gateActions", "requestInspection", "inspectionQuote"}) do host[key] = widget() end
host.forms.repair = {setVehicle = function(self, v, farm, mode, quote) self.mode, self.quote = mode, quote end}
host.forms.tires = {setVehicle = noop, highlightButton = noop, updateDisplay = noop}
host.forms.inspection = {updateDisplay = function() reports = reports + 1 end}
local name = "UsedPlusEnhancedVehicleWorkshop"
host.view = {name = name, target = host}
g_gui = {
    currentGui = {name = "WorkshopScreen", target = dealer}, guis = {[name] = host.view},
    showDialog = function(self, id)
        assert(id == name)
        self.currentListener = host.view
        host:onOpen()
        return host.view
    end,
    closeDialogByName = function(self, id)
        assert(id == name)
        host:onClose()
        self.currentListener = self.currentGui
    end
}

listener:loadMap()
env.WorkshopScreenExtension:onInspectClick(dealer)
assert(host.inspectionGate.visible and requests == 0 and reports == 0)
host:selectRepair()
assert(host.forms.repair.mode == "repair")
host:selectTires()
host:selectInspection()
assert(requests == 0 and reports == 0)
host:inspect()
assert(requests == 1 and reports == 0)
env.MaintenanceReportDialog:show(vehicle)
assert(host.inspectionBody.visible and not host.inspectionGate.visible and reports == 1)
host:selectRepair()
host:selectInspection()
assert(requests == 1 and reports == 1)
host:leave()

assert(env.DialogLoader.show("RepairDialog", "setVehicle", vehicle, 1, "repaint", 425) == true)
host:selectTires()
host:selectRepair()
assert(host.forms.repair.mode == "repaint" and host.forms.repair.quote == 425)
host:leave()
g_gui.currentGui = {name = "InGameMenu", target = {}}
g_gui.currentListener = g_gui.currentGui
env.MaintenanceReportDialog:show(vehicle)
assert(host.repairTab.disabled and host.tiresTab.disabled)
host:leave()
assert(env.DialogLoader.show("RepairFinanceDialog", "setData", vehicle) == "original")
vehicle.ownerFarmId = 2
assert(env.DialogLoader.show("RepairDialog", "setVehicle", vehicle, 1, "repair") == "original")
listener:deleteMap()
print("Passed workshop entry, gated inspection, mode, quote and read-only fleet checks.")
