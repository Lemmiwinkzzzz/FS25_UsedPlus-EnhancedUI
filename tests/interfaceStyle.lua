dofile("scripts/InterfaceStyle.lua")
g_languageShort="en"
local function label(source,expected)
    assert(EnhancedStyle.caption(source)==expected,source.." -> "..EnhancedStyle.caption(source))
    assert(EnhancedStyle.caption(expected)==expected,expected.." changed on second pass")
end
label("TAKE OUT A LOAN","Take out a loan")
label("OBD DIAGNOSTIC SCANNER - FIELD SERVICE","OBD diagnostic scanner - field service")
label("VEHICLE DNA","Vehicle DNA")
label("5 YEARS","5 years")
label("UsedPlus Admin Panel","UsedPlus admin panel")
label("View RVB component life","View RVB component life")
label("Better Contracts","Better Contracts")
label("Oil used: %.1fL","Oil used: %.1fL")
label("< Prev","Previous")
label("Next >","Next")
label("Submit Loan","Submit loan")
local function element(id,source)
    return {id=id,typeName="Text",sourceText=source,textUpperCase=true,
        setTextInternal=function(self,v) self.sourceText=self.textUpperCase and v:upper() or v; return true end}
end
local title=element("statsSectionHeaderText","CREDIT & STATISTICS")
EnhancedStyle.bind(title)
assert(title.sourceText=="Credit & statistics")
title:setTextInternal("LIFETIME STATISTICS")
assert(title.sourceText=="Lifetime statistics")
local button=element("closeButton","CLOSE")
EnhancedStyle.bind(button,true)
button:setTextInternal("VIEW REPORT")
assert(button.sourceText=="View report")
local name=element("vehicleNameText","MAN TGS 18 Series")
EnhancedStyle.bind(name)
assert(name.sourceText=="MAN TGS 18 Series" and not name.upeCaptionBound)
local input=element("farmName","Green Hills Forestry")
EnhancedStyle.bind(input)
assert(not input.upeCaptionBound)
local pick=element("","MAN TGS 18 SERIES")
pick.parent={typeName="MultiTextOption",id="tradeInVehicleSelector",textElement=pick,texts={"MAN TGS 18 Series"},getState=function()return 1 end}
EnhancedStyle.bind(pick,true)
assert(pick.sourceText=="MAN TGS 18 Series")
pick:setTextInternal("John Deere 40 Series L")
assert(pick.sourceText=="John Deere 40 Series L")
g_languageShort="de"
label("Fahrzeug kaufen","Fahrzeug kaufen")
local translated=element("dialogTitleElement","Kredit aufnehmen")
EnhancedStyle.bind(translated)
translated:setTextInternal("Kredit aufnehmen")
assert(translated.sourceText=="Kredit aufnehmen")

-- The same ESC footer button is reused by GIANTS on other pages.
g_languageShort="en"
dofile("scripts/Dashboard.lua")
local shared=element("footer","")
local page={setMenuButtonInfoDirty=function(self) self.dirty=true end}
local menu={menuButton={shared},currentPage=page}
EnhancedDashboard.attachFooter({target=menu,draw=function() end},{page=page})
assert(page.dirty)
shared:setTextInternal("TAKE LOAN")
assert(shared.sourceText=="Take loan" and shared.textUpperCase)
menu.currentPage={}
shared:setTextInternal("Map view")
assert(shared.sourceText=="MAP VIEW" and shared.textUpperCase)
print("Passed casing, proper names, dynamic labels, translations and native menu isolation.")

local calls=0
g_pixelSizeX,g_pixelSizeY=1/1920,1/1080
drawOutlineRect=function(x,y,w,h,px,py,r,g,b,a)
    assert(px==2/1920 and py==2/1080 and r==.66 and a==1)
    calls=calls+1
end
EnhancedStyle.focusOutline({getBorders=function() return .1,.2,.3,.4 end})
assert(calls==1)

-- Only newly inserted UsedPlus settings rows get the new caption behavior.
local listener
addModEventListener=function(l) listener=l end
dofile("scripts/InterfaceStyle.lua")
local other=element("other","BASE GAME")
local own=element("section","USEDPLUS SETTINGS")
local frame={gameSettingsLayout={elements={other}}}
local extension={addSettingsElements=function(_,f) table.insert(f.gameSettingsLayout.elements,own) end}
FS25_UsedPlus={UsedPlusSettingsMenuExtension=extension}
listener:loadMap()
extension:addSettingsElements(frame)
assert(other.sourceText=="BASE GAME" and not other.upeCaptionBound)
assert(own.sourceText=="UsedPlus settings")
