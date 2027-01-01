local Preview = require("world_preview")
local Main = require("main")
local Adapter = require("map_adapter")
local ChartMapper = require("world_mapper")
local Model = require("mapper_model")

local function fixture(getPath, exits, special)
  local calls, shapes = {}, {}
  local globals = setmetatable({
    getRoomUserData=function(id, key)
      if key == "dghud.owner" and id >= 1 and id <= 5 then return "DragonsGateHUD" end
    end,
    getRoomExits=function(id) return (exits or {})[id] or {} end,
    getSpecialExits=function(id, all) assert(all); return (special or {})[id] or {} end,
    getPath=function(a, b)
      calls[#calls + 1] = a .. "-" .. b
      return getPath(a, b)
    end,
  }, {__index=_G})
  local map = Adapter.new(Adapter.mudletApi(globals))
  local mapper = ChartMapper.new(Model, map, nil, nil, {clock=function() return 20 end})
  mapper.current_id = 1
  local hud = {map=map, automapper=mapper, walker={index=3}, calls=calls, shapes=shapes}
  function hud:routeShape(a, b, raw)
    shapes[#shapes + 1] = a .. "-" .. b
    return Main.routeShape(self, a, b, raw)
  end
  return hud
end

local function withGlobals(fn)
  local p, d, w = _G.speedWalkPath, _G.speedWalkDir, _G.speedWalkWeight
  local ok, err = pcall(fn)
  _G.speedWalkPath, _G.speedWalkDir, _G.speedWalkWeight = p, d, w
  assert(ok, err)
end

test("chart preview uses both native shapes and preserves speedwalk references and pending moves", function()
  withGlobals(function()
    local path, dirs, weights = {91}, {"old"}, {7}
    _G.speedWalkPath, _G.speedWalkDir, _G.speedWalkWeight = path, dirs, weights
    local hud = fixture(function(a, b)
      if a == 1 then
        _G.speedWalkPath = {"2", 3, "4"}
        _G.speedWalkDir = {"North", "go gate", "swim east"}
        _G.speedWalkWeight[1] = 99
      else
        _G.speedWalkPath[1], _G.speedWalkPath[2] = a, b
        _G.speedWalkDir[1] = "leave"
        _G.speedWalkWeight = {8}
      end
      return true
    end)
    local pending, queue = {sent_at=1, deadline=13}, {{sent_at=15, deadline=27}}
    hud.automapper.pending, hud.automapper.queue = pending, queue
    local route = assert(Preview.compute(hud, "4"))
    eq(route.origin, 1); eq(route.destination, 4); eq(route.steps, 3); eq(route.special, 1)
    eq(route.returnable, true); eq(route.rooms[2], 2)
    eq(table.concat(route.rooms, ","), "1,2,3,4")
    eq(table.concat(route.commands, ","), "North,go gate,swim east")
    eq(table.concat(hud.calls, ","), "1-4,4-1"); eq(table.concat(hud.shapes, ","), "1-4,4-1")
    eq(_G.speedWalkPath, path); eq(_G.speedWalkDir, dirs); eq(_G.speedWalkWeight, weights)
    eq(path[1], 91); eq(path[2], nil); eq(dirs[1], "old"); eq(weights[1], 7)
    eq(hud.walker.index, 3); eq(hud.automapper.pending, pending); eq(hud.automapper.queue, queue)
    eq(hud.automapper.ignore_sends_until, nil)
  end)
end)

test("preview and walker agree on the confirmed swimming verb without changing native commands",function()
  local hud=fixture(function(a,b)
    _G.speedWalkPath={b}; _G.speedWalkDir={a==1 and "east" or "west"}
    return true
  end,{[1]={east=2},[2]={west=1}})
  local api=hud.map.api
  local get=api.getRoomUserData
  function api.getRoomUserData(id,key)
    if id==1 and key=="dghud.swim.e" then return "2" end
    return get(id,key)
  end
  local route=assert(Preview.compute(hud,2))
  eq(route.swims,1); eq(route.commands[1],"swim e"); eq(route.special,0)
  assert(route.firstPassage:find("Swimming required",1,true))
  local ok,cmd=ChartMapper.validateStep(hud.map,1,2,"east")
  assert(ok); eq(cmd,"swim e")
  local valid,reverse=ChartMapper.validateStep(hud.map,2,1,"west")
  assert(valid); eq(reverse,"w")
  api.hasExitLock=function() return true end
  eq(ChartMapper.validateStep(hud.map,1,2,"swim e"),nil)
end)

test("a marked origin changes the preview and walker together and honors locked or conflicting exits",function()
  local special={}
  local hud=fixture(function(a,b)
    _G.speedWalkPath={b};_G.speedWalkDir={a==1 and "east" or "west"}
    return true
  end,{[1]={east=2},[2]={west=1}},special)
  local api=hud.map.api
  local get=api.getRoomUserData
  function api.getRoomUserData(id,key)
    if id==1 and key=="dghud.chart.detail" then return "Swimming (aqua)" end
    return get(id,key)
  end
  local route=assert(Preview.compute(hud,2))
  eq(route.commands[1],"swim e");eq(route.swims,1)
  local ok,cmd=ChartMapper.validateStep(hud.map,1,2,"e");assert(ok);eq(cmd,"swim e")
  local valid,back=ChartMapper.validateStep(hud.map,2,1,"w");assert(valid);eq(back,"w")
  eq(ChartMapper.validateStep(hud.map,1,3,"e"),nil)
  special[1]={[3]={["swim e"]="0"}}
  eq(ChartMapper.validateStep(hud.map,1,2,"east"),nil)
  special[1]={[2]={["swim e"]="1"}}
  eq(ChartMapper.validateStep(hud.map,1,2,"east"),nil)
  special[1]=nil
  api.hasExitLock=function() return true end
  eq(ChartMapper.validateStep(hud.map,1,2,"east"),nil)
end)

test("a special-only swim and a numbered passage require exact unlocked destinations",function()
  local special={[1]={[2]={["swim east"]="0"},[3]={["go 2nd lake"]="0",["go door"]="0"}}}
  local hud=fixture(function() return false end,{},special)
  local ok,swim=ChartMapper.validateStep(hud.map,1,2,"swim east")
  assert(ok); eq(swim,"swim east")
  local ready,cmd=ChartMapper.validateStep(hud.map,1,3,"go 2nd lake")
  assert(ready); eq(cmd,"go 2nd lake")
  eq(ChartMapper.validateStep(hud.map,1,3,"go lake"),nil)
  eq(ChartMapper.validateStep(hud.map,1,3,"go 2 door"),nil)
  special[1][2]["go 2nd lake"]="0"
  eq(ChartMapper.validateStep(hud.map,1,3,"go 2nd lake"),nil)
  special[1][2]["swim east"]="1"
  special[1][3]["go door"]="1"
  eq(ChartMapper.validateStep(hud.map,1,2,"swim east"),nil)
  eq(ChartMapper.validateStep(hud.map,1,3,"go door"),nil)
end)

test("chart preview distinguishes a missing reverse route from technical and shape failures", function()
  local function check(reverse, expected)
    local hud = fixture(function(a, b)
      if a == 4 then return reverse() end
      _G.speedWalkPath, _G.speedWalkDir = {a, b}, {"n"}
      return true
    end)
    local route = assert(Preview.compute(hud, 4))
    eq(route.returnable, expected); eq(route.steps, 1); eq(route.special, 0)
    eq(route.commands[1], "n"); eq(#hud.calls, 2)
  end
  check(function() return false end, false)
  check(function() error("mapper failed") end, nil)
  check(function() _G.speedWalkPath, _G.speedWalkDir = {2}, {"s"}; return true end, nil)
  check(function() _G.speedWalkPath, _G.speedWalkDir = {9,1}, {"s","w"}; return true end, nil)
  check(function() _G.speedWalkDir = nil; return true end, nil)
end)

test("chart preview shapes command-only paths before restoring globals, even when a service throws", function()
  withGlobals(function()
    _G.speedWalkPath, _G.speedWalkDir, _G.speedWalkWeight = nil, nil, nil
    local hud = fixture()
    function hud.map:route(a, b)
      _G.speedWalkPath, _G.speedWalkDir, _G.speedWalkWeight = {b}, {"up"}, {4}
      if a == 4 then error("reverse failed") end
      return _G.speedWalkDir
    end
    local route = assert(Preview.compute(hud, 4))
    eq(route.rooms[1], 1); eq(route.rooms[2], 4); eq(route.returnable, nil)
    eq(_G.speedWalkPath, nil); eq(_G.speedWalkDir, nil); eq(_G.speedWalkWeight, nil)
    function hud:routeShape() error("bad shape") end
    local bad, err = Preview.compute(hud, 4)
    eq(bad, nil); assert(err:find("bad shape", 1, true))
    eq(_G.speedWalkPath, nil); eq(_G.speedWalkDir, nil); eq(_G.speedWalkWeight, nil)
  end)
end)

test("chart preview checks both owned endpoints before routing", function()
  local hud = fixture()
  for _, id in ipairs({0, -1, 1, 1.5, 9, "bad", math.huge}) do
    local result, err = Preview.compute(hud, id)
    eq(result, nil); assert(err)
  end
  hud.automapper.current_id = 9
  eq(Preview.compute(hud, 4), nil)
  hud.automapper.current_id = nil
  eq(Preview.compute(hud, 4), nil)
  eq(#hud.calls, 0)
end)

test("chart preview rejects missing, malformed, unsafe or foreign paths without trying a return", function()
  local function check(rooms, commands)
    local hud = fixture(function()
      _G.speedWalkPath, _G.speedWalkDir = rooms, commands
      return rooms ~= nil
    end)
    local result, err = Preview.compute(hud, 4)
    eq(result, nil); assert(err); eq(#hud.calls, 1)
  end
  check(nil, nil)
  check({1,2}, {"n"})
  check({1,2,4}, {"n"})
  check({1,9,4}, {"w","s"})
  check({1,4}, {"n;look"})
  check({1,4}, {"unlock gate"})
  check({1,4}, {"fall"})
  check({1,4}, {"say hello"})
  check({1,4}, {true})
end)

test("chart alternate skips only the blocked edge and checks ordinary and special exits exactly", function()
  local exits = {[1]={north=4, east=2, west=9}, [2]={west=1, north=3}, [9]={south=4}}
  local special = {[1]={[4]={["go locked"]="1"}}, [3]={[4]={["go gate"]="0"}}}
  local hud = fixture(function() return false end, exits, special)
  local route = assert(Preview.alternate(hud, "4", "1", "NORTH"))
  eq(table.concat(route.rooms, ","), "1,2,3,4"); eq(table.concat(route.commands, ","), "e,n,go gate")
  eq(route.steps, 3); eq(route.special, 1); eq(route.returnable, false)
  eq(table.concat(hud.calls, ","), "4-1"); eq(table.concat(hud.shapes, ","), "1-4")
  eq(exits[1].north, 4); eq(special[3][4]["go gate"], "0")
  local validate = hud.map.validateRouteStep
  function hud.map:validateRouteStep(a, b, command)
    if a == 3 and b == 4 and command == "go gate" then return nil, "stale" end
    return validate(self, a, b, command)
  end
  local bad, err = Preview.alternate(hud, 4, 1, "n")
  eq(bad, nil); eq(err, "no alternate route")
end)

test("chart alternate handles an interior blocked special, cycles and invalid exclusions", function()
  local exits = {[1]={n=2}, [2]={s=1}, [3]={e=4}}
  local special = {[2]={[4]={["go gate"]="0"}, [3]={["go gate 2"]="0"}}}
  local hud = fixture(function(a, b)
    _G.speedWalkPath, _G.speedWalkDir = {b}, {"out"}
    return true
  end, exits, special)
  local route = assert(Preview.alternate(hud, 4, 2, "go gate"))
  eq(table.concat(route.commands, ","), "n,go gate 2,e"); eq(route.returnable, true)
  eq(Preview.alternate(hud, 4, 9, "n"), nil)
  eq(Preview.alternate(hud, 4, 1, nil), nil)
  eq(Preview.alternate(hud, 4, 1, "n"), nil)
end)

test("shop route preview requires a matching owned room and never moves or changes a map",function()
  withGlobals(function()
    local hud=fixture(function(a,b)
      _G.speedWalkPath={b}; _G.speedWalkDir={a==1 and "north" or "south"}
      return true
    end)
    hud.settings={world_map=true}
    hud.shopping={live=function() return true end}
    hud.mapperEnabled=function() return true end
    hud.walker.active=function() return false end
    hud.walkTo=function() error("unexpected movement") end
    hud.view={hideCharacterInsights=function() end}
    hud.map.getRoom=function() return {name="Town Market."} end
    local opened=0
    function hud:openLargeMap()
      opened=opened+1
      local v={known={[2]=true},embed={}}
      v.embed.choose=function(_,item) eq(item.id,2); v.preview={destination=2} end
      return v
    end
    eq(Main.shopAction(hud,"preview",{room=2,shop="Other"}),nil)
    eq(Main.shopAction(hud,"preview",{room=10,shop="Town Market"}),nil)
    hud.automapper.pending={}
    eq(Main.shopAction(hud,"preview",{room=2,shop="Town Market"}),nil)
    hud.automapper.pending=nil
    eq(opened,0)
    assert(Main.shopAction(hud,"preview",{room=2,shop="Town Market"}))
    eq(opened,1)
  end)
end)

test("avoid fall risks previews the safe branch or refuses a hazardous only route",function()
  withGlobals(function()
    local exits={[1]={north=2,east=3},[2]={north=4},[3]={north=4},[4]={south=2}}
    local hud=fixture(function(a,b)
      _G.speedWalkPath={2,b};_G.speedWalkDir=a==1 and {"n","n"} or {"s","s"}
      return true
    end,exits)
    local old=hud.map.api.getRoomUserData
    hud.map.api.getRoomUserData=function(id,key)
      if key=="dghud.chart.detail" and id==2 then return "Cliff · Fall risk" end
      return old(id,key)
    end
    local route=assert(Preview.compute(hud,4))
    eq(Preview.risk(hud.map,route.rooms),2)
    hud.settings={display={avoid_falls=true}}
    route=assert(Preview.compute(hud,4))
    eq(table.concat(route.rooms,","),"1,3,4")
    eq(Preview.risk(hud.map,route.rooms),nil)
    exits[1].east=nil
    eq(Preview.compute(hud,4),nil)
  end)
end)

test("standard routes prefer safe paths, keep fallback and honor explicit exclusions",function()
  local travel=require("travel")
  for _,risk in ipairs({"Town Square Center","Sewers","one way","search","flight"}) do
    local edge=risk=="flight" and "fly up 20" or risk=="search" and "go crack" or nil
    local exits={[1]={east=3,north=not edge and 2 or nil},[2]={east=5},[3]={east=4},[4]={north=5},[5]={}}
    local data={}
    local map={isOwned=function() return true end,validateRouteStep=function(_,f,t,cmd) return true,cmd end}
    local api={
      getRoomExits=function(i) return exits[i] end,
      getSpecialExits=function(i) return i==1 and edge and {[2]={[edge]="0"}} or {} end,
      getRoomArea=function(i) return risk=="one way" and i==2 and 2 or 1 end,
      getRoomUserData=function(i,k)
        if k=="dghud.room_name" then return i==2 and risk or "Road" end
        return data[i..k]
      end,
      setRoomUserData=function(i,k,val) data[i..k]=val;return true end,
    }
    map.api=api
    if risk=="search" then assert(travel.rememberSearch(map,1,2,edge)) end
    local route={rooms={1,2,5},commands={edge or "north","east"}}
    local preferred=travel.preferSafer(map,route,5,{mode="standard"})
    eq(table.concat(preferred.rooms,","),"1,3,4,5",risk)
    eq(travel.preferSafer(map,route,5,{mode="shortest"}),route)
    local backup=assert(travel.find(map,1,5,{mode="standard",danger={[3]=true}}))
    eq(table.concat(backup.rooms,","),"1,2,5",risk)
    eq(travel.find(map,1,5,{mode="standard",danger={[2]=true,[3]=true}}),nil)
    if risk=="Town Square Center" then eq(assert(travel.find(map,1,2,{})).rooms[2],2) end
  end
end)
