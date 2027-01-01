-- Shared Geyser gestures and the embedded map surface. Keep the native
-- mapper underneath until the canvas has displayed its first frame.
local Window=require("world_window")
local Embed={}
Embed.__index=Embed
local compass={"N","NE","NW","E","W","S","SE","SW","Up","Down","In","Out"}

local function safe(text)
  return tostring(text or ""):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;")
end

local function active(self)
  local v=self.hud.world_mini
  if self.large then v=self.hud.large_map_view_id end
  if v and v.embed==self and v.ready and self.hud.started then return v end
end

function Embed:hide()
  self.image:hide()
  self.caption:hide()
  self.drag=nil
  self.visible=false
end

function Embed:layout(size)
  self.width=size.width
  self.height=size.height
  self.top=size.top
  if not self.visible then return end
  local function place(label,y,h)
    label:move(4,y)
    label:resize(self.width,h)
    label:show()
    label:raise()
  end
  place(self.image,self.top,self.height)
  place(self.caption,self.top+self.height,21)
end

-- Both surfaces can be opened or rebuilt after a manual crossing. Restore
-- the interrupted goal, never its route, old location or prior approval.
function Embed:recover(v)
  local walker=self.hud.walker
  local block=walker and walker.last_interruption
  if not block or self.readOnly or v.readOnly or walker:active() or v.preview then return end
  if not self.action and (not self.selected or self.selected==block.destination)
      and block.destination~=v.current and v.known[block.destination] then
    self.action,self.selected,self.warning="detour",block.destination,true
    self.note=self.note or ("#"..block.from.." · "..block.command.." · "..(block.reason or "Blocked").." · Goal #"..block.destination)
  end
  if self.action=="detour" and self.selected==block.destination then
    block.combat=type(block.reason)=="string" and block.reason:lower():find("blocks you from leaving",1,true)~=nil
    self.interruption=block
    return block
  end
end

function Embed:retryRoute(e)
  local v=active(self)
  local walker=self.hud.walker
  local block=self.interruption
  if not v or v.readOnly or self.readOnly or self.action~="detour" or not Embed.leftButton(e)
      or not block or walker.last_interruption~=block or walker:active()
      or block.destination~=self.selected or self.hud.map_collection_unsafe then return end
  local mapper=self.hud.automapper
  if block.awaiting_room or (mapper and mapper.expirePending and mapper:expirePending()) then
    self.note="Wait for room confirmation before retrying."
  elseif block.requirement=="stand" then
    self.note="Stand up first, then retry the route."
  else
    -- The window checks active collection, owned endpoints and the latest
    -- GMCP room. The ordinary Walk action then recomputes the preview again.
    v:receive((block.combat and "walk " or "preview ")..block.destination.."\n")
    return
  end
  self:display()
end

-- Use the camera's follow flag even if the player happens to walk into view.
function Embed:recenterHint(v)
  if self.readOnly or v.readOnly then return false,"Return to the starting view of this read-only preview." end
  if not v.known[v.current] then return false,"No current room yet. Return to the starting view." end
  if v.follow==false then
    local button=self.large and "Recenter" or "Use ◎ above to recenter"
    return true,"Browsing · "..button.." on #"..v.current.." to follow your room again."
  end
  return false,"Following your current room (#"..v.current..")."
end

function Embed:display()
  local v=active(self)
  if not v then return end
  local block=self:recover(v)
  local row=v.known[self.hover or self.selected or v.current]
  local name=row and row.name or "Explore in Large Map"
  local hint=row and (name.." · #"..row.id) or name
  if row and row.detail and row.detail~="" then hint=hint.." · "..row.detail end
  if row and v.snapshot and v.snapshot.avoid and v.snapshot.avoid[row.id] then hint="Avoid for autowalk · "..hint end
  if row and not self.readOnly and not v.readOnly then hint=hint.." · Right-click to toggle avoidance" end
  if row and row.stubs then
    local exits={}
    for _,dir in ipairs(row.stubs) do exits[#exits+1]=compass[dir] end
    hint=hint.." · Unexplored: "..table.concat(exits,", ")
  end
  local text=self.message or name
  if block then
    text=block.combat and "Resume walk  │  Find detour" or "Retry route  │  Find detour"
    hint=(block.combat and "Click left after combat to resume or right to avoid this step. · "
      or "Click left to preview a fresh route or right to avoid the blocked step. · ")..hint
  end
  if self.hover and not self.action then text=name end
  local color=self.warning and "#ffb152" or "#a1e5cf"
  local browsing,tip=self:recenterHint(v)
  if browsing then
    hint=hint.." · "..tip
    -- The caption still opens Large Map or operates the route. Point to the
    -- toolbar without displacing a room under inspection or a route action.
    if not self.action and not self.message and not self.hover and not self.selected then
      text=self.width>=150 and "Browsing · ◎ to recenter" or "Browsing ◎"
      color="#efdb9d"
    end
  end
  self.caption:echo('<center><span style="font-size:11px;color:'..color..';">'..safe(text)..'</span></center>')
  self.caption:setToolTip(safe(hint..(self.note and (" · "..self.note) or "")))
  self.image:setToolTip(safe(hint))
end

function Embed:notice(data)
  local v=active(self)
  if not v then return end
  self.action,self.interruption=nil,nil
  self.warning=data.warning
  self.note=data.status
  self.message=data.status
  if data.op=="preview" and data.route then
    self.selected=data.destination
    self.action=data.warning and "confirm" or "walk"
    local prefix=data.warning and (v.preview.returnable==false and "No return" or "Return ?") or (v.preview.steps..(v.preview.steps==1 and " step" or " steps"))
    if v.preview.swims and not data.warning then prefix="Swim · "..prefix end
    if v.preview.drop then
      self.warning=true
      prefix="Fall risk #"..v.preview.drop
    end
    self.message=prefix..(data.warning and " · Walk anyway?" or " · Walk ▶")
  elseif data.kind=="walking" or data.kind=="paused" or data.kind=="step" then
    self.action="stop"
    self.message=(data.short or (data.kind=="paused" and "Paused" or "Walking")).." · Stop ■"
  elseif data.blocked then
    self.selected=data.blocked
    self.action="detour"
    self.message="Blocked · Find detour"
    self.warning=true
  end
  self:display()
end

function Embed:reset()
  -- A room update invalidates route selections, but a stationary camera
  -- keeps the room under the pointer. Camera changes clear hover separately.
  self.selected,self.interruption=nil,nil
  if not self.readOnly and self.hud.walker and self.hud.walker:active() then
    -- Changing the displayed floor should not erase progress or a pause.
    if self.action=="stop" then return end
    self.action,self.message="stop",self.large and "Walking" or "Walking · Stop ■"
  else
    self.action,self.message=nil,nil
  end
  self.note,self.warning=nil,nil
end

function Embed:setFrame(v,frame)
  if v.frame and (v.frame.area~=frame.area or v.frame.z~=frame.z) then
    self.hover=nil
    v.preview=nil
    self:reset()
  end
  v.frame=frame
end

function Embed:hit(e)
  local v=active(self)
  local f=v and v.frame
  if not f or not e or f.width~=self.width or f.height~=self.height then return end
  if type(e.x)~="number" or type(e.y)~="number" or e.x<0 or e.x>=f.width or e.y<0 or e.y>=f.height then return end
  local x=(e.x-f.width/2)/f.scale+f.x
  local y=(f.height/2-e.y)/f.scale+f.y
  local radius=math.min(0.495,0.46+1/f.scale)
  for id,r in pairs(v.known) do
    if r.area==f.area and r.z==f.z and math.abs(x-r.x)<=radius and math.abs(y-r.y)<=radius then return id end
  end
end

-- MouseMove.button is usually NoButton. The held buttons are a separate
-- list. After a leave, only continue a drag if the primary button is down.
function Embed.dragHeld(e,left)
  if not e then return false end
  if type(e.buttons)~="table" then return not left end
  for _,button in ipairs(e.buttons) do if button=="LeftButton" then return true end end
  return false
end

-- Older Geyser callbacks can omit the event or its button field.
function Embed.leftButton(e)
  return not e or not e.button or e.button=="LeftButton"
end

-- The first click previews the route. A double-click accepts that same
-- preview, subject to the route and location checks in World Window.
function Embed:walkAction()
  return self.action=="confirm" and "confirm" or "walk"
end

-- Both sizes use the rendered frame for hit testing. A flag never
-- initiates a walk or a Staff jump, or changes a read-only map preview.
function Embed:flagRoom(e)
  local v=active(self)
  if not v or v.readOnly or self.readOnly or v.pendingFrame or self.hud.walker:active() then return end
  local review=self.hud.map_review
  local id=self:hit(e)
  if not id or not review or not review.observe or not v.known[id] then return end
  local note=review:observe("travelEdit","danger",id)
  if note then
    self.hover=nil
    self:notice({op="status",status=note})
  end
end

function Embed:bind()
  local image=self.image
  image:setClickCallback(function(e)
    self.drag=nil
    if e and e.button=="RightButton" then return self:flagRoom(e) end
    if e and Embed.leftButton(e) then
      local v=active(self)
      local walking=v and not self.readOnly and not v.readOnly and self.hud.walker:active()
      if not v or type(e.x)~="number" or type(e.y)~="number" then return end
      self.dragged=false
      local here=walking and v.current and self:hit(e)==v.current
      self.drag={x=e.x,y=e.y,walking=walking,stop=here and v.current,frame=v.frame}
    end
  end)
  image:setMoveCallback(function(e)
    local v=active(self)
    if not v or not e or type(e.x)~="number" or type(e.y)~="number" then return end
    if self.drag and not Embed.dragHeld(e,self.drag.left) then self.drag=nil end
    if self.drag then
      local dx,dy=e.x-self.drag.x,e.y-self.drag.y
      if (dx~=0 or dy~=0) and (math.abs(dx)+math.abs(dy)>2 or self.drag.moved) then
        self.dragged=true
        self.drag={x=e.x,y=e.y,moved=true}
        v:send({op="pan",dx=dx,dy=dy,gesture=true})
      end
    else
      if v.pendingFrame and v.pendingFrame.pointer then v.pendingFrame.pointer=e end
      local id=self:hit(e)
      if id~=self.hover then self.hover=id; self:display() end
    end
  end)
  image:setOnLeave(function()
    local v=active(self)
    if not v then return end
    if self.drag then self.drag.left,self.drag.moved=true,true end
    if v.pendingFrame then v.pendingFrame.pointer=nil end
    self.hover=nil
    self:display()
  end)
  image:setReleaseCallback(function(e)
    local drag,v=self.drag,active(self)
    self.drag=nil
    if not drag or drag.moved or not v or not Embed.leftButton(e) or drag.frame~=v.frame then return end
    local id=self:hit(e)
    if self.hud.walker:active() or drag.walking then
      -- Require press and release on the same current room. A delayed
      -- arrival during the gesture must not turn a click into a new walk.
      if not self.readOnly and not v.readOnly and drag.stop and drag.stop==v.current
          and id==v.current and self.hud.walker:active() then v:receive("stop\n") end
      return
    end
    self:reset()
    self.hover,self.selected=nil,id
    if id and id~=v.current and v.current then v:receive("preview "..id.."\n")
    else v.preview=nil; v:send({op="preview",destination=id});self:display() end
  end)
  image:setDoubleClickCallback(function(e)
    local v,drag=active(self),self.drag
    self.drag=nil
    if not v or self.dragged or v.pendingFrame or not Embed.leftButton(e)
        or (drag and (drag.moved or drag.walking)) then return end
    local id=self:hit(e)
    if id and id==self.selected and id~=v.current and self.action~="detour" then v:receive(self:walkAction().." "..id.."\n") end
  end)
  image:setWheelCallback(function(e)
    local v=active(self)
    local delta=tonumber(e and e.angleDeltaY) or 0
    local horizontal=tonumber(e and e.angleDeltaX) or 0
    if v and math.abs(horizontal)>math.abs(delta) then
      v:send({op="pan",dx=horizontal/3,dy=0,gesture=true})
    elseif v and delta~=0 then
      -- One mouse-wheel notch is 120 units. Trackpads send many small
      -- fractions of a notch, including while scrolling slows to a stop.
      v:send({op=delta>0 and "in" or "out",x=e.x,y=e.y,gesture=true,steps=math.min(1,math.abs(delta)/120)})
    end
  end)
  self.caption:setClickCallback(function(e)
    local v=active(self)
    if not v or self.readOnly or not Embed.leftButton(e) then return end
    if self.action=="stop" then v:receive("stop\n")
    elseif self.interruption and not self.large and e and type(e.x)=="number" and e.x<self.width/2 then
      if e.x>=0 then self:retryRoute(e) end
    elseif self.action and self.selected then v:receive(self.action.." "..self.selected.."\n")
    elseif not self.large then self.hud:mapToolbarAction("large") end
  end)
end

function Embed.close(hud)
  if hud.world_timer then hud.adapter:cancelTimer(hud.world_timer); hud.world_timer=nil end
  local v=hud.world_mini
  hud.world_mini=nil
  if v then v:close() end
end

local function sync(hud,size)
  local v=hud.world_mini
  if v and v:isRunning() then
    local changed=size.width~=v.embed.width or size.height~=v.embed.height
    v.embed:layout(size)
    if changed then return v:send({op="size",width=size.width,height=size.height}) end
    return
  end
  Embed.close(hud)
  local image,caption=hud.view:chartLayers()
  local embed=setmetatable({hud=hud,image=image,caption=caption},Embed)
  embed:hide()
  embed:layout(size)
  embed:bind()
  return Window.open(hud,hud.automapper:currentRoom(),embed)
end

local function enabled(hud)
  return hud.settings.world_map and hud.started and not hud.native_map and hud:mapperEnabled()
    and hud.view and hud.view.world_size and hud.view.chartLayers and type(setBackgroundImage)=="function"
    and not hud.map_collection_unsafe
end

function Embed.schedule(hud,reload)
  if not enabled(hud) then Embed.close(hud); return end
  if reload then Embed.close(hud) end
  if hud.world_timer then return end
  local timer
  timer=hud.adapter:schedule(0.10,function()
    if hud.world_timer~=timer then return end
    hud.world_timer=nil
    if not enabled(hud) then Embed.close(hud); return end
    local ok,_,err=pcall(sync,hud,hud.view.world_size)
    if not ok or err then
      Embed.close(hud)
      hud.last_mapper_error=err or "World Map unavailable. Showing the native map."
    end
  end)
  hud.world_timer=timer
end

return Embed
