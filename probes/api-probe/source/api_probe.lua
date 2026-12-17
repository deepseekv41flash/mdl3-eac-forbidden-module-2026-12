-- HD2 Lua API Probe 1.0.0 (READ-ONLY) -- enumerate the game's own Lua surface once
--
-- Does three things: (1) enumerate _G / stingray classes and their keys
-- (2) record capability facts (ffi/jit/io/os/package/debug) (3) a few read-only getters.
-- Mutates nothing: no set_/create_/destroy_/teleport_; every engine call is pcall-guarded.
-- Log: %LOCALAPPDATA%\HD2ApiProbe.log
function init() end
function shutdown() end
function update(dt) end
function render() end
if stingray.Application.build() ~= "release" then require("debug") end
if rawget(_G, "jit") then jit.off() end

local VERSION = '1.0.0'
local sr = stingray
local PREFIX = 'APIP'
local DONE = false
local TICKS = 0
local LOG = nil

local function logpath()
  local ok, base = pcall(os.getenv, 'LOCALAPPDATA')
  if ok and type(base) == 'string' and base ~= '' then
    return base .. string.char(92) .. 'HD2ApiProbe.log'
  end
  return nil
end

local function L(text)
  if not LOG then return end
  local ok, h = pcall(io.open, LOG, 'a')
  if not ok or not h then return end
  pcall(h.write, h, PREFIX .. ' ' .. tostring(text) .. '\n')
  pcall(h.close, h)
end

local function sstr(v)
  local ok, s = pcall(tostring, v)
  if ok then return s end
  return '<tostring failed>'
end

local function keys(t)
  local out = {}
  if type(t) ~= 'table' then return out end
  local ok = pcall(function()
    for k in pairs(t) do
      if type(k) == 'string' then out[#out + 1] = k end
    end
  end)
  if not ok then return out end
  table.sort(out)
  return out
end

local function join(list, sep)
  local out = {}
  for i = 1, #list do out[i] = list[i] end
  return table.concat(out, sep)
end

local function capability_facts()
  local ffi_v = rawget(_G, 'ffi')
  local jit_v = rawget(_G, 'jit')
  L('FACT ffi=' .. sstr(ffi_v) .. ' jit=' .. sstr(jit_v))
  L('FACT io=' .. type(io) .. ' os=' .. type(os) .. ' debug=' .. type(debug))
  L('FACT coroutine=' .. type(coroutine) .. ' string=' .. type(string) .. ' table=' .. type(table))
  if package then
    L('FACT package.loadlib=' .. type(package.loadlib) .. ' cpath=' .. sstr(package.cpath))
    L('FACT package.path=' .. sstr(package.path))
    local n = 0
    if type(package.loaders) == 'table' then n = #package.loaders end
    L('FACT package.loaders=' .. n)
  end
  L('FACT arg=' .. type(arg) .. ' _VERSION=' .. sstr(_VERSION))
end

local function class_dump()
  local classes = keys(sr)
  L('STINGRAY class_count=' .. #classes)
  L('STINGRAY_CLASSES ' .. join(classes, ' '))
  for i = 1, #classes do
    local name = classes[i]
    local v = sr[name]
    local tv = type(v)
    if tv == 'table' then
      local ks = keys(v)
      L('CLASS ' .. name .. ' n=' .. #ks .. ' keys=' .. join(ks, ','))
    else
      L('CLASS ' .. name .. ' type=' .. tv)
    end
  end
end

local function registry_dump()
  if type(debug) ~= 'table' or type(debug.getregistry) ~= 'function' then
    L('REGISTRY unavailable')
    return
  end
  local ok, reg = pcall(debug.getregistry)
  if not ok or type(reg) ~= 'table' then
    L('REGISTRY getregistry failed: ' .. sstr(reg))
    return
  end
  local n, names = 0, {}
  pcall(function()
    for k, v in pairs(reg) do
      if type(v) == 'table' then
        n = n + 1
        if type(k) == 'string' then names[#names + 1] = k end
      end
    end
  end)
  table.sort(names)
  L('REGISTRY table_count=' .. n .. ' names=' .. join(names, ','))
end

local function getter_smoke()
  local okB, build = pcall(sr.Application.build)
  L('GET Application.build ok=' .. sstr(okB) .. ' val=' .. sstr(build))
  local okBb, w2, h2 = pcall(sr.Application.back_buffer_size)
  L('GET back_buffer_size ok=' .. sstr(okBb) .. ' w=' .. sstr(w2) .. ' h=' .. sstr(h2))
  local okT, tsl = pcall(sr.Application.time_since_launch)
  L('GET time_since_launch ok=' .. sstr(okT) .. ' val=' .. sstr(tsl))
  local okW, worlds = pcall(sr.Application.worlds)
  if okW and type(worlds) == 'table' then
    L('GET Application.worlds count=' .. #worlds)
  else
    L('GET Application.worlds ok=' .. sstr(okW) .. ' type=' .. type(worlds))
  end
  local okM, w = pcall(sr.Application.main_world)
  L('GET main_world ok=' .. sstr(okM) .. ' type=' .. type(w))
  if not okM or type(w) ~= 'table' then return end
  local okN, n = pcall(sr.World.num_units, w)
  L('GET World.num_units ok=' .. sstr(okN) .. ' n=' .. sstr(n))
  local okL, levels = pcall(sr.World.levels, w)
  if okL and type(levels) == 'table' then
    L('GET World.levels count=' .. #levels)
  else
    L('GET World.levels ok=' .. sstr(okL) .. ' type=' .. type(levels))
  end
  local okU, units = pcall(sr.World.units, w)
  if not okU or type(units) ~= 'table' then
    L('GET World.units ok=' .. sstr(okU) .. ' type=' .. type(units))
    return
  end
  L('GET World.units ok=true len=' .. #units)
  local u = units[1]
  if u == nil then
    L('GET units[1] nil')
    return
  end
  local okA, alive = pcall(sr.Unit.alive, u)
  L('GET Unit.alive(units[1]) ok=' .. sstr(okA) .. ' val=' .. sstr(alive))
  if not okA or not alive then return end
  local okR, rn = pcall(sr.Unit.resource_name, u)
  L('GET Unit.resource_name ok=' .. sstr(okR) .. ' val=' .. sstr(rn))
  local okD, dn = pcall(sr.Unit.debug_name, u)
  L('GET Unit.debug_name ok=' .. sstr(okD) .. ' val=' .. sstr(dn))
  local okP, p = pcall(sr.Unit.world_position, u)
  if okP and type(p) == 'table' then
    local okx, x = pcall(function() return p.x end)
    local oky, y = pcall(function() return p.y end)
    local okz, z = pcall(function() return p.z end)
    L('GET Unit.world_position ok=true x=' .. sstr(x) .. ' y=' .. sstr(y) .. ' z=' .. sstr(z))
  else
    L('GET Unit.world_position ok=' .. sstr(okP) .. ' ' .. sstr(p))
  end
  local okC, cams = pcall(sr.Unit.num_cameras, u)
  L('GET Unit.num_cameras ok=' .. sstr(okC) .. ' val=' .. sstr(cams))
  local okG, can = pcall(sr.Application.can_get, 'lua', 'mods/hd2_p2p_ping/rtt_hud')
  L('GET Application.can_get(lua,mods/...) ok=' .. sstr(okG) .. ' val=' .. sstr(can))
end

local function run_once()
  DONE = true
  LOG = logpath()
  L('===== HD2 Lua API Probe ' .. VERSION .. ' =====')
  if not LOG then return end
  pcall(function() L('STAGE 1 boot, build=' .. sstr(sr.Application.build())) end)
  pcall(capability_facts)
  pcall(function() L('STAGE 2 global') end)
  local g = keys(_G)
  L('GLOBAL n=' .. #g .. ' keys=' .. join(g, ','))
  pcall(function() L('STAGE 3 stingray classes') end)
  pcall(class_dump)
  pcall(function() L('STAGE 4 registry') end)
  pcall(registry_dump)
  pcall(function() L('STAGE 5 getters') end)
  pcall(getter_smoke)
  pcall(function() L('STAGE 6 done') end)
  L('===== END =====')
end

local function world_phase()
  L('WORLD phase start t=' .. sstr(sr.Application.time_since_launch()))
  local okI, bid = pcall(sr.Application.build_identifier)
  L('APPL build_identifier ok=' .. sstr(okI) .. ' val=' .. sstr(bid))
  local okP, plat = pcall(sr.Application.platform)
  L('APPL platform ok=' .. sstr(okP) .. ' val=' .. sstr(plat))
  local okPid, pid = pcall(sr.Application.process_id)
  L('APPL process_id ok=' .. sstr(okPid) .. ' val=' .. sstr(pid))
  local okS, sid = pcall(sr.Application.session_id)
  L('APPL session_id ok=' .. sstr(okS) .. ' val=' .. sstr(sid))
  local okW, worlds = pcall(sr.Application.worlds)
  if not okW or type(worlds) ~= 'table' then
    L('WORLDS unavailable ok=' .. sstr(okW))
    return
  end
  L('WORLDS count=' .. #worlds)
  for i = 1, #worlds do
    L('WORLD before num_units i=' .. i)
    local okN, n = pcall(sr.World.num_units, worlds[i])
    L('WORLD num_units i=' .. i .. ' ok=' .. sstr(okN) .. ' n=' .. sstr(n))
  end
  -- TRAP (measured 2026-11-25): Application.main_world() at boot returns a userdata that makes
  -- World.num_units die with a native AV (pcall cannot catch it). Use worlds()[i] instead.
  L('WORLD main_world getters skipped on purpose (known AV trap)')
  local w, best = nil, -1
  for i = 1, #worlds do
    local okN, n = pcall(sr.World.num_units, worlds[i])
    if okN and type(n) == 'number' and n > best then
      w, best = worlds[i], n
    end
  end
  L('WORLD picked world with num_units=' .. sstr(best))
  if w == nil then return end
  local okN2, n2 = pcall(sr.World.num_units, w)
  L('WORLD picked num_units ok=' .. sstr(okN2) .. ' n=' .. sstr(n2))
  local okU, units = pcall(sr.World.units, w)
  if not okU or type(units) ~= 'table' then
    L('WORLD main units ok=' .. sstr(okU) .. ' type=' .. type(units))
    return
  end
  L('WORLD main units len=' .. #units)
  local u = units[1]
  if u == nil then
    L('WORLD units[1] nil')
    return
  end
  local okA, alive = pcall(sr.Unit.alive, u)
  L('UNIT alive ok=' .. sstr(okA) .. ' val=' .. sstr(alive))
  if not okA or not alive then return end
  local okR, rn = pcall(sr.Unit.resource_name, u)
  L('UNIT resource_name ok=' .. sstr(okR) .. ' ' .. sstr(rn))
  local okD, dn = pcall(sr.Unit.debug_name, u)
  L('UNIT debug_name ok=' .. sstr(okD) .. ' ' .. sstr(dn))
  local okWp, wp = pcall(sr.Unit.world_position, u)
  if okWp and type(wp) == 'table' then
    L('UNIT world_position ' .. sstr(wp.x) .. ' ' .. sstr(wp.y) .. ' ' .. sstr(wp.z))
  else
    L('UNIT world_position ok=' .. sstr(okWp))
  end
  L('WORLD phase end')
end

local game_update = update
function update(dt)
  TICKS = TICKS + 1
  if not DONE then
    local ok, err = pcall(run_once)
    if not ok then L('FATAL run_once: ' .. sstr(err)) end
    return
  end
  if TICKS == 30 then
    local ok, err = pcall(registry_dump)
    if not ok then L('FATAL registry: ' .. sstr(err)) end
  end
  if TICKS == 300 then
    local ok, err = pcall(world_phase)
    if not ok then L('FATAL world_phase: ' .. sstr(err)) end
  end
end
