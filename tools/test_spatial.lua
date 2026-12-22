-- Run from the repository root with Lua 5.3+. Only the sound observer
-- is plain Lua. Load it from the installed template to prevent test drift.
local function observer(api)
    local file = assert(io.open("plugins/vi-stance/ui/vi_stance.luau","r"))
    local src = file:read("*a")
    file:close()
    local section = assert(src:match("(%-%- AirRideFX [^\n]+ | car Airfit observer.-)%-%- End AirRideFX"))
    local chunk = "local vise = ...\n" .. section .. "\nreturn airridefx_update, fxAction, fx"
    return assert(load(chunk,"observer"))(api)
end

local cam, pos, handle, exists, model, failed, finished, now
local events = {}
local function record(key, ...)
    events[#events+1] = {key, ...}
end
local function last(key)
    for i = #events,1,-1 do
        if events[i][1] == key then return table.unpack(events[i],2) end
    end
end
local function count(key)
    local total = 0
    for _,v in ipairs(events) do if v[1] == key then total=total+1 end end
    return total
end
local function native(name,sig,arg,b)
    if name == "PLAYER::PLAYER_PED_ID" and sig == "->h" then return "Jason" end
    if name == "PED::GET_VEHICLE_PED_IS_USING" and sig == "h,b->h" and arg=="Jason" and b==false then return handle end
    if name == "PLAYER::GET_PLAYERS_LAST_VEHICLE" and sig == "->h" then return "car" end
    if name == "ENTITY::DOES_ENTITY_EXIST" and sig == "h->b" then return exists and arg=="car" end
    if name == "ENTITY::GET_ENTITY_MODEL" and sig == "h->u64" then return model end
    if name == "ENTITY::GET_ENTITY_COORDS" and sig == "h,b->v3" and arg=="car" and b==false then return table.unpack(pos) end
    if name == "CAMERA::GET_FINAL_RENDERED_CAM_COORD" and sig == "->v3" then return cam[1],cam[2],cam[3] end
    if name == "CAMERA::GET_FINAL_RENDERED_CAM_ROT" and sig == "i32->v3" and arg==2 then return 0,0,cam[4] end
    error("Unexpected native " .. name)
end
local function flat(path) record("flat",path) return true end
local audio = {
    play = flat,
    listener = function(...) record("ears",...) end,
    play_at = function(...)
        record("start",...)
        if not failed then return 100+count("start") end
    end,
    move = function(...) record("move",...) return not finished end,
    stop = function(id) record("stop",id) return true end
}
local sample, action, fx, car, air
local function step(height,moving,progress,dt)
    now=now+(dt or 0.04)
    car.values[1],car.values[6]=height,height
    air.transition,air.progress=moving,progress
    sample(car,now)
    assert(not fx.disabled)
end
local function reset(legacy)
    events,now,handle,exists,model,failed,finished={},0,"car",true,"0xABCD000000000001",false,false
    cam,pos={10,20,3,0},{-30,20,3}
    sample,action,fx=observer({
        audio=legacy and {play=flat} or audio,
        native={call=native,handle_valid=function(v)return v~=nil and v~=0 end},
        log=function(m) record("log",m) end
    })
    air={duration=3000,transition=false,progress=0,capture=0}
    car={selected=true,online=true,loaded=true,generation="A",model="abcd000000000001",air=air,values={}}
    step(0,false,0)
end

-- Start beyond hearing distance, approach, cross, cut to a different
-- camera and finish the combined refill while the player is on foot.
reset()
step(4,true,100)
local path,x,y,z,opts=last("start")
assert(events[1][1]=="ears" and events[2][1]=="start")
assert(path=="airridefx/fill_2750.wav" and x==-30 and y==20 and z==3)
assert(opts.near==4 and opts.far==32 and opts.volume==1)
handle=0
for i=1,80 do
    pos[1]=-30+i*0.6
    step(math.min(60,4+i),i<60,math.min(1000,100+i*15),0.05)
    local id,mx=last("move")
    assert(id==101 and mx==pos[1])
end
cam={5,4,12,math.pi/2}
step(60,false,1000)
local cx,cy,cz,h=last("ears")
assert(cx==5 and cy==4 and cz==12 and h==math.pi/2)
assert(count("start")==1 and count("flat")==0 and count("move")==81)
finished=true
step(60,false,0)
step(60,false,0)
assert(count("move")==82 and not fx.voice)

reset()
handle=0
fx.compressor=1
step(-5,true,150)
step(-58,true,950)
step(-60,false,1000)
for i=1,7 do step(-60,false,0,0.40) end
assert(last("start")=="airridefx/compressor.wav" and count("start")==2)
assert(last("stop")==101)
car.generation="B"
step(-60,false,0)
assert(last("stop")==102 and not fx.voice and count("flat")==0)

for _,reason in ipairs({"mute","despawn","camera","invalid","switch","offline","unselect","rigid"}) do
    reset()
    step(-5,true,150)
    if reason=="mute" then action("fx_level") action("fx_level")
    elseif reason=="despawn" then exists=false
    elseif reason=="camera" then cam=nil
    elseif reason=="invalid" then pos[1]=0/0
    elseif reason=="switch" then car.generation="new"
    elseif reason=="offline" then car.online=false
    elseif reason=="unselect" then car.selected=false
    else air.rigid=true end
    step(-8,true,200)
    assert(last("stop")==101 and not fx.voice and count("flat")==0,reason)
end
reset()
model="0x0000000000000002"
step(-15,true,200)
assert(count("start")==0 and count("flat")==0)
reset()
failed=true
step(8,true,200)
assert(count("start")==2 and count("flat")==0 and not fx.voice)
reset()
action("fx_level")
step(-7,true,100)
assert(last("start")=="airridefx/soft_down_2750.wav")
step(5,true,10)
assert(last("stop")==101 and last("start")=="airridefx/soft_fill_3000.wav")
action("fx_demo")
step(7,true,50)
assert(last("stop")==102 and last("flat")=="airridefx/soft_compressor.wav")

for _,distance in ipairs({3,8,9,19,20,40}) do
    reset(true)
    pos[1]=cam[1]+distance
    step(-10,true,100)
    if distance>=20 then assert(count("flat")==0)
    elseif distance>8 then assert(last("flat")=="airridefx/soft_down_2750.wav")
    else assert(last("flat")=="airridefx/down_2750.wav") end
end
print("PASS: spatial motion, listener cuts, delayed pump, cancellation, previews and legacy distance")
