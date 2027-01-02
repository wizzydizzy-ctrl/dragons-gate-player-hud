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
    "The portal denies you entrance.",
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

test("standing is manual and requires confirmation, not queued commands or quoted text", function()
  local w,a=fixture()
  assert(w:start(route()))
  eq(w:onLine("You must stand up first!",true),nil)
  local b=assert(w.last_interruption)
  eq(b.requirement,"stand"); eq(b.destination,3)
  assert(w:onManualMovement("stand",false))
  assert(w:onLine('Someone says, "You stand up."'))
  eq(w:start(route()),nil); eq(#a.sent,1); eq(next(a.timers),nil)
  assert(w:onLine("[0] 20/20 HP, 2/10 FTG > You stand up."))
  eq(b.requirement,nil); eq(#a.sent,1); eq(w:active(),false)
  assert(w:start(route())); eq(a.sent[2],"n")
end)

test("swimming preserves the verb and a refusal never falls back to an ordinary move", function()
  local w,a=fixture()
  function a:validateStep() return true,"se" end
  assert(w:start({rooms={11,12},commands={"swim southeast"}}))
  eq(a.sent[1],"swim southeast")
  eq(w:onLine("You cannot swim in that direction!",true),nil)
  eq(w.last_interruption.requirement,"swim")
  eq(next(a.timers),nil); eq(#a.sent,1)
  assert(w:onManualMovement("swim se",false))
  assert(w.last_interruption.awaiting_room)
  assert(w:onRoom(12)); eq(w.last_interruption,nil); eq(#a.sent,1)
end)

test("manual barrier resolution keeps the goal, never opens doors or resumes from stale rooms", function()
  local w,a=fixture()
  function a:confirmedRoom() return self.room end
  a.room=1
  assert(w:start({rooms={1,2,3},commands={"go 2 door","south"}}))
  eq(w:onLine("It's closed!"),nil)
  local b=assert(w.last_interruption)
  for _,cmd in ipairs({"open 2 door","unlock 2 door","open 2 door","go 2 door"}) do
    assert(w:onManualMovement(cmd,false)); eq(w.last_interruption,b)
  end
  eq(b.command,"go 2 door"); eq(b.destination,3)
  eq(w:start(route()),nil); eq(#a.sent,1)
  a.room=2; assert(w:onRoom(2))
  eq(w.last_interruption,b); eq(b.awaiting_room,nil); eq(#a.sent,1)
  assert(w:start({rooms={2,3},commands={"south"}}))
  eq(a.sent[2],"south"); eq(w.last_interruption,nil)
  assert(w:onRoom(3)); lastStatus(a,"arrived"); eq(next(a.timers),nil)
end)

test("late room confirmation after timeout clears the hold but never fires the abandoned step", function()
  for _,room in ipairs({1,2,3,99}) do
    local w,a=fixture()
    assert(w:start(route()))
    local old=a.timers[1].callback
    eq(a:fire(),nil); assert(w.last_interruption.awaiting_room)
    eq(w:start(route()),nil); eq(#a.sent,1)
    assert(w:onRoom(room)); old(); assert(w:onRoundtime(0))
    eq(w:active(),false); eq(next(a.timers),nil); eq(#a.sent,1)
    if room==3 then eq(w.last_interruption,nil)
    else eq(w.last_interruption.destination,3); eq(w.last_interruption.awaiting_room,nil) end
  end
end)

test("turn backoff rechecks current location, passage spelling and all cancellation paths", function()
  for _,event in ipairs({"manual","shutdown","switched","wrong","moved","unknown","changed","cancel"}) do
    local w,a=fixture()
    a.room=1
    function a:confirmedRoom() return self.room end
    function a:validateStep() return true,self.changed and "go door" or "go 2 door" end
    assert(w:start({rooms={1,2},commands={"go 2 door"}}))
    assert(w:onLine(movementLimit,true))
    local late=a.timers[1].callback
    if event=="manual" then w:onManualMovement("north",false)
    elseif event=="shutdown" then w:shutdown()
    elseif event=="switched" then w:stop("map changed")
    elseif event=="wrong" then w:onWrongDirection()
    elseif event=="cancel" then w:stop("requested")
    else
      if event=="moved" then a.room=2 elseif event=="unknown" then a.room=nil else a.changed=true end
      eq(a:fire(),nil)
    end
    late(); assert(w:onRoom(2)); assert(w:onRoundtime(0))
    eq(#a.sent,1); eq(next(a.timers),nil); eq(w:active(),false)
  end
end)

test("an absent numbered passage only interrupts the matching travel step",function()
  local w,a=fixture()
  assert(w:start({rooms={1047,1093},commands={"go 2nd lake"}}))
  assert(w:onLine("There is no one here."))
  assert(w:onLine("There is no 3rd lake here."))
  assert(w:active())
  eq(w:onLine("There is no 2nd lake here."),nil)
  eq(w.last_interruption.command,"go 2nd lake"); eq(#a.sent,1)
end)

test("a late blocked reply while waiting out a turn cancels the single retry",function()
  local w,a=fixture()
  assert(w:start(route())); assert(w:onLine(movementLimit,true)); assert(w:onRoundtime(4))
  assert(a:fire()); assert(w.waiting_roundtime)
  eq(w:onLine("You must stand up first!"),nil)
  assert(w:onRoundtime(0)); assert(w:onRoom(2))
  eq(next(a.timers),nil); eq(#a.sent,1); eq(w.last_interruption.requirement,"stand")
end)

local missingPassage = "I don't see what you are referring to."

local function passageWalk(command, second, rooms)
  local w,a = fixture()
  rooms = rooms or (second and {1,2,3} or {1,2})
  a.room = rooms[1]
  function a:confirmedRoom() return self.room end
  assert(w:start({rooms=rooms,commands={command,second}}))
  eq(a.sent[1],command)
  return w,a
end

local deepWater = "You are in deep water!  Use the swimming command to move around!"

test("swimming requests retry only the current direction, including consecutive lake rooms",function()
  for _,line in ipairs({deepWater, "[123] 99/100 hp, 44/55 ftg >\27[36mYou are in deep water! Use the swimming command to move around!\27[0m",
      "You must swim.", "You need to swim!", "You must swim in that direction.",
      "You must swim to go that way.", "You must swim to go in that direction."}) do
    local w,a=fixture()
    a.room=11
    function a:confirmedRoom() return self.room end
    local route={rooms={11,12,13,14},commands={"southwest","s","w"}}
    assert(w:start(route))
    local stale=a.timers[1].callback
    assert(w:onLine(line,false,"sw"))
    eq(w.expected,nil); eq(w.index,1); eq(w.destination,14); eq(a.generated,nil)
    eq(route.commands[1],"southwest")
    stale(); assert(w:onLine(line,false,nil)); eq(#a.sent,1)
    assert(a:fire()); eq(a.sent[2],"swim sw"); eq(w.expected,12)
    assert(w:onLine("You are swimming quite uncomfortably!"))
    eq(w.index,1); eq(#a.sent,2)
    a.room=12; assert(w:onRoom(12))
    assert(w:onRoundtime(6)); eq(next(a.timers),nil)
    assert(w:onRoundtime(0)); assert(a:fire()); eq(a.sent[3],"s")
    assert(w:onLine(deepWater,false,"s")); assert(a:fire()); eq(a.sent[4],"swim s")
    a.room=13; assert(w:onRoom(13)); assert(a:fire()); eq(a.sent[5],"w")
    a.room=14; assert(w:onRoom(14)); lastStatus(a,"arrived","Arrived at 14")
    eq(#a.sent,5); eq(next(a.timers),nil)
  end
end)

test("swim retries require one matching plain direction and never loop or search for compass words",function()
  for _,case in ipairs({{"go lake","go lake"},{"swim sw","swim sw"},{"sw","swim sw"},
      {"sw","s"},{"sw",nil},{"sw","sw","You cannot swim in that direction."},
      {"sw","sw","The water here is too shallow to swim in."}}) do
    local w,a=passageWalk(case[1])
    eq(w:onLine(case[3] or deepWater,false,case[2]),nil)
    eq(#a.sent,1); eq(w:active(),false); eq(next(a.timers),nil)
  end
  for _,line in ipairs({deepWater,"You cannot swim in that direction.",missingPassage}) do
    local w,a=passageWalk("sw")
    assert(w:onLine('Someone says, "'..deepWater..'"',false,"sw")); eq(w.expected,2)
    assert(w:onLine("You are treading water quite comfortably!",false,"sw")); eq(w.expected,2)
    assert(w:onLine(deepWater,false,"sw")); assert(a:fire())
    eq(w:onLine(line,false,"swim sw"),nil)
    eq(w:active(),false); eq(#a.sent,2); eq(next(a.timers),nil)
  end
end)

test("a pending swim checks roundtime, cancellation, location and the stored exit before sending",function()
  for _,event in ipairs({"manual","stop","shutdown","moved","removed","wrong","delay"}) do
    local w,a=passageWalk("se")
    assert(w:onLine(deepWater,false,"se"))
    local stale=a.timers[1].callback
    if event=="manual" then w:onManualMovement("w",false)
    elseif event=="stop" then w:stop("requested")
    elseif event=="shutdown" then w:shutdown()
    elseif event=="wrong" then w:onWrongDirection()
    elseif event=="delay" then w:onRoundtime(5)
    else
      if event=="moved" then a.room=99 else a.removedTo=2 end
      eq(a:fire(),nil)
    end
    stale(); eq(#a.sent,1); eq(next(a.timers),nil)
    if event=="delay" then
      assert(w:onRoundtime(0)); assert(a:fire()); eq(a.sent[2],"swim se")
    else eq(w:active(),false) end
  end
end)

local function beginSearch(w,a,command,noun)
  local count = #a.sent
  local old = assert(a.timers[1]).callback
  w:onLine(missingPassage,false,command)
  eq(#a.sent,count)
  assert(a.timers[1],"missing passage should schedule a search")
  eq(a.timers[1].delay,0.20)
  old() -- expired movement deadline, same timer ID
  a:fire()
  eq(#a.sent,count+1)
  eq(a.sent[count+1],"search room for "..noun)
end

local function searchResult(w,a,result)
  local count = #a.sent
  w:onLine("You search the area thoroughly.")
  w:onLine(result)
  w:onLine("[5 sec. delay]")
  eq(#a.sent,count)
end

local function readyAfterSearch(w,a)
  local count = #a.sent
  w:onRoundtime(0)
  eq(#a.sent,count) -- readiness alone must not issue a movement or search
  if a.timers[1] then a:fire() end
end

test("hidden passage search waits for delay clearance and retries the exact verified step",function()
  for _,sample in ipairs({
    {"go shaft","shaft","  You find a dark shaft."},
    {"go 2nd door","door","  You find a wooden door."},
  }) do
    local command,noun,found = unpack(sample)
    local w,a = passageWalk(command)
    beginSearch(w,a,command,noun)
    local checked = #a.checked
    searchResult(w,a,found)
    w:onRoundtime(3)
    eq(#a.sent,2)
    readyAfterSearch(w,a)
    eq(#a.sent,3); eq(a.sent[3],command); eq(w.expected,2)
    assert(#a.checked>checked,"recheck the edge after finding the passage")
    eq(a.checked[#a.checked][3],command)
    a.room=2; w:onRoom(2)
    stopped(w,a); lastStatus(a,"arrived"); eq(next(a.timers),nil)
  end
end)

local overgrown = "  You find an overgrown path."

test("overgrown path on the third search confirms only the current crossing in either direction",function()
  for _,rooms in ipairs({{8454,8455,42},{8455,8454,42}}) do
    local w,a=passageWalk("go overgrown","n",rooms)
    beginSearch(w,a,"go overgrown","overgrown")
    for i=1,2 do
      searchResult(w,a,"You find nothing of interest.")
      readyAfterSearch(w,a)
      eq(a.sent[i+2],"search room for overgrown")
    end
    searchResult(w,a,overgrown)
    assert(a.timers[1] and a.timers[1].delay>=5)
    w:onRoundtime(6); a:fire()
    eq(#a.sent,4); eq(w.waiting_roundtime,true)
    readyAfterSearch(w,a)
    eq(#a.sent,5); eq(a.sent[5],"go overgrown"); eq(w.expected,rooms[2])
    w:onRoom(rooms[1]); eq(#a.sent,5)
    a.room=rooms[2]; w:onRoom(a.room); a:fire()
    eq(#a.sent,6); eq(a.sent[6],"n"); eq(w.expected,42)
    a.room=42; w:onRoom(42); stopped(w,a); lastStatus(a,"arrived")
  end
end)

test("overgrown path discovery cannot authorize other objects, commands or edges",function()
  for _,sample in ipairs({
    {8454,8455,"go overgrown","You find an overgrown tree."},
    {8454,8455,"go overgrown","You find an overgrown path key."},
    {8454,8455,"go overgrown",'Scout says, "You find an overgrown path."'},
    {8454,8455,"go 2nd overgrown",overgrown},
    {8454,8455,"enter overgrown",overgrown},
    {8454,99,"go overgrown",overgrown},
    {1,2,"go overgrown",overgrown},
  }) do
    local from,to,cmd,line=unpack(sample)
    local w,a=passageWalk(cmd,nil,{from,to})
    beginSearch(w,a,cmd,"overgrown")
    for i=1,5 do searchResult(w,a,line); readyAfterSearch(w,a) end
    eq(#a.sent,6); eq(a.sent[6],"search room for overgrown")
    stopped(w,a); eq(next(a.timers),nil); eq(w.last_interruption.requirement,"search")
  end
end)

local function failedPassage()
  local w,a=passageWalk("go arch","n")
  eq(w:onLine("You cannot go that way.",false,"go arch"),nil)
  stopped(w,a)
  return w,a
end

test("only a later walk uses the manually confirmed go alias for that exact failed step",function()
  local w,a=failedPassage()
  assert(w:onManualMovement("GO   ARCHWAY",false))
  a.room=2; w:onRoom(2)
  eq(w.last_interruption.destination,3); eq(#a.sent,1); eq(next(a.timers),nil)
  eq(w:preferredCommand(2,1,"go arch"),"go arch")
  eq(w:preferredCommand(1,3,"go arch"),"go arch")
  eq(w:preferredCommand(1,2,"go door"),"go door")
  w:onManualMovement("s",false); a.room=1; w:onRoom(1)
  assert(w:start({rooms={1,2},commands={"go arch"}}))
  eq(#a.sent,2); eq(a.sent[2],"go archway"); eq(w.expected,2)
  eq(w:onLine(missingPassage,false,"go archway"),nil)
  eq(w:preferredCommand(1,2,"go arch"),"go arch")
  eq(#a.sent,2); eq(next(a.timers),nil); stopped(w,a)
end)

test("a learned passage is forgotten after a timeout, wrong direction or map change",function()
  for _,mode in ipairs({"timeout","wrong","map"}) do
    local w,a=passageWalk("go arch")
    beginSearch(w,a,"go arch","arch")
    for i=1,5 do searchResult(w,a,"You find nothing."); readyAfterSearch(w,a) end
    eq(w.last_interruption.requirement,"search")
    w:onManualMovement("go archway",false); a.room=2; w:onRoom(2)
    eq(#a.sent,6); eq(w.last_interruption,nil)
    eq(w:preferredCommand(1,2,"go arch"),"go archway")
    if mode=="map" then w:stop("map changed")
    else
      a.room=1; assert(w:start({rooms={1,2},commands={"go arch"}}))
      local late=a.timers[1].callback
      if mode=="timeout" then a:fire() else w:onWrongDirection() end
      late(); eq(#a.sent,7); stopped(w,a)
    end
    eq(w:preferredCommand(1,2,"go arch"),"go arch")
  end
end)

test("manual alternatives require one safe move, a confirmed origin and the exact mapped arrival",function()
  for _,mode in ipairs({"generated","chain","verb","origin","other","goal","pending","unmapped",
      "changed","second","rejected","wrong","expired","stop","shutdown"}) do
    local w,a=failedPassage()
    local validate=a.validateStep
    local cmd=mode=="chain" and "go archway;n" or mode=="verb" and "climb archway" or "go archway"
    if mode=="origin" then a.room=99 end
    w:onManualMovement(cmd,mode=="generated")
    if mode=="unmapped" then a.removedTo=2
    elseif mode=="changed" then function a:validateStep() return true,"go door" end
    elseif mode=="second" then w:onManualMovement("go archway",false)
    elseif mode=="rejected" then w:onLine("There is no archway here.")
    elseif mode=="wrong" then w:onWrongDirection()
    elseif mode=="expired" then w.last_interruption.manual_at=os.time()-10
    elseif mode=="stop" then w:stop()
    elseif mode=="shutdown" then w:shutdown() end
    a.room=mode=="other" and 99 or mode=="goal" and 3 or 2
    if mode=="pending" then a.room=nil end
    w:onRoom(a.room or 2)
    if mode=="goal" or mode=="other" then lastStatus(a,"stopped","Walk canceled") end
    a.room=2; w:onRoom(2)
    a.removedTo,a.validateStep=nil,validate
    eq(w:preferredCommand(1,2,"go arch"),"go arch")
    eq(#a.sent,1); eq(next(a.timers),nil); stopped(w,a)
  end
end)

test("a learned go alias must still validate at send time and cannot authorize a missing route",function()
  local w,a=failedPassage()
  w:onManualMovement("go archway",false); a.room=2; w:onRoom(2)
  a.room=1; w:onRoom(1)
  local path={rooms={1,2},commands={"go arch"}}
  function a:validateStep(from,to,command)
    if command==self.removed then return nil,"missing passage" end
    return true
  end
  a.removed="go arch"; eq(w:start(path),nil)
  a.removed=nil; w:onRoundtime(3); assert(w:start(path))
  a.removed="go archway"; w:onRoundtime(0); a:fire()
  eq(#a.sent,1); eq(next(a.timers),nil); stopped(w,a)
end)

test("a search result timer alone cannot release movement before external roundtime clearance",function()
  local w,a = passageWalk("go shaft")
  beginSearch(w,a,"go shaft","shaft")
  searchResult(w,a,"  You find a dark shaft.")
  -- A walker can also defer arming its settle timer until readiness.
  -- Do not fire the seven-second unanswered-command watchdog here.
  if a.timers[1] and a.timers[1].delay<=5 then a:fire() end
  eq(#a.sent,2)
  w:onRoundtime(0)
  if #a.sent==2 and a.timers[1] then a:fire() end
  eq(#a.sent,3); eq(a.sent[3],"go shaft")
  a.room=2; w:onRoom(2); stopped(w,a)
end)

test("hidden passage search stops after five misses or unrelated finds without trying go again",function()
  for _,result in ipairs({"You find nothing.","  You find a dark tunnel."}) do
    local w,a = passageWalk("go shaft")
    beginSearch(w,a,"go shaft","shaft")
    for attempt=1,5 do
      eq(#a.sent,attempt+1); eq(a.sent[attempt+1],"search room for shaft")
      searchResult(w,a,result)
      readyAfterSearch(w,a)
    end
    eq(#a.sent,6); eq(next(a.timers),nil); stopped(w,a)
    eq(w.last_interruption.reason,"No shaft found after 5 searches")
    eq(w.last_interruption.confirmedFailure,true)
  end
end)

test("hidden passage search budget survives successful finds when the same go fails again",function()
  local w,a = passageWalk("go shaft")
  for attempt=1,5 do
    beginSearch(w,a,"go shaft","shaft")
    searchResult(w,a,"  You find a dark shaft.")
    readyAfterSearch(w,a)
    eq(#a.sent,attempt*2+1); eq(a.sent[#a.sent],"go shaft")
  end
  w:onLine(missingPassage,false,"go shaft")
  w:onRoundtime(0)
  eq(#a.sent,11); eq(next(a.timers),nil); stopped(w,a)
end)

test("a confirmed arrival gives the next hidden passage a separate search budget",function()
  local w,a = passageWalk("go shaft","go 2nd door")
  beginSearch(w,a,"go shaft","shaft")
  for attempt=1,4 do
    searchResult(w,a,"You find nothing."); readyAfterSearch(w,a)
    eq(a.sent[attempt+2],"search room for shaft")
  end
  searchResult(w,a,"  You find a dark shaft."); readyAfterSearch(w,a)
  eq(a.sent[7],"go shaft")
  a.room=2; w:onRoom(2); a:fire(); eq(a.sent[8],"go 2nd door")
  beginSearch(w,a,"go 2nd door","door")
  searchResult(w,a,"  You find a wooden door."); readyAfterSearch(w,a)
  eq(a.sent[10],"go 2nd door")
  a.room=3; w:onRoom(3); stopped(w,a); lastStatus(a,"arrived")
end)

test("only a matching mapper rejection for an outstanding go in a confirmed room can search",function()
  for _,mode in ipairs({"absent","different","no API","unknown","moved","quoted","wrong line","direction","arrived"}) do
    local command = mode=="direction" and "n" or "go shaft"
    local w,a = passageWalk(command)
    local line,missing = missingPassage,command
    if mode=="absent" then missing=nil
    elseif mode=="different" then missing="go 2nd door"
    elseif mode=="no API" then a.confirmedRoom=nil
    elseif mode=="unknown" then a.room=nil
    elseif mode=="moved" then a.room=9
    elseif mode=="quoted" then line='Someone says, "'..line..'"'
    elseif mode=="wrong line" then line="It's locked!"
    elseif mode=="arrived" then a.room=2; w:onRoom(2) end
    w:onLine(line,false,missing)
    if a.timers[1] then a:fire() end
    eq(#a.sent,1)
  end
end)

test("silent or incomplete search replies time out without another send",function()
  for _,mode in ipairs({"silent","header","delay only"}) do
    local w,a = passageWalk("go shaft")
    beginSearch(w,a,"go shaft","shaft")
    if mode=="header" then w:onLine("You search the area thoroughly.") end
    if mode=="delay only" then w:onLine("[5 sec. delay]") end
    w:onRoundtime(0)
    if a.timers[1] then a:fire() end
    eq(#a.sent,2); eq(next(a.timers),nil); stopped(w,a)
  end
end)

test("search and retry timers cannot send after cancellation, manual movement or a late room change",function()
  for _,phase in ipairs({"before search","searching","before retry"}) do
    for _,event in ipairs({"stop","manual","arrival","unexpected","shutdown"}) do
      local w,a = passageWalk("go shaft")
      if phase=="before search" then w:onLine(missingPassage,false,"go shaft")
      else
        beginSearch(w,a,"go shaft","shaft")
        if phase=="before retry" then
          searchResult(w,a,"  You find a dark shaft."); w:onRoundtime(0)
        end
      end
      local count,late = #a.sent,assert(a.timers[1],"no pending timer "..phase).callback
      if event=="stop" then w:stop("requested")
      elseif event=="manual" then w:onManualMovement("west",false)
      elseif event=="shutdown" then w:shutdown()
      else a.room=event=="arrival" and 2 or 9; w:onRoom(a.room) end
      late(); searchResult(w,a,"  You find a dark shaft."); w:onRoundtime(0)
      eq(#a.sent,count); eq(next(a.timers),nil); stopped(w,a)
    end
  end
end)

test("search timer and post-find retry both recheck location and the retry revalidates the edge",function()
  for _,when in ipairs({"before search","before retry"}) do
    for _,change in ipairs({"unknown","moved","removed","no API"}) do
      local w,a = passageWalk("go shaft")
      if when=="before search" then w:onLine(missingPassage,false,"go shaft")
      else
        beginSearch(w,a,"go shaft","shaft")
        searchResult(w,a,"  You find a dark shaft."); w:onRoundtime(0)
      end
      local count = #a.sent
      if change=="unknown" then a.room=nil
      elseif change=="no API" then a.confirmedRoom=nil
      elseif change=="moved" then a.room=9
      else a.removedTo=2 end
      assert(a.timers[1],"no pending timer "..when)
      a:fire()
      eq(#a.sent,count); stopped(w,a)
    end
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

test("hidden search requires the right noun and keeps waiting if roundtime outlasts the reported delay",function()
  for _,wrong in ipairs({"You find no shaft.","You find a shaft key.","You find a mineshaft.",'Wizzy says, "You find a shaft."'}) do
    local w,a=passageWalk("go shaft")
    beginSearch(w,a,"go shaft","shaft")
    searchResult(w,a,wrong)
    w:onRoundtime(6)
    a:fire()
    eq(#a.sent,2);eq(w.waiting_roundtime,true)
    readyAfterSearch(w,a)
    eq(a.sent[3],"search room for shaft")
    w:stop()
  end
end)
test("loss of consciousness or a lock cancels a pending hidden passage retry",function()
  for _,line in ipairs({"You lose consciousness.","It's locked!"}) do
    local w,a=passageWalk("go shaft")
    beginSearch(w,a,"go shaft","shaft")
    searchResult(w,a,"You find a dark shaft.")
    local stale=a.timers[1].callback
    w:onLine(line)
    stale(); w:onRoundtime(0)
    eq(#a.sent,2); eq(w:active(),false)
  end
end)

test("only a successful final command yields a destination, including after a previous timeout",function()
  local w,a=fixture()
  local function report(n) local _,_,dest=w:onRoom(n);return dest end
  assert(w:start(route(),3))
  eq(report(2),nil);assert(a:fire())
  a:fire();eq(w:active(),false)
  eq(report(3),nil)
  lastStatus(a,"arrived","Arrived at 3")
  assert(w:start(route(),3))
  eq(report(2),nil);assert(a:fire());eq(report(3),3)
  eq(report(3),nil)
end)

test("a successful search is remembered only after the matching room arrives",function()
  for _,to in ipairs({2,9}) do
    local w,a=passageWalk("go shaft")
    local count=0
    function a:rememberSearch(origin,target,cmd)
      count=count+1
      self.observed={origin,target,cmd}
    end
    beginSearch(w,a,"go shaft","shaft")
    searchResult(w,a,"  You find a dark shaft.")
    w:onRoundtime(3);readyAfterSearch(w,a)
    eq(count,0)
    a.room=to;w:onRoom(to)
    eq(count,to==2 and 1 or 0)
    if to==2 then eq(table.concat(a.observed,","),"1,2,go shaft") end
  end
end)
