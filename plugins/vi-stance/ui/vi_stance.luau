-- VI-Stance dedicated UI. Uses ONLY the official VISE Luau APIs.
-- Installed as a template; the C++ backend fills its own read-only snapshot
-- address/session at startup. No VISE core/menu binary is patched or replaced.
-- Native game HUD fallback for VISE frame generation safe mode.
local ADDRESS = "@STANCE_ADDRESS@"
local SESSION = "@STANCE_SESSION@"
local visible = false
local selected = 1
local confirmDelete = false
local nextId = 0
local pending = {}
local dirty = false
local localMessage = ""
local clock = 0
local repeats = {}
local reportedVisible = nil
local lastHeartbeat = -1
local lastRenderAt = -10
local state = { online = false, selected = false, loaded = false, applied = false,
    values = {0, 0, 0, 100, 100, 0, 0, 0, 100, 100}, generation = "0000000000000000", ack = 0,
    name = "", model = "", feedback = "Waiting for VI-Stance" }

-- Independent pointer controls use official draw primitives. VISE's hidden
-- HUD does not receive ImGui mouse-button events; never change its shared
-- bridge or open the trainer just to make this separate panel clickable.
local nativeUI = vise.ui
local drawPanel, gameHUD
local lastHudAt, useGame, announced = -10, false, false
local panel = {}
local canvas = nil
local colors = {}
local pointerRelease, pointerWheel, pointerReady = 0, 0, false
local scroll, contentHeight, lastSelected = 0, 0, 1
local function pointerMode()
    return state.pointer and bit32.band(state.pointer.flags, 1) ~= 0
end
local function dimensions(text)
    local ok, w, h = pcall(nativeUI.measure_text, text)
    if ok and type(w) == "number" and type(h) == "number" then return w, h end
    return #text * 7.5, 15
end
panel.measure_text = dimensions
local function colorOf(name, fallback)
    for i = #colors, 1, -1 do if colors[i][1] == name then return colors[i][2] end end
    return fallback
end
function panel.push_color(name, r, g, b, a)
    if not pointerMode() then return nativeUI.push_color(name,r,g,b,a) end
    table.insert(colors,{name,{r,g,b,a}})
end
function panel.pop_color(count)
    if not pointerMode() then return nativeUI.pop_color(count) end
    for _ = 1, count do table.remove(colors) end
end
local function item(w,h)
    local c = canvas
    local x,y = c.left,c.nextY
    if c.inline and c.lastX+c.lastW+7+w <= c.left+c.width-20 then
        x,y = c.lastX + c.lastW + 7,c.lastY
    end
    c.inline=false
    c.lastX,c.lastY,c.lastW=x,y,w
    c.nextY=math.max(c.nextY,y+h+3)
    return x,y
end
local function command(kind, ...)
    table.insert(canvas.commands,{kind,...})
end
function panel.same_line()
    if not canvas then return nativeUI.same_line() end
    canvas.inline=true
end
function panel.text(text)
    if not canvas then return nativeUI.text(text) end
    local w,h=dimensions(text)
    local x,y=item(w,h)
    if canvas.follow and string.sub(text,1,1)==">" then canvas.followY=y end
    command("text",x,y,text,colorOf("text",{0.90,0.93,1,1}))
end
function panel.separator()
    if not canvas then return nativeUI.separator() end
    local x,y=item(canvas.width-20,4)
    command("line",x,y+2,x+canvas.width-20,y+2,{0.14,0.36,0.46,0.8})
end
function panel.button(label)
    if not canvas then return nativeUI.button(label) end
    local text=string.gsub(label,"##.*","")
    local w,h=dimensions(text)
    w,h=w+14,h+5
    local x,y=item(w,h)
    local c,p=canvas,state.pointer
    local screenY=y-c.scroll
    local function inside(px,py)
        return px>=x and px<x+w and py>=screenY and py<screenY+h and py>=c.top+27 and py<c.bottom-4
    end
    local hover=c.interactive and inside(p.x,p.y)
    command("rect",x,y,w,h,colorOf(hover and "button_hover" or "button",{0.08,0.19,0.27,1}))
    command("text",x+7,y+2,text,colorOf("text",{0.9,0.93,1,1}))
    if c.follow and string.sub(text,1,1)==">" then c.followY=y end
    -- Require press AND release on the same button. Ctrl/focus/menu entry
    -- resets the release watermark; a held camera click cannot activate UI.
    return c.click and p.release==p.press and inside(p.px,p.py) and inside(p.x,p.y)
end
function panel.checkbox(label,value)
    if not canvas then return nativeUI.checkbox(label,value) end
    local changed=panel.button((value and "[x] " or "[ ] ")..label)
    if changed then return not value,true end
    return value,false
end
function panel.window(title,draw,options)
    if not pointerMode() then return nativeUI.window(title,draw,options) end
    local p=state.pointer
    local width=math.min(504,math.max(300,p.width-36))
    local x,y=math.max(0,p.width-width-18),18
    local height=math.max(160,math.floor(p.height*0.76))
    local interactive=state.online and bit32.band(p.flags,2)~=0 and bit32.band(p.flags,4)==0
    if not interactive or not pointerReady then pointerRelease=p.release pointerWheel=p.wheel end
    local click=interactive and pointerReady and p.release~=0 and p.release~=pointerRelease
    if interactive and p.x>=x and p.x<x+width and p.y>=y and p.y<y+height then
        scroll=math.clamp(scroll-(p.wheel-pointerWheel)/120*66,0,math.max(0,contentHeight-height+32))
    end
    pointerRelease,pointerWheel,pointerReady=p.release,p.wheel,interactive
    local c={commands={},left=x+10,top=y,width=width,nextY=y+34,bottom=y+height,scroll=scroll,
        interactive=interactive,click=click,follow=selected~=lastSelected}
    canvas=c
    draw()
    canvas=nil
    contentHeight=c.nextY-y+8
    height=math.min(height,contentHeight)
    if c.followY then
        if c.followY-scroll<y+32 then scroll=c.followY-y-32
        elseif c.followY-scroll>y+height-35 then scroll=c.followY-y-height+35 end
    end
    lastSelected=selected
    scroll=math.clamp(scroll,0,math.max(0,contentHeight-height))
    nativeUI.draw_rect(x,y,width,height,0.035,0.055,0.09,0.97,5)
    nativeUI.draw_rect(x,y,width,25,0.06,0.19,0.30,1,4)
    nativeUI.draw_text(x+10,y+5,title,0.90,0.96,1,1)
    if useGame then nativeUI.draw_text(x+width-104,y+3,"Game HUD",0.48,0.86,1,1) end
    -- The public clip API is optional on older official VISE. Per-item
    -- clipping below still keeps hitboxes and drawing within the viewport.
    local clipped=false
    if nativeUI.push_clip_rect then clipped=pcall(nativeUI.push_clip_rect,x,y+27,width,height-31,true) end
    for _,v in ipairs(c.commands) do
        local sy=v[3]-c.scroll
        if sy>=y+27 and sy<y+height-4 then
            if v[1]=="rect" then nativeUI.draw_rect(v[2],sy,v[4],v[5],table.unpack(v[6]))
            elseif v[1]=="text" then nativeUI.draw_text(v[2],sy,v[4],table.unpack(v[5]))
            else nativeUI.draw_line(v[2],sy,v[4],v[5]-c.scroll,table.unpack(v[6])) end
        end
    end
    if clipped then nativeUI.pop_clip_rect(1) end
    if contentHeight>height then
        local bar=math.max(20,(height-32)*(height-32)/contentHeight)
        local by=y+28+(height-36-bar)*scroll/math.max(1,contentHeight-height)
        nativeUI.draw_rect(x+width-5,by,3,bar,0.14,0.64,0.83,0.9,1)
    end
    if interactive and useGame then
        nativeUI.cursor(p.x,p.y)
    elseif interactive then
        nativeUI.draw_line(p.x,p.y,p.x+4,p.y+17,1,1,1,1)
        nativeUI.draw_line(p.x,p.y,p.x+13,p.y+10,1,1,1,1)
        nativeUI.draw_line(p.x+4,p.y+17,p.x+7,p.y+10,1,1,1,1)
        nativeUI.draw_line(p.x+7,p.y+10,p.x+13,p.y+10,1,1,1,1)
    end
end

local carRows = {
    {label = "Front ride height", key = "front_height", camber = false},
    {label = "Front camber", key = "front_camber", camber = true},
    {label = "Front track", key = "front_width", camber = false},
    {label = "Front diameter", key = "front_diameter", percent = true},
    {label = "Front wheel width", key = "front_wheel_width", percent = true},
    {label = "Rear ride height", key = "rear_height", camber = false},
    {label = "Rear camber", key = "rear_camber", camber = true},
    {label = "Rear track", key = "rear_width", camber = false},
    {label = "Rear diameter", key = "rear_diameter", percent = true},
    {label = "Rear wheel width", key = "rear_wheel_width", percent = true},
}
for i,row in ipairs(carRows) do row.valueIndex=i end
local bikeRows = {carRows[1],carRows[4],carRows[5],carRows[6],carRows[9],carRows[10]}
local rows = carRows
local profileActions = {
    {label = "Save profile", command = "save"},
    {label = "Reload profile", command = "load"},
    {label = "Reset all", command = "reset"},
    {label = "Delete profile", command = "erase"},
}
local carActions = table.clone(profileActions)
table.insert(carActions, {label = "Drift mode", command = "drift_steering"})
local driftActions = table.clone(carActions)
table.insert(driftActions, {label = "Front peak grip", key = "front_grip", axle = 1})
table.insert(driftActions, {label = "Rear peak grip", key = "rear_grip", axle = 2})
local shopAction = {label = "Shop access", command = "shop"}
for _, list in ipairs({profileActions,carActions,driftActions}) do table.insert(list,shopAction) end
local suvAction = {label = "Patriot SUV tags", command = "shop_suv"}
local suvActions = {}
for _, list in ipairs({carActions,driftActions}) do
    local copy = table.clone(list)
    table.insert(copy, suvAction)
    suvActions[list] = copy
end
local shopStatus = {
    "Take the driver seat", "No PV or paint block detected", "PV block cleared",
    "Paint block cleared", "PV and paint blocks cleared", "Vehicle data unavailable",
}
local actions = carActions
local staticActions = {
    "air_apply_1", "air_save_1", "air_bind_1", "air_unbind_1",
    "air_apply_2", "air_save_2", "air_bind_2", "air_unbind_2",
    "air_apply_3", "air_save_3", "air_bind_3", "air_unbind_3",
    "air_mode_airfit", "air_mode_static",
}
local airfitActions = table.clone(staticActions)
for _, command in ipairs({
    "air_auto", "air_moving", "air_stopped", "air_parked", "air_order_front", "air_order_rear", "air_order_all",
    "air_faster", "air_slower",
    "fx_level", "fx_pump", "fx_down", "fx_up", "fx_demo",
}) do
    table.insert(airfitActions,command)
end
local airActions = airfitActions
local selectable = #rows + #actions + #airActions
local function moveSelection(step)
    selected = (selected - 1 + step) % selectable + 1
    confirmDelete = false
end

local function textAt(bytes, offset, length)
    return (string.gsub(buffer.readstring(bytes, offset, length), "%z.*", ""))
end

local function snapshot()
    local bytes = vise.memory.read(ADDRESS, 512)
    if not bytes then return nil end
    local revision = buffer.readu32(bytes, 0)
    if revision % 2 ~= 0 or buffer.readu32(bytes, 4) ~= 0x56535436
        or buffer.readu32(bytes, 8) ~= 4 or textAt(bytes, 52, 16) ~= SESSION then
        return nil
    end
    local after = vise.memory.read(ADDRESS, 4)
    if not after or buffer.readu32(after, 0) ~= revision then return nil end
    local flags = buffer.readu32(bytes, 12)
    local old = {}
    for i = 1, 6 do old[i] = buffer.readi32(bytes, 20 + (i - 1) * 4) end
    local values = {old[1], old[2], old[3], buffer.readi32(bytes, 224), buffer.readi32(bytes, 228),
        old[4], old[5], old[6], buffer.readi32(bytes, 232), buffer.readi32(bytes, 236)}
    local airFlags = buffer.readu32(bytes, 256)
    local air = {automatic = bit32.band(airFlags, 1) ~= 0,
        staticSlot = buffer.readi32(bytes, 440), rigid = bit32.band(airFlags, 16) ~= 0,
        transition = bit32.band(airFlags, 4) ~= 0, manual = bit32.band(airFlags, 8) ~= 0,
        order = buffer.readi32(bytes, 260),
        duration = buffer.readi32(bytes, 264), moving = buffer.readi32(bytes, 268), stopped = buffer.readi32(bytes, 272),
        active = buffer.readi32(bytes, 276), mask = buffer.readu32(bytes, 280), capture = buffer.readi32(bytes, 284),
        progress = buffer.readi32(bytes, 288), speed = buffer.readi32(bytes, 292), parked = buffer.readi32(bytes, 432), motion = buffer.readi32(bytes, 436), binds = {}, presets = {}}
    for i = 1, 3 do
        air.binds[i] = {buffer.readi32(bytes, 368 + (i - 1) * 8), buffer.readi32(bytes, 372 + (i - 1) * 8)}
        air.presets[i] = {}
        for j = 1, 6 do air.presets[i][j] = buffer.readi32(bytes, 296 + (i - 1) * 24 + (j - 1) * 4) end
    end
    return {
        pointer = {flags = buffer.readu32(bytes, 392), x = buffer.readi32(bytes, 396), y = buffer.readi32(bytes, 400),
            width = buffer.readi32(bytes, 404), height = buffer.readi32(bytes, 408), press = buffer.readu32(bytes, 412),
            release = buffer.readu32(bytes, 416), px = buffer.readi32(bytes, 420), py = buffer.readi32(bytes, 424), wheel = buffer.readi32(bytes, 428)},
        air = air, bike = buffer.readu32(bytes,444)==2, drift = buffer.readu32(bytes,448)==1,
        grip = {buffer.readi32(bytes,452), buffer.readi32(bytes,456)},
        shop = buffer.readu32(bytes,460), shopFlags = buffer.readu32(bytes,464),
        online = bit32.band(flags, 1) ~= 0,
        selected = bit32.band(flags, 2) ~= 0,
        loaded = bit32.band(flags, 4) ~= 0,
        applied = bit32.band(flags, 8) ~= 0,
        input_locked = bit32.band(flags, 16) ~= 0,
        ack = buffer.readu32(bytes, 16), values = values,
        generation = string.format("%08x%08x", buffer.readu32(bytes, 48), buffer.readu32(bytes, 44)),
        name = textAt(bytes, 472, 40), model = textAt(bytes, 80, 16),
        feedback = textAt(bytes, 96, 128),
    }
end

-- AirRideFX 0.3.1 repairs the old preferences key before the first
-- command. Leave all VI-Stance commands, profiles and presets to VI-Stance.
do
    local ok, old = pcall(vise.storage.get, "airridefx_v3")
    if ok and old ~= nil then
        local removed = pcall(vise.storage.remove, "airridefx_v3")
        if not removed or vise.storage.get("airridefx_v3") ~= nil then
            pcall(vise.storage.set, "airridefx_v3", nil)
        end
        if vise.storage.get("airridefx_v3") ~= nil then
            vise.log("[AirRideFX] Cannot remove legacy setting. Close the game and move scripts/.data/vi_stance.json out of bin.")
        else
            vise.log("[AirRideFX] Removed 0.3.0 sound preferences from the command file.")
        end
    end
end

-- Restore only unacknowledged requests from THIS backend session after a UI
-- hot reload. Old game sessions and old car selections cannot be replayed.
local stored = vise.storage.get("commands")
if type(stored) == "table" then
    for _, request in ipairs(stored) do
        if type(request) == "table" and request.session == SESSION and type(request.id) == "number" then
            nextId = math.max(nextId, request.id)
            if #pending < 32 then table.insert(pending, request) end
        end
    end
end

-- Guard only saves made through this UI. VI-Stance still owns all disk writes.
local savePrompt, saveWarning, saveUntil = nil, nil, 0
local function warnSave(message)
    savePrompt, saveWarning, saveUntil = nil, message, clock + 3
    return false
end
local function slotKey(slot)
    return table.concat(state.values, ",") .. "|" .. table.concat(state.air.presets[slot], ",")
end
local function checkPrompt()
    if not visible or not state.online or not state.selected or not state.loaded then
        savePrompt, saveWarning = nil, nil
        return
    end
    if saveWarning and clock >= saveUntil then saveWarning = nil end
    local p = savePrompt
    if p and (clock >= p.untilTime or state.generation ~= p.car or not state.air
        or state.air.transition or state.air.mask ~= p.mask or slotKey(p.slot) ~= p.key) then
        savePrompt = nil
    end
end
local function allowSave(command)
    local slot = tonumber(command:match("^air_save_([123])$") or "")
    if not slot and command ~= "save" then
        savePrompt, saveWarning = nil, nil
        return true
    end
    confirmDelete = false
    if not state.air or state.air.transition or not state.applied then
        return warnSave("Wait for the car to settle, then save again.")
    end
    for _,req in ipairs(pending) do
        if req.command ~= "ui_open" and req.command ~= "ui_close" then
            return warnSave("Wait for pending changes, then save again.")
        end
    end
    checkPrompt()
    saveWarning = nil
    if slot and bit32.band(state.air.mask,bit32.lshift(1,slot-1)) ~= 0 then
        if not savePrompt or savePrompt.slot ~= slot then
            savePrompt = {slot=slot, car=state.generation, key=slotKey(slot),
                          mask=state.air.mask, started=clock, untilTime=clock+5}
            return false
        end
        -- Ignore accidental double clicks.
        if clock - savePrompt.started < 0.4 then return false end
    end
    savePrompt = nil
    return true
end

local function enqueue(command)
    local global = string.sub(command, 1, 9) == "air_bind_" or string.sub(command, 1, 11) == "air_unbind_"
        or command == "shop_on" or command == "shop_off"
    if not state.online or (not global and (not state.selected or not state.loaded)) then
        localMessage = "Get in a car or on a motorbike first."
        return
    end
    if not allowSave(command) then return end
    if #pending >= 32 then localMessage = "Waiting for pending changes..." return end
    nextId = math.max(nextId, state.ack) + 1
    table.insert(pending, {id = nextId, session = SESSION, generation = state.generation, command = command})
    dirty = true
    localMessage = ""
end

local function reportVisibility(open)
    if not state.online then return end
    if #pending >= 32 then return end -- backend lease expires if delivery stops
    nextId = math.max(nextId, state.ack) + 1
    table.insert(pending, {id = nextId, session = SESSION, generation = state.generation,
        command = open and "ui_open" or "ui_close"})
    dirty = true
    reportedVisible = open
    lastHeartbeat = clock
end

local function pendingEdits()
    for _, request in ipairs(pending) do
        if request.command ~= "ui_open" and request.command ~= "ui_close" then return true end
    end
    return false
end

-- Optional phone app (phone-app/): when its files are installed it runs beside this panel, in this
-- script, and sends its commands through this panel's queue. F6 keeps working; without the app
-- nothing changes.
local phone = nil
do
    local found, PhoneApp = pcall(require, "vise_stance_app")
    if found and type(PhoneApp) == "table" and type(PhoneApp.new) == "function" then
        local made, app = pcall(PhoneApp.new, {address = ADDRESS, session = SESSION,
            panel_visible = function() return visible end,
            read = function(address, size)
                local ok, bytes = pcall(vise.memory.read, address, size)
                return ok and bytes or nil
            end,
            queue = function(command)
                if not state.online or #pending >= 32 then return false end
                nextId = math.max(nextId, state.ack) + 1
                table.insert(pending, {id = nextId, session = SESSION, generation = state.generation, command = command})
                dirty = true
                return true
            end})
        if made then phone = app else vise.log("VI-Stance: the phone app did not start: " .. tostring(app)) end
    end
end

local function action(index)
    if index == 4 then savePrompt, saveWarning = nil, nil end
    if index == 4 and not confirmDelete then
        confirmDelete = true
        localMessage = "Press Delete profile again to remove the profile AND Airfit presets."
        return
    end
    local item = actions[index]
    if item == suvAction then
        enqueue(bit32.band(state.shopFlags,8) ~= 0 and "shop_suv_off" or "shop_suv_on")
        confirmDelete = false
        return
    end
    if item == shopAction then
        enqueue((state.shop or 0) > 0 and "shop_off" or "shop_on")
        confirmDelete = false
        return
    end
    enqueue(item.key and item.key .. "_reset" or item.command)
    confirmDelete = false
end

local function repeatInput(key, pad)
    local down = vise.input.is_down(key) or (pad and vise.input.pad_is_down(pad))
    local entry = repeats[key]
    if not down then repeats[key] = nil return false end
    if not entry then repeats[key] = {next = clock + 0.35} return true end
    if clock >= entry.next then entry.next = clock + 0.09 return true end
    return false
end

-- Add-on models may not be in the built-in catalogue. Ask the game on the
-- script tick, never during rendering, and keep the full 64-bit model ID.
local function lookupName(model)
    local label = vise.native.call("VEHICLE::GET_DISPLAY_NAME_FROM_VEHICLE_MODEL", "u64->u32", "0x" .. model)
    if type(label) ~= "number" or label == 0 then return nil end
    local data = buffer.create(256)
    local n = vise.native.call("VISE::_GET_TEXT_LABEL", "u32,buf,i32->i32", label, data, 256)
    if type(n) ~= "number" or n < 1 or n > 64 then return nil end
    local text = textAt(data,0,n)
    if text ~= "" and text ~= "NULL" then return text end
end
-- AirRideFX 0.4.2 | car Airfit observer. No writes to car or preset data.
local fx = {
    compressor = 2, level = 1, ready = -100, tail = -100,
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

local function suspend(t, reason)
    if fx.paused then fx.pauseReason = reason return end
    fx.paused, fx.preview = true, nil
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
                {level = fx.level, compressor = fx.compressor})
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
end

local function airridefx_update(sample, now)
    if fx.disabled then return end
    local ok, err = pcall(observeWithPause, sample, now)
    if not ok then
        stopVoice()
        fx.disabled = true
        pcall(vise.log, "[AirRideFX] disabled for this session: " .. tostring(err))
    end
end
-- F6 buttons operate locally. Never pass these commands to the stance backend.
local function fxAction(command)
    if command == "fx_level" then
        fx.level = fx.level % 3 + 1
        fx.edited, fx.save, fx.due = true, true, nil
    elseif command == "fx_pump" then
        fx.status = nil
        fx.compressor = fx.compressor % 3 + 1
        fx.edited, fx.save, fx.due = true, true, nil
    elseif command == "fx_down" then fx.preview = "down"
    elseif command == "fx_up" then fx.preview = fx.compressor == 2 and "fill" or "up"
    elseif command == "fx_demo" then fx.preview = "compressor"
    else enqueue(command) end
end
-- End AirRideFX

-- One tap sends the same command as Apply. Guard against modifier chords,
-- hot-reloads with the key held, other vehicles, and changing selection.
local alt = {held = true, blockUntil = -10, status = ""}
local function altChord()
    -- Keep WASD available for driving. Ignore shortcuts and the radio wheel.
    for _, key in ipairs({9,13,16,17,27,32,81,79,1,2,4,5,6}) do
        if vise.input.is_down(key) then return true end
    end
    for key = 0x70, 0x7B do if vise.input.is_down(key) then return true end end
    for key = 0x30, 0x5A do
        if key ~= 65 and key ~= 68 and key ~= 83 and key ~= 87 and vise.input.is_down(key) then return true end
    end
    return false
end
local function seated()
    local ped = vise.native.call("PLAYER::PLAYER_PED_ID", "->h")
    if not ped or not vise.native.handle_valid(ped) then return false end
    local vehicle = vise.native.call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    return vehicle ~= nil and vise.native.handle_valid(vehicle)
end
local function altTick(s, now)
    local left, right = vise.input.is_down(0xA4), vise.input.is_down(0xA5)
    local down = left or right
    local pressed = down and not alt.held
    local released = alt.held and not down
    alt.held = down
    if not down and not released then return end
    if (left and right) or not s or not s.online or visible or s.input_locked or
        not s.selected or not s.loaded or s.bike or s.air.rigid or s.air.capture > 0 or
        s.air.transition or now < alt.blockUntil or altChord() then
        alt.tap = nil
        return
    end
    if pressed then alt.tap = {time=now, car=s.generation, right=right} end
    local tap = alt.tap
    if not tap then return end
    -- Cancel a chord or a crossover even when both events share a frame.
    -- Keep the right tap shorter than the user's TrueKeys hold_ms of 220.
    local maxTime = tap.right and 0.18 or 0.45
    if (down and tap.right ~= right) or now-tap.time > maxTime or tap.car ~= s.generation then
        alt.tap = nil
        return
    end
    if not released then return end
    alt.tap = nil
    if pendingEdits() or #pending >= 32 then return end
    local a = s.air
    local function distance(p)
        return math.abs(p[1]-s.values[1])+math.abs(p[4]-s.values[6])
    end
    local go
    if tap.right then
        if bit32.band(a.mask,4) == 0 then
            alt.status = "Save Preset 3 on this car first."
            return
        end
        go = 3
    else
        if bit32.band(a.mask,3) ~= 3 then
            alt.status = "Left Alt needs saved presets 1 and 2"
            return
        end
        local p1, p2 = a.presets[1], a.presets[2]
        if p1[1]==p2[1] and p1[4]==p2[4] then
            alt.status = "Left Alt: both heights are the same"
            return
        end
        -- From the third position, return to ride height before lowering.
        local atThird = bit32.band(a.mask,4) ~= 0 and a.active==3 and distance(a.presets[3])==0
        if atThird and distance(p2)>0 then go=2
        elseif distance(p1)==distance(p2) then go=a.active==1 and 2 or 1
        else go=distance(p1)<distance(p2) and 2 or 1 end
    end
    if not seated() then return end
    enqueue("air_apply_"..go)
    alt.blockUntil = now+0.35
    alt.status = (tap.right and "Right" or "Left").." Alt requested preset "..go
end
local function pollAlt(s, now)
    if alt.failed then return end
    local ok,reason=pcall(altTick,s,now)
    if not ok then
        alt.failed=true
        alt.status="Alt keys unavailable. Check the VISE log."
        pcall(vise.log,"[AirRideFX] Alt keys: "..tostring(reason))
    end
end

local retryNameAt = 0
vise.on_tick(function(dt)
    clock += math.clamp(dt or 0, 0, 1)
    local latest = snapshot()
    airridefx_update(latest, clock)
    if latest then
        if latest.generation ~= state.generation then confirmDelete = false end
        if latest.selected and latest.name == "" then
            if latest.model == state.model then latest.name = state.name end
            if latest.name == "" and (latest.model ~= state.model or clock >= retryNameAt) then
                local ok,name = pcall(lookupName,latest.model)
                if ok and name then latest.name = name end
                retryNameAt = clock + 2
            end
        end
        state = latest
        local modeActions = if latest.air.rigid then staticActions else airfitActions
        local nextRows = if latest.bike then bikeRows else carRows
        local nextActions = if latest.bike then profileActions elseif latest.drift then driftActions else carActions
        if bit32.band(latest.shopFlags,4) ~= 0 and not latest.bike then nextActions = suvActions[nextActions] end
        if airActions ~= modeActions or rows ~= nextRows or actions ~= nextActions then
            if rows ~= nextRows then
                rows=nextRows
                selected=1
                repeats={}
                scroll=0
                pointerReady=false
            elseif actions ~= nextActions then
                if selected > #rows + #actions then
                    selected += #nextActions - #actions
                elseif selected > #rows + #nextActions then
                    selected = #rows + #nextActions
                end
                repeats = {}
                pointerReady = false
            end
            airActions = modeActions
            actions = nextActions
            selectable = #rows + #actions + #airActions
            if selected > selectable then selected = selectable end
            confirmDelete = false
        end
        nextId = math.max(nextId, state.ack)
        local remaining = {}
        for _, request in ipairs(pending) do
            if request.id > state.ack then table.insert(remaining, request) end
        end
        if #remaining ~= #pending then pending = remaining dirty = true end
    else
        state.online = false
    end
    if fx.paused then alt.tap, alt.held = nil, true
    else pollAlt(latest, clock) end
    checkPrompt()
    if visible and reportedVisible == nil then lastRenderAt = clock end
    if visible and clock - lastRenderAt > 0.75 then
        visible = false
        confirmDelete = false
        localMessage = "Panel rendering stopped; game input released."
        vise.log("VI-Stance: " .. localMessage)
    end
    if vise.input.just_pressed("F6") then
        savePrompt, saveWarning = nil, nil
        visible = not visible
        if visible then lastRenderAt = clock end
        useGame = false
        confirmDelete = false
        repeats = {}
    end
    if visible then
        if (not state.air or state.air.capture == 0) and (vise.input.just_pressed("ESCAPE") or vise.input.pad_just_pressed("B")) then
            visible = false
            confirmDelete = false
        elseif not state.air or state.air.capture == 0 then
            if repeatInput("UP", "DPAD_UP") then moveSelection(-1) end
            if repeatInput("DOWN", "DPAD_DOWN") then moveSelection(1) end
            local edit = rows[selected] or actions[selected - #rows]
            if edit and edit.key then
                if repeatInput("LEFT", "DPAD_LEFT") then enqueue(edit.key .. "_down") end
                if repeatInput("RIGHT", "DPAD_RIGHT") then enqueue(edit.key .. "_up") end
            end
            if vise.input.just_pressed("ENTER") or vise.input.pad_just_pressed("A") then
                if selected <= #rows then enqueue(rows[selected].key .. "_reset")
                elseif selected <= #rows + #actions then action(selected - #rows)
                else fxAction(airActions[selected - #rows - #actions]) end
            end
            if vise.input.is_down("CTRL") and vise.input.just_pressed("S") then enqueue("save") end
        end
    end
    if phone then
        local ok, err = pcall(phone.tick, dt)
        if not ok then
            pcall(phone.unload, "error")
            phone = nil
            vise.log("VI-Stance: optional phone disabled; F6 remains available: " .. tostring(err))
        end
    end
    -- In frame generation safe mode the bridge exists, but on_hud is never
    -- dispatched. Detect actual frames, not the version or enabled settings.
    -- Latch one renderer per opening to avoid handling a click twice.
    if visible and pointerMode() and (useGame or clock-lastHudAt>0.18) then
        local p=state.pointer
        if bit32.band(p.flags,2)~=0 and p.width>0 and p.height>0 then
            local ok,err=pcall(function()
                if not gameHUD then gameHUD=require("vi_stance_hud") end
                local logical=gameHUD.begin(p)
                if not logical then return end
                if not useGame then pointerReady=false scroll=0 end
                useGame=true
                nativeUI,state.pointer=gameHUD,logical
                drawPanel()
                if not announced then
                    vise.log("VI-Stance F6: game HUD active; sprites=" .. gameHUD.count())
                    announced=true
                end
            end)
            nativeUI,state.pointer=vise.ui,p
            if not ok then
                canvas=nil
                table.clear(colors)
                pointerReady=false
                visible=false
                vise.log("VI-Stance F6: game HUD unavailable; input released: " .. tostring(err))
            end
        else
            pointerReady=false
        end
    end
    -- A short renewable lease releases gameplay even if this script crashes,
    -- hot-reloads, or stops getting ticks. Control reports are not car edits.
    if visible ~= reportedVisible or (visible and clock - lastHeartbeat >= 0.25) then
        reportVisibility(visible)
    end
    -- Render callbacks only enqueue. Disk persistence is event-driven on the
    -- script tick, never per rendered frame, and never writes vehicle profiles.
    if dirty then
        local ok = vise.storage.set("commands", #pending > 0 and pending or nil)
        if ok then dirty = false else localMessage = "Could not send changes; retrying." end
    end
end)

local function rowText(index, row, value)
    local label = (selected == index and "> " or "  ") .. row.label
    local ok, left = pcall(panel.measure_text, label)
    local okValue, right = pcall(panel.measure_text, value)
    local okSpace, space = pcall(panel.measure_text, " ")
    if ok and okValue and okSpace and space > 0 then
        return label .. string.rep(" ", math.clamp(math.floor((220 - left - right) / space), 1, 80)) .. value
    end
    return string.format("%s %-18s %8s", selected == index and ">" or " ", row.label, value)
end

local function drawAdjustment(i, row, value)
    panel.push_color("text", selected == i and 0.35 or 0.90, selected == i and 0.87 or 0.93, 1, 1)
    panel.text(rowText(i, row, value))
    panel.same_line()
    if panel.button("RESET##" .. row.key) then enqueue(row.key .. "_reset") end
    panel.same_line()
    if panel.button("-##" .. row.key) then enqueue(row.key .. "_down") end
    panel.same_line()
    if panel.button("+##" .. row.key) then enqueue(row.key .. "_up") end
    panel.pop_color(1)
end

local function bindName(binding)
    local key, mods = binding[1], binding[2]
    if key == 0 then return "Unbound" end
    local name
    if key >= 48 and key <= 90 then name = string.char(key)
    elseif key >= 112 and key <= 135 then name = "F" .. tostring(key - 111)
    elseif key >= 96 and key <= 105 then name = "Num" .. tostring(key - 96)
    else name = ({[8]="Backspace",[9]="Tab",[13]="Enter",[27]="Esc",[32]="Space",[37]="Left",[38]="Up",[39]="Right",[40]="Down",[46]="Delete"})[key] or ("VK " .. tostring(key)) end
    return (bit32.band(mods,1) ~= 0 and "Ctrl+" or "") .. (bit32.band(mods,2) ~= 0 and "Shift+" or "") .. (bit32.band(mods,4) ~= 0 and "Alt+" or "") .. name
end
local function airSelected(command)
    for i, value in ipairs(airActions) do if value == command then return selected == #rows + #actions + i end end
    return false
end
local function airButton(label, command)
    if airSelected(command) then label = "> " .. label end
    if panel.button(label .. "##" .. command) then fxAction(command) end
end
local function drawPresets()
    local air = state.air
    if not air then return end
    panel.separator()
    panel.text("PRESETS / SAVE GUARD")
    if saveWarning then panel.text(saveWarning)
    elseif savePrompt then
        local i = savePrompt.slot
        panel.text(string.format("Replace %d with F %d / R %d mm? Confirm within 5s.",
            i,state.values[1],state.values[6]))
    end
    for i = 1, 3 do
        local saved = bit32.band(air.mask, bit32.lshift(1, i - 1)) ~= 0
        local values = air.presets[i]
        panel.text("Preset " .. i .. (air.active == i and " [selected]" or "") .. (saved and string.format("   F %d mm / R %d mm",values[1],values[4]) or " - empty"))
        airButton("Apply " .. i, "air_apply_" .. i); panel.same_line()
        local confirm = savePrompt and savePrompt.slot == i
        airButton((confirm and "Confirm " or "Save Preset ") .. i, "air_save_" .. i); panel.same_line()
        airButton("Bind: " .. bindName(air.binds[i]), "air_bind_" .. i); panel.same_line()
        airButton("Clear bind", "air_unbind_" .. i)
    end
    if air.capture > 0 then panel.text("Preset " .. air.capture .. ": press a key; Ctrl/Shift/Alt allowed. Escape cancels.") end
end
local function drawSuspensionMode()
    local air = state.air
    if not air then return end
    panel.separator()
    panel.text("SUSPENSION MODE"); panel.same_line()
    airButton((air.rigid and "[ ] " or "[x] ") .. "Airfit", "air_mode_airfit"); panel.same_line()
    airButton((air.rigid and "[x] " or "[ ] ") .. "Static", "air_mode_static")
    if air.rigid then
        panel.text("Rigid suspension. Presets and adjustments remain available.")
        return
    end
    local _, autoChanged = panel.checkbox((airSelected("air_auto") and "> " or "") .. "Automatic stop / moving / parked##air_auto", air.automatic)
    if autoChanged then enqueue("air_auto") end
    airButton("Moving: Preset " .. air.moving, "air_moving"); panel.same_line()
    airButton("Stopped: Preset " .. air.stopped, "air_stopped")
    airButton(air.parked > 0 and "Parked: Preset " .. air.parked or "Parked: Off", "air_parked")
    panel.text("Parked: 0.5 s delay on engine off / restart. Off: speed only.")
    if air.automatic then panel.text("State: " .. (({[0]="Waiting for vehicle state",[1]="Stopped",[2]="Moving",[3]="Parked (engine off)"})[air.motion] or "Unknown")) end
    panel.text("Transition order:")
    airButton((air.order == 1 and "[x] " or "[ ] ") .. "Front first", "air_order_front"); panel.same_line()
    airButton((air.order == 2 and "[x] " or "[ ] ") .. "Rear first", "air_order_rear"); panel.same_line()
    airButton((air.order == 0 and "[x] " or "[ ] ") .. (state.bike and "Both wheels" or "All four"), "air_order_all")
    panel.text(string.format("Total transition time: %.2f s", air.duration / 1000))
    airButton("Duration -", "air_faster"); panel.same_line(); airButton("Duration +", "air_slower")
    panel.separator()
    panel.text("AIRRIDEFX  0.4.2   /   All cars")
    airButton("Sound: " .. fx.levels[fx.level], "fx_level"); panel.same_line()
    airButton("Compressor: " .. fx.modes[fx.compressor], "fx_pump")
    airButton("Test drop", "fx_down"); panel.same_line()
    airButton(fx.compressor == 2 and "Rise + pump" or "Test rise", "fx_up"); panel.same_line()
    airButton("Test pump", "fx_demo")
    if state.bike then panel.text("Preview only on bikes.")
    elseif fx.level == 3 then panel.text("Turn sound on to preview.")
    else
        panel.text("F6 closed: Left Alt 1/2 | Right Alt 3")
        if alt.status ~= "" then panel.text(alt.status) end
        panel.text(fx.location or (spatialAvailable() and "3D: camera listener" or "Distance only (VISE 0.5+ for 3D)"))
        if fx.pauseReason then panel.text("Last pause: "..fx.pauseReason)
        else panel.text("Test buttons play centred audio.") end
        if fx.status then panel.text(fx.status) end
    end
    if air.transition then panel.text(string.format("Transition: %d%%", math.floor(air.progress / 10)))
    elseif air.manual and air.automatic then panel.text("Manual override until the next movement / engine state change.") end
end

drawPanel=function()
    if not visible then pointerReady=false return end
    panel.push_color("window_bg", 0.035, 0.055, 0.09, 0.97)
    panel.push_color("title_bg", 0.06, 0.19, 0.30, 1)
    panel.push_color("border", 0.14, 0.64, 0.83, 0.9)
    panel.push_color("button", 0.08, 0.19, 0.27, 1)
    panel.push_color("button_hover", 0.12, 0.42, 0.58, 1)
    panel.window("VI-Stance 0.8.7-alpha.1", function()
        if not state.online then panel.text("VI-Stance is not ready.")
        elseif not state.selected then panel.text("Get in a car or on a motorbike.")
        else
            panel.text(state.name ~= "" and state.name or "Unknown vehicle")
            if state.air and state.air.rigid then panel.same_line() panel.text(state.air.staticSlot > 0 and "STATIC / Preset " .. state.air.staticSlot or "STATIC") end
            panel.text(state.applied and "Settings applied" or "Waiting for vehicle geometry...")
        end
        if state.online then
            local camera = state.pointer and bit32.band(state.pointer.flags, 4) ~= 0
            panel.text(state.input_locked and (camera and "CAMERA (Ctrl held) - release Ctrl to return to UI" or "Driving/actions locked; hold Ctrl for camera") or "Acquiring game input...")
        end
        panel.separator()
        for i, row in ipairs(rows) do
            if i == 1 then panel.text("FRONT") elseif row.valueIndex == 6 then panel.separator() panel.text("REAR") end
            local value = "--"
            if state.selected then
                local n=state.values[row.valueIndex]
                value = row.percent and string.format("%d%%", n) or
                    row.camber and string.format("%.1f deg", n / 10) or string.format("%d mm", n)
            end
            drawAdjustment(i, row, value)
        end
        panel.separator()
        for i, item in ipairs(actions) do
            if item == shopAction then
                panel.separator()
                local status = state.shop or 0
                local prefix = selected == i + #rows and "> " or ""
                if panel.button(prefix .. "Shop access: " .. (status > 0 and "ON" or "OFF") .. "##shop") then action(i) end
                panel.same_line()
                local both = bit32.band(state.shopFlags or 0,3) == 3
                panel.text((both and status == 3) and "PV cleared: vehicle + kit" or shopStatus[status] or "Pay 'n' Spray / Mod Shop")
                continue
            end
            if item == suvAction then
                local prefix = selected == i + #rows and "> " or ""
                local enabled = bit32.band(state.shopFlags,8) ~= 0
                if panel.button(prefix .. "Patriot SUV tags: " .. (enabled and "ON" or "OFF") .. "##shop_suv") then action(i) end
                continue
            end
            if item.axle then
                drawAdjustment(i + #rows, item, string.format("%.2f", state.grip[item.axle] / 100))
                continue
            end
            local label = item.label
            if item.command == "drift_steering" then
                panel.separator()
                label ..= state.drift and ": ON" or ": OFF"
            end
            if i == 4 and confirmDelete then label = "Confirm deletion" end
            if selected == i + #rows then label = "> " .. label end
            if panel.button(label .. "##action" .. tostring(i)) then action(i) end
            if i < 4 then panel.same_line() end
        end
        if state.drift then panel.text("Road grip: 0.50-2.50 | Step 0.05 | RESET: 1.15") end
        drawPresets()
        drawSuspensionMode()
        if localMessage ~= "" then panel.text(localMessage)
        elseif pendingEdits() then panel.text("Applying changes...")
        elseif state.feedback ~= "" then panel.text(state.feedback) end
        panel.separator()
        panel.text("F6: close | Mouse: UI | Hold Ctrl: camera | Wheel: scroll")
        panel.text("Enter/A: RESET or selected action  |  Ctrl+S: save")
        panel.text(state.bike and "Front / rear height: -200 to +200 mm, step 5 mm" or "Height/track: -200 to +200 mm, step 5 mm | Camber: 0.1 deg")
        panel.text("Diameter: 75-120% | Wheel width: 75-150% | step 1%, RESET 100%")
        panel.text("Wheel size: tire + rim. Ride height remains a separate setting.")
        if panel.button("Close##stance") then visible = false confirmDelete = false end
    end, {x = 40, y = 110, w = 640, h = 0, auto_resize = true, no_resize = true})
    panel.pop_color(5)
    lastRenderAt = clock
end

if nativeUI and nativeUI.on_hud then
    nativeUI.on_hud(function()
        pcall(audioWatchdog)
        lastHudAt=clock
        if not useGame then drawPanel() end
    end)
end

vise.on_unload(function(reason)
    if phone then pcall(phone.unload, reason) end
    visible = false
    reportVisibility(false)
    -- Unload handlers may persist cleanup through the official storage API.
    if dirty then pcall(vise.storage.set, "commands", pending) end
end)

