// Samples the mod's animations (DCTWar/anims.lua) for Blender. Run: node tools/preview.mjs out.json
import { LuaFactory } from 'wasmoon';
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join, dirname } from 'node:path';
const mod = join(dirname(fileURLToPath(import.meta.url)), '..', 'DCTWar');
const lua = await new LuaFactory().createEngine();
lua.global.set('js_file', n => readFileSync(join(mod, n + '.lua'), 'utf8'));
const text = await lua.doString(`
  local A, W = load(js_file("anims"))(), load(js_file("weapons"))()
  local FPS, out = 30, {}
  for _, id in ipairs(W.order) do
    local a, w = A.list[id], W.get(id)
    local function frame(clip, s)
      for part, p in pairs(A.pose(id, s)) do
        out[#out + 1] = string.format("%s %s %s %g %g %g %g %g %g %d", id, clip, part, p.x, p.y, p.z, p.pitch, p.yaw, p.roll, p.hide and 1 or 0)
      end
    end
    local function clip(name, time, make) for i = 0, math.ceil(time * FPS) do frame(name, make(math.min(time, i / FPS))) end end
    clip("draw", a.draw.time, function(t) return { draw = t } end)
    clip("fire", a.fire.time + 0.1, function(t) return { fire = t } end)
    if a.reload then clip("reload", w.reload, function(t) return { reload = t / w.reload, empty = t < w.reload } end) end
    out[#out + 1] = string.format("%s hold %g %g %g", id, w.hold[1], w.hold[2], w.hold[3])
  end
  return table.concat(out, "\\n")`);
const data = {};
for (const line of text.split('\n')) {
  const [id, clip, part, ...n] = line.split(' ');
  const d = data[id] ??= { clips: {} };
  if (clip === 'hold') { d.hold = [part, ...n].map(Number); continue; }
  const frames = d.clips[clip] ??= [];
  if (!frames.length || frames.at(-1)[part]) frames.push({});
  frames.at(-1)[part] = n.map(Number);
}
writeFileSync(process.argv[2], JSON.stringify(data));
console.log(Object.entries(data).map(([k, d]) => `${k}: ${Object.entries(d.clips).map(([c, f]) => `${c} ${f.length}`).join(', ')}`).join('\n'));
lua.global.close();
