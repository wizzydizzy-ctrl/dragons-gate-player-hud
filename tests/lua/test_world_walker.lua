local Walker = require("world_walker")

local function fixture()
  local adapter = {sent = {}, checked = {}, timers = {}, generation = 0, statuses = {}}
  function adapter:validateStep(from, to, command)
    self.checked[#self.checked + 1] = {from, to, command}
    if self.removedTo == to then return nil, "stored exit was removed" end
    if command == "north" then return true, "n" end
    return true
  end
  function adapter:sendCommand(command, generated)
    eq(generated, true)
    self.sent[#self.sent + 1] = command
    self.generated = command
    return true
  end
  function adapter:clearGenerated() self.generated = nil end
  function adapter:schedule(delay, callback)
    -- The fake deliberately reuses the same ID for every timer.
    eq(next(self.timers), nil)
    self.generation = self.generation + 1
    self.timers[1] = {delay = delay, callback = callback}
    return 1
  end
  function adapter:cancelTimer(id)
    assert(self.timers[id])
    self.timers[id] = nil
    return true
  end
  function adapter:fire()
    local timer = assert(self.timers[1])
    self.timers[1] = nil
    return timer.callback()
  end
  local walker = Walker.new(adapter, function(kind, message, isError)
    adapter.statuses[#adapter.statuses + 1] = {kind, message, isError}
  end, 7)
  return walker, adapter
end

local function route()
  return {rooms = {"1", 2, 3}, commands = {"north", "Go Gate"}}
end

local movementLimit = "You cannot move more than 5 UDs per turn!"

local function lastStatus(adapter, kind, message, isError)
  local entry = assert(adapter.statuses[#adapter.statuses])
  eq(entry[1], kind)
  if message then eq(entry[2], message) end
  eq(entry[3], isError == true)
end

local function stopped(walker, adapter)
  eq(walker:active(), false)
  eq(walker.origin, nil)
  eq(walker.expected, nil)
  eq(walker.index, nil)
  eq(walker.destination, nil)
  eq(walker.waiting_roundtime, nil)
  eq(walker.timeout, nil)
  eq(walker.retried_step, nil)
  eq(walker.backing_off, nil)
  eq(walker.sent_command, nil)
  eq(adapter.generated, nil)
end

local function interrupted(walker, adapter, reason, from, command, destination)
  stopped(walker, adapter)
  local record = assert(walker.last_interruption)
  eq(record.reason, reason)
  eq(record.from, from)
  eq(record.command, command)
  eq(record.destination, destination)
  lastStatus(adapter, "stopped", "Walk stopped: " .. reason .. " (destination " .. destination .. ")", true)
end

test("chart walker snapshots and checks every native edge before sending and again at send time", function()
  local walker, adapter = fixture()
  local input = route()
  assert(walker:start(input, "3"))
  eq(walker.route.rooms[1], 1)
  eq(walker.destination, 3)
  eq(walker.origin, 1)
  eq(walker.expected, 2)
  eq(walker.index, 1)
  eq(adapter.timers[1].delay, 7)
  eq(#adapter.checked, 3)
  eq(adapter.checked[1][1], 1)
  eq(adapter.checked[1][2], 2)
  eq(adapter.checked[1][3], "north")
  eq(adapter.checked[2][3], "Go Gate")
  eq(adapter.checked[3][3], "north")
  eq(adapter.sent[1], "n")
  lastStatus(adapter, "walking", "Walking to 3")

  input.rooms[3], input.commands[2] = 7, "pull lever"
  local deadline = adapter.timers[1].callback
  assert(walker:onRoom("1"))
  eq(adapter.timers[1].callback, deadline)
  assert(walker:onRoom(2))
  eq(walker.origin, 2)
  eq(walker.expected, nil)
  eq(walker.index, 2)
  eq(walker.timeout, nil)
  eq(adapter.generated, nil)
  eq(#adapter.sent, 1)
  eq(#adapter.checked, 3)
  eq(adapter.timers[1].delay, 0.20)
  assert(walker:onRoom("2"))
  assert(adapter:fire())
  eq(adapter.checked[4][1], 2)
  eq(adapter.checked[4][2], 3)
  eq(adapter.checked[4][3], "Go Gate")
  eq(adapter.sent[2], "Go Gate")
  assert(walker:onRoom("3"))
  stopped(walker, adapter)
  eq(next(adapter.timers), nil)
  lastStatus(adapter, "arrived", "Arrived at 3")
end)

test("chart walker handles inline GMCP from send without sending the next movement inline", function()
  local walker, adapter = fixture()
  local record = adapter.sendCommand
  function adapter:sendCommand(command, generated)
    assert(record(self, command, generated))
    assert(walker:onManualMovement(command, true))
    local sent = #self.sent
    assert(walker:onRoom(sent + 1))
    eq(#self.sent, sent)
    return true
  end
  assert(walker:start(route()))
  eq(#adapter.sent, 1)
  eq(walker.index, 2)
  assert(adapter:fire())
  eq(#adapter.sent, 2)
  stopped(walker, adapter)
  eq(next(adapter.timers), nil)
  lastStatus(adapter, "arrived")
end)

test("chart walker pauses for late roundtime and restarts its settle window after readiness", function()
  local walker, adapter = fixture()
  assert(walker:start(route()))
  assert(walker:onRoom(2))
  local staleSettle = adapter.timers[1].callback
  assert(walker:onRoundtime(4))
  eq(walker.waiting_roundtime, true)
  lastStatus(adapter, "paused", "Walk paused for roundtime 4")
  eq(next(adapter.timers), nil)
  assert(walker:onRoundtime(0.5))
  assert(walker:onRoundtime(nil))
  assert(walker:onRoom(2))
  staleSettle()
  eq(#adapter.sent, 1)

  assert(walker:onRoundtime(0))
  eq(walker.waiting_roundtime, nil)
  local settle = adapter.timers[1].callback
  assert(walker:onRoundtime(0))
  staleSettle()
  eq(adapter.timers[1].callback, settle)
  eq(#adapter.sent, 1)
  assert(adapter:fire())
  eq(#adapter.sent, 2)
  assert(walker:onRoom(3))
end)

test("chart walker waits for initial roundtime and never accepts a room for an unsent step", function()
  local walker, adapter = fixture()
  assert(walker:onRoundtime(3))
  assert(walker:start(route()))
  lastStatus(adapter, "paused")
  assert(walker:onRoom(1))
  eq(next(adapter.timers), nil)
  eq(#adapter.sent, 0)
  assert(walker:onRoundtime(0))
  eq(walker.expected, nil)
  local ok, err = walker:onRoom(2)
  eq(ok, nil)
  eq(err, "unexpected room 2")
  stopped(walker, adapter)
  lastStatus(adapter, "stopped", "Walk stopped: unexpected room 2", true)
end)

test("chart walker keeps the acknowledgement deadline until arrival even if roundtime comes first", function()
  local walker, adapter = fixture()
  assert(walker:start(route()))
  local deadline = adapter.timers[1].callback
  assert(walker:onRoundtime(3))
  eq(walker.expected, 2)
  eq(adapter.timers[1].callback, deadline)
  assert(walker:onRoom(2))
  eq(walker.waiting_roundtime, true)
  eq(next(adapter.timers), nil)
  deadline()
  eq(walker:active(), true)
  lastStatus(adapter, "paused")
  assert(walker:onRoundtime(0))
  assert(adapter:fire())
  assert(walker:onRoom(3))
  lastStatus(adapter, "arrived")
end)

test("chart walker checks the entire route up front and stops if a later edge disappears", function()
  local walker, adapter = fixture()
  adapter.removedTo = 3
  local ok, err = walker:start(route())
  eq(ok, nil)
  eq(err, "stored exit was removed")
  eq(#adapter.sent, 0)
  lastStatus(adapter, "error", err, true)
  adapter.removedTo = nil
  assert(walker:start(route()))
  assert(walker:onRoom(2))
  adapter.removedTo = 3
  ok, err = adapter:fire()
  eq(ok, nil)
  eq(err, "stored exit was removed")
  eq(#adapter.sent, 1)
  stopped(walker, adapter)
  lastStatus(adapter, "stopped", "Walk stopped: " .. err, true)
end)

test("chart walker rejects malformed, sparse, chained, and self-edge routes", function()
  local walker, adapter = fixture()
  for _, input in ipairs({
    {rooms = {1, [3] = 3}, commands = {"n"}},
    {rooms = {1, 2, 3}, commands = {"n", [3] = "e"}},
    {rooms = {1, 2}, commands = {"n", extra = "e"}},
    {rooms = {1}, commands = {}},
    {rooms = {1, 2.5}, commands = {"n"}},
    {rooms = {1, math.huge}, commands = {"n"}},
    {rooms = {1, 1}, commands = {"n"}},
    {rooms = {1, 2}, commands = {true}},
    {rooms = {1, 2}, commands = {" "}},
    {rooms = {1, 2}, commands = {"north;east"}},
    {rooms = {1, 2}, commands = {"go gate\r\nnorth"}},
    {rooms = {1, 2}, commands = {"Open door"}},
    {rooms = {1, 2}, commands = {"fall"}},
    {rooms = {1, 2}, commands = {"say open"}},
    {rooms = {1, 2}, commands = {"unlock gate"}},
    {rooms = {1, 2}, commands = {"use brass key"}},
    {rooms = {1, 2}, commands = {"turn key in lock"}},
  }) do
    local ok, err = walker:start(input)
    eq(ok, nil)
    lastStatus(adapter, "error", assert(err), true)
  end
  eq(walker:start(route(), 7), nil)
  eq(#adapter.checked, 0)
  eq(#adapter.sent, 0)
  eq(next(adapter.timers), nil)
  stopped(walker, adapter)
end)

test("chart walker stops on a confirmed failure line without resending or guessing", function()
  for _, failure in ipairs({
    {"\27[31m[1] 20/20 HP, 10/10 FTG > You cannot go that way.\27[0m", "You cannot go that way."},
    {"> There is no gate here.", "There is no gate here."},
    {"You cannot move more than 6 UDs per turn!", "You cannot move more than 6 UDs per turn!"},
  }) do
    local walker, adapter = fixture()
    assert(walker:start({rooms = {1, 2}, commands = {"Go Gate"}}))
    assert(walker:onLine('Scout says, "You cannot go that way."'))
    assert(walker:onLine("Please wait a moment."))
    eq(walker:active(), true)
    eq(walker:onLine(failure[1]), nil)
    interrupted(walker, adapter, failure[2], 1, "Go Gate", 2)
    eq(next(adapter.timers), nil)
    assert(walker:onRoundtime(0))
    assert(walker:onRoom(2))
    eq(#adapter.sent, 1)
  end
end)

test("chart walker stops at a blocked special exit with its actual step and final destination", function()
  for _, reason in ipairs({
    "The door is closed.", "That gate is locked!", "The black iron gate is shut.",
    "The wooden door appears to be locked.", "There is no door here.",
    "You must open the gate first.", "You cannot go through a closed door.",
    "You need a key to open the gate.", "Your way is blocked.",
    "You can't go through the closed gate.", "A locked gate blocks your way.",
    "There is no iron gate here.", "You need to unlock it first.", "It's closed!",
    "You cannot move more than 5 UDs per turn.",
  }) do
    local walker, adapter = fixture()
    assert(walker:start({rooms = {1, 2, 3, 4}, commands = {"north", "Go Gate", "east"}}))
    assert(walker:onRoom(2))
    assert(walker:onLine(reason)) -- no outstanding step during settle
    assert(adapter:fire())
    for _, line in ipairs({
      'Scout says, "The gate is closed."', "A closed iron gate is here.",
      "The gate is locked behind you.", "The door is open.", "The chest is locked.",
    }) do
      assert(walker:onLine(line))
    end
    local stale = adapter.timers[1].callback
    local ok, err = walker:onLine("\27[33m[1] 20/20 HP, 10/10 FTG > " .. reason .. "\27[0m", true)
    eq(ok, nil)
    eq(err, reason)
    interrupted(walker, adapter, reason, 2, "Go Gate", 4)
    eq(next(adapter.timers), nil)
    stale()
    assert(walker:onWrongDirection())
    assert(walker:onRoom(3))
    interrupted(walker, adapter, reason, 2, "Go Gate", 4)
    eq(#adapter.sent, 2)
  end
end)

test("chart walker publishes the interruption before status and clears it on cancellation or a new walk", function()
  local walker, adapter = fixture()
  local observed, report = nil, walker.onStatus
  walker.onStatus = function(kind, ...)
    if kind == "stopped" then observed = walker.last_interruption end
    report(kind, ...)
  end
  assert(walker:start(route()))
  local stale = adapter.timers[1].callback
  eq(walker:onWrongDirection(), nil)
  interrupted(walker, adapter, "wrong direction", 1, "n", 3)
  eq(observed, walker.last_interruption)
  assert(walker:start(route()))
  eq(walker.last_interruption, nil)
  stale()
  eq(walker.expected, 2)
  eq(adapter:fire(), nil)
  interrupted(walker, adapter, "movement timed out", 1, "n", 3)
  assert(walker:stop("requested"))
  eq(walker.last_interruption, nil)
  assert(walker:start(route()))
  eq(walker:onLine("The door is closed."), nil)
  assert(walker:onManualMovement("s", false))
  eq(walker.last_interruption, nil)
  eq(#adapter.sent, 3)
end)

test("chart walker backs off after a retired movement-limit rejection and waits for exact arrival", function()
  local walker, adapter = fixture()
  assert(walker:start(route()))
  local rejectedDeadline = adapter.timers[1].callback
  assert(walker:onLine("\27[31m[1] 20/20 HP, 10/10 FTG > " .. movementLimit .. "\27[0m", true))
  eq(walker.last_interruption, nil)
  lastStatus(adapter, "paused", "Walk paused after movement limit")
  eq(walker.expected, nil)
  eq(walker.origin, 1)
  eq(walker.index, 1)
  eq(adapter.generated, nil)
  eq(adapter.timers[1].delay, 2)

  local backoff = adapter.timers[1].callback
  rejectedDeadline()
  assert(walker:onLine(movementLimit, true))
  assert(walker:onRoom(1))
  assert(walker:onRoundtime(3))
  assert(walker:onRoundtime(0))
  eq(adapter.timers[1].callback, backoff)
  eq(#adapter.sent, 1)
  assert(walker:onRoundtime(3))
  assert(adapter:fire())
  eq(walker.waiting_roundtime, true)
  eq(next(adapter.timers), nil)
  eq(#adapter.sent, 1)

  assert(walker:onRoundtime(0))
  eq(adapter.timers[1].delay, 0.20)
  assert(adapter:fire())
  eq(adapter.checked[4][2], 2)
  eq(adapter.sent[2], "n")
  eq(walker.expected, 2)
  eq(adapter.timers[1].delay, 7)
  assert(walker:onRoom(1))
  eq(#adapter.sent, 2)
  assert(walker:onRoom(2))
  eq(#adapter.sent, 2)
  assert(adapter:fire())
  eq(adapter.sent[3], "Go Gate")

  -- A confirmed arrival gives the next edge its own single retry.
  assert(walker:onLine(movementLimit, true))
  assert(adapter:fire())
  eq(adapter.sent[4], "Go Gate")
  assert(walker:onRoom(3))
  stopped(walker, adapter)
  lastStatus(adapter, "arrived", "Arrived at 3")
end)

test("chart walker stops after a second movement-limit rejection or without confirmation of retirement", function()
  for _, retired in ipairs({false, true}) do
    local walker, adapter = fixture()
    assert(walker:start(route()))
    if retired then
      assert(walker:onLine(movementLimit, true))
      assert(adapter:fire())
    end
    local ok, err = walker:onLine(movementLimit, retired)
    eq(ok, nil)
    eq(err, movementLimit)
    interrupted(walker, adapter, movementLimit, 1, "n", 3)
    assert(walker:onRoundtime(0))
    assert(walker:onRoom(2))
    eq(next(adapter.timers), nil)
    eq(#adapter.sent, retired and 2 or 1)
  end
end)

test("chart walker cancels the retry for any room change during backoff or an unconfirmed edge at send time", function()
  local walker, adapter = fixture()
  assert(walker:start(route()))
  assert(walker:onLine(movementLimit, true))
  local backoff = adapter.timers[1].callback
  -- Even the original destination is unexpected while no send is outstanding.
  eq(walker:onRoom(2), nil)
  lastStatus(adapter, "stopped", "Walk stopped: unexpected room 2", true)
  backoff()
  eq(#adapter.sent, 1)
  stopped(walker, adapter)

  walker, adapter = fixture()
  assert(walker:start(route()))
  assert(walker:onLine(movementLimit, true))
  adapter.removedTo = 2
  eq(adapter:fire(), nil)
  lastStatus(adapter, "stopped", "Walk stopped: stored exit was removed", true)
  eq(#adapter.sent, 1)
  eq(next(adapter.timers), nil)
  stopped(walker, adapter)
end)

test("chart walker cancels a deferred retry on a second distinct block even with a recycled timer ID", function()
  local walker, adapter = fixture()
  assert(walker:start(route()))
  assert(walker:onLine(movementLimit, true))
  local retry = adapter.timers[1].callback
  eq(walker:onLine("The gate is locked!", true), nil)
  interrupted(walker, adapter, "The gate is locked!", 1, "n", 3)
  eq(next(adapter.timers), nil)
  assert(walker:start({rooms = {1, 8}, commands = {"w"}}))
  retry()
  eq(#adapter.sent, 2)
  eq(walker.expected, 8)
  assert(walker:onRoom(8))
  eq(walker.last_interruption, nil)
end)

test("chart walker gives neither a timeout nor a generic block a retry", function()
  local walker, adapter = fixture()
  assert(walker:start(route()))
  local block = "The guard blocks you from leaving!"
  eq(walker:onLine(block, true), nil)
  interrupted(walker, adapter, block, 1, "n", 3)
  eq(next(adapter.timers), nil)
  eq(#adapter.sent, 1)

  assert(walker:start(route()))
  assert(walker:onLine(movementLimit, true))
  assert(adapter:fire())
  eq(adapter:fire(), nil)
  interrupted(walker, adapter, "movement timed out", 1, "n", 3)
  assert(walker:onLine(movementLimit, true))
  assert(walker:onRoom(2))
  assert(walker:onRoundtime(0))
  eq(next(adapter.timers), nil)
  eq(#adapter.sent, 3)
  stopped(walker, adapter)
end)

test("chart walker stops on unexpected room or manual movement without recording a block", function()
  local cases = {
    {function(walker) walker:onRoom(99) end, "unexpected room 99", true},
    {function(walker) walker:onRoom(nil) end, "unexpected room nil", true},
    {function(walker) walker:onManualMovement("south", false) end, "manual movement", false},
  }
  for _, case in ipairs(cases) do
    local walker, adapter = fixture()
    assert(walker:start(route()))
    assert(walker:onManualMovement("n", true))
    eq(#adapter.sent, 1)
    case[1](walker, adapter)
    stopped(walker, adapter)
    eq(walker.last_interruption, nil)
    eq(next(adapter.timers), nil)
    lastStatus(adapter, "stopped", "Walk stopped: " .. case[2], case[3])
  end
end)

test("chart walker invalidates both timer types across stop and restart with recycled IDs", function()
  local walker, adapter = fixture()
  assert(walker:start(route()))
  local oldDeadline = adapter.timers[1].callback
  assert(walker:onRoom(2))
  local oldSettle = adapter.timers[1].callback
  assert(walker:stop("requested"))
  assert(walker:start({rooms = {2, 4}, commands = {"e"}}))
  local newDeadline = adapter.timers[1].callback
  oldDeadline()
  oldSettle()
  eq(#adapter.sent, 2)
  eq(walker.expected, 4)
  eq(adapter.timers[1].callback, newDeadline)
  assert(walker:shutdown())
  newDeadline()
  stopped(walker, adapter)
  eq(next(adapter.timers), nil)
  lastStatus(adapter, "stopped", "Walk stopped: shutdown")
  eq(walker:start(route()), nil)
end)

test("chart walker rejects a new route while a step awaits acknowledgement", function()
  local walker, adapter = fixture()
  assert(walker:start(route()))
  local oldDeadline = adapter.timers[1].callback
  eq(walker:start({rooms = {1, 4}, commands = {"e"}}), nil)
  eq(#adapter.sent, 1)
  eq(walker.expected, 2)
  eq(adapter.timers[1].callback, oldDeadline)
  assert(walker:onRoom(2))
  local oldSettle = adapter.timers[1].callback
  assert(walker:start({rooms = {2, 4}, commands = {"e"}}))
  oldSettle()
  eq(#adapter.sent, 2)
  eq(walker.expected, 4)
  assert(walker:onRoom(4))
end)

test("chart walker contains adapter faults and disarms stale timers even when cancellation fails", function()
  local walker, adapter = fixture()
  function adapter:sendCommand() error("send exploded") end
  local ok, err = walker:start(route())
  eq(ok, nil)
  assert(err:find("send exploded", 1, true))
  stopped(walker, adapter)
  eq(next(adapter.timers), nil)
  lastStatus(adapter, "stopped", "Walk stopped: " .. err, true)

  walker, adapter = fixture()
  function adapter:cancelTimer(id)
    self.stale = self.timers[id].callback
    self.stale()
    return false, "could not cancel"
  end
  assert(walker:start(route()))
  ok, err = walker:onRoom(2)
  eq(ok, nil)
  eq(err, "could not cancel")
  stopped(walker, adapter)
  adapter.stale()
  eq(#adapter.sent, 1)
  eq(#adapter.statuses, 2)
end)

test("chart walker never sends without a live asynchronous deadline or a safe stored command", function()
  for _, mode in ipairs({"no timer", "inline timer", "unsafe command", "validator threw"}) do
    local walker, adapter = fixture()
    if mode == "no timer" then
      function adapter:schedule() return nil, "no timer" end
    elseif mode == "inline timer" then
      local schedule = adapter.schedule
      function adapter:schedule(delay, callback)
        local id = schedule(self, delay, callback)
        callback()
        return id
      end
    else
      local validate = adapter.validateStep
      function adapter:validateStep(...)
        if self.generation > 0 then
          if mode == "validator threw" then error("validator threw") end
          return true, "go gate\nnorth"
        end
        return validate(self, ...)
      end
    end
    local ok, err = walker:start(route())
    eq(ok, nil)
    assert(type(err) == "string")
    eq(#adapter.sent, 0)
    eq(next(adapter.timers), nil)
    stopped(walker, adapter)
    lastStatus(adapter, "stopped", "Walk stopped: " .. err, true)
  end
end)

test("chart walker benchmark completes 500 steps with one live timer and two checks per edge", function()
  local walker, adapter = fixture()
  local steps = 500
  local path = {rooms = {1}, commands = {}}
  for step = 1, steps do
    path.rooms[step + 1], path.commands[step] = step + 1, "north"
  end
  assert(walker:start(path))
  for step = 1, steps do
    assert(walker:onRoom(step)) -- duplicate origin
    eq(#adapter.sent, step)
    eq(walker.expected, step + 1)
    assert(walker:onRoom(step + 1))
    eq(#adapter.sent, step)
    if step < steps then assert(adapter:fire()) end
  end
  eq(#adapter.checked, 2 * steps)
  eq(adapter.generation, 2 * steps - 1)
  eq(next(adapter.timers), nil)
  stopped(walker, adapter)
  lastStatus(adapter, "arrived", "Arrived at 501")
end)
