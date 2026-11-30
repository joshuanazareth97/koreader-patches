-- The Reading Room | KOReader user patch
-- Targets Customisable Sleep Screen 2.5.0 and Reading Insights 9.3.1.
-- Select Customisable Sleep Screen as the active sleep screen. Set the yearly
-- goal in Reading Insights. Rename or remove this file to restore stock CSS.

local userpatch = require("userpatch")
local logger = require("logger")
local Device = require("device")
local Screen = Device.screen
local Network = require("ui/network/manager")
local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local Font = require("ui/font")
local FontList = require("fontlist")
local Text = require("ui/widget/textwidget")
local TextBox = require("ui/widget/textboxwidget")
local Image = require("ui/widget/imagewidget")
local Container = require("ui/widget/container/widgetcontainer")

local BLACK, WHITE = Blitbuffer.COLOR_BLACK, Blitbuffer.COLOR_WHITE
local SERIF = "NotoSerif-Regular.ttf"
local ITALIC = "NotoSerif-Italic.ttf"
local SUPPORTING_SCALE = 0.8

local function findBaskerville()
    local regular, italic, baskervvilleRegular, baskervvilleItalic
    for _, path in ipairs(FontList:getFontList()) do
        local filename = (path:match("[^/]+$") or path):lower()
        local stem = filename:match("^(.*)%.ttf$") or filename:match("^(.*)%.otf$")
        if stem then
            stem = stem:gsub("%[.*%]$", ""):gsub("[%s_-]", "")
            if stem == "baskerville" or stem == "baskervilleregular" then
                regular = regular or path
            elseif stem == "baskervilleitalic" then
                italic = italic or path
            elseif stem == "baskervville" or stem == "baskervvilleregular" then
                baskervvilleRegular = baskervvilleRegular or path
            elseif stem == "baskervvilleitalic" then
                baskervvilleItalic = baskervvilleItalic or path
            end
        end
    end
    return regular or baskervvilleRegular, italic or baskervvilleItalic
end
local insights, goalSettings
local installed = setmetatable({}, { __mode = "k" })

local function upvalue(fn, name)
    if type(fn) == "function" then
        return userpatch.getUpValue(fn, name)
    end
end

userpatch.registerPatchPluginFunc("readinginsights", function(plugin)
    local view = upvalue(plugin.onShowReadingInsightsPopup, "Insights")
    local popup = view and view.Popup
    local sleep = upvalue(plugin._menuDeps, "SleepScreen")
    insights = sleep and upvalue(sleep.show, "InsightsData")
    goalSettings = upvalue(plugin._menuDeps, "ViewSettings")
        or (popup and upvalue(popup.editReadingGoal, "VS"))
    if not insights or not goalSettings then
        logger.warn("[Reading Room] Reading Insights internals changed")
    end
end)

local function try(fn, ...)
    if type(fn) ~= "function" then return end
    local ok, value = pcall(fn, ...)
    if ok then return value end
    logger.warn("[Reading Room]", value)
end

local function formatDuration(seconds, compact)
    if type(seconds) ~= "number" then return "—" end
    local minutes = math.floor(math.max(0, seconds) / 60)
    local hours = math.floor(minutes / 60)
    if compact then
        if hours == 0 then return minutes .. "m" end
        if minutes % 60 == 0 then return hours .. "h" end
        return string.format("%dh%02dm", hours, minutes % 60)
    end
    if hours == 0 then return minutes .. " min" end
    if minutes % 60 == 0 then return hours .. " h" end
    return string.format("%d h %02d m", hours, minutes % 60)
end

local function readStats(now)
    if not insights then return end
    local date = os.date("%Y-%m-%d", now)
    local year = tonumber(os.date("%Y", now))
    local month = tonumber(os.date("%m", now))
    local days = try(insights.getDailyStatsInRange, date, date)
    local months = try(insights.getMonthlyReadingHours, year)
    local count = try(insights.getFinishedBookCountForYear, year)
    local goal = goalSettings and try(goalSettings.readReadingGoal, year)
    return days and (days[date] and days[date].seconds or 0),
        months and months[month] and months[month].seconds, count, goal
end

local function passage(book, bookdata)
    local getter = bookdata.getRandomHighlight
    local fromBook = upvalue(getter, "collectHighlightsFromBook")
    local fromLibrary = upvalue(getter, "collectAllBooksHighlights")
    local highlights = book.cover_path and try(fromBook, book.cover_path, false)
    local credit = book.authors or book.title
    if not highlights or #highlights == 0 then
        highlights = try(fromLibrary)
        credit = nil
    end
    if highlights and #highlights > 0 then
        local pick = highlights[math.random(#highlights)]
        local words = bookdata.truncateText(pick.text:gsub("%s+", " "), 165)
        return bookdata.addQuotationMarks(words), pick.book_authors or pick.book_title or credit or "Reading history"
    end
    return "“I am no bird; and no net ensnares me.”", "Charlotte Brontë"
end

local function bookTime(ui, book)
    if not book.avg_time or book.avg_time <= 0 or not book.page then return "—" end
    local live = ui and ui.document
        and try(ui.document.getTotalPagesLeft, ui.document, book.page)
    local left = live or (book.doc_pages and (book.doc_pages - book.page))
    if not left then return "—" end
    return formatDuration(left * book.avg_time)
end

-- Paint a white page, then the placed widgets and solid black rules/icons.
local Page = Container:extend {}
function Page:getSize()
    return self.dimen
end

function Page:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, WHITE)
    for _, rect in ipairs(self.rules) do
        bb:paintRect(x + rect[1], y + rect[2], rect[3], rect[4], BLACK)
    end
    for i, widget in ipairs(self) do
        local pos = self.positions[i]
        widget:paintTo(bb, x + pos[1], y + pos[2])
    end
end

local function pixel(n)
    return math.floor(n + 0.5)
end

function Page:size(ratio)
    return math.max(1, pixel(ratio * self.shortSide))
end

function Page:supportingSize(ratio)
    return self:size(ratio * SUPPORTING_SCALE)
end

function Page:face(pixels, isItalic)
    -- Font:getFace scales its input to the screen, so convert back from pixels.
    local fontSize = math.max(1, (pixels - 0.5) / self.fontScale)
    local preferred = isItalic and self.italic or not isItalic and self.regular
    return (preferred and Font:getFace(preferred, fontSize))
        or Font:getFace(isItalic and ITALIC or SERIF, fontSize)
end

function Page:text(value, pixels, maxWidth)
    return Text:new { text = value, face = self:face(pixels),
        fgcolor = BLACK, max_width = maxWidth }
end

function Page:place(widget, x, y)
    self[#self + 1] = widget
    self.positions[#self] = { pixel(x), pixel(y) }
end

function Page:center(widget, x, y)
    self:place(widget, x - widget:getSize().w / 2, y)
end

function Page:rule(x, y, width, height)
    width, height = pixel(width), pixel(height)
    if width > 0 and height > 0 then
        self.rules[#self.rules + 1] = { pixel(x), pixel(y), width, height }
    end
end

local function drawHeader(page, now)
    local w, h = page.dimen.w, page.dimen.h
    local network = try(Network.isWifiOn, Network)
    local connected = network and try(Network.isConnected, Network)
    local power = Device:getPowerDevice()
    local battery = power and try(power.getCapacity, power)
    local clock = page:text(os.date("%H:%M", now), page:size(0.167))
    local top = pixel(h * 0.095)
    page:center(clock, w / 2, top)
    local date = page:text("— " .. os.date("%a, %d %b", now) .. " —", page:supportingSize(0.029))
    page:center(date, w / 2, top + clock:getSize().h + page:supportingSize(0.022) - page:size(0.023))

    local statusScale = 2
    local charge = Text:new { text = type(battery) == "number" and string.format("%d%%", battery) or "—",
        face = page:face(16 * statusScale), fgcolor = BLACK }
    local chargeSize = charge:getSize()
    local statusY = pixel(h * 0.061)
    local iconY = statusY + (chargeSize.h - 16 * statusScale) / 2
    local statusX = (w - 54 * statusScale - chargeSize.w) / 2
    local function statusRule(x, y, width, height)
        page:rule(statusX + x * statusScale, iconY + y * statusScale,
            width * statusScale, height * statusScale)
    end
    -- Stepped two-pixel arcs, with a slash when the radio is off.
    statusRule(4, 2, 8, 2)
    statusRule(2, 3, 3, 2)
    statusRule(11, 3, 3, 2)
    statusRule(0, 5, 3, 2)
    statusRule(13, 5, 3, 2)
    if connected then
        statusRule(5, 7, 6, 2)
        statusRule(3, 9, 3, 2)
        statusRule(10, 9, 3, 2)
    end
    statusRule(7, 12, 2, 2)
    if not network then
        for offset = 0, 14 do statusRule(offset, offset, 2, 2) end
    end
    statusRule(24, 6, 3, 3)
    statusRule(39, 0, 4, 2)
    statusRule(36, 2, 10, 2)
    statusRule(36, 4, 2, 10)
    statusRule(44, 4, 2, 10)
    statusRule(36, 14, 10, 2)
    if type(battery) == "number" then
        local fill = pixel(8 * math.min(100, math.max(0, battery)) / 100)
        statusRule(39, 13 - fill, 4, fill)
    end
    page:place(charge, statusX + 54 * statusScale, statusY)
end

local function drawBook(page, ui, book, bookdata, fetchCover, isCoverExcluded)
    local h = page.dimen.h
    local middleTop = pixel(h * 0.35)
    local middleBottom = pixel(h * 0.81) - page:supportingSize(0.055)
    local middleHeight = middleBottom - middleTop
    local coverWidth = page:size(0.384)
    local gap = page:supportingSize(0.05)
    local quote, credit = passage(book, bookdata)
    local cover
    if fetchCover and isCoverExcluded and not isCoverExcluded(ui, book) then
        cover = try(fetchCover, ui, book, ui and ui.document)
    end
    local quoteX = page.margin
    if cover then
        local scale = math.min(coverWidth / cover:getWidth(), middleHeight / cover:getHeight())
        local cw, ch = pixel(cover:getWidth() * scale), pixel(cover:getHeight() * scale)
        local cy = middleTop + (middleHeight - ch) / 2
        local cx = page.margin + (coverWidth - cw) / 2
        local stroke = page:supportingSize(0.0025)
        page:rule(cx - stroke, cy - stroke, cw + 2 * stroke, ch + 2 * stroke)
        page:place(Image:new { image = cover, image_disposable = false, width = cw, height = ch }, cx, cy)
        quoteX = page.margin + coverWidth + gap
    end
    local quoteWidth = page.dimen.w - page.margin - quoteX
    local attribution = page:text(credit, 18, quoteWidth)
    local attributionGap = page:supportingSize(0.013)
    local attributionHeight = attribution:getSize().h + attributionGap
    local excerpt = TextBox:new { text = quote, face = page:face(30, true),
        width = quoteWidth, fgcolor = BLACK, alignment = "left" }
    local excerptHeight = excerpt:getSize().h
    local quoteY = middleTop + math.max(0, (middleHeight - excerptHeight - attributionHeight) / 2 - page:size(0.018))
    page:place(excerpt, quoteX, quoteY)
    page:place(attribution, quoteX, quoteY + excerptHeight + attributionGap)
end

local function drawFooter(page, now, ui, book)
    local h = page.dimen.h
    local dot = math.max(3, page:size(0.0045))
    local today, month, finished, target = readStats(now)
    local margin = page.margin
    local content = page.dimen.w - margin * 2
    local col = content / 3
    local footer = pixel(h * 0.84)
    local stroke = math.max(2, page:size(0.0028))
    local ruleHeight = page:supportingSize(0.0025)
    page:rule(margin, footer, content, ruleHeight)
    local footerFont = page:supportingSize(0.042)
    local todayLabel = page:text(formatDuration(today, true), footerFont, col - dot * 9)
    local monthLabel = page:text(formatDuration(month, true), footerFont, col - dot * 9)
    local rowHeight = math.max(todayLabel:getSize().h, dot * 7)
    local step = rowHeight + page:supportingSize(0.016)
    local footerHeight = rowHeight + step
    local ruleBottom = footer + ruleHeight
    local firstRow = ruleBottom + pixel((h - ruleBottom - footerHeight) / 2)
    local baseline = firstRow + (rowHeight - todayLabel:getSize().h) / 2 + todayLabel:getBaseline()
    local activityWidth = dot * 9 + math.max(todayLabel:getSize().w, monthLabel:getSize().w)
    local activityX = margin + col * 1.5 - activityWidth / 2
    local function activity(item, textBaseline, pattern)
        local y = textBaseline - item:getBaseline()
        local iconY = y + (item:getSize().h - dot * 7) / 2
        for iy, line in ipairs(pattern) do
            for ix = 1, #line do
                if line:sub(ix, ix) == "#" then
                    page:rule(activityX + (ix - 1) * dot, iconY + (iy - 1) * dot, dot, dot)
                end
            end
        end
        page:place(item, activityX + dot * 9, y)
    end
    activity(todayLabel, baseline, { "#######", ".#...#.", "..#.#..", "...#...",
        "..###..", ".#...#.", "#######" })
    activity(monthLabel, baseline + step, { ".#...#.", "#######", "#.....#", "#######",
        "#.#.#.#", "#.....#", "#######" })

    local barWidth = pixel(col * 0.72 * SUPPORTING_SCALE)
    local barHeight = page:size(0.014)
    local barY = firstRow + step + (rowHeight - barHeight) / 2
    local function trackedStat(value, x, fraction)
        local item = page:text(value, footerFont, col)
        page:center(item, x, baseline - item:getBaseline())
        if fraction == nil then return end
        local barX = x - barWidth / 2
        page:rule(barX, barY, barWidth, stroke)
        page:rule(barX, barY + barHeight - stroke, barWidth, stroke)
        page:rule(barX, barY, stroke, barHeight)
        page:rule(barX + barWidth - stroke, barY, stroke, barHeight)
        local fill = (barWidth - 2 * stroke) * math.min(1, math.max(0, fraction))
        page:rule(barX + stroke, barY + stroke, fill, barHeight - 2 * stroke)
    end
    local bookProgress = book.page and book.doc_pages and book.doc_pages > 0 and book.page / book.doc_pages
    trackedStat(bookTime(ui, book), margin + col / 2, bookProgress or nil)
    local goalText, goalProgress = "Goal unavailable", nil
    if target and target <= 0 then
        goalText = "No goal set"
    elseif target and finished then
        goalText = string.format("%d / %d books", finished, target)
        goalProgress = finished / target
    end
    trackedStat(goalText, margin + col * 2.5, goalProgress)
end

local function layout(ui, book, bookdata, fetchCover, isCoverExcluded)
    local w, h = Screen:getWidth(), Screen:getHeight()
    local regular, italic = findBaskerville()
    local page = Page:new {
        dimen = Geom:new { w = w, h = h },
        shortSide = math.min(w, h),
        regular = regular,
        italic = italic,
        fontScale = Screen:scaleBySize(600) / 600,
        positions = {},
        rules = {},
    }
    page.margin = page:supportingSize(0.075)

    local now = os.time()
    drawHeader(page, now)
    drawBook(page, ui, book, bookdata, fetchCover, isCoverExcluded)
    drawFooter(page, now, ui, book)
    return page
end

userpatch.registerPatchPluginFunc("customisablesleepscreen", function(plugin)
    local getInfobox = upvalue(plugin._installScreensaverHook, "getInfobox")
    local infobox = try(getInfobox)
    if not infobox or installed[infobox] then return end
    local stock = infobox.buildInfoBox
    local bookdata = package.loaded.css_infobox_bookdata
    local sections = package.loaded.css_infobox_sections
    local background = package.loaded.css_infobox_background
    if not bookdata or not sections or not background then
        logger.warn("[Reading Room] Customisable Sleep Screen internals changed")
        return
    end
    local fetchCover = upvalue(sections.buildBookSection, "fetchCoverBB")
    infobox.buildInfoBox = function(ui, state, book)
        if book then
            local widget = try(layout, ui, book, bookdata, fetchCover, background.isCoverExcluded)
            if widget then return widget end
        end
        return stock(ui, state, book)
    end
    installed[infobox] = true
end)
