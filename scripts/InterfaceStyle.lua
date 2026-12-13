-- Presentation rules for the addon's own windows and the UsedPlus GUI trees.
EnhancedStyle = {}

local spelling = {usedplus="UsedPlus", obd="OBD", rvb="RVB", uyt="UYT", dna="DNA",
    ai="AI", gmc="GMC", apy="APY", apr="APR", hp="HP", bue="BUE", els="ELS",
    ok="OK", esc="Esc", ctrl="Ctrl", shift="Shift", tab="Tab",
    fl="FL", fr="FR", rl="RL", rr="RR"}
local properNames = {"Better Contracts","Farmland Market","Use Your Tyres","Real Vehicle Breakdowns",
    "Field Service Kit","Shop","Garage"}
local pageLabels = {["prev"]="Previous", ["< prev"]="Previous", ["< previous"]="Previous",
    ["prev <"]="Previous", ["next >"]="Next", ["> next"]="Next"}
local function english()
    return g_languageShort == "en"
end

-- Call only for authored interface copy. User values and names never enter this
-- formatter. Format placeholders, binding names, units and model codes are opaque.
function EnhancedStyle.caption(text)
    if not english() or type(text) ~= "string" then return text end
    local navigation = pageLabels[text:lower()]
    if navigation then return navigation end
    if text:find("://",1,true) or text:find("github.com/",1,true) then return text end
    local first = true
    local function word(position, token)
        local prefix = text:sub(1,position-1)
        local initial = first and not prefix:find("%d") or prefix:match("[.!?]%s+$") or prefix:match("\n%s*$")
        if prefix:match("[Ee]st%.%s+$") then initial = false end
        if first and (prefix:match("^%d+%-%d+%s+$") or prefix:match("^%d+%s*%($")) then initial=true end
        first = false
        if prefix:match("%%[%.%d]*$") or token:find("%d") or token:find("%l%u")
            or #token == 1 and token ~= "A" or prefix:match("%d$") then return token end
        local lower = token:lower()
        if spelling[lower] then return spelling[lower] end
        if token:match("^I'") or token == "AM" or token == "BC" or token == "FM" then return token end
        if initial then return lower:sub(1,1):upper() .. lower:sub(2) end
        return lower
    end
    local result = text:gsub("()([%a][%w']*)", word)
    for _, name in ipairs(properNames) do
        if text:find(name,1,true) or text:find(name:upper(),1,true) then
            local pattern = "%f[%a]["..name:sub(1,1)..name:sub(1,1):lower().."]"..name:sub(2):lower().."%f[%A]"
            result = result:gsub(pattern,name)
        end
    end
    result = result:gsub("'search used'", "'Search used'"):gsub("→ list for sale", "→ List for sale")
    return result
end

local function authorText(value, environment)
    if not value or value == "" or not english() then return value end
    local key, colon = value:match("^%$l10n_([^:]+)(:?)$")
    if key then
        if key == "usedplus_std_vehicleName" then return value end
        local translated = g_i18n:getText(key, environment)
        if not translated or translated == key or translated:match("^Missing ") then return value end
        if key == "usedplus_inGameMenuTitle" then
            return (translated:gsub("Finance & Searches", "Finance & searches"))
        end
        local result = EnhancedStyle.caption(translated)
        if result ~= translated then return result .. colon end
    elseif value == "Create Test Lease" or value == "Expire Lease" or value == "Lease Testing" then
        return EnhancedStyle.caption(value)
    end
    return value
end

-- Called after layout edits, before native localization and profile casing.
function EnhancedStyle.prepare(xml, path, environment)
    for i=0,getXMLNumOfChildren(xml,path)-1 do
        local child = ("%s.*(%d)"):format(path,i)
        local tag = getXMLElementName(xml,child)
        if tag:lower() ~= "guiprofiles" then
            if tag == "Text" or tag == "Button" or tag == "MultiTextOption" then
                setXMLString(xml,child.."#textUpperCase","false")
                local value = getXMLString(xml,child.."#text")
                local display = authorText(value,environment)
                if display ~= value then setXMLString(xml,child.."#text",display) end
            end
            EnhancedStyle.prepare(xml,child,environment)
        end
    end
end

-- These live fields contain computed interface labels. Other Text nodes may
-- contain a vehicle name, a farm name, a player-entered value or mixed prose.
local generated = {creditRatingText=true, ratingText=true, financeCreditText=true,
    leaseCreditText=true, financeInterestRateText=true, leaseInterestRateText=true,
    scoreTrendText=true, detailComponentName=true, dialogTitleElement=true, titleText=true,
    statsSectionHeaderText=true, resultHeaderText=true, resultTitleText=true, reliabilityHeader=true,
    conditionLabel=true, dealRatingText=true, creditScoreRating=true, ftGridTitle=true, ftStatusMsg=true,
    priceLabel1=true, priceLabel2=true, finLabel1=true, finLabel2=true, finLabel3=true, finLabel4=true,
    yourPriceLabel=true, selectedTireText=true, dealTypeText=true, dealStatusText=true}
function EnhancedStyle.bind(el, action)
    if el.upeCaptionBound or not el.setTextInternal then return end
    local option = el.parent and el.parent.typeName == "MultiTextOption" and el == el.parent.textElement
    local id = (el.id or ""):gsub("^repair_",""):gsub("^tires_",""):gsub("^inspection_","")
    if not (action or generated[id] or option) then return end
    el.upeCaptionBound = true
    el.textUpperCase = false
    -- The trade-in list displays real vehicle names.
    if option and el.parent.id == "tradeInVehicleSelector" then
        local raw = el.parent.texts and el.parent.texts[el.parent:getState()]
        if raw then el:setTextInternal(raw,nil,true) end
        return
    end
    if not english() then return end
    local native = el.setTextInternal
    function el:setTextInternal(value,...)
        return native(self,EnhancedStyle.caption(value),...)
    end
    if el.sourceText and el.sourceText ~= "" then el:setTextInternal(el.sourceText,nil,true) end
end

function EnhancedStyle.focusOutline(element)
    local l,b,r,t = element:getBorders()
    drawOutlineRect(l,b,r-l,t-b,2*g_pixelSizeX,2*g_pixelSizeY,.66,.91,.02,1)
end

-- UsedPlus constructs its settings in the native settings page without GUI XML.
-- Limit edits to the rows its own builder inserts and retain its option indexes.
local function styleSettings(extension)
    if not extension or not extension.addSettingsElements or extension.upeStyledRows then return end
    local addRows = extension.addSettingsElements
    function extension:addSettingsElements(frame,...)
        local rows = frame.gameSettingsLayout.elements
        local first = #rows+1
        local result = addRows(self,frame,...)
        for index=first,#rows do
            local row = rows[index]
            if row.typeName == "Text" then
                EnhancedStyle.bind(row,true)
            else
                for _, child in ipairs(row.elements) do
                    if child.typeName == "Text" then
                        EnhancedStyle.bind(child,true)
                    elseif child.textElement then
                        EnhancedStyle.bind(child.textElement,true)
                    end
                end
            end
        end
        return result
    end
    extension.upeStyledRows = true
end

if addModEventListener and not g_dedicatedServer then
    addModEventListener({loadMap=function()
        styleSettings(FS25_UsedPlus and FS25_UsedPlus.UsedPlusSettingsMenuExtension)
    end})
end
