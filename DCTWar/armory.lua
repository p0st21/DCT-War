-- The shop: buys weapons and ammo with company money.
local W = require("weapons")

local function dollars(n)
  local s = tostring(math.floor(n))
  repeat local k; s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2") until k == 0
  return "$" .. s
end

-- game: { data() -> { owned, ammo }, equip(id), ammo(id) -> { mag, reserve } }
return function(DCT, cfg, game)
  local menu

  local function pay(price)
    return cfg.free or DCT.spend_money(price, "hardware")
  end

  local function buy(id)
    local w, data = W.get(id), game.data()
    local ok, why = W.can_buy(id, DCT.level(), DCT.money(), data.owned[id], cfg.free)
    if not ok then DCT.toast(why, "warning"); return end
    if not pay(w.price) then DCT.toast("Not enough money", "warning"); return end
    data.owned[id] = true
    game.ammo(id)                      -- a new weapon comes with a full magazine
    DCT.toast(w.name .. " bought", "success")
    game.equip(id)
    menu:refresh()
  end

  local function buy_ammo(id)
    local w, a = W.get(id), game.ammo(id)
    local n = W.pack_room(id, a.reserve)
    if n <= 0 then DCT.toast("You can't carry more", "info"); return end
    if not pay(w.pack_price) then DCT.toast("Not enough money", "warning"); return end
    a.reserve = a.reserve + n
    menu:refresh()
  end

  menu = DCT.ui.menu({
    title = "Armory", subtitle = "Weapons for the data center", width = 720, height = 620,
    build = function(m)
      local data = game.data()
      if not data then m:text("Load a save first."); return end
      m:section("Weapons")
      for _, id in ipairs(W.order) do
        local w = W.get(id)
        if data.owned[id] then
          m:item(w.name, w.detail, "Equip", function() game.equip(id); menu:close() end)
        else
          local value = cfg.free and "Free" or dollars(w.price)
          if not cfg.free and (DCT.level() or 0) < w.level then value = "Level " .. w.level end
          m:item(w.name, w.detail, value, function() buy(id) end)
        end
      end
      local any = false
      for _, id in ipairs(W.order) do
        local w = W.get(id)
        if data.owned[id] and w.mag then
          if not any then m:section("Ammo"); any = true end
          local a = game.ammo(id)
          m:item(string.format("%s: %d rounds", w.name, w.pack), string.format("You carry %d of %d", a.reserve, w.max_reserve),
            cfg.free and "Free" or dollars(w.pack_price), function() buy_ammo(id) end)
        end
      end
      m:button("Close", "Secondary", function() menu:close() end)
    end,
  })
  return menu
end
