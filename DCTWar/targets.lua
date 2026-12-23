-- What a shot hits and what that does. Everything that changes the game goes through this file and only runs for the
-- host or in single player.
local C = require("combat")

return function(DCT, cfg)
  local T = {}

  -- Switches for effects on the save. Off until the way was checked in the running game: a machine must never end up
  -- broken with no way to repair it.
  T.verified = { machines = true, staff = true }

  local VISIBILITY, NO_COLOR = 0, { R = 0, G = 0, B = 0, A = 0 }
  local OK, BROKEN, STARTING = 0, 2, 3
  local RESTART = 6           -- seconds; the game's own restart takes 4
  local STAFF_COOLDOWN, MOOD_DROP = 6, 3

  local book, staff_book, stunned, broken, checked = {}, {}, {}, {}, 0
  local staff, staff_at = {}, -1

  function T.reset() book, staff_book, stunned, broken, checked, staff, staff_at = {}, {}, {}, {}, 0, {}, -1 end

  -- Looked up at most twice a second: a rocket asks on every tick.
  local function employees()
    if os.clock() - staff_at > 0.5 then staff, staff_at = DCT.find_all("DCTEmployee"), os.clock() end
    return staff
  end

  local function is_a(o, class) return DCT.valid(o) and o:IsA("/Script/AITycoon." .. class) end

  -- Same way as the ModKit's DCT.aim: a hit result holds weak references.
  local function unwrap(v)
    local ok, inner = pcall(function() return v:get() end)
    if ok and inner ~= nil then return inner end
    return v
  end

  -- The first thing on the line, as { at, actor, distance } or nil.
  local function trace(from, to)
    local pc = DCT.player()
    local ksl = DCT.object("/Script/Engine.Default__KismetSystemLibrary")
    if not (DCT.valid(pc) and DCT.valid(pc.Pawn) and ksl) then return nil end
    local hit = {}
    if not ksl:LineTraceSingle(pc.Pawn, from, to, VISIBILITY, false, { pc.Pawn }, 0, hit, true, NO_COLOR, NO_COLOR, 0) then
      return nil
    end
    local l = hit.ImpactPoint or hit.Location
    local h = hit.HitObjectHandle
    local actor = unwrap(h and h.ReferenceObject and h.ReferenceObject:Get())
    if DCT.valid(actor) and actor:IsA("/Script/Engine.ActorComponent") then actor = actor:GetOwner() end
    if not DCT.valid(actor) then
      local comp = unwrap(hit.Component)
      actor = DCT.valid(comp) and comp:GetOwner() or nil
    end
    return { at = { X = l.X, Y = l.Y, Z = l.Z }, actor = DCT.valid(actor) and actor or nil, distance = hit.Distance }
  end

  -- Staff are found by their place, not by the trace: a seated employee has no collision.
  local function staff_on(from, dir, reach)
    local best, best_at
    for _, e in ipairs(employees()) do
      if DCT.valid(e) then
        local p = e:K2_GetActorLocation()
        local d = C.ray_body(from, dir, { X = p.X, Y = p.Y, Z = p.Z }, 32, 90)
        if d and d < reach then best, best_at, reach = e, d, d end
      end
    end
    return best, best_at
  end

  -- What lies on a line: { at, kind = "machine" | "staff" | "other" | nil, actor }. Without a hit `at` is the end.
  function T.look(from, dir, range)
    local to = { X = from.X + dir.X * range, Y = from.Y + dir.Y * range, Z = from.Z + dir.Z * range }
    local h = trace(from, to)
    local reach = h and C.distance(from, h.at) or range
    local e, d = staff_on(from, dir, reach)
    if e then
      return { kind = "staff", actor = e, at = { X = from.X + dir.X * d, Y = from.Y + dir.Y * d, Z = from.Z + dir.Z * d } }
    end
    if not h then return { at = to } end
    local a = h.actor
    if a and not is_a(a, "DCTUtilityActor") then a = DCT.placed_owner(a) or a end
    if is_a(a, "DCTUtilityActor") and a:CanBreak() then return { kind = "machine", actor = a, at = h.at } end
    return { kind = "other", actor = a, at = h.at }
  end

  -- The repair job the game itself gives a broken machine of this service tier (read from the game's code, tried on a
  -- large transformer and a cryo plant). Without a job nobody could repair it. Lower tiers need more than a job, and the
  -- game has no warning state for these, so all other machines take no damage.
  local BAY, STATION = 1, 15                                    -- first service part: electrical or cooling
  local JOBS = { [BAY] = { [3] = 6, [4] = 6 }, [STATION] = { [4] = 7 } }   -- GeneratorBreaker, CoolantReset
  local function job_for(m)
    local part = m:GetComponentByClass(DCT.object("/Script/AITycoon.DCTServicePartComponent"))
    local jobs = DCT.valid(part) and JOBS[part.Part]
    return jobs and DCT.valid(m.Repair) and jobs[m.ServiceTier] or nil
  end

  local function set_state(m, condition, job)
    local s = m.Repair.State
    s.Job, s.Bits, s.Flags = job, 0, s.Flags & 1                -- flag 1: the hatch is open
    m.Condition = condition
    m:OnRep_Condition()
    m.Repair:OnRep_State()
  end

  local function can_damage(m)
    return cfg.damage_machines and T.verified.machines and DCT.has_authority() and job_for(m)
  end

  -- Damage to a machine. Returns the points and what happened ("warning": half way, "broken" or nil).
  function T.hurt_machine(m, amount, now)
    if amount <= 0 or not can_damage(m) then return 0 end
    local key = m:GetAddress()
    local state = m:GetCondition()
    if stunned[key] then                                        -- a stunned machine can still be broken for good
      if C.points(book, key, now) >= C.BROKEN_AT then return C.BROKEN_AT end
    elseif state == BROKEN or state == STARTING then
      return C.BROKEN_AT
    elseif broken[key] then                                     -- repaired since then
      book[key], broken[key] = nil, nil
    end
    local points, event = C.hurt(book, key, amount * cfg.damage_factor, now)
    if event == "broken" then
      if stunned[key] then stunned[key] = nil else set_state(m, BROKEN, job_for(m)) end
      broken[key] = { m = m }
    end
    return points, event
  end

  -- The zapper: broken for some seconds, then as before. It has its repair job all the time, so a save made in between
  -- has a machine that can be repaired. A machine with a fault keeps it.
  function T.stun_machine(m, seconds, now)
    if not can_damage(m) then return false end
    local key = m:GetAddress()
    if stunned[key] then stunned[key].till = now + seconds; return true end
    if m:GetCondition() ~= OK then return false end
    set_state(m, BROKEN, job_for(m))
    stunned[key] = { m = m, till = now + seconds }
    return true
  end

  -- Called on every tick: ends stuns and restarts.
  function T.update(now)
    for key, s in pairs(stunned) do
      if now >= s.till then
        stunned[key] = nil
        local state = DCT.valid(s.m) and s.m:GetCondition()
        if state == BROKEN then set_state(s.m, OK, 0)
        elseif state == STARTING then broken[key] = { m = s.m } end     -- someone repaired it meanwhile
      end
    end
    -- The game never ends the restart of a repaired machine without load.
    if now < checked then return end
    checked = now + 1
    for key, b in pairs(broken) do
      local state = DCT.valid(b.m) and b.m:GetCondition()
      if state == STARTING then
        b.since = b.since or now
        if now - b.since > RESTART then set_state(b.m, OK, 0); book[key], broken[key] = nil, nil end
      elseif state ~= BROKEN then book[key], broken[key] = nil, nil end
    end
  end

  -- An employee staggers, complains and loses some mood. No more than once every few seconds each.
  function T.hit_staff(e, at, now)
    if not (cfg.staff_react and T.verified.staff and DCT.has_authority()) then return false end
    if not C.once_per(staff_book, e:GetAddress(), STAFF_COOLDOWN, now) then return false end
    local pawn = DCT.player().Pawn
    local slap, settings = pawn.Slap, DCT.settings("DCTSlapSettings")
    if DCT.valid(slap) and settings then
      local arm = settings.bShowFirstPersonArm      -- no slapping arm in front of the gun
      settings.bShowFirstPersonArm = false
      local ok, err = pcall(function() slap:MulticastSlap(e, at) end)
      settings.bShowFirstPersonArm = arm
      if not ok then DCT.warn("staff reaction: %s", tostring(err)) end
    end
    local list = DCT.game_state().Staff.Employees
    for i = 1, list:GetArrayNum() do
      local m = list[i]
      if DCT.valid(m.Pawn) and m.Pawn:GetAddress() == e:GetAddress() then
        m.Mood = math.max(0, m.Mood - MOOD_DROP)
        break
      end
    end
    return true
  end

  -- A rocket: every machine and employee in reach. Returns how many were hit.
  function T.blast(at, damage, radius, now)
    local n = 0
    for _, m in ipairs(DCT.find_all("DCTUtilityActor")) do
      if DCT.valid(m) and m:CanBreak() then
        local p = m:K2_GetActorLocation()
        local d = C.falloff(damage, C.distance(at, { X = p.X, Y = p.Y, Z = math.min(at.Z, p.Z + 150) }), radius)
        if d > 0 then n = n + 1; T.hurt_machine(m, d, now) end
      end
    end
    for _, e in ipairs(employees()) do
      if DCT.valid(e) then
        local p = e:K2_GetActorLocation()
        if C.distance(at, { X = p.X, Y = p.Y, Z = p.Z }) < radius then n = n + 1; T.hit_staff(e, at, now) end
      end
    end
    return n
  end

  return T
end
