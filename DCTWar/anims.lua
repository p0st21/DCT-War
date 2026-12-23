-- Animations of the weapons as keyframes. Pure: gives poses, moves nothing itself, so it can be tested and previewed
-- in Blender (tools/preview.mjs). A pose is { x, y, z, pitch, yaw, roll, hide }: cm and degrees, relative to where the
-- part belongs. A key is { time from 0 to 1, x = ..., ... }; what is left out is 0. Positive pitch lifts the muzzle.
local A = {}

local FIELDS = { "x", "y", "z", "pitch", "yaw", "roll" }

A.list = {
  wrench = {
    parts = { "body" },
    draw = { time = 0.35, tracks = { body = { { 0, z = -26, pitch = -40 }, { 1 } } } },
    fire = { time = 0.45, tracks = { body = { { 0 }, { 0.22, x = -6, z = 5, pitch = 32, yaw = 8 },
      { 0.48, x = 12, y = -12, z = -2, pitch = -72, yaw = -16 }, { 0.6, x = 11, y = -12, z = -3, pitch = -76, yaw = -16 }, { 1 } } } },
  },
  pistol = {
    parts = { "body", "slide", "mag" },
    draw = { time = 0.4, tracks = { body = { { 0, z = -24, pitch = -50, roll = 12 }, { 0.75, z = 0.6, pitch = 4 }, { 1 } } } },
    fire = { time = 0.13, tracks = { slide = { { 0 }, { 0.35, x = -4.4 }, { 1 } } } },
    empty = { slide = { x = -4.4 } }, release = 0.84,
    reload = { events = { { 0.14, "mag_out" }, { 0.56, "mag_in" }, { 0.84, "slide" } }, tracks = {
      body = { { 0 }, { 0.12, x = -2, y = -3, z = 10, pitch = 16, roll = 26, yaw = -10 }, { 0.5, x = -2, y = -3, z = 10.5, pitch = 19, roll = 30, yaw = -12 },
        { 0.57, x = -2, y = -3, z = 12.5, pitch = 22, roll = 28, yaw = -12 }, { 0.78, x = -2, y = -1, z = 4, pitch = 9, roll = -8 },
        { 0.85, x = -3.4, z = 3, pitch = 11, roll = -5 }, { 1 } },
      mag = { { 0 }, { 0.12 }, { 0.3, x = -8.5, z = -26, pitch = -14, fast = true }, { 0.31, x = -8.5, z = -26, hide = true },
        { 0.34, x = -9, z = -28 }, { 0.5, x = -1.6, z = -5 }, { 0.56 }, { 1 } },
    } },
  },
  rifle = {
    parts = { "body", "bolt", "mag" },
    draw = { time = 0.5, tracks = { body = { { 0, x = -4, z = -26, pitch = -38, yaw = -18, roll = 10 }, { 0.75, z = 0.8, pitch = 3 }, { 1 } } } },
    fire = { time = 0.09, tracks = { bolt = { { 0 }, { 0.4, x = -1.6 }, { 1 } } } },
    reload = { events = { { 0.13, "mag_out" }, { 0.5, "mag_in" }, { 0.72, "bolt_back" }, { 0.83, "slide" } }, tracks = {
      body = { { 0 }, { 0.12, x = -1, y = -3, z = 8, pitch = 12, roll = 22, yaw = -10 }, { 0.44, x = -1, y = -3, z = 8.5, pitch = 14, roll = 26, yaw = -12 },
        { 0.51, x = -1, y = -3, z = 10.5, pitch = 17, roll = 24, yaw = -12 }, { 0.64, x = -3, y = -3, z = 3, pitch = 7, roll = -14, yaw = -7 },
        { 0.76, x = -5.5, y = -3, z = 3, pitch = 10, roll = -16, yaw = -7 }, { 0.84, x = -2.5, y = -3, z = 2, pitch = 4, roll = -12, yaw = -6 }, { 1 } },
      mag = { { 0 }, { 0.1 }, { 0.17, x = 2, z = -7, pitch = 14 }, { 0.3, x = -3, z = -36, pitch = 34, fast = true }, { 0.31, z = -36, hide = true },
        { 0.33, x = 7, z = -32, pitch = 22 }, { 0.44, x = 2.4, z = -7, pitch = 13 }, { 0.5 }, { 1 } },
      bolt = { { 0 }, { 0.68 }, { 0.76, x = -7.5 }, { 0.8, x = -7.5 }, { 0.835 }, { 1 } },
    } },
  },
  zapper = {
    parts = { "body", "coil", "mag" },
    draw = { time = 0.45, tracks = { body = { { 0, z = -25, pitch = -42, roll = -14 }, { 0.75, z = 0.6, pitch = 3 }, { 1 } },
      coil = { { 0, roll = -240, linear = true }, { 1 } } } },
    -- the coils turn around the barrel (4.6 cm above the origin): see `centre`
    fire = { time = 0.8, tracks = { coil = { { 0 }, { 0.12, x = -1.4, roll = 90, linear = true }, { 1, roll = 360 } } } },
    centre = { coil = { z = 4.6 } },
    reload = { events = { { 0.18, "cell_out" }, { 0.62, "cell_in" }, { 0.86, "charge" } }, tracks = {
      body = { { 0 }, { 0.14, x = -2, y = -4, z = 0, pitch = 8, roll = 24, yaw = -8 }, { 0.56, x = -2, y = -4, z = -1, pitch = 7, roll = 26, yaw = -9 },
        { 0.63, x = -2, y = -4, z = -3, pitch = 5, roll = 24, yaw = -8 }, { 0.84, pitch = 4 }, { 1 } },
      mag = { { 0 }, { 0.15 }, { 0.24, z = 5, pitch = 10 }, { 0.38, x = -12, y = 12, z = 22, pitch = 120, roll = 60 }, { 0.39, z = 24, hide = true },
        { 0.42, x = -8, y = -8, z = 24, pitch = 20 }, { 0.55, z = 5 }, { 0.62 }, { 1 } },
      coil = { { 0 }, { 0.82, linear = true }, { 1, roll = 360 } },
    } },
  },
  rocket = {
    parts = { "body", "mag" },
    draw = { time = 0.65, tracks = { body = { { 0, x = -6, y = 8, z = -34, pitch = -30, roll = 20 }, { 0.78, z = 1.2, pitch = 2 }, { 1 } } } },
    empty = { mag = { hide = true } }, release = 0.3,
    reload = { events = { { 0.12, "cell_out" }, { 0.66, "mag_in" }, { 0.8, "slide" } }, tracks = {
      body = { { 0 }, { 0.2, x = 4, y = -8, z = -7, pitch = 16, yaw = -26, roll = -8 }, { 0.6, x = 4, y = -8, z = -7, pitch = 15, yaw = -28, roll = -8 },
        { 0.68, x = 1, y = -8, z = -6, pitch = 17, yaw = -28, roll = -8 }, { 0.82, x = 3, y = -4, z = -3, pitch = 6, yaw = -12 }, { 1 } },
      mag = { { 0, x = 70, z = -30, hide = true }, { 0.3, x = 62, z = -26, pitch = 22 }, { 0.46, x = 48 }, { 0.66 }, { 1 } },
    } },
  },
}

local function smooth(t) return t * t * (3 - 2 * t) end

-- The pose of a track at p (0..1). `out` is filled and returned, so that no table is made on every tick.
function A.sample(track, p, out)
  out = out or {}
  local a, b = track[1], track[#track]
  if p <= a[1] then b = a
  elseif p >= b[1] then a = b
  else
    for i = 2, #track do
      if p < track[i][1] then a, b = track[i - 1], track[i]; break end
    end
  end
  local t = a == b and 0 or (p - a[1]) / (b[1] - a[1])
  if b.fast then t = t * t elseif not (a.linear or b.linear) then t = smooth(t) end
  for _, f in ipairs(FIELDS) do
    local v = a[f] or 0
    out[f] = v + ((b[f] or 0) - v) * t
  end
  out.hide = a.hide == true
  return out
end

local function add(to, more)
  for _, f in ipairs(FIELDS) do to[f] = to[f] + (more[f] or 0) end
  if more.hide then to.hide = true end
end

local tmp = {}
-- All parts of a weapon. s = { empty = the magazine is empty, reload = 0..1 or nil, fire = seconds since the shot or
-- nil, draw = seconds since it was drawn or nil }. `poses`: part -> pose, reused between calls.
function A.pose(id, s, poses)
  local a = A.list[id]
  poses = poses or {}
  for _, name in ipairs(a.parts) do
    local p = poses[name] or {}
    poses[name] = p
    for _, f in ipairs(FIELDS) do p[f] = 0 end
    p.hide = false
    if s.reload and a.reload and a.reload.tracks[name] then add(p, A.sample(a.reload.tracks[name], s.reload, tmp)) end
    local locked = s.empty and a.empty and a.empty[name] and not (s.reload and s.reload >= a.release)
    if locked then
      add(p, a.empty[name])
    elseif s.fire and s.fire < a.fire_time and a.fire.tracks[name] then
      add(p, A.sample(a.fire.tracks[name], s.fire / a.fire_time, tmp))
    end
    if s.draw and s.draw < a.draw.time and a.draw.tracks[name] then add(p, A.sample(a.draw.tracks[name], s.draw / a.draw.time, tmp)) end
    -- turning around a line above the origin
    local c = a.centre and a.centre[name]
    if c and p.roll ~= 0 then
      local r = math.rad(p.roll)
      p.y, p.z = p.y - math.sin(r) * c.z, p.z + c.z - math.cos(r) * c.z
    end
  end
  return poses
end
for _, a in pairs(A.list) do a.fire = a.fire or { time = 0, tracks = {} }; a.fire_time = a.fire.time end

-- Names of the reload events between two moments (0..1).
function A.events(id, from, to)
  local r, out = A.list[id].reload, {}
  for _, e in ipairs(r and r.events or {}) do if e[1] > from and e[1] <= to then out[#out + 1] = e[2] end end
  return out
end

return A
