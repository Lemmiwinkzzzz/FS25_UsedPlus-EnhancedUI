EnhancedDashboard = {}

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
            local index = metricNames[el.id or ""] or metricNames[(el.locaKey or ""):gsub("^%$l10n_", "")]
            if index then
                e.x, e.width = 9+index*summary.width/4, summary.width/4-12
                e.y = el.id and 32 or 51
                e.height, e.fitSingleLine = 18, true
            elseif el.typeName == "Bitmap" and not el.id then e.height = summary.height end
        end
    end
    local saleStops, searchStops = {4,107,177,235,273,325}, {4,132,212,276,342,422}
    local fields = {Item=1, Status=2, Price=2, Tier=3, Offers=4, Chance=4, Time=5}
    local actions = {Accept={328,46}, Decline={377,46}, Info={427,30}, Cancel={462,32}}
    local function cells(el, stops, isSale)
        local e = byElement[el]
        local suffix = (el.id or ""):match("^%a+Row%d+(%a+)$") or (el.locaKey or ""):match("fmf_header(%a+)")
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
    for _, e in ipairs(layout.entries) do
        local el = e.element
        local title = (el.locaKey or ""):match("fmf_section%u")
        if title and el.parent and byElement[el.parent] then
            e.width = byElement[el.parent].width-e.x-7
            e.fitSingleLine = true
            if el.setTextColor then el:setTextColor(.035,.047,.04,1) end
        elseif el == page.saleEmptyText or el == page.searchEmptyText or el == page.financeEmptyText then
            e.x, e.width, e.fitSingleLine = 8, byElement[el.parent].width-16, true
        end
    end
end

-- Draw the navigation legend after the native bottom bar. Using its first visible
-- button as the endpoint keeps the two sets of commands from overlapping.
function EnhancedDashboard.attachFooter(screen, scope)
    if screen.upeFooterPage == scope then return end
    if not screen.upeFooterPage then
        local draw = screen.draw
        function screen:draw(...)
            draw(self, ...)
            local s = self.upeFooterPage
            if g_gui.currentListener ~= self or self.target.currentPage ~= s.page or not s.help then return end
            local buttons = self.target.buttonsPanel
            if not buttons then return end
            local _, b, _, t = buttons:getBorders()
            local left, right = .013, .51
            for _, btn in ipairs(buttons.elements or {}) do
                if btn:getIsVisible() then local buttonLeft = btn:getBorders(); right = math.min(right, buttonLeft) end
            end
            if t <= b or right-left < .12 then return end
            local height = math.min((t-b)*.44, .0155)
            setTextAlignment(RenderText.ALIGN_LEFT)
            setTextBold(false)
            local width = getTextWidth(height, s.help)
            if width > 0 then height = height*math.min(1,(right-left-.01)/width) end
            setTextColor(.88,.93,.86,1)
            renderText(left, (b+t-height)/2, height, s.help)
            setTextColor(1,1,1,1)
        end
    end
    screen.upeFooterPage = scope
end
