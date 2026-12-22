local ChartMapper = {}
ChartMapper.__index = ChartMapper

local travelVerbs = {go=true, enter=true, leave=true, climb=true, crawl=true, cross=true, board=true, disembark=true}
local standaloneVerbs = {leave=true, disembark=true}
local categories = {gate=true, portal=true, door=true, arch=true, path=true}
-- Arrival triggers can expand "who" to "who all" while a move awaits Room.Info.
local readOnly = {
  [""]=true, look=true, l=true, inventory=true, inv=true, i=true, stat=true,
  info=true, skill=true, time=true, who=true, ["who all"]=true, delay=true,
}
local sessionExit = {quit=true, logout=true, logoff=true}

local failureLines = {
  ["you cannot move in that direction"]=true, ["you cannot go that way"]=true,
  ["you cannot go in that direction"]=true, ["you cannot move that way"]=true,
  ["i don't see what you are referring to"]=true,
  ["the way is blocked"]=true, ["your way is blocked"]=true, ["that way is blocked"]=true,
  ["you are blocked from leaving"]=true, ["something blocks your way"]=true,
}
local barrierStates = {
  closed=true, locked=true, shut=true, barred=true, blocked=true,
  ["closed and locked"]=true, ["locked shut"]=true,
}

local function barrier(name)
  if not name then return false end
  if name == "it" or name == "door" or name == "gate" then return true end
  if name:find("[^%w '%-]") then return false end
  local article, noun = name:match("^(%a+) "), name:match(" (%a+)$")
  return (article == "the" or article == "that" or article == "this" or article == "a" or article == "an")
    and (noun == "door" or noun == "gate")
end

local function blockedBarrier(value)
  local name, state = value:match("^(.+) is (.+)$")
  if not name then name, state = value:match("^(.+) appears to be (.+)$") end
  if not name then name, state = value:match("^(.+) seems to be (.+)$") end
  if barrierStates[state] and barrier(name) then return true end
  local action, target = value:gsub("^you need to ", "you must "):match("^you must (%a+) (.+) first$")
  if (action == "open" or action == "unlock") and barrier(target) then return true end
  return barrier(value:match("^you cannot go through (.+)$"))
    or barrier(value:match("^you cannot pass through (.+)$"))
    or barrier(value:match("^you need a key to open (.+)$"))
    or barrier(value:match("^(.+) blocks your way$"))
end

-- The mapper and walker see the same raw line. Only the exact turn-limit
-- rejection can authorize a retry, and only after the mapper retires it.
function ChartMapper.movementFailure(line)
  if type(line) ~= "string" then return nil end
  local message = line:gsub("\27%[[0-?]*[ -/]*[@-~]", ""):match("^%s*(.-)%s*$")
  message = message:gsub("^%[%d+%]%s+%d+/%d+%s+[Hh][Pp],%s+%d+/%d+%s+[Ff][Tt][Gg]%s*>%s*", ""):gsub("^>%s*", "")
  if message:find("%c") then return nil end
  local value = message:lower()
  if value:match("^you cannot move more than %d+ uds per turn!$") then return message, "movement_limit" end
  value = value:gsub("[.!]$", ""):gsub("^you can't ", "you cannot "):gsub("^it's ", "it is ")
  if value:find(" says ", 1, true) or value:find(" reads ", 1, true) then return nil end
  local missing = value:match("^there is no (.+) here$")
  if missing then
    -- Keep discarding ambiguous mapper intents for unknown objects, without
    -- treating unrelated absences (e.g. "no one here") as a walk failure.
    if categories[missing] or barrier("the " .. missing) then return message, "blocked" end
    return message, "missing_object"
  end
  if failureLines[value] or value:match("^the .+ blocks you from leaving$")
    or value:match("^you cannot move more than %d+ uds per turn$") or blockedBarrier(value) then
    return message, "blocked"
  end
end

local function bounded(value, default, maximum)
  local n = tonumber(value)
  if n and n > 0 and n <= maximum then return n end
  return default
end

local function normalizeCommand(command)
  -- Accept a single command made of ASCII words and spaces. In particular,
  -- never trim or collapse a line break, tab, or command chain into a move.
  if type(command) ~= "string" or #command > 160 or command:find("[^A-Za-z0-9' %-]") then return nil end
  return (command:match("^ *(.-) *$"):lower():gsub(" +", " "))
end

local function isReadOnly(command)
  return command ~= nil and (readOnly[command] == true or command:find("^info ") ~= nil)
end

function ChartMapper.isReadOnlyCommand(command)
  return isReadOnly(normalizeCommand(command))
end

local function travelCategory(command)
  local verb, args = command:match("^(%S+) ?(.*)$")
  if not travelVerbs[verb] or (args == "" and not standaloneVerbs[verb]) then return nil end
  for word in args:gmatch("[^ ]+") do
    if categories[word] then return word end
  end
  return "other"
end

function ChartMapper.isMovementCommand(command)
  local value=normalizeCommand(command)
  return value~=nil and (require("mapper_model").direction(value)~=nil or travelCategory(value)~=nil)
end

function ChartMapper.new(model, map, onStatus, transitionSubmaps, options)
  options = options or {}
  return setmetatable({
    model = model,
    map = map,
    onStatus = onStatus or function() end,
    transition_submaps = transitionSubmaps or {},
    clock = options.clock or os.time,
    move_timeout = bounded(options.move_timeout, 12, 60),
    special_timeout = bounded(options.special_timeout, 12, 60),
    max_pending = math.max(1, math.floor(bounded(options.max_pending, 8, 32))),
    queue = {},
  }, ChartMapper)
end

local function clearMoves(self)
  self.pending = nil
  self.queue = {}
end

local function clearLocation(self)
  self.current_id = nil
  self.current_exits = nil
  self.arrival_direction = nil
end

local function isExpired(intent, now)
  return now >= intent.deadline or now < intent.sent_at
end

local function abandonMoves(self, now)
  -- A younger send may still be on the wire when the sequence loses alignment.
  for _, intent in ipairs(self.queue) do
    if not isExpired(intent, now) then
      self.ignore_sends_until = math.max(self.ignore_sends_until or now, intent.deadline)
    end
  end
  clearMoves(self)
end

-- Main can poll this before reading pending for a cleanup safety snapshot.
function ChartMapper:expirePending(now)
  now = now or self.clock()
  if self.pending and isExpired(self.pending, now) then abandonMoves(self, now) end
  return self.pending
end

function ChartMapper:onOutgoing(command)
  local now = self.clock()
  self:expirePending(now)
  local value = normalizeCommand(command)
  if sessionExit[value] then self:onDisconnect(); return nil end
  if isReadOnly(value) then return nil end

  local direction = value and self.model.direction(value)
  local category = value and not direction and travelCategory(value)
  if not self.current_id or (not direction and not category) then
    if self.pending then
      self.ignore_sends_until = math.max(self.ignore_sends_until or now, self.pending.deadline)
    end
    abandonMoves(self, now)
    return nil
  end

  local timeout = direction and self.move_timeout or self.special_timeout
  if self.ignore_sends_until and now < self.ignore_sends_until then
    self.ignore_sends_until = math.max(self.ignore_sends_until, now + timeout)
    return nil
  end
  self.ignore_sends_until = nil
  if self.pending and 1 + #self.queue >= self.max_pending then
    -- A discarded send would make later acknowledgements ambiguous. Let the
    -- burst drain before matching new sends, even if more commands arrive.
    self.ignore_sends_until = now + math.max(self.move_timeout, self.special_timeout)
    clearMoves(self)
    return nil
  end

  local intent = {
    kind = direction and "direction" or "special",
    direction = direction,
    category = category or nil,
    command = value,
    sent_at = now,
    deadline = now + timeout,
  }
  if self.pending then
    self.queue[#self.queue + 1] = intent
  else
    intent.from = self.current_id
    self.pending = intent
  end
  return direction or true
end

local function placedAndOwned(record)
  return record and record.exists and record.owned and not record.placement_needed
end

local function gridSpacing(partition)
  return partition:match("^dghud:") and require("world_import").grid_spacing or 1
end

local function destination(self, origin, direction, spacing)
  local target=self.model.destination(origin,direction)
  target.x=origin.x+(target.x-origin.x)*spacing
  target.y=origin.y+(target.y-origin.y)*spacing
  return target
end

local function freeCoordinates(self, room, partition, source, desired, special)
  local spacing=gridSpacing(partition)
  local blocked = {}
  local function key(x, y, z) return x .. ":" .. y .. ":" .. z end
  if special then
    for _, direction in ipairs(self.current_exits) do
      local p = destination(self, desired, direction, spacing)
      blocked[key(p.x, p.y, p.z)] = true
    end
  end

  local checks, lookupError = 0, nil
  local function occupied(x, y, z)
    if (x-desired.x)%spacing~=0 or (y-desired.y)%spacing~=0 then return true end
    checks = checks + 1
    if checks > 256 then lookupError = "no free coordinates near room " .. room.id; return false end
    if blocked[key(x, y, z)] then return true end
    local rooms, err = self.map:roomsAt(partition, x, y, z, source)
    if type(rooms) ~= "table" then lookupError = err or "room occupancy lookup failed"; return false end
    for _, id in pairs(rooms) do
      if tonumber(id) ~= room.id then return true end
    end
    return false
  end

  if special then
    for _, direction in ipairs(self.model.specialPlacementDirections(self.current_exits, self.arrival_direction)) do
      local p = destination(self, desired, direction, spacing)
      if not occupied(p.x, p.y, p.z) then
        if lookupError then return nil, lookupError end
        return p
      end
    end
  end
  local coordinates = self.model.nearestFree(desired, occupied)
  if lookupError then return nil, lookupError end
  return coordinates
end

local function placeRoom(self, room, record, origin, intent)
  if record.exists and not record.placement_needed then
    return self.map:ensureRoom(room, record.coordinates, record.partition)
  end
  if record.exists and not intent then return nil, "incomplete room placement requires a confirmed move" end

  local partition, source, err
  local desired = {x=0, y=0, z=0}
  local besideOrigin = false
  if intent and self.transition_submaps[intent.category] == true then
    partition = "special:" .. room.id
  elseif origin and (intent or origin.game_area == room.area_key) then
    source = self.current_id
    partition, err = self.map:effectivePartition(source)
    if not partition then return nil, err or "source partition is unavailable" end
    if intent then
      if not origin.coordinates then return nil, "source room coordinates are unavailable" end
      besideOrigin = intent.kind == "special"
      desired = besideOrigin and origin.coordinates or destination(self,origin.coordinates,intent.direction,gridSpacing(partition))
    end
  else
    partition = origin and ("isolated:" .. room.id) or room.area_key
  end

  -- A provisional record may already have a partition from interrupted creation.
  partition = record.partition or partition
  local coordinates, coordinatesErr = freeCoordinates(self, room, partition, source, desired, besideOrigin)
  if not coordinates then return nil, coordinatesErr end
  return self.map:ensureRoom(room, coordinates, partition, source)
end

local function observeExits(self, room, intent)
  local seen = {}
  for _, direction in ipairs(room.exits) do
    if not seen[direction] then
      local ok, err = self.map:ensureStub(room.id, direction)
      if not ok then return nil, err or "exit stub could not be recorded" end
      seen[direction] = true
    end
  end
  if not intent then return true end
  if intent.kind == "special" then return self.map:connectSpecial(intent.from, room.id, intent.command) end
  -- The opposite stub says nothing about its destination. Learn that edge
  -- only when its own traversal is observed.
  return self.map:connect(intent.from, room.id, intent.direction, false)
end

local function fail(self, message, keepLocation)
  clearMoves(self)
  if not keepLocation then clearLocation(self) end
  message = tostring(message or "mapper operation failed")
  local kind = message:find("not owned", 1, true) and "ownership_conflict" or "invalid_room"
  pcall(self.onStatus, kind, message)
  return nil, message
end

function ChartMapper:onRoom(rawGMCPInfo)
  if self.closed then return nil, "mapper is shut down" end
  local now = self.clock()
  self:expirePending(now)
  local room, normalizeErr = self.model.normalizeRoom(rawGMCPInfo)
  if not room then return fail(self, normalizeErr) end

  local previous = self.current_id
  local moved = previous ~= room.id
  local intent, queue
  if moved then
    if self.pending and self.pending.from == previous then intent, queue = self.pending, self.queue end
    clearMoves(self)
  end

  local record, recordErr = self.map:roomRecord(room.id)
  if not record then return fail(self, recordErr) end
  if record.exists and not record.owned then
    return fail(self, "room " .. room.id .. " is not owned by DragonsGateHUD")
  end

  local origin
  if previous and moved and (intent or not record.exists) then
    origin, recordErr = self.map:roomRecord(previous)
    if not origin then return fail(self, recordErr) end
    if not placedAndOwned(origin) then origin, intent = nil, nil end
  end

  local ok, err = placeRoom(self, room, record, origin, intent)
  if not ok then return fail(self, err) end
  local observed, observeErr = observeExits(self, room, intent)
  local centered, centerErr = self.map:setCurrent(room.id)
  if not centered then return fail(self, centerErr) end

  self.current_id = room.id
  self.current_exits = room.exits
  if moved then self.arrival_direction = observed and intent and intent.direction or nil end
  if not observed then return fail(self, observeErr, true) end

  if intent and queue[1] then
    self.queue = queue
    self.pending = table.remove(queue, 1)
    self.pending.from = room.id
    self:expirePending(now)
  end

  if previous and moved and not intent then
    pcall(self.onStatus, "teleport", "room changed without a tracked move to " .. room.id)
  else
    pcall(self.onStatus, "mapped", "room " .. room.id)
  end
  return true
end

function ChartMapper:onWrongDirection()
  -- A failure can be reported by text, GMCP, or both. Drop the in-flight
  -- sequence rather than shifting it twice or attributing the wrong send.
  abandonMoves(self, self.clock())
  return true
end

function ChartMapper:onLine(line)
  if not self:expirePending() then return nil end
  local _, kind = ChartMapper.movementFailure(line)
  if kind == "movement_limit" then
    local rejected = self.pending.from == self.current_id and #self.queue == 0
    self:onWrongDirection()
    if rejected then return "movement_limit" end
    return nil
  end
  if kind then return self:onWrongDirection() end
  return nil
end

function ChartMapper:onDisconnect()
  clearMoves(self)
  clearLocation(self)
  self.ignore_sends_until = nil
  return true
end

function ChartMapper:currentRoom()
  self:expirePending()
  return self.current_id
end

function ChartMapper:shutdown()
  self.closed = true
  return self:onDisconnect()
end

return ChartMapper
