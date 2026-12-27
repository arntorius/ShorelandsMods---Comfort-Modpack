local catalogue = dofile_once("files/catalogue.lua")

local effects = {
    {"acid_blisters", "Acid Blisters"}, {"afterimage", "Afterimage"},
    {"arrow_strike", "Arrow Strike"}, {"bubble_rain", "Bubble Rain"},
    {"cold", "Cold Breath"}, {"eye_color", "Eye Color"},
    {"floating_crystal", "Floating Crystal"}, {"footprints", "Footprints"},
    {"glow_dust", "Glow Dust"}, {"heat_haze", "Heat Haze"},
    {"infinity_loop", "Infinity Loop"}, {"light_beams", "Light Beams"},
    {"pendulum_orb", "Pendulum Orb"}, {"power_aura", "Power Aura"},
    {"reverb_pulse", "Reverb Pulse"}, {"rising_rocks", "Rising Rocks"},
    {"static_field", "Static Field"}, {"void_holes", "Void Holes"},
    {"wind_spiral", "Wind Spiral"}, {"wisp", "Wisps"}
}
local effectNames = {}
for _, effect in ipairs(effects) do effectNames[effect[1]] = effect[2] end

local fishColors = {"Blue", "Dark Blue", "Aqua", "Green", "Yellow", "Red", "Pink", "Purple"}
local wid = "aura_checker"
local entries, byId = {}, {}
local carried, stored, strengths = {}, {}, {}
local world = false
local catalogueReady = false
local nextInitRetry = 0
local nextWorldCheck = 0
local nextStateRetry = 0
local hudVisible = false
local dirty = true
local created = false
local mode = "aura"
local targetIndex = 1
local job, view = nil, nil
local page, pageSize, batchSize = 1, 32, 48
local search = ""
local slot = 1
local snapshots = DataLoad("aura_builds_v1", {})
if type(snapshots) ~= "table" then snapshots = {} end

local function setting(id, default)
    local value = ModSettingGet(id)
    if value == nil then return default end
    return value
end

local function normal(text)
    return string.lower(tostring(text or "")):gsub("[^%w]", "")
end

local function buildCatalogue()
    local all = KoiGetAll()
    if not all then return false end
    entries, byId = {}, {}
    for _, koi in ipairs(all) do
        local id = tonumber(koi.id)
        if id and id > 0 then
            local name = tostring(koi.name or "")
            local row = catalogue.items[id]
            local match = row and (row[1] == name or
                (id == 855 and row[1] == "Candy Cane Head" and name == "Candy Cane"))
            local entry = {
                id = id, name = name, effect = match and row[2] or "",
                colour = match and row[3] or "", fish = fishColors[tonumber(koi.type)] or "",
                verified = match == true
            }
            if not effectNames[entry.effect] then entry.effect = "" end
            entries[#entries + 1] = entry
            byId[id] = entry
        end
    end
    table.sort(entries, function(a, b)
        if a.name == b.name then return a.id < b.id end
        return a.name < b.name
    end)
    return true
end

local function getState()
    local aura = AuraGet()
    local inventory = InventoryGetItems("koi")
    local wallet = WalletGetKoiCounts()
    if not aura or not inventory or not wallet then return false end
    local nextCarried, nextStrengths = {}, {}
    for _, item in ipairs(inventory) do
        if tonumber(item.id) == 9999 then
            local id, count = tonumber(item.meta), tonumber(item.count)
            if id and id > 0 and count and count > 0 then
                nextCarried[id] = (nextCarried[id] or 0) + count
            end
        end
    end
    for _, effect in ipairs(effects) do
        nextStrengths[effect[1]] = math.max(0, math.min(255, tonumber(aura[effect[1]]) or 0))
    end
    carried, stored, strengths = nextCarried, wallet, nextStrengths
    return true
end

local function amount(tbl, id)
    return tonumber(tbl and (tbl[id] or tbl[tostring(id)])) or 0
end

local function namesFor(entry)
    return effectNames[entry.effect] or "Unknown aura"
end

local function renderHud()
    if not world or not setting("show_hud", false) then
        if hudVisible then HudShow("current_aura", false); hudVisible = false end
        return
    end
    local lines = {"Aura"}
    local active = {}
    for _, effect in ipairs(effects) do
        local value = amount(strengths, effect[1])
        if value > 0 then active[#active + 1] = {effect[2], value} end
    end
    table.sort(active, function(a, b) return a[2] > b[2] end)
    for n = 1, math.min(#active, 6) do
        lines[#lines + 1] = active[n][1] .. ": " .. tostring(active[n][2]) .. "/255"
    end
    if #active == 0 then lines[#lines + 1] = "No active effects" end
    if #active > 6 then lines[#lines + 1] = "+" .. tostring(#active - 6) .. " more" end
    HudText("current_aura", table.concat(lines, "\n"), {
        anchor = setting("hud_position", "top_right"), color = "#d9e7d2",
        size = 1, plate = false, draggable = false
    })
    if not hudVisible then HudShow("current_aura", true); hudVisible = true end
end

local function koiRow(entry, prefix)
    local n, s = amount(carried, entry.id), amount(stored, entry.id)
    local colour = entry.colour ~= "" and entry.colour or ""
    local label = (prefix or "") .. entry.name .. " | " .. namesFor(entry)
    if colour ~= "" then label = label .. " " .. colour end
    label = label .. " | " .. tostring(n) .. " bag / " .. tostring(s) .. " statue"
    if entry.fish ~= "" then label = label .. " | " .. entry.fish end
    return {text = label, koi = entry.id, color = n > 0 and "#cee9b0" or (s > 0 and "#f0e2bf" or "#c4bdad")}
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
    if matches(row.text, work.words) then
        work.rows[#work.rows + 1] = row
    end
end

local function showPage()
    if not view or not created or not WindowIsOpen(wid) then return end
    local total = #view.rows + (view.extra and #view.extra or 0)
    local pages = math.max(1, math.ceil(total / pageSize))
    page = math.max(1, math.min(page, pages))
    local first = (page - 1) * pageSize + 1
    local last = math.min(first + pageSize - 1, total)
    local rows = {}
    for i = first, last do
        rows[#rows + 1] = i <= #view.rows and view.rows[i] or view.extra[i - #view.rows]
    end
    if total == 0 then rows[1] = {text = "No matching entries."} end
    local info = view.summary .. "\n" .. view.note
    if total > pageSize then
        info = info .. "\nPage " .. page .. "/" .. pages .. " | " .. total .. " matches"
        if mode == "build" then info = info .. " | Search to narrow the results." end
    end
    WindowSetText(wid, info)
    WindowSetList(wid, rows)
end

local function render(keepView)
    job = nil
    if not keepView then view = nil end
    if not created or not WindowIsOpen(wid) then return end
    if not world then
        WindowSetText(wid, "Enter the world to load your aura.")
        WindowSetList(wid, {})
        return
    end
    if dirty then return end
    local words = {}
    for word in string.lower(search):gmatch("%S+") do words[#words + 1] = word end
    job = {
        index = 1, rows = {}, bags = {}, statue = {}, known = 0,
        bagTotal = 0, statueTotal = 0, words = words, mode = mode,
        key = effects[targetIndex][1], label = effects[targetIndex][2],
        saved = snapshots[tostring(slot)], slot = slot, finished = false
    }
    if not keepView or not view then
        WindowSetText(wid, "Loading " .. (mode == "all" and "catalogue" or mode) .. "...")
        WindowSetList(wid, {})
    end
end

local function step()
    local work = job
    if not work then return end
    if not created or not WindowIsOpen(wid) then job = nil; return end
    if work.finished then
        view, job = work, nil
        showPage()
        return
    end
    local ending = math.min(work.index + batchSize - 1, #entries)
    for i = work.index, ending do
        local entry = entries[i]
        local n, st = amount(carried, entry.id), amount(stored, entry.id)
        work.bagTotal = work.bagTotal + n
        work.statueTotal = work.statueTotal + st
        local key = entry.effect
        if key ~= "" then
            work.known = work.known + 1
            if n > 0 then work.bags[key] = (work.bags[key] or 0) + n end
            if st > 0 then work.statue[key] = (work.statue[key] or 0) + st end
        end
        if work.mode == "all" or (work.mode == "owned" and n + st > 0) or
            (work.mode == "target" and key == work.key and n + st > 0) then
            local prefix = work.mode == "target" and (n == 0 and "Available: " or "Carried: ") or ""
            addRow(work, koiRow(entry, prefix))
        elseif work.mode == "build" and type(work.saved) == "table" then
            local goal = amount(work.saved.koi, entry.id)
            if n ~= goal then
                local delta = goal - n
                local label = delta > 0 and ("Need " .. tostring(delta)) or ("Extra " .. tostring(-delta))
                addRow(work, {text = label .. " | " .. entry.name .. " | " ..
                    n .. " carried / " .. goal .. " saved | " .. st .. " statue", koi = entry.id,
                    color = delta > 0 and "#f0cf9a" or "#c4bdad"})
            end
        end
    end
    work.index = ending + 1
    if work.index <= #entries then return end
    local active = 0
    for _, effect in ipairs(effects) do
        if amount(strengths, effect[1]) > 0 then active = active + 1 end
    end
    work.summary = active .. "/20 active | " .. work.bagTotal .. " carried | " .. work.statueTotal .. " stored"
    if work.mode == "aura" then
        work.note = "Live strengths (0-255). Bag/statue counts use confirmed catalogue effects."
        for _, effect in ipairs(effects) do
            local key, label = effect[1], effect[2]
            local v = amount(strengths, key)
            addRow(work, {text = label .. " | " .. v .. "/255 | " ..
                (work.bags[key] or 0) .. " bag / " .. (work.statue[key] or 0) .. " statue",
                color = v > 0 and "#cee9b0" or "#c4bdad"})
        end
    elseif work.mode == "owned" then
        work.note = "Your carried and stored CosmiKoi. Search all results by name, aura or colour."
    elseif work.mode == "all" then
        work.note = "Catalogue v" .. catalogue.version .. " | " .. work.known .. "/" ..
            #entries .. " confirmed. Unknown is not no aura."
    elseif work.mode == "target" then
        work.note = "Target: " .. work.label .. " | Current " .. amount(strengths, work.key) ..
            "/255 | " .. (work.bags[work.key] or 0) .. " bag / " ..
            (work.statue[work.key] or 0) .. " statue. Prev/Next selects effect."
    elseif work.mode == "build" then
        if type(work.saved) ~= "table" then
            work.note = "Build " .. work.slot .. " is empty. Save current to record your aura."
            addRow(work, {text = "Prev/Next selects one of three build slots."})
        else
            work.note = "Build " .. work.slot .. " | " .. tostring(work.saved.time or "") ..
                " | Compare live aura and carried Koi."
            local differences = work.rows
            work.rows = {}
            for _, effect in ipairs(effects) do
                local now, goal = amount(strengths, effect[1]), amount(work.saved.aura, effect[1])
                if now > 0 or goal > 0 then
                    addRow(work, {text = effect[2] .. " | " .. now .. " now / " .. goal .. " saved",
                        color = now == goal and "#cee9b0" or "#f0cf9a"})
                end
            end
            work.extra = differences
        end
    end
    work.finished = true
end

local modes = {"aura", "owned", "all", "target", "build"}
local function choose(value)
    mode, search, page = value, "", 1
    WindowSetSearch(wid, "")
    for _, name in ipairs(modes) do WindowSetButton(wid, name, {selected = name == mode}) end
    WindowSetButton(wid, "save", {label = mode == "target" and "Page >" or "Save current"})
    render()
end

local function selectNext(delta)
    if mode == "build" then
        slot = (slot - 1 + delta) % 3 + 1
        page = 1
        render()
    elseif mode == "all" or mode == "owned" then
        if view then
            page = page + delta
            showPage()
        end
    else
        targetIndex = (targetIndex - 1 + delta) % #effects + 1
        choose("target")
    end
end

local function saveBuild()
    if not world or not getState() then return end
    local koi, aura = {}, {}
    for id, count in pairs(carried) do koi[tostring(id)] = count end
    for key, value in pairs(strengths) do aura[key] = value end
    local name = tostring(slot)
    local previous = snapshots[name]
    snapshots[name] = {koi = koi, aura = aura, time = os.date("%Y-%m-%d %H:%M")}
    if not DataSave("aura_builds_v1", snapshots) then
        snapshots[name] = previous
        NoticeShow("Could not save aura build.", 3)
        return
    end
    choose("build")
    NoticeShow("Saved aura build " .. name .. ".", 2)
end

local function setup()
    if created then return end
    WindowCreate(wid, "Aura Checker", 540, 300)
    WindowAddSearch(wid, function(text)
        search, page = text or "", 1
        render()
    end, "Search name, aura or colour")
    local names = {"Aura", "Owned", "All Koi", "Target", "Builds"}
    for index, value in ipairs(modes) do
        local key = value
        WindowAddButton(wid, key, names[index], function() choose(key) end)
    end
    WindowAddButton(wid, "prev", "Prev", function() selectNext(-1) end)
    WindowAddButton(wid, "next", "Next", function() selectNext(1) end)
    WindowAddButton(wid, "save", "Save current", function()
        if mode == "target" then
            if view then
                page = page % math.max(1, math.ceil(#view.rows / pageSize)) + 1
                showPage()
            end
        else
            saveBuild()
        end
    end)
    created = true
end

local function refresh()
    local now = TimeGetSeconds()
    if now >= nextWorldCheck then
        nextWorldCheck = now + 1
        if not PlayerGetActivity() then
            if world then
                world = false
                catalogueReady = false
                carried, stored, strengths = {}, {}, {}
                renderHud()
                render()
            end
            return
        end
        if not world and now >= nextInitRetry then
            nextInitRetry = now + 1
            if not catalogueReady then catalogueReady = buildCatalogue() end
            if catalogueReady then
                world = true
                dirty = true
            end
        end
    end
    if not world then return end
    if job then
        step()
        return
    end
    if not dirty then return end
    local windowOpen = created and WindowIsOpen(wid)
    local hudEnabled = setting("show_hud", false)
    if not hudEnabled and hudVisible then HudShow("current_aura", false); hudVisible = false end
    if not windowOpen and not hudEnabled then return end
    if now < nextStateRetry then return end
    nextStateRetry = now + 0.25
    if not getState() then return end
    dirty = false
    renderHud()
    render(true)
end

local function open(toggle)
    if not PlayerGetActivity() then return end
    setup()
    if toggle and WindowIsOpen(wid) then
        WindowClose(wid)
        return
    end
    WindowOpen(wid)
    for _, name in ipairs(modes) do WindowSetButton(wid, name, {selected = name == mode}) end
    WindowSetButton(wid, "save", {label = mode == "target" and "Page >" or "Save current"})
    job, view = nil, nil
    dirty = true
    nextStateRetry = 0
    WindowSetText(wid, "Loading aura...")
    WindowSetList(wid, {})
end

function OnPlayerReady()
    world = false
    catalogueReady = false
    nextInitRetry = 0
    nextWorldCheck = 0
    nextStateRetry = 0
    job, view = nil, nil
    dirty = true
    refresh()
end

function OnAuraChanged(aura, before)
    dirty = true
end

function OnInventoryChanged()
    dirty = true
end

function OnWalletChanged(currency, citb, currency_change, citb_change)
    dirty = true
end

function OnSettingChanged(id, value)
    dirty = true
end

function OnKey(id)
    if id == "toggle_key" then open(true) end
end

function OnItemTooltip(item)
    if not setting("tooltips", true) or not item or tonumber(item.id) ~= 9999 then return nil end
    local entry = byId[tonumber(item.meta)]
    if not entry then return nil end
    local text
    if entry.effect == "" then
        if not setting("unknown_tooltips", true) then return nil end
        text = "Aura: unconfirmed"
    else
        text = "Aura: " .. namesFor(entry)
        if entry.colour ~= "" then text = text .. " " .. entry.colour end
    end
    if entry.fish ~= "" then text = text .. " | Koi: " .. entry.fish end
    return text
end

CommandRegister("auracheck", "Open Aura Checker")
function OnCommand_auracheck(args)
    open(true)
end

CommandRegister("auratarget", "Find owned Koi for an aura effect")
function OnCommand_auratarget(args)
    local query = normal(args)
    if query == "" then
        open(false)
        if world then choose("target") end
        return
    end
    for index, effect in ipairs(effects) do
        if query == normal(effect[1]) or query == normal(effect[2]) or
            (effect[1] == "wisp" and query == "wisp") then
            targetIndex = index
            open(false)
            if world then choose("target") end
            return
        end
    end
    NoticeShow("Unknown aura. Open Target and use Prev / Next.", 3)
end

TimerEvery(0.1, refresh)
