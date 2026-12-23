-- The weapon station: a buildable that opens the armory with E and shows the weapons on its wall. The one in the
-- player's hand is missing from the wall.
local W = require("weapons")
local ID = "WeaponStation"

return function(DCT, open)
  local S = {}
  local known = {}          -- address -> { actor, prompt, held }

  function S.reset() known = {} end
  function S.count() return #(DCT.placed(ID) or {}) end

  -- Looks for new stations and puts the weapon in the hand off the wall. Called about twice a second.
  function S.update(held)
    for _, actor in ipairs(DCT.placed(ID) or {}) do
      if DCT.valid(actor) then
        local key = actor:GetAddress()
        local s = known[key]
        if not s or not DCT.valid(s.actor) then
          s = { actor = actor }
          known[key] = s
          local ok, p = pcall(DCT.prompt, actor, { action = "Open", name = "Armory", fn = open })
          if ok then s.prompt = p else DCT.warn("station prompt: %s", tostring(p)) end
        end
        local look = DCT.mesh.look_of(actor)
        if look and (s.look ~= look or s.held ~= held) then
          for _, id in ipairs(W.order) do look:show(id, id ~= held) end
          s.look, s.held = look, held
        end
      end
    end
  end

  return S
end
