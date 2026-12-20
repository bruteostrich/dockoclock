const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const { lua, lauxlib, lualib, to_luastring, to_jsstring } = require('fengari');
const luaparse = require('luaparse');

process.chdir(path.join(__dirname, '..'));
const toc = fs.readFileSync('DockOClock/DockOClock.toc', 'utf8');
const interfaces = toc.split(/\r?\n/).filter(line => /^##\s*Interface:/i.test(line));
assert.deepEqual(interfaces, ['## Interface: 16001, 16002']);
assert.match(toc, /^## OptionalDeps: VoyagerForever, NauticusClassicResurrected, QuestieDB\r?$/m);
assert.match(toc, /^## SavedVariables: DockOClockSightings, DockOClockNauticus\r?$/m);
assert.match(toc, /^## SavedVariablesPerCharacter: DockOClockDB\r?$/m);
const version = require('../package.json').version;
assert.equal(toc.match(/^## Version: (\S+)/m)[1], version);
assert.equal(require('../package-lock.json').packages[''].version, version);
assert.ok(fs.readFileSync('DockOClock/Sync.lua', 'utf8').includes(`~RR|v=${version}|m=`),
  'The VYF1 request version must match the addon version');
const sources = toc.split(/\r?\n/).filter(line => line.endsWith('.lua'));
const scripts = dir => fs.readdirSync(dir).filter(file => file.endsWith('.lua')).sort();
assert.deepEqual([...sources].sort(), scripts('DockOClock'));
const suites = scripts('tests');
const references = {
  'interop/voyager103.lua': process.env.VOYAGER_SOURCE,
  'interop/nauticus155.lua': process.env.NAUTICUS_SOURCE,
  'interop/oneforall617.lua': process.env.ONEFORALL_SOURCE,
  'interop/questiedb.lua': process.env.QUESTIEDB_SOURCE,
  'interop/openmap.lua': process.env.OPENMAP_SOURCE,
};
for (const [file, source] of Object.entries(references)) {
  if (!source) continue;
  suites.push(file);
  luaparse.parse(fs.readFileSync(path.join('tests', file), 'utf8'), { luaVersion: '5.1' });
}
for (const dir of ['DockOClock', 'tests']) {
  for (const file of scripts(dir)) {
    const name = path.join(dir, file);
    try {
      luaparse.parse(fs.readFileSync(name, 'utf8'), { luaVersion: '5.1' });
    } catch (error) {
      throw new Error(name + ' ' + error.message);
    }
  }
}
console.log('PASS  TOC and Lua 5.1 syntax (' + sources.length + ' modules, ' + suites.length + ' suites)');

// Give each suite a fresh Lua state. The integration suite supplies WoW
// globals before loading the event handler and can simulate UI reloads.
for (const file of suites) {
  const state = lauxlib.luaL_newstate();
  lualib.luaL_openlibs(state);
  const program = [
    'local ns = {}',
    'local function loadAddon()',
    '  local addon = {}',
    ...sources.map(name => '  assert(loadfile("DockOClock/' + name + '"))("DockOClock", addon)'),
    '  return addon',
    'end',
    ...sources.filter(name => name !== 'Main.lua').map(name =>
      'assert(loadfile("DockOClock/' + name + '"))("DockOClock", ns)'),
    'local ref = ' + JSON.stringify((references[file] || '').replaceAll('\\', '/')),
    'local ok, err = xpcall(function() assert(loadfile("tests/' + file + '"))(ns, loadAddon, ref) end, debug.traceback)',
    'if not ok then error(err) end',
  ].join('\n');
  const result = lauxlib.luaL_dostring(state, to_luastring(program));
  if (result !== lua.LUA_OK) throw new Error(to_jsstring(lua.lua_tostring(state, -1)));
  lua.lua_close(state);
  console.log('PASS  ' + file);
}
