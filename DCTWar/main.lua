-- DCT War: weapons for DataCenter Tycoon. Host / single player only.
local W = require("weapons")
local C = require("combat")
local A = require("anims")

local cfg = DCT.config({
  armory_key = false, key_armory = "F5", key_draw = "H", key_reload = "R", key_next = "X", key_aim = "RightMouseButton",
  damage_machines = true, staff_react = true, damage_factor = 1, free = false, volume = 70,
})

local function number(key, lo, hi, default)
  local v = tonumber(cfg[key])
  cfg[key] = v and v == v and math.max(lo, math.min(hi, v)) or default
end
number("damage_factor", 0.1, 5, 1)
number("volume", 0, 100, 70)

local T = require("targets")(DCT, cfg)
local V = require("view")(DCT, cfg)
local H = require("hud")(DCT)

local FIRE = "LeftMouseButton"
local AIM_SECONDS = 0.16
local TICK_MS = 16

local S = {}          -- drawn, id, gun, was_down, wait_release, rocket, last
local ready, data, guns = false, nil, {}

local function now() return os.clock() end

-- The save ---------------------------------------------------------------------------------------------------

DCT.save_data()       -- starts the ModKit's watch on the save

local function take_data()
  data, guns, S.gun = DCT.save_data(), {}, nil
  if not data then return end
  data.owned = type(data.owned) == "table" and data.owned or {}
  data.ammo = type(data.ammo) == "table" and data.ammo or {}
  for id in pairs(data.owned) do if not W.get(id) then data.owned[id] = nil end end
end

local function ammo(id)
  data.ammo[id] = C.clean_ammo(W.get(id), data.ammo[id])
  return data.ammo[id]
end

local function gun(id)
  guns[id] = guns[id] or C.gun(W.get(id), ammo(id))
  return guns[id]
end

-- May the player use a weapon right now? --------------------------------------------------------------------

local function player_free()
  local pc = DCT.player()
  if not DCT.valid(pc) or not DCT.valid(pc.Pawn) then return false end
  if pc.bShowMouseCursor then return false end
  local pawn = pc.Pawn
  if not pawn:IsA("/Script/AITycoon.DCTCharacter") then return false end
  if pawn:IsCarryingCable() or DCT.valid(pawn.Seating.Seat) then return false end
  local builder = pc:GetBuilder()
  if DCT.valid(builder) and builder:IsSessionActive() then return false end
  return true
end

local function is_down(name)
  return DCT.player():IsInputKeyDown({ KeyName = FName(name) }) == true
end

-- Drawing and switching --------------------------------------------------------------------------------------

local function holster()
  if S.gun then S.gun.reload_until = nil end
  S.drawn, S.gun, S.aim = false, nil, 0
  V.holster()
  H.show(false)
end

local function equip(id)
  if not (ready and data and data.owned[id]) then return end
  if S.gun then S.gun.reload_until = nil end
  S.drawn, S.id, S.gun, S.wait_release = true, id, gun(id), true
  data.last = id
end

local armory = require("armory")(DCT, cfg, { data = function() return ready and data or nil end, equip = equip, ammo = ammo })

-- The station on the wall, instead of a key
local station = require("station")(DCT, function() if ready and not armory:is_open() then armory:open() end end)
DCT.every(500, function() if ready then station.update(S.shown and S.id or nil) end end)

local function draw()
  if S.drawn then holster(); return end
  if not (ready and data) then return end
  if not DCT.has_authority() then DCT.toast("DCT War only works for the host", "warning"); return end
  local id = data.last and data.owned[data.last] and data.last or W.next_owned(nil, data.owned, 1)
  if not id then DCT.toast("No weapon yet: build a weapon station (Decoration) and press E at it", "info"); return end
  equip(id)
end

-- Shooting ---------------------------------------------------------------------------------------------------

local function impact(w, hit, t)
  if hit.kind == "machine" then
    V.effect("sparks", hit.at)
    V.sound("hit", hit.at)
    H.hit(t)
    if w.kind == "emp" then
      T.stun_machine(hit.actor, w.stun, t)
    else
      local _, event = T.hurt_machine(hit.actor, w.damage, t)
      if event then V.effect("puff", hit.at, event == "broken" and 2 or 1) end
    end
  elseif hit.kind == "staff" then
    H.hit(t)
    T.hit_staff(hit.actor, hit.at, t)
  elseif hit.kind == "other" then
    V.effect("sparks", hit.at, 0.6)
    if w.kind == "melee" then V.sound("hit", hit.at) end
  end
end

local function shoot(w, t)
  local cam = DCT.player().PlayerCameraManager
  local l, r = cam:GetCameraLocation(), cam:GetCameraRotation()
  local from, pitch, yaw = { X = l.X, Y = l.Y, Z = l.Z }, r.Pitch, r.Yaw
  V.kick(w, t)
  if w.kind == "rocket" then
    local at = V.muzzle(w, from, pitch, yaw, S.aim)
    V.sound("shot", at)
    S.rocket = { at = from, dir = C.forward(pitch, yaw), left = w.range, w = w }
    return
  end
  local p, y = C.spread(pitch, yaw, W.spread(w, S.aim), math.random)
  local hit = T.look(from, C.forward(p, y), w.range)
  if w.kind == "melee" then
    V.sound("swing", from)
  else
    local muzzle = V.muzzle(w, from, pitch, yaw, S.aim)
    V.sound(w.kind == "emp" and "zap" or "shot", muzzle)
    if w.kind == "bullet" then V.flash(w, t); V.casing(w, from, pitch, yaw, t, S.aim) end
    V.tracer(muzzle, hit.at, w.kind == "emp", t)
  end
  impact(w, hit, t)
end

local function fly(dt, t)
  local r = S.rocket
  if not r then return end
  local step = math.min(r.w.speed * dt, r.left)
  local hit = T.look(r.at, r.dir, step)
  r.left = r.left - step
  if hit.kind or r.left <= 0 then
    S.rocket = nil
    V.rocket(nil)
    V.effect("blast", hit.at, 1.5)
    V.effect("sparks", hit.at, 3)
    V.sound("blast", hit.at)
    if T.blast(hit.at, r.w.damage, r.w.blast, t) > 0 then H.hit(t) end
    return
  end
  r.at = hit.at
  V.rocket(r.at, { X = r.at.X - r.dir.X * 60, Y = r.at.Y - r.dir.Y * 60, Z = r.at.Z - r.dir.Z * 60 })
end

local function ammo_line(g, t)
  if not g.w.mag then return " " end
  if g.reload_until then return "Reloading" end
  return string.format("%d / %d", g.ammo.mag, g.ammo.reserve)
end

local function tick()
  if not ready then return end
  local t = now()
  local dt = math.min(0.1, math.max(0.001, t - (S.last or t)))
  S.last = t
  T.update(t)
  V.fade(t, dt)
  fly(dt, t)
  if not S.drawn then return end

  if not player_free() then
    S.wait_release = true                 -- the click that closes a menu must not fire
    if S.shown then S.shown, S.aim = false, 0; V.holster(); H.show(false) end
    return
  end
  local g = S.gun or gun(S.id)
  S.gun = g
  local w = g.w
  S.shown = true
  V.hold(w, t)
  H.show(true)

  local progress = C.reload_progress(g, t)
  if progress then
    for _, e in ipairs(A.events(w.id, S.reload_at or 0, progress)) do V.sound(e, DCT.player().PlayerCameraManager:GetCameraLocation()) end
  end
  S.reload_at = progress
  if C.update(g, t) then S.reload_at = nil end
  -- aiming: not while reloading, and only with a sight
  local to = w.sight and not progress and is_down(cfg.key_aim) and 1 or 0
  local aim, step = S.aim or 0, dt / AIM_SECONDS
  S.aim = to > aim and math.min(1, aim + step) or math.max(to, aim - step)
  V.zoom(w, S.aim)

  local down = is_down(FIRE)
  if not down then S.wait_release = false end
  local what = nil
  if not S.wait_release and not S.rocket then what = C.trigger(g, t, down and not S.was_down, down) end
  S.was_down = down
  if what == "shot" then
    shoot(w, t)
  elseif what == "empty" then
    V.sound("empty", DCT.player().PlayerCameraManager:GetCameraLocation())
  end
  if w.mag and g.ammo.mag == 0 then C.reload(g, t) end
  V.update(w, t, dt, C.reload_progress(g, t), w.mag ~= nil and g.ammo.mag == 0, S.aim)
  H.update(w.name, ammo_line(g, t), t, S.aim < 0.5)
end

-- An error in here would come back 60 times a second: put the weapon away instead and say it once.
DCT.every(TICK_MS, function()
  local ok, err = pcall(tick)
  if ok then return end
  DCT.warn("weapon put away: %s", tostring(err))
  S.rocket = nil
  if not pcall(holster) then S.drawn, S.gun = false, nil end
end)

-- Events and keys --------------------------------------------------------------------------------------------

DCT.on("map_loaded", function()
  ready, data, guns, S = false, nil, {}, {}
  T.reset(); V.reset(); H.reset(); station.reset()
end)
DCT.on("save_loaded", take_data)          -- can come a second time with the joined data of the save
DCT.on("game_ready", function()
  if not data then take_data() end
  ready = true
  V.warm_up()
end)

local function bind(setting, fallback, fn)
  local key = tostring(cfg[setting])
  if type(Key) == "table" and Key[key] == nil then
    DCT.warn("%s: unknown key %s, using %s", setting, key, fallback)
    key = fallback
  end
  cfg[setting] = key
  DCT.key(key, fn)
end

if cfg.armory_key then
  bind("key_armory", "F5", function() if armory:is_open() then armory:close() elseif ready then armory:open() end end)
end
bind("key_draw", "H", function() if S.drawn or player_free() then draw() end end)
bind("key_reload", "R", function()
  if S.drawn and S.gun and player_free() then C.reload(S.gun, now()) end
end)
bind("key_next", "X", function()
  if not (S.drawn and player_free()) then return end
  local id = W.next_owned(S.id, data.owned, 1)
  if id and id ~= S.id then equip(id) end
end)

-- Tests: none of them changes the save ----------------------------------------------------------------------

for _, t in ipairs(require("tests")) do DCT.test(t[1], t[2]) end

DCT.test("game: effects and sounds are there", function()
  local missing = V.assets_missing()
  assert(#missing == 0, "missing: " .. table.concat(missing, ", "))
end)
DCT.test("game: machines and staff can be read", function()
  assert(ready, "load a save first")
  local n = 0
  for _, m in ipairs(DCT.find_all("DCTUtilityActor")) do
    if m:CanBreak() then n = n + 1; assert(type(m:GetCondition()) == "number", "no condition") end
  end
  local e = DCT.game_state().Staff.Employees
  for i = 1, e:GetArrayNum() do assert(type(e[i].Mood) == "number", "no mood") end
  return string.format("%d machines that can break, %d employees", n, e:GetArrayNum())
end)
DCT.test("game: looking along the camera works", function()
  assert(ready, "load a save first")
  local cam = DCT.player().PlayerCameraManager
  local l, r = cam:GetCameraLocation(), cam:GetCameraRotation()
  local hit = T.look({ X = l.X, Y = l.Y, Z = l.Z }, C.forward(r.Pitch, r.Yaw), 10000)
  assert(type(hit.at.X) == "number", "no point")
  return tostring(hit.kind)
end)

DCT.log("armory at the weapon station%s, draw %s, reload %s, next %s", cfg.armory_key and " or " .. cfg.key_armory or "", cfg.key_draw, cfg.key_reload, cfg.key_next)
