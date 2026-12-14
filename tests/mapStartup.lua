-- Model a preloaded UsedPlus dialog followed by FS25's native menu.
-- Only the addon's changes to the temporary XML are under test.
local panel = "GUI.GuiElement(0)"
local bar = panel..".BoxLayout(0)"
local button = bar..".Button(0)"
local children = {GUI={"GuiElement"}, [panel]={"Bitmap","Bitmap","Bitmap","GuiElement","BoxLayout"}, [bar]={"Button"}}
local xml = {
    [panel.."#id"]="dialogElement", [panel.."#size"]="600px 400px",
    [panel..".Bitmap(0)#profile"]="fs25_dialogBgMiddle",
    [panel..".Bitmap(1)#profile"]="fs25_dialogBgTop",
    [panel..".Bitmap(2)#profile"]="fs25_dialogBgBottom",
    [panel..".GuiElement(0)#profile"]="fs25_dialogContentContainer",
    [bar.."#profile"]="fs25_dialogButtonBox",
    [button.."#id"]="closeButton", [button.."#profile"]="buttonBack",
    [button.."#text"]="CLOSE", [button.."#onClick"]="onClose"
}
function getXMLNumOfChildren(doc,key)
    assert(doc==xml,"native XML reached UsedPlus layout code")
    return #(children[key] or {})
end
function getXMLElementName(_,key)
    local parent,index=key:match("^(.*)%.%*%((%d+)%)$")
    return children[parent][tonumber(index)+1]
end
function getXMLString(doc,key) return doc[key] end
function setXMLString(doc,key,value) doc[key]=value end

Logging={info=function() end,warning=function(fmt,...) error(string.format(fmt,...)) end}
g_currentModDirectory="mods/FS25_UsedPlusEnhancedUI/"
g_currentModName="FS25_UsedPlusEnhancedUI"
Gui={}
function Gui:loadGui(path,name,target,extra)
    local root={xmlFilename=path,getDescendantById=function() end}
    return self:loadGuiRec(target.xml, "GUI", root, target, extra)
end
function Gui:loadGuiRec(doc, key, root, target, extra)
    assert(key=="GUI" and extra==target and doc==target.xml)
    if doc==xml then
        -- TextElement:updateAbsolutePosition re-enters setTextInternal when a
        -- fixed-size button uses resize mode before fitToContent is cleared.
        local function attr(k) return doc[button.."#"..k] end
        assert(attr("textLayoutMode")=="overflow" and attr("textMaxNumLines")=="1")
        assert(attr("textAutoHeight")=="false" and attr("textAutoWidth")=="false")
        assert(attr("fitToContent")=="false" and attr("onClick")=="onClose")
        assert(attr("inputAction")=="MENU_BACK")
        local size=root.upeFooterSizes.closeButton
        assert(size.width==220 and size.height==42)
    else
        assert(not root.upeFooterSizes and next(doc)==nil)
    end
    return root,extra
end

dofile("scripts/ReviewedLayouts.lua")
dofile("scripts/InterfaceStyle.lua")
dofile("scripts/EnhancedUI.lua")
local dialog={xml=xml}
Gui:loadGui("mods/FS25_UsedPlus.zip/gui/SearchDetailsDialog.xml","SearchDetailsDialog",dialog,dialog)
local map={xml={}}
local root,extra=Gui:loadGui("dataS/gui/InGameMenuMapFrame.xml","InGameMenuMapFrame",map,map)
assert(root and extra==map)
print("Passed footer preload settings and native menu argument/return isolation.")
