-- The weapons and their numbers. Pure data and pure functions: no game objects, so it can be tested on its own.
-- Lengths in cm, times in seconds, spread and kick in degrees, prices in dollars.
-- hold: the grip seen from the eye (ahead, right, up). sight: the line of sight on the weapon (right, up). aim: the grip's
-- distance from the eye while aiming. zoom: how much larger things look then.
local W = {}

W.order = { "wrench", "pistol", "rifle", "zapper", "rocket" }

W.list = {
  wrench = {
    name = "Service wrench", kind = "melee", detail = "Swings at whatever is in front of you. Needs no ammo.",
    damage = 25, interval = 0.55, range = 220, spread = 0, kick = 0,
    price = 500, level = 1, hold = { 48, 20, -24 },
  },
  pistol = {
    name = "Pistol", kind = "bullet", detail = "One shot per click, 12 rounds.",
    damage = 15, interval = 0.18, range = 8000, spread = 0.5, kick = 2.5,
    mag = 12, reload = 1.5, pack = 48, pack_price = 150, max_reserve = 240,
    price = 2500, level = 1, hold = { 46, 15, -17 }, muzzle = { 16.5, 5.5 }, casing = { 4, 7 },
    sight = { 0, 8.3 }, aim = 40, zoom = 1.25,
  },
  rifle = {
    name = "Rifle", kind = "bullet", auto = true, detail = "Keeps firing while you hold the button, 30 rounds.",
    damage = 10, interval = 0.1, range = 12000, spread = 1.2, kick = 1.2,
    mag = 30, reload = 2.1, pack = 90, pack_price = 600, max_reserve = 450,
    price = 25000, level = 4, hold = { 44, 15, -19 }, muzzle = { 54.5, 5.6 }, casing = { 4, 6 },
    sight = { 0, 12.1 }, aim = 44, zoom = 1.6,
  },
  zapper = {
    name = "EMP zapper", kind = "emp", detail = "Knocks a machine out for a few seconds without damaging it.",
    damage = 0, stun = 10, interval = 0.9, range = 2500, spread = 0, kick = 1.5,
    mag = 5, reload = 2.0, pack = 10, pack_price = 1500, max_reserve = 60,
    price = 60000, level = 6, hold = { 46, 15, -18 }, muzzle = { 31, 4.6 },
    sight = { 0, 12.4 }, aim = 42, zoom = 1.35,
  },
  rocket = {
    name = "Rocket launcher", kind = "rocket", detail = "A slow rocket with a 4 m blast. One round at a time.",
    damage = 120, blast = 400, speed = 3500, interval = 0.8, range = 15000, spread = 0, kick = 7,
    mag = 1, reload = 2.8, pack = 4, pack_price = 8000, max_reserve = 20,
    price = 250000, level = 8, hold = { 42, 23, -17 }, muzzle = { 40, 6 },
    sight = { -8.6, 16 }, aim = 46, zoom = 1.6,
  },
}
for id, w in pairs(W.list) do w.id = id end

function W.get(id) return W.list[id] end

-- Aiming, `aim` from 0 (from the hip) to 1: where the grip is, the spread, and the field of view in degrees.
W.AIM_SPREAD = 0.3
local function mix(a, b, t) return a + (b - a) * t * t * (3 - 2 * t) end
function W.grip(w, aim)
  local h = w.hold
  if not w.sight or aim <= 0 then return h[1], h[2], h[3] end
  return mix(h[1], w.aim, aim), mix(h[2], -w.sight[1], aim), mix(h[3], -w.sight[2], aim)
end
function W.spread(w, aim) return w.spread * mix(1, w.sight and W.AIM_SPREAD or 1, aim) end
function W.fov(w, base, aim)
  if not w.zoom then return base end
  return math.deg(2 * math.atan(math.tan(math.rad(base) / 2) / mix(1, w.zoom, aim)))
end

-- May the company buy this weapon? true, or false and the reason for the player.
function W.can_buy(id, level, money, owned, free)
  local w = W.list[id]
  if not w then return false, "Unknown weapon" end
  if owned then return false, "Already yours" end
  if free then return true end
  if (level or 0) < w.level then return false, "Needs company level " .. w.level end
  if (money or 0) < w.price then return false, "Not enough money" end
  return true
end

-- How many rounds a pack still adds, 0 when the reserve is full.
function W.pack_room(id, reserve)
  local w = W.list[id]
  if not w or not w.mag then return 0 end
  return math.max(0, math.min(w.pack, w.max_reserve - (reserve or 0)))
end

-- The owned weapon after (step 1) or before (step -1) `id`, or nil when nothing is owned.
function W.next_owned(id, owned, step)
  local n, at = #W.order, 0
  for i, x in ipairs(W.order) do if x == id then at = i end end
  for k = 1, n do
    local x = W.order[(at - 1 + (step or 1) * k) % n + 1]
    if owned[x] then return x end
  end
  return nil
end

return W
