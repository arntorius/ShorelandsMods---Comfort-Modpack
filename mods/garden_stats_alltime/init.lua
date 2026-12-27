local plants
local home = false
local lastTime = TimeGetSeconds()
local lastRain
local infoCache = {}
local learned = DataLoad("growth_samples_v2", {})
if type(learned) ~= "table" then learned = {} end
local bounds = {}
local growthMode = "auto"
local lastComparison
local lastTrip
local departure
local forecast
local pulseStats = DataLoad("rain_pulse_stats_v2", { wet = 13, trials = 28 })
if type(pulseStats) ~= "table" or type(pulseStats.wet) ~= "number" or
    type(pulseStats.trials) ~= "number" or pulseStats.trials <= 0 or
    pulseStats.wet < 0 or pulseStats.wet > pulseStats.trials then
    pulseStats = { wet = 13, trials = 28 }
end
local rainRate = math.max(0.05, math.min(0.95, pulseStats.wet / pulseStats.trials))
local homePulse
local lastHud
local lastAnchor
local hudVisible = false
local pendingReturn
local returnDelay = 15
local recording = false
local trace = {}
local traceBytes = 0
local traceLast
local traceStart
local traceFull = false

local function stageKey(p)
    return tostring(p.id) .. ":" .. tostring(p.stage)
end

local function cropTime(id)
    if infoCache[id] == nil then
        local info = CropGetInfo(id)
        if info and tonumber(info.growth_time) and tonumber(info.growth_time) > 0 then
            infoCache[id] = tonumber(info.growth_time)
        end
    end
    return infoCache[id]
end

local function sampleDuration(p)
    local samples = learned[stageKey(p)]
    if type(samples) ~= "table" or #samples == 0 then return nil end
    local sorted = {}
    for _, seconds in ipairs(samples) do
        if type(seconds) == "number" and seconds > 0 then table.insert(sorted, seconds) end
    end
    if #sorted == 0 then return nil end
    table.sort(sorted)
    return sorted[math.ceil(#sorted * 0.75)]
end

local function cropLearnedDuration(p)
    local times = {}
    for stage = 1, p.stages - 1 do
        local seconds = sampleDuration({ id = p.id, stage = stage })
        if seconds then table.insert(times, seconds) end
    end
    if #times == 0 then return nil end
    table.sort(times)
    return times[math.ceil(#times * 0.75)]
end

local function duration(p)
    local base = p.growthTime
    if not base or base <= 0 or p.stages <= 1 then return nil end
    if growthMode == "total" then return base / (p.stages - 1) end
    if growthMode == "stage" then return base end
    local observed = sampleDuration(p) or cropLearnedDuration(p)
    local estimate = observed or base / (p.stages - 1)
    local bound = bounds[stageKey(p)] or 0
    if bound > estimate then
        return bound + math.max(2, estimate * 0.25)
    end
    return math.max(estimate, bound + 2)
end

local function observeDuration(p, elapsed)
    if elapsed < 5 or elapsed > 7200 then return end
    local key = stageKey(p)
    local samples = learned[key]
    if type(samples) ~= "table" then samples = {}; learned[key] = samples end
    table.insert(samples, math.floor(elapsed * 10 + 0.5) / 10)
    if #samples > 8 then table.remove(samples, 1) end
    DataSave("growth_samples_v2", learned)
end

local function readPlants(crops)
    local list = {}
    for _, crop in ipairs(crops) do
        local id = tonumber(crop.crop) or 0
        local stage = tonumber(crop.stage) or 1
        table.insert(list, {
            id = id, name = crop.name or tostring(id), stage = stage,
            stages = tonumber(crop.stages) or stage,
            watered = crop.watered == true, ready = crop.ready == true,
            count = 1, elapsed = 0, known = false, uninterrupted = false,
            growthTime = cropTime(id)
        })
    end
    return list
end

local function byCrop(list)
    local ids = {}
    for _, p in ipairs(list or {}) do
        if not ids[p.id] then ids[p.id] = {} end
        table.insert(ids[p.id], p)
    end
    return ids
end

local function stageCounts(list)
    local counts = {}
    for _, p in ipairs(list) do counts[p.stage] = (counts[p.stage] or 0) + 1 end
    return counts
end

local function sameCropStates(crops, previous)
    if not previous or #crops ~= #previous then return false end
    local groups = {}
    for _, old in ipairs(previous) do
        local key = stageKey(old) .. (old.ready and "R" or (old.watered and "W" or "D"))
        groups[key] = (groups[key] or 0) + 1
    end
    for _, crop in ipairs(crops) do
        local key = tostring(tonumber(crop.crop) or 0) .. ":" .. tostring(tonumber(crop.stage) or 1) ..
            (crop.ready == true and "R" or (crop.watered == true and "W" or "D"))
        local n = groups[key] or 0
        if n <= 0 then return false end
        groups[key] = n - 1
    end
    return true
end

local function matchPlants(crops, previous, dt, continuous)
    if continuous and sameCropStates(crops, previous) then
        for _, p in ipairs(previous) do
            if p.watered and not p.ready then
                p.elapsed = p.elapsed + dt
                if p.uninterrupted or not p.known then
                    local key = stageKey(p)
                    if p.elapsed > (bounds[key] or 0) then bounds[key] = p.elapsed end
                end
            end
        end
        return previous
    end
    local nextPlants = readPlants(crops)
    if not previous or not continuous then return nextPlants end

    local before, after = byCrop(previous), byCrop(nextPlants)
    local durationSeen = {}

    for id, new in pairs(after) do
        local old = before[id] or {}
        local used, matched = {}, {}
        local maxStage = 1
        for _, p in ipairs(old) do maxStage = math.max(maxStage, p.stages) end
        for _, p in ipairs(new) do maxStage = math.max(maxStage, p.stages) end

        local a, b = stageCounts(old), stageCounts(new)
        local flow = {}
        local valid = #old == #new
        local cumulative = 0

        for stage = 1, maxStage do
            cumulative = cumulative + (a[stage] or 0) - (b[stage] or 0)
            flow[stage] = cumulative
            if cumulative < 0 or cumulative > (a[stage] or 0) then valid = false end
        end
        if cumulative ~= 0 then valid = false end

        table.sort(old, function(x, y)
            if x.watered ~= y.watered then return x.watered end
            return x.elapsed > y.elapsed
        end)

        local function findNew(stage, wet)
            for i, p in ipairs(new) do
                if not matched[i] and p.stage == stage and (wet == nil or p.watered == wet) then
                    return i
                end
            end
        end

        -- Match unchanged plants first, reserving the oldest possible plants for observed growth.
        if valid then
            local moving = {}
            for i, p in ipairs(old) do
                local n = flow[p.stage] or 0
                if n > 0 and not p.ready then
                    moving[i] = true
                    flow[p.stage] = n - 1
                end
            end

            for i, p in ipairs(old) do
                if not moving[i] then
                    local j = findNew(p.stage, p.watered)
                    if j then
                        matched[j] = i
                        used[i] = true
                    end
                end
            end
            for i, p in ipairs(old) do
                if not moving[i] and not used[i] then
                    local j = findNew(p.stage, nil)
                    if j then matched[j] = i; used[i] = true end
                end
            end

            for i, p in ipairs(old) do
                if moving[i] then
                    local j = findNew(p.stage + 1, nil)
                    if j then
                        local q = new[j]
                        matched[j] = -i
                        used[i] = true
                        q.known = true
                        q.uninterrupted = true
                        local key = stageKey(p)
                        -- Only learn from a complete, continuously observed wet stage.
                        -- A cohort contributes at most one sample per observed transition.
                        if p.known and p.uninterrupted and p.watered and not durationSeen[key] then
                            observeDuration(p, p.elapsed + dt)
                            durationSeen[key] = true
                        end
                    else
                        valid = false
                    end
                end
            end
        end

        if not valid then
            matched, used = {}, {}
            for _, p in ipairs(new) do
                p.elapsed = 0; p.known = false; p.uninterrupted = false
            end
        end

        for i, p in ipairs(old) do
            if not used[i] then
                local j = findNew(p.stage, p.watered)
                if j then matched[j] = i; used[i] = true end
            end
        end
        for i, p in ipairs(old) do
            if not used[i] then
                local j = findNew(p.stage, nil)
                if j then matched[j] = i; used[i] = true end
            end
        end

        for j, p in ipairs(new) do
            local index = matched[j]
            if index and index > 0 then
                local last = old[index]
                p.known = last.known
                p.elapsed = last.elapsed
                p.uninterrupted = last.uninterrupted

                if last.watered and p.watered and not p.ready then
                    p.elapsed = p.elapsed + dt
                    if p.uninterrupted or not p.known then
                        local key = stageKey(p)
                        if p.elapsed > (bounds[key] or 0) then bounds[key] = p.elapsed end
                    end
                elseif last.watered and not p.watered and p.elapsed > 0 then
                    p.uninterrupted = false
                elseif not last.watered and p.watered and p.known and p.elapsed == 0 then
                    p.uninterrupted = true
                end
            elseif not index and #new > #old and p.stage == 1 then
                p.known = true
                p.uninterrupted = true
            end
        end
    end

    return nextPlants
end

local function counts(list)
    local ready, planted, dry = 0, 0, 0
    local kinds, byName = {}, {}
    for _, p in ipairs(list or {}) do
        if not byName[p.name] then
            byName[p.name] = { name = p.name, ready = 0, planted = 0, dry = 0 }
            table.insert(kinds, byName[p.name])
        end
        local kind = byName[p.name]
        planted = planted + 1; kind.planted = kind.planted + 1
        if p.ready then
            ready = ready + 1; kind.ready = kind.ready + 1
        elseif not p.watered then
            dry = dry + 1; kind.dry = kind.dry + 1
        end
    end
    table.sort(kinds, function(a,b)
        return a.planted > b.planted or (a.planted == b.planted and a.name < b.name)
    end)
    return ready, planted, dry, kinds
end

local function describe(kind)
    local text = kind.name .. " " .. kind.ready .. " of " .. kind.planted .. " ready"
    if kind.dry > 0 then text = text .. ", " .. kind.dry .. " dry" end
    return text
end

local function histogram(list)
    local byName, names = {}, {}
    for _, p in ipairs(list or {}) do
        if not byName[p.name] then
            byName[p.name] = {}
            table.insert(names, p.name)
        end
        local stages = byName[p.name]
        stages[p.stage] = (stages[p.stage] or 0) + 1
    end
    table.sort(names)
    local parts = {}
    for _, name in ipairs(names) do
        local stageText = {}
        for stage = 1, 20 do
            local count = byName[name][stage]
            if count then table.insert(stageText, "S" .. stage .. "=" .. count) end
        end
        table.insert(parts, name .. " " .. table.concat(stageText, ","))
    end
    return table.concat(parts, "; ")
end

local function startForecast(list)
    local result = {}
    local timesById = {}
    for _, p in ipairs(list) do
        local times = timesById[p.id]
        if not times then
            times = {}
            for stage = 1, p.stages - 1 do
                times[stage] = duration({ id = p.id, stage = stage, stages = p.stages,
                    growthTime = p.growthTime })
            end
            timesById[p.id] = times
        end
        table.insert(result, {
            id = p.id, name = p.name, stages = p.stages, initial = p.stage,
            times = times,
            states = { { stage = p.stage, wet = p.watered, elapsed = p.elapsed, weight = 1 } }
        })
    end
    return result
end

local function mergeStates(states)
    local merged, lookup = {}, {}
    for _, s in ipairs(states) do
        if s.weight > 0 then
            local key = tostring(s.stage) .. ":" .. (s.wet and tostring(s.elapsed) or "dry")
            local old = lookup[key]
            if old then
                old.weight = old.weight + s.weight
            else
                lookup[key] = s
                table.insert(merged, s)
            end
        end
    end
    return merged
end

local function rainPulse(list)
    for _, p in ipairs(list or {}) do
        local nextStates = {}
        for _, s in ipairs(p.states) do
            if s.stage < p.stages and not s.wet then
                local weight = s.weight
                table.insert(nextStates, { stage = s.stage, wet = true,
                    elapsed = s.elapsed, weight = weight * rainRate })
                s.weight = weight * (1 - rainRate)
            end
            table.insert(nextStates, s)
        end
        p.states = mergeStates(nextStates)
    end
end

local function advanceForecast(dt)
    if dt <= 0 then return end
    for _, p in ipairs(forecast or {}) do
        local changed = false
        for _, s in ipairs(p.states) do
            if s.wet and s.stage < p.stages then
                s.elapsed = s.elapsed + dt
                local seconds = p.times[s.stage]
                while seconds and s.elapsed >= seconds and s.wet and s.stage < p.stages do
                    s.elapsed = s.elapsed - seconds
                    s.stage = s.stage + 1
                    changed = true
                    s.wet = false
                    s.elapsed = 0
                    seconds = p.times[s.stage]
                end
            end
        end
        if changed then p.states = mergeStates(p.states) end
    end
end

local function rounded(x) return math.floor(x + 0.5) end

local function forecastCounts()
    local ready, planted, dry = 0, 0, 0
    local kinds, lookup = {}, {}
    for _, p in ipairs(forecast or {}) do
        local k = lookup[p.id]
        if not k then
            k = { id = p.id, name = p.name, ready = 0, planted = 0, dry = 0 }
            lookup[p.id] = k
            table.insert(kinds, k)
        end
        k.planted = k.planted + 1
        planted = planted + 1
        for _, s in ipairs(p.states) do
            if s.stage >= p.stages then
                k.ready = k.ready + s.weight
                ready = ready + s.weight
            elseif not s.wet then
                k.dry = k.dry + s.weight
                dry = dry + s.weight
            end
        end
    end
    ready = rounded(ready)
    dry = math.min(planted - ready, rounded(dry))
    local function allocate(field, target)
        local remaining = target
        for _, k in ipairs(kinds) do
            local value = k[field]
            local limit = field == "dry" and k.planted - k.ready or k.planted
            k[field] = math.min(limit, math.floor(value + 0.0000001))
            k.remainder = value - k[field]
            remaining = remaining - k[field]
        end
        table.sort(kinds, function(a,b)
            if a.remainder == b.remainder then return a.id < b.id end
            return a.remainder > b.remainder
        end)
        while remaining > 0 do
            local added = false
            for _, k in ipairs(kinds) do
                local limit = field == "dry" and k.planted - k.ready or k.planted
                if remaining > 0 and k[field] < limit then
                    k[field] = k[field] + 1
                    remaining = remaining - 1
                    added = true
                end
            end
            if not added then break end
        end
    end
    allocate("ready", ready)
    allocate("dry", dry)
    table.sort(kinds, function(a,b)
        return a.planted > b.planted or (a.planted == b.planted and a.name < b.name)
    end)
    return ready, planted, dry, kinds
end


local function currentCounts()
    if not home and forecast then return forecastCounts() end
    return counts(plants)
end

local function forecastHistogram()
    local names, groups = {}, {}
    for _, p in ipairs(forecast or {}) do
        if not groups[p.name] then
            groups[p.name] = {}
            names[#names + 1] = p.name
        end
        local group = groups[p.name]
        for _, s in ipairs(p.states) do
            group[s.stage] = (group[s.stage] or 0) + s.weight
        end
    end
    table.sort(names)
    local parts = {}
    for _, name in ipairs(names) do
        local stages = {}
        for stage = 1, 20 do
            local weight = groups[name][stage]
            if weight and weight >= 0.05 then
                stages[#stages + 1] = string.format("S%d=%.1f", stage, weight)
            end
        end
        parts[#parts + 1] = name .. " " .. table.concat(stages, ",")
    end
    return table.concat(parts, "; ")
end

local function wetGroups(list)
    local groups = {}
    for _, p in ipairs(list or {}) do
        if not p.ready then
            local key = stageKey(p)
            local g = groups[key] or { n = 0, wet = 0 }
            groups[key] = g
            g.n = g.n + 1
            if p.watered then g.wet = g.wet + 1 end
        end
    end
    return groups
end

local function finishHomePulse()
    local pulse = homePulse
    homePulse = nil
    if not pulse or not pulse.after or pulse.observed < 1 then return end
    local wet, trials = 0, 0
    for key, before in pairs(pulse.before) do
        local after = pulse.after[key]
        if after and before.n == after.n and after.wet >= before.wet then
            local dry = before.n - before.wet
            trials = trials + dry
            wet = wet + after.wet - before.wet
        end
    end
    if trials == 0 then return end
    pulseStats.wet = pulseStats.wet + wet
    pulseStats.trials = pulseStats.trials + trials
    rainRate = math.max(0.05, math.min(0.95, pulseStats.wet / pulseStats.trials))
    DataSave("rain_pulse_stats_v2", pulseStats)
end

local function observeHomePulse(now, rain, actual)
    if home and plants and not pendingReturn and lastRain == false and rain == true then
        homePulse = { time = now, before = wetGroups(plants), observed = 0 }
    end
    if not homePulse then return end
    if rain ~= true then finishHomePulse(); return end
    homePulse.after = wetGroups(actual)
    homePulse.observed = now - homePulse.time
    if homePulse.observed >= 3 then finishHomePulse() end
end

local function rainStart(now)
    if not departure then return end
    if #departure.windows < 24 then
        local window = { at = math.max(0, now - departure.time), seconds = 0 }
        table.insert(departure.windows, window)
        departure.activeWindow = window
    else
        departure.activeWindow = nil
    end
end

local function advanceAway(dt, raining)
    advanceForecast(dt)
    if departure and raining then
        departure.rain = departure.rain + dt
        if departure.activeWindow then
            departure.activeWindow.seconds = departure.activeWindow.seconds + dt
        end
    end
end

local function rainWindows(trip)
    local parts = {}
    for i, window in ipairs(trip.windows) do
        parts[i] = "+" .. math.floor(window.at) .. "s:" .. math.floor(window.seconds) .. "s"
    end
    if #parts == 0 then return "none" end
    if #parts >= 24 then table.insert(parts, "...") end
    return table.concat(parts, ", ")
end

local function wetHistogram(list)
    local totals, names = {}, {}
    for _, p in ipairs(list or {}) do
        if not p.ready then
            local t = totals[p.name]
            if not t then
                t = { wet = 0, dry = 0 }
                totals[p.name] = t
                table.insert(names, p.name)
            end
            if p.watered then t.wet = t.wet + 1 else t.dry = t.dry + 1 end
        end
    end
    table.sort(names)
    local parts = {}
    for _, name in ipairs(names) do
        local t = totals[name]
        table.insert(parts, name .. " " .. t.wet .. "W/" .. t.dry .. "D")
    end
    return #parts > 0 and table.concat(parts, "; ") or "none"
end

local function detailedState(list)
    local totals, keys = {}, {}
    for _, p in ipairs(list or {}) do
        local key = p.name .. " S" .. p.stage .. (p.ready and "R" or (p.watered and "W" or "D"))
        if not totals[key] then
            totals[key] = 0
            keys[#keys + 1] = key
        end
        totals[key] = totals[key] + 1
    end
    table.sort(keys)
    local parts = {}
    for i, key in ipairs(keys) do parts[i] = key .. "=" .. totals[key] end
    return #parts > 0 and table.concat(parts, "; ") or "empty"
end

local function totalsText(list)
    local r, n, d = counts(list)
    return r .. "/" .. n .. " ready, " .. d .. " dry"
end

local function traceState(now, rain, crops)
    if not recording or traceFull then return end
    local text = (crops ~= nil and "HOME" or "AWAY") ..
        " | rain=" .. tostring(rain)
    if crops ~= nil then text = text .. " | " .. detailedState(readPlants(crops)) end
    if text == traceLast then return end
    traceLast = text
    local line = string.format("+%.1fs | %s", now - traceStart, text)
    if traceBytes + #line + 1 > 48000 then
        traceFull = true
        trace[#trace + 1] = "Log limit reached"
        return
    end
    trace[#trace + 1] = line
    traceBytes = traceBytes + #line + 1
end

local function exportTrace()
    if #trace == 0 then return false end
    return ExportText("garden_observation", table.concat(trace, "\n"))
end

local function observeReturn(now, rain, actual)
    local p = pendingReturn
    if not p then return end
    local elapsed = now - p.time
    local sig = detailedState(actual)
    local rr, nn, dd = counts(actual)
    local sum, byId = 0, {}
    for _, plant in ipairs(actual) do
        sum = sum + plant.stage
        local v = byId[plant.id] or { n = 0, stage = 0 }
        v.n = v.n + 1; v.stage = v.stage + plant.stage
        byId[plant.id] = v
    end
    if rain ~= p.rain or nn ~= p.initialCount or sum < p.lastStageSum then p.changed = true end
    for id, prev in pairs(p.lastById) do
        local v = byId[id]
        if not v or v.n ~= prev.n or v.stage < prev.stage then p.changed = true end
    end
    for id in pairs(byId) do
        if not p.lastById[id] then p.changed = true end
    end
    p.lastById, p.lastStageSum = byId, sum
    if sig ~= p.signature then
        p.signature = sig
        p.samples[#p.samples + 1] = string.format("+%.1fs %s", elapsed, totalsText(actual))
        if #p.samples > 12 then table.remove(p.samples, 2) end
    end
    lastTrip.actual = histogram(actual)
    lastTrip.actualWet = wetHistogram(actual)
    lastTrip.returnSamples = p.samples
    lastTrip.returnElapsed = elapsed
    lastTrip.returnChanged = p.changed
    lastComparison = "Predicted " .. p.predicted .. "; first " .. p.first ..
        "; after " .. math.floor(elapsed) .. "s " .. totalsText(actual)
    if elapsed >= returnDelay then
        lastTrip.returnSettled = true
        pendingReturn = nil
    end
end

local function refresh(inWorld)
    if not inWorld or not ModSettingGet("show_hud") then
        if hudVisible then HudShow("garden", false); hudVisible = false end
        lastHud = nil; return
    end
    local lines
    if not plants then
        lines = { "Garden: visit your island" }
    else
        local ready, planted, dry, kinds = currentCounts()
        lines = { (home and "Garden: " or "Garden (est.): ") .. ready .. " of " .. planted .. " ready" }
        if ModSettingGet("show_kinds") then
            for _, kind in ipairs(kinds) do table.insert(lines, describe(kind)) end
        end
    end
    local text, anchor = table.concat(lines, "\n"), ModSettingGet("corner")
    if text ~= lastHud or anchor ~= lastAnchor then
        HudText("garden", text, { anchor = anchor, color = "#d8e8c0", plate = true, draggable = true })
        lastHud, lastAnchor = text, anchor
    end
    if not hudVisible then HudShow("garden", true); hudVisible = true end
end

local function update()
    local now = TimeGetSeconds()
    local dt = math.max(0, now - lastTime)
    local rain = WeatherIsRaining()
    local crops = rain ~= nil and CropGetPlanted() or nil

    traceState(now, rain, crops)
    if rain == nil then
        homePulse = nil
        if pendingReturn then
            lastTrip.returnChanged = true
            pendingReturn = nil
        end
        lastTime = now; lastRain = nil
        if departure then departure.incomplete = true end
        refresh(false)
        return
    end

    local continuous = lastRain ~= nil and dt <= 3
    if lastRain == nil then dt = 0 end
    if departure and dt > 10 then departure.incomplete = true end

    if crops ~= nil then
        if homePulse or (home and not pendingReturn and lastRain == false and rain == true) then
            observeHomePulse(now, rain, readPlants(crops))
        end
        if not home and plants then
            if departure and lastRain ~= nil then
                advanceAway(dt, lastRain == true)
                if lastRain == false and rain == true then rainPulse(forecast) end
            end
            local ready, planted, dry = forecastCounts()
            local predictedText = ready .. "/" .. planted .. " ready, " .. dry .. " dry"
            local actual = readPlants(crops)
            local ar, ap, ad = counts(actual)
            if departure then
                lastTrip = {
                    away = now - departure.time, rain = departure.rain,
                    starts = departure.starts, startDry = departure.dry,
                    startedRaining = departure.startedRaining,
                    start = departure.stages, predicted = forecastHistogram(), actual = histogram(actual),
                    rate = departure.rate,
                    windows = departure.windows, incomplete = departure.incomplete,
                    startWet = departure.startWet, predictedWet = tostring(dry) .. " expected dry",
                    actualWet = wetHistogram(actual)
                }
                local sum, byId = 0, {}
                for _, plant in ipairs(actual) do
                    sum = sum + plant.stage
                    local v = byId[plant.id] or { n = 0, stage = 0 }
                    v.n = v.n + 1; v.stage = v.stage + plant.stage
                    byId[plant.id] = v
                end
                pendingReturn = {
                    time = now, rain = rain, initialCount = ap, lastStageSum = sum, lastById = byId,
                    predicted = predictedText, first = totalsText(actual),
                    signature = detailedState(actual), samples = { "+0s " .. totalsText(actual) }
                }
                observeReturn(now, rain, actual)
            end
            plants = actual
            departure = nil
            forecast = nil
        elseif pendingReturn then
            local actual = readPlants(crops)
            observeReturn(now, rain, actual)
            plants = actual
        else
            plants = matchPlants(crops, plants, dt, continuous and home)
        end
        home = true
    else
        if home and plants then
            if homePulse then finishHomePulse() end
            if pendingReturn then
                lastTrip.returnChanged = true
                pendingReturn = nil
            end
            local _, _, dry = counts(plants)
            forecast = startForecast(plants)
            departure = {
                time = now, rain = 0, starts = 0, dry = dry, rate = rainRate,
                startedRaining = lastRain == true and rain == true, stages = histogram(plants),
                startWet = wetHistogram(plants), windows = {}
            }
            if rain == true then
                if lastRain == false then
                    departure.starts = 1
                    rainPulse(forecast)
                end
                rainStart(now)
            end
        elseif departure then
            if lastRain ~= nil then advanceAway(dt, lastRain == true) end
            if rain == true and lastRain ~= true then
                if lastRain == false then
                    departure.starts = departure.starts + 1
                    rainPulse(forecast)
                else
                    departure.incomplete = true
                end
                rainStart(now)
            elseif rain == false then
                departure.activeWindow = nil
            end
        end
        home = false
    end

    lastTime, lastRain = now, rain
    refresh(true)
end

function OnCropsChanged() update() end
function OnRainChanged(raining) update() end
function OnPlayerReady() update() end
function OnSettingChanged(id, value) update() end

function OnCropsRipened(crops)
    if not ModSettingGet("notices") then return end
    local names, ready = {}, {}
    for _, crop in ipairs(crops) do
        if ready[crop.name] == nil then ready[crop.name] = 0; table.insert(names, crop.name) end
        ready[crop.name] = ready[crop.name] + 1
    end
    local parts = {}
    for _, name in ipairs(names) do table.insert(parts, ready[name] .. " " .. name) end
    if #parts > 0 then NoticeShow("Ready to harvest: " .. table.concat(parts, ", ")) end
end

CommandRegister("garden", "Show garden totals and crops")
function OnCommand_garden(args)
    update()
    if not plants then GamePrint("Visit your island to load your garden."); return end
    local ready, planted, dry, kinds = currentCounts()
    GamePrint((home and "Garden: " or "Garden (estimated): ") .. ready .. " of " .. planted .. " ready, " .. dry .. " dry")
    for _, kind in ipairs(kinds) do GamePrint(describe(kind)) end
end

CommandRegister("gardencheck", "Compare prediction with the last island visit")
function OnCommand_gardencheck(args)
    update()
    if lastComparison then GamePrint(lastComparison) end
    if lastTrip then
        local rainText = math.floor(lastTrip.rain) .. "s / " .. lastTrip.starts .. " starts"
        if lastTrip.startedRaining then rainText = rainText .. " (+ ongoing)" end
        GamePrint("Away " .. math.floor(lastTrip.away) .. "s; rain " .. rainText ..
            " | Start dry " .. lastTrip.startDry .. ": " .. lastTrip.start)
        GamePrint("Expected stages: " .. lastTrip.predicted .. " | Actual: " .. lastTrip.actual)
        GamePrint("Rain pulse factor: " .. rounded(lastTrip.rate * 100) .. "%")
        GamePrint("Rain windows: " .. rainWindows(lastTrip) ..
            (lastTrip.incomplete and " (weather log incomplete)" or ""))
        GamePrint("Water at departure: " .. lastTrip.startWet)
        GamePrint("Water est.: " .. lastTrip.predictedWet .. " | Actual: " .. lastTrip.actualWet)
        if lastTrip.returnSamples then
            GamePrint("Return: " .. table.concat(lastTrip.returnSamples, " | "))
            if pendingReturn then
                GamePrint("Return observation running (" .. math.ceil(returnDelay - lastTrip.returnElapsed) .. "s left)")
            elseif not lastTrip.returnSettled or lastTrip.returnChanged then
                GamePrint("Return comparison may be affected by crop, weather or zone changes.")
            end
        end
    else
        GamePrint("Leave and return to your island for a comparison.")
    end
end

CommandRegister("gardenlearn", "Show learned crop stage times")
function OnCommand_gardenlearn(args)
    update()
    GamePrint("Growth: " .. growthMode .. "; Water: stage; Rain pulse: " ..
        rounded(rainRate * 100) .. "% (" .. pulseStats.wet .. "/" .. pulseStats.trials .. ")")
    local ids = byCrop(plants)
    for _, list in pairs(ids) do
        local p = list[1]
        local times = {}
        for stage = 1, p.stages - 1 do
            local q = { id = p.id, stage = stage, stages = p.stages, growthTime = p.growthTime }
            local learnedTime = sampleDuration(q)
            local modeled = math.floor((duration(q) or 0) + 0.5)
            if learnedTime then
                table.insert(times, "S" .. stage .. "=" .. math.floor(learnedTime + 0.5) .. "s* (est " .. modeled .. "s)")
            else
                table.insert(times, "S" .. stage .. "=" .. modeled .. "s")
            end
        end
        GamePrint(p.name .. " (API " .. tostring(p.growthTime or "?") .. "s): " .. table.concat(times, ", "))
    end
end

CommandRegister("gardenmode", "Set growth interpretation: auto, stage, total")
function OnCommand_gardenmode(args)
    update()
    if not home then GamePrint("Change the growth mode on your island."); return end
    if args ~= "auto" and args ~= "stage" and args ~= "total" then
        GamePrint("Use /gardenmode auto|stage|total"); return
    end
    growthMode = args
    GamePrint("Growth: " .. growthMode)
end

CommandRegister("gardenobserve", "Start or stop detailed garden logging")
function OnCommand_gardenobserve(args)
    if recording then
        update()
        recording = false
        GamePrint(exportTrace() and "Garden logging stopped; garden_observation.txt saved." or "Garden log could not be exported.")
        return
    end
    trace = {}
    traceBytes = 0
    traceLast = nil
    traceFull = false
    traceStart = TimeGetSeconds()
    recording = true
    update()
    GamePrint("Garden logging started. Use /gardenobserve again to stop and save.")
end

CommandRegister("gardenlog", "Export detailed garden observation")
function OnCommand_gardenlog(args)
    update()
    GamePrint(exportTrace() and "garden_observation.txt saved." or "No garden observation to export.")
end

function OnModUnload()
    if recording then exportTrace() end
end

TimerEvery(1, update)
update()
