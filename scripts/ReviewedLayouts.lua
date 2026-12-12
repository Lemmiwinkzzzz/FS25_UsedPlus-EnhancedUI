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

local function base(tree, w, h, title)
    local panel = assert(tree.items.dialogElement)
    panel.changes.size = pair(w, h)
    -- Use the neutral panel/foot surface drawn by the addon. FS25's bottom slice
    -- carries an accent under the buttons that would extend past the new footer.
    for _, name in ipairs({"fs25_dialogBgMiddle", "fs25_dialogBgTop", "fs25_dialogBgBottom"}) do
        panel.items[name].changes.visible = "false"
    end
    local content = place(panel, "fs25_dialogContentContainer", 0, 0, w, h)
    place(content, title, 16, 9, w - 32, 40, 28, "center")
    local bar = panel.items.fs25_dialogButtonBox
    bar.changes.anchors, bar.changes.pivot = "1 1 0 0", "1 0"
    bar.changes.position, bar.changes.size = "-12px 2px", pair(335, 42)
    local hint = add(content, "Text", {id = "upeNavigationHint", profile = "fs25_textDefault", text = ""})
    box(hint, 14, h - 41, w - 365, 38, 13)
    return content
end

local function loan(tree)
    local content = base(tree, 1020, 716, "tl_title")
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
    box(add(config, "Text", {profile = "tlMaxLabel", text = coll.items.tl_maxLoan.text}), 14, 110, 246, 32, 16)
    box(add(config, "Text", {profile = "tlMaxValue", id = "maxLoanText"}), 265, 110, 211, 32, 19, "right")
    local pay = section(content, "tlPaymentSection", 513, 475, 495, 152, "tl_sectionPayment")
    for i, item in ipairs({{"monthly","monthlyPaymentText"}, {"total","totalPaymentText"},
        {"yearly","yearlyPaymentText"}, {"interest","totalInterestText"}}) do
        local x, y = 14 + ((i-1)%2)*241, 46 + math.floor((i-1)/2)*46
        place(pay, "tl_"..item[1], x, y, 95, 33, 14)
        place(pay, item[2], x+93, y, 131, 33, 19, "right")
    end
    place(content, "infoText", 16, 631, 988, 34, 15, "center")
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

local layouts = {TakeLoanDialog=loan, CreditReportDialog=report, UnifiedPurchaseDialog=purchase}
local function writeTree(xml, n)
    for key, value in pairs(n.changes) do setXMLString(xml, n.path .. "#" .. key, value) end
    for _, child in ipairs(n.children) do writeTree(xml, child) end
end

function EnhancedLayouts.apply(xml, filename)
    local fn = layouts[filename:match("([^/]+)%.xml$")]
    if fn == nil then return end
    local tree = readTree(xml, "GUI")
    -- An unfamiliar upstream structure keeps its own layout intact.
    local ok, err = pcall(fn, tree)
    if ok then writeTree(xml, tree)
    else Logging.warning("[UsedPlus Enhanced UI] Using installed layout for %s: %s", filename, tostring(err)) end
end
