-- The weapons and their numbers. Pure data and pure functions: no game objects, so it can be tested on its own.
-- Lengths in cm, times in seconds, spread and kick in degrees, prices in dollars.
local W = {}

W.order = { "wrench", "pistol", "rifle", "zapper", "rocket" }

W.list = {
  wrench = {
    name = "Service wrench", kind = "melee", detail = "Swings at whatever is in front of you. Needs no ammo.",
    damage = 25, interval = 0.55, range = 220, spread = 0, kick = 3,
    price = 500, level = 1, model = "wrench", hold = { 48, 20, -24 },
  },
  pistol = {
    name = "Pistol", kind = "bullet", detail = "One shot per click, 12 rounds.",
    damage = 15, interval = 0.18, range = 8000, spread = 0.5, kick = 2.5,
    mag = 12, reload = 1.2, pack = 48, pack_price = 150, max_reserve = 240,
    price = 2500, level = 1, model = "pistol", hold = { 46, 15, -17 }, muzzle = 17,
  },
  rifle = {
    name = "Rifle", kind = "bullet", auto = true, detail = "Keeps firing while you hold the button, 30 rounds.",
    damage = 10, interval = 0.1, range = 12000, spread = 1.2, kick = 1.2,
    mag = 30, reload = 1.8, pack = 90, pack_price = 600, max_reserve = 450,
    price = 25000, level = 4, model = "rifle", hold = { 44, 15, -18 }, muzzle = 46,
  },
  zapper = {
    name = "EMP zapper", kind = "emp", detail = "Knocks a machine out for a few seconds without damaging it.",
    damage = 0, stun = 10, interval = 0.9, range = 2500, spread = 0, kick = 1.5,
    mag = 5, reload = 2.0, pack = 10, pack_price = 1500, max_reserve = 60,
    price = 60000, level = 6, model = "zapper", hold = { 46, 15, -18 }, muzzle = 26,
  },
  rocket = {
    name = "Rocket launcher", kind = "rocket", detail = "A slow rocket with a 4 m blast. One round at a time.",
    damage = 120, blast = 400, speed = 3500, interval = 0.8, range = 15000, spread = 0, kick = 7,
    mag = 1, reload = 2.4, pack = 4, pack_price = 8000, max_reserve = 20,
    price = 250000, level = 8, model = "rocket", hold = { 40, 22, -14 }, muzzle = 48,
  },
}
for id, w in pairs(W.list) do w.id = id end

function W.get(id) return W.list[id] end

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
