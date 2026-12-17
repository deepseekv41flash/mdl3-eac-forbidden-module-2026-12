-- HD2 Native Bridge Load-Only Probe 1.0.0 (READ-ONLY)
--
-- Test C: the same plaintext boot-override entry proven harmless in run7, reduced to
-- logging and ONE standard Lua 5.1 package.loadlib call that resolves an export of the
-- official signed mdl_native_bridge.dll. The returned pointer is only kept and printed.
-- It is never invoked. No MDL3 overlay code runs; no MDL3 API/config/log is touched.
-- Log: %LOCALAPPDATA%\HD2BridgeLoadProbe.log

function init() end
function shutdown() end
function update(dt) end
function render() end
if stingray.Application.build() ~= "release" then require("debug") end
if rawget(_G, "jit") then jit.off() end

local VERSION = '1.0.0'
local sr = stingray
local PREFIX = 'NBLP'
local DONE = false
local TICKS = 0
local LOG = nil
local RET = nil
local LOADED = false
-- Test D: identical bytes, neutral alias basename, same directory; explicit symbol unchanged
local TARGET = 'C:\\ProgramData\\MDL3\\helper_x7q9.dll'
local SYMBOL = 'luaopen_mdlbridge_start'

local function logpath()
  local ok, base = pcall(os.getenv, 'LOCALAPPDATA')
  if ok and type(base) == 'string' and base ~= '' then
    return base .. string.char(92) .. 'HD2BridgeLoadProbe.log'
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

local function since_launch()
  local ok, v = pcall(sr.Application.time_since_launch)
  if ok then return sstr(v) end
  return 'unavailable(' .. sstr(v) .. ')'
end

local function report_target()
  local ok, f = pcall(io.open, TARGET, 'rb')
  if not ok or not f then
    L('TARGET_OPEN_FAIL pcall_ok=' .. sstr(ok) .. ' handle=' .. sstr(f))
    return
  end
  local sok, sz = pcall(f.seek, f, 'end')
  pcall(f.close, f)
  L('TARGET path=' .. TARGET .. ' size_ok=' .. sstr(sok) .. ' size=' .. sstr(sz))
end

local function resolve_export_only()
  L('LOAD_BEGIN t=' .. since_launch() .. ' package=' .. type(package) ..
    ' package.loadlib=' .. sstr(package and package.loadlib))
  if type(package) ~= 'table' or type(package.loadlib) ~= 'function' then
    L('LOAD_UNAVAILABLE')
    return
  end
  -- pcall receives every result of package.loadlib. Standard Lua 5.1 maps the module,
  -- resolves SYMBOL with GetProcAddress, and returns the C function address to the caller.
  -- The caller here deliberately does NOT call the returned value.
  local r = { pcall(package.loadlib, TARGET, SYMBOL) }
  for i = 1, 4 do
    L('LOAD_RET[' .. i .. '] type=' .. type(r[i]) .. ' value=' .. sstr(r[i]))
  end
  RET = r[2]
  if r[1] == true and RET ~= nil then
    LOADED = true
    L('LOAD_EXPORT_POINTER_OBTAINED type=' .. type(RET) .. ' value=' .. sstr(RET) .. ' invoked=false')
  else
    L('LOAD_NOT_OBTAINED pcall_ok=' .. sstr(r[1]) .. ' ret_type=' .. type(RET))
  end
  L('LOAD_END t=' .. since_launch() .. ' loaded=' .. sstr(LOADED) .. ' invoked=false')
end

local function run_once()
  DONE = true
  LOG = logpath()
  L('===== HD2 NativeBridge Load-Only Probe ' .. VERSION .. ' =====')
  if not LOG then return end
  pcall(function()
    L('STAGE 1 boot build=' .. sstr(sr.Application.build()) .. ' t=' .. since_launch())
  end)
  pcall(report_target)
  local ok, err = pcall(resolve_export_only)
  if not ok then L('FATAL resolve_export_only: ' .. sstr(err)) end
  pcall(function()
    L('STAGE 2 done t=' .. since_launch() .. ' loaded=' .. sstr(LOADED) ..
      ' pointer_held_type=' .. type(RET) .. ' invoked=false')
  end)
  L('===== END =====')
end

local game_update = update
function update(dt)
  TICKS = TICKS + 1
  if not DONE then
    local ok, err = pcall(run_once)
    if not ok then L('FATAL run_once: ' .. sstr(err)) end
    return
  end
  if TICKS == 1 or TICKS == 30 or TICKS == 120 or (TICKS >= 300 and TICKS % 300 == 0) then
    local ok, err = pcall(function()
      L('HEARTBEAT tick=' .. TICKS .. ' t=' .. since_launch() .. ' loaded=' .. sstr(LOADED) ..
        ' pointer_type=' .. type(RET) .. ' invoked=false')
    end)
    if not ok then L('FATAL heartbeat: ' .. sstr(err)) end
  end
end
