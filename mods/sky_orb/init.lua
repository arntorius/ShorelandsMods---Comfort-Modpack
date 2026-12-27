local frames = 24
local half = frames / 2
local dayLength = 720
local nightLength = 180
local segment
local segmentStart
local previousLight
local missingSince
local direction = 1
local current
local lastPath
local lastAnchor
local lastOrbX
local lastOrbY
local visible = false
local infoVisible = false
local lastInfo
local lastInfoAnchor
local lastInfoX
local lastInfoY
local lastInfoPlate

local cfg = {}
local settingsDirty = true
local environmentDirty = true
local infoDirty = true
local cachedWeather, cachedFireflies
local nextEnvRead = 0
local nextInfoRead = 0
local nextIconRetry = 0
local pendingPath
local pendingReady = false
local pendingDeadline = 0
local pendingVersion = 0

local function clearPending()
    pendingVersion = pendingVersion + 1
    pendingPath = nil
    pendingReady = false
end

local function preload(path, now)
    if not HudIcon("sky_orb_preload", path, { plate = false, draggable = false }) then
        nextIconRetry = now + 2
        return false
    end
    HudShow("sky_orb_preload", false)
    pendingVersion = pendingVersion + 1
    local version = pendingVersion
    pendingPath = path
    pendingReady = false
    pendingDeadline = now + 0.2
    TimerAfter(0.2, function()
        if version == pendingVersion then pendingReady = true end
    end)
    return true
end

local function readSettings()
    cfg.show_hud = ModSettingGet("show_hud") ~= false
    cfg.show_orb_icon = ModSettingGet("show_orb_icon") ~= false
    cfg.show_weather = ModSettingGet("show_weather") ~= false
    cfg.show_timer = ModSettingGet("show_timer") == true
    cfg.show_condition = ModSettingGet("show_condition") == true
    cfg.show_fireflies = ModSettingGet("show_fireflies") == true
    cfg.time_mode = ModSettingGet("time_mode")
    cfg.size = ({ ["1"] = 24, ["2"] = 32, ["3"] = 44 })[tostring(ModSettingGet("size"))] or 44
    cfg.anchor = ModSettingGet("corner") or "top_left"
    cfg.x = tonumber(ModSettingGet("top_left_x")) or 6
    cfg.y = tonumber(ModSettingGet("top_left_y")) or 32
    cfg.editing = ModSettingGet("position_info") == true
    settingsDirty = false
    infoDirty = true
    environmentDirty = true
end

local function hideInfo()
    if infoVisible then HudShow("sky_orb_info", false) end
    infoVisible = false
end

local function hide()
    if pendingPath then clearPending() end
    if visible then HudShow("sky_orb", false) end
    visible = false
    current = nil
    hideInfo()
end

local function getDuration(which)
    if which == "day" then return dayLength end
    return nightLength
end

local function observe(light, now)
    local which = light >= 0.7 and "day" or "night"
    if segment == nil then
        segment = which
        infoDirty = true
    elseif segment ~= which then
        segment = which
        segmentStart = now
        infoDirty = true
    end

    if not segmentStart and light ~= previousLight then
        local state = DayStateGet()
        if state == "to_night" then
            direction = 1
        elseif state == "to_day" then
            direction = -1
        elseif previousLight then
            if light < previousLight - 0.0001 then direction = 1 end
            if light > previousLight + 0.0001 then direction = -1 end
        end
    end
    previousLight = light
end

local function livePhase(light, now)
    local duration = getDuration(segment)
    if segmentStart and duration then
        local progress = math.max(0, math.min(1, (now - segmentStart) / duration))
        local start = segment == "day" and frames * 0.75 or frames * 0.25
        return (start + progress * half) % frames
    end

    local night = math.max(0, math.min(1, (1 - light) / 0.6))
    if direction == -1 then
        return (frames - night * half) % frames
    end
    return night * half
end

local function orbSize()
    return cfg.size
end

local function layout()
    if cfg.anchor ~= "top_left" then return cfg.anchor end
    return cfg.anchor, cfg.x, cfg.y
end

local function draw(phase, weather, now)
    if not cfg.show_orb_icon then
        if pendingPath then clearPending() end
        if visible then
            HudShow("sky_orb", false)
            visible = false
            return true
        end
        return false
    end
    if not cfg.show_weather then weather = "clear" end
    if weather ~= "rain" and weather ~= "snow" then weather = "clear" end

    if current == nil then
        current = phase
    else
        local difference = (phase - current + half) % frames - half
        if difference == -half then difference = half end
        if math.abs(difference) <= 1.5 then
            current = phase
        else
            current = (current + (difference > 0 and 1.5 or -1.5)) % frames
        end
    end

    local frame = math.floor(current + 0.5) % frames
    local size = orbSize()
    local path = string.format("files/%s_%d_%02d.png", weather, size, frame)
    local anchor, x, y = layout()
    local positionChanged = anchor ~= lastAnchor or x ~= lastOrbX or y ~= lastOrbY

    if lastOrbX ~= nil and x == nil then
        HudRemove("sky_orb")
        visible = false
        lastPath = nil
        lastOrbX, lastOrbY = nil, nil
    end

    if path ~= lastPath or positionChanged or not visible then
        if now < nextIconRetry then return false end
        if pendingPath and (pendingReady or now >= pendingDeadline) then
            local readyPath = pendingPath
            clearPending()
            if HudIcon("sky_orb", readyPath, { anchor = anchor, x = x, y = y, size = 1,
                plate = false, draggable = false }) then
                lastPath = readyPath
                lastAnchor = anchor
                lastOrbX, lastOrbY = x, y
                HudShow("sky_orb", true)
                visible = true
                nextIconRetry = 0
            else
                nextIconRetry = now + 2
            end
            return true
        end
        if not pendingPath then return preload(path, now) end
        return false
    end
    if pendingPath then clearPending() end
    return false
end

local function countdown(now)
    local label = segment == "day" and "Day" or "Night"
    if not segmentStart then return label .. " --:--" end
    local left = math.max(0, math.ceil(getDuration(segment) - (now - segmentStart)))
    return string.format("%s %02d:%02d", label, math.floor(left / 60), left % 60)
end

local function simulatedTime(now, mode)
    if not segmentStart then return "--:--" end
    local progress = math.max(0, math.min(1, (now - segmentStart) / getDuration(segment)))
    local startMinutes = segment == "day" and 360 or 1080
    local elapsedMinutes = math.min(719, math.floor(progress * 720 + 0.000001))
    local minutes = (startMinutes + elapsedMinutes) % 1440
    local hour = math.floor(minutes / 60)
    local minute = minutes % 60

    if mode == "clock12" then
        local period = hour < 12 and "AM" or "PM"
        local hour12 = hour % 12
        if hour12 == 0 then hour12 = 12 end
        return string.format("%d:%02d %s", hour12, minute, period)
    end

    return string.format("%02d:%02d", hour, minute)
end

local function timeText(now)
    local mode = cfg.time_mode
    if mode == "clock24" or mode == "clock12" then
        return simulatedTime(now, mode)
    end
    return countdown(now)
end

local function drawInfo(now, weather)
    local lines = {}

    if cfg.show_timer then
        lines[#lines + 1] = timeText(now)
    end

    if cfg.show_condition then
        local condition = ({ clear = "Clear", rain = "Rain", snow = "Snow" })[weather] or "Unknown"
        lines[#lines + 1] = condition
    end

    if cfg.show_fireflies then
        local out = cachedFireflies
        local event = out == true and "Fireflies" or (out == false and "None" or "Unknown")
        lines[#lines + 1] = "Events: " .. event
    end

    if #lines == 0 then
        hideInfo()
        return
    end

    local text = table.concat(lines, "\n")
    local anchor, x, y = layout()
    local infoX = x and x + (cfg.show_orb_icon and orbSize() + 4 or 0)
    local infoY = y and y + 3
    local editing = cfg.editing

    if lastInfoX ~= nil and infoX == nil then
        HudRemove("sky_orb_info")
        infoVisible = false
        lastInfoAnchor = nil
        lastInfo = nil
    end

    if anchor ~= lastInfoAnchor or infoX ~= lastInfoX or infoY ~= lastInfoY then
        if not HudText("sky_orb_info", text, { anchor = anchor, x = infoX, y = infoY, size = 1,
            color = "#ffffff", plate = editing, draggable = true }) then return end
        lastInfoAnchor = anchor
        lastInfoX, lastInfoY = infoX, infoY
        lastInfoPlate = editing
        lastInfo = text
    elseif editing ~= lastInfoPlate then
        if not HudText("sky_orb_info", text, { plate = editing }) then return end
        lastInfoPlate = editing
        lastInfo = text
    elseif text ~= lastInfo then
        if not HudText("sky_orb_info", text) then return end
        lastInfo = text
    end

    if not infoVisible then
        HudShow("sky_orb_info", true)
        infoVisible = true
    end
end

local function refresh()
    local now = TimeGetSeconds()
    if settingsDirty then readSettings() end

    local light = LightGetLevel()
    if light == nil then
        missingSince = missingSince or now
        hide()
        environmentDirty = true
        infoDirty = true
        return
    end

    if missingSince then
        local which = light >= 0.7 and "day" or "night"
        if now - missingSince > 15 or (segment and segment ~= which) then
            segment = nil
            segmentStart = nil
            previousLight = nil
        end
        missingSince = nil
        environmentDirty = true
        infoDirty = true
    end
    observe(light, now)

    if not cfg.show_hud then
        hide()
        return
    end

    if environmentDirty or now >= nextEnvRead then
        local weather = WeatherGet()
        local fireflies
        if cfg.show_fireflies then fireflies = FirefliesAreOut() end
        if weather ~= cachedWeather or fireflies ~= cachedFireflies then infoDirty = true end
        cachedWeather, cachedFireflies = weather, fireflies
        nextEnvRead = now + 1
        environmentDirty = false
    end

    if draw(livePhase(light, now), cachedWeather, now) then
        return
    end

    if infoDirty or now >= nextInfoRead then
        drawInfo(now, cachedWeather)
        nextInfoRead = now + 1
        infoDirty = false
    end
end

function OnPlayerReady()
    environmentDirty = true
    infoDirty = true
    refresh()
end

function OnSettingChanged(id, value)
    settingsDirty = true
    clearPending()
    nextIconRetry = 0
end

function OnWeatherChanged(weather)
    environmentDirty = true
    refresh()
end

local nextLightRefresh = 0
function OnLightChanged(level)
    if type(level) ~= "number" then return end
    local which = level >= 0.7 and "day" or "night"
    if segmentStart and segment == which then return end
    local now = TimeGetSeconds()
    if segment ~= which or now >= nextLightRefresh then
        nextLightRefresh = now + 0.1
        refresh()
    end
end

function OnFirefliesChanged(out)
    environmentDirty = true
end

TimerEvery(0.1, refresh)
refresh()
