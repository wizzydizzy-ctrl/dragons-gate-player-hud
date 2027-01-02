local Review=require("map_review")
local Mapper=require("world_mapper")
local Model=require("mapper_model")
local Adapter=require("map_adapter")
local World=require("world_map")
local Storage=require("character_storage")
local function has(text,part) assert(text:find(part,1,true),text.." missing "..part) end
local function lacks(text,part) assert(not text:find(part,1,true),text.." contains "..part) end

-- Exercise the actual intent queue, GMCP normalization, rejection classifier
-- and native route checks. Only the mapper gets a turn to write to the fake.
local function fixture()
  local h={character_entry_started=true,character_entry_name="Dace",settings={world_map=true},adapter={},map_collections={},now=10,rooms={},files={},
    current={id="local-1",created_at=2,source={kind="local_map"}},profile="player",reads=0}
  function h:mapperEnabled() return not h.disabled end
  function h.map_collections:active() return h.current end
  function h.adapter:mapCollectionMarker() return h.marker end
  local store={getter=function() return h.profile end}
  function store:readData(leaf) return h.files[leaf] or false end
  function store:writeData(leaf,expected,bytes,max)
    assert(expected==(h.files[leaf] or false) and #bytes<=max)
    if not h.readOnly then h.files[leaf]=bytes; return true end
  end
  local api={}
  local map=Adapter.new(api)
  h.map=map
  function api.roomExists(n) return h.rooms[n]~=nil end
  function api.getRoomUserData(n,key)
    local room=h.rooms[n]
    if not room then return "" end
    if key=="dghud.owner" then return room.owner end
    if key=="dghud.room_name" then return room.name end
    return ""
  end
  function api.getRoomExits(n) return h.rooms[n].edges end
  function api.getSpecialExits(n) return h.rooms[n].special end
  function map:roomRecord(n) return h.rooms[n] or {exists=false} end
  function map:roomsAt() return {} end
  function map:effectivePartition() return "test" end
  local function writable()
    if not h.mapping then h.illegal=true; error("review attempted a map write") end
  end
  function map:ensureRoom(r,coords)
    writable()
    h.rooms[r.id]=h.rooms[r.id] or {edges={},special={},exists=true,owned=true,
      owner=map.owner,coordinates=coords,partition="test",game_area=r.area_key}
    h.rooms[r.id].name=r.name
    return true
  end
  function map:setCurrent() writable(); return true end
  function map:ensureStub() writable(); return true end
  function map:connect(n,to,dir)
    writable()
    if h.failLink then return nil,"blocked" end
    h.rooms[n].edges[dir]=to
    return true
  end
  function map:connectSpecial(n,to,cmd)
    writable()
    local edges=h.rooms[n].special
    edges[to]=edges[to] or {}
    edges[to][cmd]=false
    return true
  end
  local m=Mapper.new(Model,map,nil,nil,{clock=function() return h.now end,isolate_teleports=true})
  h.automapper=m
  h.bytes="synthetic"
  local world=World.new({digest=require("sha256").hex(h.bytes),home=function() return "/test" end,
    read=function() h.reads=h.reads+1; return h.bytes end,
    decode=function()
      return {format="dghud-world",version=1,game="dragons-gate",zones={
        {id="one",zone="Not the game area",rooms={{id=11,x=0,y=0,z=0,area=1},
          {id=12,x=1,y=0,z=0,area=2},{id=13,x=2,y=0,z=0,area="unknown"}}}}}
    end})
  function h:reload() self.review=Review.new(h,store,world) end
  h:reload()
  function h:room(n,exits,area,name)
    local info={num=n,exits=exits,area=area,name=name or "Bank"}
    local token=self.review:observe("beforeRoom",info)
    self.mapping=true
    local ok=m:onRoom(info)
    self.mapping=false
    if ok then self.review:observe("arrived",token) end
    assert(not self.illegal)
    return ok,token
  end
  function h:destination(n,exits)
    local ok,token=self:room(n,exits)
    assert(ok)
    assert(self.review:observe("completed",token,n))
    eq(self.review:observe("completed",token,n),nil)
  end
  function h:send(cmd)
    if m:onOutgoing(cmd) then self.review:observe("sent") end
  end
  function h:wrong(direction)
    self.review:observe("failed",nil,direction)
    m:onWrongDirection(direction)
  end
  function h:line(line)
    local _,_,cmd=m:onLine(line)
    if cmd then self.review:observe("failed",cmd) end
  end
  function h:show(args)
    local text=self.review:command(args or "review")
    assert(not self.illegal)
    return text
  end
  return h
end

test("review counts distinct rejected sends and only reports a confirmed alternative for the same edge",function()
  local h=fixture()
  h:room(11,{"north"})
  h.rooms[11].edges.n=12
  h:send("north"); h:line("Someone says, 'You cannot go that way!'")
  has(h:show(),"Repeated failures (0)")
  h:line("You cannot go that way!"); h:wrong("north")
  has(h:show(),"Repeated failures (0)")
  h:send("n"); h:wrong("north")
  has(h:show(),"#11  n failed 2 times")
  assert(h.review:observe("risk",{rooms={11,12},commands={"north"}})=="#11 n failed 2 times")
  assert(not h.review:observe("risk",{rooms={11,13},commands={"north"}}))
  h:send("swim n"); h:room(11); lacks(h:show(),"reached")
  h:room(12); h:reload()
  has(h:show(),"swim n reached #12")
  h.rooms[11].edges.n=13
  lacks(h:show(),"reached")
  h.rooms[11].edges.n=12
  h:room(11); h:send("north"); h:room(12)
  has(h:show(),"Repeated failures (0)")
end)

test("review recognizes a newly confirmed swim on the same heading and withdraws it if it fails",function()
  local h=fixture()
  h:room(11,{"n"})
  for i=1,2 do h:send("n"); h:wrong() end
  h:send("swim e"); h:room(12)
  lacks(h:show(),"reached")
  h:room(11); h:send("swim north"); h:room(13)
  has(h:show(),"swim n reached #13")
  h:room(11); h:send("swim n"); h:wrong()
  lacks(h:show(),"reached")
end)

test("review requires owned, unambiguous endpoints and actual arrivals for special exits",function()
  local h=fixture()
  h:room(11)
  h.rooms[11].special[12]={["go gate 2"]=false,["enter arch"]=false}
  for i=1,2 do h:send("go gate 2"); h:line("The gate is locked.") end
  h:send("enter arch"); h:room(13)
  lacks(h:show(),"reached")
  h:room(11); h:send("enter arch"); h:room(12)
  lacks(h:show(),"reached")
  h:room(11); h:send("cross bridge"); h:room(12)
  has(h:show(),"cross bridge reached #12")
  h.rooms[11].special[12]["cross bridge"]=true
  lacks(h:show(),"reached")
  h.rooms[11].special[12]["cross bridge"]=false
  h.rooms[11].special[13]["go gate 2"]=false
  lacks(h:show(),"reached")
  h.rooms[11].owner="personal"
  lacks(h:show(),"gate")
end)

test("review ignores unsupported commands, bursts, stale sends, limits and failed mapping",function()
  local h=fixture()
  h:room(11)
  for i=1,2 do
    h:send("e"); h:wrong("west")
    h:send("n"); h:send("e"); h:wrong()
    h.now=h.now+15
    h:send("e"); h.now=h.now+15; h:wrong()
    h:send("go gate;quit"); h:wrong()
    h:send("n"); h:line("You cannot move more than 3 UDs per turn!")
    h:send("n"); h:line("There is no cake here!")
  end
  has(h:show(),"Repeated failures (0)")
  h.failLink=true
  h:send("e"); eq(h:room(12),nil)
  lacks(h:show(),"#12")
  h:send("teleport 13"); h:room(13)
  lacks(h:show(),"teleport")
end)

test("review compares numeric game areas only for new rooms against verified canonical IDs on demand",function()
  local h=fixture()
  h:room(11,{},2)
  h:room(12,{},"2")
  h:room(13,{},2)
  h:room(88,{},7)
  h:room(11)
  eq(h.reads,0)
  h:show("review frequent"); eq(h.reads,0)
  has(h:show(),"#11  game area 2  ·  World Map 1")
  has(h:show(),"area differences (1)")
  h:reload(); has(h:show(),"World Map 1")
  h.bytes="changed"
  lacks(h:show(),"World Map 1")
  has(h:show(),"Area check skipped")
  h.bytes="synthetic"
  h:room(11,{},1)
  has(h:show(),"area differences (0)")
  h.current.id="other"; h:room(12,{},1)
  has(h:show(),"area differences (0)")
end)

test("review keeps advertised directions without counting manual visits or same-room refreshes",function()
  local h=fixture()
  h:room(11,{"north","s","north","go gate","east"})
  h:room(11,{"n","s","e"}); h:room(11)
  has(h:show(),"#11  e, n, s")
  h:send("east"); h:room(12)
  has(h:show(),"#11  n, s")
  h.rooms[11].special[12]={["swim north"]=false}
  lacks(h:show(),"n, s")
  h:room(11,{"s"}); h:room(11,{"s"})
  has(h:show(),"Autowalk destinations (0)")
  lacks(h:show(),"n, s")
  h.rooms[11].edges.s=13
  has(h:show(),"Unexplored branches (0)")
  h:room(11,{}); h.rooms[11].edges.s=nil
  has(h:show(),"Unexplored branches (0)")
end)

test("review isolates collections, profile changes, unsafe or unmarked World Map and disabled mapping",function()
  local h=fixture()
  h:room(11,{"w"})
  has(h:show("favorite"),"Added #11")
  h:send("n"); h:wrong()
  h:send("n"); h.current.id="local-2"; h:wrong()
  h:send("n"); h:wrong()
  has(h:show(),"Repeated failures (0)")
  has(h:show(),"Favorites (0)")
  has(h:show(),"Unexplored branches (0)")
  h.current.id="local-1"
  h:send("n"); h:wrong()
  has(h:show(),"n failed 2 times")
  h:reload()
  has(h:show("favorite list"),"#11 Bank")
  h.marker="local-2"; lacks(h:show(),"#11")
  h.marker=nil; h.map_collection_unsafe=true; lacks(h:show(),"#11")
  h.map_collection_unsafe=false; h.disabled=true; lacks(h:show(),"#11")
  h.disabled=false; h.profile="different"; lacks(h:show(),"#11")
  h.profile="player"; h.current.source={kind="library",publisher="DGHUD",slug="dghud-world-map"}
  lacks(h:show(),"#11")
  h.marker=h.current.id
  has(h:show("favorite #11"),"Removed #11")
  h:reload()
  has(h:show(),"Favorites (0)")
end)

test("review discards an in-flight room when the active collection changes during mapping",function()
  local h=fixture()
  h:room(11)
  h:send("n")
  local info={num=22,exits={"s"}}
  local token=h.review:observe("beforeRoom",info)
  h.mapping=true
  assert(h.automapper:onRoom(info))
  h.mapping=false
  h.current.id="other"
  h.review:observe("arrived",token)
  lacks(h:show(),"#22")
  h.current.id="local-1"
  lacks(h:show(),"#22")
  has(h:show(),"Autowalk destinations (0)")
end)

test("review rejects raw text, unsafe pins and damaged or unwritable profile data without replacing it",function()
  local h=fixture()
  h:room(11,{},nil,"<red>Bank\nsend('bad')")
  has(h:show("favorite 99"),"Choose a mapped room")
  has(h:show("favorite 11;quit"),"Use dghud")
  h:send("n"); has(h:show("favorite here"),"when stationary")
  h:wrong(); lacks(h:show("favorite here"),"bad")
  local leaf=h.review.personal.leaf
  local bytes=h.files[leaf]
  lacks(bytes,"bad")
  local body="F\t11\t2\t12\tgo gate;quit\t\n"
  local unsafe="DGHUD-Review-1\t"..Storage.checksum(leaf.."\n"..body).."\n"..body
  for _,bad in ipairs({bytes.."x",unsafe}) do
    h.files[leaf]=bad; h:reload()
    lacks(h:show(),"quit")
    has(h:show("favorite 11"),"session only")
    eq(h.files[leaf],bad)
  end
  h.files[leaf]=nil; h.readOnly=true; h:reload()
  has(h:show("favorite 11"),"session only")
  eq(h.files[leaf],nil)
end)

test("review caps recent rooms, favorites and failure keys and pages the retained results",function()
  local h=fixture()
  h:room(999)
  for i=1,540 do
    h:destination(i,{"n"})
    if i<=32 then has(h:show("favorite"),"Added") end
    if i==33 then has(h:show("favorite"),"full") end
  end
  for i=1,66 do h:send("go gate "..i); h:wrong() end
  assert(h.review:observe("flush"))
  h:reload()
  local text=h:show()
  eq(#h.review.data.failures,64)
  has(text,"Favorites (32)")
  has(text,"Unexplored branches (512)")
  eq(#h.review.data.rooms,512)
  eq(h.review.personal.data.archived,28)
  has(text,"Autowalk destinations (540)")
  has(h:show("review favorites 4"),"#1 Bank")
  lacks(h:show("review favorites 1"),"#1 Bank")
end)

test("map insights retain completed destinations beyond the recent list and share the command pins",function()
  local h=fixture()
  h:room(999)
  h:destination(1)
  h:room(1)
  h:destination(2); h:destination(1)
  for n=3,527 do h:destination(n) end
  assert(h.review:observe("flush"))
  h:reload()
  local s=h.review:observe("summary")
  eq(s.unique,527); eq(s.visits,528); eq(s.rows[1].id,1); eq(s.rows[1].count,2)
  eq(s.current,527);has(h:show("review frequent"),"Autowalk destinations (527)")
  has(h:show("favorite 1"),"Added")
  assert(h.review:observe("pins").pins[1])
  h:destination(1)
  eq(h.review:observe("summary").rows[1].count,3)
  assert(h.review:observe("flush"))
  h:reload()
  eq(h.review:observe("summary").rows[1].count,3)
  h.current.id="new-map"
  eq(h.review:observe("summary").visits,0)
  eq(h.review:observe("place",s.key,1,527),nil)
  h.disabled=true;eq(h.review:observe("summary"),nil)
end)

test("remembered return warnings are private, revocable and exact including all intermediate rooms",function()
  local h=fixture()
  local plan={rooms={11,12,13},commands={"go gate","n"},inferred=1,origin=11,destination=13,returnable=false}
  local function lookup() return h.review:observe("permission",plan) end
  plan.permission=lookup()
  eq(plan.permission.saved,false)
  h.readOnly=true;eq(h.review:observe("remember",plan,true),false);eq(lookup().saved,false)
  h.readOnly=false;assert(h.review:observe("remember",plan,true))
  h:reload();eq(lookup().saved,true)
  lacks(h.files[h.review.leaf],"go gate")
  plan.rooms[2]=22;eq(lookup().saved,false);plan.rooms[2]=12
  plan.commands[1]="go door";eq(lookup().saved,false);plan.commands[1]="go gate"
  plan.returnable=nil;eq(lookup().saved,false);plan.returnable=false
  plan.returnable=true;eq(lookup(),nil);plan.returnable=false
  for _,k in ipairs({"failures","drop","block"}) do plan[k]=true;eq(lookup(),nil);plan[k]=nil end
  h.current.id="local-2";eq(lookup().saved,false)
  h.current.id="local-1";eq(lookup().saved,true)
  assert(h.review:observe("remember",plan,false));h:reload()
  eq(lookup().saved,false)
end)

test("walk counts and stars use a confirmed character, never legacy traffic, another map or the last login",function()
  local h=fixture()
  h:room(11)
  h:room(12)
  h:room(13)
  assert(h.review:observe("flush"))
  local shared=h.review.leaf
  local body="R\t11\t100\t1\t0\t\nR\t12\t3\t0\t0\t\nV\t13\t40\n"
  local legacy="DGHUD-Review-1\t"..Storage.checksum(shared.."\n"..body).."\n"..body
  h.files[shared]=legacy
  h:reload()
  local function summary(only) return h.review:observe("summary",only) end
  eq(summary().visits,0); eq(#summary().rows,0);eq(summary().count,0)
  has(h:show("favorite import"),"Copied 1")
  has(h:show("favorite import"),"Copied 0")
  eq(summary().visits,0);eq(#summary().rows,0)
  eq(summary(true).rows[1].id,11)
  eq(h.files[shared],legacy)
  h:destination(12)
  local before=summary()
  eq(before.visits,1);eq(before.unique,1);eq(before.rows[1].id,12)
  eq(before.pins[11],true)
  local _,pending=h:room(13)
  h.character_entry_name="Muthulas"
  eq(h.review:observe("completed",pending,13),nil)
  eq(summary().visits,0);eq(summary().count,0)
  eq(h.review:observe("place",before.key,11,13),nil)
  has(h:show("favorite 13"),"Added")
  h:destination(11)
  h:reload()
  eq(summary().pins[13],true);eq(summary().rows[1].id,11);eq(summary().pins[11],nil)
  h.character_entry_started=false
  eq(summary(),nil);eq(h.review:observe("pins"),nil)
  has(h:show("favorite 13"),"Enter the game")
  h.character_entry_started=true;h.character_entry_name=nil;h.insight_identity="dACE"
  h:reload()
  eq(summary().pins[11],true);eq(summary().pins[13],nil)
  eq(summary().visits,1);eq(summary().rows[1].id,12)
  h.current.id="alternate";eq(summary().count,0);eq(summary().visits,0)
end)

-- Use genuine review files from the old per-collection reader. The
-- collection name is deliberately useless for determining provenance.
local earlier="56aea9456f102945f16dfdf93950262c204f8950299a4c84d4b3fc0b2015e834"
local function edition(h,key,when,digest)
  local item={id=key,created_at=when,name="Renamed",source={kind="library",
    publisher="DGHUD",slug="dghud-world-map",artifact_id=digest or require("sha256").hex(h.bytes)}}
  h.current=item;h.marker=item.id
  h.history=h.history or {}
  h.history[#h.history+1]=item
  function h.map_collections:list() return h.history end
  return item
end
local function legacy(h,item,who,rows)
  local key=item.id.."/"..item.created_at..(who and "/walker/"..who or "")
  local leaf="map-review-"..require("sha256").hex(key)..".tsv"
  local body=""
  for _,r in ipairs(rows) do body=body.."R\t"..r[1].."\t"..r[2].."\t"..r[3].."\t0\t\n" end
  h.files[leaf]="DGHUD-Review-1\t"..Storage.checksum(leaf.."\n"..body).."\n"..body
  return leaf
end
test("current World Map recovers earlier personal stars on login without changing existing pins or visit totals",function()
  local h=fixture()
  for n=11,16 do h:room(n) end
  local old=edition(h,"old",2,earlier)
  local prior=legacy(h,old,"dace",{{11,8,1},{12,1,1},{14,1,1},{16,0,1}})
  local original=h.files[prior]
  legacy(h,old,nil,{{13,0,1}})
  legacy(h,old,"deklan",{{15,0,1}})
  local latest=edition(h,"new",8)
  local existing=legacy(h,latest,"dace",{{12,3,1},{14,2,0},{16,0,0}})
  local recent=h.files[existing]
  h.review:observe("character")
  local p=h.review:observe("summary",true)
  eq(p.count,3);eq(p.visits,5);eq(p.unique,2);eq(#p.rows,3)
  eq(p.pins[11],true);eq(p.pins[12],true);eq(p.pins[14],true)
  eq(p.pins[13],nil);eq(p.pins[15],nil);eq(p.pins[16],nil)
  eq(h.files[prior],original);eq(h.files[existing],recent)
  eq(#h.review:observe("summary").rows,2)
  has(h:show("favorite list"),"#11 Bank")
  h.character_entry_name="Deklan";h.review:observe("character")
  eq(h.review:observe("summary").count,1);eq(h.review:observe("pins").pins[15],true)
  h.character_entry_name="Other";h.review:observe("character");eq(h.review:observe("summary").count,0)
  h.character_entry_name="DACE";h:reload();eq(h.review:observe("summary").count,3)
  eq(h.files[existing],recent)
end)
test("World Map stars survive replacement and deletion of the older copy, including removal of the last star",function()
  local h=fixture();h:room(11);h:room(12)
  local old=edition(h,"one",1)
  has(h:show("favorite 11"),"Added")
  local initial=h.review:observe("pins").key
  h.history={}
  local latest=edition(h,"two",2)
  h:reload();eq(h.review:observe("pins").pins[11],true)
  eq(h.review:observe("place",initial,11),nil)
  eq(h.review:observe("summary").visits,0)
  has(h:show("favorite 11"),"Removed")
  old.source.artifact_id=earlier;h.history[#h.history+1]=old
  legacy(h,old,"dace",{{11,2,1}})
  h:reload();eq(h.review:observe("summary").count,0)
  edition(h,"three",3)
  eq(h.review:observe("summary").count,0)
  has(h:show("favorite 12"),"Added")
  h.current=latest;h.marker=latest.id;h:reload()
  eq(h.review:observe("pins").pins[11],nil);eq(h.review:observe("pins").pins[12],true)
end)
test("World Map restoration excludes custom maps, forks, unknown revisions and unverified characters",function()
  local h=fixture();for i=11,16 do h:room(i) end
  local a=edition(h,"private",1,earlier);a.forked_from="source"
  local b=edition(h,"other",2,earlier);b.source.publisher="someone"
  local c=edition(h,"unverified",3,string.rep("a",64))
  local m=edition(h,"different",4,earlier);m.source.kind="local_map"
  for i,item in ipairs({a,b,c,m}) do legacy(h,item,"dace",{{10+i,0,1}}) end
  local previous=edition(h,"previous",5,earlier)
  legacy(h,previous,"dace",{{15,0,1},{999,0,1}})
  local latest=edition(h,"latest",6)
  h.character_entry_started=false;eq(h.review:observe("pins"),nil)
  h.character_entry_started=true;h.marker="unrelated";eq(h.review:observe("pins"),nil)
  h.marker=latest.id;eq(h.review:observe("summary").count,1)
  eq(h.review:observe("pins").pins[15],true)
  local fork=edition(h,"own",7);fork.forked_from=latest.id
  eq(h.review:observe("summary").count,0)
  has(h:show("favorite 16"),"Added")
  h.current=latest;h.marker=latest.id
  eq(h.review:observe("pins").pins[16],nil)
end)
test("recovery refuses corrupt records, retains current choices at capacity and never replaces a damaged favorite file",function()
  local h=fixture();for n=1,35 do h:room(n) end
  local old=edition(h,"older",1,earlier)
  local older=legacy(h,old,"dace",{{33,1,1},{34,1,1}})
  local damaged=edition(h,"damaged",2,earlier)
  local bad=legacy(h,damaged,"dace",{{35,0,1}})
  h.files[bad]=h.files[bad].."junk"
  local latest=edition(h,"latest",3)
  local rows={};for n=1,31 do rows[n]={n,0,1} end
  legacy(h,latest,"dace",rows)
  local p=h.review:observe("summary")
  eq(p.count,32);eq(p.pins[35],nil)
  for i=1,31 do eq(p.pins[i],true) end
  assert(h.files[older]);assert(h.files[bad]:match("junk$"))
  local file
  for k in pairs(h.files) do if k:match("^map%-favorites%-") then file=k end end
  assert(file);h.files[file]="damaged";h:reload()
  has(h:show("favorite 1"),"session only");eq(h.files[file],"damaged")
end)
test("a failed favorite write can be retried without importing deleted stars again",function()
  local h=fixture();h:room(11);h:room(12)
  local old=edition(h,"older",1,earlier)
  legacy(h,old,"dace",{{11,0,1}})
  edition(h,"latest",2);h.readOnly=true
  eq(h.review:observe("pins").pins[11],true)
  has(h:show("favorite 11"),"session only")
  h.readOnly=false;assert(h.review:observe("flush"))
  h:reload();eq(h.review:observe("summary").count,0)
end)

local Travel=require("travel")
local Planner=require("world_preview")
local function journey()
  local h=fixture()
  for _,n in ipairs({2,3,4,5,1}) do h:room(n,{},1,"Room "..n) end
  h.rooms[1].edges={e=2,w=3};h.rooms[2].edges={e=5}
  h.rooms[3].edges={s=4};h.rooms[4].edges={w=5};h.rooms[5].edges={n=1}
  local api=h.map.api
  local get=api.getRoomUserData
  function api.getRoomUserData(n,key)
    if key=="dghud.environment" then return n==2 and "Freshwater" or "Plains" end
    if key=="dghud.chart.detail" then return h.rooms[n].detail or "" end
    return get(n,key)
  end
  function api.setRoomUserData(n,key,value)
    assert(key=="dghud.chart.detail");h.rooms[n].detail=value;return true
  end
  h.started=true;h.world_runtime=true;h.map_review=h.review
  h.walker={active=function() return false end}
  h.routeShape=require("main").routeShape
  function h.adapter:getGMCP() return {Room={Info={num=h.gmcp or 1,name="Room 1"}},Char={Vitals={fatigue=h.fatigue or 5,fatigue_max=100}}} end
  return h
end

test("travel chooses the shortest path or a faster overland route and honors hazards",function()
  local h=journey()
  h.fatigue=80
  h.rooms[2].detail="Swimming (aqua)"
  local function plan(mode)
    Travel.action(h,mode)
    return Planner.compute(h,5)
  end
  local short=assert(plan("shortest"))
  eq(short.steps,2);eq(short.wetSteps,1);eq(short.seconds,6)
  local fast=assert(plan("fastest"));eq(fast.steps,3);eq(fast.wetSteps,0)
  eq(assert(plan("dry")).rooms[2],3)
  Travel.action(h,"danger 4")
  eq(Planner.compute(h,5),nil)
  eq(assert(plan("shortest")).rooms[2],2)
  h.map.api.hasExitLock=function(n,c) return n==1 and c=="e" end
  eq(Planner.compute(h,5),nil)
  Travel.action(h,"danger 4")
  eq(assert(plan("shortest")).rooms[2],3)
end)

test("travel flags, home, coverage and trip times survive reload without crossing characters",function()
  local h=journey()
  Travel.action(h,"dry"); Travel.action(h,"sethome"); Travel.action(h,"danger 2")
  local r=h.review
  local route={rooms={1,3,4},commands={"w","s"}}
  h.walker.route=route
  r:observe("depart",route)
  for i=1,2 do
    h.walker.index=i
    local _,t=h:room(route.rooms[i+1],{},1)
    r:observe("cover",t)
    r:observe("step",route.rooms[i+1],i==1 and "w" or "swim s")
  end
  h:reload()
  local t=assert(h.review:observe("travel"))
  eq(t.mode,"dry");eq(t.home,1);eq(t.danger[2],true);eq(t.steps,2);eq(t.swims,1)
  eq(t.recent[1].from,1);eq(t.recent[1].to,4);eq(t.covered[3],true)
  h.character_entry_name="Declan"
  local other=h.review:observe("travel")
  eq(other.mode,"standard");eq(other.home,nil);eq(other.steps,0);eq(#other.recent,0)
  h.character_entry_name="Dace";h.current.id="other"
  eq(h.review:observe("travel").home,nil)
end)

test("treading water requires current GMCP and keeps service details",function()
  local h=journey()
  h.rooms[1].detail="Trainer"
  local line="You are treading water quite uncomfortably!"
  h.gmcp=2;eq(Travel.mark(h,line),nil)
  h.gmcp=1;eq(Travel.mark(h,'Someone says, "'..line..'"'),nil)
  eq(Travel.mark(h,line),1);eq(Travel.mark(h,line),1)
  eq(h.rooms[1].detail,"Trainer · Swimming (aqua)")
  eq(Travel.water(h.map.api,1),true)
  h.rooms[3].detail="Fountain"
  eq(Travel.water(h.map.api,3),false)
  eq(Travel.fatigue(h),5)
end)

test("nearest services follow reachable routes and waypoints validate before starting",function()
  local h=journey()
  h.rooms[2].name="Stream bank"
  h.rooms[3].name="Merchant Walk"
  h.rooms[4].detail="Shop · Bank"
  eq(Travel.service("bank")(h.map.api,2),false)
  eq(Travel.service("merchant")(h.map.api,3),false)
  eq(Travel.service("merchant")(h.map.api,4),true)
  h.repairs={orders={{room=3,shop="Merchant Walk"}}}
  eq(Travel.service("repair",h)(h.map.api,3),true)
  Travel.action(h,"shortest")
  eq(assert(Planner.nearest(h,"bank")).destination,4)
  local count=0
  function h:walkTo(id,r) count=count+1;eq(id,5);eq(r.rooms[2],3);eq(r.rooms[3],4);return true end
  Travel.action(h,"via 3 999");eq(count,0)
  Travel.action(h,"via 3 4 5");eq(count,1)
  Travel.action(h,"via 3 4;5");eq(count,1)
  Travel.action(h,"via 3 5","old");eq(count,1)
end)

test("recovery detours once only on a confirmed rejection and cancels stale callbacks",function()
  local h=journey()
  Travel.action(h,"shortest")
  local b={reason="wrong direction",confirmedFailure=true,from=1,command="e",destination=5}
  h.walker.last_interruption=b
  local callback,count=nil,0
  function h.adapter:schedule(_,fn) callback=fn;return 1 end
  function h.adapter:reportQuickAction() end
  function h:walkTo(n,r,_,retry) eq(n,5);eq(r.rooms[2],3);eq(retry,true);count=count+1;return true end
  Travel.recover(h,b);Travel.cancel(h);callback();eq(count,0)
  Travel.recover(h,b);h.gmcp=3;callback();eq(count,0);h.gmcp=1
  callback=nil;b.reason="The ork blocks you from leaving!"
  Travel.recover(h,b);eq(callback,nil)
  b.reason="movement timed out";Travel.recover(h,b);eq(callback,nil)
  b.requirement="search";b.reason="Search timed out";Travel.recover(h,b);eq(callback,nil)
  b.failed_to=2;b.reason="No path found after 5 searches"
  Travel.recover(h,b);assert(callback);Travel.cancel(h);callback();eq(count,0)
  b.requirement=nil;b.failed_to=nil
  b.reason="wrong direction";Travel.recover(h,b);callback();eq(count,1)
  callback=nil;Travel.recover(h,b);eq(callback,nil)
end)

test("low fatigue selects dry land first without overriding the saved mode or stranding a swimmer",function()
  local h=journey()
  h.rooms[2].detail="Swimming (aqua)"
  Travel.action(h,"shortest")
  h.fatigue=25
  eq(assert(Planner.compute(h,5)).rooms[2],2)
  h.fatigue=24
  eq(assert(Planner.compute(h,5)).rooms[2],3)
  eq(h.review:observe("travel").mode,"shortest")
  Travel.action(h,"standard")
  eq(assert(Planner.compute(h,5)).rooms[2],3)
  Travel.action(h,"danger 4")
  local route=assert(Planner.compute(h,5))
  eq(route.commands[2],"swim e")
  Travel.action(h,"dry");eq(Planner.compute(h,5),nil)
end)

test("freshwater shallows and named shore exits use walking time in previews and live progress",function()
  local h=journey()
  h.fatigue=80
  Travel.action(h,"fastest")
  local path=assert(Planner.compute(h,5))
  eq(path.rooms[2],2);eq(path.wetSteps,0);eq(path.seconds,1)
  h.rooms[2].detail="Swimming (aqua)"
  local eta={}
  local wet,total,secs=Travel.estimate(h.map.api,{rooms={1,2,5},commands={"e","go shore"}},1,nil,eta)
  eq(wet,0);eq(total,1);eq(secs,0);eq(eta[2],1)
  local plan={rooms={1,2,5},commands={"e","e"}}
  wet,total,secs=Travel.estimate(h.map.api,plan,1,{walk=400,swim=2300},eta)
  eq(total,3);eq(wet,1);eq(secs,3);eq(eta[1],3)
  h.review:observe("travel").pace={walk=700,swim=1100}
  eq(assert(Planner.compute(h,5)).rooms[2],2)
end)

test("emergency shore requires a matching preview and bypasses only swimming for that one route",function()
  local h=journey()
  h.rooms[1].detail="Swimming (aqua)"
  h.walkTo=require("main").walkTo
  local calls=0
  function h.walker:start(route,to)
    calls=calls+1;eq(route.commands[1],"swim w");eq(to,3);return true
  end
  Travel.action(h,"dry")
  has(Travel.action(h,"escape 3"),"preview")
  has(Travel.action(h,"shore"),"escape 3")
  eq(h.review:observe("travelSummary").shore,3)
  eq(calls,0)
  has(Travel.action(h,"escape 3"),"Heading")
  eq(calls,1);eq(h.review:observe("travel").mode,"dry")
  h.fatigue=10
  function h.adapter:reportQuickAction() error("redundant shore prompt during escape") end
  Travel.warning(h,{origin=1,expected=3},"swim w")
  h.fatigue=80
  has(Travel.action(h,"escape 3"),"preview")
  has(Travel.action(h,"via 3"),"No dry")
  has(Travel.action(h,"shore"),"escape 3")
  h.shoreOffer.expires=os.time()-1
  has(Travel.action(h,"escape 3"),"expired")
  Travel.action(h,"shore");h.gmcp=4
  has(Travel.action(h,"escape 3"),"preview");h.gmcp=1
  Travel.action(h,"shore");h.character_entry_name="Bee"
  has(Travel.action(h,"escape 3"),"preview");h.character_entry_name="Dace"
  Travel.action(h,"shore");h.rooms[3].detail="Fall risk"
  has(Travel.action(h,"escape 3"),"preview");h.rooms[3].detail=nil
  Travel.action(h,"shore");h.map.api.hasExitLock=function(n,c) return c=="w" end
  has(Travel.action(h,"escape 3"),"preview");h.map.api.hasExitLock=nil
  Travel.action(h,"shore");h.review:observe("travel").danger[3]=true
  has(Travel.action(h,"escape 3"),"preview")
  eq(calls,1)
end)

test("learned walking and swimming pace ignores unconfirmed moves and long stalls and survives a reload",function()
  local h=journey()
  local r=h.review
  function h.adapter:chatSoundTime() return h.now end
  local plan={rooms={1,2,5,1,2,5},commands={"e","swim e","n","e","swim e"}}
  h.walker.route=plan
  r:observe("depart",plan)
  for i,delta in ipairs({0,.32,3.2,48,.78}) do
    h.walker.index,h.walker.origin=i,plan.rooms[i]
    h.now=h.now+delta
    r:observe("moving",plan.commands[i])
    if i~=4 then r:observe("step",plan.rooms[i+1],plan.commands[i]) end
  end
  local pace=r:observe("travel").pace
  eq(pace.walkCount,1);eq(pace.walk,320);eq(pace.swimCount,1);eq(pace.swim,3200)
  h:reload()
  eq(h.review:observe("travel").pace.swim,3200)
  h.character_entry_name="Other"
  eq(h.review:observe("travel").pace.swim,5000)
  h.character_entry_name="Dace";h.current.id="second"
  eq(h.review:observe("travel").pace.walk,500)
end)
