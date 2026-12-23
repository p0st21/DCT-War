-- Tests of the pure rules, as { name, fn }. They run in the game (DCT.test) and outside it (tools/test.mjs).
local W = require("weapons")
local C = require("combat")
local A = require("anims")

local function same(a, b, what)
  if a ~= b then error(string.format("%s: %s, expected %s", what, tostring(a), tostring(b)), 2) end
end
local function near(a, b, what)
  if math.abs(a - b) > 1e-6 then error(string.format("%s: %s, expected %s", what, tostring(a), tostring(b)), 2) end
end

return {
  { "weapons: the table is complete", function()
    for _, id in ipairs(W.order) do
      local w = assert(W.get(id), id)
      assert(w.price > 0 and w.level >= 1 and w.level <= 12 and w.interval > 0 and w.range > 0, id)
      if w.kind ~= "melee" then assert(w.mag > 0 and w.reload > 0 and w.pack > 0 and w.max_reserve >= w.pack, id) end
    end
  end },
  { "weapons: buying", function()
    same(W.can_buy("pistol", 1, 2500, false), true, "enough")
    same(W.can_buy("pistol", 1, 2499, false), false, "too little money")
    same(W.can_buy("rocket", 7, 1e9, false), false, "level too low")
    same(W.can_buy("rocket", 1, 0, false, true), true, "free")
    same(W.can_buy("pistol", 1, 1e9, true, true), false, "already owned")
    same(W.can_buy("nuke", 12, 1e9, false), false, "unknown")
    same(W.can_buy("pistol", nil, nil, false), false, "no save")
  end },
  { "weapons: ammo packs", function()
    same(W.pack_room("pistol", 0), 48, "empty")
    same(W.pack_room("pistol", 230), 10, "nearly full")
    same(W.pack_room("pistol", 240), 0, "full")
    same(W.pack_room("wrench", 0), 0, "wrench")
  end },
  { "weapons: switching skips what is not owned", function()
    local own = { wrench = true, rifle = true }
    same(W.next_owned("wrench", own, 1), "rifle", "next")
    same(W.next_owned("rifle", own, 1), "wrench", "round")
    same(W.next_owned("wrench", own, -1), "rifle", "back")
    same(W.next_owned(nil, own, 1), "wrench", "first")
    same(W.next_owned("wrench", { wrench = true }, 1), "wrench", "only one")
    same(W.next_owned(nil, {}, 1), nil, "none")
  end },
  { "combat: semi-automatic needs a new press", function()
    local g = C.gun(W.get("pistol"), { mag = 3, reserve = 0 })
    same(C.trigger(g, 0, true, true), "shot", "press")
    same(C.trigger(g, 1, false, true), nil, "held")
    same(C.trigger(g, 1, true, true), "shot", "press again")
    same(C.trigger(g, 1.05, true, true), nil, "too soon")
    same(g.ammo.mag, 1, "rounds")
  end },
  { "combat: automatic fire keeps its rate", function()
    local g, n = C.gun(W.get("rifle"), { mag = 30, reserve = 0 }), 0
    for i = 0, 999 do if C.trigger(g, i / 1000, i == 0, true) == "shot" then n = n + 1 end end
    assert(n == 10 or n == 9, "shots in a second: " .. n)
  end },
  { "combat: empty and reload", function()
    local g = C.gun(W.get("pistol"), { mag = 0, reserve = 5 })
    same(C.trigger(g, 0, true, true), "empty", "empty")
    same(C.reload(g, 0), true, "starts")
    same(C.reload(g, 0.1), false, "only once")
    same(C.trigger(g, 0.5, true, true), nil, "no shot while reloading")
    same(C.update(g, 1), false, "not done")
    same(C.update(g, 1.6), true, "done")
    same(g.ammo.mag, 5, "magazine"); same(g.ammo.reserve, 0, "reserve")
    same(C.reload(g, 2), false, "nothing left")
  end },
  { "combat: bad ammo in a save is cleaned", function()
    local w = W.get("pistol")
    local a = C.clean_ammo(w, { mag = 99, reserve = -3 })
    same(a.mag, 12, "mag"); same(a.reserve, 0, "reserve")
    a = C.clean_ammo(w, { mag = "x", reserve = 0 / 0 })
    same(a.mag, 12, "text"); same(a.reserve, 0, "nan")
    same(C.clean_ammo(w, nil).mag, 12, "new weapon")
    same(C.clean_ammo(W.get("wrench"), nil), nil, "wrench")
  end },
  { "combat: blast gets weaker with distance", function()
    same(C.falloff(120, 0, 400), 120, "centre")
    same(C.falloff(120, 100, 400), 120, "inner")
    near(C.falloff(120, 250, 400), 60, "half way")
    same(C.falloff(120, 400, 400), 0, "edge")
  end },
  { "combat: machine damage warns, breaks and fades", function()
    local b = {}
    local p, e = C.hurt(b, 1, 40, 0); same(p, 40, "points"); same(e, nil, "nothing yet")
    p, e = C.hurt(b, 1, 15, 1); same(e, "warning", "warning")
    p, e = C.hurt(b, 1, 10, 2); same(e, nil, "warns once")
    near(C.points(b, 1, 2 + C.CALM_SECONDS + 2), 65 - 2 * C.FADE_PER_SECOND, "fades")
    p, e = C.hurt(b, 1, 500, 3); same(p, C.BROKEN_AT, "capped"); same(e, "broken", "broken")
    same(C.points(b, 2, 0), 0, "other machine")
    p, e = C.hurt({}, 1, 120, 0); same(e, "broken", "one rocket")
  end },
  { "anims: tracks are in order and end where they began", function()
    for id, a in pairs(A.list) do
      assert(W.get(id), id)
      for _, kind in ipairs({ "draw", "fire", "reload" }) do
        for part, track in pairs(a[kind] and a[kind].tracks or {}) do
          local what, last, known = id .. " " .. kind .. " " .. part, -1, false
          for _, n in ipairs(a.parts) do known = known or n == part end
          assert(known, what .. ": no such part")
          for _, k in ipairs(track) do assert(k[1] > last and k[1] <= 1, what .. ": time " .. k[1]); last = k[1] end
          same(last, 1, what .. ": end")
          local p = A.sample(track, 1)
          same(p.x == 0 and p.y == 0 and p.z == 0 and p.pitch == 0 and p.yaw == 0 and p.roll % 360 == 0 and not p.hide, true, what .. ": rest")
        end
      end
      if W.get(id).mag then assert(a.reload, id .. ": no reload") end
    end
  end },
  { "anims: no part jumps while it can be seen", function()
    for id, a in pairs(A.list) do
      local before
      for i = 0, 1000 do
        local p = A.pose(id, { reload = a.reload and i / 1000 or nil, empty = i < 1000 })
        for name, now in pairs(p) do
          local b = before and before[name]
          if b and not b.hide and not now.hide then
            local d = math.max(math.abs(now.x - b.x), math.abs(now.y - b.y), math.abs(now.z - b.z))
            assert(d < 4.5, string.format("%s %s jumps %.1f cm at %.3f", id, name, d, i / 1000))
          end
        end
        before = p
      end
    end
  end },
  { "anims: an empty pistol stays open until the reload ends", function()
    same(A.pose("pistol", { empty = true }).slide.x, -4.4, "open")
    same(A.pose("pistol", { empty = true, reload = 0.5 }).slide.x, -4.4, "while reloading")
    same(A.pose("pistol", { empty = true, reload = 0.9 }).slide.x, 0, "closed")
    same(A.pose("rocket", { empty = true }).mag.hide, true, "no rocket")
    same(A.pose("rocket", { empty = true, reload = 0.9 }).mag.hide, false, "new rocket")
  end },
  { "anims: the left hand holds on to the magazine", function()
    for _, id in ipairs({ "pistol", "rifle", "zapper", "rocket" }) do
      local a = A.list[id]
      local p = A.pose(id, { reload = 0.48, empty = true })
      local r, c = math.rad(p.mag.pitch), a.grab
      near(p.left.x + a.at.left[1], c[1] * math.cos(r) - c[3] * math.sin(r) + p.mag.x, id .. " x")
      near(p.left.z + a.at.left[3], c[1] * math.sin(r) + c[3] * math.cos(r) + p.mag.z, id .. " z")
      same(p.left.hide, false, id .. " there")
      same(A.pose(id, {}).left.hide, a.away ~= nil, id .. " at rest")
    end
  end },
  { "anims: the end of an arm is never in the picture", function()
    for id, a in pairs(A.list) do
      local w = W.get(id)
      for i = 0, 200 do
        for _, s in ipairs({ { reload = a.reload and i / 200 or nil }, { fire = a.fire.time * i / 200 }, { draw = a.draw.time * i / 200 } }) do
          local poses, x, y, z = A.pose(id, s), W.grip(w, 0)
          local b = poses.body
          for side in pairs(a.hands) do
            local ax, ay, az, up, yaw, long = A.arm(id, side, poses[side], x + b.x, y + b.y, z + b.z, b.pitch, b.yaw, b.roll)
            local p, q = math.rad(up), math.rad(yaw)
            near(ax + math.cos(p) * math.cos(q) * long, -14, id .. " behind the eye")
            near(az + math.sin(p) * long, -46, id .. " below the eye")
            assert(long > 20 and long < 160, string.format("%s %s arm of %.0f cm", id, side, long))
          end
        end
      end
    end
  end },
  { "weapons: aiming puts the sight before the eye", function()
    for _, id in ipairs(W.order) do
      local w = W.get(id)
      local x, y, z = W.grip(w, 0)
      same(x == w.hold[1] and y == w.hold[2] and z == w.hold[3], true, id .. " hip")
      if w.sight then
        x, y, z = W.grip(w, 1)
        near(y + w.sight[1], 0, id .. " side"); near(z + w.sight[2], 0, id .. " height"); near(x, w.aim, id .. " distance")
        near(W.fov(w, 90, 0), 90, id .. " no zoom"); assert(W.fov(w, 90, 1) < 80 and W.fov(w, 90, 1) > 50, id .. " zoom")
        near(W.spread(w, 1), w.spread * W.AIM_SPREAD, id .. " spread")
      end
      near(W.spread(w, 0), w.spread, id .. " spread from the hip")
    end
  end },
  { "anims: every reload sound comes once", function()
    local n = 0
    for i = 1, 200 do n = n + #A.events("rifle", (i - 1) / 200, i / 200) end
    same(n, 4, "sounds")
  end },
  { "combat: a cooldown per person", function()
    local b = {}
    same(C.once_per(b, "a", 6, 0), true, "first"); same(C.once_per(b, "a", 6, 5), false, "soon")
    same(C.once_per(b, "b", 6, 5), true, "other"); same(C.once_per(b, "a", 6, 6), true, "later")
  end },
  { "combat: directions and spread", function()
    local f = C.forward(0, 90); near(f.X, 0, "x"); near(f.Y, 1, "y")
    near(C.forward(90, 0).Z, 1, "up")
    for i = 0, 50 do
      local p, y = C.spread(10, 20, 2, function() return i / 50 end)
      assert(math.sqrt((p - 10) ^ 2 + (y - 20) ^ 2) <= 2 + 1e-9, "outside the cone")
    end
  end },
  { "combat: a ray meets a body", function()
    local o, f = { X = 0, Y = 0, Z = 160 }, { X = 1, Y = 0, Z = 0 }
    near(C.ray_body(o, f, { X = 500, Y = 10, Z = 90 }, 32, 90), 468, "hit")
    same(C.ray_body(o, f, { X = 500, Y = 40, Z = 90 }, 32, 90), nil, "beside")
    same(C.ray_body(o, f, { X = -500, Y = 0, Z = 90 }, 32, 90), nil, "behind")
    same(C.ray_body(o, f, { X = 500, Y = 0, Z = 20 }, 32, 90), nil, "above")
    same(C.ray_body(o, { X = 0, Y = 0, Z = -1 }, { X = 0, Y = 0, Z = 0 }, 32, 90), nil, "straight down")
  end },
}
