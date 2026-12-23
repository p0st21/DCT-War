-- What the player sees and hears: the weapon in the hand, tracers, the rocket, sparks and sounds. Only on this PC and
-- never saved. Tracers come from a fixed pool, so long bursts do not create more and more objects.
local C = require("combat")
local A = require("anims")
local W = require("weapons")

local FX = {
  sparks = "/Game/DCT/VFX/NS_DCT_Sparks.NS_DCT_Sparks",
  puff = "/Game/DCT/VFX/NS_DCT_SteamPuff.NS_DCT_SteamPuff",
  blast = "/Game/DCT/VFX/NS_DCT_WallBreak.NS_DCT_WallBreak",
}
local WAVES = "/Game/DCT/Audio/Waves/"
local SOUND = {
  shot = { WAVES .. "World/SW_Explosion.SW_Explosion", 0.35, 2.4 },
  blast = { WAVES .. "World/SW_Explosion.SW_Explosion", 1.0, 0.8 },
  zap = { WAVES .. "Service/SW_Svc_Zap_01.SW_Svc_Zap_01", 0.9, 1.0 },
  hit = { WAVES .. "Build/SW_Build_MetalLight_01.SW_Build_MetalLight_01", 0.7, 1.0 },
  swing = { WAVES .. "Build/SW_Build_Thud_01.SW_Build_Thud_01", 0.4, 1.6 },
  empty = { WAVES .. "Service/SW_Svc_Button.SW_Svc_Button", 0.7, 1.4 },
  mag_out = { WAVES .. "Build/SW_Build_MetalLight_03.SW_Build_MetalLight_03", 0.45, 1.5 },
  mag_in = { WAVES .. "Build/SW_Build_MetalLight_02.SW_Build_MetalLight_02", 0.7, 1.1 },
  bolt_back = { WAVES .. "Build/SW_Build_MetalLight_04.SW_Build_MetalLight_04", 0.5, 1.7 },
  slide = { WAVES .. "Build/SW_Build_MetalLight_05.SW_Build_MetalLight_05", 0.7, 1.5 },
  cell_out = { WAVES .. "Service/SW_Svc_DoorOpen.SW_Svc_DoorOpen", 0.6, 1.6 },
  cell_in = { WAVES .. "Service/SW_Svc_DoorClose.SW_Svc_DoorClose", 0.7, 1.5 },
  charge = { WAVES .. "Service/SW_Svc_Zap_02.SW_Svc_Zap_02", 0.5, 1.5 },
}
local TRACERS, TRACER_SECONDS = 12, 0.05
local CASINGS, CASING_SECONDS = 10, 0.9
local NONE_ROT = { Pitch = 0, Yaw = 0, Roll = 0 }

return function(DCT, cfg)
  local V = {}
  local models, assets, told = {}, {}, {}
  local sets, held, kick, shot_at, drawn_at = {}, nil, 0, nil, nil
  local flash, flash_on, flash_till
  local casings, next_casing = {}, 1
  local tracers = { bullet = { next = 1 }, emp = { next = 1 } }      -- one pool per colour
  local rocket_shape, base_fov

  local function warn_once(what, err)
    if told[what] then return end
    told[what] = true
    DCT.warn("%s: %s", what, tostring(err))
  end

  local function asset(path)
    local a = assets[path]
    if DCT.valid(a) then return a end
    a = DCT.object(path)
    if not a then pcall(LoadAsset, path:match("^(.-)%.[^.]*$")); a = DCT.object(path) end
    assets[path] = a
    if not a then warn_once(path, "not found") end
    return a
  end

  -- A new world: the old actors are gone. Assets are asked for again too.
  function V.reset()
    sets, held, kick, shot_at, drawn_at, rocket_shape, assets, models, base_fov = {}, nil, 0, nil, nil, nil, {}, {}, nil
    flash, flash_on, flash_till, casings, next_casing = nil, nil, nil, {}, 1
    tracers = { bullet = { next = 1 }, emp = { next = 1 } }
  end

  function V.warm_up()
    for _, p in pairs(FX) do asset(p) end
    for _, s in pairs(SOUND) do asset(s[1]) end
  end

  function V.assets_missing()
    local out = {}
    for _, p in pairs(FX) do if not asset(p) then out[#out + 1] = p end end
    for _, s in pairs(SOUND) do if not asset(s[1]) then out[#out + 1] = s[1] end end
    return out
  end

  function V.effect(name, at, scale)
    local ok, err = pcall(function()
      local lib, fx = DCT.object("/Script/Niagara.Default__NiagaraFunctionLibrary"), asset(FX[name])
      if not (lib and fx) then return end
      scale = scale or 1
      lib:SpawnSystemAtLocation(DCT.player(), fx, at, NONE_ROT, { X = scale, Y = scale, Z = scale }, true, true, 0, true)
    end)
    if not ok then warn_once("effect " .. name, err) end
  end

  function V.sound(name, at)
    if cfg.volume <= 0 then return end
    local ok, err = pcall(function()
      local s = SOUND[name]
      local lib, wave = DCT.object("/Script/Engine.Default__GameplayStatics"), asset(s[1])
      if not (lib and wave) then return end
      lib:PlaySoundAtLocation(DCT.player(), wave, at, NONE_ROT, s[2] * cfg.volume / 100, s[3], 0, nil, nil, nil, nil)
    end)
    if not ok then warn_once("sound " .. name, err) end
  end

  -- The weapon in the hand --------------------------------------------------------------------------------------
  -- Every part is an actor of its own. The body hangs on the camera, the other parts on the body. They are built once
  -- per loaded save and hidden when put away, because building one takes a moment.

  local function hide(a, on) if DCT.valid(a) then a:SetActorHiddenInGame(on) end end

  local function attach(a, to)
    a:K2_AttachToComponent(to, FName("None"), 2, 2, 1, false)      -- snaps to it, keeps its own size
  end

  -- The hands have the avatar's colour and are smooth, not flat like the machines.
  local function make_hand(m)
    local c = DCT.player().Pawn:GetBeanColor()
    m.colors.hand = { c.R, c.G, c.B }
    for _, s in ipairs(m.sections) do
      local sum, at = {}, {}
      for i, v in ipairs(s.vertices) do
        s.colors[i] = { R = c.R, G = c.G, B = c.B, A = 1 }
        local key = string.format("%.2f %.2f %.2f", v.X, v.Y, v.Z)
        local n, t = s.normals[i], sum[key] or { X = 0, Y = 0, Z = 0 }
        t.X, t.Y, t.Z = t.X + n.X, t.Y + n.Y, t.Z + n.Z
        sum[key], at[i] = t, t
      end
      for _, t in pairs(sum) do
        local l = math.sqrt(t.X * t.X + t.Y * t.Y + t.Z * t.Z)
        if l > 0 then t.X, t.Y, t.Z = t.X / l, t.Y / l, t.Z / l end
      end
      s.normals = at
    end
  end

  local function put(a, x, y, z, pitch, yaw, roll)
    a:K2_SetActorRelativeLocation({ X = x, Y = y, Z = z }, false, {}, true)
    a:K2_SetActorRelativeRotation({ Pitch = pitch, Yaw = yaw, Roll = roll }, false, {}, true)
  end

  -- A part where it rests, moved by a pose.
  local REST, STILL = { 0, 0, 0 }, { x = 0, y = 0, z = 0, pitch = 0, yaw = 0, roll = 0 }
  local function place(a, at, p)
    put(a, at[1] + p.x, at[2] + p.y, at[3] + p.z, (at[4] or 0) + p.pitch, (at[5] or 0) + p.yaw, (at[6] or 0) + p.roll)
  end
  local function rest(id, name) return A.list[id].at[name] or REST end

  local function build(w)
    local set = { id = w.id, parts = {}, arms = {}, hidden = {}, poses = {} }
    local cam = DCT.player().Pawn:GetFirstPersonCamera()
    local p = cam:K2_GetComponentLocation()
    local function actor(file, hand)
      if not models[file] then
        local m = DCT.mesh.load(file, { up = "z", scale = 1 })
        if hand then make_hand(m) end
        models[file] = m
      end
      local a = DCT.shape("Cube", { p.X, p.Y, p.Z }, { 100, 100, 100 }, { solid = false, shadow = false, group = "held" })
      local look = DCT.mesh.apply(a, models[file])
      pcall(function() look.component:SetCastShadow(false) end)
      return a
    end
    for _, name in ipairs(A.list[w.id].parts) do
      local hand = A.list[w.id].hands[name]
      local a = actor(A.file(w.id, name), hand)
      attach(a, name == "body" and cam or set.parts.body.StaticMeshComponent)
      if name ~= "body" then place(a, rest(w.id, name), STILL) end
      set.parts[name] = a
      if hand then set.arms[name] = actor(A.arm_file, true); attach(set.arms[name], cam) end
    end
    return set
  end

  function V.built(id) return sets[id] ~= nil and DCT.valid(sets[id].parts.body) end

  function V.holster()
    V.zoom(nil, 0)
    if held then
      for _, a in pairs(held.parts) do hide(a, true) end
      for _, a in pairs(held.arms) do hide(a, true) end
      hide(flash, true)
    end
    held, kick, shot_at, drawn_at = nil, 0, nil, nil
  end

  function V.hold(w, now)
    if held and held.id == w.id and DCT.valid(held.parts.body) then return end
    V.holster()
    if not V.built(w.id) then sets[w.id] = build(w) end
    held, drawn_at = sets[w.id], now
    held.hidden = {}
    for name, a in pairs(held.parts) do hide(a, false); held.hidden[name] = false; held.still = nil end
    for _, a in pairs(held.arms) do hide(a, false) end
  end

  function V.kick(w, now) kick, shot_at = math.min(kick + w.kick, 10), now end

  -- Poses the weapon. `aim`: 0 from the hip .. 1 through the sight, `reload`: 0..1 or nil, `empty`: nothing in the magazine.
  local state = {}
  function V.update(w, now, dt, reload, empty, aim)
    if not held then return end
    kick = kick * math.max(0, 1 - 12 * dt)
    if kick < 0.02 then kick = 0 end
    state.reload, state.empty = reload, empty
    state.fire, state.draw = shot_at and now - shot_at or nil, drawn_at and now - drawn_at or nil
    if flash_till and now >= flash_till then flash_till = nil; hide(flash, true) end
    -- Nothing moves: leave the engine alone. One more pass after a movement puts everything exactly in place.
    local moving = kick > 0 or reload or (state.fire and state.fire < A.list[w.id].fire_time)
      or (state.draw and state.draw < A.list[w.id].draw.time)
    local key = (empty and "empty" or "full") .. aim
    if not moving and held.still == key then return end
    held.still = not moving and key or nil
    A.pose(w.id, state, held.poses)
    -- the weapon before the eye; steadier while aiming
    local x, y, z = W.grip(w, aim)
    local b, k = held.poses.body, kick * (1 - 0.6 * aim)
    x, y, z = x + b.x - k * 1.5, y + b.y, z + b.z
    local pitch = b.pitch + k * 1.6
    for name, p in pairs(held.poses) do
      local a = held.parts[name]
      if DCT.valid(a) then
        if name == "body" then
          put(a, x, y, z, pitch, p.yaw, p.roll)
        elseif not p.hide then
          if A.moves(w.id, name) then place(a, rest(w.id, name), p) end
        end
        local arm = held.arms[name]
        if held.hidden[name] ~= p.hide then held.hidden[name] = p.hide; hide(a, p.hide); hide(arm, p.hide) end
        if not p.hide and DCT.valid(arm) then
          local ax, ay, az, up, side, long = A.arm(w.id, name, p, x, y, z, pitch, b.yaw, b.roll)
          put(arm, ax, ay, az, up, side, 0)
          arm:SetActorScale3D({ X = long / A.ARM, Y = 1, Z = 1 })
        end
      end
    end
  end

  -- A point of the weapon in the world: `x` ahead of the grip, `z` above it.
  function V.point(w, from, pitch, yaw, x, z, aim)
    local f, u, r = C.forward(pitch, yaw), C.forward(pitch + 90, yaw), C.forward(0, yaw + 90)
    local gx, gy, gz = W.grip(w, aim or 0)
    x, z = gx + x, gz + z
    return { X = from.X + f.X * x + r.X * gy + u.X * z, Y = from.Y + f.Y * x + r.Y * gy + u.Y * z,
             Z = from.Z + f.Z * x + r.Z * gy + u.Z * z }
  end

  function V.muzzle(w, from, pitch, yaw, aim)
    local m = w.muzzle or { 0, 5 }
    return V.point(w, from, pitch, yaw, m[1], m[2], aim)
  end

  -- The zoom while aiming. It locks the angle in the player's camera manager; 0 gives it back to the game.
  function V.zoom(w, aim)
    if aim <= 0 and not base_fov then return end
    local ok, err = pcall(function()
      local pc = DCT.player()
      if aim <= 0 then base_fov = nil; pc:FOV(0); return end
      base_fov = base_fov or pc.PlayerCameraManager:GetFOVAngle()
      pc:FOV(W.fov(w, base_fov, aim))
    end)
    if not ok then warn_once("zoom", err) end
  end

  -- Muzzle flash: a glowing cone on the weapon for a moment.
  function V.flash(w, now)
    if not held then return end
    if not DCT.valid(flash) then
      flash = DCT.shape("Cone", { 0, 0, -5000 }, { 5, 5, 15 }, { color = { 8, 4.5, 1 }, glow = true, solid = false, group = "flash" })
    end
    if flash_on ~= held.id then
      attach(flash, held.parts.body.StaticMeshComponent)
      flash_on = held.id
    end
    local size = 0.8 + math.random() * 0.6
    flash:SetActorScale3D({ X = 0.05 * size, Y = 0.05 * size, Z = 0.16 * size })
    put(flash, w.muzzle[1] + 7 * size, 0, w.muzzle[2], -90, 0, 0)       -- the cone's tip points forward
    hide(flash, false)
    flash_till = now + 0.035
  end

  -- Casings: thrown to the right, fall and disappear.
  function V.casing(w, from, pitch, yaw, now, aim)
    if not w.casing then return end
    local c = casings[next_casing]
    if not c or not DCT.valid(c.a) then
      c = { a = DCT.shape("Cylinder", { 0, 0, -5000 }, { 0.9, 0.9, 2.4 }, { color = { 0.7, 0.4, 0.08 }, solid = false, shadow = false, group = "casing" }) }
      casings[next_casing] = c
    end
    next_casing = next_casing % CASINGS + 1
    local r, f = C.forward(0, yaw + 90), C.forward(pitch, yaw)
    local out, back = 130 + 70 * math.random(), 20 + 40 * math.random()
    c.at = V.point(w, from, pitch, yaw, w.casing[1], w.casing[2], aim)
    c.v = { X = r.X * out - f.X * back, Y = r.Y * out - f.Y * back, Z = 130 + 60 * math.random() }
    c.till, c.spin, c.yaw = now + CASING_SECONDS, 0, yaw
    hide(c.a, false)
  end

  local function fly_casings(now, dt)
    for i = 1, CASINGS do
      local c = casings[i]
      if c and c.till then
        if now >= c.till or not DCT.valid(c.a) then
          c.till = nil
          hide(c.a, true)
        else
          c.v.Z, c.spin = c.v.Z - 981 * dt, c.spin + 900 * dt
          c.at.X, c.at.Y, c.at.Z = c.at.X + c.v.X * dt, c.at.Y + c.v.Y * dt, c.at.Z + c.v.Z * dt
          c.a:K2_SetActorLocationAndRotation(c.at, { Pitch = c.spin, Yaw = c.yaw, Roll = 0 }, false, {}, true)
        end
      end
    end
  end

  -- Tracers and rocket ------------------------------------------------------------------------------------------

  local function glow(color, group)
    return DCT.shape("Cube", { 0, 0, -5000 }, { 10, 10, 10 }, { color = color, glow = true, solid = false, group = group })
  end

  local function stretch(a, from, to, thick)
    local x, y, z = to.X - from.X, to.Y - from.Y, to.Z - from.Z
    local flat = math.sqrt(x * x + y * y)
    a:K2_SetActorLocationAndRotation({ X = from.X + x / 2, Y = from.Y + y / 2, Z = from.Z + z / 2 },
      { Pitch = math.deg(math.atan(z, flat)), Yaw = math.deg(math.atan(y, x)), Roll = 0 }, false, {}, true)
    a:SetActorScale3D({ X = math.max(1, math.sqrt(flat * flat + z * z)) / 100, Y = thick / 100, Z = thick / 100 })
    a:SetActorHiddenInGame(false)
  end

  function V.tracer(from, to, emp, now)
    local pool = emp and tracers.emp or tracers.bullet
    local t = pool[pool.next]
    if not t or not DCT.valid(t.a) then
      t = { a = glow(emp and { 0.1, 2, 4 } or { 4, 2.2, 0.5 }, "tracer") }
      pool[pool.next] = t
    end
    stretch(t.a, from, to, emp and 3 or 1.2)
    t.till = now + (emp and 0.15 or TRACER_SECONDS)
    pool.next = pool.next % TRACERS + 1
  end

  -- Everything that flies on its own: tracers fade, casings fall.
  function V.fade(now, dt)
    fly_casings(now, dt)
    for _, pool in pairs(tracers) do
      for _, t in ipairs(pool) do
        if t.till and now >= t.till then
          t.till = nil
          if DCT.valid(t.a) then t.a:SetActorHiddenInGame(true) end
        end
      end
    end
  end

  function V.rocket(from, to)
    if not from then
      if DCT.valid(rocket_shape) then rocket_shape:SetActorHiddenInGame(true) end
      return
    end
    if not DCT.valid(rocket_shape) then rocket_shape = glow({ 5, 1.2, 0.2 }, "rocket") end
    stretch(rocket_shape, from, to, 9)
  end

  return V
end
