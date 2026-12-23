-- What the player sees and hears: the weapon in the hand, tracers, the rocket, sparks and sounds. Only on this PC and
-- never saved. Tracers come from a fixed pool, so long bursts do not create more and more objects.
local C = require("combat")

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
  reload = { WAVES .. "Build/SW_Build_MetalLight_03.SW_Build_MetalLight_03", 0.5, 1.2 },
}
local TRACERS, TRACER_SECONDS = 12, 0.05
local NONE_ROT = { Pitch = 0, Yaw = 0, Roll = 0 }

return function(DCT, cfg)
  local V = {}
  local models, assets, told = {}, {}, {}
  local held, held_id, kick = nil, nil, 0
  local tracers = { bullet = { next = 1 }, emp = { next = 1 } }      -- one pool per colour
  local rocket_shape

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
    held, held_id, kick, rocket_shape, assets = nil, nil, 0, nil, {}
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

  function V.holster()
    DCT.blocks_clear("held")
    held, held_id, kick = nil, nil, 0
  end

  function V.hold(w)
    if held_id == w.id and DCT.valid(held) then return end
    V.holster()
    models[w.model] = models[w.model] or DCT.mesh.load("models/" .. w.model .. ".obj", { up = "z", scale = 1 })
    local cam = DCT.player().Pawn:GetFirstPersonCamera()
    local p = cam:K2_GetComponentLocation()
    local a = DCT.shape("Cube", { p.X, p.Y, p.Z }, { 100, 100, 100 }, { solid = false, shadow = false, group = "held" })
    local look = DCT.mesh.apply(a, models[w.model])
    pcall(function() look.component:SetCastShadow(false) end)
    a:K2_AttachToComponent(cam, FName("None"), 2, 2, 1, false)      -- snaps to the camera, keeps its size
    held, held_id = a, w.id
    V.place(w, 0)
  end

  -- Moves the weapon to its place in the view. `down` (0..1): lowered while reloading.
  function V.place(w, down)
    if not DCT.valid(held) then return end
    local h = w.hold
    held:K2_SetActorRelativeLocation({ X = h[1] - kick * 1.5, Y = h[2], Z = h[3] - down * 14 }, false, {}, true)
    held:K2_SetActorRelativeRotation({ Pitch = kick * (w.kind == "melee" and -14 or 1.6) - down * 25, Yaw = 0, Roll = 0 },
      false, {}, true)
  end

  local was_still = false
  function V.update(w, dt, down)
    kick = kick * math.max(0, 1 - 12 * dt)
    if kick < 0.02 then kick = 0 end
    local still = kick == 0 and down == 0
    if still and was_still then return end
    was_still = still
    V.place(w, down)
  end

  function V.kick(w) kick = math.min(kick + w.kick, 10); was_still = false end

  -- The muzzle in the world, from the camera.
  function V.muzzle(w, from, pitch, yaw)
    local f, h = C.forward(pitch, yaw), w.hold
    local u, r = C.forward(pitch + 90, yaw), C.forward(0, yaw + 90)
    local x, y, z = h[1] + (w.muzzle or 0), h[2], h[3] + 5
    return { X = from.X + f.X * x + r.X * y + u.X * z, Y = from.Y + f.Y * x + r.Y * y + u.Y * z,
             Z = from.Z + f.Z * x + r.Z * y + u.Z * z }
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

  function V.fade_tracers(now)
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
