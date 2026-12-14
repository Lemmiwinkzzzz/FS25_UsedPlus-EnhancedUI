dofile("scripts/InterfaceStyle.lua")
dofile("scripts/ButtonTypography.lua")
local mode, focused, reveals = 1, nil, 0
GS_INPUT_HELP_MODE_KEYBOARD = 1
g_inputBinding = {getInputHelpMode=function() return mode end}
TextElement = {LAYOUT_MODE={TRUNCATE=1}, VERTICAL_ALIGNMENT={MIDDLE=1}}
FocusManager = {getFocusedElement=function() return focused end}
RenderText = {ALIGN_LEFT=0, VERTICAL_ALIGN_BASELINE=0}
setTextAlignment = function() end
setTextVerticalAlignment = function() end
setTextBold = function() end
setTextColor = function() end
setTextWrapWidth = function() end
getTextWidth = function(size,text) return size * #text * .55 / g_screenAspectRatio end
getTextHeight = function(size) return size end
drawFilledRect = function(x,y,w,h) assert(x>=0 and y>=0 and x+w<=1 and y+h<=1) end

local function makeLayout(scale)
    return {uiScale=scale, captions={}, buttons={}, root={getBorders=function() return 0,0,1,1 end}}
end
local function caption(layout,kind,profile,text,width,height)
    local el = {typeName=kind, profile=profile, sourceText=text,
        absSize={width*layout.uiScale*g_pixelSizeX,height*layout.uiScale*g_pixelSizeY},
        textSize=.01, defaultTextSize=.01, updates=0,
        getBorders=function() return .2,.3,.3,.4 end,
        getIsVisible=function(self) return not self.hidden end,
        getIsHighlighted=function(self) return self.highlighted end,
        setTextInternal=function(self,value)
            assert(value==self.sourceText)
            self.textSize=self.defaultTextSize
            self.text=getTextWidth(self.textSize,value)>self.textMaxWidth and "..." or value
            self.updates=self.updates+1
        end}
    EnhancedButtonText.collect(layout,{element=el})
    return el
end

-- The last column is the expected label height in display pixels at 100%.
for _, resolution in ipairs({{1280,800,18},{1920,1080,18},{3440,1440,24},{3840,2160,36}}) do
    g_screenAspectRatio=resolution[1]/resolution[2]
    g_pixelSizeX,g_pixelSizeY=1/resolution[1],1/resolution[2]
    for _, scale in ipairs({.75,1,1.1,1.25}) do
        local expected=EnhancedButtonText.size(scale)
        assert(math.abs(expected*resolution[2]-resolution[3]*scale)<1e-8)
        local loan,keypad=makeLayout(scale),makeLayout(scale)
        local submit=caption(loan,"Button","buttonOK","SUBMIT LOAN",170,25)
        local cancel=caption(loan,"Button","buttonBack","CANCEL",120,25)
        local title=caption(loan,"Text","fs25_dialogTitle","TAKE OUT A LOAN",500,60)
        local digit=caption(keypad,"Button","upeAmountDigit","7",90,70)
        local preset=caption(keypad,"Text","upeWorkshop_rpQuickBtnText","100%",70,40)
        submit.inputActionName="MENU_ACCEPT"
        submit.keyDisplayText="Ctrl+Enter"
        submit.keyGlyphSize={60*scale*g_pixelSizeX,.02}
        submit.iconSize={14*scale*g_pixelSizeX,.02}
        preset.hidden=true
        mode=1
        EnhancedButtonText.apply(loan)
        EnhancedButtonText.apply(keypad)
        assert(submit.textSize==expected and cancel.textSize==expected and digit.textSize==expected)
        assert(preset.updates==0 and title.updates==0 and submit.textMaxNumLines==1)
        local oldWidth=submit.textMaxWidth
        EnhancedButtonText.apply(loan)
        assert(submit.updates==1)
        mode=2
        preset.hidden=false
        submit.sourceText="CONFIRM VEHICLE PURCHASE WITH FINANCING"
        submit.disabled=true
        EnhancedButtonText.apply(loan)
        EnhancedButtonText.apply(keypad)
        assert(submit.textSize==expected and preset.textSize==expected and submit.textMaxWidth>oldWidth)
        assert(submit.text~=submit.sourceText and digit.text=="7")
        assert(digit.textMaxNumLines==math.floor(70/(resolution[3]*1.1)))
        local before=reveals
        renderText=function(_,_,size,text)
            assert(size==expected and text==submit.sourceText)
            reveals=reveals+1
        end
        focused=submit
        EnhancedButtonText.drawOverflow(loan)
        focused=nil
        EnhancedButtonText.drawOverflow(loan)
        assert(reveals==before+1)
    end
end
print("Passed resolution-aware labels across screens, devices, UI scales and overflow states.")

-- GIANTS places a glyph to the left of the label and supplies half their
-- separation to getTextOffset when the button uses center alignment.
RenderText.ALIGN_CENTER=1
local function near(actual,expected)
    assert(math.abs(actual-expected)<1e-8,("expected %f, got %f"):format(expected,actual))
end
local function centeredButton()
    return {typeName="Button",textAlignment=0,firstLineIndentation=3,
        iconTextOffset={-6,0}, getIconSize=function(self) return self.glyphWidth,18 end,
        getIconModifiedTextOffset=function(self,x,y)
            assert(self.textAlignment==RenderText.ALIGN_CENTER)
            return x+(self.glyphWidth-self.iconTextOffset[1])/2,y
        end,
        getTextOffset=function() return 12,-4 end}
end
for _,width in ipairs({145,240}) do
    local button=centeredButton()
    EnhancedButtonText.center(button)
    for _,glyph in ipairs({0,18,62}) do
        button.glyphWidth=glyph
        local dx,dy=button:getTextOffset()
        near(dy,0)
        local textWidth=70
        local textRight=width/2+dx+textWidth/2
        local groupLeft=width/2+dx-textWidth/2
        if glyph>0 then groupLeft=groupLeft+button.iconTextOffset[1]-glyph end
        near(groupLeft,width-textRight)
    end
    button.hideKeyboardGlyph,button.isKeyboardMode=true,true
    near(button:getTextOffset(),0)
end

-- Painted percentage label has a narrower and lower rectangle than its hit
-- target. The title on a multi-line tire card keeps its separate vertical slot.
local function fixedRect(l,b,r,t) return function() return l,b,r,t end end
local button={typeName="Button",id="quickButton25",getBorders=fixedRect(10,30,130,70)}
local overlay={typeName="Text",profile="upeWorkshop_rpQuickBtnText",id="btn25Text",
    getBorders=fixedRect(32,35,122,55),setTextInternal=function() end}
overlay.parent={elements={button,overlay}}
local layout=makeLayout(1)
EnhancedButtonText.collect(layout,{element=overlay})
local dx,dy=overlay:getTextOffset()
near((32+122)/2+dx,70)
near((35+55)/2+dy,50)
overlay.profile="tiresQualityBtnTitle"
EnhancedButtonText.collect(layout,{element=overlay})
local cardX,cardY=overlay:getTextOffset()
near(cardX,0)
near(cardY,0)
print("Passed button centering for digits, shortcut groups, separate labels and multi-line cards.")
