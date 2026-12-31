local World = require("world_map")
local Collections = require("map_collections")
local SHA = require("sha256")
local null = {}
local title = "Dragons Gate World Map"
local path = "/test profile/DragonsGateHUD/WorldMap.json"
local dir = "/test profile/DGHUDData/map-collections"
local marker = "world-map-introduced-v1"

local function document()
  return {format="dghud-world", version=1, game="dragons-gate", zones={
    {id="west", zone="Market", rooms={
      {id="20", x=1, y=-2, z=1, name="Bank", area=9, services={"bank"},
        exits={east=30,northeast=null,down=null,northwest=null}, special={{cmd="go door",to=10}}},
      {id=30, x=2, y=-2, z=1, name="", exits={west=20}},
    }, labels={{id="one",text="Market",x=0,y=0,z=1,align="right"}}},
    {id="east", zone="Gate", rooms={{id=10,x=1,y=-2,z=1,name="Gate"}}},
  }}
end

local function packageFor(f, raw, previous)
  f.bytes = raw or '{"test":1}'
  f.digest = SHA.hex(f.bytes)
  return World.new({
    digest=f.digest, previous=previous, home=function() return "/test profile/" end,
    fs=f.fs, json_null=null,
    read=function(file) f.path=file; return f.bytes end,
    decode=function(bytes)
      f.decodes=f.decodes+1
      if f.malformed then error("bad JSON") end
      return f.document
    end,
  })
end

local function snapshot(id, rooms)
  return {path=dir.."/"..id..".dat", sha256=string.rep("a",64), bytes=42, room_count=rooms}
end

local function fixture()
  local f = {files={["collections.json"]="file"},fs={},document=document(),decodes=0,
    scheduled={}, rooms={},owners={},metadata={},areas={},labels={},installs=0,switches=0,shown=0,
    enabled=true,started=true,world_new_profile=true,map_collection_unsafe=false,
    automapper={},walker={},adapter={},map={api={}},special_transition={}}
  local count=0
  f.map_collections=assert(Collections.new(nil, {clock=function() return 123 end,
    id_factory=function() count=count+1; return "m"..count end}))
  local manager=f.map_collections
  f.original=assert(manager:create("My Maps"))
  assert(manager:setActive(f.original.id))
  function f:save() f.saved=manager:exportState() end
  f:save()
  function f.fs.dir(directory)
    assert(directory==dir)
    local value
    return function() value=next(f.files,value); return value end
  end
  function f.fs.attributes(file, key)
    assert(file==dir.."/"..marker and key=="mode")
    return f.files[marker]
  end
  function f.fs.mkdir(file)
    assert(file==dir.."/"..marker)
    if f.full or f.files[marker] then return nil end
    f.files[marker]="directory"
    return true
  end
  function f.adapter:mapCollectionDirectory() return dir end
  function f.adapter:loadMapCollectionIndex() return f.saved, f.indexError end
  function f.adapter:schedule(delay, fn)
    assert(delay>=0); f.scheduled[#f.scheduled+1]=fn
    return #f.scheduled
  end
  function f:flush()
    local jobs=f.scheduled; f.scheduled={}
    for _,job in ipairs(jobs) do job() end
  end
  function f:worldPicker(first) eq(first,true); self.shown=self.shown+1; return true end
  function f:mapperEnabled() return self.enabled end
  function f:storeMapperEnabled(value)
    if self.failSetting then return nil,"settings locked" end
    self.enabled=value
    return true
  end
  function f:applyMapperEnabled(wasEnabled)
    eq(wasEnabled,false)
    self.redrawn=manager:active().id
  end
  function f.walker:active() return f.walking==true end
  function f.special_transition:pending() return f.transition end
  function f.map.api.getRooms() return f.rooms end
  function f.map.api.getAllMapUserData() return f.metadata end
  function f.map.api.getAreaTable() return f.areas end
  function f.map.api.getMapLabels(id) return f.labels end
  function f.map:isOwned(id) return f.owners[id]==true end
  function f:installMapCollection(name,source,model,details,previousCopy)
    self.installs=self.installs+1
    if self.failInstall then return nil,"backup failed" end
    self.model,self.details=model,details
    local previous=manager:active()
    if not previous.snapshot then assert(manager:updateSnapshot(previous.id,snapshot(previous.id,0))) end
    local item=assert(manager:create(name,source,true))
    assert(manager:updateSnapshot(item.id,snapshot(item.id,#model.rooms)))
    if previousCopy then assert(manager:preserveCopy(previousCopy,item.id)) end
    assert(manager:setActive(item.id))
    self.rooms,self.owners={},{}
    for _,room in ipairs(model.rooms) do self.rooms[room.id]=room.name; self.owners[room.id]=true end
    self:save()
    return manager:active()
  end
  function f:switchMapCollection(id)
    self.switches=self.switches+1
    if self.failSwitch then return nil,"snapshot failed" end
    assert(manager:setActive(id)); self:save()
    return manager:active()
  end
  local world=packageFor(f)
  return f,world,manager
end

local function rejected(value,err)
  eq(value,nil); assert(type(err)=="string" and #err>0)
  assert(not err:lower():find("chart",1,true),err)
end

test("World Map preview uses converted geometry and labels without reading or changing the current map",function()
  local f,w,m=fixture()
  f.enabled=false; f.map=nil; f.map_collections=nil; f.map_collection_unsafe=true
  eq(w.available(f),true); eq(f.path,path)
  local data=assert(w.preview(f))
  eq(data.current,nil); eq(#data.rooms,3); eq(data.rooms[1].id,10)
  local bank=data.rooms[2]
  eq(bank.id,20); eq(bank.name,"Bank"); eq(bank.x,3); eq(bank.y,6); eq(bank.z,1)
  eq(bank.symbol,"$"); eq(bank.detail,"Bank"); eq(data.areas[tostring(bank.area)],"Market")
  eq(data.areas[tostring(data.rooms[1].area)],"Gate"); eq(data.rooms[3].name,"Room")
  eq(table.concat(bank.exits,","),"30"); eq(table.concat(bank.special,","),"10")
  eq(table.concat(bank.stubs,","),"2,3,10"); eq(bank.special_exits,nil)
  local label=data.labels[1]
  eq(label.area,bank.area); eq(label.text,"Market"); eq(label.align,"right")
  assert(label.width>0 and label.height>0)
  bank.name="edited"; label.text="edited"
  local again=assert(w.preview(f))
  eq(again.rooms[2].name,"Bank"); eq(again.labels[1].text,"Market")
  eq(m:active().id,f.original.id); eq(f.installs,0); eq(f.switches,0); eq(f.files[marker],nil)
end)

test("World Map verifies the exact package bytes before decoding, including after a successful preview",function()
  local f,w=fixture()
  local calls=0
  function f.adapter:verifyWorldData(file,bytes,digest)
    calls=calls+1
    return file==path and digest==f.digest and SHA.hex(bytes)==digest
  end
  assert(w.preview(f)); eq(calls,1)
  f.bytes="other"; eq(w.available(f),false); eq(calls,2); eq(f.decodes,1)
  rejected(w.preview(f)); rejected(w.use(f)); eq(f.installs,0)
  for _,bad in ipairs({"",string.rep("x",10*1024*1024+1),false}) do
    f.bytes=bad; eq(w.available(f),false)
  end
  f.bytes=nil; eq(w.available(f),false); eq(f.decodes,1)
  eq(World.new({digest="not configured"}).available(f),false)
end)

test("World Map rejects malformed, empty, ambiguous or unsafe package content before any transaction",function()
  for _,damage in ipairs({
    function(f) f.malformed=true end,
    function(f) f.document.game="other" end,
    function(f) f.document.owner="private" end,
    function(f) f.document.zones[1].rooms[1].notes="private" end,
    function(f) f.document.zones[1].rooms[1].services={[2]="bank"} end,
    function(f) f.document.zones[1].rooms[1].walked={east="yes"} end,
    function(f) f.document.zones={} end,
    function(f) f.document.zones[1].rooms[1].id=10 end,
    function(f) f.document.zones[1].rooms[1].special[1].cmd="go door;quit" end,
    function(f) f.document.zones[1].rooms[1].special[2]={cmd="go door",to=30} end,
    function(f) f.document.zones[1].rooms[1].exits.east=999 end,
    function(f) f.document.zones[1].labels[1].text="bad\0label" end,
    function(f) f.adapter.verifyWorldData=function() error("unavailable") end end,
  }) do
    local f,w=fixture(); damage(f)
    eq(w.available(f),false); rejected(w.preview(f)); rejected(w.use(f))
    w.start(f); f:flush(); eq(f.shown,0); eq(f.installs,0); eq(f.files[marker],nil)
  end
end)

test("World Map defers first install, preserves the blank collection and reuses the working copy",function()
  local f,w,m=fixture()
  f.metadata["dghud.legacy_room_names_schema"]="1"; f.areas.Default=-1
  w.start(f); w.start(f); eq(f.installs,0); eq(f.decodes,0)
  f:flush()
  eq(f.installs,1); eq(f.shown,0); eq(#m:list(),2); eq(f.files[marker],"directory")
  local item=m:active()
  eq(item.editable,true); eq(item.name,title); eq(item.source.kind,"library")
  eq(item.source.publisher,"DGHUD"); eq(item.source.slug,"dghud-world-map")
  eq(item.source.artifact_id,f.digest); eq(f.model.provenance.artifact_id,f.digest)
  eq(f.model.provenance.publisher,"DGHUD"); eq(f.model.provenance.slug,"dghud-world-map")
  eq(f.model.provenance.verified,false); eq(f.details.stats.rooms,3); eq(#f.details.stubs,3)
  eq(m:get(f.original.id).snapshot.room_count,0)
  eq(assert(w.use(f)).id,item.id); eq(f.installs,1); eq(f.switches,0)
  assert(m:setActive(f.original.id)); f:save()
  w.start(f); f:flush(); eq(m:active().id,f.original.id); eq(f.shown,0)
  eq(assert(w.use(f)).id,item.id); eq(f.switches,1)
end)

test("Unknown map revisions with a missing prompt marker never replace the selected map",function()
  for _,variation in ipairs({"active","inactive","renamed","fork","read-only"}) do
    local f,w,m=fixture()
    local first=assert(w.use(f))
    if variation=="inactive" then assert(m:setActive(f.original.id)) end
    if variation=="renamed" then assert(m:rename(first.id,"My places")) end
    if variation=="fork" then
      local fork=assert(m:fork(first.id,"My edit"))
      assert(m:setActive(fork.id)); assert(m:remove(first.id))
    end
    f:save()
    local selected=m:active().id
    f.files[marker]=nil; f.full=variation=="read-only"; f.world_new_profile=false
    local upgrade=packageFor(f,'{"test":2}')
    local reads=0
    function f.map.api.getRooms() reads=reads+1; return f.rooms end
    upgrade.start(f); f:flush()
    eq(reads,0); eq(f.decodes,1); eq(f.shown,0); eq(f.installs,1); eq(f.switches,0)
    eq(m:active().id,selected)
    eq(f.files[marker],nil)
  end
end)

test("World Map choice still appears for unrelated maps with the same name",function()
  local f,w,m=fixture()
  assert(m:rename(f.original.id,title)); assert(m:updateSnapshot(f.original.id,snapshot(f.original.id,1)))
  f.rooms[5]="Home"; f.owners[5]=true; f:save()
  w.start(f); f:flush(); eq(f.shown,1); eq(f.installs,0)
end)

test("World Map reselect and switch reuse local data without decoding the package again",function()
  local f,w,m=fixture()
  local selected=assert(w.use(f))
  f.path=nil; f.bytes=nil
  eq(assert(w.use(f)).id,selected.id); eq(f.path,nil); eq(f.switches,0)
  assert(m:setActive(f.original.id)); f:save()
  eq(assert(w.use(f)).id,selected.id); eq(f.path,nil); eq(f.switches,1); eq(f.installs,1)
end)

test("World Map shows the choice once per profile without resetting a saved selection on new revisions",function()
  local f,w,m=fixture()
  f.world_new_profile=false
  w.start(f); f:flush(); eq(f.shown,1); eq(f.installs,0); eq(m:active().id,f.original.id)
  local nextVersion=packageFor(f,'{"test":2}')
  nextVersion.start(f); f:flush(); eq(f.shown,1); eq(f.installs,0)
  local other,second=fixture()
  other.world_new_profile=false
  second.start(other); other:flush(); eq(other.shown,1)
  local third,thirdWorld=fixture()
  thirdWorld.start(third); assert(thirdWorld.keep(third)); third:flush()
  eq(third.shown,0); eq(third.installs,0); eq(third.switches,0)
end)

test("World Map never guesses a profile is fresh from a blank room list",function()
  for _,change in ipairs({
    function(f) f.world_new_profile=nil end,
    function(f) f.files["orphan.dat"]="file" end,
    function(f) f.metadata.personal="notes" end,
    function(f) f.areas.Home=9 end,
    function(f) f.areas.Default=-1; f.labels[1]="old" end,
    function(f) f.rooms[1]="Home"; f.owners[1]=true end,
    function(f,m) assert(m:create("Second")) end,
    function(f,m) assert(m:updateSnapshot(f.original.id,snapshot(f.original.id,0))) end,
    function(f,m) assert(m:rename(f.original.id,"Personal")) end,
  }) do
    local f,w,m=fixture(); w.start(f); change(f,m); f:save(); f:flush()
    eq(f.installs,0); eq(f.switches,0); eq(m:active().id,f.original.id); eq(f.shown,1)
  end
end)

test("World Map rejects unsafe, stale, busy and malformed profiles even after the timer is queued",function()
  for _,change in ipairs({
    function(f) f.enabled=false end,
    function(f) f.started=false end,
    function(f) f.update_handoff=true end,
    function(f) f.map_collection_unsafe=true end,
    function(f) f.canChangeMap=function() return nil,"blocked" end end,
    function(f) f.map_collections=nil end,
    function(f) f.rooms={[0]="Bad ID"} end,
    function(f) f.rooms={["1"]="Bad key"} end,
    function(f) f.rooms={[7]=false} end,
    function(f) f.map.api.getRooms=function() return {},"failed" end end,
    function(f) f.rooms=nil end,
    function(f) f.map.api.getRooms=function() error("unavailable") end end,
    function(f) f.walking=true end,
    function(f) f.walker.expected=77 end,
    function(f) f.automapper.pending={} end,
    function(f) f.automapper.direction_queue={"s"} end,
    function(f) f.automapper.queue={{}} end,
    function(f) f.transition={} end,
    function(f) f.cleanup={busy=true} end,
    function(f) f.pending_map_import={} end,
    function(f) f.saved=nil end,
    function(f) f.saved.schema=2 end,
    function(f) f.indexError="recovered from backup" end,
    function(f) f.saved.collections[1].name="Changed on disk" end,
    function(f,m) assert(m:updateSnapshot(f.original.id,snapshot(f.original.id,2))); f:save() end,
  }) do
    local f,w,m=fixture(); w.start(f); change(f,m); f:flush()
    rejected(w.use(f)); eq(f.installs,0); eq(f.switches,0); eq(f.shown,0)
    eq(f.files[marker],nil); eq(m:active().id,f.original.id)
  end
end)

test("World Map only leaves native and mixed maps on explicit request, including a repeat switch",function()
  for _,mixed in ipairs({true,false}) do
    local f,w,m=fixture()
    f.rooms={[7]="Personal"}
    if mixed then f.rooms[8]="Mine"; f.owners[8]=true end
    w.start(f); f:flush()
    eq(f.shown,0); eq(f.installs,0); eq(f.switches,0); eq(f.files[marker],nil)
    local rooms,owners=f.rooms,f.owners
    f.failInstall=true
    rejected(w.use(f)); eq(m:active().id,f.original.id); eq(f.rooms,rooms); eq(f.owners[7],nil)
    f.failInstall=false
    local item=assert(w.use(f))
    eq(item.name,title); eq(owners[7],nil)
    assert(m:setActive(f.original.id)); f.rooms,f.owners=rooms,owners; f:save()
    eq(assert(w.use(f)).id,item.id); eq(f.switches,1); eq(#m:list(),2)
  end
end)

test("World Map acknowledges only a displayed notice and ignores a cancelled startup",function()
  local f,w=fixture()
  f.world_new_profile=false
  local open=f.worldPicker
  f.worldPicker=function() return nil end
  w.start(f); f:flush(); eq(f.files[marker],nil)
  f.worldPicker=open
  w.start(f); f:flush(); eq(f.shown,1); eq(f.files[marker],"directory")
  local other,world=fixture()
  world.start(other)
  other.map_collections=assert(Collections.new(other.saved))
  other:flush(); eq(other.shown,0); eq(other.installs,0)
  other.enabled=false; world.start(other); eq(#other.scheduled,0)
end)

test("World Map refuses changed bytes during native verification and an unloaded active copy",function()
  local f,w=fixture()
  function f.adapter:verifyWorldData() f.bytes="replacement"; return true end
  rejected(w.use(f)); eq(f.decodes,0); eq(f.installs,0)
  local other,world=fixture()
  local selected=assert(world.use(other))
  function other.adapter:mapCollectionMarker() return "wrong" end
  rejected(world.use(other)); eq(other.installs,1); eq(other.switches,0)
  function other.adapter:mapCollectionMarker() return selected.id end
  eq(assert(world.use(other)).id,selected.id)
end)

test("World Map keeps edited revisions and named forks independent, including when the original is gone",function()
  local f,w,m=fixture()
  local root=assert(w.use(f))
  assert(m:rename(root.id,"Personal discoveries"))
  local edited=snapshot(root.id,59); edited.sha256=string.rep("f",64)
  assert(m:updateSnapshot(root.id,edited))
  local fork=assert(m:fork(root.id,title)); assert(m:setActive(fork.id)); f:save()
  eq(assert(w.use(f)).id,root.id); eq(f.switches,1); eq(f.installs,1)
  assert(m:setActive(fork.id)); f:save()
  local newer=packageFor(f,'{"test":2}')
  newer.start(f); f:flush(); eq(m:active().id,fork.id); eq(f.installs,1)
  local item=assert(newer.use(f))
  assert(item.id~=root.id and item.id~=fork.id and item.name~=title)
  eq(item.source.artifact_id,f.digest); eq(m:get(root.id).snapshot.sha256,edited.sha256)
  eq(m:get(root.id).name,"Personal discoveries"); eq(m:get(fork.id).name,title)
  eq(assert(newer.use(f)).id,item.id); eq(f.installs,2)
  local copy=assert(m:fork(item.id,"Copy")); assert(m:setActive(copy.id))
  assert(m:remove(item.id)); f:save()
  local replacement=assert(newer.use(f))
  assert(replacement.id~=copy.id); eq(f.installs,3); eq(m:get(copy.id).name,"Copy")
end)

test("World Map fails closed on duplicate identities, full collections and failed transactions",function()
  local f,w,m=fixture()
  f.failInstall=true
  local value,err=w.use(f); eq(value,nil); eq(err,"backup failed")
  eq(m:active().id,f.original.id); eq(f.files[marker],nil)
  f.failInstall=false; local root=assert(w.use(f))
  assert(m:setActive(f.original.id)); f:save(); f.failSwitch=true
  value,err=w.use(f); eq(value,nil); eq(err,"snapshot failed"); eq(m:active().id,f.original.id)
  assert(m:create("Another",root.source)); f:save()
  rejected(w.use(f)); eq(f.installs,2); eq(f.switches,1)
  local full,world,manager=fixture()
  for i=2,100 do assert(manager:create("Other "..i)) end
  full:save(); rejected(world.use(full)); eq(full.installs,0); eq(#manager:list(),100)
end)

test("World Map checks notice storage and falls back to a command notice if the panel is absent",function()
  local f,w=fixture(); f.world_new_profile=false
  f.files[marker]="file"; rejected(w.keep(f)); w.start(f); f:flush(); eq(f.shown,0)
  f.files[marker]=nil; f.full=true; rejected(w.keep(f)); eq(f.files[marker],nil)
  f.full=false; f.worldPicker=nil
  function f:reportMapTransfer(message)
    self.message=message
    return true
  end
  w.start(f); f:flush()
  for _,word in ipairs({"preview","use","keep"}) do assert(f.message:find("dghud map world "..word,1,true)) end
  eq(f.files[marker],"directory")
end)

test("confirmed reset from mapper off loads the packaged map and keeps the original",function()
  local f,w,m=fixture()
  f.enabled=false
  f.rooms[92]="My own room"
  f.deferred_restore=function() assert(f.enabled); f.restored=true; f.deferred_restore=nil end
  local fresh=assert(w.reset(f))
  eq(f.restored,true); eq(f.enabled,true); eq(f.redrawn,fresh.id)
  eq(f.decodes,1); eq(f.installs,1); eq(f.switches,0)
  eq(m:active().id,fresh.id); assert(m:get(f.original.id).snapshot)
  eq(f.files[marker],"directory"); eq(assert(w.use(f)).id,fresh.id)
  eq(#m:list(),2)
end)

test("reset preserves edited and forked maps while normal Use selects only the fresh base",function()
  local f,w,m=fixture()
  local old=assert(w.use(f))
  assert(m:rename(old.id,"My explored map"))
  local fork=assert(m:fork(old.id,"My fork"))
  local prior=m:get(old.id).snapshot
  f.rooms[20]="Custom name"; f:save()
  local fresh=assert(w.reset(f))
  assert(fresh.id~=old.id); eq(f.rooms[20],"Bank"); eq(m:get(fork.id).forked_from,old.id)
  eq(m:get(old.id).name,"My explored map"); eq(m:get(old.id).snapshot.path,prior.path)
  eq(m:get(old.id).forked_from,fresh.id); eq(fresh.forked_from,nil)
  assert(Collections.validate(f.saved))
  assert(f:switchMapCollection(f.original.id))
  eq(assert(w.use(f)).id,fresh.id)
  local second=assert(w.reset(f))
  assert(second.name~=fresh.name); eq(assert(w.use(f)).id,second.id)
  eq(#m:list(),5); eq(f.installs,3)
end)

test("reset fails closed on an unsafe map, bad package, busy walk, incomplete restore or storage failure",function()
  for _,scenario in ipairs({"unsafe","busy","setting","package","restore","index","backup","partial","handoff"}) do
    local f,w,m=fixture()
    local prior=assert(w.use(f))
    f.enabled=false
    if scenario=="unsafe" then f.map_collection_unsafe=true
    elseif scenario=="busy" then f.walking=true
    elseif scenario=="setting" then f.failSetting=true
    elseif scenario=="package" then f.bytes="different"
    elseif scenario=="restore" then f.deferred_restore=function() f.map_collection_unsafe=true end
    elseif scenario=="index" then f.indexError="unreadable"
    elseif scenario=="backup" then f.failInstall=true
    elseif scenario=="partial" then f.rooms[20]=nil
    elseif scenario=="handoff" then f.update_handoff=true end
    rejected(w.reset(f))
    eq(f.enabled,false); eq(f.redrawn,nil); eq(m:active().id,prior.id)
    eq(m:get(prior.id).forked_from,nil); eq(#m:list(),2)
    eq(f.installs,scenario=="backup" and 2 or 1)
  end
end)

test("World Map picker paints before install, coalesces duplicate clicks and cancels stale choices",function()
  local picker=require("world_picker")
  local original=package.loaded.world_map
  local ok,err=pcall(function()
    for _,scenario in ipairs({"normal","keep","cancel","shutdown","update","changed","walking","failure"}) do
      local f,w,m=fixture()
      package.loaded.world_map=w
      local messages={}
      function f:reportMapTransfer(message) messages[#messages+1]=message end
      function f.adapter:reportCommandError(message) f.problem=message end
      assert(picker.action(f,"use")); assert(picker.action(f,"use"))
      eq(#f.scheduled,1); eq(f.installs,0); eq(f.decodes,0); eq(#messages,1)
      if scenario=="keep" then assert(picker.action(f,"keep"))
      elseif scenario=="cancel" then picker.cancel(f)
      elseif scenario=="shutdown" then f.started=false
      elseif scenario=="update" then f.update_handoff=true
      elseif scenario=="changed" then assert(m:setActive(assert(m:create("Other")).id)); f:save()
      elseif scenario=="walking" then f.walking=true
      elseif scenario=="failure" then f.failInstall=true end
      f:flush(); eq(f.world_use_timer,nil)
      if scenario=="normal" then
        eq(f.installs,1); eq(#messages,2); assert(messages[2]:find("Now using",1,true))
      elseif scenario=="failure" then
        eq(m:active().id,f.original.id); eq(f.problem,"backup failed"); eq(#messages,1)
      else
        eq(f.installs,0); eq(f.decodes,0); eq(#messages,1)
      end
    end
  end)
  package.loaded.world_map=original
  if not ok then error(err,0) end
end)

test("World Map credit fits both pickers and opens the site only on a deliberate click",function()
  local picker=require("world_picker")
  local oldGeyser,oldSize,oldUrl=Geyser,getMainWindowSize,openUrl
  local ok,why=pcall(function()
    local hud={started=true,view={},closeLargeMap=function() end}
    local labels,opened
    Geyser={Label={}}
    function Geyser.Label:new(item)
      labels[item.name:match("[^.]+$")]=item
      function item:echo(s) self.html=s end
      function item:setClickCallback(fn) self.click=fn end
      function item:show() end
      item.hide,item.raise,item.setStyleSheet=item.show,item.show,item.show
      return item
    end
    openUrl=function(url) opened=url end
    for _,size in ipairs({{280,300},{375,360},{496,340},{1440,900}}) do
      getMainWindowSize=function() return size[1],size[2] end
      for _,notice in ipairs({false,true}) do
        labels,opened={},nil
        assert(picker.open(hud,notice))
        local panel,keep,credit,site=labels.panel,labels.keep,labels.credit,labels.website
        local text=(credit.html.." "..site.html):gsub("<br>"," "):gsub("<[^>]+>","")
        eq(text,"6,144 rooms across 32 areas. World Map layout and labels are in large part from the Merlin Client starter map, mapped by Daemon. Used with permission. See merlinclient.com.")
        assert(keep.y+keep.height<=credit.y and credit.y+credit.height<=site.y)
        assert(site.y+site.height<=panel.y+panel.height and panel.y+panel.height<=size[2])
        if notice then eq(labels.reset,nil)
        else
          assert(labels.reset.y+labels.reset.height<=keep.y)
          assert(labels.reset.html:find("Reset to World Map",1,true))
        end
        eq(opened,nil)
        site.click(); eq(opened,"https://merlinclient.com/")
        picker.close(hud); opened=nil
        site.click(); eq(opened,nil)
        labels={}
        assert(picker.action(hud,"reset"))
        assert(labels.current.html:find("My Maps",1,true))
        assert(labels.current.y+labels.current.height<=labels.confirm.y)
        assert(labels.confirm.y+labels.confirm.height<=labels.credit.y)
        assert(labels.panel.y+labels.panel.height<=size[2])
        labels.cancel.click(); labels.confirm.click()
        eq(hud.world_widgets,nil); eq(hud.world_use_timer,nil)
      end
    end
  end)
  Geyser,getMainWindowSize,openUrl=oldGeyser,oldSize,oldUrl
  assert(ok,why)
end)

test("slow package verification keeps the original map and reports the timeout",function()
  local f,w,m=fixture()
  f.adapter.mapCheckTimeout="verification timeout"
  function f.adapter:verifyWorldData() return nil,self.mapCheckTimeout end
  function f:reportMapTransfer(message,err) self.warning=message; self.isError=err end
  for _,fresh in ipairs({true,false}) do
    f.warning=nil; f.world_new_profile=fresh
    w.start(f); f:flush()
    eq(f.warning,"verification timeout"); eq(f.isError,true); eq(f.shown,0); eq(f.files[marker],nil)
  end
  local selected,err=w.use(f)
  eq(selected,nil); eq(err,"verification timeout"); eq(m:active().id,f.original.id)
  eq(f.installs,0); eq(f.switches,0); eq(f.decodes,0)
end)

test("World Map drop links appear in the preview but never in routable exits",function()
  local f,w=fixture()
  f.document.zones[1].rooms[2].falls={20,10}
  local data=assert(w.preview(f))
  local row=data.rooms[3]
  eq(row.id,30);eq(row.falls[1],10);eq(row.falls[2],20)
  assert(row.detail:find("Fall risk",1,true))
  eq(#row.exits,1);eq(row.special,nil)
  for _,list in ipairs({{30},{20,20},{999},{0},{"go vault"},{[2]=10}}) do
    local u,v=fixture()
    u.document.zones[1].rooms[2].falls=list
    rejected(v.use(u));eq(u.installs,0);eq(u.switches,0)
  end
end)

test("an unknown map revision is offered once after login and never activates over the selected map",function()
  local f,w,m=fixture()
  local item=assert(w.use(f))
  local shown,markers=0,{}
  function f:reportMapTransfer(msg) assert(msg:find("world preview")); shown=shown+1;return true end
  function f.fs.mkdir(path)
    if markers[path] then return false end
    markers[path]=true;return true
  end
  local upgrade=packageFor(f,'{"test":2}')
  upgrade.offerUpdate(f);eq(shown,0)
  f.character_entry_started=true
  w.offerUpdate(f);eq(shown,0)
  upgrade.offerUpdate(f);upgrade.offerUpdate(f)
  f.world_offer_checked=nil;upgrade.offerUpdate(f)
  eq(shown,1);eq(f.installs,1);eq(f.switches,0);eq(m:active().id,item.id)
end)

-- Exercise the same path as the packaged map with small, real test digests.
local function revision()
  local f,old,m=fixture()
  local prior=assert(old.use(f))
  function f.adapter:mapCollectionMarker() return m:active().id end
  function f:reportMapTransfer(message,failed)
    self.notice=message
    self.failed=failed
  end
  f.character_entry_started=true
  local update=packageFor(f,'{"revision":2}',{[prior.source.artifact_id]=3})
  return f,update,m,prior
end

test("World Map advances only once, keeping the previous copy and any explicit switch back",function()
  for _,suffix in ipairs({""," (2)"}) do
    local f,w,m,prior=revision()
    assert(m:rename(prior.id,title..suffix));f:save()
    w.offerUpdate(f);eq(f.notice,nil)
    w.start(f);eq(f.installs,1);f:flush()
    local active=m:active()
    eq(f.installs,2);eq(f.switches,0);eq(f.shown,0);eq(f.failed,false)
    eq(active.source.artifact_id,f.digest);assert(active.id~=prior.id)
    eq(m:get(prior.id).snapshot.sha256,prior.snapshot.sha256)
    eq(m:get(prior.id).name,title..suffix)
    assert(f.notice:find("My Maps",1,true))
    w.start(f);f:flush();eq(m:active().id,active.id)
    assert(f:switchMapCollection(prior.id))
    w.start(f);f:flush();eq(m:active().id,prior.id)
    eq(f.installs,2);eq(f.switches,1)
  end
end)

test("World Map automatically advances only reviewed default copies",function()
  for _,change in ipairs({
    function(f,m,item) assert(m:rename(item.id,"Local notes")) end,
    function(f,m,item) assert(m:setActive(assert(m:fork(item.id,title)).id)) end,
    function(f,m,item) assert(m:setActive(f.original.id)) end,
    function(f,m,item) assert(m:setEditable(item.id,false)) end,
    function(f,m,item) assert(m:updateSnapshot(item.id,snapshot(item.id,2))) end,
    function(f,m,item) item.source.artifact_id=string.rep("f",64);assert(m:updateLibrarySource(item.id,item.source)) end,
    function(f,m,item) f.enabled=false end,
  }) do
    local f,w,m,prior=revision()
    change(f,m,prior);f:save()
    local id=m:active().id
    w.start(f);f:flush()
    eq(m:active().id,id);eq(f.installs,1);eq(f.switches,0);eq(f.decodes,1)
  end
end)

test("World Map defers a busy upgrade and respects a choice made while waiting",function()
  for _,change in ipairs({"resume","keep","disabled","changed","shutdown","handoff","renamed","manager"}) do
    local f,w,m,prior=revision()
    f.walking=true
    w.start(f);f:flush();eq(f.installs,1);eq(#f.scheduled,1)
    f.walking=false;f.automapper.pending={}
    f:flush();eq(f.installs,1);eq(#f.scheduled,1)
    f.automapper.pending=nil
    if change=="keep" then f.world_update_cancelled=true
    elseif change=="disabled" then f.enabled=false
    elseif change=="changed" then m:setActive(f.original.id);f:save()
    elseif change=="shutdown" then f.started=false
    elseif change=="handoff" then f.update_handoff=true
    elseif change=="renamed" then m:rename(prior.id,"Keep");f:save()
    elseif change=="manager" then f.map_collections=assert(Collections.new(f.saved)) end
    f:flush()
    eq(f.installs,change=="resume" and 2 or 1)
    eq(#f.scheduled,0)
  end
end)

test("World Map auto-install refuses partial restores, unsafe ownership and invalid data",function()
  for _,change in ipairs({
    function(f) f.rooms[10]=nil end,
    function(f) f.owners[10]=false end,
    function(f) f.adapter.mapCollectionMarker=nil end,
    function(f) f.adapter.mapCollectionMarker=function() return "other" end end,
    function(f) f.saved.collections[1].name="Changed externally" end,
    function(f) f.indexError="backup only" end,
    function(f) f.bytes="corrupt" end,
    function(f) f.malformed=true end,
    function(f) f.map_collection_unsafe=true end,
  }) do
    local f,w,m,prior=revision()
    w.start(f);change(f);f:flush()
    eq(m:active().id,prior.id);eq(f.installs,1);eq(f.switches,0)
    eq(m:get(prior.id).snapshot.sha256,prior.snapshot.sha256)
    if not f.map_collection_unsafe then eq(f.failed,true) end
  end
end)

test("World Map leaves a failed backup available for retry",function()
  local f,w,m,prior=revision()
  f.failInstall=true
  w.start(f);f:flush()
  eq(f.failed,true);eq(m:active().id,prior.id);eq(#m:list(),2)
  assert(f.notice:find("dghud map world use",1,true))
  f.failInstall=false
  w.start(f);f:flush()
  eq(f.failed,false);eq(#m:list(),3);eq(m:active().source.artifact_id,f.digest)
end)
