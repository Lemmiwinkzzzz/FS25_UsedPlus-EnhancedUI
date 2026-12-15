-- Exercise the purchase footer in a normalized screen. The font metric is
-- an estimate. A device change must not push an action outside the panel.
dofile("scripts/ButtonTypography.lua")
dofile("scripts/InterfaceStyle.lua")
dofile("scripts/Navigation.lua")
dofile("scripts/ReviewedLayouts.lua")
dofile("scripts/EnhancedUI.lua")
local function noop() end
local function yes() return true end
local mode, scale, focus, hint, count
GS_INPUT_HELP_MODE_GAMEPAD, GS_INPUT_HELP_MODE_KEYBOARD = 1, 0
g_inputBinding = {getInputHelpMode=function() return mode end}
g_gameSettings = {getValue=function() return scale end}
InputAction = {MENU_ACCEPT=1}
Logging = {info=noop}
EnhancedForms = {install=noop, bindNumberField=noop}
FocusManager = {currentGui="UnifiedPurchaseDialog", setFocus=function(_,el) focus=el end,
    getFocusedElement=function() return focus end}
GuiUtils = {getNormalizedScreenValues=function() return {1/1920,1/1080} end,
    getNormalizedValue=function(_,horizontal) return horizontal and 1/1920 or 1/1080 end,
    getNormalizedYValue=function() return 1/1080 end}
RenderText = {ALIGN_LEFT=0,VERTICAL_ALIGN_MIDDLE=1,VERTICAL_ALIGN_BASELINE=0}
setTextAlignment, setTextBold, setTextColor, setTextVerticalAlignment = noop,noop,noop,noop
function getTextWidth(size,label) return size*#label*.5/g_screenAspectRatio end
local function bounds(x,y,w,h)
    local l,b,r,t=hint:getBorders()
    assert(x>=l-1e-7 and x+w<=r+1e-7 and y>=b-1e-7 and y+h<=t+1e-7,"shortcut outside footer")
    count=count+1
end
function renderText(x,y,size,label)
    assert(math.abs(size-EnhancedButtonText.size(scale))<1e-8)
    bounds(x,y-size/2,getTextWidth(size,label),size)
end
ButtonOverlay={new=function() return {setColor=noop,
    getButtonWidth=function(_,key,h) return getTextWidth(.55*h,key)+.96*h/g_screenAspectRatio end,
    renderButton=function(self,key,x,y,h) bounds(x,y,self:getButtonWidth(key,h),h) end} end}
local function widget(parent,kind,id,x,y,w,h)
    local el={parent=parent,elements={},id=id,typeName=kind,position={x/1920,-y/1080},size={w/1920,h/1080},
        setHandleFocus=noop,canReceiveFocus=yes,getIsActive=yes,setInputAction=noop,invalidateLayout=noop}
    function el:setPosition(a,b) self.position={a,b} end
    function el:setSize(a,b) self.size={a,b} end
    function el:getBorders()
        local l,_,_,t=parent:getBorders()
        local left,top=l+self.position[1],t+self.position[2]
        return left,top-self.size[2],left+self.size[1],top
    end
    table.insert(parent.elements,el)
    return el
end
local root={name=FocusManager.currentGui, elements={}, onOpen=noop, update=noop,
    getBorders=function() return 0,0,1,1 end,upeFooterSizes={confirmButton={width=250,height=42}}}
local panel=widget(root,"GuiElement","dialogElement",0,0,1040,708)
local content=widget(panel,"GuiElement","content",0,0,1040,708)
local selector=widget(content,"MultiTextOption","modeSelector",26,263,475,37)
hint=widget(content,"Text","upeNavigationHint",14,666,578,38)
hint.draw=noop
local bar=widget(panel,"BoxLayout","footer",606,664,422,42)
bar.name="upeFooterActions"
local btn=widget(bar,"Button","confirmButton",0,0,250,42)
btn.onClickCallback,btn.inputActionName=noop,"MENU_CANCEL"
function root:getDescendantById(id) return ({dialogElement=panel,upeNavigationHint=hint})[id] end
g_gui={currentListener=root}
EnhancedLayouts.scaleAddonDialog(root,{modeSelector=selector})
focus=selector
local wrapped=false
for _,screen in ipairs({{1280,800},{1920,1080},{3440,1440},{3840,2160}}) do
    g_pixelSizeX,g_pixelSizeY,g_screenAspectRatio=1/screen[1],1/screen[2],screen[1]/screen[2]
    for _,ui in ipairs({.75,1,1.1,1.25}) do
        scale,mode=ui,1
        root:onOpen()
        for _,device in ipairs({1,0,1}) do
            mode,count=device,0
            root:update(16)
            hint:draw()
            assert(count==(device==1 and 6 or 8),"missing prompt")
            local l,b,r,t=panel:getBorders()
            local x,y,z,v=bar:getBorders()
            local _,bottom,right,top=hint:getBorders()
            assert(l>=0 and r<=1 and b>=.01999 and t<=.98001 and math.abs(b+t-1)<1e-7)
            assert(y>=b and z<=r and right<x and bottom>=b and top<=t)
            assert(math.abs(y+v-bottom-top)<1e-7,"actions misaligned")
            wrapped=wrapped or hint.size[2]>bar.size[2]
        end
    end
end
assert(wrapped,"no second row tested")
print("Passed purchase footer bounds and input switching at four resolutions and four UI scales.")
