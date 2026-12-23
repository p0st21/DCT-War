-- Shooting rules: ammo, reload, rate of fire, spread, blast and machine damage. Pure: no game objects, and the time
-- `now` (seconds) always comes from the caller, so it can be tested on its own.
local C = {}

C.WARNING_AT = 50     -- damage points at which a machine is in the Warning state
C.BROKEN_AT = 100     -- ... and at which it breaks
C.CALM_SECONDS = 8    -- after this long without a hit, damage starts to fade
C.FADE_PER_SECOND = 5

-- Guns --------------------------------------------------------------------------------------------------------

-- The state of one weapon in the hand. `ammo` = { mag, reserve } from the save, changed in place.
function C.gun(w, ammo)
  return { w = w, ammo = ammo, next_shot = 0, reload_until = nil }
end

function C.clean_ammo(w, ammo)
  if not w.mag then return nil end
  local function whole(v, max, default)
    v = tonumber(v)
    if not v or v ~= v then return default end
    return math.floor(math.max(0, math.min(max, v)))
  end
  ammo = type(ammo) == "table" and ammo or {}
  ammo.mag = whole(ammo.mag, w.mag, w.mag)
  ammo.reserve = whole(ammo.reserve, w.max_reserve, 0)
  return ammo
end

function C.is_reloading(g) return g.reload_until ~= nil end

-- Starts a reload. false when the magazine is full, nothing is left or it already runs.
function C.reload(g, now)
  local w, a = g.w, g.ammo
  if not w.mag or g.reload_until or a.mag >= w.mag or a.reserve <= 0 then return false end
  g.reload_until = now + w.reload
  return true
end

-- How far the reload is, 0 to 1, or nil.
function C.reload_progress(g, now)
  if not g.reload_until then return nil end
  return math.max(0, math.min(1, 1 - (g.reload_until - now) / g.w.reload))
end

-- Finishes a reload when its time is over. true at that moment.
function C.update(g, now)
  if not g.reload_until or now < g.reload_until then return false end
  g.reload_until = nil
  local take = math.min(g.w.mag - g.ammo.mag, g.ammo.reserve)
  g.ammo.mag, g.ammo.reserve = g.ammo.mag + take, g.ammo.reserve - take
  return true
end

-- Pulls the trigger. "shot", "empty" (nothing in the magazine) or nil (not yet). `pressed`: the button went down
-- in this tick, `held`: it is down.
function C.trigger(g, now, pressed, held)
  if not (pressed or (held and g.w.auto)) then return nil end
  if g.reload_until or now < g.next_shot then return nil end
  if g.w.mag and g.ammo.mag <= 0 then
    if not pressed then return nil end
    return "empty"
  end
  g.next_shot = now + g.w.interval
  if g.w.mag then g.ammo.mag = g.ammo.mag - 1 end
  return "shot"
end

-- Aim ---------------------------------------------------------------------------------------------------------

-- A direction up to `degrees` away from pitch and yaw. rnd() gives 0..1.
function C.spread(pitch, yaw, degrees, rnd)
  if degrees <= 0 then return pitch, yaw end
  local r, a = degrees * math.sqrt(rnd()), 2 * math.pi * rnd()
  return pitch + r * math.sin(a), yaw + r * math.cos(a)
end

function C.forward(pitch, yaw)
  local p, y = math.rad(pitch), math.rad(yaw)
  return { X = math.cos(p) * math.cos(y), Y = math.cos(p) * math.sin(y), Z = math.sin(p) }
end

function C.distance(a, b)
  local x, y, z = a.X - b.X, a.Y - b.Y, a.Z - b.Z
  return math.sqrt(x * x + y * y + z * z)
end

-- Where a ray meets a standing body (a cylinder around `centre`): the distance along the ray, or nil.
function C.ray_body(from, dir, centre, radius, half_height)
  local flat = dir.X * dir.X + dir.Y * dir.Y
  if flat < 1e-6 then return nil end                      -- straight up or down
  local t = ((centre.X - from.X) * dir.X + (centre.Y - from.Y) * dir.Y) / flat
  if t <= 0 then return nil end
  local x, y = from.X + dir.X * t - centre.X, from.Y + dir.Y * t - centre.Y
  if x * x + y * y > radius * radius then return nil end
  if math.abs(from.Z + dir.Z * t - centre.Z) > half_height then return nil end
  return math.max(0, t - radius)
end

-- Blast damage at a distance: full in the inner quarter, then down to 0 at the edge.
function C.falloff(damage, distance, radius)
  if radius <= 0 or distance >= radius then return 0 end
  local inner = radius / 4
  if distance <= inner then return damage end
  return damage * (radius - distance) / (radius - inner)
end

-- Machines ----------------------------------------------------------------------------------------------------

local function faded(m, now)
  local calm = now - m.at - C.CALM_SECONDS
  if calm <= 0 then return m.points end
  return math.max(0, m.points - calm * C.FADE_PER_SECOND)
end

-- Damage points of machine `key` now. `book` is a plain table: key -> { points, at }.
function C.points(book, key, now)
  local m = book[key]
  return m and faded(m, now) or 0
end

-- Adds damage. Returns the points and "warning" or "broken" when this hit crossed that line.
function C.hurt(book, key, amount, now)
  local before = C.points(book, key, now)
  local after = math.min(C.BROKEN_AT, before + math.max(0, amount))
  book[key] = { points = after, at = now }
  if before < C.BROKEN_AT and after >= C.BROKEN_AT then return after, "broken" end
  if before < C.WARNING_AT and after >= C.WARNING_AT then return after, "warning" end
  return after, nil
end

-- true at most once per `seconds` for a key, e.g. for the reaction of one employee.
function C.once_per(book, key, seconds, now)
  if book[key] and now < book[key] then return false end
  book[key] = now + seconds
  return true
end

return C
