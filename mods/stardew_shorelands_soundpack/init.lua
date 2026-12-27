local defaults = {
    backpack_open = 50,
    backpack_close = 50,
    koi_statue_open = 50,
    koi_statue_close = 50,
    ui_open = 50,
    ui_close = 50,
    item_move = 40,
    item_gained = 70,
    offering_reward = 70,
    offering_sacrifice = 50,
    visitor_arrival = 50,
    ice_break = 60,
    hoe = 50,
    seed_plant = 10,
    harvest = 50,
    cast = 60,
    dropItemInWater = 50,
    reel = 60,
    pullItemFromWater = 50,
    wallet_gain = 70,
    wallet_loss = 60,
    chat = 45,
    whisper = 80,
    spring_day = 35,
    summer_day = 35,
    fall_day = 35,
    winter_day = 35,
    spring_night = 35,
    night_time = 35,
    snowfall = 18,
    rain_loop = 50,
    step_grass = 30,
    step_snow = 30,
    step_sand = 30,
    step_dirt = 30,
    step_tilled = 30,
    step_wood = 30,
    step_stone = 30,
    step_ice = 30,
    step_other = 30,
}

local levels = DataLoad("sound_levels", {})
local muted = DataLoad("sound_mutes", {})
local selected = ModSettingGet("mix_sound") or "backpack_open"
if selected == "pet_statue_open" then
    selected = "koi_statue_open"
elseif selected == "pet_statue_close" then
    selected = "koi_statue_close"
end
if not defaults[selected] then selected = "backpack_open" end
local cooling = {}
local lastStep = {}
local stepSounds = {
    grass = "step_grass",
    snow = "step_snow",
    sand = "step_sand",
    dirt = "step_dirt",
    tilled = "step_tilled",
    wood = "step_wood",
    stone = "step_stone",
    ice = "step_ice",
    other = "step_other",
}
local stepIds = {}
for _, id in pairs(stepSounds) do
    stepIds[id] = true
end

local function showSelection()
    ModSettingSet("mix_active", not muted[selected])
    ModSettingSet("mix_level", levels[selected] or defaults[selected])
end

local mixEnabled, mixMaster, footstepsEnabled, ambienceEnabled, season

local function cacheSettings()
    mixEnabled = ModSettingGet("mix_enabled") ~= false
    mixMaster = ModSettingGet("mix_volume") or 100
    footstepsEnabled = ModSettingGet("footsteps_enabled") ~= false
    ambienceEnabled = ModSettingGet("ambience_enabled") ~= false
    season = ModSettingGet("season") or "winter"
end

cacheSettings()

local function volume(id)
    if muted[id] or not mixEnabled then return 0 end
    return (levels[id] or defaults[id]) * mixMaster / 10000
end

local function playStep(id)
    local level = volume(id)
    if level <= 0 then return end
    local previous = lastStep[id]
    local variant = math.random(1, previous and 2 or 3)
    if previous and variant >= previous then variant = variant + 1 end
    lastStep[id] = variant
    SoundPlay("files/" .. id .. "_" .. tostring(variant) .. ".wav", level)
end

function OnStep(ground)
    if not footstepsEnabled then return end
    playStep(stepSounds[ground] or stepSounds.other)
end

local soundFiles = {
    visitor_arrival = "ping.wav",
    ice_break = "dropItemInWater.wav"
}

local function soundFile(id)
    return "files/" .. (soundFiles[id] or (id .. ".wav"))
end

local function play(id, cooldown)
    local level = volume(id)
    if level <= 0 or cooling[id] then return end
    SoundPlay(soundFile(id), level)
    if cooldown then
        cooling[id] = true
        TimerAfter(cooldown, function() cooling[id] = nil end)
    end
end

local tracks = {
    spring_day = "spring_day.ogg",
    summer_day = "summer_day.ogg",
    fall_day = "fall_day.ogg",
    winter_day = "winter_day.ogg",
    spring_night = "spring_night.ogg",
    night_time = "night_time.ogg",
    rain_loop = "rain.ogg",
    snowfall = "snowfall.ogg"
}

local active = {}
local loopRetry = {}
local lastWorldDay
local sample = nil
local sampleVersion = 0

local function setLoop(channel, id)
    local level = id and volume(id) or 0
    local current = active[channel]
    if level <= 0 then
        loopRetry[channel] = nil
        if current then
            SoundStop(channel)
            active[channel] = nil
        end
        return
    end
    if current and current.id == id and current.level == level then return end
    local now = TimeGetSeconds()
    local retry = loopRetry[channel]
    if retry and retry.id == id and retry.level == level and now < retry.due then return end
    if SoundLoop(channel, "files/" .. tracks[id], level) then
        active[channel] = { id = id, level = level }
        loopRetry[channel] = nil
    else
        if current then SoundStop(channel) end
        active[channel] = nil
        loopRetry[channel] = {id = id, level = level, due = now + 3}
    end
end

local function updateWorld(light, precipitation)
    if light == nil then light = LightGetLevel() end
    if precipitation == nil then precipitation = WeatherGet() end
    local ambience, weather
    if light ~= nil and PlayerGetActivity() ~= nil then
        lastWorldDay = light >= 0.7
        if light < 0.7 then
            ambience = season == "spring" and "spring_night" or "night_time"
        else
            ambience = season .. "_day"
        end
        if precipitation == "snow" or (precipitation == "rain" and season == "winter") then
            weather = "snowfall"
        elseif precipitation == "rain" then
            weather = "rain_loop"
        end
        if not ambienceEnabled then ambience = nil end
    else
        lastWorldDay = nil
    end
    if sample then
        ambience = sample
        weather = nil
    end
    setLoop("pack_weather", weather)
    setLoop("pack_ambience", ambience)
end

local function stopPreview()
    sampleVersion = sampleVersion + 1
    sample = nil
end

local function preview()
    local level = volume(selected)
    if level <= 0 then return end
    if tracks[selected] then
        stopPreview()
        sample = selected
        local version = sampleVersion
        updateWorld()
        TimerAfter(3, function()
            if sampleVersion == version then
                stopPreview()
                updateWorld()
            end
        end)
    elseif stepIds[selected] then
        playStep(selected)
    else
        SoundPlay(soundFile(selected), level)
    end
end

function OnSettingChanged(id, value)
    cacheSettings()
    if id == "mix_play" then
        if value then
            ModSettingSet("mix_play", false)
            preview()
        end
        return
    end
    if id == "mix_sound" and defaults[value] then
        stopPreview()
        selected = value
        showSelection()
    elseif id == "mix_active" then
        muted[selected] = not value
        DataSave("sound_mutes", muted)
    elseif id == "mix_level" then
        levels[selected] = value
        DataSave("sound_levels", levels)
    end
    if id == "season" or id == "ambience_enabled" or id == "mix_enabled" then
        stopPreview()
    end
    updateWorld()
end

function OnWeatherChanged(weather)
    updateWorld(nil, weather)
end

function OnLightChanged(level)
    if level == nil or lastWorldDay ~= (level >= 0.7) then updateWorld(level) end
end

function OnWalletChanged(currency, citb, change, citbChange)
    if change > 0 then
        play("wallet_gain", 0.3)
    elseif change < 0 then
        play("wallet_loss", 0.3)
    end
end

function OnServerMessage(msg)
    if msg.key == "ISLAND_VISITOR_ARRIVED" then
        play("visitor_arrival")
        return
    end

    local text = string.lower(tostring(msg.text or ""))
    local _, start = string.find(text, "you offered ", 1, true)
    if start and string.find(text, " to the gods", start + 1, true) then
        play("offering_sacrifice")
    end
end

function OnChatMessage(msg)
    if msg.sender == PlayerGetName() then return end
    if msg.type == "private" then
        play("whisper", 0.5)
    elseif msg.type == "public" or msg.type == "global" then
        play("chat", 1)
    end
end

ModSettingSet("mix_play", false)
showSelection()

local previousInventory
local previousSeeds
local previousCrops
local previousCatch
local fishing = false
local castVersion = 0
local reelPending = false

local function plantSound()
    play("seed_plant")
end

local function harvestSound()
    play("harvest")
end

local function getInventory()
    local items = InventoryGetItems("all")
    if not items then return nil end

    local inventory, crops = {}, {}
    local catch = { [10] = 0, [9999] = 0 }
    local seeds = 0

    for _, item in ipairs(items) do
        local id = tonumber(item.id)
        local count = tonumber(item.count)
        if id and count and count > 0 then
            local key = tostring(id) .. "_" .. tostring(item.meta or 0)
            inventory[key] = (inventory[key] or 0) + count

            if catch[id] then
                catch[id] = catch[id] + count
            elseif id >= 200 and id <= 208 then
                seeds = seeds + count
            elseif id >= 1 and id <= 9 then
                crops[id] = (crops[id] or 0) + count
            end
        end
    end

    return inventory, seeds, crops, catch
end

local function inventoriesEqual(a, b)
    for key, count in pairs(a) do
        if b[key] ~= count then return false end
    end
    for key, count in pairs(b) do
        if a[key] ~= count then return false end
    end
    return true
end

local pickupMs = 500
local cropMs = 750

local function playGain()
    play("item_gained")
end

local gainQueue = {}
local gainTimer
local gainDue
local armGainTimer

local function processGains()
    gainTimer, gainDue = nil, nil
    local now = TimeGetSeconds()
    local processed = 0
    while #gainQueue > 0 and gainQueue[1] <= now + 0.001 and processed < 4 do
        table.remove(gainQueue, 1)
        playGain()
        processed = processed + 1
    end
    armGainTimer()
end

armGainTimer = function()
    local due = gainQueue[1]
    if not due then return end
    if gainTimer and gainDue and gainDue <= due then return end
    if gainTimer then TimerCancel(gainTimer) end
    gainDue = due
    gainTimer = TimerAfter(math.max(0.01, due - TimeGetSeconds()), processGains)
    if not gainTimer then gainDue = nil end
end

local function scheduleGain(delay)
    if volume("item_gained") <= 0 then return end
    if delay == 0 then
        playGain()
        return
    end
    local due = TimeGetSeconds() + delay / 1000
    local i = #gainQueue + 1
    while i > 1 and gainQueue[i - 1] > due do i = i - 1 end
    table.insert(gainQueue, i, due)
    armGainTimer()
end

local function clearGains()
    if gainTimer then TimerCancel(gainTimer) end
    gainQueue, gainTimer, gainDue = {}, nil, nil
end

local function gainedCrop(crops)
    for id, count in pairs(crops) do
        if count > (previousCrops[id] or 0) then return true end
    end
    return false
end

function OnPlayerReady()
    clearGains()
    loopRetry = {}
    castVersion = castVersion + 1
    fishing = PlayerGetActivity() == "fishing"
    reelPending = fishing
    previousInventory, previousSeeds, previousCrops, previousCatch = getInventory()
    stopPreview()
    updateWorld()
end

function OnInventoryChanged()
    local inventory, seeds, crops, catch = getInventory()
    if not inventory then return end

    if previousInventory then
        local zone = ZoneGet()
        local onIsland = zone == "playerland"
        local harvested = gainedCrop(crops)

        if reelPending and (catch[10] > previousCatch[10] or catch[9999] > previousCatch[9999]) then
            reelPending = false
            play("reel")
            TimerAfter(0.7, function()
                play("pullItemFromWater")
            end)
        end

        if onIsland and harvested then
            harvestSound()
            scheduleGain(cropMs)
        elseif onIsland and seeds < previousSeeds then
            plantSound()
        elseif inventoriesEqual(previousInventory, inventory) then
            play("item_move")
        end
    end

    previousInventory, previousSeeds, previousCrops, previousCatch = inventory, seeds, crops, catch
end

local sharedMenus = {
    koi_statue = true,
    pet_statue = true,
    offering = true,
    profile = true,
    profile_koi = true
}

function OnMenuOpened(name)
    if name == "inventory" then
        play("backpack_open")
    elseif name == "offering_results" then
        play("offering_reward")
    elseif sharedMenus[name] then
        play("koi_statue_open")
    else
        play("ui_open")
    end
end

function OnMenuClosed(name)
    if name == "inventory" then
        play("backpack_close")
    elseif sharedMenus[name] or name == "offering_results" then
        play("koi_statue_close")
    else
        play("ui_close")
    end
end

function OnActivityChanged(activity)
    if activity == "fishing" then
        if fishing then return end
        fishing = true
        reelPending = false
        castVersion = castVersion + 1
        local version = castVersion
        TimerAfter(0.5, function()
            if fishing and version == castVersion then
                reelPending = true
                play("cast")
                TimerAfter(0.6, function()
                    play("dropItemInWater")
                end)
            end
        end)
        return
    end

    if fishing then
        fishing = false
        local version = castVersion
        TimerAfter(0.35, function()
            if version == castVersion then reelPending = false end
        end)
    end

    if activity == "farming" then
        TimerAfter(0.6, function()
            play("hoe")
        end)
    elseif activity == "melting" then
        play("ice_break")
    end
end

function OnItemGained(item)
    local id = tonumber(item.id)
    if id and id >= 1 and id <= 9 and ZoneGet() == "playerland" then return end
    scheduleGain(pickupMs)
end

TimerEvery(1, function()
    updateWorld()
    if #gainQueue > 0 and not gainTimer then armGainTimer() end
end)
