local Preview = {}
local Model = require("mapper_model")
local Chart = require("world_mapper")
local direction = Model.direction

local function roomID(value)
  local id = tonumber(value)
  if id and id > 0 and id % 1 == 0 then return id end
end

local singleCommand = require("world_walker").validCommand

local commandKey = Chart.commandKey

function Preview.avoid(hud)
  return hud.settings and hud.settings.display and hud.settings.display.avoid_falls==true
end
local function marked(map,id)
  local api=map and map.api
  if not api or not api.getRoomUserData then return false end
  if Chart.drops(api,id) then return true end
  local text=api.getRoomUserData(id,"dghud.chart.detail")
  return type(text)=="string" and text:find("Fall risk",1,true)~=nil
end
function Preview.risk(map,rooms,skipOrigin)
  for i,id in ipairs(rooms or {}) do if (not skipOrigin or i>1) and marked(map,id) then return id end end
end
local Travel=require("travel")
function Preview.nearest(h,kind)
  local goal=Travel.service(kind,h)
  local origin=roomID(h.automapper:currentRoom())
  if not goal or not origin or not h.map:isOwned(origin) then return end
  local opts=Travel.options(h)
  if kind=="shore" then opts={mode="shortest",danger=opts.danger} end
  return Travel.find(h.map,origin,goal,opts,Preview.avoid(h) and marked)
end

local function route(hud, origin, destination, alternate, from, blocked)
  local raw,err
  local opts=Travel.options(hud)
  if alternate then
    from,blocked=roomID(from),commandKey(blocked)
    if not from or not blocked or not hud.map:isOwned(from) then return nil,"invalid blocked exit" end
  end
  local custom=alternate or opts.low or (opts.mode and opts.mode~="standard") or next(opts.danger or {})
  if custom then
    raw,err=Travel.find(hud.map,origin,destination,opts,Preview.avoid(hud) and marked,from,blocked)
  else
    raw,err=hud.map:route(origin,destination)
  end
  if not raw then
    -- Only an explicit path miss from the adapter establishes a one-way trip.
    local missing = err == "no map route from " .. origin .. " to " .. destination or err == "no route"
    return nil, err or "route unavailable", missing
  end
  local shaped, shapeErr = hud:routeShape(origin, destination, raw)
  if not shaped then return nil, shapeErr or "invalid map route" end
  if not alternate and Preview.avoid(hud) and Preview.risk(hud.map,shaped.rooms,true) then
    shaped,err=Travel.find(hud.map,origin,destination,opts,marked)
    if not shaped then return nil,"No route avoiding marked falls" end
  end
  if not custom then shaped=Travel.preferSafer(hud.map,shaped,destination,opts,marked) end
  local steps = #shaped.commands
  if steps == 0 or #shaped.rooms ~= steps + 1 or roomID(shaped.rooms[1]) ~= origin
      or roomID(shaped.rooms[steps + 1]) ~= destination then return nil, "invalid map route" end

  local result = {origin=origin, destination=destination, rooms={origin}, commands={}, steps=steps, special=0, inferred=0}
  local api=hud.map.api or {}
  for i = 1, steps do
    local to, command = roomID(shaped.rooms[i + 1]), shaped.commands[i]
    if not to or to == result.rooms[i] or not singleCommand(command) then return nil, "invalid route step" end
    if not hud.map:isOwned(to) then return nil, "route leaves the active chart" end
    command = Chart.routeCommand(hud.map, result.rooms[i], to, command)
    if hud.walker and hud.walker.preferredCommand and next(hud.walker.aliases or {}) then
      command = hud.walker:preferredCommand(result.rooms[i], to, command, i) or command
    end
    if Model.swimDirection(command) then
      result.swims = (result.swims or 0) + 1
      result.firstSwim = result.firstSwim or command
    end
    local dir=direction(command)
    if not dir then
      result.special=result.special+1
      result.firstPassage=result.firstPassage or command
    elseif api.getExitWeights then
      -- The DGHUD importer weights unconfirmed directions at three.
      for key,weight in pairs(api.getExitWeights(result.rooms[i]) or {}) do
        if direction(key)==dir and weight==3 then result.inferred=result.inferred+1; break end
      end
    end
    result.rooms[i + 1], result.commands[i] = to, command
  end
  result.wetSteps,result.seconds,result.swimSeconds=Travel.estimate(api,result,nil,opts.pace)
  if result.firstSwim then
    local hint = "Swimming required (" .. result.firstSwim .. ")"
    result.firstPassage = result.firstPassage and (result.firstPassage .. " · " .. hint) or hint
  end
  return result
end

-- getPath publishes its result through globals. Give each lookup fresh tables
-- so both replacement and in-place writes are isolated, even on an exception.
local function lookup(...)
  local path, dirs, weights = _G.speedWalkPath, _G.speedWalkDir, _G.speedWalkWeight
  _G.speedWalkPath, _G.speedWalkDir, _G.speedWalkWeight = {}, {}, {}
  local ok, result, err, missing = pcall(route, ...)
  _G.speedWalkPath, _G.speedWalkDir, _G.speedWalkWeight = path, dirs, weights
  if not ok then return nil, tostring(result) end
  return result, err, missing
end

local function preview(hud, destination, ...)
  destination = roomID(destination)
  if not destination then return nil, "destination room must be a positive integer" end
  if not hud or not hud.automapper or not hud.map then return nil, "mapper unavailable" end
  -- ChartMapper:currentRoom can expire pending moves. Confine those writes
  -- to a temporary view of the mapper, leaving its live queue untouched.
  local reader = setmetatable({}, {__index=hud.automapper})
  local current = roomID(reader:currentRoom())
  if not current then return nil, "current room is unavailable" end
  if current == destination then return nil, "already at destination" end
  if not hud.map:isOwned(current) or not hud.map:isOwned(destination) then
    return nil, "route endpoints are not owned by DragonsGateHUD"
  end
  local result, err = lookup(hud, current, destination, ...)
  if not result then return nil, err end
  local reverse, _, missing = lookup(hud, destination, current)
  if reverse then result.returnable = true elseif missing then result.returnable = false end
  return result
end

local function safePreview(...)
  local ok, result, err = pcall(preview, ...)
  if not ok then return nil, tostring(result) end
  return result, err
end

-- For visible Insights rows only. Avoid the reverse lookup, isolate Mudlet's
-- path globals and use the same fall avoidance as the full route preview.
function Preview.distance(hud,origin,destination)
  if origin==destination then return 0 end
  if not hud.map:isOwned(origin) then return end
  local path=lookup(hud,origin,destination)
  return path and path.steps
end

function Preview.forward(hud, origin, destination)
  return lookup(hud,origin,destination)
end

function Preview.compute(hud, destination)
  return safePreview(hud, destination)
end

function Preview.alternate(hud, destination, from, blockedCommand)
  return safePreview(hud, destination, true, from, blockedCommand)
end

return Preview
