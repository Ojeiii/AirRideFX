local new=assert(dofile('scripts/lib/airridefx.luau')).new
local t,menu,wheel=0,false,false
local starts,stops={},{}
local function start(path)
 assert(not menu or path:find("silence"))
 assert(io.open("scripts/"..path,"rb")):close()
 starts[#starts+1]=path
 return #starts
end
local fake={log=print,time={clock=function()return t end},input={is_down=function(k)return wheel and k==9 end},
 native={handle_valid=function()return true end,call=function(n,sig)
  if n=="MISC::GET_GAME_TIMER" then return t*1000 end
  if n=="MISC::_GET_PAUSE_STATE_FLAGS" then return menu end
  if sig=="->h" or sig=="h,b->h" then return 12 end
  if sig=="h->b" then return true end
  if sig=="h->u64" then return "0x0012" end
  if sig:match('v3$') then return 0,0,0 end
  return false
 end},
 audio={play=start,play_at=start,move=function()return true end,listener=function()end,
  stop=function(id)stops[id]=true return true end}}
local update,action,fx,watch,note,spatial,shutdown=new(fake,error)
local s={online=true,selected=true,loaded=true,applied=true,generation=1,model="0012",
 values={0,0,0,0,0,0},air={rigid=false,transition=false,progress=0,duration=3000},ack=0}
local function step(dt)
 t=t+dt
 update(s,t)
 assert(not fx.disabled)
end
local function cmd(key,i,d)
 note(key,s.ack+1,s,t)
 s.ack=s.ack+1
 s.values[i]=s.values[i]+d
 step(.1)
end
step(.05)
cmd("front_height_up",1,5)
cmd("rear_height_down",6,-5)
assert(#starts==2 and starts[1]:match("trimup") and starts[2]:match("trimdown"))
cmd("rear_height_down",6,0)
cmd("front_width_up",3,5)
cmd("load",1,30)
cmd("reset",6,5)
s.bike=true cmd("front_height_up",1,5) s.bike=false
s.air.rigid=true cmd("front_height_up",1,5) s.air.rigid=false
s.applied=false cmd("front_height_up",1,5) s.applied=true
action("fx_trim") cmd("rear_height_up",6,5) action("fx_trim")
action("fx_level") action("fx_level") cmd("front_height_up",1,5) action("fx_level")
step(.5)
assert(#starts==2)
note("front_height_up",s.ack+1,s,t)
s.values[1]=110 step(.05) assert(#starts==2)
s.generation=2 s.ack=s.ack+1 step(.1)
assert(#starts==2)
cmd("front_height_reset",1,-110)
assert(#starts==3 and starts[3]:match("trimdown"))
menu=true step(.01)
assert(stops[3] and fx.paused)
cmd("rear_height_down",6,-5)
menu=false step(.05) assert(#starts==3)
wheel=true step(.03) step(.15) assert(fx.paused)
cmd("front_height_up",1,5)
wheel=false step(.05) assert(#starts==3)
-- A delayed sequence of 80 slider updates should sound during the drag.
local first=s.ack
for i=1,80 do
 note("set_5_"..i,first+i,s,t)
 if i>3 then s.ack=first+i-3 s.values[6]=i*5-200 end
 step(.01)
end
local n=#starts
assert(n>=11 and n<=14,n)
s.ack=first+80 s.values[6]=200
step(.05) step(.08)
n=#starts
for i=1,40 do step(.05) end
assert(#starts==n)
-- The companion sound must not reset the original pump's playback cursor.
s.air.transition=true s.air.progress=100 s.values[1]=15 step(.05)
assert(starts[#starts]:match("fill_"))
local fill=fx.voice
s.air.transition=false s.air.progress=1000 step(.05)
for i=1,7 do step(.5) end
cmd("front_height_up",1,5)
assert(fx.voice==fill and not stops[fill] and starts[#starts]:match("trimup"))
menu=true step(.01) assert(stops[fill] and stops[#starts])
menu=false step(.05)
assert(starts[#starts]:match("pump_"))
shutdown()
fake.audio.play_at=nil
action("fx_level") step(.3)
cmd("rear_height_down",6,-5)
assert(starts[#starts]:match("soft_trimdown"))
print("PASS: trim direction, reset, limits, invalid edits, mute, stale car, pauses, rapid drag, pump overlap and legacy quiet")
