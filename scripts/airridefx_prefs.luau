-- AirRideFX 0.4.3. This script owns its own VISE store. Never put
-- preferences into the strict VI-Stance command document.
local bus = vise.events
if not bus or not bus.on or not bus.emit then return end
local function valid(n)
    return n == 1 or n == 2 or n == 3
end
local function pair(data)
    if type(data) == "table" and valid(data.level) and valid(data.compressor) then
        return {level = data.level, compressor = data.compressor, trim = data.trim ~= false}
    end
end
local ok, stored = pcall(vise.storage.get, "sound")
local current = ok and pair(stored) or {level = 1, compressor = 2, trim = true}
local reply, changed = false, false
bus.on("airridefx.v031.get", function() reply = true end)
bus.on("airridefx.v031.set", function(payload)
    local nextPair = pair(payload)
    if nextPair then current, changed = nextPair, true end
end)
local function flush()
    if not changed then return end
    changed = false
    local sent, result = pcall(vise.storage.set, "sound", current)
    if not sent or result == false then
        vise.log("[AirRideFX] Could not save sound preferences. Using session values.")
    end
end
vise.on_tick(function()
    flush()
    if reply then
        reply = false
        pcall(bus.emit, "airridefx.v031.reply", current)
    end
end)
vise.on_unload(flush)
