dofile("scripts/InterfaceStyle.lua")
-- Exercise the widget paint and GUI action hooks without a running game.
unpack = unpack or table.unpack
dofile("scripts/CreditAppearance.lua")
local function value()
    return {getTextColor=function() return {1,1,1,1} end, getText=function(self) return self.sourceText end}
end
local rows = {"Excellent","Good","Fair","Poor","VeryPoor"}
local scores = {750,700,650,600,300}
local dashboard, loan, report, purchase = {}, {}, {}, {}
dashboard.creditScoreValueText, dashboard.creditRatingText = value(), value()
loan.creditScoreText, report.scoreValueText, report.ratingText = value(), value(), value()
purchase.financeCreditText, purchase.leaseCreditText = value(), value()
for _, name in ipairs(rows) do
    dashboard["tier"..name.."Bg"] = {setImageColor=function(self, _,r,g,b,a) self.tint={r,g,b,a} end}
    loan["rating"..name] = {setTextColor=function(self,...) self.tint={...} end}
end
function dashboard:highlightCreditTier() self.nativeRefreshed=true end
function loan:highlightCreditTier() self.nativeRefreshed=true end
for _, screen in ipairs({dashboard,loan,report,purchase}) do
    EnhancedCredit.attach({getDescendantById=function(_,id) return screen[id] end},screen)
end
for i, bottom in ipairs(scores) do
    for _,score in ipairs({bottom, i==1 and 850 or scores[i-1]-1}) do
        dashboard.creditScoreValueText.sourceText=tostring(score)
        loan.creditScoreText.sourceText=tostring(score)
        report.scoreValueText.sourceText=tostring(score)
        purchase.financeCreditText.sourceText=score.." (rating)"
        purchase.leaseCreditText.sourceText=score.." (rating)"
        dashboard:highlightCreditTier(score)
        loan.creditScore=score
        loan:highlightCreditTier()
        local tint=dashboard.creditScoreValueText:getTextColor()
        for _,el in ipairs({dashboard.creditRatingText,loan.creditScoreText,report.scoreValueText,report.ratingText,
                purchase.financeCreditText,purchase.leaseCreditText}) do assert(el:getTextColor()==tint) end
        for channel=1,4 do
            assert(dashboard["tier"..rows[i].."Bg"].tint[channel]==tint[channel])
            assert(loan["rating"..rows[i]].tint[channel]==tint[channel])
        end
    end
end
assert(dashboard.nativeRefreshed and loan.nativeRefreshed)
report.scoreValueText.sourceText="--"
assert(report.ratingText:getTextColor()[2]==1)

local mode, context, bound, eventId, handlers, clicks, forwarded = 1, "MENU", "", 0, {}, 0, 0
GS_INPUT_HELP_MODE_GAMEPAD=1
InputAction={USEDPLUS_TIRES="USEDPLUS_TIRES", MENU_PAGE_NEXT="MENU_PAGE_NEXT"}
g_inputBinding={getInputHelpMode=function() return mode end, getContextName=function() return context end,
    registerActionEvent=function(_,action,target,fn,up,down,always)
        assert(action=="USEDPLUS_TIRES" and down and not up and not always)
        eventId=eventId+1;handlers[eventId]=function() fn(target,action,1) end;return true,eventId
    end,removeActionEvent=function(_,id) handlers[id]=nil end,setActionEventTextVisibility=function()end}
g_inputDisplayManager={getFirstBindingAxisAndDeviceForActionName=function()return bound end}
Gui={update=function()end,onMenuInput=function() forwarded=forwarded+1 end}
dofile("scripts/DealerTires.lua")
local btn={parent={elements={}},visible=true,disabled=false,
    getIsVisible=function(self)return self.visible end,getIsDisabled=function(self)return self.disabled end,
    getIsActive=function(self)return self.visible and not self.disabled end,
    onFocusActivate=function()clicks=clicks+1 end,setInputAction=function(self,action)self.inputActionName=action end}
local dealer={target={usedPlusTiresButton=btn}}
local gui=setmetatable({currentListener=dealer,isInputListening=true},{__index=Gui})
gui:update(16); gui:update(16)
assert(eventId==1 and btn.inputActionName=="MENU_PAGE_NEXT")
gui:onMenuInput("MENU_PAGE_NEXT",1);assert(clicks==1 and forwarded==0)
gui:onMenuInput("MENU_PAGE_NEXT",1);assert(clicks==1)
gui.frameInputHandled=false;mode=0;gui:update(16)
assert(btn.inputActionName=="USEDPLUS_TIRES")
handlers[eventId]();assert(clicks==2)
gui.frameInputHandled=false;btn.disabled=true;handlers[eventId]();assert(clicks==2)
btn.disabled=false;mode=1;bound="BUTTON_CUSTOM";gui:update(16)
assert(btn.inputActionName=="USEDPLUS_TIRES");handlers[eventId]();assert(clicks==3)
gui.frameInputHandled=false;gui.currentListener={target={}};context="DIALOG"
handlers[eventId]();gui:update(16);gui:onMenuInput("MENU_PAGE_NEXT",1)
assert(clicks==3 and forwarded>0 and next(handlers)==nil)
gui.currentListener=dealer;context="MENU";bound=""
btn.parent.elements={{inputActionName="MENU_PAGE_NEXT",getIsVisible=function()return true end}}
gui:update(16);assert(btn.inputActionName=="USEDPLUS_TIRES")
btn.visible=false;gui:update(16);assert(next(handlers)==nil)
print("Passed five score bands, refreshed highlight, keyboard, gamepad, rebinding, dealer collisions and modal isolation.")

InputAction.MENU_EXTRA_1, InputAction.MENU_EXTRA_2, InputAction.MENU_ACTIVATE = "MENU_EXTRA_1","MENU_EXTRA_2","MENU_ACTIVATE"
local parent={elements={}}
local function clone()
    local button=setmetatable({parent=parent,visible=true,onFocusActivate=function(self)self.count=(self.count or 0)+1 end},{__index=btn})
    table.insert(parent.elements,button)
    return button
end
local search,inspect,finance,repaint=clone(),clone(),clone(),clone()
inspect.visible=false
local shop={usedPlusInspectButton=inspect,usedPlusSearchButton=search,usedPlusFinanceButton=finance,usedPlusRepaintButton=repaint}
gui.currentListener={target=shop}
gui:update(16)
assert(search.inputActionName=="MENU_EXTRA_1" and finance.inputActionName=="MENU_EXTRA_2" and repaint.inputActionName=="MENU_ACTIVATE")
gui.frameInputHandled=false;gui:onMenuInput("MENU_EXTRA_1",1);assert(search.count==1 and not inspect.count)
search.visible=false;inspect.visible=true;gui:update(16)
gui.frameInputHandled=false;gui:onMenuInput("MENU_EXTRA_1",1);assert(inspect.count==1)
gui.frameInputHandled=false;gui:onMenuInput("MENU_ACTIVATE",1);assert(repaint.count==1)
print("Passed native dealer clone bindings and workshop repaint collision checks.")
