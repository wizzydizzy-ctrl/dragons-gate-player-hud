local ChartMapper = require("world_mapper")
local Model = require("mapper_model")

local function info(id, exits, area, name)
  return {num=id, name=name or "Synthetic room " .. id, area=area or "test", exits=exits or {}}
end

local function fixture(submaps, options)
  local map = {rooms={}, links={}, specials={}, statuses={}, now=100}
  function map:roomRecord(id)
    return self.rooms[id] or {exists=false, placement_needed=true}
  end
  function map:effectivePartition(id)
    return assert(self.rooms[id].native_partition)
  end
  function map:roomsAt(partition, x, y, z, source)
    if self.occupancy_error then return nil, self.occupancy_error end
    local ids = {}
    local nativePartition = source and self:effectivePartition(source) or partition
    for id, room in pairs(self.rooms) do
      local p = room.coordinates
      if room.native_partition == nativePartition and p.x == x and p.y == y and p.z == z then
        ids[#ids + 1] = id
      end
    end
    return ids
  end
  function map:ensureRoom(room, coordinates, partition, source)
    local record = self.rooms[room.id]
    if record then
      assert(record.owned, "tried to modify a personal room")
      if not record.placement_needed then
        eq(coordinates, record.coordinates)
        eq(partition, record.partition)
        eq(source, nil)
        record.name = room.name
        return true
      end
    end
    self.rooms[room.id] = {
      exists=true, owned=true, coordinates=coordinates, partition=partition,
      native_partition=source and self:effectivePartition(source) or partition,
      game_area=room.area_key, name=room.name, stubs={}, source=source,
    }
    return true
  end
  function map:ensureStub(id, direction)
    assert(self.rooms[id].owned)
    self.rooms[id].stubs[direction] = true
    return true
  end
  function map:connect(from, to, direction, reverse)
    assert(self.rooms[from].owned and self.rooms[to].owned)
    eq(reverse, false)
    if self.connect_error then return nil, self.connect_error end
    self.links[#self.links + 1] = {from=from, to=to, command=direction}
    return true
  end
  function map:connectSpecial(from, to, command)
    assert(self.rooms[from].owned and self.rooms[to].owned)
    self.specials[#self.specials + 1] = {from=from, to=to, command=command}
    return true
  end
  function map:setCurrent(id)
    assert(self.rooms[id].owned)
    self.current = id
    return true
  end
  options = options or {}
  options.clock = function() return map.now end
  local controller = ChartMapper.new(Model, map, function(kind) map.statuses[#map.statuses + 1] = kind end, submaps, options)
  return controller, map
end

local function edge(record, from, to, command)
  eq(record.from, from)
  eq(record.to, to)
  eq(record.command, command)
end

test("WHO ALL only preserves movement for an exact roster lookup", function()
  for _, command in ipairs({"who all;west", "who all\nn", "who all west", "west"}) do
    eq(ChartMapper.isReadOnlyCommand(command), false)
  end
end)

test("Chart exploration aligns new rooms to the imported grid and keeps floor spacing", function()
  local chart, map = fixture()
  assert(chart:onRoom(info(10)))
  map.rooms[10].native_partition = "dghud:test"
  map.rooms[10].coordinates = {x=3, y=-6, z=2}
  assert(chart:onOutgoing("ne"))
  assert(chart:onRoom(info(11)))
  local p = map.rooms[11].coordinates
  eq(p.x, 6)
  eq(p.y, -3)
  eq(p.z, 2)
  assert(chart:onOutgoing("up"))
  assert(chart:onRoom(info(12)))
  p = map.rooms[12].coordinates
  eq(p.x, 6)
  eq(p.y, -3)
  eq(p.z, 3)
end)

test("Chart learns observed directional arrivals in order across duplicate GMCP updates", function()
  local chart, map = fixture()
  assert(chart:onRoom(info(10, {"north", "east"})))
  eq(chart:onOutgoing("  SWIM  North  "), "n")
  eq(chart:onOutgoing("e"), "e")
  eq(chart:onOutgoing("info magic"), nil)
  assert(chart:onRoom(info(10, {"north"}, nil, "Refreshed")))
  eq(map.rooms[10].name, "Refreshed")
  eq(chart.pending.from, 10)
  eq(#map.links, 0)
  assert(chart:onRoom(info(11, {"south", "east"})))
  assert(chart:onRoom(info(11, {"south", "east"})))
  eq(chart.pending.from, 11)
  eq(chart.pending.direction, "e")
  eq(#map.links, 1)
  eq(map.rooms[11].stubs.s, true)
  edge(map.links[1], 10, 11, "n")
  assert(chart:onRoom(info(12, {"west"})))
  edge(map.links[2], 11, 12, "e")
  eq(chart.pending, nil)
  eq(chart:currentRoom(), 12)
  eq(map.current, 12)
  assert(chart:onOutgoing("west"))
  assert(chart:onRoom(info(11)))
  edge(map.links[3], 12, 11, "w")
end)

test("aqua rooms use swim on every compass departure without changing special exits or manual commands",function()
  local chart,map=fixture()
  local names={[1089]="New South Lake.",[1096]="New South Lake",[1093]="A personal room"}
  map.api={getRoomUserData=function(id,key)
    if key=="dghud.room_name" then return names[id] end
    if key=="dghud.environment" then return "Freshwater" end
    if key=="dghud.chart.detail" then return id==88 and "Shop · Swimming (aqua)" or "Water" end
  end}
  for _,id in ipairs({1089,88}) do
    for _,d in ipairs({"north","ne","east","se","south","southwest","west","nw"}) do
      eq(ChartMapper.routeCommand(map,id,1096,d),"swim "..Model.direction(d))
    end
    for _,cmd in ipairs({"go shore","go beach","go lake","go portal","swim southwest","in","out","up","down"}) do
      eq(ChartMapper.routeCommand(map,id,1096,cmd),cmd)
    end
  end
  eq(ChartMapper.routeCommand(map,1096,1089,"ne"),"ne")
  eq(ChartMapper.routeCommand(map,1093,1089,"sw"),"sw")
  assert(chart:onRoom(info(1089)));assert(chart:onOutgoing("sw"))
  eq(chart.pending.command,"sw")
end)

test("only a confirmed swim marks a directed crossing and a normal traversal clears it", function()
  local chart,map=fixture()
  local notes={}
  map.api={
    getRoomUserData=function(id,key) return notes[id..key], "unused second return" end,
    setRoomUserData=function(id,key,value) notes[id..key]=value; return true end
  }
  assert(chart:onRoom(info(10)))
  assert(chart:onOutgoing("swim north"))
  assert(chart:onLine("You cannot swim in that direction!"))
  assert(chart:onRoom(info(11)))
  eq(next(notes),nil); eq(#map.links,0)
  assert(chart:onOutgoing("SWIM  E"))
  assert(chart:onRoom(info(11)))
  eq(next(notes),nil)
  assert(chart:onRoom(info(12)))
  edge(map.links[1],11,12,"e")
  eq(ChartMapper.routeCommand(map,11,12,"east"),"swim e")
  eq(ChartMapper.routeCommand(map,12,11,"w"),"w")
  eq(ChartMapper.routeCommand(map,11,13,"e"),"e")
  eq(ChartMapper.routeCommand(map,11,12,"go 2nd lake"),"go 2nd lake")
  assert(chart:onRoom(info(11))); assert(chart:onOutgoing("e")); assert(chart:onRoom(info(12)))
  eq(ChartMapper.routeCommand(map,11,12,"e"),"e")
end)

test("stand, swim and numbered passage failures retire pending moves without guessing an exit",function()
  for _,line in ipairs({"You must stand up first!","> You cannot swim in that direction.",
      "The water here is too shallow to swim in.", "There is no 2nd portal here.",
      "You must unlock the 2nd door first!", "The door 2 is locked.", "You are too tired to move."}) do
    local chart,map=fixture()
    assert(chart:onRoom(info(1))); assert(chart:onOutgoing("go 2nd lake"))
    eq(chart:onLine('Someone says, "'..line..'"'),nil); assert(chart.pending)
    eq(chart:onLine(line),true); eq(chart.pending,nil)
    assert(chart:onRoom(info(2)))
    eq(#map.specials,0); eq(#map.links,0)
  end
end)

test("a numbered lake remains a distinct confirmed special command",function()
  local chart,map=fixture()
  assert(chart:onRoom(info(1047))); assert(chart:onOutgoing("GO  2nd lake"))
  assert(chart:onRoom(info(1093)))
  edge(map.specials[1],1047,1093,"go 2nd lake")
  assert(ChartMapper.commandKey("go 2 door")~=ChartMapper.commandKey("go door"))
end)

test("Chart learns exact normalized special commands and honors each submap category", function()
  for _, sample in ipairs({
    {"  GO   2 Door  ", "go 2 door", "door"}, {"go gate", "go gate", "gate"},
    {"enter portal", "enter portal", "portal"}, {"go arch", "go arch", "arch"},
    {"go path", "go path", "path"}, {"go tav", "go tav", "other"},
  }) do
    local chart, map = fixture({[sample[3]]=true})
    assert(chart:onRoom(info(10)))
    assert(chart:onOutgoing(sample[1]))
    eq(chart.pending.category, sample[3])
    assert(chart:onRoom(info(10)))
    eq(#map.specials, 0)
    assert(chart:onRoom(info(11, {"north"})))
    edge(map.specials[1], 10, 11, sample[2])
    eq(map.rooms[11].partition, "special:11")
    eq(map.rooms[11].coordinates.y, 0)
    assert(chart:onOutgoing("north"))
    assert(chart:onRoom(info(12, {}, "another game area")))
    eq(map.rooms[12].source, 11)
    eq(map.rooms[12].native_partition, "special:11")
    eq(map.rooms[12].coordinates.y, 1)
    chart.transition_submaps.other = true
    assert(chart:onOutgoing("leave"))
    assert(chart:onRoom(info(10)))
    eq(map.rooms[10].partition, "test")
    edge(map.specials[2], 12, 10, "leave")
  end
end)

test("Chart placement follows the live native area and leaves every existing room in place", function()
  local chart, map = fixture()
  assert(chart:onRoom(info(10)))
  local origin = map.rooms[10]
  origin.native_partition = "custom native area"
  origin.coordinates = {x=10, y=12, z=2}
  local personal = {exists=true, owned=false, native_partition=origin.native_partition, coordinates={x=10,y=13,z=2}}
  map.rooms[90] = personal
  assert(chart:onOutgoing("n"))
  assert(chart:onRoom(info(11, {"north", "south"}, "different zone")))
  eq(map.rooms[11].native_partition, origin.native_partition)
  eq(map.rooms[11].source, 10)
  local p = map.rooms[11].coordinates
  assert(p.x ~= 10 or p.y ~= 13)
  eq(p.z, 2)
  eq(origin.coordinates.y, 12)
  eq(personal.coordinates.y, 13)
  assert(chart:onOutgoing("go store"))
  assert(chart:onRoom(info(12)))
  eq(map.rooms[12].native_partition, origin.native_partition)
  eq(math.abs(map.rooms[12].coordinates.x - p.x), 1)
  eq(map.rooms[12].coordinates.y, p.y)
  assert(chart:onOutgoing("go exit"))
  assert(chart:onRoom(info(10, {"north"})))
  eq(map.rooms[10].coordinates.x, 10)
  eq(map.rooms[10].partition, "test")
  eq(map.rooms[10].native_partition, "custom native area")
end)

test("Chart rejects arbitrary commands, malformed tokens, controls, and command chains", function()
  for _, command in ipairs({
    "say north", "cast portal", "open door", "walkto 90", "dghud map", "go", "go2", "enter",
    "go gate;;n", "n;s", "n\r", "go gate\nwest", "go\tdoor", "go door\0", "go door\127",
    "go café", "go gate | n", "#go gate", "go " .. string.rep("a", 160),
  }) do
    local chart, map = fixture()
    assert(chart:onRoom(info(10)))
    assert(chart:onOutgoing("n"))
    eq(chart:onOutgoing(command), nil)
    eq(chart.pending, nil)
    eq(chart:onOutgoing("s"), nil)
    assert(chart:onRoom(info(11, {"south"}, "other area")))
    eq(#map.specials, 0)
    eq(#map.links, 0)
    eq(map.rooms[11].partition, "isolated:11")
  end
end)

test("Chart keeps original deadlines across duplicates and a mixed queue", function()
  local chart, map = fixture(nil, {move_timeout=6, special_timeout=3})
  assert(chart:onRoom(info(10)))
  assert(chart:onOutgoing("n"))
  assert(chart:onOutgoing("go tav"))
  map.now = 103
  assert(chart:onRoom(info(11)))
  edge(map.links[1], 10, 11, "n")
  eq(chart.pending, nil)
  assert(chart:onRoom(info(12)))
  eq(#map.specials, 0)

  assert(chart:onOutgoing("go gate"))
  map.now = 105
  assert(chart:onRoom(info(12)))
  chart:onOutgoing("look")
  eq(chart.pending.deadline, 106)
  map.now = 106
  eq(chart:expirePending(), nil)
  assert(chart:onRoom(info(13)))
  eq(#map.specials, 0)

  assert(chart:onOutgoing("n"))
  assert(chart:onOutgoing("go store"))
  assert(chart:onRoom(info(14)))
  eq(chart.pending.from, 14)
  eq(chart.pending.kind, "special")
  assert(chart:onRoom(info(15)))
  edge(map.specials[1], 14, 15, "go store")
end)

test("Chart discards the queue when a missing head leaves later sends unaligned", function()
  local chart, map = fixture(nil, {move_timeout=6, special_timeout=3})
  assert(chart:onRoom(info(10)))
  assert(chart:onOutgoing("go gate"))
  map.now = 102
  assert(chart:onOutgoing("n"))
  map.now = 103
  eq(chart:currentRoom(), 10)
  eq(chart.pending, nil)
  eq(chart:onOutgoing("s"), nil)
  assert(chart:onRoom(info(11)))
  eq(#map.links, 0)
  eq(#map.specials, 0)
  map.now = 109
  assert(chart:onOutgoing("e"))
  assert(chart:onRoom(info(12)))
  edge(map.links[1], 11, 12, "e")
end)

test("Interrupted manual moves drain on distinct arrivals without creating exits or swallowing the next walk",function()
  local chart,map=fixture()
  assert(chart:onRoom(info(10)))
  assert(chart:onOutgoing("nw")); chart:onOutgoing("focus on")
  eq(chart.pending,nil)
  eq(chart:onOutgoing("ne"),nil)
  assert(chart:onRoom(info(10))) -- a repeat is not an arrival
  assert(chart:onRoom(info(11)))
  eq(chart:onOutgoing("n"),nil)
  assert(chart:onRoom(info(12))); assert(chart:onRoom(info(13)))
  eq(#map.links,0); eq(#map.specials,0)
  assert(chart:onOutgoing("go overgrown"))
  local _,_,rejected=chart:onLine("I don't see what you are referring to.")
  eq(rejected,"go overgrown"); eq(chart.pending,nil)
end)

test("A partial or ambiguous burst never supplies a rejected passage to the walker",function()
  for _,mode in ipairs({"partial","fall","overflow","same room","wrong direction","blocked"}) do
    local chart,map=fixture(nil,{max_pending=2})
    assert(chart:onRoom(info(10)))
    assert(chart:onOutgoing("n")); chart:onOutgoing("focus on")
    if mode=="partial" then chart:onOutgoing("e"); assert(chart:onRoom(info(11)))
    elseif mode=="fall" then chart:onLine("You fall..."); assert(chart:onRoom(info(11)))
    elseif mode=="overflow" then
      chart:onOutgoing("n"); chart:onOutgoing("e")
      for id=11,13 do assert(chart:onRoom(info(id))) end
    elseif mode=="blocked" then chart:onLine("You cannot go that way."); assert(chart:onRoom(info(11)))
    elseif mode=="wrong direction" then chart:onWrongDirection(); assert(chart:onRoom(info(11)))
    else assert(chart:onRoom(info(10))) end
    eq(chart:onOutgoing("go overgrown"),nil)
    local _,_,rejected=chart:onLine("I don't see what you are referring to.")
    eq(rejected,nil); eq(#map.links,0); eq(#map.specials,0)
    map.now=113
    assert(chart:onOutgoing("go shaft"))
    eq(chart.pending.command,"go shaft")
  end
end)

test("Chart stops attributing movement during an overflowing burst", function()
  local chart, map = fixture(nil, {max_pending=2, move_timeout=2, special_timeout=2})
  assert(chart:onRoom(info(10)))
  assert(chart:onOutgoing("n"))
  assert(chart:onOutgoing("e"))
  eq(chart:onOutgoing("s"), nil)
  eq(chart.pending, nil)
  eq(chart:onOutgoing("w"), nil)
  assert(chart:onRoom(info(11)))
  assert(chart:onRoom(info(12)))
  eq(#map.links, 0)
  map.now = 102
  assert(chart:onOutgoing("go exit"))
  assert(chart:onRoom(info(13)))
  edge(map.specials[1], 12, 13, "go exit")
end)

test("Chart drops failed, disconnected, logged out, or malformed movement sequences", function()
  for _, invalidate in ipairs({
    function(chart) chart:onWrongDirection() end,
    function(chart) assert(chart:onLine("\27[31m[1] 20/20 hp, 15/15 ftg > You can't go that way.\27[0m")) end,
    function(chart) chart:onDisconnect(); eq(chart:currentRoom(), nil) end,
    function(chart) chart:onOutgoing("QUIT"); eq(chart:currentRoom(), nil) end,
    function(chart) eq(chart:onRoom({num="invalid"}), nil); eq(chart:currentRoom(), nil) end,
  }) do
    local chart, map = fixture()
    assert(chart:onRoom(info(10)))
    assert(chart:onOutgoing("go tav"))
    assert(chart:onOutgoing("n"))
    eq(chart:onLine("Someone says, 'You can't go that way.'"), nil)
    assert(chart.pending)
    invalidate(chart)
    eq(chart.pending, nil)
    assert(chart:onRoom(info(11)))
    assert(chart:onRoom(info(12)))
    eq(#map.links, 0)
    eq(#map.specials, 0)
  end
end)

test("Chart retires blocked moves and drains younger sends without learning a false exit", function()
  for _, line in ipairs({
    "\27[31m[1] 20/20 HP, 15/15 FTG > The iron gate is closed.\27[0m",
    "> That door is locked!", "There is no door here.", "You must open the gate first.",
    "The portal denies you entrance.",
    "The 2nd fighting puppet blocks you from leaving!", "The way is blocked.",
  }) do
    local chart, map = fixture()
    assert(chart:onRoom(info(10)))
    assert(chart:onOutgoing("go gate"))
    assert(chart:onOutgoing("n"))
    eq(chart:onLine(line), true)
    eq(chart.pending, nil)
    eq(#chart.queue, 0)
    eq(chart:onLine(line), nil)
    eq(chart:onOutgoing("s"), nil)
    assert(chart:onRoom(info(11)))
    assert(chart:onRoom(info(12)))
    eq(#map.specials, 0)
    eq(#map.links, 0)
    map.now = 112
    assert(chart:onOutgoing("go door"))
    assert(chart:onRoom(info(13)))
    edge(map.specials[1], 12, 13, "go door")
  end
end)

test("Chart ignores quoted failures and door descriptions and expires an unanswered move", function()
  local chart, map = fixture()
  assert(chart:onRoom(info(10)))
  assert(chart:onOutgoing("go door"))
  local pending = chart.pending
  for _, line in ipairs({
    'The guard says, "The door is locked."', "A closed iron gate is here.",
    "The guard says the gate is locked.", "The sign reads the iron gate is closed.",
    "The door is closed behind you.", "The chest is locked.", "The gate is open.",
    "The sign reads: The gate is closed.", "The door is closed.\nYou head north.",
  }) do
    eq(chart:onLine(line), nil)
    eq(chart.pending, pending)
  end
  map.now = pending.deadline
  eq(chart:onLine("The door is closed."), nil)
  eq(chart.pending, nil)
  assert(chart:onRoom(info(11)))
  eq(#map.specials, 0)
end)

test("Chart only authorizes a movement-limit retry for one live aligned send", function()
  local limit = "You cannot move more than 5 UDs per turn!"
  local chart, map = fixture()
  assert(chart:onRoom(info(10)))
  eq(chart:onLine(limit), nil)
  assert(chart:onOutgoing("n"))
  eq(chart:onLine("> " .. limit), "movement_limit")
  eq(chart.pending, nil)
  eq(chart:onLine(limit), nil)
  assert(chart:onOutgoing("n"))
  map.now = chart.pending.deadline
  eq(chart:onLine(limit), nil)
  assert(chart:onOutgoing("n"))
  assert(chart:onOutgoing("e"))
  eq(chart:onLine(limit), nil)
  eq(chart.pending, nil)
  eq(#chart.queue, 0)
  assert(chart:onRoom(info(11)))
  eq(#map.links, 0)
end)

test("Chart leaves a personal room untouched and refuses to link from it", function()
  local chart, map = fixture()
  assert(chart:onRoom(info(10)))
  local personal = {exists=true, owned=false, name="Private", coordinates={x=7,y=8,z=9}, stubs={}}
  map.rooms[11] = personal
  assert(chart:onOutgoing("e"))
  eq(chart:onRoom(info(11, {"west"})), nil)
  eq(map.statuses[#map.statuses], "ownership_conflict")
  eq(chart:currentRoom(), nil)
  eq(chart.pending, nil)
  eq(personal.name, "Private")
  eq(personal.coordinates.x, 7)
  eq(next(personal.stubs), nil)
  eq(chart:onOutgoing("n"), nil)
  assert(chart:onRoom(info(12)))
  eq(#map.links, 0)
end)

test("Chart never reuses an arrival after adapter errors or shutdown", function()
  local chart, map = fixture()
  assert(chart:onRoom(info(10)))
  assert(chart:onOutgoing("n"))
  assert(chart:onOutgoing("e"))
  map.connect_error = "injected connection failure"
  local ok, err = chart:onRoom(info(11))
  eq(ok, nil); eq(err, map.connect_error)
  eq(chart:currentRoom(), 11)
  eq(chart.pending, nil)
  map.connect_error = nil
  assert(chart:onRoom(info(11)))
  assert(chart:onRoom(info(12)))
  eq(#map.links, 0)
  assert(chart:onOutgoing("n"))
  map.occupancy_error = "injected occupancy failure"
  ok, err = chart:onRoom(info(13))
  eq(ok, nil); eq(err, map.occupancy_error)
  eq(map.rooms[13], nil)
  eq(chart.pending, nil)
  assert(chart:shutdown())
  eq(chart:currentRoom(), nil)
  eq(chart:onRoom(info(14)), nil)
  eq(map.rooms[14], nil)
end)

local function fallingFixture()
  local chart,map=fixture()
  local api,notes,ordinary,special={},{},{},{}
  function map:isOwned(id) return self.rooms[id] and self.rooms[id].owned end
  function api.getRoomUserData(id,key) return notes[id..key] or "" end
  function api.setRoomUserData(id,key,value) notes[id..key]=value;return true end
  function api.getRoomExits(id) return ordinary[id] or {} end
  function api.setExit(id,to,dir)
    ordinary[id]=ordinary[id] or {}
    if to==-1 then ordinary[id][dir]=nil else ordinary[id][dir]=to end
    return true
  end
  function api.getSpecialExits(id) return special[id] or {} end
  function api.addSpecialExit(id,to,cmd)
    special[id]=special[id] or {}
    special[id][to]={[cmd]=0}
    return true
  end
  function api.removeSpecialExit(id,cmd)
    for _,row in pairs(special[id]) do row[cmd]=nil end
    return true
  end
  map.api=api
  local adapter=require("map_adapter")
  for _,method in ipairs({"connect","connectSpecial","captureStep","undoSlip"}) do map[method]=adapter[method] end
  assert(chart:onRoom(info(5601,{"northwest","southwest"})))
  return chart,api,map
end
local slip="As you attempt to move, you slip and lose your balance!"
test("Icy Crevasse falls preserve the intended trail before or after Room.Info",function()
  for _,timing in ipairs({"early","late","burst"}) do
    local chart,api=fallingFixture()
    api.setExit(5601,5602,"nw")
    assert(chart:onOutgoing("nw"))
    if timing~="early" then assert(chart:onRoom(info(8611))) end
    if timing=="burst" then assert(chart:onRoom(info(8613))) end
    eq(chart:onLine("> "..slip),"fall")
    chart:onLine("    You stumble and fall down!")
    chart:onLine("You fall...")
    if timing=="early" then assert(chart:onRoom(info(8611))) end
    chart:onLine("You fall 15 feet!")
    chart:onLine("You bounce and continue to fall...")
    assert(chart:onRoom(info(8613)))
    assert(chart:onRoom(info(8613)))
    eq(api.getRoomExits(5601).nw,5602)
    eq(api.getRoomUserData(5601,"dghud.falls"),"8611")
    eq(api.getRoomUserData(8611,"dghud.falls"),"8613")
    eq(api.getRoomUserData(8613,"dghud.falls"),"")
    eq(next(api.getSpecialExits(5601)),nil)
    eq(ChartMapper.isMovementCommand("fall"),false)
    eq(chart:currentRoom(),8613)
    assert(chart:onOutgoing("e"));assert(chart:onRoom(info(8615)))
    eq(api.getRoomExits(8613).e,8615)
    eq(api.getRoomUserData(8613,"dghud.falls"),"")
  end
end)

test("a slip in place, an old arrival and chat never create a false fall route",function()
  local chart,api,map=fallingFixture()
  chart:onOutgoing("nw");chart:onLine(slip);chart:onRoom(info(5601))
  chart:onLine(">");chart:onOutgoing("sw");chart:onLine('Rae says, "You fall..."')
  chart:onRoom(info(5600))
  eq(api.getRoomExits(5601).sw,5600)
  map.now=map.now+5;chart:onLine("You fall...")
  eq(api.getRoomUserData(5601,"dghud.falls"),"")
  map.now=map.now+5;chart:onRoom(info(5602))
  eq(api.getRoomUserData(5600,"dghud.falls"),"")
  chart:onDisconnect();chart:onRoom(info(5601));chart:onLine("You fall...")
  eq(api.getRoomUserData(5602,"dghud.falls"),"")
end)

test("late slip clears only the new false step and preserves previous special exits",function()
  for _,cmd in ipairs({"nw","go ladder","swim nw","jump ledge"}) do
    local chart,api,map=fallingFixture()
    assert(chart:onOutgoing(cmd));chart:onRoom(info(8611))
    chart:onLine(slip)
    eq(api.getRoomExits(5601).nw,nil)
    eq(api.getRoomUserData(5601,"dghud.swim.nw"),"")
    eq((api.getSpecialExits(5601)[8611] or {})[cmd],nil)
    eq(api.getRoomUserData(5601,"dghud.falls"),"8611")
    if cmd=="nw" then assert(map.rooms[5601].stubs.nw) end
  end
  local chart,api=fallingFixture()
  api.addSpecialExit(5601,8611,"go down")
  assert(chart:onOutgoing("go down"));chart:onRoom(info(8611));chart:onLine("You fall...")
  eq(api.getSpecialExits(5601)[8611]["go down"],0)
end)

test("additional explicit crossings need a confirmed arrival and reject command chains",function()
  for _,cmd in ipairs({"jump gap","squeeze through crack","swim across river","go 2nd stair"}) do
    local chart,map=fixture()
    chart:onRoom(info(50));assert(chart:onOutgoing(cmd));eq(#map.specials,0)
    chart:onRoom(info(51,{},"across"))
    edge(map.specials[1],50,51,cmd)
    eq(ChartMapper.isMovementCommand(cmd..";quit"),false)
  end
end)

test("vertical flights require an actual room change and a positive bounded distance",function()
  local chart,map=fixture()
  chart:onRoom(info(9897))
  for _,cmd in ipairs({"fly","fly up","fly east 4","fly up 0","fly down 100","fly up 20;quit","fly down 2 now"}) do
    assert(not ChartMapper.isMovementCommand(cmd))
    chart:onOutgoing(cmd);eq(chart.pending,nil)
  end
  chart:onOutgoing("fly up 20");chart:onRoom(info(9897));eq(#map.specials,0)
  chart:onRoom(info(2587));eq(#map.specials,1)
  edge(map.specials[1],9897,2587,"fly up 20")
  chart:onOutgoing("fly down 10");chart:onRoom(info(9897))
  edge(map.specials[2],2587,9897,"fly down 10")
end)

test("thrown off balance before a drop never reassigns the intended direction",function()
  local chart,api=fallingFixture()
  api.setExit(5601,5602,"nw")
  chart:onOutgoing("nw")
  eq(chart:onLine("You are thrown off balance!"),"fall")
  chart:onLine("You stumble and fall down!")
  chart:onRoom(info(8611))
  eq(api.getRoomExits(5601).nw,5602)
  eq(api.getRoomUserData(5601,"dghud.falls"),"8611")
end)

test("a manual search remembers a matching, confirmed crossing but never a failed or stale search",function()
  for _,case in ipairs({"success","wrong target","late","failed","no header","no match","interrupted"}) do
    local chart,map=fixture()
    local saved={}
    map.api={getRoomUserData=function() end,setRoomUserData=function(i,k,t) saved[i..k]=t;return true end}
    function map:isOwned(i) return self.rooms[i] and self.rooms[i].owned end
    function map:validateRouteStep(i,t,cmd)
      local e=self.specials[1]
      return e and e.from==i and e.to==t and e.command==cmd
    end
    chart:onRoom(info(1))
    chart:onOutgoing("search room for shaft")
    if case~="no header" then chart:onLine("You search the area thoroughly.") end
    if case=="no match" then chart:onLine("You find nothing.") end
    chart:onLine("  You find a dark shaft.")
    if case=="late" then map.now=map.now+31 end
    if case=="interrupted" then chart:onOutgoing("inventory");chart:onOutgoing("say hi") end
    chart:onOutgoing(case=="wrong target" and "go door" or "go shaft")
    eq(next(saved),nil)
    if case=="failed" then chart:onWrongDirection() end
    chart:onRoom(info(2))
    if case=="success" then eq(saved["1dghud.search.go shaft"],"2") else eq(next(saved),nil) end
  end
end)
