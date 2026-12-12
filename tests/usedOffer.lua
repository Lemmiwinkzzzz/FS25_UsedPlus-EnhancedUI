-- A reused offer window carries the vehicle's own availability and warning.
g_currentModDirectory = ""
dofile("scripts/FormControls.lua")
local function label(text)
    return {text = text, visible = true,
        setText = function(self, s) self.text = s end,
        getText = function(self) return self.text end,
        setVisible = function(self, v) self.visible = v end}
end
local search = {id = 7, farmId = 1}
local offer = {
    warningBg = label(""), warningText = label("Hidden mechanical condition unknown"), expirationText = label(""),
    farmId = 1, listing = {searchId = 7, foundMonth = 2, expirationMonths = 3},
    callbackTarget = {getSearchById = function(_, id) assert(id == 7); return search end}
}
function offer:updateDisplay()
    if self.search then self.expirationText:setText("2 months") end
    if self.isPoweredVehicle == false then
        self.warningBg:setVisible(false)
        self.warningText:setText("Implement. Buy as-is only.")
    end
end
EnhancedForms.install({}, offer, "UsedVehiclePreviewDialog")
offer.isPoweredVehicle = false
offer:updateDisplay()
assert(offer.warningBg.visible and offer.warningText.text:find("Implement", 1, true))
assert(offer.expirationText.text == "2 months" and offer.search == nil)
offer.isPoweredVehicle = true
offer.listing = {}
offer:updateDisplay()
assert(offer.expirationText.text == "—" and offer.warningText.text == "Hidden mechanical condition unknown")
offer.listing = {searchId = 7, foundMonth = 2, expirationMonths = 3}
search.farmId = 2
offer:updateDisplay()
assert(offer.expirationText.text == "—" and offer.search == nil)
print("Passed used offer expiry, farm matching and implement-to-vehicle transitions.")
