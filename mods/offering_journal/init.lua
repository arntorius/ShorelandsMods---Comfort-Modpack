local wid = "offering_journal"
local blockSize, blockCount, pageSize, batchSize = 24, 20, 32, 24
local blocks = {}
local latest = 0

for i = 1, blockCount do
    local block = DataLoad("journal_" .. i, {})
    if type(block) == "table" and type(block.first) == "number" and type(block.rows) == "table" then
        blocks[i] = block
        latest = math.max(latest, block.first + #block.rows - 1)
    end
end

local player, own, created = nil, nil, false
local nextPlayerCheck = 0
local timerHudVisible = false
local mode, query, page = "all", "", 1
local today = os.date("%Y-%m-%d")
local selectedDay, dayOverview = today, false
local job, view, dirty = nil, nil, true
local lastClock, saveWarning = -1, false
local tabs = {"all", "offered", "rewards", "delivery", "stats"}
local labels = {"All", "Offered", "Rewards", "Delivery", "Stats"}

local function setting(id, default)
    local value = ModSettingGet(id)
    if value == nil then return default end
    return value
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

local function append(kind, id, meta, name, amount)
    local who = PlayerGetName()
    if not who or who == "" then return end
    local seq = latest + 1
    local index = blockIndex(seq)
    local offset = (seq - 1) % blockSize + 1
    local block = {first = seq - offset + 1, rows = {}}
    local old = blocks[index]
    if offset > 1 and old and old.first == block.first then
        for i = 1, offset - 1 do block.rows[i] = old.rows[i] end
    end
    block.rows[offset] = {
        os.time(), who, kind, tonumber(id) or 0, tonumber(meta) or 0,
        tostring(name or ""):sub(1, 120), tonumber(amount) or 0
    }
    if not DataSave("journal_" .. index, block) then
        if not saveWarning then
            NoticeShow("Offering Journal: could not save a new entry.", 4)
            saveWarning = true
        end
        return
    end
    saveWarning = false
    blocks[index], latest, dirty = block, seq, true
end

local function addItem(kind, args)
    if type(args.item) ~= "table" then return end
    local item = args.item
    local id = tonumber(item.id)
    local amount = tonumber(args.amount)
    if not id or not amount or amount <= 0 then return end
    local name = item.name or ("Item #" .. id)
    append(kind, id, item.meta, name, amount)
end

function OnServerMessage(msg)
    if not msg then return end
    local args = type(msg.args) == "table" and msg.args or {}
    local key = msg.key
    if key == "OFFERING_OFFERED" then
        addItem("offered", args)
    elseif key == "OFFERING_REWARD" then
        addItem("reward", args)
    elseif key == "OFFERING_REWARD_SWEAT" then
        append("sweat", 0, 0, "Sweat", args.amount)
    elseif key == "OFFERING_HELD" then
        append("held", 0, 0, "Items held by the gods", args.count)
    elseif key == "OFFERING_HELD_SWEAT" then
        append("held_sweat", 0, 0, "Sweat held by the gods", args.amount)
    elseif key == "OFFERING_DELIVERED" then
        append("delivered", 0, 0, "Remaining rewards delivered", 0)
    elseif key == "OFFERING_DELIVERED_SOME" then
        append("delivered_some", 0, 0, "Partial delivery; some rewards still held", 0)
    end
end

function OnOfferingHasOwnChanged(hasOwn)
    if own == true and hasOwn == false then
        append("ended", 0, 0, "Your offering round ended", 0)
    end
    own = hasOwn
    dirty = true
end

function OnOfferingRoundStarted(seconds)
    lastClock = -1
end

local function itemIcon(row, id, meta)
    if id == 9999 and meta > 0 then
        row.koi = meta
    elseif id > 0 then
        row.icon, row.meta = id, meta
    end
    return row
end

local function formatNumber(value)
    return tostring(value or 0)
end

local function entryRow(record)
    local kind, id, meta, name, amount = record[3], record[4], record[5], record[6], record[7]
    local time = os.date("%d.%m.%y %H:%M", record[1])
    local prefix, color = "", "#ddd3c4"
    if kind == "offered" then prefix, color = "Offered | ", "#f0d39b"
    elseif kind == "reward" or kind == "sweat" then prefix, color = "Received | ", "#c9e6aa"
    elseif kind == "held" or kind == "held_sweat" then prefix, color = "Held | ", "#eab4a5"
    elseif kind == "delivered" or kind == "delivered_some" then prefix, color = "Delivery | ", "#cee0e9"
    else prefix, color = "Round | ", "#c4bdad" end
    local label = time .. " | " .. prefix .. name
    if amount > 0 then label = label .. " x" .. formatNumber(amount) end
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

local function clockText()
    local seconds = OfferingGetSecondsLeft()
    local state = OfferingHasOwn()
    if type(seconds) ~= "number" then return "Round timer unavailable" end
    seconds = math.max(0, math.floor(seconds))
    local timer = string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
    if state == true then return "Next offering payout: " .. timer .. " | Your offering is active" end
    if state == false then return "Next offering payout: " .. timer .. " | No active offering" end
    return "Next offering payout: " .. timer
end

local function updateHud()
    if not player or not setting("show_hud", false) then
        if timerHudVisible then HudShow("offering_timer", false); timerHudVisible = false end
        return
    end
    HudText("offering_timer", clockText(), {
        anchor = setting("hud_position", "top_right"),
        color = OfferingHasOwn() == true and "#a8d7f0" or "#e3d8c6",
        size = 1, plate = false, draggable = false
    })
    if not timerHudVisible then HudShow("offering_timer", true); timerHudVisible = true end
end

local function isHistory()
    return mode ~= "stats"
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
    if not player then
        WindowSetText(wid, "Enter the world to view your journal.")
        return
    end
    if not view then
        WindowSetText(wid, clockText() .. "\nLoading journal...")
        return
    end
    local base = clockText() .. "\nRecorded: " .. view.offered .. " offered | " ..
        view.rewards .. " items received | " .. view.sweat .. " Sweat"
    if isHistory() and dayOverview then
        WindowSetText(wid, base .. "\nDays | " .. #view.dayOrder .. " dates | " .. view.events ..
            " retained events\nSelected: " .. dayTitle(selectedDay) .. " | Newer / Older, then Open day")
        return
    end
    local count = #view.rows
    local pages = math.max(1, math.ceil(count / pageSize))
    local scope = ""
    if isHistory() then
        scope = (view.searchAll and "All dates (search)" or dayTitle(selectedDay)) .. " | "
    end
    WindowSetText(wid, base .. "\n" .. scope .. "Page " .. page .. "/" .. pages .. " | " .. count ..
        " matches | " .. view.events .. " retained events")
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
                group.events .. " entries | " .. group.offered .. " offered / " ..
                group.rewards .. " received / " .. group.sweat .. " Sweat"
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
    if not player then
        setHeader()
        WindowSetList(wid, {})
        return
    end
    local words = {}
    for word in string.lower(query):gmatch("%S+") do words[#words + 1] = word end
    job = {
        seq = latest, minimum = math.max(1, latest - blockSize * blockCount + 1),
        rows = {}, stats = {}, statOrder = {}, statIndex = 1, words = words, mode = mode,
        owner = player, offered = 0, rewards = 0, sweat = 0, events = 0, stage = "scan",
        day = selectedDay, overview = dayOverview, searchAll = #words > 0,
        days = {}, dayOrder = {}, dayIndex = {}
    }
    if isHistory() then
        job.days[today] = {events = 0, offered = 0, rewards = 0, sweat = 0}
        job.dayOrder[1] = today
        job.dayIndex[today] = 1
    end
    dirty = false
    updateButtons()
    if not view then
        setHeader()
        WindowSetList(wid, {})
    end
end

local function scanRecord(work, record)
    if not record or record[2] ~= work.owner then return end
    work.events = work.events + 1
    local kind, id, meta, name, amount = record[3], record[4], record[5], record[6], record[7]
    if kind == "offered" then work.offered = work.offered + amount
    elseif kind == "reward" then work.rewards = work.rewards + amount
    elseif kind == "sweat" then work.sweat = work.sweat + amount end
    local day
    if work.mode ~= "stats" then
        day = os.date("%Y-%m-%d", record[1])
        local group = work.days[day]
        if not group then
            group = {events = 0, offered = 0, rewards = 0, sweat = 0}
            work.days[day] = group
            work.dayOrder[#work.dayOrder + 1] = day
            work.dayIndex[day] = #work.dayOrder
        end
        group.events = group.events + 1
        if kind == "offered" then group.offered = group.offered + amount
        elseif kind == "reward" then group.rewards = group.rewards + amount
        elseif kind == "sweat" then group.sweat = group.sweat + amount end
    end
    if work.mode == "stats" then
        if kind ~= "offered" and kind ~= "reward" and kind ~= "sweat" then return end
        local key = id .. ":" .. meta
        local stat = work.stats[key]
        if not stat then
            stat = {id = id, meta = meta, name = name, offered = 0, received = 0}
            work.stats[key] = stat
            work.statOrder[#work.statOrder + 1] = stat
        end
        if kind == "offered" then stat.offered = stat.offered + amount
        else stat.received = stat.received + amount end
    elseif work.mode == "all" or (work.mode == "offered" and kind == "offered") or
        (work.mode == "rewards" and (kind == "reward" or kind == "sweat")) or
        (work.mode == "delivery" and (kind == "held" or kind == "held_sweat" or
            kind == "delivered" or kind == "delivered_some" or kind == "ended")) then
        if not work.overview and (work.searchAll or day == work.day) then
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
            work.stage = work.mode == "stats" and "stats" or "done"
        end
    elseif work.stage == "stats" then
        local stop = math.min(#work.statOrder, work.statIndex + batchSize - 1)
        for index = work.statIndex, stop do
            local stat = work.statOrder[index]
            local label
            if stat.id == 0 then label = "Sweat | " .. stat.received .. " received"
            else label = stat.name .. " | " .. stat.offered .. " offered / " .. stat.received .. " received" end
            addRow(work, itemIcon({text = label, color = "#ddd3c4"}, stat.id, stat.meta))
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
    WindowCreate(wid, "Offering Journal", 510, 300)
    WindowAddSearch(wid, function(text)
        query, page = text or "", 1
        dayOverview = false
        startView(false)
    end, "Search item, date or event")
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
    if WindowIsOpen(wid) then
        WindowClose(wid)
        job = nil
        return
    end
    WindowOpen(wid)
    for _, name in ipairs(tabs) do WindowSetButton(wid, name, {selected = name == mode}) end
    startView(false)
end

function OnPlayerReady()
    nextPlayerCheck = 0
    player = PlayerGetName()
    own = OfferingHasOwn()
    job, view, dirty = nil, nil, true
    lastClock = -1
end

function OnKey(id)
    if id == "journal_key" then toggle() end
end

function OnSettingChanged(id, value)
    lastClock = -1
end

CommandRegister("offeringjournal", "Open or close the offering journal")
function OnCommand_offeringjournal(args)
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
        player, own = current, OfferingHasOwn()
        job, view, dirty = nil, nil, true
        lastClock = -1
    end
    if not player then
        if timerHudVisible then HudShow("offering_timer", false); timerHudVisible = false end
        return
    end
    local now = os.time()
    if now ~= lastClock then
        lastClock = now
        local newDay = os.date("%Y-%m-%d", now)
        if newDay ~= today then
            if selectedDay == today then selectedDay, page = newDay, 1 end
            today = newDay
            if created and WindowIsOpen(wid) and isHistory() then startView(false) end
        end
        updateHud()
        setHeader()
        return
    end
    if job then
        step()
    elseif dirty and created and WindowIsOpen(wid) then
        startView(true)
    end
end

TimerEvery(0.1, tick)
