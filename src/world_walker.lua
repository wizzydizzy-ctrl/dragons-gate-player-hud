local ChartMapper = require("world_mapper")
local Model = require("mapper_model")
local Walker = {}
Walker.__index = Walker

local DEFAULT_TIMEOUT = 12
Walker.SEARCH_LIMIT = 5
local FALL_RETRY_LIMIT = 3
local OVERGROWN_PATH = {[8454]=8455, [8455]=8454}
local SETTLE_SECONDS = 0.20
local CAST_REPLY_SECONDS = 2
local MOVEMENT_LIMIT_BACKOFF_SECONDS = 2

-- Main supplies a native route as {rooms = {origin, ..., destination},
-- commands = {...}} and verifies that the origin is the current GMCP room.
-- Read-only state for Main: route, index (current origin's position), origin,
-- destination, expected (only while a send is outstanding), waiting_roundtime.
-- On a blocked or timed-out step, last_interruption holds {destination, reason,
-- from, command} until the next accepted walk, explicit stop or unrelated move.
-- Resolving a barrier manually never advances the old route.
--
-- Adapter methods (called with self):
--   validateStep(from, to, command) -> true [, stored command] or nil, reason.
--   confirmedRoom() -> current owned room ID or nil while a move is pending.
--     Confirm the precise, persisted and owned edge. An optional replacement
--     is the validated spelling of the same command, e.g. "n" for "north".
--   canSearchUntracked(from, to, command) -> true only for a recent HUD
--     send without a mapper intent on a verified, known hidden passage.
--   canRecoverFall(origin) -> true only while location and posture allow recovery.
--   sendCommand(command, true) -> true or nil, reason. Mark as HUD-generated
--     before sending. This call may deliver outgoing or GMCP events inline.
--   schedule(seconds, callback) -> timer ID or nil, reason. One-shot and async.
--   cancelTimer(id) and optional clearGenerated() -> success or false/nil, reason.
--     A canceled timer's queued callback may still run.
--
-- Main forwards GMCP room IDs, nonnegative roundtime remaining (including an
-- explicit zero), wrong-direction events, and outgoing movement with its
-- generated flag. onLine accepts raw game output for movement errors. For an
-- explicit movement-limit rejection, the second argument must be true only
-- when Main retired the outstanding move. The third argument is the retired
-- command for one unambiguous block, used for swims, searches and manual corrections.
-- onStatus(kind, message, isError) reports walking, paused, arrived, stopped,
-- or error (a start request was rejected).
-- start accepts a replacement only between sends. After each intermediate
-- arrival, or after roundtime clears, the next send waits for the settle timer.

local function roomID(value)
  local id = tonumber(value)
  if id and id > 0 and id % 1 == 0 then return id end
end

local function timeoutSeconds(value)
  local seconds = tonumber(value)
  if seconds and seconds > 0 and seconds < math.huge then return seconds end
  return DEFAULT_TIMEOUT
end

local function singleCommand(command)
  return ChartMapper.isMovementCommand(command)
end

Walker.validCommand=singleCommand

local function arraySize(array)
  if type(array) ~= "table" then return nil end
  local count, last = 0, 0
  for key in next, array do
    if type(key) ~= "number" or not roomID(key) then return nil end
    count = count + 1
    last = math.max(last, key)
  end
  if count == last then return count end
end

local function copyRoute(route, destination)
  if type(route) ~= "table" then return nil, "invalid route" end
  local rooms, commands = rawget(route, "rooms"), rawget(route, "commands")
  local roomCount, commandCount = arraySize(rooms), arraySize(commands)
  if not roomCount or not commandCount then return nil, "invalid route arrays" end
  if roomCount ~= commandCount + 1 then return nil, "route rooms and commands do not match" end
  if commandCount == 0 then return nil, "route has no movement commands" end

  local copy = {rooms = {}, commands = {}}
  for index = 1, roomCount do
    local value = rooms[index]
    local id = roomID(value)
    if not id then return nil, "invalid route room " .. tostring(value) end
    if id == copy.rooms[index - 1] then return nil, "route step returns to its origin " .. id end
    copy.rooms[index] = id
  end
  if destination ~= nil and roomID(destination) ~= copy.rooms[roomCount] then
    return nil, "route destination does not match " .. tostring(destination)
  end
  for index = 1, commandCount do
    local command = commands[index]
    if not singleCommand(command) then return nil, "invalid route command at step " .. index end
    copy.commands[index] = command
  end
  return copy
end

local function callAdapter(self, method, ...)
  if type(self.adapter[method]) ~= "function" then return nil, method .. " is unavailable" end
  local called, value, err = pcall(self.adapter[method], self.adapter, ...)
  if not called then return nil, tostring(value) end
  return value, err
end

local function validateCommand(self, from, to, command, index)
  local confirmed, validated = callAdapter(self, "validateStep", from, to, command)
  if confirmed ~= true then return nil, validated or ("exit is not confirmed from " .. from .. " to " .. to) end
  if validated == nil then validated = command end
  if not singleCommand(validated) then return nil, "invalid stored route command at step " .. index end
  if ChartMapper.commandKey(command) ~= ChartMapper.commandKey(validated) then
    return nil, "stored passage changed at step " .. index
  end
  -- Legacy directional validators return a plain compass abbreviation.
  if Model.swimDirection(command) then return command end
  return validated
end

-- A preview can ask for the same validated command as a fresh walk. Keep
-- preferences local to this walker and never use one to bypass a missing edge.
function Walker:preferredCommand(from, to, command, index)
  local stored, err = validateCommand(self, from, to, command, index or 1)
  if not stored then return nil, err end
  local alias = self.aliases[from .. ":" .. to]
  if alias and alias.failed == ChartMapper.commandKey(stored) then
    return validateCommand(self, from, to, alias.command, index or 1)
  end
  return stored
end

local function validateStep(self, route, index)
  return self:preferredCommand(route.rooms[index], route.rooms[index + 1], route.commands[index], index)
end

local function sentAlias(self)
  if not self.expected then return end
  local edge = self.origin .. ":" .. self.expected
  local alias = self.aliases[edge]
  if alias and alias.command == ChartMapper.commandKey(self.sent_command) then return edge end
end

function Walker.new(adapter, onStatus, timeout)
  return setmetatable({
    adapter = adapter,
    onStatus = onStatus or function() end,
    timeout_seconds = timeoutSeconds(timeout),
    aliases = {},
    roundtime = 0,
  }, Walker)
end

function Walker:active()
  return self.route ~= nil
end

local function status(self, kind, message, isError)
  pcall(self.onStatus, kind, message, isError == true)
end

local function clearTimer(self)
  local ticket = self.timer
  self.timer, self.timeout = nil, nil
  if not ticket or not ticket.id then return true end
  local canceled, err = callAdapter(self, "cancelTimer", ticket.id)
  if canceled == false or err then return nil, err or "movement timer cancellation failed" end
  return true
end

local function clearGenerated(self)
  if not self.adapter.clearGenerated then return true end
  local cleared, err = callAdapter(self, "clearGenerated")
  if cleared == false or err then return nil, err or "generated movement marker could not be cleared" end
  return true
end

local function finish(self, kind, message, isError)
  self.route, self.origin, self.expected, self.index, self.destination, self.waiting_roundtime = nil, nil, nil, nil, nil, nil
  self.retried_step, self.backing_off, self.sent_command = nil, nil, nil
  self.confirmedFailure=nil
  self.awaiting_cast=nil
  self.searching, self.search_attempts = nil, nil
  self.recovering, self.fall_attempts = nil, nil
  local _, timerError = clearTimer(self)
  local _, generatedError = clearGenerated(self)
  local err = timerError or generatedError
  if err then
    status(self, "stopped", message .. " (" .. tostring(err) .. ")", true)
    return nil, err
  end
  status(self, kind, message, isError)
  return true
end

function Walker:stop(reason, isError)
  local blocked = self.last_interruption
  self.last_interruption = nil
  if reason ~= "manual movement" and reason ~= "replaced" then self.aliases = {} end
  if not self.route then
    if blocked then status(self, "stopped", "Walk canceled") end
    return true
  end
  return finish(self, "stopped", "Walk stopped: " .. tostring(reason or "stopped"), isError)
end

local function abort(self, reason)
  self:stop(reason, true)
  return nil, reason
end

local function interrupt(self, reason, requirement, rejected)
  local edge = sentAlias(self)
  if edge then self.aliases[edge] = nil end
  -- Snapshot the validated spelling before cleanup and the status callback.
  self.last_interruption = {
    destination = self.destination, reason = reason, from = self.origin, command = self.sent_command,
    failed_to = rejected and self.route.rooms[self.index + 1] or nil,
    confirmedFailure = rejected or self.confirmedFailure,
    requirement = requirement, awaiting_room = requirement == "location" or nil,
  }
  finish(self, "stopped", "Walk stopped: " .. reason .. " (destination " .. self.destination .. ")", true)
  return nil, reason
end

local function armTimer(self, delay, callback)
  -- A ticket belongs to one scheduling operation, even if timer IDs get reused
  -- or cancellation fails. Drop ownership before canceling or firing it.
  local ticket, inline = {}, false
  self.timer = ticket
  local id, err = callAdapter(self, "schedule", delay, function()
    if self.timer ~= ticket then return end
    if not ticket.id then
      inline = true
      return
    end
    self.timer, self.timeout = nil, nil
    return callback()
  end)
  ticket.id = id
  if not id or err then return nil, err or "movement timer could not be created" end
  if inline then return nil, "movement timer fired during scheduling" end
  return id
end

local function pause(self)
  if self.waiting_roundtime then return true end
  local ok, err = clearTimer(self)
  if not ok then return abort(self, err) end
  self.waiting_roundtime = true
  status(self, "paused", "Walk paused for roundtime " .. tostring(self.roundtime))
  return true
end

-- The search argument comes entirely from the validated map command.
-- Strip only the ordinal for discovery. Always cross with the stored command.
local function searchTarget(message,command)
  local key=ChartMapper.commandKey(command)
  local verb,object=(key or ""):match("^(%a+) (.+)$")
  if not object or verb=="leave" or verb=="disembark" then return end
  local target=object:gsub("^%d+%a%a ",""):gsub("^%d+ ",""):gsub(" %d+$","")
  if #target>72 or not target:match("^[a-z][a-z' %-]*$") then return end
  local value=message:lower():gsub("[.!?]$","")
  if value=="i don't see what you are referring to" or value=="there is no "..object.." here"
      or value=="there is no "..target.." here" then return target end
end

local function issueSearch(self)
  local search=self.searching
  if (self.search_attempts or 0)>=Walker.SEARCH_LIMIT then
    return interrupt(self,"Passage still missing after "..Walker.SEARCH_LIMIT.." searches","search",true)
  end
  self.search_attempts=(self.search_attempts or 0)+1
  search.phase,search.header,search.found="response",false,false
  local timer,why=armTimer(self,math.max(10,self.timeout_seconds),function()
    return interrupt(self,"No complete search response. Check the passage before retrying.","search")
  end)
  if not timer then return abort(self,why) end
  status(self,"paused","Searching for "..search.target.." ("..self.search_attempts.."/"..Walker.SEARCH_LIMIT..")")
  if self.searching~=search then return nil,"walk canceled" end
  local ok,err=callAdapter(self,"sendCommand","search room for "..search.target,true)
  if ok~=true or err then return abort(self,err or "search failed") end
  return true
end

-- A spell can go out between a direction and its Room.Info. Keep the
-- movement acknowledgement timer intact and hold only the NEXT send.
local spellVerbs = {invoke=true, invok=true, invo=true, cast=true, vig=true, vigor=true, psi=true, pray=true}
function Walker:onSpellCommand(command)
  if not self.route or type(command)~="string" or #command>160 or command:find("[^%w '_%-]") then return false end
  local value=command:lower():match("^ *(.-) *$")
  local verb=value:match("^(%a+) ")
  if not (spellVerbs[verb] or value=="vig" or value=="vigor" or value:match("^lay +hands +on +%w")) then
    return false
  end
  self.awaiting_cast=true
  return true
end

-- A slip can precede a drop through several rooms. Wait for a positive
-- knockdown, then for a separate standing acknowledgement. Neither timeout
-- can authorize a command. The original step stays at the same route index.
local function waitForPosture(self,phase,reason)
  self.recovering=phase
  local timer,err=armTimer(self,timeoutSeconds(self.timeout_seconds),function()
    return interrupt(self,reason,"stand")
  end)
  if not timer then return abort(self,err) end
  return true
end

local function sendNext(self)
  if self.roundtime > 0 then return pause(self) end
  if self.awaiting_cast then
    -- Reuse the one walk timer. Positive roundtime cancels this short
    -- grace period. A spell that fails without a delay cannot strand us.
    self.awaiting_cast=nil
    local timer,err=armTimer(self,CAST_REPLY_SECONDS,function() return sendNext(self) end)
    if not timer then return abort(self,err) end
    status(self,"paused","Walk paused for spell response")
    return true
  end
  local route = self.route
  if self.adapter.confirmedRoom or self.searching or next(self.aliases) then
    local current = callAdapter(self, "confirmedRoom")
    if self.route ~= route then return nil, "walk canceled" end
    if roomID(current) ~= self.origin then return abort(self, "check your location before walking") end
  end
  local retryFall=self.recovering=="upright"
  if self.recovering then
    local safe,reason=callAdapter(self,"canRecoverFall",self.origin)
    if self.route~=route then return nil,"walk canceled" end
    if not safe then return interrupt(self,reason or "check your position after falling","stand") end
    if self.recovering=="down" then
      local ok,err=waitForPosture(self,"standing","standing was not confirmed")
      if not ok then return nil,err end
      local sent,why=callAdapter(self,"sendCommand","stand",true)
      if self.route~=route then return nil,"walk canceled" end
      if sent~=true or why then return interrupt(self,why or "could not stand","stand") end
      return true
    end
    if not retryFall then return true end
  end
  if self.searching then
    local command,reason=validateStep(self,route,self.index)
    if self.route~=route then return nil,"walk canceled" end
    if not command or command~=self.sent_command then return interrupt(self,reason or "Passage changed during search") end
    if not self.searching.found then return issueSearch(self) end
    self.searching=nil
    status(self,"walking","Passage found. Continuing to "..self.destination)
    if self.route~=route then return nil,"walk canceled" end
  end
  local timeout, timerError = armTimer(self, timeoutSeconds(self.timeout_seconds), function()
    return interrupt(self, "movement timed out", "location")
  end)
  if not timeout then return abort(self, timerError) end
  self.timeout = timeout

  local command, validationError = validateStep(self, route, self.index)
  if self.route ~= route then return nil, "walk canceled" end
  if not command then return abort(self, validationError) end
  if retryFall then
    if self.sent_command~=command then return interrupt(self,"passage changed after fall") end
    self.recovering=nil
    status(self,"walking","Back on your feet. Continuing to "..self.destination)
    if self.route~=route then return nil,"walk canceled" end
  end
  if self.retried_step and command ~= self.sent_command then
    return interrupt(self, "passage changed during turn delay")
  end
  if self.roundtime > 0 then return pause(self) end
  self.expected, self.sent_command = route.rooms[self.index + 1], command
  local sent, sendError = callAdapter(self, "sendCommand", command, true)
  if sent ~= true or sendError then
    local err = sendError or "movement command failed"
    if self.route == route then return abort(self, err) end
    return nil, err
  end
  return true
end

local function settle(self)
  if self.roundtime > 0 then return pause(self) end
  self.waiting_roundtime = nil
  local timer, err = armTimer(self, SETTLE_SECONDS, function() return sendNext(self) end)
  if not timer then return abort(self, err) end
  return true
end

local function retireStep(self)
  local ok,why=clearTimer(self)
  if not ok then return abort(self,why) end
  ok,why=clearGenerated(self)
  if not ok then return abort(self,why) end
  self.expected=nil
  return true
end

function Walker:onFall(fall,rejectedCommand)
  if not self.route then return true end
  if fall~="slip" and fall~="down" then
    return self:stop("fall to another room",true)
  end
  if self.recovering then
    if self.recovering=="slipping" and fall=="down" then
      local ok,err=clearTimer(self)
      if not ok then return abort(self,err) end
    elseif self.recovering=="upright" then
      return interrupt(self,"fell again before moving","stand")
    else
      return true -- Duplicate lines for the same fall cannot queue another stand.
    end
  else
    if not self.expected or not self.sent_command or not rejectedCommand or not self.adapter.confirmedRoom
        or ChartMapper.commandKey(rejectedCommand)~=ChartMapper.commandKey(self.sent_command) then
      return self:stop("unconfirmed step after fall",true)
    end
    local ok,err=retireStep(self)
    if not ok then return nil,err end
    if (self.fall_attempts or 0)>=FALL_RETRY_LIMIT then
      return interrupt(self,"slipped again after three retries","stand")
    end
    self.fall_attempts=(self.fall_attempts or 0)+1
    if fall=="slip" then return waitForPosture(self,"slipping","fall was not confirmed") end
  end
  self.recovering="down"
  status(self,"paused","You fell. Standing before retrying the step.")
  if self.route then return settle(self) end
end

local function beginSwim(self,direction)
  local ok,why=retireStep(self)
  if not ok then return nil,why end
  -- Change only our private copy. sendNext rechecks the room, exit and
  -- roundtime. The mapper learns the verb only after a confirmed crossing.
  self.route.commands[self.index]="swim "..direction
  self.route.eta=nil
  self.sent_command,self.retried_step=nil,nil
  return settle(self)
end

local function beginSearch(self,target)
  if (self.search_attempts or 0)>=Walker.SEARCH_LIMIT then
    return interrupt(self,"Passage still missing after "..Walker.SEARCH_LIMIT.." searches","search",true)
  end
  local ok,why=retireStep(self)
  if not ok then return nil,why end
  self.searching={target=target,phase="ready"}
  self.search_attempts=self.search_attempts or 0
  return settle(self)
end

local function searchResponse(self,line)
  local s=self.searching
  local text=(ChartMapper.gameMessage(line) or ""):lower()
  local message,kind,requirement=ChartMapper.movementFailure(line,self.sent_command)
  if kind=="blocked" and not searchTarget(message,self.sent_command) then
    return interrupt(self,message,requirement)
  end
  if text=="you lose consciousness." or text=="you pass out!" or text=="you are dead!" then
    return interrupt(self,"Check your condition before continuing.")
  end
  if s.phase~="response" then return true end
  if text=="you search the area thoroughly." or text=="you search the room thoroughly." then
    s.header=true
    return true
  end
  if text=="you find nothing." or text=="you find nothing of interest." then
    s.header=true
    return true
  end
  if not s.header then return true end
  local item=text:match("^you find ([a-z][a-z' %-]*)[.!]$")
  if item then
    local suffix=" "..s.target
    -- Match a complete noun at the end. A shaft key, a mineshaft and
    -- negative prose about the shaft do not confirm the passage.
    local positive=item:match("^a ") or item:match("^an ") or item:match("^the ")
    -- Only this confirmed crossing uses an adjective as its search target.
    if item=="an overgrown path" and ChartMapper.commandKey(self.sent_command)=="go overgrown"
        and OVERGROWN_PATH[self.origin]==self.route.rooms[self.index+1] then
      s.found=true
    elseif item==s.target or (positive and item:sub(-#suffix)==suffix) then
      s.found=true
    end
    return true
  end
  -- A local lower bound also covers a stale zero from GMCP or an absent
  -- tracker. Never count this delay twice against the HUD's live clock.
  local seconds=tonumber(text:match("^%[(%d+%.?%d*) sec%. delay%]$"))
  if not seconds or seconds>120 then return true end
  local ok,why=clearTimer(self)
  if not ok then return abort(self,why) end
  ok,why=clearGenerated(self)
  if not ok then return abort(self,why) end
  if not s.found and self.search_attempts>=Walker.SEARCH_LIMIT then
    return interrupt(self,"No "..s.target.." found after "..Walker.SEARCH_LIMIT.." searches","search",true)
  end
  s.phase="delay"
  local timer,err=armTimer(self,seconds+SETTLE_SECONDS,function()
    s.phase="ready"
    return sendNext(self)
  end)
  if not timer then return abort(self,err) end
  status(self,"paused",s.found and "Found "..s.target..". Waiting for the search delay." or "Passage still hidden. Waiting to search again.")
  return true
end

local function backOff(self)
  self.expected = nil
  self.retried_step, self.backing_off = true, true
  local canceled, timerError = clearTimer(self)
  if not canceled then return abort(self, timerError) end
  local cleared, generatedError = clearGenerated(self)
  if not cleared then return abort(self, generatedError) end

  local timer, err = armTimer(self, MOVEMENT_LIMIT_BACKOFF_SECONDS, function()
    self.backing_off = nil
    return sendNext(self)
  end)
  if not timer then return abort(self, err) end
  status(self, "paused", "Walk paused after movement limit")
  return true
end

local function reject(self, reason)
  status(self, "error", reason, true)
  return nil, reason
end

function Walker:start(route, destination)
  if self.closed then return reject(self, "walker is shut down") end
  if self.expected then return reject(self, "a movement command is still awaiting its room update") end
  local blocked = self.last_interruption
  if blocked and blocked.awaiting_room then return reject(self, "wait for a confirmed room before walking") end
  if blocked and blocked.requirement == "stand" then return reject(self, "stand up before walking") end

  local copy, err = copyRoute(route, destination)
  if not copy then return reject(self, err) end
  for index = 1, #copy.commands do
    local confirmed, validationError = validateStep(self, copy, index)
    if not confirmed then return reject(self, validationError) end
  end
  if self.route then
    local stopped, stopError = self:stop("replaced")
    if not stopped then return nil, stopError end
    if self.closed or self.route then return nil, "walker changed while replacing the route" end
  end

  self.last_interruption = nil
  self.route, self.index = copy, 1
  self.origin, self.destination = copy.rooms[1], copy.rooms[#copy.rooms]
  status(self, "walking", "Walking to " .. self.destination)
  if self.route ~= copy then return true end
  if self.timer or self.waiting_roundtime then return true end
  return sendNext(self)
end

-- Main maps the manual command before forwarding Room.Info. Only the first
-- response can confirm the failed step, even if the final goal is farther on.
local function rememberPassage(self, blocked, to)
  local elapsed = os.time() - blocked.manual_at
  if elapsed < 0 or elapsed >= self.timeout_seconds or roomID(callAdapter(self,"confirmedRoom")) ~= to then return end
  if validateCommand(self,blocked.from,to,blocked.manual,1) and self.last_interruption == blocked then
    self.aliases[blocked.from .. ":" .. to] = {failed=ChartMapper.commandKey(blocked.command),command=blocked.manual}
  end
end

function Walker:onRoom(value,rememberDestination)
  local actual = roomID(value)
  if not self.route then
    -- A late arrival or manual crossing only updates recovery state. Never
    -- resume a timer or infer that the rest of the interrupted walk is safe.
    local blocked = self.last_interruption
    if blocked and blocked.failed_to then
      if blocked.manual_at then
        if actual ~= blocked.failed_to then return self:stop("manual movement") end
        rememberPassage(self, blocked, actual)
      end
      if actual ~= blocked.from then blocked.failed_to = nil end
    end
    if blocked and actual then
      if actual == blocked.destination then
        self.last_interruption = nil
        status(self, "arrived", "Arrived at " .. actual)
      elseif blocked.awaiting_room then
        blocked.awaiting_room, blocked.manual = nil, nil
        if blocked.requirement == "location" then blocked.requirement = nil end
      end
    end
    return true
  end
  if actual == self.origin then return true end
  if rememberDestination and actual and self.expected and self.sent_command and actual~=self.expected then
    return interrupt(self,"unexpected room "..actual,"location")
  end
  if not self.expected or actual ~= self.expected then return abort(self, "unexpected room " .. tostring(value)) end

  if self.search_attempts and self.search_attempts>0 and self.adapter.rememberSearch then
    callAdapter(self,"rememberSearch",self.origin,actual,self.sent_command)
  end
  if actual == self.destination and self.index == #self.route.commands then
    -- Only this last expected step completes a walk. A late or manual
    -- arrival after an interruption can report "arrived" without counting.
    local ok,err=finish(self, "arrived", "Arrived at " .. actual)
    return ok,err,ok and actual or nil
  end
  self.origin, self.expected, self.index = actual, nil, self.index + 1
  self.retried_step, self.sent_command = nil, nil
  self.searching, self.search_attempts = nil, nil
  self.recovering, self.fall_attempts = nil, nil
  local canceled, timerError = clearTimer(self)
  if not canceled then return abort(self, timerError) end
  local cleared, generatedError = clearGenerated(self)
  if not cleared then return abort(self, generatedError) end
  return settle(self)
end

function Walker:onRoundtime(value, source)
  local remaining = tonumber(value)
  if not remaining or not (remaining >= 0 and remaining < math.huge) then return true end
  -- An old countdown ticking down is not a response to a second cast.
  if remaining>self.roundtime or (source=="text" and remaining>0) then self.awaiting_cast=nil end
  self.roundtime = remaining
  if not self.route or self.expected or self.backing_off then return true end
  if self.recovering=="slipping" or self.recovering=="standing" then return true end
  if self.searching and self.searching.phase~="ready" then return true end
  if remaining > 0 then return pause(self) end
  if self.waiting_roundtime then return settle(self) end
  return true
end

function Walker:onWrongDirection(direction)
  if self.sent_command then
    self.confirmedFailure=direction and Model.direction(direction)~=nil and Model.direction(direction)==Model.direction(self.sent_command)
    return interrupt(self, "wrong direction")
  end
  if self.route then return abort(self, "wrong direction") end
  local blocked = self.last_interruption
  if blocked then blocked.awaiting_room, blocked.failed_to, blocked.manual = nil, nil, nil end
  return true
end

function Walker:onLine(line, rejectedMoveCleared, rejectedCommand)
  if self.recovering then
    local text=(ChartMapper.gameMessage(line) or ""):lower()
    if text=="you lose consciousness." or text=="you pass out!" or text=="you are dead!" then
      return interrupt(self,"check your condition before continuing")
    end
  end
  if self.recovering and self.recovering~="slipping" and ChartMapper.standing(line) then
    if self.recovering=="upright" then return true end
    local ok,err=retireStep(self)
    if not ok then return nil,err end
    self.recovering="upright"
    return settle(self)
  end
  if self.searching then return searchResponse(self,line) end
  if not self.sent_command then
    local blocked = self.last_interruption
    if blocked and blocked.requirement == "stand" and ChartMapper.standing(line) then
      blocked.requirement = nil
    elseif blocked and blocked.awaiting_room and blocked.manual then
      local _, kind, requirement = ChartMapper.movementFailure(line, blocked.manual)
      if kind == "blocked" or kind == "movement_limit" or (kind and blocked.failed_to) then
        blocked.awaiting_room, blocked.manual, blocked.failed_to = nil, nil, nil
        if requirement then blocked.requirement = requirement end
      end
    end
    return true
  end
  local message, kind, requirement, needsSwim = ChartMapper.movementFailure(line, self.sent_command)
  if self.recovering=="slipping" and requirement=="stand" then return self:onFall("down") end
  -- Never search, retry or fall back to the original after a correction fails.
  if (kind == "blocked" or kind == "movement_limit") and sentAlias(self) then
    return interrupt(self, message, requirement)
  end
  if kind == "blocked" then
    -- Keep the narrow fallback separate from confirmed failures. It cannot
    -- authorize a swim, a movement correction, a reroute or a stand.
    if self.expected and not rejectedCommand and self.adapter.canSearchUntracked then
      local target=searchTarget(message,self.sent_command)
      if target and callAdapter(self,"canSearchUntracked",self.origin,self.expected,self.sent_command)==true then
        return beginSearch(self,target)
      end
    end
    if self.expected and self.adapter.confirmedRoom and rejectedCommand and
        ChartMapper.commandKey(rejectedCommand)==ChartMapper.commandKey(self.sent_command) then
      if requirement=="stand" then return self:onFall("down",rejectedCommand) end
      -- commandKey treats "swim sw" and "sw" as the same mapped exit.
      -- A rejected swim must never become another swim or a search for "sw".
      if Model.swimDirection(self.sent_command) or Model.swimDirection(rejectedCommand) then
        return interrupt(self,message,requirement)
      end
      local direction=Model.direction(self.sent_command)
      if needsSwim and direction then return beginSwim(self,direction) end
      local target=searchTarget(message,self.sent_command)
      if target then return beginSearch(self,target) end
      if requirement=="door" then self.confirmedFailure=true end
      if not requirement then return interrupt(self,message,nil,true) end
    end
    return interrupt(self, message, requirement)
  end
  -- A distinct block cancels even a deferred retry. Duplicate limit lines
  -- during the delay cannot authorize a send or consume another retry.
  if kind == "movement_limit" and self.expected then
    if rejectedMoveCleared == true and not self.retried_step then return backOff(self) end
    return interrupt(self, message)
  end
  return true
end

function Walker:onManualMovement(command, generated)
  local blocked = self.last_interruption
  if generated == true then
    if blocked then blocked.failed_to = nil end
    return true
  end
  if blocked and not self.route and type(command) == "string" then
    if ChartMapper.isReadOnlyCommand(command) then return true end
    if blocked.manual and blocked.failed_to then return self:stop("manual movement") end
    local value = command:lower():match("^ *(.-) *$")
    local verb = value:match("^(%a+) ")
    if value == "stand" or value == "stand up" or verb == "open" or verb == "unlock" then return true end
    local key = ChartMapper.commandKey(command)
    local failed = ChartMapper.commandKey(blocked.command)
    if key and key == failed then
      blocked.awaiting_room, blocked.manual, blocked.failed_to = true, key, nil
      return true
    end
    if generated == false and blocked.failed_to and key and key:match("^go ") and failed:match("^go ")
        and roomID(callAdapter(self,"confirmedRoom")) == blocked.from then
      blocked.awaiting_room, blocked.manual, blocked.manual_at = true, key, os.time()
      return true
    end
  end
  return self:stop("manual movement")
end

function Walker:shutdown()
  self.closed = true
  return self:stop("shutdown")
end

return Walker
