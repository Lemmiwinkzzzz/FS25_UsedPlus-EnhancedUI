EnhancedDashboard = {}

function EnhancedDashboard.textKey(element)
    return (element.name or ""):match("^usedplus_fmf_.+") or ""
end

function EnhancedDashboard.arrange(layout, page)
    local container = layout.container
    local overview, body, footer = container.elements[2], container.elements[3], container.elements[4]
    if #body.elements ~= 3 then return end
    local byElement = {}
    for _, entry in ipairs(layout.entries) do byElement[entry.element] = entry end
    local guide, columns, credits = byElement[overview], byElement[body], byElement[footer]
    columns.y = layout.minY + layout.height - columns.height
    guide.y = credits.y + credits.height + 5

    local finance, market = body.elements[1], body.elements[2]
    local function stretch(element, sx, sy)
        local entry = byElement[element]
        if (element.profile or ""):match("^iconProfile%d+$") then
            entry.x = (entry.x + entry.width/2)*sx - entry.width/2
            entry.y = (entry.y + entry.height/2)*sy - entry.height/2
        else
            entry.x, entry.width = entry.x*sx, entry.width*sx
            entry.y, entry.height = entry.y*sy, entry.height*sy
        end
        for _, child in ipairs(element.elements) do stretch(child, sx, sy) end
    end

    -- A separate row of controls leaves a full width for the four account metrics.
    local metrics = page.paySelectedBtn and page.paySelectedBtn.parent
    if metrics and metrics.parent == finance then
        local summary = byElement[metrics]
        local extra = 30
        for _, el in ipairs(finance.elements) do
            local e = byElement[el]
            if e.y < summary.y then
                if el == page.financeTableContainer then stretch(el, 1, (e.height-extra)/e.height)
                else e.y = e.y-extra end
            end
        end
        summary.y, summary.height = summary.y-extra, summary.height+extra
        local metricNames = {totalFinancedText=0, monthlyTotalText=1, totalInterestText=2, dealsCountText=3,
            usedplus_fmf_totalOwed=0, usedplus_fmf_monthlyLabel=1, usedplus_fmf_interestLabel=2, usedplus_fmf_dealsLabel=3}
        for _, el in ipairs(metrics.elements) do
            local e = byElement[el]
            local index = metricNames[el.id or ""] or metricNames[EnhancedDashboard.textKey(el)]
            if index then
                e.x, e.width = 9+index*summary.width/4, summary.width/4-12
                e.y, e.height = el.id and 32 or 52, el.id and 19 or 16
                e.fitSingleLine = true
            elseif el == page.paySelectedBtn or el == page.infoSelectedBtn or (el.id or ""):match("BtnBg$") or (el.id or ""):match("BtnText$") then
                e.y, e.height = 2, 27
            elseif el.typeName == "Bitmap" and not el.id then e.height = summary.height end
        end
    end
    local saleStops, searchStops = {4,112,186,228,285,325}, {4,132,212,276,342,422}
    local fields = {Item=1, Status=2, Price=2, Tier=3, Offers=4, Chance=4, Time=5}
    local actions = {Accept={328,46}, Decline={377,46}, Info={427,30}, Cancel={462,32}}
    local function cells(el, stops, isSale)
        local e = byElement[el]
        local suffix = (el.id or ""):match("^%a+Row%d+(%a+)$") or EnhancedDashboard.textKey(el):match("fmf_header(%a+)")
        if fields[suffix] then
            local col = fields[suffix]
            e.x, e.width, e.fitSingleLine = stops[col], stops[col+1]-stops[col]-3, true
        elseif suffix and suffix:find("Btn") then
            local name = suffix:match("^(%a-)Btn")
            local slot = actions[name]
            if slot then
                e.x, e.width = slot[1], slot[2]
                if el.typeName == "Text" then
                    e.y, e.height, e.fitSingleLine, e.centerInButton = 1, 22, true, true
                end
            end
        elseif suffix == "Hit" and not isSale then e.width = stops[6]-2 end
        for _, child in ipairs(el.elements) do cells(child, stops, isSale) end
    end
    if page.saleTableContainer then cells(page.saleTableContainer, saleStops, true) end
    if page.searchTableContainer then cells(page.searchTableContainer, searchStops, false) end
    local originalWidth = byElement[finance].width
    local total = columns.width
    local financeWidth, marketWidth = total*.319, total*.361
    stretch(finance, financeWidth / originalWidth, 1)
    stretch(market, marketWidth / byElement[market].width, 1)
    byElement[finance].x, byElement[market].x = 0, financeWidth+10
    local stats = body.elements[3]
    stretch(stats, (total-financeWidth-marketWidth-20)/byElement[stats].width, 1)
    byElement[stats].x = financeWidth+marketWidth+20
    local score, rating, adjustment = byElement[page.creditScoreValueText], byElement[page.creditRatingText], byElement[page.interestAdjustText]
    if score and rating and adjustment then
        score.y, score.width, score.height, score.fitSingleLine = 91, rating.x-score.x-8, 50, true
        rating.y, rating.height, adjustment.y, adjustment.height = 115, 25, 93, 20
    end
    for _, e in ipairs(layout.entries) do
        local el = e.element
        local parent = byElement[el.parent]
        local title = EnhancedDashboard.textKey(el):match("fmf_section%u") or el == page.statsSectionHeaderText
        if title and parent then
            e.width, e.y, e.height = parent.width-e.x-7, 0, parent.height
            e.fitSingleLine = true
            if el.setTextColor then el:setTextColor(.035,.047,.04,1) end
        elseif el == page.saleEmptyText or el == page.searchEmptyText or el == page.financeEmptyText then
            e.x, e.width, e.fitSingleLine = 8, parent.width-16, true
            e.height = math.min(parent.height-e.y, e.textHeights.defaultTextSize*1.65)
        elseif parent and (el.id or ""):match("Row%d+Item$") then
            e.y, e.height = 1, parent.height-2
            e.textBox, e.wrapRowName = true, true
        elseif parent and el.typeName == "Text" and not e.textBox then
            -- Many authored captions have only a position, hence inherit an entire
            -- panel's size. Bound even the short/empty strings before data arrives.
            local right = parent.width-4
            for _, other in ipairs(el.parent.elements) do
                local cell = byElement[other]
                if cell and other.typeName == "Text" and cell.x > e.x and math.abs(cell.y-e.y) < 1 then
                    right = math.min(right, cell.x-3)
                end
            end
            e.width = math.max(1, e.fitSingleLine and math.min(e.width, right-e.x) or right-e.x)
            if not e.fitSingleLine then
                e.height = math.max(1, math.min(e.height, e.textHeights.defaultTextSize*1.65, parent.height-e.y))
            elseif not e.centerInButton then
                e.height = math.min(e.height, parent.height-e.y)
            end
            e.fitSingleLine = true
        end
    end
end

-- Draw the navigation legend after the native bottom bar. Using its first visible
-- button as the endpoint keeps the two sets of commands from overlapping.
function EnhancedDashboard.hintBounds(screen)
    local buttons = screen.target.buttonsPanel
    if not buttons then return end
    local _, b, _, t = buttons:getBorders()
    local left, right = .013, .51
    for _, btn in ipairs(buttons.elements or {}) do
        if btn:getIsVisible() then local buttonLeft = btn:getBorders(); right = math.min(right, buttonLeft) end
    end
    if t <= b then return end
    return left,b,right-.01,t
end

function EnhancedDashboard.attachFooter(screen, scope)
    if screen.upeFooterPage == scope then return end
    if not screen.upeFooterPage then
        -- FS25 reuses these footer buttons on every menu tab. Use the source
        -- caption only while this frame owns the bar, then restore the profile.
        local menu = screen.target
        for _, button in ipairs(menu.menuButton or {}) do
            local drawButton = button.draw
            if drawButton then
                function button:draw(...)
                    local scope = screen.upeFooterPage
                    if not scope or menu.currentPage ~= scope.page then return drawButton(self,...) end
                    local align, vertical, indent = self.textAlignment, self.textVerticalAlignment, self.firstLineIndentation
                    local offset, shadow = self.getTextOffset, self.getText2Offset
                    EnhancedButtonText.center(self)
                    drawButton(self,...)
                    self.textAlignment, self.textVerticalAlignment, self.firstLineIndentation = align, vertical, indent
                    self.getTextOffset, self.getText2Offset = offset, shadow
                end
            end
            local native = button.setTextInternal
            function button:setTextInternal(value,...)
                local active = screen.upeFooterPage
                if not active or menu.currentPage ~= active.page then return native(self,value,...) end
                local upper = self.textUpperCase
                self.textUpperCase = false
                local changed = native(self,EnhancedStyle.caption(value),...)
                self.textUpperCase = upper
                return changed
            end
        end
        local draw = screen.draw
        function screen:draw(...)
            draw(self, ...)
            local s = self.upeFooterPage
            if g_gui.currentListener ~= self or self.target.currentPage ~= s.page or not s.prompts then return end
            local left,b,right,t = EnhancedDashboard.hintBounds(self)
            if left then EnhancedNavigation.drawHints(s, left,b,right,t) end
        end
    end
    screen.upeFooterPage = scope
    scope.page:setMenuButtonInfoDirty()
end
