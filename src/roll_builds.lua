-- Named qualification rules only. The current roller owns all other settings.
local Builds = {}
local Storage = require("character_storage")
local stats = {"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","PRE","PER","LUK"}
local numbers = {"target_total","hard_stop","max_rolls","minimum_greats","minimum_good_plus","minimum_fit"}
local limits = {99,99,999999999,11,11,9}
local switches = {"use_min_stats","require_min_stats_to_stop"}
local modes = {manual=true,game_auto=true,minimums=true}
local MAX_BUILDS, MAX_BYTES = 64, 8192
local unsafe = "Build storage is unavailable or unsafe. Check the profile data directory."
local failed = "Could not save builds. Check the profile data directory before retrying."
local usage = "Use rr build list, rr build save|load|remove <label>, or rr build Race / Class."

local function validLabel(label)
  return #label <= 40 and label:match("^[A-Za-z0-9][A-Za-z0-9 _'%-]*$")
    and not label:find("  ",1,true) and label:sub(-1) ~= " "
end

-- Zero represents an explicit off setting, including when the live draft
-- currently has a value. The eleven minima are in creator display order.
local function number(value, max)
  if value == nil or value == false then return "0" end
  if type(value) == "number" and value >= 1 and value <= max and value%1 == 0 then
    return string.format("%d",value)
  end
end

local function row(label,cfg)
  if type(cfg) ~= "table" or not modes[cfg.arrange_mode] or type(cfg.min_stats) ~= "table" then return end
  local fields = {label,cfg.arrange_mode}
  for i,key in ipairs(numbers) do
    local value = number(cfg[key],limits[i])
    if not value then return end
    fields[#fields+1] = value
  end
  if not (cfg.target_total or cfg.hard_stop or cfg.max_rolls) then return end
  for _,key in ipairs(switches) do
    if type(cfg[key]) ~= "boolean" then return end
    fields[#fields+1] = cfg[key] and "1" or "0"
  end
  local minima = {}
  for i,code in ipairs(stats) do
    minima[i] = number(cfg.min_stats[code],9)
    if not minima[i] then return end
  end
  local digits = table.concat(minima)
  if cfg.use_min_stats and not digits:find("[1-9]") then return end
  fields[#fields+1] = digits
  return table.concat(fields,"\t")
end

local function parse(line)
  local fields = {}
  for field in (line.."\t"):gmatch("([^\t]*)\t") do fields[#fields+1] = field end
  if #fields ~= 11 or not validLabel(fields[1]) or #fields[11] ~= #stats then return end
  local cfg = {arrange_mode=fields[2],min_stats={}}
  for i,key in ipairs(numbers) do
    if fields[i+2] ~= "0" then cfg[key] = tonumber(fields[i+2]) end
  end
  for i,key in ipairs(switches) do cfg[key] = fields[i+8] == "1" end
  for i,code in ipairs(stats) do
    local digit = fields[11]:sub(i,i)
    if digit ~= "0" then cfg.min_stats[code] = tonumber(digit) end
  end
  -- Reject extra fields, noncanonical numbers and invalid combinations.
  if row(fields[1],cfg) == line then return {label=fields[1],config=cfg} end
end

local function decode(bytes)
  if bytes == false then return {} end
  local count,pos = bytes:match("^DGHUD%-Builds%-1\t(%d%d?)\n()")
  if not pos or bytes:sub(-1) ~= "\n" then return end
  local builds,n = {},0
  for line in bytes:sub(pos):gmatch("([^\n]*)\n") do
    if #line > 110 or n >= MAX_BUILDS then return end
    local build = parse(line)
    if not build or builds[build.label:lower()] then return end
    builds[build.label:lower()] = build
    n = n+1
  end
  if tostring(n) == count then return builds end
end

local function sorted(builds)
  local keys = {}
  for key in pairs(builds) do keys[#keys+1] = key end
  table.sort(keys)
  return keys
end

local function encode(builds)
  local keys = sorted(builds)
  if #keys > MAX_BUILDS then return end
  local lines = {"DGHUD-Builds-1\t"..#keys}
  for _,key in ipairs(keys) do
    local b = builds[key]
    lines[#lines+1] = row(b.label,b.config)
  end
  return table.concat(lines,"\n").."\n"
end

local function call(fn,...)
  local ok,value,err,code = pcall(fn,...)
  if ok then return value,err,code end
end

-- Reuse the profile path normalization and native bindings only. Character
-- history, its opt-out flag and the roller's own settings are never accessed.
local function profile(hud)
  local getter = hud.adapter and hud.adapter.dataBase
  local base = getter and call(getter)
  if getter and type(base) ~= "string" then return end
  local home = not getMudletHomeDir and base and base:match("^(.+)/DGHUDData$")
  local s = Storage.new({home=home})
  if not s.base or (base and base:gsub("\\","/") ~= s.base) then return end
  return s
end

local function mode(fs,path)
  local kind,err,code = call(fs.symlinkattributes,path,"mode")
  if kind then return kind end
  if code == 2 or code == "ENOENT" then return "missing" end
  if code == nil and type(err) == "string" and (err:lower():match("no such file or directory%.?$")
    or err:lower():match("cannot find the file specified%.?$")) then return "missing" end
end

local function directory(s,create)
  if s.getter and Storage.new().base ~= s.base then return end
  for _,path in ipairs(s.parents) do
    if mode(s.fs,path) ~= "directory" then return end
  end
  local kind = mode(s.fs,s.base)
  if kind == "missing" then
    if not create then return false end
    if not call(s.fs.mkdir,s.base) then return end
    kind = mode(s.fs,s.base)
  end
  if kind == "directory" then return true end
end

-- false means proven absent. nil means unsafe or unreadable.
local function read(fs,path)
  local kind = mode(fs,path)
  if kind == "missing" then return false end
  if kind ~= "file" or call(fs.symlinkattributes,path,"nlink") ~= 1 then return end
  local size = call(fs.symlinkattributes,path,"size")
  if type(size) ~= "number" or size < 1 or size > MAX_BYTES or size%1 ~= 0 then return end
  local f = call(fs.open,path,"rb")
  if not f then return end
  local data,err = call(f.read,f,size+1)
  local closed = call(f.close,f)
  if closed and not err and type(data) == "string" and #data == size then return data end
end

local function current(s,path,create)
  local ready = directory(s,create)
  if not ready then return ready end
  if mode(s.fs,path..".tmp") ~= "missing" or mode(s.fs,path..".bak") ~= "missing" then return end
  return read(s.fs,path)
end

local function replace(s,path,old,bytes)
  if current(s,path,true) ~= old then return false end
  local fs,tmp,bak = s.fs,path..".tmp",path..".bak"
  local f = call(fs.open,tmp,"wb")
  if not f then return false end
  local ok = call(f.write,f,bytes) and call(f.flush,f)
  local closed = call(f.close,f)
  local function discard()
    if directory(s,false) and mode(fs,tmp) == "file" and call(fs.symlinkattributes,tmp,"nlink") == 1 then
      call(fs.remove,tmp)
    end
    return false
  end
  if not ok or not closed or not directory(s,false) or read(fs,tmp) ~= bytes
    or read(fs,path) ~= old or mode(fs,bak) ~= "missing" then return discard() end
  -- Keep a verified original until installation succeeds, including on Windows.
  if old and not call(fs.rename,path,bak) then return discard() end
  if not call(fs.rename,tmp,path) then
    if old and directory(s,false) and mode(fs,path) == "missing" and read(fs,bak) == old then
      call(fs.rename,bak,path)
    end
    return discard()
  end
  if not directory(s,false) or read(fs,path) ~= bytes then return false end
  return not old or (read(fs,bak) == old and call(fs.remove,bak))
end

local function copy(t)
  if type(t) ~= "table" then return t end
  local out = {}
  for key,value in pairs(t) do out[key] = copy(value) end
  return out
end

local function draft(cfg,build)
  local out = copy(cfg)
  for _,key in ipairs(numbers) do out[key] = build[key] end
  for _,key in ipairs(switches) do out[key] = build[key] end
  out.arrange_mode = build.arrange_mode
  out.min_stats = out.min_stats or {}
  for _,code in ipairs(stats) do out.min_stats[code] = build.min_stats[code] end
  out.min_stats.VOI, out.min_stats.APP = out.min_stats.PRE, out.min_stats.LUK
  return out
end

-- Main routes every build action here. Keep the existing local race/class
-- selector separate from presets and never delegate other roller commands.
function Builds.command(hud,action)
  if type(action) ~= "string" or (action:match("^ *(%S+)") or ""):lower() ~= "build" then return nil end
  local roller = hud.roller
  local function reject(message) roller:echo(message); return false,message end
  if #action > 128 or action:find("[%z\1-\31\127]") then return reject(usage) end
  local verb,rest = action:match("^ *%S+ +(%S+) *(.*)$")
  if not verb then return reject(usage) end
  verb = verb:lower()
  if verb ~= "list" and verb ~= "save" and verb ~= "load" and verb ~= "remove" then
    if roller.command and action:match("^ *%S+ +[A-Za-z '%-]+/[A-Za-z '%-]+$") then
      return roller:command(action)
    end
    return reject(usage)
  end
  local label = rest:gsub(" +$",""):gsub(" +"," ")
  if verb == "list" then
    if label ~= "" then return reject(usage) end
  elseif not validLabel(label) then
    return reject("Use a 1-40 character label starting with a letter or digit. Spaces, hyphens, underscores and apostrophes are allowed.")
  end
  if verb == "load" and roller.state and roller.state.active then return reject("Stop rolling before loading a build.") end
  if verb == "save" and not row(label,roller.cfg) then return reject("Check your saved roller thresholds and stat minimums.") end
  local s = profile(hud)
  if not s then return reject(unsafe) end
  local path = s.base.."/roll-builds.tsv"
  local bytes = current(s,path,false)
  if bytes == nil then return reject(unsafe) end
  local builds = decode(bytes)
  if not builds then return reject("Invalid build data. The existing file was preserved.") end
  local key = label:lower()
  local found = builds[key]
  if verb == "list" then
    local names = {}
    for _,id in ipairs(sorted(builds)) do names[#names+1] = builds[id].label end
    roller:echo(#names == 0 and "No saved builds." or "Saved builds — "..table.concat(names,", "))
    return true
  end
  if verb ~= "save" and not found then return reject("No saved build named "..label..". Try rr build list.") end
  if verb == "load" then
    if not hud.view or not call(hud.view.showRollerSettings,hud.view,draft(roller.cfg,found.config)) then
      return reject("Could not open Roller Settings.")
    end
    roller:echo("Opened "..found.label.." as an unsaved draft. Review it and select SAVE to apply.")
    return true
  end
  if verb == "save" then builds[key] = {label=label,config=roller.cfg} else builds[key] = nil end
  local updated = encode(builds)
  if not updated then return reject("You can save up to "..MAX_BUILDS.." builds. Remove one first.") end
  if updated ~= bytes and not replace(s,path,bytes,updated) then return reject(failed) end
  roller:echo((verb == "remove" and "Removed" or found and "Updated" or "Saved").." build "..label..".")
  return true
end

-- Fresh read-only snapshot for side-by-side comparisons.
function Builds.list(hud)
  local s=profile(hud)
  if not s then return nil,unsafe end
  local bytes=current(s,s.base.."/roll-builds.tsv",false)
  if bytes==nil then return nil,unsafe end
  local builds=decode(bytes)
  if not builds then return nil,"Invalid build data." end
  local out={}
  for _,key in ipairs(sorted(builds)) do out[#out+1]=builds[key] end
  return out
end

return Builds
