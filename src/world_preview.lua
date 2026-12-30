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
-- Breadth-first search over persisted exits. Keep one predecessor per room,
-- never change exit weights or locks, and exclude only the specified move.
local function detour(map, origin, destination, from, blocked, avoid)
  if from or blocked or not avoid then
    from, blocked = roomID(from), commandKey(blocked)
    if not from or not blocked or not map:isOwned(from) then return nil, "invalid blocked exit" end
  end
  local api = map.api
  if not api or not api.getRoomExits or not api.getSpecialExits or not map.validateRouteStep then
    return nil, "alternate route search is unavailable"
  end

  local queue, head, parent, moves = {origin}, 1, {[origin]=origin}, {}
  while head <= #queue and not parent[destination] do
    local id = queue[head]
    head = head + 1
    local function visit(command, target)
      local to, key = roomID(target), commandKey(command)
      if not to or parent[to] or not key or (id == from and key == blocked) then return end
      if avoid and marked(map,to) then return end
      if map:isOwned(to) and Chart.validateStep(map, id, to, command) == true then
        parent[to], moves[to] = id, command
        queue[#queue + 1] = to
      end
    end
    local exits, err = api.getRoomExits(id)
    if not exits then return nil, err or "room exits unavailable" end
    for command, to in pairs(exits) do visit(command, to) end
    local special, specialErr = api.getSpecialExits(id, true)
    if not special then return nil, specialErr or "special exits unavailable" end
    for to, commands in pairs(special) do
      for command, locked in pairs(commands) do
        if locked == "0" or locked == 0 or locked == false then visit(command, to) end
      end
    end
  end
  if not parent[destination] then return nil, "no alternate route" end
  local back, id = {}, destination
  while id ~= origin do
    back[#back + 1] = id
    id = parent[id]
  end
  local rooms, commands = {origin}, {}
  for i = #back, 1, -1 do
    rooms[#rooms + 1], commands[#commands + 1] = back[i], moves[back[i]]
  end
  return {rooms=rooms, commands=commands}
end

local function route(hud, origin, destination, alternate, from, blocked)
  local raw, err
  if alternate then
    raw, err = detour(hud.map, origin, destination, from, blocked, Preview.avoid(hud))
  else
    raw, err = hud.map:route(origin, destination)
  end
  if not raw then
    -- Only an explicit path miss from the adapter establishes a one-way trip.
    local missing = err == "no map route from " .. origin .. " to " .. destination or err == "no route"
    return nil, err or "route unavailable", missing
  end
  local shaped, shapeErr = hud:routeShape(origin, destination, raw)
  if not shaped then return nil, shapeErr or "invalid map route" end
  if not alternate and Preview.avoid(hud) and Preview.risk(hud.map,shaped.rooms,true) then
    shaped,err=detour(hud.map,origin,destination,nil,nil,true)
    if not shaped then return nil,"No route avoiding marked falls" end
  end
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

function Preview.compute(hud, destination)
  return safePreview(hud, destination)
end

function Preview.alternate(hud, destination, from, blockedCommand)
  return safePreview(hud, destination, true, from, blockedCommand)
end

return Preview
