-- Crosshair, hit marker and ammo while a weapon is drawn. Takes no mouse or keys.
local HIDDEN, SHOWN = 1, 3
local HIT_SECONDS = 0.12

return function(DCT)
  local H = {}
  local widget, cross, mark, title, ammo
  local last, hit_till, count = {}, nil, 0

  local function new(class, outer)
    count = count + 1
    return StaticConstructObject(StaticFindObject("/Script/UMG." .. class), outer,
      FName(string.format("DCTWar_%s_%d_%d", class, os.time() % 1000000, count)))
  end

  local function put(canvas, child, x, y, ax, ay, dx, dy)
    local slot = canvas:AddChildToCanvas(child)
    slot:SetAnchors({ Minimum = { X = x, Y = y }, Maximum = { X = x, Y = y } })
    slot:SetAlignment({ X = ax, Y = ay })
    slot:SetPosition({ X = dx, Y = dy })
    slot:SetAutoSize(true)
  end

  local function build()
    local style = DCT.ui.style()
    widget = new("UserWidget", DCT.player())
    local tree = new("WidgetTree", widget)
    widget.WidgetTree = tree
    local canvas = new("CanvasPanel", tree)
    tree.RootWidget = canvas
    cross = DCT.ui.text(tree, "+", 22, style.Text, "Bold")
    mark = DCT.ui.text(tree, "X", 20, style.Danger, "Bold")
    title = DCT.ui.text(tree, " ", 15, style.TextSubtle, "SemiBold")
    ammo = DCT.ui.text(tree, " ", 24, style.Text, "Bold")
    put(canvas, cross, 0.5, 0.5, 0.5, 0.5, 0, 0)
    put(canvas, mark, 0.5, 0.5, 0.5, 0.5, 0, 0)
    put(canvas, title, 1, 1, 1, 1, -40, -150)
    put(canvas, ammo, 1, 1, 1, 1, -40, -112)
    mark:SetVisibility(HIDDEN)
    widget:SetVisibility(SHOWN)
    widget:AddToViewport(20)
  end

  function H.reset() widget, cross, mark, title, ammo, last, hit_till = nil, nil, nil, nil, nil, {}, nil end

  function H.show(on)
    if on and not DCT.valid(widget) then H.reset(); build() end
    if DCT.valid(widget) and last.on ~= on then widget:SetVisibility(on and SHOWN or HIDDEN); last.on = on end
  end

  local function text(key, box, value)
    if last[key] ~= value and DCT.valid(box) then box:SetText(FText(value)); last[key] = value end
  end

  function H.update(name, line, now, hip)
    if not last.on then return end
    text("title", title, name)
    text("ammo", ammo, line)
    if last.hip ~= hip and DCT.valid(cross) then cross:SetVisibility(hip and SHOWN or HIDDEN); last.hip = hip end    -- the sight takes over
    if hit_till and now >= hit_till then hit_till = nil; if DCT.valid(mark) then mark:SetVisibility(HIDDEN) end end
  end

  function H.hit(now)
    if DCT.valid(mark) then hit_till = now + HIT_SECONDS; mark:SetVisibility(SHOWN) end
  end

  return H
end
