// Runs the addon outside the game: its Lua files in fengari (a Lua VM in JavaScript) against tools/mock.lua, then
// the checks in tools/test.lua. The game runs Lua 5.1 and fengari 5.3, so this proves the logic, not the game's own
// functions: the auction house in the mock is written from the Classic documentation, not from this game.
//   node tools/test.js      (fengari is taken from ../addon/tools/node_modules)
const fs = require('fs'), path = require('path');
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require(path.join(__dirname, '..', '..', 'addon', 'tools', 'node_modules', 'fengari'));
const dir = path.join(__dirname, '..');
const toc = fs.readFileSync(path.join(dir, 'Tradewise.toc'), 'utf8').split(/\r?\n/).map(l => l.trim()).filter(l => l.endsWith('.lua'));
const L = lauxlib.luaL_newstate();
lualib.luaL_openlibs(L);
function run(code, name) {
  if (lauxlib.luaL_loadbuffer(L, to_luastring(code), null, to_luastring(name)) !== lua.LUA_OK || lua.lua_pcall(L, 0, 1, 0) !== lua.LUA_OK) {
    throw new Error('Lua: ' + to_jsstring(lua.lua_tostring(L, -1)));
  }
  const v = lua.lua_tonumber(L, -1); lua.lua_pop(L, 1); return v;
}
run(fs.readFileSync(path.join(__dirname, 'mock.lua'), 'utf8'), '@mock.lua');
run('TW = {}', '=tw');
for (const f of toc) {
  lua.lua_pushstring(L, to_luastring(fs.readFileSync(path.join(dir, f), 'utf8'))); lua.lua_setglobal(L, to_luastring('__src'));
  run(`local fn = assert(load(__src, '@${f}')); fn('Tradewise', TW)`, '=load ' + f);
}
const fails = run(fs.readFileSync(path.join(__dirname, 'test.lua'), 'utf8'), '@test.lua');
process.exit(fails ? 1 : 0);
