// Tests without the game: compiles every Lua file, runs the pure tests, reads the models with the ModKit's own OBJ
// reader and plays main.lua against a small fake of the game. Setup once: npm install (in tools/). Run: node tools/test.mjs
import { LuaFactory } from 'wasmoon';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join, dirname } from 'node:path';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const mod = join(root, 'DCTWar');
const kit = join(root, 'DCTModKit/ue4ss/Mods/DCTModKit/Scripts/dctmk');
const lua = await new LuaFactory().createEngine();
const files = {};
for (const f of readdirSync(mod)) if (f.endsWith('.lua')) files[f.slice(0, -4)] = readFileSync(join(mod, f), 'utf8');
const models = {};
for (const f of readdirSync(join(mod, 'models'))) models['models/' + f] = readFileSync(join(mod, 'models', f), 'utf8');
lua.global.set('js_file', n => files[n]);
lua.global.set('js_names', Object.keys(files).join(' '));
lua.global.set('js_model', n => models[n]);
lua.global.set('js_mesh', readFileSync(join(kit, 'mesh.lua'), 'utf8'));
const code = await lua.doString(readFileSync(join(root, 'tools', 'fake_game.lua'), 'utf8'));
lua.global.close();
process.exit(code);
