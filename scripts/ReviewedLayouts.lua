-- Position the dependency's own widgets before GIANTS loads them. The XML handle is
-- temporary. All original callbacks, translations, conditional sections and assets survive.
EnhancedLayouts = {}
local function pair(x, y)
    return string.format("%dpx %dpx", x, y)
end

local function readTree(xml, path)
    local node = {path = path, children = {}, items = {}, changes = {}}
    local counts = {}
    for i = 0, getXMLNumOfChildren(xml, path) - 1 do
        local tag = getXMLElementName(xml, string.format("%s.*(%d)", path, i))
        local index = counts[tag] or 0
        counts[tag] = index + 1
        if tag:lower() ~= "guiprofiles" then
            local child = readTree(xml, string.format("%s.%s(%d)", path, tag, index))
            child.tag = tag
            child.id = getXMLString(xml, child.path .. "#id")
            child.profile = getXMLString(xml, child.path .. "#profile")
            child.text = getXMLString(xml, child.path .. "#text")
            for _, key in pairs({child.id, child.profile, child.text and child.text:gsub("^%$l10n_usedplus_", "")}) do
                node.items[key] = child
            end
            table.insert(node.children, child)
        end
    end
    node.counts = counts
    return node
end

local function add(parent, tag, attrs)
    local i = parent.counts[tag] or 0
    parent.counts[tag] = i + 1
    local n = {path = string.format("%s.%s(%d)", parent.path, tag, i), tag = tag,
        children = {}, items = {}, counts = {}, changes = attrs}
    table.insert(parent.children, n)
    return n
end

local function box(n, x, y, w, h, font, align)
    local a = n.changes
    a.position, a.size = pair(x, -y), pair(w, h)
    a.pivot, a.anchors, a.absoluteSizeOffset = "0 1", "0 0 1 1", "0px 0px"
    if font then
        a.textSize, a.textMaxWidth = font .. "px", w .. "px"
        a.textAlignment, a.textVerticalAlignment = align or "left", "middle"
        a.textLayoutMode, a.textMinSize = "resize", math.floor(font * 0.76) .. "px"
    end
    return n
end

local function place(group, key, ...)
    return box(assert(group.items[key], "missing widget " .. key), ...)
end

local function section(parent, key, x, y, w, h, title)
    local n = place(parent, key, x, y, w, h)
    box(n.children[1], 0, 0, w, h)
    local withIcon = n.children[2].tag == "Bitmap"
    if withIcon then box(n.children[2], 12, 10, 20, 20) end
    place(n, title, withIcon and 40 or 12, 7, w - (withIcon and 52 or 24), 25, 16)
    return n
end

local function plainDialogPanel(tree, w, h)
    local panel = assert(tree.items.dialogElement)
    panel.changes.size = pair(w, h)
    panel.changes.profile, panel.changes.hasFrame = "emptyPanel", "false"
    panel.changes.anchors, panel.changes.pivot = "0.5 0.5 0.5 0.5", "0.5 0.5"
    panel.changes.position, panel.changes.absoluteSizeOffset = pair(0, 0), pair(0, 0)
    for _, name in ipairs({"fs25_dialogBgMiddle", "fs25_dialogBgTop", "fs25_dialogBgBottom"}) do
        panel.items[name].changes.visible = "false"
    end
    return panel
end

local function fitFooterButton(button, width)
    local a = button.changes
    a.size, a.absoluteSizeOffset, a.margin = pair(width,42), pair(0,0), "0px 0px 0px 0px"
    a.anchors, a.pivot = "0 0 0 0", "0 0"
    a.textMaxWidth = math.floor(width*0.64) .. "px"
end

local function base(tree, w, h, title)
    local panel = plainDialogPanel(tree, w, h)
    local content = place(panel, "fs25_dialogContentContainer", 0, 0, w, h)
    place(content, title, 16, 9, w - 32, 40, 28, "center")
    local bar = panel.items.fs25_dialogButtonBox
    bar.changes.anchors, bar.changes.pivot = "1 1 0 0", "1 0"
    bar.changes.position, bar.changes.size = "-12px 2px", pair(335, 42)
    local hint = add(content, "Text", {id = "upeNavigationHint", profile = "fs25_textDefault", text = ""})
    box(hint, 14, h - 41, w - 365, 38, 13)
    if title == "tl_title" or title == "up_title" or title == "cr_title" then
        local actionWidth = bar.counts.Button == 1 and 168 or 422
        box(hint, 14, h-42, w-actionWidth-40, 38, 13)
        box(bar, w-actionWidth-12, h-44, actionWidth, 42)
        bar.changes.profile, bar.changes.flowDirection = "emptyPanel", "horizontal"
        bar.changes.numFlows, bar.changes.alignmentX = "1", "right"
        bar.changes.alignmentY, bar.changes.elementSpacing = "middle", "4px"
        for _, child in ipairs(bar.children) do
            if child.tag == "Button" then
                fitFooterButton(child, child.profile == "buttonOK" and 250 or 168)
            else child.changes.visible = "false" end
        end
    end
    return content
end

local function loan(tree)
    local content = base(tree, 1020, 746, "tl_title")
    local credit = section(content, "tlCreditContainer", 12, 54, 996, 111, "tl_sectionCredit")
    place(credit, "tl_score", 18, 36, 100, 21, 14)
    place(credit, "creditScoreText", 18, 57, 125, 39, 29)
    place(credit, "tl_yourRate", 168, 36, 220, 21, 14)
    place(credit, "interestRateText", 168, 57, 220, 39, 29)
    for i, key in ipairs({"ratingExcellent", "ratingGood", "ratingFair", "ratingPoor", "ratingVeryPoor"}) do
        place(credit, key, i <= 3 and 469 or 727, 29 + ((i-1) % 3) * 24, 246, 23, 15)
    end
    local coll = section(content, "tlCollateralContainer", 12, 174, 996, 292, "tl_sectionCollateral")
    place(coll, "tl_collateralHelp", 12, 33, 966, 23, 14)
    local list = place(coll, "tlAssetListContainer", 12, 61, 972, 149)
    place(list, "tlAssetListBg", 0, 0, 972, 149)
    for i = 1, 5 do
        local prefix = "assetRow" .. i
        local row = place(list, prefix, 2, (i-1)*30, 968, 28)
        place(row, prefix.."Bg", 0, 0, 968, 28)
        place(row, prefix.."Check", 6, 0, 34, 28, 16, "center")
        place(row, prefix.."Name", 47, 0, 430, 28, 16)
        place(row, prefix.."Category", 485, 0, 274, 28, 15)
        place(row, prefix.."Value", 765, 0, 189, 28, 16, "right")
        place(list, "assetBtn"..i, 2, (i-1)*30, 968, 28)
    end
    for _, n in ipairs(coll.children) do
        if n.profile == "tlPaginationBox" then
            box(n, n.items.prevPageBtn and 14 or 878, 216, 104, 30)
            for _, child in ipairs(n.children) do
                box(child, 0, 0, 104, 30, child.tag == "Text" and 14 or nil, "center")
            end
        end
    end
    place(coll, "pageIndicatorText", 401, 216, 192, 30, 15, "center")
    place(coll, "tl_selected", 16, 251, 180, 33, 15)
    place(coll, "selectedCollateralText", 191, 251, 280, 33, 19, "right")
    place(coll, "tl_existingDebt", 520, 251, 180, 33, 15)
    place(coll, "existingDebtText", 700, 251, 275, 33, 19, "right")

    local config = section(content, "tlConfigSection", 12, 475, 492, 152, "tl_sectionConfig")
    place(config, "tl_amount", 14, 38, 228, 21, 15)
    place(config, "tl_term", 251, 38, 228, 21, 15)
    config.items.loanAmountSlider.changes.visible = "false"
    local field = add(config, "TextInput", {profile = "fs25_textInput", id = "upeLoanAmount",
        maxCharacters = "22", handleFocus = "true", enterWhenClickOutside = "true", applyProfanityFilter = "false"})
    box(field, 14, 64, 224, 37, 20)
    place(config, "termSlider", 251, 64, 226, 37)
    -- The upstream controller exposes maxLoanText by ID. Move that binding to the config panel.
    coll.items.maxLoanText.changes.id, coll.items.maxLoanText.changes.visible = "upeFormerMaximum", "false"
    coll.items.tl_maxLoan.changes.visible = "false"
    box(add(config, "Text", {profile = "tlMaxLabel", id = "upeMaxLoanLabel", text = coll.items.tl_maxLoan.text}), 14, 110, 246, 32, 16)
    box(add(config, "Text", {profile = "tlMaxValue", id = "maxLoanText"}), 265, 110, 211, 32, 19, "right")
    local pay = section(content, "tlPaymentSection", 513, 475, 495, 152, "tl_sectionPayment")
    for i, item in ipairs({{"monthly","monthlyPaymentText"}, {"total","totalPaymentText"},
        {"yearly","yearlyPaymentText"}, {"interest","totalInterestText"}}) do
        local x, y = 14 + ((i-1)%2)*241, 46 + math.floor((i-1)/2)*46
        place(pay, "tl_"..item[1], x, y, 95, 33, 14)
        place(pay, item[2], x+93, y, 131, 33, 19, "right")
    end
    place(content, "infoText", 16, 630, 988, 31, 15, "center")
    local notice = add(content, "GuiElement", {id="upeLoanNotice", profile="emptyPanel", visible="false"})
    box(notice, 12, 664, 996, 33)
    box(add(notice, "Bitmap", {profile="baseReference", imageColor="0.16 0.055 0.04 1"}), 0, 0, 996, 33)
    box(add(notice, "Text", {profile="fs25_textDefault", id="upeLoanReason",
        textColor="1 0.89 0.78 1"}), 12, 0, 972, 33, 16, "center")
end

local function purchase(tree)
    local content = base(tree, 1040, 708, "up_title")
    local vehicle = section(content, "upItemSection", 12, 54, 1016, 125, "up_sectionVehicle")
    local identity = place(vehicle, "upVehiclePreviewContainer", 165, 0, 830, 125)
    place(identity, "itemImage", 0, 3, 160, 119)
    place(identity, "itemNameText", 182, 12, 627, 33, 24)
    place(identity, "itemPriceText", 182, 45, 627, 27, 21)
    place(identity, "itemCategoryText", 182, 75, 627, 23, 16)
    place(identity, "usedBadgeText", 182, 99, 627, 22, 14)
    local mode = section(content, "upModeSection", 12, 187, 503, 191, "up_sectionMethod")
    local trade = section(content, "tradeInSection", 525, 187, 503, 191, "up_sectionTradeIn")
    for _, item in ipairs({{mode, "modeHelpText", "modeSelector"}, {trade, "tradeInHelpText", "tradeInVehicleSelector"}}) do
        local text = place(item[1], item[2], 14, 35, 475, 38, 15)
        text.changes.textMaxNumLines = "2"
        place(item[1], item[3], 14, 76, 475, 37)
    end
    local warning = place(mode, "creditWarningContainer", 14, 120, 475, 60)
    place(warning, "upCreditWarningBg", 0, 0, 475, 60)
    place(warning, "creditWarningText", 8, 3, 459, 54, 14, "center").changes.textMaxNumLines = "3"
    local detail = place(trade, "tradeInDetailsContainer", 10, 116, 483, 70)
    place(detail, "tradeInImage", 0, 0, 76, 69)
    for i, key in ipairs({"tradeInNameText","tradeInConditionText","tradeInCondition2Text","tradeInHoursText",
        "up_tradeInValue","tradeInValueText","tradeInPercentText","tradeInCreditText"}) do
        place(detail, key, i <= 4 and 80 or 295, ((i-1)%4)*17, i <= 4 and 209 or 185, 17, 12)
    end
    local cash = section(content, "cashSection", 12, 386, 1016, 264, "up_sectionCash")
    place(cash, "cashHelpText", 14, 36, 988, 35, 15)
    for i, p in ipairs({{"up_vehiclePrice","cashPriceText"},{"up_tradeInCredit","cashTradeInText"}}) do
        place(cash, p[1], 22, 95+(i-1)*57, 194, 43, 17)
        place(cash, p[2], 222, 95+(i-1)*57, 240, 43, 21, "right")
    end
    place(cash, "upDivider", 506, 90, 1, 132)
    place(cash, "up_totalDue", 546, 91, 420, 39, 19)
    place(cash, "cashTotalText", 546, 134, 420, 59, 34)
    for _, name in ipairs({"finance","lease"}) do
        local finance = name == "finance"
        local n = section(content, name.."Section", 12, 386, 1016, 264, finance and "up_sectionFinance" or "up_sectionLease")
        place(n, name.."HelpText", 14, 35, 988, 28, 15)
        local fields = finance and {{"up_loanTerm","financeTermSlider"},{"up_downPayment","financeDownSlider"},{"up_cashBack","financeCashBackSlider"}}
                               or {{"up_leaseTerm","leaseTermSlider"},{"up_downPayment","leaseDownSlider"}}
        local step = finance and 333 or 499
        for i, f in ipairs(fields) do
            local x = 14+(i-1)*step
            place(n, f[1], x, 68, step-16, 23, 15)
            place(n, f[2], x, 93, step-16, 34)
        end
        local rows = finance and {{"up_amountFinanced","financeAmountText"},{"up_interestRate","financeRateText"},
            {"up_monthlyPayment","financeMonthlyText"},{"up_totalInterest","financeTotalInterestText"}}
            or {{"up_monthlyPayment","leaseMonthlyText"},{"up_interestRate","leaseRateText"},
            {"up_totalLeaseCost","leaseTotalText"},{"up_buyoutAtEnd","leaseBuyoutText"}}
        for i, p in ipairs(rows) do
            local x = i <= 2 and 14 or 351
            local y = i%2 == 1 and 142 or 183
            place(n, p[1], x, y, 137, 33, 14)
            place(n, p[2], x+136, y, 183, 33, 16, "right")
        end
        if not finance then
            place(n, "up_securityDeposit", 14, 224, 137, 31, 14)
            place(n, "leaseDepositText", 150, 224, 183, 31, 15, "right")
        end
        place(n, "up_dueToday", 700, 144, 298, 27, 17)
        place(n, name.."DueTodayText", 700, 173, 298, 43, 30)
        place(n, name.."CreditText", 700, 219, 298, 28, 15)
    end
end

local function report(tree)
    local content = base(tree, 1040, 696, "cr_title")
    local body = place(content, "creditContentContainer", 0, 0, 1040, 642)
    place(body, "farmNameText", 18, 48, 612, 26, 19)
    place(body, "reportDateText", 630, 48, 392, 26, 16, "right")
    local score = section(body, "crScoreSection", 12, 82, 503, 148, "cr_sectionScore")
    place(score, "scoreValueText", 22, 45, 170, 87, 52, "center")
    place(score, "ratingText", 211, 41, 278, 34, 23)
    place(score, "scoreRangeText", 211, 78, 278, 24, 15)
    place(score, "interestImpactText", 211, 107, 278, 26, 16)
    local function rows(group, keys, step)
        for i, p in ipairs(keys) do
            local y = 39+(i-1)*step
            place(group, p[1], 14, y, 219, step, 15)
            place(group, p[2], 235, y, 253, step, 16, "right")
        end
    end
    local account = section(body, "crAccountSection", 525, 82, 503, 148, "cr_sectionAccount")
    rows(account,
        {{"cr_openAccounts","openAccountsText"},{"cr_closedAccounts","closedAccountsText"},
        {"cr_outstandingBalance","totalBalanceText"},{account.items.cr_netWorth and "cr_netWorth" or "Net Worth:","netWorthText"}}, 25)
    local trend = section(body, "crTrendSection", 12, 238, 503, 99, "cr_sectionTrend")
    place(trend, "trendIcon", 14, 45, 36, 36)
    place(trend, "scoreTrendText", 63, 43, 425, 39, 19)
    local active = section(body, "crActiveSection", 525, 238, 503, 99, "cr_sectionActive")
    for i=1,3 do place(active, "accountLine"..i.."Text", 14, 35+(i-1)*20, 475, 20, 14) end
    rows(section(body, "crFactorsSection", 12, 345, 503, 168, "cr_sectionFactors"),
        {{"cr_factorPayment","factorPaymentText"},{"cr_factorUtilization","factorUtilizationText"},
        {"cr_factorAge","factorAgeText"},{"cr_factorMix","factorMixText"},{"cr_factorInquiries","factorInquiriesText"}}, 24)
    rows(section(body, "crPaymentSection", 525, 345, 503, 168, "cr_sectionPayment"),
        {{"cr_onTimePayments","onTimePaymentsText"},{"cr_missedPayments","missedPaymentsText"},
        {"cr_currentStreak","currentStreakText"},{"cr_longestStreak","longestStreakText"}}, 28)
    local tips = section(body, "crTipsSection", 12, 521, 503, 121, "cr_sectionTips")
    for i=1,3 do place(tips, "tipText"..i, 14, 37+(i-1)*26, 475, 26, 14) end
    local history = section(body, "crHistogramSection", 525, 521, 503, 121, "cr_section12Month")
    place(history, "histogramText", 14, 43, 475, 37, 18, "center")
    place(history, "histogramLegendText", 14, 81, 475, 25, 14, "center")
end

-- FS25 localizes Text elements during load and clears locaKey on setText.
-- The native name is retained when the menu clones the frame.
local function nameDashboardLabels(node, xml)
    for _, child in ipairs(node.children) do
        local key = child.tag == "Text" and child.text and child.text:match("^%$l10n_(usedplus_fmf_.+)$")
        if key and not getXMLString(xml, child.path .. "#name") then child.changes.name = key end
        nameDashboardLabels(child, xml)
    end
end

local function maintenance(tree)
    local panel = plainDialogPanel(tree, 720, 650)
    local content = assert(panel.items.fs25_dialogContentContainer)
    local bar = assert(panel.items.fs25_dialogButtonBox)
    local close = assert(bar.items.closeButton)
    box(content, 0, 0, 720, 602)
    box(bar, 535, 604, 169, 42)
    bar.changes.alignmentX, bar.changes.alignmentY = "right", "middle"
    bar.changes.flowDirection, bar.changes.elementSpacing = "horizontal", "0px"
    close.changes.anchors, close.changes.pivot = "0 0 0 0", "0 0"
    close.changes.size, close.changes.margin, close.changes.absoluteSizeOffset = pair(169, 42), "0px 0px 0px 0px", pair(0,0)
    close.changes.clipping, close.changes.textMaxWidth = "true", "95px"
    close.changes.inputAction = "MENU_BACK"
    box(add(content, "Text", {id="upeNavigationHint", profile="fs25_textDefault", text=""}), 14, 605, 501, 39, 13)
    panel.changes.name = "upeMaintenancePanel"
end

local function usedOffer(tree)
    local content = base(tree, 1000, 561, "titleText")
    local vehicle = section(content, "uvpSectionContainer", 12, 52, 976, 163, "uvp_sectionVehicle")
    local details = assert(vehicle.children[3])
    box(details, 12, 34, 952, 123)
    place(details, "vehicleImage", 50, 0, 122, 122)
    place(details, "vehicleNameText", 251, 4, 682, 37, 23)
    place(details, "uvp_askingPrice", 251, 48, 142, 29, 16)
    place(details, "priceText", 405, 46, 528, 33, 21)
    box(assert(details.items.uvp_available or details.items.Available), 251, 86, 142, 25, 16)
    place(details, "expirationText", 405, 86, 528, 25, 16)

    local condition = section(content, "uvpSectionContainerTall", 12, 224, 976, 104, "uvp_sectionCondition")
    for i, key in ipairs({"age","hours","damage","wear"}) do
        local x, y = i <= 2 and 14 or 494, 35 + ((i-1)%2)*31
        place(condition, "uvp_" .. key, x, y, 117, 29, 16)
        place(condition, key .. "Text", x+122, y, 337, 29, 17)
    end

    local warning = place(content, "warningBg", 12, 337, 976, 154)
    box(warning.children[1], 0, 0, 976, 154)
    place(warning, "warningIcon", 14, 9, 27, 30, 21, "center")
    place(warning, "warningText", 51, 9, 906, 32, 19)
    place(warning, "inspectPrompt", 15, 47, 942, 23, 15)
    for i, tier in ipairs({"Quick","Standard","Comprehensive"}) do
        local x = 14 + (i-1)*320
        for _, part in ipairs({"Bg","Button","Text"}) do
            local n = place(warning, "tier"..tier..part, x, 80, 308, 52, part == "Text" and 16 or nil, "center")
            if part == "Button" then n.changes.handleFocus = "true"
            elseif part == "Text" then n.changes.textMaxWidth = "292px" end
        end
    end
    for _, pairName in ipairs({{"progressSection","progressText"},{"inspectedSection","inspectedText"}}) do
        local state = place(content, pairName[1], 12, 337, 976, 154)
        box(state.children[1], 0, 0, 976, 154)
        box(state.children[2], 17, 45, 69, 62, 23, "center")
        place(state, pairName[2], 102, 30, 850, 91, 18)
    end

    local bar = tree.items.dialogElement.items.fs25_dialogButtonBox
    box(bar, 446, 516, 542, 40)
    bar.changes.profile, bar.changes.hasFrame = "emptyPanel", "false"
    bar.changes.numFlows = "1"
    bar.changes.flowDirection, bar.changes.elementSpacing = "horizontal", "6px"
    bar.changes.alignmentX, bar.changes.alignmentY = "right", "middle"
    for _, n in ipairs(bar.children) do
        if n.tag == "Button" then
            local buy, inspect = n.id == "buyAsIsButton", n.id == "inspectButton"
            local w = buy and 205 or inspect and 180 or 134
            n.changes.anchors, n.changes.pivot = "0 0 0 0", "0 0"
            n.changes.size, n.changes.margin = pair(w,40), "0px 0px 0px 0px"
            n.changes.absoluteSizeOffset = pair(0,0)
            n.changes.inputAction = buy and "MENU_CANCEL" or inspect and "MENU_ACTIVATE" or "MENU_BACK"
        else n.changes.visible = "false" end
    end
    box(content.children[#content.children], 14, 514, 425, 43, 13)
end

local function fluidTank(tree)
    local content = base(tree, 816, 372, "dialogTitleElement")
    local status = section(content, "tankSection", 12, 54, 792, 92, "tankSectionHeader")
    place(status, "levelLabel", 16, 35, 367, 22, 15)
    place(status, "tankLevelText", 16, 56, 367, 30, 21)
    place(status, "contentsLabel", 408, 35, 368, 22, 15)
    place(status, "tankContentsText", 408, 56, 368, 30, 21)

    local order = section(content, "purchaseSection", 12, 154, 792, 157, "purchaseSectionHeader")
    place(order, "fluidTypeLabel", 16, 38, 368, 23, 15)
    place(order, "fluidTypeOption", 16, 64, 368, 39).changes.handleFocus = "true"
    place(order, "amountLabel", 408, 38, 368, 23, 15)
    place(order, "amountOption", 408, 64, 368, 39).changes.handleFocus = "true"
    place(order, "costLabel", 16, 114, 178, 34, 16)
    place(order, "costText", 204, 114, 572, 34, 21, "right")

    box(content.children[#content.children], 16, 321, 434, 47, 13).changes.textWrap = "true"
    local bar = tree.items.dialogElement.items.fs25_dialogButtonBox
    box(bar, 456, 324, 348, 42)
    bar.changes.profile, bar.changes.hasFrame = "emptyPanel", "false"
    bar.changes.numFlows, bar.changes.flowDirection = "1", "horizontal"
    bar.changes.alignmentX, bar.changes.alignmentY, bar.changes.elementSpacing = "right", "middle", "8px"
    bar.items.buttonSeparator.changes.visible = "false"
    local function action(n, width, binding)
        n.changes.anchors, n.changes.pivot = "0 0 0 0", "0 0"
        n.changes.size, n.changes.margin, n.changes.absoluteSizeOffset = pair(width, 42), "0px 0px 0px 0px", pair(0, 0)
        n.changes.inputAction = binding
    end
    action(bar.items.purchaseButton, 202, "MENU_CANCEL")
    action(bar.items.cancelButton, 136, "MENU_BACK")
end

-- Keep the original body dimensions (many children use bottom/center anchors).
-- Give navigation and native action buttons their own rows inside the window.
local function standardFooter(tree, xml)
    local panel = tree.items.dialogElement
    local w, h = getXMLString(xml, panel.path.."#size"):match("^(%d+)px%s+(%d+)px$")
    w, h = tonumber(w), tonumber(h)
    plainDialogPanel(tree, w, h+76)
    place(panel, "fs25_dialogContentContainer", 0, 0, w, h)
    local hint = add(panel, "Text", {id="upeNavigationHint", profile="fs25_textDefault", text=""})
    box(hint, 12, h+1, w-24, 27, 13)
    local bar = place(panel, "fs25_dialogButtonBox", 12, h+30, w-24, 42)
    bar.changes.profile, bar.changes.hasFrame = "emptyPanel", "false"
    bar.changes.flowDirection, bar.changes.numFlows = "horizontal", "1"
    bar.changes.alignmentX, bar.changes.alignmentY, bar.changes.elementSpacing = "right", "middle", "4px"
    local width = math.min(220, math.floor((w-24-4*(#bar.children-1))/bar.counts.Button))
    for _, child in ipairs(bar.children) do
        local a = child.changes
        if child.tag == "Button" then
            fitFooterButton(child, width)
        else
            a.size, a.absoluteSizeOffset, a.margin = pair(0,0), pair(0,0), "0px 0px 0px 0px"
            a.visible = "false"
        end
    end
    panel.changes.name = "upeStandardFooter"
end

local bindings = {buttonOK="MENU_CANCEL", buttonActivate="MENU_ACTIVATE", buttonCancel="MENU_ACTIVATE",
    buttonBack="MENU_BACK", soKeepWaitingBtn="MENU_BACK", vpfButtonOK="MENU_CANCEL",
    vpfButtonBack="MENU_BACK", vpfButtonActivate="MENU_ACTIVATE"}
local function bindActions(panel, name)
    local bar = assert(panel.items.fs25_dialogButtonBox)
    bar.changes.name = "upeFooterActions"
    local used, sizes = {}, {}
    for _, child in ipairs(bar.children) do
        if child.tag == "Button" then
            -- FS25 loads the text before ButtonElement reads fitToContent.
            -- A resize here can re-enter setTextInternal via setSize and
            -- updateAbsolutePosition. Fit captions only when the dialog opens.
            local a = child.changes
            a.textLayoutMode, a.textMaxNumLines = "overflow", "1"
            a.fitToContent, a.textAutoWidth, a.textAutoHeight = "false", "false", "false"
            local w, h = a.size:match("^(%d+)px (%d+)px$")
            sizes[child.id] = {width=assert(tonumber(w)), height=assert(tonumber(h))}
            local action = bindings[child.profile]
            if bar.counts.Button == 1 and child.profile == "buttonOK" then
                action = "MENU_BACK" -- informational acknowledgement closes its window
            elseif name == "PaymentHistoryDialog" and child.id ~= "closeButton" then
                action = child.id == "prevButton" and "MENU_PAGE_PREV" or "MENU_PAGE_NEXT"
            elseif name == "LeaseEndDialog" and child.id == "returnButton" then
                action = "MENU_ACTIVATE"
            end
            assert(action and not used[action], "unknown or duplicate footer action for "..tostring(child.id))
            child.changes.inputAction, child.changes.hideKeyboardGlyph = action, "false"
            used[action] = true
        end
    end
    if name == "VehiclePortfolioDialog" then
        local nav = panel.items.fs25_dialogContentContainer.items.vpfNavBar
        nav.items.prevButton.changes.inputAction = "MENU_PAGE_PREV"
        nav.items.nextButton.changes.inputAction = "MENU_PAGE_NEXT"
    end
    return sizes
end

local layouts = {TakeLoanDialog=loan, CreditReportDialog=report, UnifiedPurchaseDialog=purchase, UsedVehiclePreviewDialog=usedOffer, FluidPurchaseDialog=fluidTank,
    FinanceManagerFrame=nameDashboardLabels, FinanceManagerFrameWide=nameDashboardLabels, MaintenanceReportDialog=maintenance}
local function writeTree(xml, n)
    for key, value in pairs(n.changes) do setXMLString(xml, n.path .. "#" .. key, value) end
    for _, child in ipairs(n.children) do writeTree(xml, child) end
end

function EnhancedLayouts.apply(xml, filename)
    local name = filename:match("([^/]+)%.xml$")
    local fn = layouts[name]
    local tree = readTree(xml, "GUI")
    -- An unfamiliar upstream structure keeps its own layout intact.
    local panel = tree.items.dialogElement
    if not fn and not panel then return end
    local ok, result = pcall(function()
        (fn or standardFooter)(tree, xml)
        if panel then return bindActions(panel, name) end
    end)
    if ok then
        writeTree(xml, tree)
        return result
    end
    Logging.warning("[UsedPlus Enhanced UI] Using installed layout for %s: %s", filename, tostring(result))
end
