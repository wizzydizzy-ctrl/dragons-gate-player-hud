local Chart = {grid_spacing=3}

local MAX_ROOMS = 20000
local MAX_ZONES = 512
local MAX_LABELS = 5000
local MAX_EDGES = 150000
local MAX_COORDINATE = 1000000
local MAX_TEXT_BYTES = 1048576
local MAX_SAFE_INTEGER = 9007199254740991

local DIRECTIONS = {
  north = "n", northeast = "ne", east = "e", southeast = "se",
  south = "s", southwest = "sw", west = "w", northwest = "nw",
  up = "up", down = "down", ["in"] = "in", out = "out",
}

local function denseLength(array, limit)
  if type(array) ~= "table" then return nil end
  local count, last = 0, 0
  for key in pairs(array) do
    if type(key) ~= "number" or key < 1 or key > limit or key % 1 ~= 0 then return nil end
    count = count + 1
    last = math.max(last, key)
  end
  if count == last then return count end
end

local function isNull(value, sentinel)
  return (sentinel ~= nil and rawequal(value, sentinel))
    or (type(value) == "userdata" and tostring(value) == "null")
end

local function roomID(value)
  if type(value) == "string" and #value <= 9 and value:match("^[1-9][0-9]*$") then
    value = tonumber(value)
  end
  if type(value) == "number" and value > 0 and value < 1000000000 and value % 1 == 0 then
    return value
  end
end

local function coordinate(value, fractional)
  return type(value) == "number" and math.abs(value) <= MAX_COORDINATE
    and (fractional or value % 1 == 0)
end

local function horizontalCoordinate(value, fractional)
  return coordinate(value, fractional) and math.abs(value)*Chart.grid_spacing<=MAX_COORDINATE
end

local function plain(value, limit, allowEmpty)
  return type(value) == "string" and #value <= limit and (allowEmpty or value:find("[^ ]"))
    and not value:find("[%z\1-\31\127]")
end

local function gameArea(value, sentinel)
  if isNull(value, sentinel) then return "unknown" end
  if plain(value, 160) then return value end
  if type(value) == "number" and value >= 0 and value <= MAX_SAFE_INTEGER and value % 1 == 0 then
    return value == 0 and "0" or string.format("%.0f", value)
  end
  return "unknown"
end

local function convertRoom(source, key, sentinel)
  if type(source) ~= "table" then return nil, "room must be an object" end
  local id = roomID(source.id)
  if not id then return nil, "invalid canonical room ID" end
  if not horizontalCoordinate(source.x) or not horizontalCoordinate(source.y) or not coordinate(source.z) then
    return nil, "invalid room coordinates"
  end
  local name, environment = source.name, source.env
  if name == nil then name = "" end
  if environment == nil then environment = "" end
  if not plain(name, 512, true) or not plain(environment, 160, true) then
    return nil, "invalid room name or environment"
  end
  local flags, seen = {}, {}
  if source.flags ~= nil then
    local count = denseLength(source.flags, 64)
    if not count then return nil, "room flags must be a bounded dense array" end
    for index = 1, count do
      local flag = source.flags[index]
      if not plain(flag, 128) or flag:find(",", 1, true) then return nil, "invalid room flag" end
      flag = flag:match("^ *(.-) *$")
      if not seen[flag] then
        seen[flag] = true
        flags[#flags + 1] = flag
      end
    end
    table.sort(flags)
  end
  return {
    id = id, area = gameArea(source.area, sentinel), partition = key, name = name, environment = environment,
    x = source.x*Chart.grid_spacing, y = -source.y*Chart.grid_spacing, z = source.z,
    flags = flags, poi = {}, exits = {}, special_exits = {},
  }
end

local function convertLabel(source)
  if type(source) ~= "table" or not plain(source.id, 64)
    or not horizontalCoordinate(source.x, true) or not horizontalCoordinate(source.y, true) or not coordinate(source.z) then
    return nil
  end
  local labelText = source.text
  -- Chart labels use line feeds for native multiline text.
  if type(labelText) ~= "string" or #labelText > 256 or not plain((labelText:gsub("\n", " ")), 256) then
    return nil
  end
  local align = source.align
  if align ~= "left" and align ~= "right" then align = "center" end
  return {id = source.id, text = labelText, x = source.x*Chart.grid_spacing, y = -source.y*Chart.grid_spacing, z = source.z, align = align}
end

local function ordinaryExits(source, out, rooms, stats, sentinel, budget, metadata, origin, walked)
  if source == nil then return 0 end
  if type(source) ~= "table" or isNull(source, sentinel) then return nil end
  local count = 0
  for key, value in pairs(source) do
    count = count + 1
    if count > 64 or count > budget or type(key) ~= "string" then return nil end
    local direction, id = DIRECTIONS[key], roomID(value)
    if isNull(value, sentinel) and direction then
      stats.unexplored_exits = stats.unexplored_exits + 1
      metadata.stubs[#metadata.stubs + 1] = {room = origin, direction = direction}
    elseif not direction then
      stats.unknown_directions = stats.unknown_directions + 1
    elseif not id then
      stats.invalid_destinations = stats.invalid_destinations + 1
    elseif not rooms[id] then
      stats.dangling_exits = stats.dangling_exits + 1
    else
      out[#out + 1] = {direction = direction, to = id}
      if type(walked)=="table" and walked[key]~=true then
        metadata.inferred[#metadata.inferred + 1]={room=origin,direction=direction}
      end
    end
  end
  table.sort(out, function(a, b) return a.direction < b.direction end)
  stats.ordinary_exits = stats.ordinary_exits + #out
  return count
end

local function specialExits(source, out, rooms, stats, sentinel, budget)
  if source == nil then return 0 end
  if isNull(source, sentinel) then return nil end
  local count = denseLength(source, math.min(256, budget))
  if not count then return nil end
  local commands = {}
  for index = 1, count do
    local entry = source[index]
    local cmd = type(entry) == "table" and entry.cmd
    if type(cmd) == "string" and #cmd <= 160 then
      cmd = cmd:lower():match("^ *(.-) *$"):gsub(" +", " ")
    else
      cmd = ""
    end
    if cmd == "fall" then
      stats.fall_exits = stats.fall_exits + 1
    elseif cmd:match("^go [a-z0-9][a-z0-9' %-]*$") or require("mapper_model").flight(cmd) then
      local id = roomID(entry.to) or false
      local group = commands[cmd]
      if not group then
        group = {to = id, count = 0, guessed = true}
        commands[cmd] = group
      end
      group.count = group.count + 1
      group.guessed = group.guessed and entry.guess==true
      -- A conflicting destination still makes the command ambiguous if it is
      -- outside this chart. Check ambiguity before looking up imported rooms.
      group.ambiguous = group.ambiguous or group.to ~= id
    else
      stats.quarantined_special = stats.quarantined_special + 1
    end
  end
  for cmd, group in pairs(commands) do
    if group.ambiguous then
      stats.ambiguous_special = stats.ambiguous_special + group.count
    elseif group.guessed then
      stats.guessed_exits = stats.guessed_exits + group.count
    elseif not group.to then
      stats.invalid_destinations = stats.invalid_destinations + group.count
    elseif not rooms[group.to] then
      stats.dangling_exits = stats.dangling_exits + group.count
    else
      out[#out + 1] = {command = cmd, to = group.to}
      stats.duplicate_special = stats.duplicate_special + group.count - 1
    end
  end
  table.sort(out, function(a, b) return a.command < b.command end)
  stats.special_exits = stats.special_exits + #out
  return count
end

-- Returns map, metadata on success or nil, error on invalid structure.
-- Room area identifies the game area. Room partition matches metadata.zones[].key.
-- options.json_null supplies a decoder-specific sentinel when needed.
-- options.artifact_id can identify this local import in MapTransfer provenance.
function Chart.convert(data, options)
  options = options or {}
  if type(data) ~= "table" or data.format ~= "dghud-world"
    or data.version ~= 1 or data.game ~= "dragons-gate" then
    return nil, "expected Dragons Gate World Map data version 1"
  end
  local zoneCount = denseLength(data.zones, MAX_ZONES)
  if not zoneCount or zoneCount == 0 or isNull(data.zones, options.json_null) then
    return nil, "chart zones must be a non-empty bounded dense array"
  end
  local artifactID = options.artifact_id
  if artifactID == nil then artifactID = "local:dghud-world-v1" end
  if not plain(artifactID, 128) then return nil, "invalid local chart artifact ID" end
  local provenance = {
    artifact_id = artifactID, author = "Unknown", publisher = "local",
    slug = "dghud-world", scope = "all", selection = {scope = "all"}, verified = false,
  }
  local map = {format = "DragonsGateHUD-map", schema = 1, provenance = provenance, rooms = {}}
  local stats = {
    zones = zoneCount, rooms = 0, labels = 0, skipped_labels = 0,
    ordinary_exits = 0, special_exits = 0, unexplored_exits = 0, unknown_directions = 0,
    dangling_exits = 0, invalid_destinations = 0, quarantined_special = 0, guessed_exits = 0,
    ambiguous_special = 0, duplicate_special = 0, fall_exits = 0,
  }
  local metadata = {zones = {}, stats = stats, stubs = {}, inferred = {}, callouts = {}, falls = {}}
  local byID, sources, zoneIDs = {}, {}, {}
  local stringBytes, labelCount = #artifactID + #provenance.author, 0
  local sentinel = options.json_null

  for index = 1, zoneCount do
    local zone = data.zones[index]
    local prefix = "chart zone " .. index
    local id = type(zone) == "table" and zone.id
    if not plain(id, 48) or not id:match("^[A-Za-z0-9][A-Za-z0-9_-]*$") or zoneIDs[id] then
      return nil, prefix .. " has an invalid or duplicate ID"
    end
    zoneIDs[id] = true
    local key = "dghud:" .. id
    local title = zone.zone
    if not plain(title, 160) then title = "DGHUD zone" end
    title = title:match("^ *(.-) *$")
    local suffix = " [" .. key .. "]"
    local displayName = (#title + #suffix <= 100 and title or "DGHUD zone") .. suffix

    local count = denseLength(zone.rooms, MAX_ROOMS - #map.rooms)
    if not count or isNull(zone.rooms, sentinel) then
      return nil, prefix .. " rooms must be a bounded dense array within the chart room limit"
    end
    local zoneMeta = {id = id, key = key, name = title, display_name = displayName, room_count = count, labels = {}}
    metadata.zones[#metadata.zones + 1] = zoneMeta
    local occupied = {}
    for roomIndex = 1, count do
      local source = zone.rooms[roomIndex]
      local room, err = convertRoom(source, key, sentinel)
      local roomPrefix = prefix .. " room " .. roomIndex
      if not room then return nil, roomPrefix .. " is invalid: " .. err end
      if byID[room.id] then return nil, roomPrefix .. " has a duplicate canonical room ID" end
      local position = string.format("%d,%d,%d", room.x, room.y, room.z)
      if occupied[position] then return nil, roomPrefix .. " collides with another room in its zone" end
      occupied[position] = true
      stringBytes = stringBytes + #room.area + #room.partition + #room.name + #room.environment
      for _, flag in ipairs(room.flags) do stringBytes = stringBytes + #flag end
      if stringBytes > MAX_TEXT_BYTES then return nil, "chart map text exceeds the import safety limit" end
      byID[room.id], sources[room.id] = room, source
      map.rooms[#map.rooms + 1] = room
    end

    if zone.labels ~= nil and not isNull(zone.labels, sentinel) then
      local count = denseLength(zone.labels, MAX_LABELS - labelCount)
      if not count then return nil, prefix .. " labels must be a bounded dense array" end
      labelCount = labelCount + count
      local labels = {}
      for labelIndex = 1, count do
        local label = convertLabel(zone.labels[labelIndex])
        if label then
          local id = label.id
          if labels[id] == nil then labels[id] = label else labels[id] = false end
        end
      end
      for _, label in pairs(labels) do
        if label then zoneMeta.labels[#zoneMeta.labels + 1] = label end
      end
      table.sort(zoneMeta.labels, function(a, b) return a.id < b.id end)
      stats.labels = stats.labels + #zoneMeta.labels
      stats.skipped_labels = stats.skipped_labels + count - #zoneMeta.labels
    end
  end
  stats.rooms = #map.rooms
  if stats.rooms == 0 then return nil, "chart contains no rooms" end
  table.sort(map.rooms, function(a, b) return a.id < b.id end)
  table.sort(metadata.zones, function(a, b) return a.key < b.key end)

  local budget = MAX_EDGES
  for _, room in ipairs(map.rooms) do
    local source = sources[room.id]
    -- A drop is an annotation, never an exit or a command. Old raw "fall"
    -- commands still take the quarantine path above.
    if source.falls~=nil then
      local count=denseLength(source.falls,math.min(16,budget))
      if not count or count==0 then return nil,"invalid fall list" end
      local seen,list={},{}
      for _,value in ipairs(source.falls) do
        local to=roomID(value)
        if not to or to==room.id or not byID[to] or seen[to] then return nil,"invalid fall destination" end
        seen[to]=true
        list[#list+1]=to
      end
      table.sort(list)
      metadata.falls[room.id]=list
      budget=budget-count
    end
    local count = ordinaryExits(source.exits, room.exits, byID, stats, sentinel, budget, metadata, room.id, source.walked)
    if not count then return nil, "chart room " .. room.id .. " has an invalid or oversized exit object" end
    budget = budget - count
    count = specialExits(source.special, room.special_exits, byID, stats, sentinel, budget)
    if not count then return nil, "chart room " .. room.id .. " special exits must be a bounded dense array" end
    budget = budget - count
    for _, edge in ipairs(room.special_exits) do stringBytes = stringBytes + #edge.command end
    if stringBytes > MAX_TEXT_BYTES then return nil, "chart map text exceeds the import safety limit" end
    if denseLength(source.callouts,32) then
      local values={}
      for _,value in ipairs(source.callouts) do
        if plain(value,80) then values[#values+1]=value end
      end
      if #values>0 then metadata.callouts[room.id]=values end
    end
  end
  -- Keep local hints separate from the shareable map and from route commands.
  metadata.places = require("world_places").collect(map.rooms, sources, metadata.callouts)
  return map, metadata
end

function Chart.describeFalls(detail,falls)
  if not falls or #falls==0 then return detail end
  local summary="Fall risk → #"..table.concat(falls,", #")
  if type(detail)~="string" or detail=="" then return summary end
  if detail:find("Fall risk",1,true) then return (detail:gsub("Fall risk",summary,1)) end
  return summary.." · "..detail
end

return Chart
