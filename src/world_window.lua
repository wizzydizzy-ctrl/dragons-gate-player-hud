-- Shared controller for both map sizes. Only the canvas paints the map.
local Canvas=require("world_canvas")
local Places=require("world_places")
local Preview=require("world_preview")
local Window={}
Window.__index=Window

local function append(out,id)
  id=tonumber(id)
  if id and id>0 then out[#out+1]=id end
end

local function room(api,id,map)
  local x,y,z=api.getRoomCoordinates(id)
  local area=api.getRoomArea(id)
  if not (x and y and z and area) then return end
  local ordinary,special,stubs={},{},{}
  -- Mudlet indexes getExitStubs from zero. These are decoration only.
  for _,d in pairs(api.getExitStubs and api.getExitStubs(id) or {}) do
    if type(d)=="number" and d>=1 and d<=12 then append(stubs,d) end
  end
  for _,to in pairs(api.getRoomExits(id) or {}) do append(ordinary,to) end
  local flight
  for to,commands in pairs(api.getSpecialExits(id,true) or {}) do
    append(special,to)
    if type(commands)=="table" then
      for cmd in pairs(commands) do
        if require("mapper_model").flight(cmd) and tonumber(to) and tonumber(to)~=id
            and map:isOwned(tonumber(to)) and api.getRoomArea(tonumber(to)) then
          flight=cmd
        end
      end
    end
  end
  table.sort(stubs); table.sort(ordinary); table.sort(special)
  local falls=require("world_mapper").drops(api,id)
  local name=api.getRoomUserData(id,"dghud.room_name")
  local symbol,detail=Places.swimMarker(id,name,api.getRoomChar(id),api.getRoomUserData(id,"dghud.chart.detail"))
  if flight then
    detail=(detail and detail~="" and detail.." · " or "").."Flight "..flight:sub(5)
    if not symbol or symbol=="" then symbol="↟" end
  end
  return {id=id,area=area,x=x,y=y,z=z,flight=flight,name=name and name~="" and name or "Room",
    falls=falls,detail=require("world_import").describeFalls(detail,falls),
    symbol=symbol,
    stubs=#stubs>0 and stubs or nil,exits=#ordinary>0 and ordinary or nil,special=#special>0 and special or nil}
end

local function syncFlags(hud,data)
  local owner=hud.character_entry_started and (hud.character_entry_name or hud.insight_identity)
  if data.avoidOwner==owner then return end
  local review=hud.map_review
  local travel=review and review.observe and review:observe("travel")
  data.avoidOwner=owner
  data.avoid=travel and travel.danger
end

local function snapshot(hud,current,large)
  local map=hud.map
  local api=map.api
  local data={rooms={},areas={},labels={}}
  local areas,known={},{}
  local ids,err,hasOther=map:listRooms()
  if not ids then return nil,err end
  -- The drawing only has HUD rooms. Leave the complete native view visible
  -- for a personal map unless the player specifically chose Embedded Map.
  if hasOther and not large and hud.native_map==nil then
    hud.native_map=true
    return nil,"Showing the complete map in Mudlet.",true
  end
  for _,id in ipairs(ids) do
    local r=room(api,id,map)
    if r then
      data.rooms[#data.rooms+1]=r
      areas[r.area]=true
      known[id]=r
    end
  end
  if #data.rooms==0 then return nil,"No mapped rooms to show yet.",true end
  if known[current] then data.current=current end
  for name,a in pairs(api.getAreaTable()) do
    if areas[a] then
      data.areas[tostring(a)]=name
      for key in pairs(api.getMapLabels(a) or {}) do
        local l=api.getMapLabel(a,key)
        if l and l.Text and l.Text~="" and l.Width and l.Height then
          local align=api.getAreaUserData(a,"dghud.align."..key)
          data.labels[#data.labels+1]={text=l.Text,area=a,x=l.X,y=l.Y,z=l.Z,
            width=l.Width,height=l.Height,align=align}
        end
      end
    end
  end
  syncFlags(hud,data)
  if #data.labels==0 then data.labels=nil end
  return data,known
end

local function slot(self)
  return self.embed.large and "large_map_view_id" or "world_mini"
end

function Window:isRunning()
  return self.ready and self.hud[slot(self)]==self
end

function Window:send(data)
  if not self:isRunning() then return nil,"Map closed." end
  return Canvas.send(self,data)
end

function Window:close()
  if not self.ready then return end
  self.ready=false
  Canvas.cancelFrame(self)
  self.preview=nil
  local key=slot(self)
  -- A replacement may already own the same labels.
  if self.hud[key] and self.hud[key]~=self then return end
  self.hud[key]=nil
  self.embed:hide()
end

function Window:notice(data)
  if not self:isRunning() or (self.readOnly and data.op~="preview") then return end
  self.embed:notice(data)
  return self:send(data)
end

-- A confirmation belongs to one exact preview. Never let an old click
-- approve a different path after a position, graph or collection change.
local function same(a,b)
  if not a or a.origin~=b.origin or a.destination~=b.destination or a.steps~=b.steps
      or a.returnable~=b.returnable or a.block~=b.block then return false end
  for i,cmd in ipairs(b.commands) do
    if a.commands[i]~=cmd or a.rooms[i+1]~=b.rooms[i+1] then return false end
  end
  return true
end

local function selectRoom(self,action,id)
  local hud=self.hud
  local old=self.preview
  local block=hud.walker.last_interruption
  local alternate=action=="detour" or ((action=="walk" or action=="confirm") and old and old.block and old.destination==id)
  local plan,problem
  if alternate then
    if block and block.destination==id and (action=="detour" or old.block==block) then
      plan=Preview.alternate(hud,id,block.from,block.command)
      if plan then plan.block=block end
    end
  else
    plan,problem=Preview.compute(hud,id)
  end
  if not plan or plan.origin~=self.current then
    self.preview=nil
    return self:notice({op="preview",destination=id,status=alternate and "No safe detour found" or problem and problem:find("No dry route",1,true) and problem or Preview.avoid(hud) and "No route avoiding marked falls" or "No known route"})
  end
  local matches=same(old,plan)
  self.preview=plan
  local warning=plan.returnable~=true
  local message=(alternate and "Detour · " or "")..plan.steps..(plan.steps==1 and " step" or " steps")
    .." · "..plan.special.." special · "..(plan.returnable and "Return mapped" or
       plan.returnable==false and "No mapped return!" or "Return unknown!")
  for _,roomID in ipairs(plan.rooms) do
    local r=self.known[roomID]
    if (r and type(r.detail)=="string" and r.detail:find("Fall risk",1,true)) or Preview.risk(hud.map,{roomID}) then
      if Preview.avoid(hud) and roomID~=plan.origin then
        self.preview=nil
        return self:notice({op="preview",destination=id,status="No route avoiding marked falls"})
      end
      if not plan.drop then
        plan.drop=roomID
        warning=true
        if not old or old.drop~=roomID then matches=false end
        message="Fall risk #"..roomID.." · "..message
      end
    end
  end
  if hud.map_review and hud.map_review.observe then
    plan.failures=hud.map_review:observe("risk",plan)
    if plan.failures then message=message.." · "..plan.failures end
  end
  if plan.seconds then
    message=message.." · ETA ~"..plan.seconds.."s"
    if plan.wetSteps>0 then
      local percent=require("travel").fatigue(hud)
      message=message.." · Swim ~"..plan.swimSeconds.."s"
      if percent and percent<25 then message="Low fatigue "..percent.."% · "..message end
    end
  end
  if plan.firstPassage then message=message.." · "..plan.firstPassage end
  if plan.inferred>0 then message=message.." · "..plan.inferred.." lower confidence" end
  if warning and self.embed.large and hud.map_review then
    plan.permission=hud.map_review:observe("permission",plan)
  end
  local saved=plan.permission and plan.permission.saved
  if old and (old.drop~=plan.drop or old.failures~=plan.failures or old.inferred~=plan.inferred
      or (old.permission and old.permission.digest)~=(plan.permission and plan.permission.digest)) then
    matches=false
  end
  local changed=old and old.destination==id and not matches
  -- A fresh preview is always required before applying a saved answer.
  if saved and (matches or action=="preview") then
    warning=false
    message=message.." · Return warning acknowledged"
  end
  local show=action=="preview" or action=="detour" or changed or (warning and (not matches or action~="confirm"))
      or (action=="confirm" and not matches)
  if show then
    if changed and action~="preview" then message="Route changed · "..message end
    return self:notice({op="preview",destination=id,route=plan.rooms,status=message,warning=warning,drop=plan.drop})
  end
  local remember=action=="confirm" and matches and old.remember and plan.permission and not saved
  local ok,why=hud:walkTo(id,{rooms=plan.rooms,commands=plan.commands},action=="confirm" and matches and plan.drop)
  if ok and remember and not hud.map_review:observe("remember",plan,true) then
    hud.adapter:reportCommandError("Walk started. Could not save the return warning choice.")
  elseif not ok then
    self:notice({op="status",status="Route unavailable"})
    hud.adapter:reportCommandError(why or "No route to this room.")
  end
end

function Window:progress(walker,command)
  if self.readOnly or not self.ready or not walker.index or not walker.route or not walker.route.rooms then return end
  local index,total=walker.index,#walker.route.commands
  local message="Step "..index.."/"..total.." · #"..walker.origin.." → "..command.." → #"..walker.expected
  local eta=walker.route.eta
  if not eta then
    eta={}
    local travel=require("travel")
    travel.estimate(self.hud.map.api,walker.route,index,travel.options(self.hud).pace,eta)
    walker.route.eta=eta
  end
  message=message.." · ETA ~"..eta[index].."s"
  return self:notice({op="status",kind="step",status=message,short=index.."/"..total.." · "..command})
end

-- Both Geyser surfaces use the same local selection and walk actions.
function Window:receive(line)
  local hud=self.hud
  if not self:isRunning() or not hud.started or type(line)~="string" then return end
  local action,value=line:match("^(%a+) ([1-9]%d*)\n$")
  local id=tonumber(value)
  if self.readOnly then
    if action=="preview" and self.known[id] then
      self.embed.selected=id
      self:send({op="preview",destination=id})
    end
    return
  end
  if not hud:mapperEnabled() then return end
  if hud.map_collections and (hud.map_collections:active() or {}).id~=self.collection then return end
  if line=="stop\n" then
    if hud.walker:active() then hud.walker:stop("requested") end
    return
  end
  if action~="walk" and action~="confirm" and action~="preview" and action~="detour" then return end
  if not id or not self.known[id] or not hud.map:isOwned(id) then return end
  local current=hud.automapper:currentRoom()
  if not current or current~=self.current or current==id or hud.walker:active() then
    self:notice({op="status",status=hud.walker:active() and "Stop the current walk first" or "Check your location"})
    return
  end
  return selectRoom(self,action,id)
end

function Window.open(hud,current,embed,previewData)
  if not embed then return nil,"Map display is unavailable." end
  local data,known,empty
  if previewData then
    data,known=previewData,{}
    for _,r in ipairs(data.rooms) do known[r.id]=r end
  else
    data,known,empty=snapshot(hud,current,embed.large)
  end
  if not data then
    if empty and not embed.large then return nil end
    return nil,known
  end
  return Canvas.open(Window,hud,current,embed,data,known,previewData~=nil)
end

function Window:refreshDrop(id)
  local map=self.hud.map
  if self.readOnly or not self:isRunning() or not self.current or not map:isOwned(id) then return end
  local r=room(map.api,id,map)
  if not r then return end
  self.known[id]=r
  self.preview=nil
  return self:send({op="move",current=self.current,rooms={r}})
end

function Window:move(id)
  local map=self.hud.map
  if self.readOnly or not self:isRunning() or not map:isOwned(id) then return end
  local r=room(map.api,id,map)
  if not r then return end
  syncFlags(self.hud,self.snapshot)
  local changed={r}
  if self.current and id~=self.current and map:isOwned(self.current) then
    changed[2]=room(map.api,self.current,map)
  end
  if id~=self.current then
    self.preview=nil
    self.embed:reset()
  end
  self.current=id
  for _,row in ipairs(changed) do self.known[row.id]=row end
  local key=tostring(r.area)
  if not self.areas[key] then
    for name,a in pairs(map.api.getAreaTable()) do
      if a==r.area then self.areas[key]=name; break end
    end
  end
  return self:send({op="move",current=id,rooms=changed})
end

return Window
