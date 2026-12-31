-- AirRideFX for VI-Stance Apex. One private instance per running UI.
local function new(vise,enqueue)
-- AirRideFX 0.4.3 | car Airfit observer. No writes to car or preset data.
local fx = {
    trim = true, compressor = 2, level = 1, ready = -100, tail = -100,
    modes = {"After drop", "After rise", "Off"}, levels = {"Normal", "Quiet", "Off"},
    lengths = {250,500,750,1000,1250,1500,1750,2000,2250,2500,2750,3000,
               3250,3500,3750,4000,4500,5000,5500,6000,7000,8000,9000,10000}
}
-- The optional companion uses a separate script store. Ignore delayed
-- replies after the user changes a setting. Never block on a reply.
local bus = vise.events
if bus and bus.on and bus.emit then
    local ok = pcall(bus.on, "airridefx.v031.reply", function(cfg)
        if fx.edited or type(cfg) ~= "table" then return end
        if fx.modes[cfg.compressor] and fx.levels[cfg.level] then
            fx.trim = cfg.trim ~= false
            fx.compressor, fx.level, fx.received = cfg.compressor, cfg.level, true
        end
    end)
    if ok then fx.askAt, fx.attempts = 0, 0 end
end

-- Anchor the listener to the final camera, including scripted camera cuts.
-- The UI snapshot has a selection generation and model but no native handle.
-- Resolve the same current/last car as VI-Stance, then pin it for this clip.
local reach = {near = 4, far = 32, volume = 1}
local function spatialAvailable()
    local a = vise.audio
    return a and a.play_at and a.listener and a.move and a.stop
end

local function stopVoice()
    local id = fx.voice
    fx.voice = nil
    if id then
        fx.clip = nil
        if vise.audio then pcall(vise.audio.stop, id) end
        fx.location, fx.status = nil, nil
    end
end

local function validNumber(n)
    return type(n) == "number" and math.abs(n) < math.huge
end

-- VISE plays WAVs in real time, outside the game's mixer. Track only
-- our own active clip. No native calls are made from render callbacks.
local function wall(now)
    if vise.time and vise.time.clock then return vise.time.clock() end
    return now
end

local function remember(name, preview, spatial)
    local kind, digits = name:match("^(%a+)_(%d+)$")
    local ms = tonumber(digits) or 0
    local length = ms
    if kind == "fill" then length = length + 6850
    elseif kind == "pump" then length = 6400 - ms
    elseif name == "compressor" then length = 6400 end
    fx.clip = {kind=kind or name, ms=ms, length=length, start=wall(fx.now),
               flat=not spatial, preview=preview, id=fx.prev and fx.prev.id}
end

-- The weapon wheel can slow time while GET_GAME_TIMER keeps moving.
-- Read the action and the TrueKeys hold independently. Never send input.
local wheelHash
if vise.joaat then
    local ok, hash = pcall(vise.joaat, "INPUT_OPEN_WHEEL_MENU")
    if ok and type(hash) == "number" then wheelHash = hash end
end
local function held(check, key)
    if not check then return false end
    local ok, down = pcall(check, key)
    return ok and down == true
end
local function wheelHeld(t)
    local input = vise.input
    local tab = input and held(input.is_down, 0x09)
    local switching = tab and (held(input.is_down,0x12) or held(input.is_down,0xA4)
        or held(input.is_down,0xA5) or held(input.is_down,0x5B) or held(input.is_down,0x5C))
    local pad = input and held(input.pad_is_down,"LB")
    local action = false
    if wheelHash and vise.native and vise.native.call then
        local ok, value = pcall(vise.native.call, "PAD::IS_CONTROL_PRESSED",
            "i32,u32->b", 0, wheelHash)
        action = ok and value == true
    end
    if not (pad or ((action or tab) and not switching)) then
        fx.wheelSince = nil
        return false
    end
    fx.wheelSince = fx.wheelSince or t
    -- A quick holster tap should leave a playing compressor alone. Keep
    -- a pre-existing pause latched when the player switches menus.
    return fx.paused or t - fx.wheelSince >= 0.12
end
local function paused(t)
    local wheel = wheelHeld(t)
    local n = vise.native
    if n and n.call then
        local ok, flag = pcall(n.call, "MISC::_GET_PAUSE_STATE_FLAGS", "->b")
        if ok and (flag == true or flag == 1) then return "game pause" end
        -- The pause screen's visual effect also covers maps that keep
        -- the game clock running. This query does not change the effect.
        local seen, blur = pcall(n.call, "GRAPHICS::_IS_ANIMPOSTFX_STACKHASH_PLAYING",
            "u32->b", 0xF4089660)
        if seen and blur == true then return "map overlay" end
    end
    if wheel then return "wheel hold" end
    if not n or not n.call then return false end
    -- Some profiles lack the flag. A timer must have advanced before
    -- a repeated value can count as a freeze. Ignore transient stalls.
    local got, ms = pcall(n.call, "MISC::GET_GAME_TIMER", "->i32")
    if not got or not validNumber(ms) then return false end
    if ms ~= fx.timer then
        fx.ticking = fx.timer ~= nil
        fx.timer, fx.changed = ms, t
    end
    if fx.ticking and t - fx.changed >= 0.12 then return "game timer" end
    return false
end

local stopTrim
local function suspend(t, reason)
    if fx.paused then fx.pauseReason = reason return end
    fx.paused, fx.preview, fx.trimPreview = true, nil, nil
    stopTrim()
    fx.pauseReason = reason
    local c = fx.clip
    if c then
        c.elapsed = math.max(0,(t-c.start)*1000)
        if c.elapsed < c.length then
            if c.flat then
                -- WinMM does not return an id. Replace the current WAV
                -- only during the lifetime of our own legacy/preview clip.
                if vise.audio and vise.audio.play then
                    pcall(vise.audio.play,"airridefx/silence.wav")
                end
                fx.saved = c
            elseif fx.voice and vise.audio then
                local ok, stopped = pcall(vise.audio.stop,fx.voice)
                if ok and stopped then fx.saved = c end
                if ok then fx.voice = nil end
            end
        end
    end
    stopVoice()
    fx.clip = nil
end

local function audioWatchdog()
    -- Some hosts keep rendering the map but stop delivering game ticks.
    if fx.lastTick and not fx.paused and (fx.clip or fx.due)
        and vise.time and vise.time.clock then
        local t = vise.time.clock()
        if t - fx.lastTick > 0.25 then suspend(t, "HUD fallback") end
    end
end

local function locate(car, model)
    local n = vise.native
    if not car then
        local ped = n.call("PLAYER::PLAYER_PED_ID", "->h")
        if not ped or not n.handle_valid(ped) then return end
        car = n.call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
        if not car or not n.handle_valid(car) then
            car = n.call("PLAYER::GET_PLAYERS_LAST_VEHICLE", "->h")
        end
        if not car or not n.handle_valid(car) then return end
    end
    if not n.call("ENTITY::DOES_ENTITY_EXIST", "h->b", car) then return end
    if model then
        local hash = n.call("ENTITY::GET_ENTITY_MODEL", "h->u64", car)
        if type(hash) ~= "string" or string.lower(hash):gsub("^0x", "") ~= string.lower(model) then return end
    end
    local x,y,z = n.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", car, false)
    local cx,cy,cz = n.call("CAMERA::GET_FINAL_RENDERED_CAM_COORD", "->v3")
    if not (validNumber(x) and validNumber(y) and validNumber(z)
        and validNumber(cx) and validNumber(cy) and validNumber(cz)) then return end
    if spatialAvailable() then
        local _,_,yaw = n.call("CAMERA::GET_FINAL_RENDERED_CAM_ROT", "i32->v3", 2)
        if not validNumber(yaw) then return end
        vise.audio.listener(cx, cy, cz, yaw)
    end
    return car, x,y,z, (x-cx)^2 + (y-cy)^2 + (z-cz)^2
end

-- Only play user edits that VI-Stance acknowledged. The published height is
-- millimetres, not pressure. Keep at most one outstanding mark per axle.
local edits, shortVoices = {}, {}
local function noteEdit(cmd, id, s, now)
    local axle
    if cmd:match("^front_height_") or cmd:match("^set_0_") then axle=1
    elseif cmd:match("^rear_height_") or cmd:match("^set_5_") then axle=6
    elseif cmd=="load" or cmd=="reset" or cmd=="erase" or cmd:match("^air_apply_") or cmd:match("^air_mode_") then
        edits[1],edits[6],fx.nextTrim=nil,nil,nil
    end
    if not axle or not fx.trim or fx.level==3 or fx.paused or s.bike or not s.air or s.air.rigid or s.air.transition then return end
    local e=edits[axle]
    if e and e.car==s.generation and now-e.time<=.45 then
        -- A fast drag can have several unacknowledged commands in flight.
        e.last,e.time=id,now
    else
        edits[axle]={id=id,last=id,car=s.generation,old=s.values[axle],time=now}
    end
end
stopTrim=function()
    edits[1],edits[6],fx.nextTrim=nil,nil,nil
    for i=#shortVoices,1,-1 do
        local v=shortVoices[i]
        if v.id then pcall(vise.audio.stop,v.id)
        elseif not fx.clip then pcall(vise.audio.play,"airridefx/silence.wav") end
        shortVoices[i]=nil
    end
end
local function pulse(up,s,t,preview)
    local a=vise.audio
    if not a then return end
    local spatial=not preview and spatialAvailable()
    local quiet=fx.level==2
    local x,y,z
    if not preview then
        local ok,car,cx,cy,cz,d2=pcall(locate,nil,s.model)
        if not ok or not car then return end
        x,y,z=cx,cy,cz
        if not spatial then
            if d2>=400 or (fx.clip and fx.clip.flat) then return end
            quiet=quiet or d2>64
        end
    end
    fx.take=(fx.take or 0)%3+1
    local file="airridefx/"..(quiet and "soft_" or "")..(up and "trimup_" or "trimdown_")..fx.take..".wav"
    local ok,id
    if spatial then
        ok,id=pcall(a.play_at,file,x,y,z,reach)
        if not ok or type(id)~="number" or id<=0 then return end
    else
        if fx.clip and fx.clip.flat then return end
        ok,id=pcall(a.play,file)
        if not ok or not id then return end
        id=nil
    end
    table.insert(shortVoices,{id=id,untilTime=t+(up and .119 or .137),car=s.generation,preview=preview})
    fx.lastTrim=t
end
local function trimTick(s,raw,t)
    for i=#shortVoices,1,-1 do
        if shortVoices[i].untilTime<=t then table.remove(shortVoices,i) end
    end
    if fx.level==3 then fx.trimPreview=nil stopTrim() return end
    if not s then return end
    if fx.trimPreview then
        pulse(fx.trimPreview=="up",s,t,true)
        fx.trimPreview=nil
    end
    if not fx.trim or not s.online or not s.selected or not s.loaded or s.bike or s.air.rigid or s.air.transition then
        if #shortVoices==0 or not shortVoices[#shortVoices].preview then stopTrim()
        else edits[1],edits[6],fx.nextTrim=nil,nil,nil end
        return
    end
    if shortVoices[1] and shortVoices[1].car~=s.generation then stopTrim() return end
    if not edits[1] and not edits[6] and not fx.nextTrim then return end
    for axle,e in pairs(edits) do
        if e.car~=s.generation or raw-e.time>.45 then edits[axle]=nil
        elseif s.ack>=e.id then
            local delta=s.values[axle]-e.old
            if delta~=0 then
                if s.applied then fx.nextTrim={up=delta>0,car=e.car,at=t} end
                if s.ack>=e.last then edits[axle]=nil
                else e.old,e.id=s.values[axle],s.ack+1 end
            end
        end
    end
    local q=fx.nextTrim
    if q then
        if q.car~=s.generation or t-q.at>.10 or not s.applied then fx.nextTrim=nil
        elseif t-(fx.lastTrim or -1)>=.075 then
            fx.nextTrim=nil
            pulse(q.up,s,t,false)
        end
    end
end

local function trackVoice(s)
    if not fx.voice then return end
    if fx.level == 3 or (s and (not s.online or not s.selected or not s.loaded
        or s.bike or s.air.rigid or s.generation ~= fx.voiceGeneration)) then
        stopVoice()
        return
    end
    local ok, car, x,y,z = pcall(locate, fx.car)
    if ok and car and spatialAvailable() then
        local moved, playing = pcall(vise.audio.move, fx.voice, x,y,z)
        if moved and playing then return end
        if moved and playing == false then
            fx.voice, fx.location, fx.status, fx.clip = nil, nil, nil, nil
            return
        end
    end
    stopVoice()
    fx.location = "3D paused: lost car or camera"
end

-- A nil result means deliberately silent. A false result means a clip
-- failed to load and the separate valve/pump fallback may be tried.
local function fxPlay(name, preview)
    if fx.level == 3 then return end
    stopVoice()
    fx.refill = nil
    local a = vise.audio
    local quiet = fx.level == 2
    local spatial = spatialAvailable()
    local ok, car, x,y,z, distance2
    if not preview then
        ok, car, x,y,z, distance2 = pcall(locate, fx.car, fx.model)
        if not ok or not car then
            fx.location = "Waiting for car or camera"
            return
        end
        fx.car = car
        if not spatial then
            -- Older Luau can only choose a WAV at the start of each clip.
            fx.location = "Distance only (VISE 0.5+ for 3D)"
            if distance2 >= 20^2 then return end
            quiet = quiet or distance2 > 8^2
        end
    end
    local file = "airridefx/" .. (quiet and "soft_" or "") .. name .. ".wav"
    local result
    if not preview and spatial then
        -- Start even outside the audible radius so an approaching vehicle
        -- enters mid-clip. Never switch to centred playback on a 3D error.
        ok, result = pcall(a.play_at, file, x,y,z, reach)
        if ok and type(result) == "number" and result > 0 then
            fx.voice, fx.voiceGeneration = result, fx.prev.id
            remember(name, preview, true)
            fx.location = "3D: following vehicle"
            return true
        end
        fx.location = "3D unavailable: check VISE audio"
    elseif a and a.play then
        ok, result = pcall(a.play, file)
        if ok and result then remember(name, preview, false) return true end
    end
    vise.log("[AirRideFX] Could not play " .. file)
    return false
end
local function fxValve(direction, ms, now, preview)
    local best = fx.lengths[1]
    for _, length in ipairs(fx.lengths) do
        if math.abs(ms-length) < math.abs(ms-best) then best = length end
    end
    -- The paired clip is one asynchronous call. No second timer, completion
    -- check, or cooldown can suppress the refill on an ordinary rise.
    if direction == "fill" then
        local started = fxPlay("fill_" .. tostring(best), preview)
        if started == nil then fx.status = nil return true end
        if started then
            fx.tail = now + best / 1000
            fx.status = "Rise + refill started"
            return true
        end
        fx.status = "Refill unavailable. Trying rise only."
        direction = "up"
    end
    if fxPlay(direction .. "_" .. tostring(best), preview) then
        fx.tail = now + best / 1000
    end
end
local function fxSettings(now)
    if fx.save then
        fx.edited, fx.save = true, false
        local sent, listeners = false, 0
        if bus and bus.emit then
            sent, listeners = pcall(bus.emit, "airridefx.v031.set",
                {level = fx.level, compressor = fx.compressor, trim = fx.trim})
        end
        if not sent or listeners == 0 then vise.log("[AirRideFX] preferences session only") end
    elseif fx.askAt and not fx.received and not fx.edited and fx.attempts < 5 and now >= fx.askAt then
        fx.askAt, fx.attempts = now + 1, fx.attempts + 1
        pcall(bus.emit, "airridefx.v031.get")
    end
    local preview = fx.preview
    if preview then
        fx.preview, fx.due = nil, nil
        if preview == "compressor" then fxPlay(preview, true)
        else fxValve(preview, 2750, now, true) end
    end
end

local function fxObserve(s, now)
    fxSettings(now)
    trackVoice(s)
    -- Ignore isolated reads during backend writes. Drop stale queued sounds.
    if not s then return end
    if not s.online or not s.selected or not s.loaded or s.bike or s.air.rigid or fx.level == 3 then
        fx.prev, fx.watch, fx.due, fx.car, fx.location, fx.status = nil, nil, nil, nil, nil, nil
        return
    end
    local a = s.air
    local cur = {id = s.generation, f = s.values[1], r = s.values[6], moving = a.transition,
                 progress = a.progress, time = now}
    local prev = fx.prev
    fx.prev = cur
    if not prev or prev.id ~= cur.id or now - prev.time > 0.80 then
        stopVoice()
        fx.watch, fx.due, fx.car, fx.location, fx.status = nil, nil, nil, nil, nil
        return
    end
    -- New requests can replace an active transition without an idle frame.
    if cur.moving and (not prev.moving or cur.progress + 25 < prev.progress) then
        fx.due = nil
        fx.watch = {f = prev.f, r = prev.r, duration = a.duration}
    end
    local w = fx.watch
    if w then
        local df, dr = cur.f - w.f, cur.r - w.r
        local change = math.abs(df) >= math.abs(dr) and df or dr
        if not w.direction and math.abs(change) >= 3 then
            w.direction = change < 0 and "down" or "up"
            -- A short preset can reach its last frame before the first 3 mm.
            local remaining = cur.moving and (1 - cur.progress/1000) or 0
            local pair = w.direction == "up" and fx.compressor == 2
            fx.car, fx.model = nil, s.model
            w.paired = fxValve(pair and "fill" or w.direction, w.duration * remaining, now)
            if not pair then fx.status = nil end
        end
        if not cur.moving then
            fx.watch = nil
            local wanted = (fx.compressor == 1 and w.direction == "down" and change < 0)
                or (fx.compressor == 2 and w.direction == "up" and change > 0)
            -- Ignore edits/cancellations far from the endpoint. If available,
            -- check a known destination as well for very short transitions.
            local target = a.presets and a.presets[a.active]
            local atTarget = target and target[1] == cur.f and target[4] == cur.r
            local ended = prev.progress >= 900 or cur.progress >= 1000 or atTarget
            if fx.car and not w.paired and wanted and ended and math.abs(change) >= 8 and now >= fx.ready then
                fx.due = {time = math.max(now + 0.55, fx.tail + 0.10), f = cur.f, r = cur.r}
            end
        end
    end
    local due = fx.due
    if due then
        if cur.moving or cur.f ~= due.f or cur.r ~= due.r or now > due.time + 0.75 then
            fx.due = nil
        elseif now >= due.time then
            fx.due = nil
            if fxPlay("compressor") then fx.ready = now + 10 end
        end
    end
end
local function resumeClip(c, s, now)
    if not c or fx.level == 3 then return end
    if not c.preview then
        if not s or not s.selected or not s.online or not s.loaded or s.bike
            or s.air.rigid or c.id ~= s.generation or not fx.prev then return end
        if s.air.transition and (not fx.prev.moving or s.air.progress + 25 < fx.prev.progress) then return end
    end
    local kind, left = c.kind, c.ms - c.elapsed
    if kind == "compressor" or kind == "pump" then
        left = -(c.elapsed + (kind == "pump" and c.ms or 0))
    else
        -- A slow-motion menu can outlast the suspension animation.
        -- Preserve the unplayed valve and refill when the car has settled.
        if left >= 125 and (c.preview or s.air.transition or fx.prev.moving) then
            fxValve(kind, left, now, c.preview)
            return
        end
        if kind ~= "fill" then return end
        -- The paired WAV has a 450 ms gap before the compressor starts.
        left = left + 450
        if left > 0 then
            fx.refill = {time=now+math.min(450,left)/1000, id=c.id, preview=c.preview}
            return
        end
    end
    local offset = math.floor(-left/200 + 0.5)*200
    if offset < 6400 then
        fxPlay(offset == 0 and "compressor" or ("pump_"..tostring(offset)), c.preview)
    end
end

local function observeWithPause(s, raw)
    local t = wall(raw)
    local delta = math.max(0,raw-(fx.lastRaw or raw))
    fx.lastRaw, fx.lastTick = raw, t
    fx.now = fx.now or raw
    local reason = paused(t)
    if reason then
        suspend(t, reason)
        fx.preview = nil
        return
    end
    if fx.paused then
        if not s then return end
        if not s.online or not s.selected or not s.loaded or s.bike or s.air.rigid
            or not fx.prev or s.generation ~= fx.prev.id then
            fx.due, fx.refill, fx.watch = nil, nil, nil
        end
        local saved = fx.saved
        fx.paused, fx.saved, fx.preview = false, nil, nil
        resumeClip(saved,s,fx.now)
    else
        fx.now = fx.now + delta
    end
    if fx.clip and fx.clip.flat and (t-fx.clip.start)*1000 >= fx.clip.length then
        fx.clip = nil
    end
    local r = fx.refill
    if r then
        if fx.level == 3 or fx.preview or (not r.preview and s and
            (not s.selected or not s.online or not s.loaded or s.bike or s.air.rigid
            or s.generation ~= r.id or s.air.transition)) or fx.now > r.time + 0.75 then
            fx.refill = nil
        elseif fx.now >= r.time and (s or r.preview) then
            fx.refill = nil
            fxPlay("compressor",r.preview)
        end
    end
    fxObserve(s,fx.now)
    trimTick(s,raw,t)
end

local function airridefx_update(sample, now)
    if fx.disabled then return end
    local ok, err = pcall(observeWithPause, sample, now)
    if not ok then
        stopVoice()
        stopTrim()
        fx.disabled = true
        pcall(vise.log, "[AirRideFX] disabled for this session: " .. tostring(err))
    end
end
-- F6 buttons operate locally. Never pass these commands to the stance backend.
local function fxAction(command)
    if command == "fx_trim" then
        fx.trim,fx.edited,fx.save=not fx.trim,true,true
    elseif command=="fx_trimup" or command=="fx_trimdown" then
        if fx.level~=3 then fx.trimPreview=command=="fx_trimup" and "up" or "down" end
    elseif command == "fx_level" then
        fx.level = fx.level % 3 + 1
        fx.edited, fx.save, fx.due = true, true, nil
    elseif command == "fx_pump" then
        fx.status = nil
        fx.compressor = fx.compressor % 3 + 1
        fx.edited, fx.save, fx.due = true, true, nil
    elseif command == "fx_down" then fx.preview = "down"
    elseif command == "fx_up" then fx.preview = fx.compressor == 2 and "fill" or "up"
    elseif command == "fx_demo" then fx.preview = "compressor"
    elseif string.sub(command,1,3)~="fx_" then enqueue(command) end
end
-- End AirRideFX
return airridefx_update,fxAction,fx,audioWatchdog,noteEdit,spatialAvailable,function()
    stopTrim()
    stopVoice()
end
end
return {new=new}
