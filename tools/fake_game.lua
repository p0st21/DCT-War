-- Runs inside tools/test.mjs. A small fake of the ModKit and the game, just enough for main.lua.
local passed, failed = 0, 0
local function check(name, fn)
  local ok, err = pcall(fn)
  if ok then passed = passed + 1 else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local function eq(a, b, what) if a ~= b then error(string.format("%s: %s, expected %s", what, tostring(a), tostring(b)), 2) end end

for name in js_names:gmatch("%S+") do
  check("compiles: " .. name, function() assert(load(js_file(name), "@" .. name .. ".lua")) end)
end
local loaded = {}
function require(name)
  if loaded[name] == nil then loaded[name] = assert(load(js_file(name) or error("no module " .. name), "@" .. name .. ".lua"))() end
  return loaded[name]
end
for _, t in ipairs(require("tests")) do check(t[1], t[2]) end

-- Models, read by the ModKit's own code
local mesh
do
  local stubs = { ["dctmk.util"] = { read_file = function(p) return js_model(p) end, dirname = function(p) return p:match("^(.*)/") end,
    join = function(a, b) return a .. "/" .. b end, trim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end }, ["dctmk.ue"] = {} }
  local env = setmetatable({ require = function(n) return stubs[n] or {} end }, { __index = _G })
  mesh = assert(load(js_mesh, "@mesh.lua", "t", env))()
end
local W = require("weapons")
for _, id in ipairs(W.order) do
  check("model: " .. id, function()
    local front, total = -1e9, 0
    for _, part in ipairs(require("anims").list[id].parts) do
      local anims = require("anims")
      local m = mesh.load_file(anims.file(id, part), { up = "z", scale = 1 })
      total, front = total + m.triangles, math.max(front, part ~= "mag" and not anims.list[id].hands[part] and m.bounds.max.X or front)
      for _, s in ipairs(m.sections) do assert(m.colors[s.material], "no colour " .. s.material) end
    end
    assert(total > 500 and total < 11000, "triangles: " .. total)
    local muzzle = W.get(id).muzzle
    if muzzle then assert(math.abs(front - muzzle[1]) <= 3, "muzzle at " .. front) end
  end)
end
local station_groups
check("model: station", function()
  local m = mesh.load_file("models/station.obj", { up = "z", scale = 1 })
  assert(m.triangles < 40000, "triangles: " .. m.triangles)
  local b = m.bounds
  assert(b.max.X <= 31 and b.min.X >= -31 and b.max.Y <= 61 and b.min.Y >= -61 and b.min.Z >= -0.1 and b.max.Z <= 220,
    string.format("size %g..%g %g..%g %g..%g", b.min.X, b.max.X, b.min.Y, b.max.Y, b.min.Z, b.max.Z))
  station_groups = {}
  for _, g in ipairs(m.groups) do station_groups[g] = true end
  for _, id in ipairs(W.order) do assert(station_groups[id], "no group " .. id) end
end)

-- The fake game -----------------------------------------------------------------------------------------------
local clock, events, keys, timers, tests, warnings, toasts = 0, {}, {}, {}, {}, {}, {}
os.clock = function() return clock end
local money, level, down, save, authority = 3000, 1, false, {}, true
local shapes, addresses, fov, aiming = 0, 0, 0, false

local Any = {}                                   -- an object that accepts every method
Any.__index = function(t, k) return Any[k] or function() return nil end end
local function obj(t, class)
  addresses = addresses + 1
  t.address, t.class = addresses, class
  t.IsA = function(_, c) return c == "/Script/AITycoon." .. tostring(class) end
  t.GetAddress = function() return t.address end
  return setmetatable(t, Any)
end
local cam = obj({ K2_GetComponentLocation = function() return { X = 0, Y = 0, Z = 160 } end })
local pawn = obj({ Seating = {}, IsCarryingCable = function(p) return p.cable == true end, GetFirstPersonCamera = function() return cam end,
  GetBeanColor = function() return { R = 0.8, G = 0.1, B = 0.1 } end,
  Slap = obj({ n = 0, MulticastSlap = function(s) s.n = s.n + 1 end }) }, "DCTCharacter")
local builder = obj({ active = false, IsSessionActive = function(b) return b.active end })
local player = obj({ Pawn = pawn, bShowMouseCursor = false, GetBuilder = function() return builder end,
  IsInputKeyDown = function(_, k) if k.KeyName == "RightMouseButton" then return aiming end; return down end, FOV = function(_, v) fov = v end,
  PlayerCameraManager = obj({ GetCameraLocation = function() return { X = 0, Y = 0, Z = 160 } end,
    GetCameraRotation = function() return { Pitch = 0, Yaw = 0, Roll = 0 } end, GetFOVAngle = function() return fov > 0 and fov or 90 end }) })
local bay = obj({ Part = 1 })
local machine = obj({ Condition = 0, reps = 0, ServiceTier = 3, Repair = obj({ State = { Job = 0, Bits = 0, Flags = 1 }, OnRep_State = function() end }),
  GetComponentByClass = function() return bay end, CanBreak = function() return true end, GetCondition = function(m) return m.Condition end,
  OnRep_Condition = function(m) m.reps = m.reps + 1 end, K2_GetActorLocation = function() return { X = 1000, Y = 0, Z = 0 } end }, "DCTUtilityActor")
local worker = obj({ x = 5000, K2_GetActorLocation = function(w) return { X = w.x, Y = 0, Z = 90 } end }, "DCTEmployee")
local member = { Pawn = worker, Mood = 50, MoodTarget = 50 }
local slap_settings = { bShowFirstPersonArm = true }
local ksl = obj({ LineTraceSingle = function(_, _, from, to, _, _, _, _, hit)
  if not (from.X < 900 and to.X >= 900) then return false end
  hit.ImpactPoint, hit.Distance = { X = 900, Y = 0, Z = 160 }, 900 - from.X
  hit.Component = obj({ GetOwner = function() return machine end })
  return true
end })

FName, FText = function(s) return s end, function(s) return s end
Key = setmetatable({}, { __index = function(_, k) return #k <= 2 and 65 or nil end })
StaticFindObject = function() return obj({}) end
StaticConstructObject = function() return obj({ AddChildToCanvas = function() return obj({}) end }) end
LoadAsset = function() end

local fake_menu, stations, prompts_made, wall = {}, {}, {}, {}
local wall_look = { show = function(_, g, on) assert(station_groups[g], "no group " .. g); wall[g] = on end }
DCT = {
  placed = function(id) return id == "WeaponStation" and stations or nil end,
  prompt = function(a, o) assert(not prompts_made[a], "two prompts"); prompts_made[a] = o; return {} end,
  config = function(d) d.armory_key = USE_KEY == true; return d end, warn = function(f, ...) warnings[#warnings + 1] = string.format(f, ...) end, log = function() end,
  toast = function(t) toasts[#toasts + 1] = t end, on = function(e, f) events[e] = f end, key = function(k, f) keys[k] = f end,
  every = function(_, f) timers[#timers + 1] = f end, test = function(n, f) tests[n] = f end,
  save_data = function() return save end, has_authority = function() return authority end,
  player = function() return player end, valid = function(o) return type(o) == "table" end,
  level = function() return level end, money = function() return money end,
  spend_money = function(n, c) assert(math.type(n) == "integer" and c == "hardware"); if n > money then return false end; money = money - n; return true end,
  object = function(p) return p:find("Kismet") and ksl or obj({}) end, settings = function() return slap_settings end,
  find_all = function(c) return c == "DCTEmployee" and { worker } or { machine } end, placed_owner = function() return nil end,
  game_state = function() return { Staff = { Employees = setmetatable({ member }, { __index = { GetArrayNum = function() return 1 end } }) } } end,
  shape = function() shapes = shapes + 1; return obj({ StaticMeshComponent = obj({}) }) end, blocks_clear = function() end,
  mesh = { load = function(f, o) return mesh.load_file(f, o) end, apply = function() return { component = obj({}) } end, look_of = function(a) return prompts_made[a] and wall_look or nil end },
  ui = { style = function() return {} end, text = function() return obj({}) end,
    menu = function(o) fake_menu = o; local m = { open_now = false }
      function m:is_open() return self.open_now end
      function m:open() self.open_now = true; player.bShowMouseCursor = true; self:refresh() end
      function m:close() self.open_now = false; player.bShowMouseCursor = false end
      function m:refresh() o.rows = {}; o.build({ section = function() end, text = function() end, button = function() end,
        item = function(_, title, _, value, fn) o.rows[title] = { value = value, fn = fn } end }) end
      return m end },
}

local function run(seconds, hold)
  down = hold == true
  for _ = 1, math.max(1, math.floor(seconds / 0.016 + 0.5)) do
    clock = clock + 0.016
    for _, f in ipairs(timers) do f() end
  end
end
local function click() run(0.03, true); run(0.5, false) end
local function row(title) return assert(fake_menu.rows[title], "no row " .. title) end
local function no_warnings() eq(#warnings, 0, "warnings (" .. tostring(warnings[1]) .. ")") end

check("game: loads", function()
  USE_KEY = true
  assert(load(js_file("main"), "@main.lua"))()
  run(0.1, true); keys.F5(); eq(toasts[1], nil, "nothing before a save")
  events.map_loaded(); events.save_loaded("slot", "name"); events.game_ready()
  no_warnings()
end)
check("game: drawing without a weapon explains itself", function() keys.H(); assert(toasts[#toasts]:find("station"), "toast"); toasts = {} end)
check("game: buying takes the money once", function()
  keys.F5()
  eq(row("Rifle").value, "Level 4", "locked"); row("Rifle").fn(); eq(money, 3000, "locked weapon")
  eq(row("Pistol").value, "$2,500", "price"); row("Pistol").fn(); eq(money, 500, "paid")
  eq(save.owned.pistol, true, "owned"); eq(save.ammo.pistol.mag, 12, "full")
  row("Pistol: 48 rounds").fn(); eq(money, 350, "ammo paid"); eq(save.ammo.pistol.reserve, 48, "reserve")
end)
check("game: nothing fires in a menu, nor from the click that closes it", function()
  run(0.2, true); eq(save.ammo.pistol.mag, 12, "in the menu")
  keys.F5(); run(0.2, true); eq(save.ammo.pistol.mag, 12, "same click"); run(0.1, false)
end)
check("game: a click fires one round", function() run(0.5, true); run(0.1); eq(save.ammo.pistol.mag, 11, "rounds"); no_warnings() end)
check("game: nothing fires while building, seated or with a cable", function()
  builder.active = true; click(); builder.active = false; run(0.1)
  pawn.cable = true; click(); pawn.cable = nil; run(0.1)
  pawn.Seating.Seat = obj({}); click(); pawn.Seating.Seat = nil; run(0.1)
  eq(save.ammo.pistol.mag, 11, "rounds")
end)
check("game: a machine without a known repair job takes no damage", function()
  machine.ServiceTier = 1; for _ = 1, 9 do click() end; machine.ServiceTier = 3
  eq(machine.Condition, 0, "condition"); eq(machine.reps, 0, "calls"); eq(member.Mood, 50, "mood")
end)
check("game: reload", function() keys.R(); run(1.6); eq(save.ammo.pistol.mag, 12, "magazine"); eq(save.ammo.pistol.reserve, 38, "reserve"); no_warnings() end)

-- From here on with the switches on, as after the check in the game.
local T
do
  local make = loaded.targets
  loaded.targets = function(...) T = make(...); T.verified.machines, T.verified.staff = true, true; return T end
  timers, money, level, save = {}, 1e9, 12, {}
  assert(load(js_file("main"), "@main.lua"))()
  events.map_loaded(); events.save_loaded(); events.game_ready()
  keys.F5()
  for _, id in ipairs(W.order) do row(W.get(id).name).fn() end
  keys.F5(); run(0.1)
end
local function use(id) for _ = 1, 6 do if save.last == id then break end; keys.X(); run(0.05) end; eq(save.last, id, "weapon") end
check("game: every weapon can be bought and drawn", function() for _, id in ipairs(W.order) do use(id) end; no_warnings() end)
check("game: the rifle warns, then breaks a machine", function()
  clock = clock + 100; use("rifle"); machine.Condition = 0
  run(0.75, true); eq(machine.Condition, 0, "half way"); run(0.6, true); eq(machine.Condition, 2, "broken")
  eq(machine.Repair.State.Job, 6, "repair job"); eq(machine.Repair.State.Flags, 1, "hatch")
  local reps = machine.reps; run(0.5, true); eq(machine.reps, reps, "left alone once broken"); run(0.1)
end)
check("game: a restart that never ends is ended", function()
  machine.Condition = 3; run(4); eq(machine.Condition, 3, "still starting"); run(5); eq(machine.Condition, 0, "running")
end)
check("game: a repaired machine starts fresh", function()
  machine.Condition = 0; use("wrench"); player.PlayerCameraManager.GetCameraLocation = function() return { X = 750, Y = 0, Z = 160 } end
  click(); eq(machine.Condition, 0, "one swing"); run(0.1); click(); eq(machine.Condition, 0, "two swings")
  player.PlayerCameraManager.GetCameraLocation = function() return { X = 0, Y = 0, Z = 160 } end
end)
check("game: the zapper stuns and lets go", function()
  machine.Condition = 0; use("zapper"); click(); eq(machine.Condition, 2, "stunned"); eq(machine.Repair.State.Job, 6, "job"); run(10.1); eq(machine.Condition, 0, "back"); eq(machine.Repair.State.Job, 0, "no job")
end)
check("game: a rocket flies, then breaks the machine", function()
  clock = clock + 100; use("rocket"); run(0.03, true); eq(machine.Condition, 0, "still flying"); run(0.6); eq(machine.Condition, 2, "broken")
  run(3); eq(save.ammo.rocket.mag, 0, "no reserve, no reload")
end)
check("game: staff lose mood once per cooldown", function()
  worker.x = 500; clock = clock + 100; use("pistol"); click(); click(); no_warnings()
  eq(member.Mood, 47, "mood"); eq(pawn.Slap.n, 1, "reaction"); eq(slap_settings.bShowFirstPersonArm, true, "setting restored")
  worker.x = 5000
end)
check("game: aiming zooms in and out", function()
  use("rifle"); run(0.1); eq(fov, 0, "game's own"); aiming = true; run(0.4); assert(fov > 55 and fov < 70, "zoom " .. fov)
  keys.R(); save.ammo.rifle.reserve = 90; aiming = true; run(0.4); keys.H(); eq(fov, 0, "put away"); aiming = false; keys.H(); run(0.1); eq(fov, 0, "back"); no_warnings()
  use("wrench"); aiming = true; run(0.4); eq(fov, 0, "no sight, no zoom"); aiming = false; run(0.1)
end)
check("game: long bursts reuse their tracers", function()
  save.ammo.rifle.reserve = 450; use("rifle"); run(5, true); local n = shapes; save.ammo.rifle.reserve = 450; run(60, true)
  assert(shapes - n <= 1, "new shapes: " .. shapes - n); run(0.1)
end)
check("game: the station opens the armory and shows the weapons", function()
  local s = obj({}); stations[1] = s; run(0.6); run(0.6)
  assert(prompts_made[s], "no prompt"); eq(wall.rifle, false, "the rifle is in the hand"); eq(wall.pistol, true, "the pistol hangs there")
  prompts_made[s].fn(); run(0.1); assert(row("Pistol"), "menu"); eq(player.bShowMouseCursor, true, "open"); run(0.6); eq(wall.rifle, true, "put back")
  keys.F5(); run(0.6); eq(wall.rifle, false, "in the hand again"); no_warnings()
end)
check("game: without the setting there is no armory key", function()
  local k, e, t, ts = keys, events, timers, tests; keys, events, timers, tests, USE_KEY = {}, {}, {}, {}, false
  assert(load(js_file("main"), "@main.lua"))(); eq(keys.F5, nil, "key"); assert(keys.H, "other keys")
  keys, events, timers, tests = k, e, t, ts
end)
check("game: a guest can't draw", function() keys.H(); authority = false; toasts = {}; keys.H(); assert(toasts[1]:find("host"), "toast"); authority = true end)
check("game: an error puts the weapon away once", function()
  keys.H(); run(0.1); local old = player.PlayerCameraManager.GetCameraRotation
  player.PlayerCameraManager.GetCameraRotation = function() error("boom") end
  run(0.5, true); eq(#warnings, 1, "warnings"); player.PlayerCameraManager.GetCameraRotation = old; warnings = {}
end)
check("game: loading another save forgets the old one", function()
  save, prompts_made = {}, {}; events.map_loaded(); run(0.1, true); events.save_loaded(); events.game_ready(); toasts = {}; run(0.1); keys.H()
  assert(toasts[1]:find("station"), "no weapon in the new save"); no_warnings()
end)
for name, fn in pairs(tests) do if name:find("^game") then check("in-game test runs: " .. name, fn) end end

print(string.format("%d passed, %d failed", passed, failed))
return failed == 0 and 0 or 1
