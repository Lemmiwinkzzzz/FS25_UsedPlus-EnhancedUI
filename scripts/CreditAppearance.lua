-- Match UsedPlus's five displayed rating bands. Only the appearance of score
-- widgets uses this table. Eligibility, interest and repayment stay with UsedPlus.
EnhancedCredit = {}
local unpack = unpack or table.unpack
local tiers = {
    {750, "Excellent", {0.4, 1, 0.7, 1}},
    {700, "Good",      {0.7, 1, 0.7, 1}},
    {650, "Fair",      {1, 0.85, 0.3, 1}},
    {600, "Poor",      {1, 0.58, 0.3, 1}},
    {300, "VeryPoor",  {1, 0.3, 0.3, 1}}
}

local function tierFor(score)
    if score and score <= 850 then
        for _, tier in ipairs(tiers) do
            if score >= tier[1] then return tier end
        end
    end
end

local function bindScore(value, rating)
    if not value or value.upeScorePainted or not value.getTextColor then return end
    value.upeScorePainted = true
    local lastText, tier
    local function paint(widget)
        local native = widget.getTextColor
        function widget:getTextColor()
            local text = value.sourceText or value:getText()
            if text ~= lastText then
                lastText = text
                tier = tierFor(tonumber(tostring(text):match("^%s*(%d+)") or ""))
            end
            if tier and not self.disabled then return tier[3] end
            return native(self)
        end
    end
    paint(value)
    if rating and rating.getTextColor then paint(rating) end
end

local fields = {
    {"creditScoreValueText", "creditRatingText"}, {"creditScoreText", "creditRatingText"},
    {"scoreValueText", "ratingText"}, {"creditScoreValue", "creditScoreRating"},
    {"financeCreditText"}, {"leaseCreditText"}, {"prevScoreText"}, {"newScoreText"}
}

function EnhancedCredit.attach(root, owner)
    for _, ids in ipairs(fields) do
        local value = root:getDescendantById(ids[1])
        if value then bindScore(value, ids[2] and root:getDescendantById(ids[2])) end
    end
    if root:getDescendantById("tierExcellentBg") then
        for _, tier in ipairs(tiers) do
            local label = root:getDescendantById("tier" .. tier[2] .. "Text")
            if label then label:setTextColor(unpack(tier[3])) end
        end
    end
    if not owner.highlightCreditTier or owner.upeTierPainted then return end
    owner.upeTierPainted = true
    local highlight = owner.highlightCreditTier
    function owner:highlightCreditTier(score, ...)
        highlight(self, score, ...)
        local tier = tierFor(tonumber(score or self.creditScore))
        if tier then
            local marker = self["tier" .. tier[2] .. "Bg"]
            if marker then marker:setImageColor(nil, unpack(tier[3])) end
            local rateRow = self["rating" .. tier[2]]
            if rateRow then rateRow:setTextColor(unpack(tier[3])) end
        end
    end
end
