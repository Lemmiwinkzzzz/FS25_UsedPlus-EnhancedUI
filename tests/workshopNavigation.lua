-- A modal window owns the controls even when their click targets are separate forms.
local function noop() end
local mode, focus, ctrl = 1
GS_INPUT_HELP_MODE_GAMEPAD = 1
g_inputBinding = {getInputHelpMode=function() return mode end}
Gui = {onMenuInput=function() error("unexpected pass-through") end, onReleaseMovement=noop, keyEvent=noop}
Input = {KEY_tab=9,KEY_lctrl=1,KEY_rctrl=2,isKeyPressed=function(key) return ctrl and key==1 end}
InputAction = {MENU_ACCEPT="A",MENU_BACK="B",MENU_CANCEL="Y",MENU_ACTIVATE="X",
    MENU_PAGE_PREV="LB",MENU_PAGE_NEXT="RB",MENU_AXIS_UP_DOWN="UD",MENU_AXIS_LEFT_RIGHT="LR"}
FocusManager = {currentGui="Workshop", getFocusedElement=function() return focus end,
    setFocus=function(_,el) assert(el:canReceiveFocus()); focus=el; return true end}
EnhancedForms = {bindNumberField=noop}
dofile("scripts/Navigation.lua")
local root = {name="Workshop", update=noop}
g_gui = setmetatable({currentListener=root,isInputListening=true},{__index=Gui})
local function button(id,x,footer)
    return {id=id,upeWorkshopSlot=footer, hideKeyboardGlyph=true, setHandleFocus=noop,
        getBorders=function()return x,0,x+.15,.1 end,
        getIsVisible=function(self)return not self.hidden end,
        getIsDisabled=function(self)return self.disabled end,
        canReceiveFocus=function(self)return not self.hidden and not self.disabled end,
        setInputAction=function(self,action) self.action=action end,
        onFocusActivate=function(self) self.clicks=(self.clicks or 0)+1 end}
end
local a,b,c = button("repair1",.1),button("repair2",.29),button("repair3",.46)
local paint,tires,inspect=button("repaint2",.29),button("tires2",.29),button("inspection1",.7)
local pay, finance, cancel = button("pay",.46,true),button("finance",.72,true),button("cancel",.9,true)
for _,el in ipairs({a,b,c,paint,tires}) do el.upeChoice=true end
a.upeRow,b.upeRow,c.upeRow,paint.upeRow,tires.upeRow,inspect.upeRow=1,1,1,2,3,2
pay.upeRow,finance.upeRow,cancel.upeRow=4,4,4
local dialog={syncActions=noop,wsPay=pay,wsFinance=finance,wsBack=cancel,inspection1=inspect,leave=function(self) self.left=true end}
function dialog:stepSelection(el,dir)
    if el==b and dir==1 then FocusManager:setFocus(c) end
end
local s=EnhancedNavigation.attachWorkshop(root,dialog,{a,b,c,paint,tires,inspect,pay,finance,cancel})
local function input(key,value,analog)
    g_gui.frameInputHandled=false
    g_gui:onMenuInput(key,value or 1,nil,analog or false)
    assert(g_gui.frameInputHandled)
    g_gui:onReleaseMovement(key)
    root:update(16)
end
EnhancedNavigation.openWorkshop(s,b)
assert(focus==b and pay.action=="MENU_CANCEL" and finance.action=="MENU_ACTIVATE")
assert(cancel.action=="MENU_BACK" and not cancel.hideKeyboardGlyph)
input("UD",-1);assert(focus==b and #s.prompts==3 and s.prompts[2].key=="D-pad L/R")
input("LR",1,true);assert(focus==inspect and #s.prompts==2 and not inspect.clicks)
input("LR",-1,true);assert(focus==b and not b.clicks)
input("LR");assert(focus==c and not c.clicks and not pay.clicks)
input("UD",-1,true);assert(focus==paint and not paint.clicks)
input("UD",-1,true);assert(focus==tires and not tires.clicks)
input("UD",-1,true);assert(focus==pay)
finance.disabled=true
input("LR");assert(focus==pay)
input("LR",1,true);assert(focus==cancel)
input("LR",-1,true);assert(focus==pay)
input("X");assert(not finance.clicks)
input("Y");assert(pay.clicks==1)
mode=0
root:update(16)
assert(pay.action=="MENU_ACCEPT" and cancel.action=="MENU_BACK")
input("UD");assert(focus==tires)
input("A");assert(tires.clicks==1 and pay.clicks==1)
ctrl=true
input("A");assert(pay.clicks==2)
ctrl=false
finance.disabled=false
input("X");assert(finance.clicks==1)
inspect.hidden=true
tires.hidden=true
root:update(16);assert(focus==b)
input("UD",-1);assert(focus==paint)
input("UD",-1);assert(focus==pay)
g_gui:keyEvent(0,Input.KEY_tab,0,true);assert(focus==finance)
input("B");assert(dialog.left)
print("Workshop navigation, shortcuts, keyboard and disabled actions passed.")

-- Measure the two-row footer with estimated font metrics and the longer
-- preset legend. All shortcut labels must stay above the action buttons.
dofile("scripts/ButtonTypography.lua")
local ui, slotWidth, slotHeight
g_gameSettings={getValue=function() return ui end}
setTextAlignment,setTextVerticalAlignment,setTextBold,setTextColor=noop,noop,noop,noop
RenderText={ALIGN_LEFT=0,VERTICAL_ALIGN_MIDDLE=1,VERTICAL_ALIGN_BASELINE=0}
function getTextWidth(height,text) return height*#text*.51/g_screenAspectRatio end
local function check(x,y,w,h)
    assert(x>=0 and y>=-1e-7 and x+w<=slotWidth+1e-7 and y+h<=slotHeight+1e-7)
end
function renderText(x,y,h,label) check(x,y-h/2,getTextWidth(h,label),h) end
ButtonOverlay={new=function() return {setColor=noop,
    getButtonWidth=function(_,key,h) return getTextWidth(.55*h,key)+h/g_screenAspectRatio end,
    renderButton=function(self,key,x,y,h) check(x,y,self:getButtonWidth(key,h),h) end} end}
a.hidden=false
focus=a
for _,screen in ipairs({{1280,800},{1920,1080},{3440,1440},{3840,2160}}) do
    g_pixelSizeX,g_pixelSizeY,g_screenAspectRatio=1/screen[1],1/screen[2],screen[1]/screen[2]
    for _,setting in ipairs({.75,1,1.1,1.25}) do
        ui=setting
        for _,device in ipairs({1,0}) do
            mode=device
            root:update(16)
            local expected=device==1 and 3 or 4
            assert(#s.prompts==expected and s.prompts[expected-1].label=="Change choice")
            do
                local height=774
                local layout={root=root,height=height,hint={width=708,height=43}}
                local factor=math.min(ui*1.35*screen[2]/1080,.96*screen[2]/height)
                local scale,extra=EnhancedNavigation.fitFooter(layout,factor,.96)
                slotWidth,slotHeight=708*scale*g_pixelSizeX,43*scale*g_pixelSizeY+extra
                assert(height*scale*g_pixelSizeY+extra<=.960001)
                EnhancedNavigation.drawHints(s,0,0,slotWidth,slotHeight)
            end
        end
    end
end
print("Workshop shortcut bounds passed at four display sizes.")
