-- Stub only the VISE calls. Run the shipping observer.
local file=assert(io.open('plugins/vi-stance/ui/vi_stance.luau','r'))
local src=file:read('*a') file:close()
local code=assert(src:match('(%-%- AirRideFX [^\n]+ | car Airfit observer.-)%-%- End AirRideFX'))
local factory=assert(load('local vise=...\n'..code..'\nreturn airridefx_update,fxAction,fx,audioWatchdog'))
local time,game,menu,unavailable,idx,clips,stops,s,update,action,fx,watch,alive
local keys={}
local function native(n,sig,group,hash)
 if n=='PAD::IS_CONTROL_PRESSED' then
  if keys.error then error('unsupported') end
  assert(group==0 and hash==333 and sig=='i32,u32->b')
  return keys.action
 end
 if n=='GRAPHICS::_IS_ANIMPOSTFX_STACKHASH_PLAYING' then
  assert(sig=='u32->b' and group==0xF4089660)
  return keys.blur
 end
 if n=='MISC::_GET_PAUSE_STATE_FLAGS' then
  assert(sig=='->b')
  if unavailable then error('unknown native') end
  return menu
 end
 if n=='MISC::GET_GAME_TIMER' then assert(sig=='->i32') return game end
 if sig=='->h' or sig=='h,b->h' then return 'car' end
 if sig=='h->b' then return true end
 if sig=='h->u64' then return '0x0012' end
 if sig:match('v3$') then return 0,0,0 end
 error(n)
end
local function start(path)
 assert(not menu or path=='airridefx/silence.wav','played while in map')
 local f=assert(io.open('scripts/'..path,'rb')) f:close()
 clips[#clips+1]=path:sub(11,-5)
 idx=idx+1
 return idx
end
local function step(dt,h,moving,progress)
 time=time+dt
 if not menu then game=game+dt*1000 end
 if h then s.values[1],s.values[6],s.air.transition,s.air.progress=h,h,moving,progress end
 update(s,time)
 assert(not fx.disabled)
end
local function init(legacy)
 keys={}
 time,game,menu,unavailable,idx,clips,stops,alive=0,0,false,false,0,{},0,true
 local a={play=function(p) start(p) return true end}
 if not legacy then
  a.play_at=start
  a.move=function()return alive end
  a.listener=function()end
  a.stop=function(id) assert(id==idx) stops=stops+1 return alive end
 end
 s={selected=true,online=true,loaded=true,generation='car',model='0012',values={},air={duration=3000}}
 update,action,fx,watch=factory({joaat=function(name)assert(name=='INPUT_OPEN_WHEEL_MENU')return 333 end,
 input={is_down=function(k)return (k==9 and keys.tab) or (k==0x12 and keys.alt) or false end,
 pad_is_down=function(k) return k=='LB' and keys.lb end},native={call=native,handle_valid=function()return true end},audio=a,time={clock=function()return time end},log=print})
 step(.04,0,false,0)
end
local function pause(d)
 menu=true step(d)
 assert(fx.paused)
 local count=#clips
 step(20) step(.2) assert(#clips==count)
 menu=false step(.04)
 assert(not fx.paused)
end
local function combined()
 step(.04,6,true,80)
 assert(clips[1]=='fill_2750' or clips[1]=='soft_fill_2750')
 for i=1,6 do step(.5,60,i<6,i*160) end
end
for _,legacy in ipairs({false,true}) do
 for _,quiet in ipairs({false,true}) do
  for i=1,31 do
   init(legacy) fx.level=quiet and 2 or 1
   combined()
   pause(.2+i*.2)
   assert(clips[#clips]==(quiet and 'soft_' or '')..'pump_'..tostring(i*200))
   if legacy then assert(clips[2]=='silence') else assert(stops==1) end
   pause(.2)
   if i<31 then assert(clips[#clips]==(quiet and 'soft_' or '')..'pump_'..tostring((i+1)*200))
   else assert(not fx.clip) end
  end
 end
end
init() step(.04,-6,true,80) pause(1) assert(clips[2]=='down_1750')
init() step(.04,6,true,80) pause(1) assert(clips[2]=='fill_1750')
init() combined() pause(.04) assert(#clips==1) step(.2) assert(clips[2]=='compressor')
init() combined() menu=true step(.8) s.generation='other' menu=false step(.04) assert(#clips==1)
init() combined() menu=true step(.8) s.selected=false menu=false step(.04) assert(#clips==1)
init() combined() alive=false pause(.4) assert(#clips==1)
init() combined() pause(7) assert(#clips==1)
init() action('fx_demo') step(.04) pause(1.0) assert(table.concat(clips,',')=='compressor,silence,pump_1000')
init() fx.compressor=1 step(.04,-6,true,80) step(.5,-58,true,960) step(.5,-60,false,1000)
assert(fx.due) pause(.1) assert(#clips==1)
for i=1,5 do step(.5) end
assert(#clips==2 and clips[2]=='compressor')
pause(.6) assert(clips[3]=='pump_1200')
init() combined() step(.24) unavailable=true menu=true step(.05) step(.1) assert(fx.paused and stops==1)
menu=false step(.04) assert(clips[2]=='pump_200')
init() combined() time=time+.4 watch() assert(stops==1) step(.04) assert(clips[2]=='pump_200')
init() menu=true step(.04,4,true,90) step(4,60,false,1000) menu=false step(.04) assert(#clips==0)
print('PASS: map, timer, HUD stall, repeated pause, quiet/normal, all 31 offsets, delay, stale vehicle, previews and both audio modes')
-- Simulate an advancing game timer in a wheel. Keep the audio clock frozen.
for _,legacy in ipairs({false,true}) do
 for _,method in ipairs({'tab','lb','action'}) do
  init(legacy) combined() step(.6)
  keys[method]=true step(.03) step(.14)
  assert(fx.paused and fx.pauseReason=='wheel hold',method)
  local n=#clips
  local t=fx.now
  step(10) step(.4)
  assert(#clips==n and fx.now==t)
  keys[method]=false step(.04)
  assert(not fx.paused and #clips==n+1 and clips[#clips]=='pump_600',table.concat(clips,','))
  if legacy then assert(clips[2]=='silence') else assert(stops==1) end
 end
end
init() combined() keys.tab=true step(.02) step(.05) keys.tab=false step(.05)
assert(not fx.paused and stops==0)
keys.alt=true keys.tab=true step(.04) step(.2) assert(not fx.paused and stops==0)
init() combined() step(.5) keys.tab=true step(.04) step(.16)
assert(fx.paused)
menu=true keys.tab=false step(.02) step(20)
assert(fx.paused and fx.pauseReason=='game pause' and #clips==1)
menu=false keys.lb=true step(.04) step(1) assert(fx.paused and #clips==1)
keys.lb=false step(.04)
assert(not fx.paused and stops==1 and #clips==2 and clips[2]=='pump_600')
init() combined() step(.5) keys.blur=true step(.1) step(20)
assert(fx.paused and fx.pauseReason=='map overlay' and #clips==1)
keys.blur=false step(.04) assert(clips[2]=='pump_400')
init() step(.04,6,true,80) keys.tab=true step(.04,8,true,100) step(.15,10,true,115)
step(6,60,false,1000) assert(stops==1)
keys.tab=false step(.04)
assert(#clips==2 and clips[2]=='fill_2500',table.concat(clips,','))
step(.3) assert(#clips==2)
init() combined() step(.6) keys.action=true step(.04) step(.16)
s.generation='B' keys.action=false step(.04)
assert(#clips==1 and not fx.paused)
init() fx.compressor=1 step(.04,-6,true,80) step(.5,-58,true,960) step(.5,-60,false,1000)
keys.tab=true step(.03) step(.14) step(10) assert(fx.due and #clips==1)
keys.tab=false step(.03)
for i=1,6 do step(.4) end
assert(#clips==2 and clips[2]=='compressor')
init() combined() keys.error=true keys.tab=true step(.04) step(.18)
assert(fx.paused) keys.tab=false step(.04) assert(not fx.disabled and not fx.paused)
print("PASS: Tab / LB / remapped action, slow motion, tap, Alt+Tab, map overlay, overlap, transition finish, vehicle switch, delay, missing native")
