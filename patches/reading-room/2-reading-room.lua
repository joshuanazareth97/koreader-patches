-- The Reading Room | KOReader user patch
-- Targets Customisable Sleep Screen 2.5.0 and Reading Insights 9.3.1.
-- Select Customisable Sleep Screen as the active sleep screen. Set the yearly
-- goal in Reading Insights. Rename or remove this file to restore stock CSS.

local userpatch = require("userpatch")
local logger = require("logger")
local Screen = require("device").screen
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
local TYPE_SETTINGS = {
    { name = "Quote size", key = "quote", default = 30, min = 18, max = 46,
        help = "The author is 60% of the quote size." },
    { name = "Footer size", key = "footer", ratio = 0.042 * SUPPORTING_SCALE, min = 18, max = 50,
        help = "Applies to all three footer columns." },
    { name = "Clock size", key = "clock", ratio = 0.167, min = 70, max = 220,
        help = "The date is 14% of the clock size." },
    { name = "System status size", key = "status", default = 32, min = 16, max = 44,
        help = "Scales the Wi-Fi icon, battery icon, and battery percentage." },
}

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
local menuInstalled = setmetatable({}, { __mode = "k" })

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

local function fontSizeDefault(setting)
    return setting.default or math.floor(math.min(Screen:getWidth(), Screen:getHeight()) * setting.ratio + 0.5)
end

local function fontSize(setting)
    local value = tonumber(G_reader_settings:readSetting("reading_room_" .. setting.key .. "_size"))
    local default = fontSizeDefault(setting)
    if not value then return default end
    return math.min(math.max(setting.max, default), math.max(math.min(setting.min, default), math.floor(value + 0.5)))
end

local function showFontSizeDialog(setting, touchmenu)
    local UIManager = require("ui/uimanager")
    local SpinWidget = require("ui/widget/spinwidget")
    local ProgressWidget = require("ui/widget/progresswidget")
    local default = fontSizeDefault(setting)
    local minimum, maximum = math.min(setting.min, default), math.max(setting.max, default)
    local range = maximum - minimum
    local spin = SpinWidget:new {
        title_text = setting.name,
        info_text = "Tap the bar or use the arrows. " .. setting.help,
        value = fontSize(setting),
        value_min = minimum,
        value_max = maximum,
        value_step = 1,
        value_hold_step = 4,
        default_value = default,
        unit = "px",
        callback = function(dialog)
            G_reader_settings:saveSetting("reading_room_" .. setting.key .. "_size", dialog.value)
            G_reader_settings:flush()
            if touchmenu then touchmenu:updateItems() end
        end,
    }
    local slider = ProgressWidget:new {
        width = spin:getAddedWidgetAvailableWidth(),
        height = Screen:scaleBySize(22),
        margin_h = 0,
        percentage = (spin.value - minimum) / range,
    }
    spin:addWidget(slider)

    -- Keep the bar and the stock number picker in sync, including reset.
    function spin:update(value, index)
        slider:setPercentage(((value or self.value) - minimum) / range)
        return SpinWidget.update(self, value, index)
    end

    function spin:onTapClose(arg, gesture)
        local pos = gesture.pos
        if slider.dimen and pos:intersectWith(slider.dimen) then
            local fraction = slider:getPercentageFromPosition(pos)
            if fraction then
                self:update(minimum + math.floor(fraction * range + 0.5))
                return true
            end
        end
        return SpinWidget.onTapClose(self, arg, gesture)
    end

    UIManager:show(spin)
end

local function addTypographyMenu(plugin)
    if menuInstalled[plugin] or type(plugin.addToMainMenu) ~= "function" then return end
    local addToMainMenu = plugin.addToMainMenu
    function plugin:addToMainMenu(menuItems)
        addToMainMenu(self, menuItems)
        local menu = menuItems.customisable_sleep_screen
        if not menu or type(menu.sub_item_table_func) ~= "function" then return end
        local stockItems = menu.sub_item_table_func
        menu.sub_item_table_func = function()
            local items = stockItems()
            local typography = {}
            for _, setting in ipairs(TYPE_SETTINGS) do
                typography[#typography + 1] = {
                    text_func = function()
                        return string.format("%s: %d px", setting.name, fontSize(setting))
                    end,
                    keep_menu_open = true,
                    callback = function(touchmenu)
                        showFontSizeDialog(setting, touchmenu)
                    end,
                }
            end
            table.insert(items, 2, {
                text = "Reading Room typography",
                enabled_func = menu.checked_func,
                sub_item_table = typography,
            })
            return items
        end
    end
    menuInstalled[plugin] = true
end

local function duration(seconds)
    if type(seconds) ~= "number" then return "—" end
    local minutes = math.floor(math.max(0, seconds) / 60)
    local hours = math.floor(minutes / 60)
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
    return duration(left * book.avg_time)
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

local function layout(ui, book, bookdata, fetchCover, isCoverExcluded)
    local w, h = Screen:getWidth(), Screen:getHeight()
    local short = math.min(w, h)
    local function size(r) return math.max(1, math.floor(r * short + 0.5)) end
    local function supportingSize(r) return size(r * SUPPORTING_SCALE) end
    local regular, italic = findBaskerville()
    -- Layout sizes are already in screen pixels. Font:getFace applies KOReader's
    -- screen scaling internally, so convert back to its input units.
    local fontScale = Screen:scaleBySize(600) / 600
    local function face(pixels, isItalic)
        local fontSize = math.max(1, (pixels - 0.5) / fontScale)
        local preferred = isItalic and italic or not isItalic and regular
        return (preferred and Font:getFace(preferred, fontSize))
            or Font:getFace(isItalic and ITALIC or SERIF, fontSize)
    end
    local function pixel(n) return math.floor(n + 0.5) end
    local page = Page:new { dimen = Geom:new { w = w, h = h }, positions = {}, rules = {} }
    local function place(widget, x, y)
        page[#page + 1] = widget
        page.positions[#page] = { pixel(x), pixel(y) }
    end
    local function rule(x, y, width, height)
        width, height = pixel(width), pixel(height)
        if width > 0 and height > 0 then
            page.rules[#page.rules + 1] = { pixel(x), pixel(y), width, height }
        end
    end
    local function label(value, pixels, maxWidth)
        return Text:new { text = value, face = face(pixels),
            fgcolor = BLACK, max_width = maxWidth }
    end
    local function center(widget, cx, y)
        place(widget, cx - widget:getSize().w / 2, y)
    end

    -- Draw the small status and footer icons as solid pixels so they survive e-ink.
    local dot = math.max(3, size(0.0045))
    local function icon(pattern, x, y)
        for iy, line in ipairs(pattern) do
            for ix = 1, #line do
                if line:sub(ix, ix) == "#" then
                    rule(x + (ix - 1) * dot, y + (iy - 1) * dot, dot, dot)
                end
            end
        end
    end

    local sizes = {}
    for _, setting in ipairs(TYPE_SETTINGS) do
        sizes[setting.key] = fontSize(setting)
    end
    local now = os.time()
    local network = try(Network.isWifiOn, Network)
    local connected = network and try(Network.isConnected, Network)
    local power = require("device"):getPowerDevice()
    local battery = power and try(power.getCapacity, power)
    local clock = label(os.date("%H:%M", now), sizes.clock)
    local top = pixel(h * 0.095)
    center(clock, w / 2, top)
    local date = label("— " .. os.date("%a, %d %b", now) .. " —", pixel(sizes.clock * 0.14))
    center(date, w / 2, top + clock:getSize().h + supportingSize(0.022) - size(0.023))

    local statusScale = sizes.status / 16
    local charge = Text:new { text = type(battery) == "number" and string.format("%d%%", battery) or "—",
        face = face(sizes.status), fgcolor = BLACK }
    local chargeSize = charge:getSize()
    local statusY = pixel(h * 0.061)
    local iconY = statusY + (chargeSize.h - 16 * statusScale) / 2
    local statusX = (w - 54 * statusScale - chargeSize.w) / 2
    local function statusRule(x, y, width, height)
        rule(statusX + x * statusScale, iconY + y * statusScale,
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
    place(charge, statusX + 54 * statusScale, statusY)

    local margin = supportingSize(0.075)
    local content = w - margin * 2
    local footer = pixel(h * 0.84)
    local middleTop = pixel(h * 0.35)
    local middleBottom = pixel(h * 0.81) - supportingSize(0.055)
    local middleHeight = middleBottom - middleTop
    local coverWidth = size(0.384)
    local gap = supportingSize(0.05)
    local quote, credit = passage(book, bookdata)
    local cover
    if fetchCover and isCoverExcluded and not isCoverExcluded(ui, book) then
        cover = try(fetchCover, ui, book, ui and ui.document)
    end
    local quoteX = margin
    if cover then
        local scale = math.min(coverWidth / cover:getWidth(), middleHeight / cover:getHeight())
        local cw, ch = pixel(cover:getWidth() * scale), pixel(cover:getHeight() * scale)
        local cy = middleTop + (middleHeight - ch) / 2
        local cx = margin + (coverWidth - cw) / 2
        local stroke = supportingSize(0.0025)
        rule(cx - stroke, cy - stroke, cw + 2 * stroke, ch + 2 * stroke)
        place(Image:new { image = cover, image_disposable = false, width = cw, height = ch }, cx, cy)
        quoteX = margin + coverWidth + gap
    end
    local quoteWidth = w - margin - quoteX
    local attribution = Text:new { text = credit, face = face(pixel(sizes.quote * 0.6)),
        fgcolor = BLACK, max_width = quoteWidth }
    local attributionHeight = attribution:getSize().h + supportingSize(0.013)
    local excerpt = TextBox:new { text = quote, face = face(sizes.quote, true),
        width = quoteWidth, fgcolor = BLACK, alignment = "left" }
    local excerptHeight = excerpt:getSize().h
    local quoteY = middleTop + math.max(0, (middleHeight - excerptHeight - attributionHeight) / 2 - size(0.018))
    place(excerpt, quoteX, quoteY)
    place(attribution, quoteX, quoteY + excerptHeight + supportingSize(0.013))

    local today, month, finished, target = readStats(now)
    local col = content / 3
    local stroke = math.max(2, size(0.0028))
    local ruleHeight = supportingSize(0.0025)
    rule(margin, footer, content, ruleHeight)
    local function compactDuration(seconds)
        if type(seconds) ~= "number" then return "—" end
        local minutes = math.floor(math.max(0, seconds) / 60)
        local hours = math.floor(minutes / 60)
        if hours == 0 then return minutes .. "m" end
        if minutes % 60 == 0 then return hours .. "h" end
        return string.format("%dh%02dm", hours, minutes % 60)
    end

    local footerFont = sizes.footer
    local todayLabel = label(compactDuration(today), footerFont, col - dot * 9)
    local monthLabel = label(compactDuration(month), footerFont, col - dot * 9)
    local rowHeight = math.max(todayLabel:getSize().h, dot * 7)
    local step = rowHeight + supportingSize(0.016)
    local footerHeight = rowHeight + step
    local ruleBottom = footer + ruleHeight
    local firstRow = ruleBottom + pixel((h - ruleBottom - footerHeight) / 2)
    local baseline = firstRow + (rowHeight - todayLabel:getSize().h) / 2 + todayLabel:getBaseline()
    local activityWidth = dot * 9 + math.max(todayLabel:getSize().w, monthLabel:getSize().w)
    local activityX = margin + col * 1.5 - activityWidth / 2
    local function activity(item, textBaseline, pattern)
        local y = textBaseline - item:getBaseline()
        icon(pattern, activityX, y + (item:getSize().h - dot * 7) / 2)
        place(item, activityX + dot * 9, y)
    end
    activity(todayLabel, baseline, { "#######", ".#...#.", "..#.#..", "...#...",
        "..###..", ".#...#.", "#######" })
    activity(monthLabel, baseline + step, { ".#...#.", "#######", "#.....#", "#######",
        "#.#.#.#", "#.....#", "#######" })

    local function trackedStat(value, x, fraction)
        local item = label(value, footerFont, col)
        center(item, x, baseline - item:getBaseline())
        if fraction == nil then return end
        local width, height = pixel(col * 0.72 * SUPPORTING_SCALE), size(0.014)
        local barX = x - width / 2
        local y = firstRow + step + (rowHeight - height) / 2
        rule(barX, y, width, stroke)
        rule(barX, y + height - stroke, width, stroke)
        rule(barX, y, stroke, height)
        rule(barX + width - stroke, y, stroke, height)
        local fill = (width - 2 * stroke) * math.min(1, math.max(0, fraction))
        rule(barX + stroke, y + stroke, fill, height - 2 * stroke)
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
    return page
end

userpatch.registerPatchPluginFunc("customisablesleepscreen", function(plugin)
    local getInfobox = upvalue(plugin._installScreensaverHook, "getInfobox")
    local infobox = try(getInfobox)
    if not infobox then return end
    local stock = infobox.buildInfoBox
    local bookdata = package.loaded.css_infobox_bookdata
    local sections = package.loaded.css_infobox_sections
    local background = package.loaded.css_infobox_background
    if not bookdata or not sections or not background then
        logger.warn("[Reading Room] Customisable Sleep Screen internals changed")
        return
    end
    addTypographyMenu(plugin)
    if installed[infobox] then return end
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
