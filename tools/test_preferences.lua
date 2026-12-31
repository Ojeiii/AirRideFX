local new=assert(dofile("scripts/lib/airridefx.luau")).new
local stored={level=2,compressor=1}
local tick,unload
local function boot()
 local on={}
 vise={
  log=error,
  storage={
   get=function(k) assert(k=="sound") return stored end,
   set=function(k,v) assert(k=="sound") stored=v return true end,
  },
  events={on=function(k,f)on[k]=f end,emit=function(k,v)on[k](v) return 1 end},
  on_tick=function(f)tick=f end,on_unload=function(f)unload=f end
 }
 dofile("scripts/airridefx_prefs.luau")
 local step,action,fx=new(vise,error)
 step(nil,.01) tick()
 return step,action,fx
end
local step,action,fx=boot()
assert(fx.level==2 and fx.compressor==1 and fx.trim)
action("fx_trim") step(nil,.1) tick() unload()
assert(stored.trim==false and stored.level==2 and stored.compressor==1)
step,action,fx=boot()
assert(not fx.trim)
action("fx_pump") action("fx_level") step(nil,.2) unload()
assert(stored.level==3 and stored.compressor==2 and not stored.trim)
print("PASS: 0.4.2 preference migration, toggling, reload and unload")
