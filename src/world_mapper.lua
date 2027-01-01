local ChartMapper = {}
ChartMapper.__index = ChartMapper
local Model = require("mapper_model")
local Places = require("world_places")

local travelVerbs = {go=true, enter=true, leave=true, climb=true, crawl=true, cross=true, board=true, disembark=true, jump=true, squeeze=true, swim=true}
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
  ["the portal denies you entrance"]=true,
  ["you are flying too high to move there"]=true,
  ["you are too exhausted to move"]=true, ["you're too exhausted to move"]=true,
  ["you are too tired to move"]=true, ["you're too tired to move"]=true,
  ["the way is blocked"]=true, ["your way is blocked"]=true, ["that way is blocked"]=true,
  ["you are blocked from leaving"]=true, ["something blocks your way"]=true,
}
local requirements = {
  ["as you attempt to move, you slip and lose your balance"]="stand",
  ["you must stand up first"]="stand", ["you need to stand up first"]="stand",
  ["you must be standing first"]="stand",
  ["you cannot swim in that direction"]="swim", ["you cannot swim that way"]="swim",
  ["the water here is too shallow to swim in"]="swim",
  ["trying to swim without water is pretty silly don't you think"]="swim",
  ["how do you think you can swim while you are flying above the water"]="swim",
}
-- Only a request to use the swim verb authorizes a retry. Swimming
-- refusals above still stop the walk and show the swimming hint.
local swimRequests = {
  ["you are in deep water! use the swimming command to move around"]=true,
  ["you must swim in that direction"]=true, ["you must swim to go that way"]=true,
  ["you must swim to go in that direction"]=true, ["you need to swim"]=true,
  ["you must swim"]=true,
}
local barrierStates = {
  closed=true, locked=true, shut=true, barred=true, blocked=true,
  ["closed and locked"]=true, ["locked shut"]=true,
}

local function barrier(name)
  if not name then return false end
  name = name:gsub(" %d+$", "")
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

local function gameMessage(line)
  if type(line) ~= "string" then return nil end
  local message = line:gsub("\27%[[0-?]*[ -/]*[@-~]", ""):gsub("\7",""):match("^%s*(.-)%s*$")
  message = message:gsub("^%[%d+%]%s+%d+/%d+%s+[Hh][Pp],%s+%d+/%d+%s+[Ff][Tt][Gg]%s*>%s*", ""):gsub("^>%s*", "")
  if message:find("%c") then return nil end
  return message
end

function ChartMapper.standing(line)
  local value = (gameMessage(line) or ""):lower():gsub("[.!]$", "")
  return value == "you stand up" or value == "you are already standing"
end

-- Shared cleanup for anchored movement and search responses.
ChartMapper.gameMessage=gameMessage
function ChartMapper.movementFailure(line, command)
  local message = gameMessage(line)
  if not message then return nil end
  local value = message:lower()
  if value:match("^you cannot move more than %d+ uds per turn!$") then return message, "movement_limit" end
  value = value:gsub("[.!?]$", ""):gsub("^you can't ", "you cannot "):gsub("^it's ", "it is ")
  if value:find(" says ", 1, true) or value:find(" reads ", 1, true) then return nil end
  if swimRequests[value:gsub(" +", " ")] then return message, "blocked", "swim", true end
  if requirements[value] then return message, "blocked", requirements[value] end
  local missing = value:match("^there is no (.+) here$")
  if missing then
    -- Keep discarding ambiguous mapper intents for unknown objects, without
    -- treating unrelated absences (e.g. "no one here") as a walk failure.
    local object = missing:gsub("^%d+ ", ""):gsub("^%d+%a%a ", ""):gsub(" %d+$", "")
    local target = command and command:lower():match("^ *%a+ +(.+)$")
    if categories[object] or barrier("the " .. missing) or missing == target then
      return message, "blocked"
    end
    return message, "missing_object"
  end
  if blockedBarrier(value) then return message, "blocked", "door" end
  if failureLines[value] or value:match("^the .+ blocks you from leaving$")
    or value:match("^you cannot move more than %d+ uds per turn$") then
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
  if Model.flight(command) then return "flight" end
  local verb, args = command:match("^(%S+) ?(.*)$")
  if not travelVerbs[verb] or (args == "" and not standaloneVerbs[verb]) then return nil end
  for word in args:gmatch("[^ ]+") do
    if categories[word] then return word end
  end
  return "other"
end

-- Direction aliases are interchangeable. Object ordinals, verbs and the
-- rest of a special passage are part of the command, never a fallback.
function ChartMapper.commandKey(command)
  local value = normalizeCommand(command)
  if not value then return nil end
  return Model.direction(value) or (travelCategory(value) and value)
end

function ChartMapper.isMovementCommand(command)
  return ChartMapper.commandKey(command) ~= nil
end

-- Store only the confirmed endpoint, never executable text. A changed
-- destination cannot inherit the old crossing, nor can the return edge.
local function swimKey(direction) return "dghud.swim." .. direction end

function ChartMapper.routeCommand(map, from, to, command)
  local direction = Model.direction(command)
  local api = map.api
  if not direction or Model.swimDirection(command) or not (api and api.getRoomUserData) then return command end
  if tonumber((api.getRoomUserData(from,swimKey(direction)))) == to then return "swim " .. direction end
  -- Leaving a confirmed swimming room requires the verb even on a new
  -- heading. Entering one from land keeps the normal command.
  if Model.isCompass(direction) and Places.isSwim(from,api.getRoomUserData(from,"dghud.room_name"),
      api.getRoomUserData(from,"dghud.chart.detail")) then
    return "swim " .. direction
  end
  return command
end

-- The native directional validator also accepts "swim east" as "e".
-- Check special exits separately so an explicit crossing can be special-only
-- and conflicting or locked passages never win by table iteration order.
local function passage(api, from, to, command)
  local exits = api.getSpecialExits(from, true)
  if type(exits) ~= "table" then return nil, "cannot verify passage" end
  local found = false
  for destination, commands in pairs(exits) do
    if type(commands) ~= "table" then return nil, "cannot verify passage" end
    for stored, lock in pairs(commands) do
      if normalizeCommand(stored) == command then
        if tonumber(destination) ~= to then return nil, "passage has another destination" end
        if lock ~= false and lock ~= 0 and lock ~= "0" then return nil, "passage is locked" end
        found = true
      end
    end
  end
  return found
end

function ChartMapper.validateStep(map, from, to, command)
  if not ChartMapper.isMovementCommand(command) then return nil, "invalid movement command" end
  local api = map.api or {}
  if api.roomLocked and api.roomLocked(to) ~= false then return nil, "destination is locked" end
  local dir = Model.direction(command)
  local swim = Model.swimDirection(command)
  if (not dir or swim) and api.getSpecialExits then
    local found, err = passage(api, from, to, normalizeCommand(command))
    if err then return nil, err end
    if found and swim then
      if not map:isOwned(from) or not map:isOwned(to) then return nil, "unowned crossing" end
      return true, normalizeCommand(command)
    end
  end
  if dir and api.hasExitLock and api.hasExitLock(from, dir) ~= false then return nil, "exit is locked" end
  local ok, stored = map:validateRouteStep(from, to, command)
  if not ok then return nil, stored end
  if swim then return true, normalizeCommand(command) end
  local move = ChartMapper.routeCommand(map, from, to, stored or command)
  -- A generated verb must pass the same special-exit checks as a preview
  -- that already contained that verb. The compass edge was verified above.
  if Model.swimDirection(move) and api.getSpecialExits then
    local _, err = passage(api, from, to, move)
    if err then return nil, err end
  end
  return true, move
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

-- Never pass falls to addSpecialExit, the route finder or a command queue.
function ChartMapper.drops(api,from)
  if not api or not api.getRoomUserData then return end
  local raw=api.getRoomUserData(from,"dghud.falls")
  if raw==nil or raw=="" then return end
  if type(raw)~="string" or #raw>160 then return nil,"Invalid drop data" end
  local list,seen={},{}
  for value in raw:gmatch("[^,]+") do
    local n=tonumber(value)
    if not value:match("^[1-9]%d*$") or #value>9 or n==from or seen[n] or #list>=16 then
      return nil,"Invalid drop data"
    end
    list[#list+1]=n;seen[n]=true
  end
  if table.concat(list,",")~=raw then return nil,"Invalid drop data" end
  return list
end

local function recordDrop(self,step)
  local map,from,to=self.map,step.from,step.to
  if step.undo then
    local _,why=map:undoSlip(step.undo)
    if why then pcall(self.onStatus,"error",why) end
    step.undo=nil
  end
  local api=map.api
  if not api or not api.setRoomUserData or not map:isOwned(from) or not map:isOwned(to) then return end
  local ids,why=ChartMapper.drops(api,from)
  if why then return end
  ids=ids or {}
  for _,id in ipairs(ids) do if id==to then return true end end
  if #ids>=16 then return end
  ids[#ids+1]=to
  table.sort(ids)
  return api.setRoomUserData(from,"dghud.falls",table.concat(ids,","))
end

local function clearDrops(self)
  self.falling,self.recent=nil,nil
end

local function clearLocation(self)
  clearDrops(self)
  self.discovery = nil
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
  if self.ignore_sends_until and now >= self.ignore_sends_until then
    self.ignore_sends_until, self.discarded_moves = nil, nil
  end
  if self.pending and isExpired(self.pending, now) then abandonMoves(self, now) end
  return self.pending
end

-- A manual search is only a hint about cost, never authority to create
-- a link. Require the search header, a matching find and the next crossing.
local function searchIntent(self,value,now)
  local prior=self.discovery
  self.discovery=nil
  if not value or not self.current_id or self.pending then return end
  if value=="search" or value=="search room" or value:match("^search room for [a-z]") then
    self.discovery={room=self.current_id,at=now}
    return
  end
  if not prior or not prior.found or prior.room~=self.current_id or now<prior.at or now-prior.at>30 then return end
  local target=value:match("^go (.+)$")
  if target and (" "..prior.found):sub(-#target-1)==" "..target then return true end
end

function ChartMapper:onOutgoing(command)
  local now = self.clock()
  self:expirePending(now)
  local value = normalizeCommand(command)
  if sessionExit[value] then self:onDisconnect(); return nil end
  if isReadOnly(value) then return nil end
  local discovered=searchIntent(self,value,now)
  clearDrops(self)

  local direction = value and self.model.direction(value)
  local category = value and not direction and travelCategory(value)
  if not self.current_id or (not direction and not category) then
    if self.pending then
      -- A non-travel command interrupted these sends. Do not learn their
      -- exits, but let confirmed room changes drain the discarded burst.
      self.discarded_moves = 1 + #self.queue
      self.ignore_sends_until = math.max(self.ignore_sends_until or now, self.pending.deadline)
    end
    abandonMoves(self, now)
    return nil
  end

  local timeout = direction and self.move_timeout or self.special_timeout
  if self.ignore_sends_until and now < self.ignore_sends_until then
    -- Once the burst overflows, only a quiet timeout can restore alignment.
    if self.discarded_moves then
      self.discarded_moves = self.discarded_moves < self.max_pending and self.discarded_moves + 1 or nil
    end
    self.ignore_sends_until = math.max(self.ignore_sends_until, now + timeout)
    return nil
  end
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
    discovered = discovered,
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
    elseif gridSpacing(partition)>1 and origin.coordinates then
      -- Only on an imported grid. Keep the current native area, but never
      -- treat this visual anchor as evidence of a traversable connection.
      desired,err = self.map:unlinkedPosition(origin.area,origin.coordinates,gridSpacing(partition))
      if not desired then return nil,err end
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
  local connected, err = self.map:connect(intent.from, room.id, intent.direction, false)
  if not connected then return nil, err end
  local api = self.map.api
  if api and api.setRoomUserData and api.getRoomUserData then
    local key = swimKey(intent.direction)
    local prior = api.getRoomUserData(intent.from, key)
    local value = Model.swimDirection(intent.command) and tostring(room.id) or ""
    if (prior or "") ~= value and not api.setRoomUserData(intent.from, key, value) then
      return nil, "could not save swimming requirement"
    end
  end
  return true
end

local function fail(self, message, keepLocation)
  self.discarded_moves = nil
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
  if moved then self.discovery=nil end
  if self.falling and (now<self.falling or now-self.falling>=4) then clearDrops(self) end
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
  local step
  if moved and previous and not self.falling then
    step={from=previous,to=room.id,at=now}
    if intent and self.map.captureStep then
      step.undo=self.map:captureStep(intent,room.id)
      if step.undo then
        for _,dir in ipairs(self.current_exits or {}) do
          if dir==step.undo.dir then step.undo.stub=true end
        end
      end
    end
  end
  local observed, observeErr = observeExits(self, room, intent)
  local centered, centerErr = self.map:setCurrent(room.id)
  if not centered then return fail(self, centerErr) end

  if moved and previous then
    if self.falling then
      recordDrop(self,{from=previous,to=room.id})
      self.falling=now
    elseif step then
      -- Keep consecutive unsolicited GMCP hops for the same short burst.
      local recent=self.recent
      if intent or not recent or #recent>=32 or now<recent[1].at or now-recent[1].at>=3 then recent={} end
      recent[#recent+1]=step
      self.recent=recent
    end
  end
  self.current_id = room.id
  self.current_exits = room.exits
  if moved then self.arrival_direction = observed and intent and intent.direction or nil end
  if not observed then return fail(self, observeErr, true) end
  if intent and intent.discovered then
    require("travel").rememberSearch(self.map,intent.from,room.id,intent.command)
  end

  if moved and previous and self.discarded_moves then
    self.discarded_moves = self.discarded_moves - 1
    if self.discarded_moves == 0 then
      self.ignore_sends_until, self.discarded_moves = nil, nil
    end
  end

  if intent and queue[1] then
    self.queue = queue
    self.pending = table.remove(queue, 1)
    self.pending.from = room.id
    self:expirePending(now)
  end

  if previous and moved and not intent and not self.falling then
    pcall(self.onStatus, "teleport", "room changed without a tracked move to " .. room.id)
  else
    pcall(self.onStatus, "mapped", "room " .. room.id)
  end
  return true
end

function ChartMapper:onWrongDirection()
  self.discarded_moves = nil
  clearDrops(self)
  -- A failure can be reported by text, GMCP, or both. Drop the in-flight
  -- sequence rather than shifting it twice or attributing the wrong send.
  abandonMoves(self, self.clock())
  return true
end

local fallMessages={
  ["You are thrown off balance!"]="slip",
  ["As you attempt to move, you slip and lose your balance!"]="slip",
  ["You stumble and fall down!"]="down",
  ["You fall..."]="drop",
  ["You bounce and continue to fall..."]="drop",
}

function ChartMapper:onLine(line)
  if not self.current_id or self.closed then return end
  local message=gameMessage(line)
  -- A stumble is also possible without leaving the room. Discard the
  -- attempted step immediately, but wait for a fall or an actual landing.
  local fall=fallMessages[message]
  local discovery=self.discovery
  if discovery and message then
    local elapsed=self.clock()-discovery.at
    if fall or elapsed<0 or elapsed>30 then self.discovery=nil
    elseif message=="You search the area thoroughly." or message=="You search the room thoroughly." then
      discovery.header=true
    elseif discovery.header and not discovery.found then
      local item=message:lower():match("^you find ([a-z][a-z' %-]*)[.!]$")
      if item and (item:match("^a ") or item:match("^an ") or item:match("^the ")) and #item<=160 then
        discovery.found=item
      elseif message~="" then self.discovery=nil end
    end
  end
  if fall then
    local now=self.clock()
    -- Only a single live request can identify which step actually slipped.
    local pending=self:expirePending(now)
    local command=pending and pending.from==self.current_id and #self.queue==0
      and not self.ignore_sends_until and pending.command or nil
    local recent=self.recent
    local changed={}
    clearMoves(self)
    self.arrival_direction=nil
    if recent and now>=recent[1].at and now-recent[1].at<3 then
      for _,step in ipairs(recent) do
        recordDrop(self,step)
        changed[#changed+1]=step.from
      end
    end
    self.recent=nil
    self.falling=now
    self.discarded_moves=nil
    return "fall",nil,command,changed,fall
  end
  if message=="You land unharmed." or (message=="" and type(line)=="string" and line:find(">",1,true)) then
    clearDrops(self)
  end
  if not self:expirePending() then
    -- A failure during the discarded burst may also arrive over GMCP.
    -- With no unique command to match, fall back to the quiet timeout.
    if self.discarded_moves and ChartMapper.movementFailure(line) then self.discarded_moves = nil end
    return nil
  end
  local _, kind = ChartMapper.movementFailure(line, self.pending.command)
  if kind == "movement_limit" then
    local rejected = self.pending.from == self.current_id and #self.queue == 0
    self:onWrongDirection()
    if rejected then return "movement_limit" end
    return nil
  end
  if kind then
    -- Supply evidence of exactly one rejected request. An old response or
    -- an ambiguous queue must not cause an automatic search.
    local rejected=kind=="blocked" and self.pending.from==self.current_id and #self.queue==0
    local command=rejected and self.pending.command or nil
    self:onWrongDirection()
    return true,nil,command
  end
  return nil
end

function ChartMapper:onDisconnect()
  clearMoves(self)
  clearLocation(self)
  self.ignore_sends_until, self.discarded_moves = nil, nil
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
