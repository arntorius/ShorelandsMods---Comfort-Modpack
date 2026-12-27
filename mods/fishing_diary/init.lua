local wid = "fishing_diary"
local blockSize, blockCount, pageSize, batchSize = 24, 32, 32, 24
local blocks, totals = {}, {}
local latest = 0

for i = 1, blockCount do
    local block = DataLoad("diary_" .. i, {})
    if type(block) == "table" and type(block.first) == "number" and type(block.rows) == "table" then
        blocks[i] = block
        local last = block.first + #block.rows - 1
        if last > latest then
            latest = last
            totals = type(block.totals) == "table" and block.totals or {}
        end
    end
end

local player, created = nil, false
local nextPlayerCheck = 0
local active, recent, exclusions, pending = nil, {}, {}, {}
local evidence = {}
local droppedAt, droppedCast = -100, nil
local catchGrace, pairGrace = 6, 5
local mode, query, page = "all", "", 1
local today = os.date("%Y-%m-%d")
local selectedDay, dayOverview = today, false
local lastDateCheck = 0
local job, view, dirty = nil, nil, true
local hudDirty, saveWarning = true, false
local tabs = {"all", "catches", "failures", "stats", "zones"}
local labels = {"All", "Catches", "Misses & Drops", "Stats", "Zones"}
local zoneNames = {town = "Town", playerland = "Island", holyland = "Holyland",
    frontierisland = "Frontier Island", snowisland = "Snow Island", unknown = "Unknown"}
local dayNames = {day = "Day", night = "Night", to_day = "Dawn", to_night = "Dusk"}

local function setting(id, default)
    local value = ModSettingGet(id)
    if value == nil then return default end
    return value
end

local function emptyTotals()
    return {landed = 0, koi = 0, seaweed = 0, dropped = 0, spooked = 0, away = 0}
end

local function getTotals(who)
    return totals[who or ""] or emptyTotals()
end

local function blockIndex(seq)
    return math.floor((seq - 1) / blockSize) % blockCount + 1
end

local function recordAt(seq)
    if seq < 1 then return nil end
    local block = blocks[blockIndex(seq)]
    if not block then return nil end
    return block.rows[seq - block.first + 1]
end

local function context()
    return {zone = ZoneGet() or "unknown", weather = WeatherGet() or "unknown",
        day = DayStateGet() or "unknown", owner = PlayerGetName()}
end

local function append(kind, id, meta, name, amount, ctx)
    local who = PlayerGetName()
    if not who or who == "" then return end
    ctx = ctx or context()
    if ctx.owner ~= who then return end
    local seq = latest + 1
    local index = blockIndex(seq)
    local offset = (seq - 1) % blockSize + 1
    local block = {first = seq - offset + 1, rows = {}, totals = {}}
    local old = blocks[index]
    if offset > 1 and old and old.first == block.first then
        for i = 1, offset - 1 do block.rows[i] = old.rows[i] end
    end
    for p, value in pairs(totals) do block.totals[p] = value end
    local updated = emptyTotals()
    for key, value in pairs(getTotals(who)) do updated[key] = value end
    amount = tonumber(amount) or 0
    if kind == "catch" then
        updated.landed = updated.landed + 1
        if id == 9999 then updated.koi = updated.koi + amount
        elseif id == 10 then updated.seaweed = updated.seaweed + amount end
    elseif kind == "dropped" then
        updated.landed = updated.landed + 1
        updated.dropped = updated.dropped + 1
    elseif kind == "spooked" then updated.spooked = updated.spooked + 1
    elseif kind == "away" then updated.away = updated.away + 1 end
    block.totals[who] = updated
    block.rows[offset] = {
        os.time(), who, kind, id or 0, meta or 0, tostring(name or ""):sub(1, 100),
        amount, ctx.zone, ctx.weather, ctx.day
    }
    if not DataSave("diary_" .. index, block) then
        if not saveWarning then NoticeShow("Fishing Diary: could not save a new entry.", 4); saveWarning = true end
        return
    end
    saveWarning = false
    blocks[index], totals, latest = block, block.totals, seq
    dirty, hudDirty = true, true
end

local function startCast()
    if active then return end
    active = context()
    active.started = os.clock()
end

local function endCast()
    if not active then return end
    active.closed = os.clock()
    recent[#recent + 1] = active
    if #recent > 6 then table.remove(recent, 1) end
    active = nil
end

local function findCast(includeQueued)
    local now = os.clock()
    if active and not active.done and (includeQueued or not active.queued) and now - active.started > 0.75 then
        return active
    end
    for i = #recent, 1, -1 do
        local cast = recent[i]
        if not cast.done and (includeQueued or not cast.queued) and now - cast.closed <= 3 then return cast end
    end
    if active and not active.done and (includeQueued or not active.queued) then return active end
    return nil
end

local function invalidateCasts()
    active, recent, exclusions, pending, evidence = nil, {}, {}, {}, {}
    droppedAt, droppedCast = -100, nil
end

local function trace(text)
    if setting("diagnostics", false) then GamePrint("[Fishing Diary] " .. text) end
end

local function catchContext(now)
    -- A failure notification can arrive after the next cast starts. Do not use
    -- its per-cast resolved flag to suppress a real item acquisition.
    if active and now - active.started > 0.75 then return active end
    for i = #recent, 1, -1 do
        local cast = recent[i]
        if now - cast.closed <= catchGrace then return cast end
    end
    return active
end

function OnActivityChanged(activity)
    if activity == "fishing" then startCast()
    else endCast() end
    hudDirty = true
end

local function addExclusion(id, meta, amount)
    id, meta, amount = tonumber(id), tonumber(meta) or 0, tonumber(amount) or 1
    if id ~= 9999 and id ~= 10 then return end
    exclusions[#exclusions + 1] = {id = id, meta = meta, amount = math.max(1, amount), expires = os.clock() + 5}
    if #exclusions > 40 then table.remove(exclusions, 1) end
end

local function subtractExcluded(id, meta, amount)
    local now = os.clock()
    local i = 1
    while i <= #exclusions do
        local entry = exclusions[i]
        if entry.expires < now or entry.amount <= 0 then
            table.remove(exclusions, i)
        else
            if entry.id == id and entry.meta == meta and amount > 0 then
                local taken = math.min(amount, entry.amount)
                amount, entry.amount = amount - taken, entry.amount - taken
            end
            i = i + 1
        end
    end
    return amount
end

local function observe(source, item, count)
    if type(item) ~= "table" then return end
    local id, meta, amount = tonumber(item.id), tonumber(item.meta) or 0, tonumber(count) or 0
    if (id ~= 9999 and id ~= 10) or amount <= 0 or (id == 9999 and meta <= 0) then return end
    local now = os.clock()
    local name = item.name or ("Item #" .. id)
    if id == 9999 and not item.name then
        local koi = KoiGetInfo(meta)
        if koi then name = koi.name end
    end
    trace(source .. " " .. name .. " x" .. amount)

    local i = 1
    while i <= #evidence do
        local old = evidence[i]
        if old.remaining <= 0 or now - old.time > pairGrace then
            table.remove(evidence, i)
        else
            if old.source ~= source and old.id == id and old.meta == meta and amount > 0 then
                local paired = math.min(amount, old.remaining)
                amount, old.remaining = amount - paired, old.remaining - paired
                trace("Matched duplicate x" .. paired)
            end
            i = i + 1
        end
    end
    if amount <= 0 then return end

    local cast = catchContext(now)
    evidence[#evidence + 1] = {
        source = source, id = id, meta = meta, remaining = amount, time = now
    }
    if #evidence > 40 then table.remove(evidence, 1) end
    if not cast then
        subtractExcluded(id, meta, amount)
        trace("Ignored: no recent cast")
        return
    end
    if now - droppedAt <= catchGrace and (cast == droppedCast or (not droppedCast and cast.started <= droppedAt)) then
        subtractExcluded(id, meta, amount)
        trace("Ignored: pickup after a dropped catch")
        return
    end
    if #pending >= 24 then
        trace("Ignored: pending queue full")
        return
    end
    pending[#pending + 1] = {cast = cast, id = id, meta = meta, name = name,
        amount = amount, due = now + 0.65}
end

function OnItemGained(item)
    if item then observe("Inventory", item, item.count) end
end

local function processCatch()
    local nextCatch = pending[1]
    if not nextCatch or os.clock() < nextCatch.due then return false end
    table.remove(pending, 1)
    local cast = nextCatch.cast
    local amount = subtractExcluded(nextCatch.id, nextCatch.meta, nextCatch.amount)
    if amount > 0 and cast.owner == PlayerGetName() then
        if not (os.clock() - droppedAt <= catchGrace and (cast == droppedCast or (not droppedCast and cast.started <= droppedAt))) then
            cast.done = true
            append("catch", nextCatch.id, nextCatch.meta, nextCatch.name, amount, cast)
            trace("Recorded " .. nextCatch.name .. " x" .. amount)
        else
            trace("Ignored: dropped-catch pickup")
        end
    else
        trace("Ignored: known non-fishing gain or player changed")
    end
    return true
end

function OnServerMessage(msg)
    if not msg then return end
    local key, args = msg.key, type(msg.args) == "table" and msg.args or {}
    if key == "FISH_SPOOKED" or key == "FISH_GOT_AWAY" or key == "FISH_CATCH_DROPPED" then
        local cast = findCast(true)
        if cast then cast.done = true end
        if key == "FISH_SPOOKED" then append("spooked", 0, 0, "Fish spooked", 0, cast)
        elseif key == "FISH_GOT_AWAY" then append("away", 0, 0, "Fish got away", 0, cast)
        else
            droppedAt, droppedCast = os.clock(), cast
            append("dropped", 0, 0, "Catch dropped (inventory full)", 0, cast)
        end
    elseif key == "ITEM_ACQUIRED" then
        observe("Chat", args.item, args.amount)
    elseif key == "OFFERING_REWARD" or key == "TRADE_RECEIVED" or key == "MERCHANT_BOUGHT" then
        if type(args.item) == "table" then addExclusion(args.item.id, args.item.meta, args.amount) end
    elseif key == "MARKET_BOUGHT" and type(args.koi) == "table" then
        addExclusion(9999, args.koi.id, 1)
    end
end

local function itemIcon(row, id, meta)
    if id == 9999 and meta > 0 then row.koi = meta
    elseif id > 0 then row.icon, row.meta = id, meta end
    return row
end

local function zoneLabel(zone)
    return zoneNames[zone] or tostring(zone or "Unknown")
end

local function weatherLabel(weather)
    return weather == "clear" and "Clear" or weather == "rain" and "Rain" or weather == "snow" and "Snow" or "Unknown"
end

local function entryRow(record)
    local kind, id, meta, name, amount = record[3], record[4], record[5], record[6], record[7]
    local time = os.date("%d.%m.%y %H:%M", record[1])
    local prefix, color = "", "#ddd3c4"
    if kind == "catch" then prefix, color = "Caught | ", "#c9e6aa"
    elseif kind == "dropped" then color = "#f0d39b"
    else color = "#eab4a5" end
    local label = time .. " | " .. prefix .. name
    if amount > 0 then label = label .. " x" .. amount end
    label = label .. " | " .. zoneLabel(record[8]) .. " / " .. (dayNames[record[10]] or "Unknown") .. " / " .. weatherLabel(record[9])
    return itemIcon({text = label, color = color}, id, meta)
end

local function matches(text, words)
    if #words == 0 then return true end
    text = string.lower(text)
    for _, word in ipairs(words) do
        if not string.find(text, word, 1, true) then return false end
    end
    return true
end

local function addRow(work, row)
    if matches(row.text, work.words) then work.rows[#work.rows + 1] = row end
end

local function rate(caught, spooked, away)
    local n = caught + spooked + away
    if n == 0 then return "-" end
    return math.floor(caught * 100 / n + 0.5) .. "%"
end

local function totalsText()
    local t = getTotals(player)
    return "All time: " .. t.landed .. " landed (" .. t.dropped .. " dropped) | " ..
        t.spooked .. " spooked | " .. t.away .. " away | " .. rate(t.landed, t.spooked, t.away) .. " landed"
end

local function updateHud()
    if not player or not setting("show_hud", false) or not active then
        HudShow("fishing_diary_hud", false)
        return
    end
    local t = getTotals(player)
    HudText("fishing_diary_hud", "Fishing Diary\n" .. t.koi .. " Koi | " .. t.seaweed .. " Seaweed\n" ..
        t.landed .. " landed | " .. rate(t.landed, t.spooked, t.away), {
        anchor = setting("hud_position", "top_left"), color = "#a8d7f0", size = 1,
        plate = false, draggable = false
    })
    HudShow("fishing_diary_hud", true)
end

local function isHistory()
    return mode == "all" or mode == "catches" or mode == "failures"
end

local function dayTitle(key)
    local year, month, day = key:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if not year then return key end
    return (key == today and "Today | " or "") .. day .. "." .. month .. "." .. year
end

local function updateButtons()
    local overview = isHistory() and dayOverview
    WindowSetButton(wid, "prev", {label = overview and "Newer" or "Prev"})
    WindowSetButton(wid, "next", {label = overview and "Older" or "Next"})
    WindowSetButton(wid, "days", {label = overview and "Open day" or "Days", selected = overview})
end

local function setHeader()
    if not created or not WindowIsOpen(wid) then return end
    if not player then WindowSetText(wid, "Enter the world to view your diary."); return end
    local t = getTotals(player)
    local base = totalsText() .. "\n" .. t.koi .. " Koi | " .. t.seaweed .. " Seaweed"
    if not view then WindowSetText(wid, base .. "\nLoading diary..."); return end
    if isHistory() and dayOverview then
        local days = view.dayOrder
        WindowSetText(wid, base .. "\nDays | " .. #days .. " dates | " .. view.events ..
            " retained events\nSelected: " .. dayTitle(selectedDay) .. " | Newer / Older, then Open day")
        return
    end
    local count = #view.rows
    local pages = math.max(1, math.ceil(count / pageSize))
    local scope = ""
    if isHistory() then
        scope = (view.searchAll and "All dates (search)" or dayTitle(selectedDay)) .. " | "
    end
    WindowSetText(wid, base .. "\n" .. scope .. "Page " .. page .. "/" .. pages .. " | " .. count .. " matches | " ..
        view.events .. " retained events" .. ((mode == "stats" or mode == "zones") and " (history only)" or ""))
end

local function showPage()
    if not view or not created or not WindowIsOpen(wid) then return end
    local rows = {}
    if isHistory() and dayOverview then
        local index = view.dayIndex[selectedDay]
        if not index then
            selectedDay = today
            index = view.dayIndex[selectedDay] or 1
        end
        local first = math.floor((index - 1) / pageSize) * pageSize + 1
        for i = first, math.min(first + pageSize - 1, #view.dayOrder) do
            local key = view.dayOrder[i]
            local group = view.days[key]
            local text = (key == selectedDay and "> " or "  ") .. dayTitle(key) .. " | " ..
                group.events .. " entries | " .. group.landed .. " landed / " ..
                group.spooked .. " spooked / " .. group.away .. " away"
            rows[#rows + 1] = {text = text, color = key == selectedDay and "#f0d39b" or "#ddd3c4"}
        end
    else
        local total = #view.rows
        local pages = math.max(1, math.ceil(total / pageSize))
        page = math.max(1, math.min(page, pages))
        local first = (page - 1) * pageSize + 1
        for i = first, math.min(first + pageSize - 1, total) do rows[#rows + 1] = view.rows[i] end
    end
    if #rows == 0 then rows[1] = {text = "No matching entries yet."} end
    updateButtons()
    setHeader()
    WindowSetList(wid, rows)
end

local function startView(keepView)
    job = nil
    if not keepView then view = nil end
    if not created or not WindowIsOpen(wid) then return end
    if not player then setHeader(); WindowSetList(wid, {}); return end
    local words = {}
    for word in string.lower(query):gmatch("%S+") do words[#words + 1] = word end
    job = {
        seq = latest, minimum = math.max(1, latest - blockSize * blockCount + 1),
        rows = {}, stats = {}, statOrder = {}, statIndex = 1, words = words, mode = mode,
        owner = player, events = 0, stage = "scan",
        day = selectedDay, overview = dayOverview, searchAll = #words > 0,
        days = {}, dayOrder = {}, dayIndex = {}
    }
    if isHistory() then
        job.days[today] = {events = 0, landed = 0, spooked = 0, away = 0}
        job.dayOrder[1] = today
        job.dayIndex[today] = 1
    end
    dirty = false
    updateButtons()
    if not view then setHeader(); WindowSetList(wid, {}) end
end

local function scanRecord(work, record)
    if not record or record[2] ~= work.owner then return end
    work.events = work.events + 1
    local kind, id, meta, name, amount = record[3], record[4], record[5], record[6], record[7]
    if work.mode == "stats" then
        if kind ~= "catch" then return end
        local key = id .. ":" .. meta
        local stat = work.stats[key]
        if not stat then
            stat = {id = id, meta = meta, name = name, count = 0}
            work.stats[key] = stat
            work.statOrder[#work.statOrder + 1] = stat
        end
        stat.count = stat.count + amount
    elseif work.mode == "zones" then
        local key = record[8]
        local stat = work.stats[key]
        if not stat then
            stat = {name = zoneLabel(key), caught = 0, spooked = 0, away = 0}
            work.stats[key] = stat
            work.statOrder[#work.statOrder + 1] = stat
        end
        if kind == "catch" or kind == "dropped" then stat.caught = stat.caught + 1
        elseif kind == "spooked" then stat.spooked = stat.spooked + 1
        elseif kind == "away" then stat.away = stat.away + 1 end
    elseif work.mode == "all" or (work.mode == "catches" and (kind == "catch" or kind == "dropped")) or
        (work.mode == "failures" and kind ~= "catch") then
        local key = os.date("%Y-%m-%d", record[1])
        local group = work.days[key]
        if not group then
            group = {events = 0, landed = 0, spooked = 0, away = 0}
            work.days[key] = group
            work.dayOrder[#work.dayOrder + 1] = key
            work.dayIndex[key] = #work.dayOrder
        end
        group.events = group.events + 1
        if kind == "catch" or kind == "dropped" then group.landed = group.landed + 1
        elseif kind == "spooked" then group.spooked = group.spooked + 1
        elseif kind == "away" then group.away = group.away + 1 end
        if not work.overview and (work.searchAll or key == work.day) then
            addRow(work, entryRow(record))
        end
    end
end

local function step()
    local work = job
    if not work then return end
    if not created or not WindowIsOpen(wid) then job = nil; return end
    if work.stage == "scan" then
        local stop = math.max(work.minimum, work.seq - batchSize + 1)
        for seq = work.seq, stop, -1 do scanRecord(work, recordAt(seq)) end
        work.seq = stop - 1
        if work.seq < work.minimum then
            work.stage = (work.mode == "stats" or work.mode == "zones") and "stats" or "done"
        end
    elseif work.stage == "stats" then
        local stop = math.min(#work.statOrder, work.statIndex + batchSize - 1)
        for index = work.statIndex, stop do
            local stat = work.statOrder[index]
            if work.mode == "zones" then
                addRow(work, {text = stat.name .. " | " .. stat.caught .. " landed / " ..
                    stat.spooked .. " spooked / " .. stat.away .. " away | " .. rate(stat.caught, stat.spooked, stat.away)})
            else
                addRow(work, itemIcon({text = stat.name .. " | " .. stat.count .. " caught"}, stat.id, stat.meta))
            end
        end
        work.statIndex = stop + 1
        if work.statIndex > #work.statOrder then work.stage = "done" end
    else
        view, job = work, nil
        showPage()
    end
end

local function choose(tab)
    mode, query, page = tab, "", 1
    dayOverview = false
    WindowSetSearch(wid, "")
    for _, name in ipairs(tabs) do WindowSetButton(wid, name, {selected = name == mode}) end
    startView(false)
end

local function setup()
    if created then return end
    WindowCreate(wid, "Fishing Diary", 540, 300)
    WindowAddSearch(wid, function(text)
        query, page = text or "", 1
        dayOverview = false
        startView(false)
    end, "Search Koi, date, zone, weather or outcome")
    for i, tab in ipairs(tabs) do
        local value = tab
        WindowAddButton(wid, value, labels[i], function() choose(value) end)
    end
    WindowAddButton(wid, "prev", "Prev", function()
        if not view then return end
        if isHistory() and dayOverview then
            local i = view.dayIndex[selectedDay] or 1
            selectedDay = view.dayOrder[math.max(1, i - 1)]
        else page = page - 1 end
        showPage()
    end)
    WindowAddButton(wid, "next", "Next", function()
        if not view then return end
        if isHistory() and dayOverview then
            local i = view.dayIndex[selectedDay] or 1
            selectedDay = view.dayOrder[math.min(#view.dayOrder, i + 1)]
        else page = page + 1 end
        showPage()
    end)
    WindowAddButton(wid, "days", "Days", function()
        if not isHistory() then
            mode = "all"
            for _, name in ipairs(tabs) do WindowSetButton(wid, name, {selected = name == mode}) end
        end
        query, page = "", 1
        WindowSetSearch(wid, "")
        dayOverview = not dayOverview
        startView(false)
    end)
    created = true
end

local function toggle()
    if not PlayerGetName() then return end
    setup()
    if WindowIsOpen(wid) then WindowClose(wid); job = nil; return end
    WindowOpen(wid)
    for _, name in ipairs(tabs) do WindowSetButton(wid, name, {selected = name == mode}) end
    startView(false)
end

function OnPlayerReady()
    nextPlayerCheck = 0
    player = PlayerGetName()
    invalidateCasts()
    if PlayerGetActivity() == "fishing" then startCast() end
    job, view, dirty, hudDirty = nil, nil, true, true
end

function OnKey(id)
    if id == "diary_key" then toggle() end
end

function OnSettingChanged(id, value)
    hudDirty = true
end

CommandRegister("fishingdiary", "Open or close the fishing diary")
function OnCommand_fishingdiary(args)
    toggle()
end

local function tick()
    local checkTime = TimeGetSeconds()
    local current = player
    if checkTime >= nextPlayerCheck then
        nextPlayerCheck = checkTime + 1
        current = PlayerGetName()
    end
    if current ~= player then
        player = current
        invalidateCasts()
        if player and PlayerGetActivity() == "fishing" then startCast() end
        job, view, dirty, hudDirty = nil, nil, true, true
    end
    if not player then
        if hudDirty then HudShow("fishing_diary_hud", false); hudDirty = false end
        return
    end
    local now = os.time()
    if now ~= lastDateCheck then
        lastDateCheck = now
        local newDay = os.date("%Y-%m-%d", now)
        if newDay ~= today then
            if selectedDay == today then selectedDay, page = newDay, 1 end
            today = newDay
            if created and WindowIsOpen(wid) and isHistory() then startView(false) end
        end
    end
    if processCatch() then return end
    if hudDirty then hudDirty = false; updateHud(); return end
    if job then step()
    elseif dirty and created and WindowIsOpen(wid) then startView(true) end
end

TimerEvery(0.1, tick)
