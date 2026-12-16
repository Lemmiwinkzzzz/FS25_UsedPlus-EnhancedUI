-- UsedPlus draws some button captions as independent Text elements over hit areas.
-- Match their reviewed profiles, leaving prices, descriptions and table cells alone.
EnhancedButtonText = {}
local captionProfiles = {
    acpTabText=true, acpTabTextActive=true, acpButtonText=true, acpActionBtn2Text=true,
    acpActionBtn3Text=true, acpActionBtnWideText=true, ftComponentLabel=true, ftCellNum=true,
    ftModeBtnText=true, ftActionBtnText=true, ftRepairBtnText=true, ftTypeBtnText=true, ftCancelBtnText=true,
    fskModeLabel=true, fskSystemLabel=true, fskTireLabel=true, fskDiagBtnText=true, fskTireOptionTitle=true,
    fluidsServiceTitle=true, lrOptionTitle=true, negQuickBtnText=true, rpQuickBtnText=true,
    stComponentLabel=true, stDiagText=true, stStartText=true, tlPaginationText=true,
    upeWorkshopChoiceName=true, tiresQualityBtnTitle=true, usTierName=true, usQualityName=true, uvpTierBtnText=true
}

-- Only single-caption overlays occupy the entire hit area. A title above a
-- price, icon or description keeps its own line inside that card.
local adjacencies = {
    acpButtonText=1, acpActionBtn2Text=1, acpActionBtn3Text=1, acpActionBtnWideText=1,
    negQuickBtnText=-1, rpQuickBtnText=-1, tlPaginationText=-1, uvpTierBtnText=-1,
    fskSystemLabel=-1, fskTireLabel=-1, fskDiagBtnText=-1, ftModeBtnText=-1,
    ftActionBtnText=-1, ftRepairBtnText=-1, ftCancelBtnText=-1, stDiagText=-1, stStartText=-1
}

local function labelButton(el, profile)
    if el.typeName ~= "Text" or not el.parent then return end
    local id = el.id or ""
    local tab = id:match("^tabText(%d+)$")
    local target = tab and "tabBtn"..tab or id:match("^(.-Btn)Text$")
    if id == "payBtnText" then target = "paySelectedBtn"
    elseif id == "infoBtnText" then target = "infoSelectedBtn" end
    local direction = adjacencies[profile]
    if not direction and not target then return end
    local siblings = el.parent.elements or {}
    for i, sibling in ipairs(siblings) do
        if target and sibling.typeName == "Button" and sibling.id == target then return sibling end
        if direction and sibling == el then
            local hit = siblings[i+direction]
            if hit and hit.typeName == "Button" then return hit end
        end
    end
end

-- GIANTS adds the active key glyph width to a centered button's text offset,
-- so the icon and caption form one centered group. Profile and state offsets
-- were authored for other font sizes and would displace that group again.
local function centeredOffset(el)
    local hit = el.upeCaptionButton
    if hit then
        local l,b,r,t = el:getBorders()
        local hl,hb,hr,ht = hit:getBorders()
        return (hl+hr-l-r)/2, (hb+ht-b-t)/2
    end
    if el.getIconModifiedTextOffset and not (el.isKeyboardMode and el.hideKeyboardGlyph) and el:getIconSize() > 0 then
        return el:getIconModifiedTextOffset(0,0)
    end
    return 0,0
end

local function centeredShadow(el)
    local x,y = centeredOffset(el)
    local sx,sy = TextElement.getText2Offset(el)
    local tx,ty = TextElement.getTextOffset(el)
    return x + sx-tx, y + sy-ty
end

function EnhancedButtonText.center(el)
    el.textAlignment = RenderText.ALIGN_CENTER
    el.textVerticalAlignment = TextElement.VERTICAL_ALIGNMENT.MIDDLE
    el.firstLineIndentation = 0
    el.getTextOffset = centeredOffset
    el.getText2Offset = centeredShadow
end

function EnhancedButtonText.collect(layout, entry)
    local el = entry.element
    if el.typeName ~= "Text" and el.typeName ~= "Button" then return end
    local profile = type(el.profile) == "string" and el.profile:gsub("^upeWorkshop_", "")
    local caption = el.typeName == "Button" or el.typeName == "Text" and
        (captionProfiles[profile] or (el.id or ""):match("BtnText$") or el.parent and el.parent.typeName == "MultiTextOption" and el.parent.textElement == el)
    EnhancedStyle.bind(el,caption)
    if caption and el.setTextInternal then
        el.textBold = true
        el.upeCaptionButton = labelButton(el,profile)
        EnhancedButtonText.center(el)
        table.insert(layout.captions, entry)
        entry.isCaption = true
    end
end

-- Use 18 px at 1080p. Keep at least 18 px on smaller displays before
-- applying the player's UI scale. All captions and hints share this height.
function EnhancedButtonText.size(uiScale)
    uiScale = uiScale or (g_gameSettings and g_gameSettings:getValue("uiScale"))
    local scale = type(uiScale) == "number" and uiScale > 0 and uiScale or 1
    return 18 * scale * math.max(g_pixelSizeY, 1/1080)
end

function EnhancedButtonText.apply(layout)
    if not layout.uiScale then return end
    local size = EnhancedButtonText.size(layout.uiScale)
    local keyboard = g_inputBinding:getInputHelpMode() == GS_INPUT_HELP_MODE_KEYBOARD
    for _, entry in ipairs(layout.captions) do
        local el = entry.element
        if el.sourceText and el.sourceText ~= "" and el:getIsVisible() then
            local hit = el.upeCaptionButton
            local width = hit and math.min(hit.absSize[1],el.absSize[1]) or el.absSize[1]
            if el.inputActionName then
                local glyph = keyboard and el.keyDisplayText and el.keyGlyphSize or el.iconSize
                if glyph and glyph[1] > 0 and not (keyboard and el.hideKeyboardGlyph) then
                    width = width - glyph[1] - math.abs(el.iconTextOffset and el.iconTextOffset[1] or 0)
                end
            end
            width = math.max(g_pixelSizeX, width - 2*g_pixelSizeX)
            local lines = math.max(1, math.floor(el.absSize[2] / (size * (el.textLineHeightScale or 1.1))))
            if el.defaultTextSize ~= size or el.textSize ~= size or el.textMaxWidth ~= width
                or (el.defaultText2Size or 0) > 0 and el.defaultText2Size ~= size
                or el.textMaxNumLines ~= lines or el.textLayoutMode ~= TextElement.LAYOUT_MODE.TRUNCATE then
                el.defaultTextSize, el.textMinSize = size, size
                if (el.defaultText2Size or 0) > 0 then el.defaultText2Size = size end
                el.textMaxWidth, el.textMaxNumLines = width, lines
                el.textLayoutMode = TextElement.LAYOUT_MODE.TRUNCATE
                el:setTextInternal(el.sourceText, nil, true)
            end
        end
    end
end

-- Short hit areas can only hold one line. Reveal the original localized caption
-- on hover or focus, including for labels painted over a separate hit button.
function EnhancedButtonText.drawOverflow(layout)
    if not layout.uiScale then return end
    local focused = FocusManager:getFocusedElement()
    for _, entry in ipairs(layout.captions) do
        local el = entry.element
        if el.sourceText and el.sourceText ~= "" and el.text ~= el.sourceText and el:getIsVisible() then
            local l,b,r,t = el:getBorders()
            local active = el == focused or el:getIsHighlighted()
            if not active and el.typeName == "Text" then
                local x,y = (l+r)/2,(b+t)/2
                for _, control in ipairs(layout.buttons) do
                    if (control == focused or control:getIsHighlighted()) and control:getIsVisible() then
                        local cl,cb,cr,ct = control:getBorders()
                        if x >= cl and x <= cr and y >= cb and y <= ct then active = true; break end
                    end
                end
            end
            if active then
                local left,bottom,right,top = (layout.panel or layout.root):getBorders()
                local size = EnhancedButtonText.size(layout.uiScale)
                local pad = size*0.4/g_screenAspectRatio
                setTextBold(el.textBold == true)
                local width = math.min(right-left, getTextWidth(size,el.sourceText)+2*pad)
                setTextWrapWidth(math.max(g_pixelSizeX,width-2*pad))
                local height = getTextHeight(size,el.sourceText) + size*0.6
                local x = math.max(left,math.min(l,right-width))
                local y = t+height <= top and t or math.max(bottom,b-height)
                drawFilledRect(x,y,width,height,.02,.025,.021,1)
                setTextColor(1,1,1,1)
                setTextAlignment(RenderText.ALIGN_LEFT)
                setTextVerticalAlignment(RenderText.VERTICAL_ALIGN_BASELINE)
                renderText(x+pad,y+height-size*1.1,size,el.sourceText)
                setTextWrapWidth(0)
                setTextBold(false)
                return
            end
        end
    end
end
