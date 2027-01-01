local Places=require("world_places")
local Chart=require("world_import")
local function convert(rooms)
  local model,meta=Chart.convert({format="dghud-world",version=1,game="dragons-gate",
    zones={{id="town",zone="Town",rooms=rooms}}})
  assert(model,meta)
  return meta.places,model
end

local function room(id,name,keys)
  local r=keys or {}
  r.id=id; r.x=id; r.y=0; r.z=0; r.name=name
  return r
end

test("chart places retain every service but assign one marker per room",function()
  local places,model=convert({
    room(1,"Bank",{services={"bank"}}),room(2,"Rune Shop",{callouts={"shop","runes"}}),
    room(3,"Clerk",{services={"trainer"}}),room(4,"Stream bank"),
    room(5,"Square",{special={{cmd="go pawnshop",to=6},{cmd="go inn",to=7,guess=true}}}),
    room(6,"Hall"),room(7,"Undiscovered"),room(8,"Gem Shop",{callouts={"shop"}}),
    room(9,"Store",{callouts={"shop","heal"},drink="cold spring"}),
    room(10,"Lake",{drink="marble fountain",water=true}),room(11,"Deep water",{water=true}),
    room(12,"Strange place",{services={"trainer\nwest",{}},drink="bad\nlabel",altarOf={}}),
  })
  eq(places[1].symbol,"$"); eq(places[2].detail,"Runes · Shop")
  eq(places[2].kind,"runes"); eq(places[3].kind,"train"); eq(places[4],nil)
  eq(places[6].kind,"pawnshop"); eq(places[7],nil); eq(places[8].kind,"gems")
  eq(places[9].kind,"heal"); eq(places[9].detail,"Healer · General store · Cold spring")
  eq(places[10].kind,"fountain"); eq(places[11].kind,"water"); eq(places[12],nil)
  eq(#model.rooms[5].special_exits,1); eq(#model.rooms[1].poi,0)
end)

test("swimming markers distinguish confirmed crossings from shorelines and generic water",function()
  local places=convert({
    room(1112,"New South Lake"),room(1089,"New South Lake."),room(1083,"New South Lake.",{water=true}),
    room(8381,"Spurian Cadet Academy, Swimming Pond."),room(8380,"Spurian Cadet Academy, Pondside"),
    room(7861,"Edgewater Lake"),room(7784,"Croston Lagoon"),room(1096,"New South Lake",{water=true}),
    room(1093,"My custom room"),room(1095,"New South Lake",{callouts={"fall"}})
  })
  for _,id in ipairs({1112,1089,1083,8381,7861,7784}) do
    eq(places[id].kind,"swimming"); eq(places[id].symbol,"≋")
    assert(places[id].detail:find("Swimming (aqua)",1,true))
  end
  eq(places[8380],nil);eq(places[1093],nil);eq(places[1096].kind,"water")
  eq(places[1095].symbol,"!");eq(places[1095].detail,"Fall risk · Swimming (aqua)")
  local icon,detail=Places.swimMarker(1112,"New South Lake","X","My stop")
  eq(icon,"X");eq(detail,"My stop · Swimming (aqua)")
  local again,shown=Places.swimMarker(1112,"New South Lake",icon,detail)
  eq(again,icon);eq(shown,detail)
end)

test("chart temple icons follow altar reachability without marking an entire temple",function()
  local p=convert({
    room(1,"Temple of Taath",{exits={west=4,east=2}}),
    room(2,"Temple Taath",{exits={west=1,east=3}}),
    room(3,"Temple Taath",{callouts={"altar"}}),
    room(4,"Market"),room(5,"Temple of Sa",{exits={west=4}}),room(6,"Hidden cave",{altarOf="Set"}),
  })
  eq(p[1],nil); eq(p[2],nil); eq(p[3].kind,"temple_taath")
  eq(p[5].kind,"temple_sa"); eq(p[6].kind,"temple_set")
end)

test("cross-zone drop markers never add a walk command",function()
  local model,meta=Chart.convert({format="dghud-world",version=1,game="dragons-gate",zones={
    {id="a",rooms={room(1,"Path",{special={{cmd="fall",to=2}}}),
                   room(3,"Stairs",{special={{cmd="go stair",to=2}}})}},
    {id="b",rooms={room(2,"Plaza")}},
  }})
  assert(model,meta); eq(meta.places[1].kind,"fall"); eq(meta.places[3].kind,"stairs")
  eq(#model.rooms[1].special_exits,0); eq(meta.stats.fall_exits,1)
end)

test("room details show only one owned selection and preserve a custom symbol and preferences",function()
  local symbols,metadata,callbacks={[1]="X"},{[1]={["dghud.room_name"]="Trade Way, Bank."}},{Short=true}
  local size=5
  local map={isOwned=function(_,id) return id==1 end,api={
    setRoomUserData=function(id,k,v) metadata[id][k]=v; return true end,
    getRoomUserData=function(id,k) return metadata[id][k] end,
    getRoomChar=function(id) return symbols[id] end,
    setRoomChar=function(id,s) symbols[id]=s; return true end,
    getMapInfo=function() return callbacks end,
    registerMapInfo=function(k,fn) callbacks[k]=fn; return true end,
    enableMapInfo=function(k) return callbacks[k]~=nil end,
    killMapInfo=function(k) callbacks[k]=nil end,
    getConfig=function(k) eq(k,"mapRoomSize"); return size end,
    setConfig=function(k,v) eq(k,"mapRoomSize"); size=v end,
  }}
  assert(Places.apply(map,convert({room(1,"Bank",{services={"bank"}})})))
  eq(symbols[1],"X")
  local remove=assert(Places.install(map))
  local selectRoom=assert(callbacks[Places.name])
  eq(size,6); eq(selectRoom(1,0),""); eq(selectRoom(1,2),""); eq(selectRoom(7,1),"")
  eq(selectRoom(1,1),"Trade Way, Bank (1)\nBank")
  eq(Places.install(map),nil)
  remove(); eq(size,5); eq(callbacks[Places.name],nil); eq(callbacks.Short,true)
  size=8; remove=assert(Places.install(map)); eq(size,8); remove(); eq(size,8)
end)

test("same-area drops keep services without adding walk commands",function()
  local info,model=convert({room(1,"Hazard",{callouts={"fall","sign"}})})
  eq(info[1].kind,"fall");eq(info[1].symbol,"!");eq(info[1].detail,"Fall risk · Sign")
  eq(#model.rooms[1].special_exits,0)
end)

test("a named altar uses the deity symbol even without an explicit altar annotation",function()
  local p=convert({room(1,"Altar of Odarous, Rathan"),room(2,"Altar of Set"),room(3,"Road to the Altar of Sa")})
  eq(p[1].symbol,"Ω");eq(p[2].symbol,"§");eq(p[3],nil)
end)
