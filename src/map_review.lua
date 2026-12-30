-- Passive observations only. The mapper owns intent matching, the active map
-- owns topology, and this profile's review file never travels with an export.
local Storage = require("character_storage")
local Mapper = require("world_mapper")
local Model = require("mapper_model")
local Review = {}
Review.__index = Review
Review.alias = "^dghud map (insights|review(?: .*)?|favorite(?: .*)?)$"
local ROOMS, FAILURES, PINS, LIMIT = 512, 64, 32, 524288
local ARCHIVE, WALKS = 16384, 128
local function id(v)
  if type(v)=="string" and #v<=10 and v:match("^%d+$") then v=tonumber(v) end
  if type(v)=="number" and v>0 and v<=2147483647 and v%1==0 then return v end
end

local function move(s)
  if type(s)~="string" or #s>48 then return end
  local key=Mapper.commandKey(s)
  if key then return Model.swimDirection(s) and "swim "..key or key end
end

local function directions(exits)
  local seen,list={},{}
  for _,d in ipairs(exits) do
    if d==Model.direction(d) and not seen[d] then
      seen[d]=true
      list[#list+1]=d
    end
  end
  table.sort(list)
  return table.concat(list,",")
end

local function encode(leaf,data)
  local rows={}
  for _,r in ipairs(data.rooms) do
    rows[#rows+1]=table.concat({"R",r.id,r.count,r.pin and 1 or 0,r.area or 0,r.dirs},"\t")
  end
  for _,f in ipairs(data.failures) do
    rows[#rows+1]=table.concat({"F",f.id,f.count,f.to or 0,f.cmd,f.alt or ""},"\t")
  end
  -- Keep just the visit count once a room drops out of the recent list.
  local ids={}
  for n in pairs(data.older) do ids[#ids+1]=n end
  table.sort(ids)
  for _,n in ipairs(ids) do rows[#rows+1]="V\t"..n.."\t"..data.older[n] end
  for _,key in ipairs(data.walks) do rows[#rows+1]="W\t"..key end
  local body=table.concat(rows,"\n").."\n"
  return "DGHUD-Review-1\t"..Storage.checksum(leaf.."\n"..body).."\n"..body
end

local function empty() return {rooms={},failures={},pins=0,older={},archived=0,walks={}} end
local function decode(leaf,bytes)
  if bytes==false then return empty() end
  if type(bytes)~="string" or #bytes>LIMIT then return end
  local data,seen=empty(),{}
  for line in bytes:gmatch("[^\n]+") do
    local k,n,c,a,b,d=line:match("^([RF])\t(%d+)\t(%d+)\t(%d+)\t([^\t]*)\t([^\t]*)$")
    local room,count=line:match("^V\t(%d+)\t(%d+)$")
    local walk=line:match("^W\t([a-f0-9]+)$")
    if room then
      if data.archived>=ARCHIVE or not id(room) or seen[room] or not id(count) then return end
      data.older[id(room)],data.archived,seen[room]=id(count),data.archived+1,true
    elseif walk then
      if #walk~=64 or #data.walks>=WALKS or seen[walk] then return end
      data.walks[#data.walks+1],seen[walk]=walk,true
    elseif k then
      local key=n..(k=="F" and b or "")
      if seen[key] or not id(n) then return end
      seen[key]=true
      if k=="R" then
        local dirs={}
        for dir in d:gmatch("[a-z]+") do dirs[#dirs+1]=dir end
        if a=="1" then data.pins=data.pins+1 end
        if #data.rooms>=ROOMS or data.pins>PINS then return end
        data.rooms[#data.rooms+1]={id=id(n),count=id(c) or 0,pin=a=="1",area=id(b),dirs=directions(dirs)}
      else
        if #data.failures>=FAILURES or not id(c) or not move(b) or (d~="" and (not id(a) or d==b)) then return end
        data.failures[#data.failures+1]={id=id(n),count=id(c),to=id(a),cmd=move(b),alt=move(d)}
      end
    end
  end
  if encode(leaf,data)==bytes then return data end
end

local function scope(self)
  local h=self.hud
  if h.map_collection_unsafe or not h:mapperEnabled() or not h.map_collections then return end
  if self.store.getter and self.store.getter()~=self.profile then return end
  local item=h.map_collections:active()
  if not item or type(item.id)~="string" or #item.id>80 or not item.id:match("^[%w_.%-]+$") then return end
  local marker=h.adapter:mapCollectionMarker()
  local s=item.source
  local world=s and s.publisher=="DGHUD" and s.slug=="dghud-world-map"
  if marker~=item.id and (world or (marker and marker~="")) then return end
  return item.id.."/"..tostring(item.created_at)
end

local function flush(self)
  if self.dirty==0 then return true end
  if self.expected==nil or (self.store.getter and self.store.getter()~=self.profile) then return false end
  local bytes=encode(self.leaf,self.data)
  if not self.store:writeData(self.leaf,self.expected,bytes,LIMIT) then return false end
  self.expected,self.dirty=bytes,0
  return true
end

local function active(self,key)
  if not key then return end
  if key~=self.key then
    flush(self)
    local leaf="map-review-"..require("sha256").hex(key)..".tsv"
    local bytes=self.store:readData(leaf,LIMIT)
    local data=decode(leaf,bytes)
    self.key,self.leaf,self.data,self.expected,self.dirty=key,leaf,data or empty(),bytes,0
    if not data then self.expected=nil end
  end
  return self.data
end

-- Map diagnostics and saved route confirmations belong to the collection.
-- Finished walks and stars belong to one confirmed character in that map.
-- A separate key leaves legacy room traffic and shared stars untouched.
local function character(self)
  local h=self.hud
  if not h.character_entry_started then return end
  local name=h.character_entry_name or h.insight_identity
  local first=type(name)=="string" and name:match("^%s*(%S+)")
  if Storage.key(first) then return first end
end

local function owner(self)
  return Storage.key(character(self))
end

local function personalKey(self,key)
  local who=owner(self)
  if key and who then return key.."/walker/"..who end
end

local function personal(self)
  return active(self.personal,personalKey(self,scope(self)))
end

-- Most recent last. Only explicit removal can evict a favorite.
local function touch(list,n,cmd,data)
  local row
  for i=#list,1,-1 do
    if list[i].id==n and list[i].cmd==cmd then row=table.remove(list,i); break end
  end
  if data and data.older[n] then
    row={id=n,count=data.older[n],dirs=""}
    data.older[n],data.archived=nil,data.archived-1
  end
  if #list>=(cmd and FAILURES or ROOMS) then
    for i,r in ipairs(list) do
      if not r.pin then
        table.remove(list,i)
        if data and r.count>0 and data.archived<ARCHIVE then
          data.older[r.id],data.archived=r.count,data.archived+1
        end
        break
      end
    end
  end
  row=row or {id=n,cmd=cmd,count=0,dirs=""}
  list[#list+1]=row
  return row
end

local function endpoint(map,n,cmd)
  local dir=Model.direction(cmd)
  if dir then
    local exits=map.api.getRoomExits(n)
    if not exits or exits[dir] or not Model.swimDirection(cmd) then return id(exits and exits[dir]) end
  end
  local to
  for target,commands in pairs(map.api.getSpecialExits(n,true) or {}) do
    for key in pairs(commands) do
      if move(key)==cmd then
        if not id(target) or (to and to~=id(target)) then return end
        to=id(target)
      end
    end
  end
  return to
end

local function confirmed(map,from,to,cmd)
  local ok,stored=Mapper.validateStep(map,from,to,cmd)
  return ok and move(stored)==cmd
end

local events={}
function events.sent(self)
  self.attempt=nil
  local m=self.hud.automapper
  local p=m.pending
  if p and not next(m.queue) and p.from==m.current_id and id(p.from) and move(p.command) then
    self.attempt={intent=p,key=scope(self),cmd=move(p.command)}
  end
end

local function live(self,key)
  local a,m=self.attempt,self.hud.automapper
  if not a or not key or a.key~=key or next(m.queue) then return end
  local p,now=a.intent,m.clock()
  if p.from==m.current_id and now>=p.sent_at and now<p.deadline and not p.same_room_prompt then return a end
end

-- Either GMCP before the mapper clears the intent, or the mapper's exact
-- rejected command afterwards. Never pass game lines to this observer.
function events.failed(self,rejected,direction)
  local h,key=self.hud,scope(self)
  local a=live(self,key)
  self.attempt=nil
  if not a then return end
  local p=h.automapper.pending
  if rejected then
    if p or rejected~=a.intent.command then return end
  elseif p~=a.intent or (direction~=nil and Mapper.commandKey(direction)~=Mapper.commandKey(a.cmd)) then return end
  local n=a.intent.from
  if not h.map:isOwned(n) then return end
  local to=endpoint(h.map,n,a.cmd)
  local data=active(self,key)
  for _,f in ipairs(data.failures) do if f.id==n and f.alt==a.cmd then f.alt=nil end end
  local f=touch(data.failures,n,a.cmd)
  if f.to~=to then f.count,f.alt=0,nil end
  f.to,f.count=to,math.min(f.count+1,2147483647)
  self.dirty=self.dirty+1
  flush(self)
end

function events.beforeRoom(self,info)
  local h,key=self.hud,scope(self)
  local n=info and id(info.num)
  if not key or not n then return end
  local m=h.automapper
  local a=live(self,key)
  return {key=key,owner=owner(self),id=n,from=m.current_id,exits=type(info.exits)=="table",area=id(info.area),
    new=h.map.api.roomExists(n)==false and not h.map:isOwned(n),attempt=a and m.pending==a.intent and a}
end

function events.arrived(self,t)
  if not t or scope(self)~=t.key then return end
  local h,n=self.hud,t.id
  local m,map=h.automapper,h.map
  if m.current_id~=n or not map:isOwned(n) then return end
  local data=active(self,t.key)
  local r=touch(data.rooms,n,nil,data)
  local oldDirs,oldArea=r.dirs,r.area
  if t.exits then r.dirs=directions(m.current_exits) end
  if t.new or (r.area and t.area) then r.area=t.area end
  if t.from==n and oldDirs==r.dirs and oldArea==r.area then return end
  self.dirty=self.dirty+1
  local changed=false
  if t.from~=n then
    local a=self.attempt
    self.attempt=nil
    if a and a==t.attempt and m.clock()<a.intent.deadline and not m.pending
        and not next(m.queue) and map:isOwned(t.from) then
      local dir=Model.direction(a.cmd)
      for i=#data.failures,1,-1 do
        local f=data.failures[i]
        -- An unlinked compass exit can gain a destination on its first
        -- successful swim. Never infer special passages from their names.
        local same=dir and dir==Model.direction(f.cmd) and not f.to
        if f.id==t.from and (f.cmd==a.cmd or f.to==n or same) and confirmed(map,t.from,n,a.cmd) then
          if f.cmd==a.cmd then table.remove(data.failures,i); changed=true
          elseif endpoint(map,f.id,f.cmd)==n and f.alt~=a.cmd then f.to,f.alt,changed=n,a.cmd,true end
        end
      end
    end
  end
  if changed or self.dirty%24==0 then flush(self) end
end

function events.completed(self,t,destination)
  if not t or t.done or t.id~=destination or not id(t.from) or t.from==destination or not t.owner then return end
  t.done=true
  if t.owner~=owner(self) or t.key~=scope(self) or self.hud.automapper.current_id~=destination
      or not self.hud.map:isOwned(destination) then return end
  local data=personal(self)
  if not data then return end
  local r=touch(data.rooms,destination,nil,data)
  r.count=math.min(r.count+1,2147483647)
  self.personal.dirty=self.personal.dirty+1
  flush(self.personal)
  return true
end

function events.character(self)
  local who=owner(self)
  if self.owner==who then return end
  self.owner=who
  self.attempt=nil
  local v=self.hud.large_map_view_id
  if type(v)=="table" and v.ready and not v.readOnly and v.embed and v.embed.filter then
    v.embed.onlyPins,v.embed.pressed=false,nil
    v.embed:filter()
  end
  local view=self.hud.view
  if view and view.updateMapInsights then
    if view.map_ui and view.map_ui.tab=="Insights" then view.map_settings_status_text=nil end
    view:updateMapInsights()
  end
end

function events.risk(self,route)
  local data=active(self,scope(self))
  if not data or #data.failures==0 then return end
  local byRoom={}
  for _,f in ipairs(data.failures) do
    if f.count>=2 and f.to then
      byRoom[f.id]=byRoom[f.id] or {}
      byRoom[f.id][f.cmd]=f
    end
  end
  for i,command in ipairs(route.commands) do
    local at=byRoom[route.rooms[i]]
    local f=at and at[move(command)]
    if f and f.to==route.rooms[i+1] then
      return "#"..f.id.." "..f.cmd.." failed "..f.count.." times"
    end
  end
end

local function saveBoth(self)
  local saved=flush(self.personal)
  return flush(self) and saved
end

function events.flush(self)
  self.attempt=nil
  return saveBoth(self)
end

function Review.new(hud,store,world)
  store=store or Storage.new()
  local ok,profile=pcall(store.getter)
  return setmetatable({hud=hud,store=store,profile=ok and profile,
    world=world or require("world_map"),dirty=0,
    personal={store=store,profile=ok and profile,dirty=0}},Review)
end

-- Optional bookkeeping cannot interrupt a walk or consume a game event.
function Review:observe(event,...)
  local ok,result=pcall(events[event],self,...)
  if ok then return result end
  self.attempt=nil
end

local function label(map,n)
  local name=map.api.getRoomUserData(n,"dghud.room_name")
  if type(name)=="string" and #name<=80 and name:match("^[A-Za-z0-9 .,()'%-]+$") then
    return "#"..n.." "..name:sub(1,40)
  end
  return "#"..n
end

local function favorite(self,data,arg)
  local m,map=self.hud.automapper,self.hud.map
  local here=arg=="" or arg=="here"
  local n=here and not m.pending and id(m.current_id) or id(arg:match("^#?(%d+)$"))
  if not n then return "Use dghud map favorite here when stationary, or dghud map favorite ROOM." end
  for _,r in ipairs(data.rooms) do
    if r.id==n and r.pin then
      r.pin,data.pins=false,data.pins-1
      self.personal.dirty=self.personal.dirty+1
      return "Removed #"..n.." from favorites."
    end
  end
  if not map:isOwned(n) then return "Choose a mapped room in this collection." end
  if data.pins>=PINS then return "Favorites full. Toggle a favorite off first." end
  touch(data.rooms,n,nil,data).pin=true
  data.pins=data.pins+1
  self.personal.dirty=self.personal.dirty+1
  return "Added "..label(map,n).." to favorites."
end

-- Both surfaces read the same private favorites that the command edits.
function events.pins(self)
  local data=personal(self)
  if not data then return end
  local pins={}
  for _,r in ipairs(data.rooms) do if r.pin then pins[r.id]=true end end
  return {key=self.personal.key,pins=pins}
end

function events.summary(self,onlyFavorites)
  local p=events.pins(self)
  if not p then return end
  local data=self.personal.data
  p.rows,p.visits,p.unique,p.count={},0,0,data.pins
  p.character=character(self)
  p.current=id(self.hud.automapper.current_id)
  p.areas={}
  local api=self.hud.map.api
  if api.getAreaTable then
    for title,area in pairs(api.getAreaTable() or {}) do p.areas[area]=title end
  end
  local function row(n,count)
    if count>0 then p.unique=p.unique+1; p.visits=p.visits+count end
    if count>0 or (onlyFavorites and p.pins[n]) then p.rows[#p.rows+1]={id=n,count=count,pin=p.pins[n]} end
  end
  for _,r in ipairs(data.rooms) do row(r.id,r.count) end
  for n,count in pairs(data.older) do row(n,count) end
  table.sort(p.rows,function(a,b)
    if a.count==b.count then return a.id<b.id end
    return a.count>b.count
  end)
  return p
end

function events.place(self,key,n,origin)
  if not key or key~=personalKey(self,scope(self)) or not id(n) then return end
  local h=self.hud
  if not h.map:isOwned(n) then return {name="Unavailable"} end
  local name=h.map.api.getRoomUserData(n,"dghud.room_name")
  local place={name=type(name)=="string" and name~="" and name or "Room"}
  if h.map.api.getRoomArea then place.area=h.map.api.getRoomArea(n) end
  if origin and h.automapper.current_id==origin and not h.automapper.pending then
    place.steps=require("world_preview").distance(h,origin,n)
  end
  return place
end

-- Store only a fingerprint. A remembered answer never supplies a room list
-- or movement commands and cannot approve a different path or warning.
function events.permission(self,plan)
  if plan.returnable or plan.block or plan.failures or plan.drop then return end
  local data=active(self,scope(self))
  if not data or self.expected==nil then return end
  local parts={self.key,tostring(plan.returnable),tostring(plan.inferred),tostring(plan.origin)}
  for i,cmd in ipairs(plan.commands) do
    parts[#parts+1]=#cmd..":"..cmd..":"..plan.rooms[i+1]
  end
  local digest=require("sha256").hex(table.concat(parts,"|"))
  for _,v in ipairs(data.walks) do if v==digest then return {digest=digest,saved=true} end end
  return {digest=digest,saved=false}
end

function events.remember(self,plan,enable)
  local check=events.permission(self,plan)
  if not check or not plan.permission or plan.permission.digest~=check.digest then return false end
  if check.saved==enable then return true end
  local saved=self.data.walks
  local nextList={}
  for _,v in ipairs(saved) do if v~=check.digest then nextList[#nextList+1]=v end end
  if enable then
    if #nextList>=WALKS then table.remove(nextList,1) end
    nextList[#nextList+1]=check.digest
  end
  local dirty=self.dirty
  self.data.walks,self.dirty=nextList,dirty+1
  local ok,written=pcall(flush,self)
  if ok and written then return true end
  self.data.walks,self.dirty=saved,dirty
  return false
end

local sections={"failures","areas","branches","frequent","favorites"}
local titles={failures="Repeated failures",areas="New rooms with area differences",
  branches="Unexplored branches",frequent="Autowalk destinations",favorites="Favorites"}

local function branches(api,r)
  local exits=api.getRoomExits(r.id)
  if type(exits)~="table" then return end
  local open={}
  for dir in r.dirs:gmatch("[a-z]+") do
    if not exits[dir] then open[#open+1]=dir end
  end
  if #open==0 then return end
  -- Explicit swim crossings can be special-only in an imported map.
  local special=api.getSpecialExits(r.id,true)
  if type(special)~="table" then return end
  for to,commands in pairs(special) do
    if not id(to) or type(commands)~="table" then return end
    for cmd in pairs(commands) do
      local d=Model.direction(move(cmd))
      if d then
        for i,v in ipairs(open) do if v==d then table.remove(open,i); break end end
      end
    end
  end
  if #open>0 then return "#"..r.id.."  "..table.concat(open,", ") end
end

local function report(self,data,filter,page)
  local h,map=self.hud,self.hud.map
  local rows={failures={},areas={},branches={},frequent={},favorites={}}
  local function show(k) return filter=="" or filter==k end
  local function add(k,text) local list=rows[k]; list[#list+1]=text end
  if show("failures") then
    for i=#data.failures,1,-1 do
      local f=data.failures[i]
      if f.count>=2 and map:isOwned(f.id) then
        local line="#"..f.id.."  "..f.cmd.." failed "..f.count.." times"
        if f.alt and endpoint(map,f.id,f.cmd)==f.to and map:isOwned(f.to)
            and confirmed(map,f.id,f.to,f.alt) then
          line=line.."  ·  "..f.alt.." reached #"..f.to
        end
        add("failures",line)
      end
    end
  end
  local lookup,frequent=nil,{}
  if show("areas") or show("branches") then
    for i=#data.rooms,1,-1 do
      local r=data.rooms[i]
      local n=r.id
      if map:isOwned(n) then
        if show("areas") and r.area and h.settings.world_map then
          if lookup==nil then lookup=self.world.areaLookup(h) or false end
          local expected=lookup and id(lookup(n))
          if expected and expected~=r.area then
            add("areas","#"..n.."  game area "..r.area.."  ·  World Map "..expected)
          end
        end
        if show("branches") and r.dirs~="" then
          local open=branches(map.api,r)
          if open then add("branches",open) end
        end
      end
    end
  end
  local mine=(show("frequent") or show("favorites")) and personal(self)
  if mine then
    for i=#mine.rooms,1,-1 do
      local r=mine.rooms[i]
      if r.pin and show("favorites") then
        add("favorites",map:isOwned(r.id) and label(map,r.id) or "#"..r.id.." (unavailable)")
      end
      if show("frequent") and r.count>0 and map:isOwned(r.id) then frequent[#frequent+1]=r end
    end
  end
  if mine and show("frequent") then
    for n,count in pairs(mine.older) do
      if map:isOwned(n) then frequent[#frequent+1]={id=n,count=count} end
    end
  end
  table.sort(frequent,function(a,b)
    if a.count==b.count then return a.id<b.id end
    return a.count>b.count
  end)
  local lines={"Map review · local to this collection"}
  for _,k in ipairs(sections) do
    if show(k) then
      local total=k=="frequent" and #frequent or #rows[k]
      local size=filter=="" and 3 or 10
      local first=(page-1)*size+1
      lines[#lines+1]=titles[k].." ("..total..")"
      for i=first,math.min(first+size-1,total) do
        local r=frequent[i]
        lines[#lines+1]="  "..(rows[k][i] or label(map,r.id).."  ×"..r.count)
      end
      if total>=first+size then
        lines[#lines+1]="  More · dghud map review "..k..(size==3 and "" or " "..(page+1))
      end
    end
  end
  if lookup==false then lines[#lines+1]="Area check skipped. World Map unavailable." end
  if #rows.areas>0 then lines[#lines+1]="Preview the reference · dghud map world preview" end
  if show("favorites") and data.pins>0 then
    lines[#lines+1]="Copy old shared favorites to this character · dghud map favorite import"
  end
  lines[#lines+1]="Toggle · dghud map favorite [ROOM]    List · dghud map favorite list"
  return table.concat(lines,"\n")
end

local function command(self,input)
  if type(input)~="string" or #input>80 or input:find("%c") then return "Use dghud map review." end
  local data=active(self,scope(self))
  if not data then return "Map review needs an active, verified map collection and enabled mapper." end
  local verb,arg=input:lower():match("^(%a+) *(.-) *$")
  if verb~="review" and verb~="favorite" then return "Use dghud map review." end
  if verb=="favorite" then
    local mine=personal(self)
    if not mine then return "Enter the game with a character to use map favorites." end
    if arg=="import" then
      local added=0
      local pins=events.pins(self).pins
      for _,r in ipairs(data.rooms) do
        if r.pin and not pins[r.id] and mine.pins<PINS and self.hud.map:isOwned(r.id) then
          favorite(self,mine,tostring(r.id))
          added=added+1
        end
      end
      return "Copied "..added.." shared favorites to this character."..(mine.pins>=PINS and " Favorites full." or "")
    end
    if arg~="list" then return favorite(self,mine,arg) end
  end
  if verb=="favorite" then arg="favorites" end
  local filter,page=arg:match("^(%a*) *(%d*)$")
  if not filter or (filter~="" and not titles[filter]) or (filter=="" and page~="") then
    return "Use dghud map review ["..table.concat(sections,"|").."] [PAGE]."
  end
  return report(self,data,filter,id(page) or 1)
end

function Review:command(input)
  local ok,text=pcall(command,self,input)
  if not ok then return "Map review unavailable." end
  local view=self.hud.large_map_view_id
  if type(view)=="table" and view.ready and view.embed and view.embed.filter and not view.readOnly
      and type(input)=="string" and input:lower():match("^favorite") then
    pcall(view.embed.filter,view.embed)
  end
  local saved,result=pcall(saveBoth,self)
  if not saved or not result or (self.data and self.expected==nil)
      or (self.personal.data and self.personal.expected==nil) then
    return text.."\nReview storage unavailable. Changes are session only."
  end
  return text
end

return Review
