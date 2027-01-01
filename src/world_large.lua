-- Floating Geyser surface for the shared map renderer and route controller.
local Embed=require("world_embed")
local Large=setmetatable({},{__index=Embed})
Large.__index=Large

-- Match world_places, including services hidden behind a room's primary icon.
local icons={
  {"$","Bank"},{"¤","Shop"},{"G","General store"},{"P","Pawnshop"},{"U","Tavern"},
  {"◊","Gems"},{"H","Herbalist"},{"+","Healer"},{"T","Trainer"},{"X","Martial arts"},
  {"*","Magick"},{"π","Psionics"},{"R","Runes"},{"i","Sign"},{"‡","Religion"},
  {"†","Altar of Taath"},{"S","Altar of Sa"},{"§","Altar of Set"},{"E","Altar of Elindale"},
  {"∞","Altar of Rinanni"},{"Ω","Altar of Odarous"},{"?","Altar of Unknown"},
  {"≋","Swimming (aqua)"},{"~","Water"},{"o","Drinking water"},{"F","Fountain"},{"W","Well"},{"O","Pond or pool"},
  {"≈","Stream"},{"=","Stairs"},{"#","Ladder"},{"V","Trapdoor"},{"@","Hole"},{"!","Drop"},{"↟","Flight"}
}
local names,symbols={},{}
for _,pair in ipairs(icons) do names[pair[1]]=pair[2]; symbols[pair[2]:lower()]=pair[1] end

local function service(text)
  if symbols[text] then return symbols[text] end
  if text:match("^flight ") then return "↟" end
  if text:find("fountain") then return "F" end
  if text:find("well") then return "W" end
  if text:find("pond") or text:find("pool") then return "O" end
  if text:find("brook") or text:find("stream") then return "≈" end
  if text:find("water") or text:find("spring") then return "o" end
end

local function escape(s)
  return (tostring(s or ""):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;"):gsub('"',"&quot;"):gsub("'","&#39;"))
end

local function paint(label,text,color,tip,second)
  local html='<center><span style="font-size:12px;color:'..(color or "#d5e9df")..';">'..escape(text)..'</span>'
  if second then html=html..'<br><span style="font-size:10px;color:#a2bcb0;">'..escape(second)..'</span>' end
  label:echo(html..'</center>')
  label:setToolTip(escape(tip or text))
end

local function areas(v)
  return v.areas or (v.snapshot and v.snapshot.areas) or {}
end

local function areaName(v,id)
  local list=areas(v)
  return list[tostring(id)] or list[id] or ("Area "..tostring(id))
end

local function describe(v,r)
  local title=(r.symbol and r.symbol~="" and r.symbol.."  " or "").."#"..r.id.."  "..(r.name or "Room")
  local detail=areaName(v,r.area).." · Floor "..r.z
  if r.detail and r.detail~="" then detail=r.detail.." · "..detail end
  if v.snapshot and v.snapshot.avoid and v.snapshot.avoid[r.id] then detail="Avoid for autowalk · "..detail end
  return title,detail
end

local function matches(v,r,icon,terms,query)
  local found=not icon or r.symbol==icon
  local direct=#terms==0 or query==r.symbol
  if direct and found then return true end
  local detail=(r.detail or ""):lower()
  local words={detail,names[r.symbol] or ""}
  for part in (detail.."·"):gmatch("(.-)·") do
    local key=service(part:match("^%s*(.-)%s*$"))
    if key then
      if key==icon then found=true end
      words[#words+1]=names[key]
    end
  end
  if not found then return false end
  if direct then return true end
  words[#words+1]=r.name or ""
  words[#words+1]=areaName(v,r.area)
  local text=table.concat(words," "):lower()
  for _,term in ipairs(terms) do
    if not text:find(term,1,true) then return false end
  end
  return true
end

local function active(self)
  local v=self.hud.large_map_view_id
  if not self.closed and v==self.window and v and v.ready and self.hud.started then return v end
end

function Large:filter(keepPosition)
  local v=active(self)
  if not v then return end
  local list={}
  local review=not self.readOnly and self.hud.map_review
  self.favorites=review and review:observe("pins") or nil
  local pins=self.favorites and self.favorites.pins or {}
  if not self.favorites then self.onlyPins=false end
  if self.menu=="icons" then
    list[1]={title="All icons"}
    for _,pair in ipairs(icons) do
      list[#list+1]={title=pair[1].."   "..pair[2],icon=pair[1]}
    end
  elseif self.menu=="areas" then
    for id,name in pairs(areas(v)) do list[#list+1]={title=name,area=tonumber(id)} end
    table.sort(list,function(a,b) return a.title<b.title end)
    table.insert(list,1,{title="All areas"})
  else
    local number=tonumber(self.query:match("^#?(%d+)$"))
    local terms={}
    if not number then
      for word in self.query:lower():gmatch("%S+") do terms[#terms+1]=word end
    end
    for id,r in pairs(v.known) do
      if (not self.onlyPins or pins[id]) and (not self.area or self.area==r.area) and (not number or number==id)
          and matches(v,r,self.icon,terms,self.query) then
        list[#list+1]={id=id,pin=pins[id],key=(r.name or ""):lower(),marked=(r.symbol or "")~=""}
      end
    end
    -- A map label has coordinates but no destination. Centre the map
    -- on the label itself and leave the route choice to the player.
    if not self.onlyPins and not number and #terms>0 and not self.icon then
      for i,l in ipairs(v.snapshot and v.snapshot.labels or {}) do
        if (not self.area or l.area==self.area) and type(l.text)=="string"
            and tonumber(l.area) and tonumber(l.z) and tonumber(l.x) and tonumber(l.y) then
          local text=(l.text.." "..areaName(v,l.area)):lower()
          local found=false
          for _,word in ipairs(terms) do
            if not text:find(word,1,true) then found=false; break end
            if l.text:lower():find(word,1,true) then found=true end
          end
          if found then
            list[#list+1]={label=l,index=i,key=l.text:lower(),marked=false}
          end
        end
      end
    end
    table.sort(list,function(a,b)
      if (a.label~=nil)~=(b.label~=nil) then return a.label==nil end
      if a.label and a.key==b.key then return a.index<b.index end
      if a.pin~=b.pin then return a.pin==true end
      if a.marked~=b.marked then return a.marked end
      if a.key==b.key then return a.id<b.id end
      return a.key<b.key
    end)
  end
  self.items=list
  if not keepPosition then self.scroll:reset() end
  paint(self.legend,self.menu=="icons" and "Back" or self.icon and names[self.icon] or "Icon legend","#91e4c1")
  paint(self.areas,self.menu=="areas" and "Back" or self.area and areaName(v,self.area) or "Areas","#91e4c1")
  paint(self.prompt,self.query~="" and self.query or "Name, #ID, service or label","#a2bcb0")
  self:layoutResults()
end

local function paintRoom(row,title,detail,tip,color)
  row:echo('<div style="margin-left:4px"><nobr><span style="font-size:12px;color:'..color..';">'..
    escape(title)..'</span></nobr><br><nobr><span style="font-size:10px;color:#a2bcb0;">'..
    escape(detail)..'</span></nobr></div>')
  row:setToolTip(escape(tip))
end

function Large:showRows(offset)
  local v=active(self)
  if not v or self.compact then return end
  self.pressed=nil
  local count=#self.items
  local finish=math.min(count,offset+self.capacity)
  local range=(offset+1).."–"..finish.." / "..count
  paint(self.count,count==0 and "0 results" or self.side<220 and finish.."/"..count or range,"#abc5ba",range)
  for i=1,math.min(self.capacity,math.max(count,1)) do
    local row=self.rows[i]
    local item=self.items[offset+i]
    row.item=item
    if item and item.id then
      local title,detail=describe(v,v.known[item.id])
      local action=self.readOnly and "Click to locate" or self.teleportOnDoubleClick and
        "Click to preview · Double-click to teleport" or "Click to preview · Double-click to walk"
      paintRoom(row,title,detail,title.." · "..detail.." · "..action,item.pin and "#ffdc87" or "#def1e8")
      if self.favorites then
        paint(row.star,item.pin and "★" or "☆",item.pin and "#ffdc87" or "#8faea1",
          (item.pin and "Unpin " or "Pin ")..title)
      end
    elseif item and item.label then
      local l=item.label
      local sub="Label · "..areaName(v,l.area).." · Floor "..l.z
      paintRoom(row,l.text,sub,l.text.." · "..sub,"#e9d6a2")
      if self.favorites then paint(row.star,"") end
    elseif item then paint(row,item.title)
    else
      paint(row,i==1 and (self.onlyPins and "No matching favorites" or "No matching rooms") or "","#abbfb6")
      if self.favorites then paint(row.star,"") end
    end
  end
end

function Large:favorite(item)
  local v=active(self)
  if not v or self.readOnly or not self.favorites or not item or not item.id or not v.known[item.id] then return end
  local review=self.hud.map_review
  local p=review:observe("pins")
  if not p or p.key~=self.favorites.key or v.collection~=(self.hud.map_collections:active() or {}).id then return end
  local result=review:command("favorite "..item.id)
  if self.hud.view and self.hud.view.updateMapInsights then self.hud.view:updateMapInsights() end
  paint(self.status,result,"#ffdc87")
end

function Large:bindRow(row)
  self.scroll:bind(row)
  self.scroll:bind(row.star)
  row.star:setClickCallback(function(e)
    if Embed.leftButton(e) and not self.compact then self:favorite(row.item) end
  end)
  row:setClickCallback(function(e)
    self.pressed=nil
    local v=active(self)
    if not v or self.compact or not Embed.leftButton(e) then return end
    local item=row.item
    local idle=not self.readOnly and self.hud.walker and not self.hud.walker:active()
    self:choose(item)
    if idle and item and item.id and item==row.item and item.id==self.selected then
      self.pressed={item=item,origin=v.current}
    end
  end)
  row:setDoubleClickCallback(function(e)
    local v,press=active(self),self.pressed
    self.pressed=nil
    if not v or not press or self.readOnly or self.compact or self.menu or not Embed.leftButton(e)
        or self.hud.walker:active() or press.item~=row.item or press.origin~=v.current
        or not v.current or self.selected~=row.item.id or self.selected==v.current then return end
    local action=self.teleportOnDoubleClick and "teleport" or self:walkAction()
    v:receive(action.." "..self.selected.."\n")
  end)
end

-- An Insights click names a room even when the sidebar is showing a menu.
function Large:locate(id)
  if self.menu then self.menu=nil; self:filter() end
  self.pressed=nil
  return self:choose({id=id})
end

function Large:choose(item)
  local v=active(self)
  if not v or not item then return end
  if self.menu then
    if self.menu=="icons" then self.icon=item.icon
    else
      self.area=item.area
      if item.area and self.readOnly and not self.hud.walker then
        -- With no mapper the area operation cannot consult walk state.
        for _,r in ipairs(v.snapshot.rooms) do
          if r.area==item.area then v:send({op="focus",id=r.id}); break end
        end
      elseif item.area then v:send({op="area",area=item.area}) end
    end
    self.menu=nil
    self:filter()
    return
  end
  if item.label then
    if not v.snapshot or not v.snapshot.labels or v.snapshot.labels[item.index]~=item.label then return end
    if v:send({op="landmark",index=item.index}) then
      self:reset()
      -- Let the next camera or route update replace this one-time hint.
      self:display("Viewing a label · Choose a room to plan a walk")
    end
    return
  end
  local id=item.id
  if not id or not v.known[id] then return end
  -- Focus may change floor and reset selection. Preview only after it succeeds.
  local ok,err=v:send({op="focus",id=id})
  if ok==false or err or not active(self) then return end
  self:reset()
  self.selected=id
  if not self.action then
    if self.readOnly or not v.current or id==v.current then
      v.preview=nil
      v:send({op="preview",destination=id})
    else
      v:receive("preview "..id.."\n")
    end
  end
  self:display()
  return true
end

function Large:put(label,x,y,w,h)
  label:move(self.x+x,self.y+y)
  if self.draggingHeader then return end -- position only
  label:resize(w,h)
  label:show()
  label:raise()
end

-- The corner extends into the panel. Leave three pixels between its
-- hitbox and the last control, accounting for the existing five-pixel margin.
local cornerDepth=14
local cornerGap=cornerDepth+3-5

local function footer(self)
  self.hasAction=self.action~=nil and not self.readOnly
  self.hasRetry=self.hasAction and self.action=="detour" and self.interruption~=nil
  local width=self.width-((self.corner and self.compact) and cornerGap or 0)
  if self.hasRetry then
    local narrow=width<285
    local button=narrow and math.floor((width-4)/2) or 92
    local x=width+5-button
    if narrow then self.status:hide()
    else self:put(self.status,5,self.h-32,width-2*button-8,27) end
    self:put(self.retry,x-button-4,self.h-32,button,27)
    self:put(self.caption,x,self.h-32,button,27)
  else
    self.retry:hide()
    self:put(self.status,5,self.h-32,width-(self.hasAction and 110 or 0),27)
    if self.hasAction then self:put(self.caption,width-101,self.h-32,106,27)
    else self.caption:hide() end
  end
end

local actions={walk="Walk",confirm="Walk anyway?",stop="Stop",detour="Find detour"}
function Large:display(hint)
  local v=active(self)
  if not v then return end
  local block=self:recover(v)
  local count=v.snapshot and v.snapshot.rooms and #v.snapshot.rooms or v.room_count
  if not self.items or self.roomCount~=count or self.known~=v.known then
    self.known,self.roomCount=v.known,count
    self:filter(true)
  end
  local r=v.known[self.hover or self.selected or v.current]
  local info=v.frame and areaName(v,v.frame.area).." · Floor "..v.frame.z or "Large Map"
  if r and (not v.frame or (r.area==v.frame.area and r.z==v.frame.z)) then
    local title,detail=describe(v,r)
    info=title.." · "..detail
  end
  local plan=v.preview
  local permission=plan and plan.permission
  local show=permission and self.selected==plan.destination and (self.action=="confirm" or self.action=="walk")
  if self.showRemember~=(not not show) then
    self.showRemember=not not show
    self:layoutInfo()
  end
  if show then
    local tip="Remember this return warning only for this exact path from #"..plan.origin.." to #"..plan.destination
    paint(self.remember,permission.saved and "Forget route" or plan.remember and "☑ Remember" or "☐ Remember",
      "#ffdc87",permission.saved and "Ask again before walking this route" or tip)
  end
  paint(self.info,info,"#e9d6a2")
  self.image:setToolTip(escape(info))
  local browsing,tip=self:recenterHint(v)
  -- The header can shrink to just a drag handle. Keep the cue on the
  -- existing button, separate from room details and the route controls.
  paint(self.center,"Recenter",browsing and "#ffb152" or nil,tip,browsing and "Browsing" or nil)
  local color=self.warning and "#ffb152" or "#91e4c1"
  local status=self.readOnly and "Read-only preview · Drag to pan · Scroll to zoom"
    or self.note or self.message
    or not v.known[v.current] and "No current room yet · Drag to pan · Scroll to zoom"
    or hint
    or browsing and "Recenter to follow your room"
    or "Click to preview · Right-click to avoid · Drag to pan · Scroll to zoom"
  local brief=status
  if self.action=="confirm" and #status*7>self.width-110 then
    brief=v.preview and v.preview.returnable==false and "No mapped return!" or "Return unknown!"
    if v.preview and v.preview.drop then brief="Drop · "..brief end
  end
  if self.hasAction~=(self.action~=nil) or self.hasRetry~=(block~=nil) then footer(self) end
  if block then
    local help=block.awaiting_room and "Waiting for room"
      or block.requirement=="stand" and "Stand up first"
      or block.requirement=="swim" and "Check swimming"
      or block.requirement=="door" and "Check passage"
      or "Blocked · #"..block.destination
    if #status*7>self.width-192 then brief=help end
    if self.width-((self.corner and self.compact) and cornerGap or 0)<285 then
      paint(self.info,help,color,status)
    end
    paint(self.retry,block.combat and "Resume walk" or "Retry route","#91e4c1",block.combat and "Resume after combat." or "Resolve the obstacle, then preview from your current room.")
  end
  paint(self.status,brief,color,status)
  paint(self.caption,actions[self.action] or "",color,status)
end

function Large:notice(data)
  if self.readOnly or self.closed then return end
  self.interruption=nil
  self.note,self.warning,self.action,self.message=data.status,data.warning,nil,nil
  if data.op=="preview" and data.route then
    self.selected=data.destination
    self.action=data.warning and "confirm" or "walk"
    self.message=data.drop and "Fall risk · confirm crossing" or data.warning and "Check the return route" or "Route to #"..data.destination
    if data.drop then self.warning=true end
  elseif data.kind=="walking" or data.kind=="paused" or data.kind=="step" then
    self.action="stop"
    self.message=data.short or (data.kind=="paused" and "Paused" or "Walking")
  elseif data.blocked then
    self.selected,self.action,self.warning=data.blocked,"detour",true
    self.message="Route blocked"
  elseif self.hud.walker and self.hud.walker:active() then
    self.action="stop"
  end
  self:display()
end

-- Use a real Mudlet user window. A top-level label is still clipped by
-- MainFrame, even when it is raised above every other HUD control.
local inset=9
local minW,minH=360,216
local function available()
  return Geyser and Geyser.UserWindow and openUserWindow and getUserWindowSize
    and moveWindow and resizeWindow and windowVisible and tempTimer and killTimer
end

local function detach(self)
  local hud=self.hud
  local name="DGHUD.LargeWindow."..(getProfileName and getProfileName() or "main")
  if (Geyser.parentWindows and Geyser.parentWindows[name]) or (windowType and windowType(name)) then
    return nil,"That window name is in use."
  end
  local size=hud.large_map_size
  local sw,sh=hud.adapter:getWindowSize()
  local w=size and size.w or math.max(540,math.min(1100,math.floor(sw*.84)))
  local h=size and size.h or math.max(340,math.min(800,math.floor(sh*.84)))
  self.popout=assert(Geyser.UserWindow:new({name=name,x=64,y=64,width=w,height=h,
    autoDock=false,docked=false,restoreLayout=false,dockPosition="floating",scrollBar=false,
    titleText=self.readOnly and "Dragons Gate · Map Preview" or "Dragons Gate · Large Map"}))
  return true
end

-- The canvas is expensive to redraw. Collapse bursts of native resize events
-- into a single redraw at the current client size, including the final event.
local function refit(self)
  if not active(self) or self.pendingSize then return end
  self.pendingSize=tempTimer(.045,function()
    self.pendingSize=nil
    if active(self) then self:resize() end
  end)
end

local function setSize(self,w,h)
  if not active(self) or not self.popout then return end
  resizeWindow(self.popout.name,math.max(minW,math.floor(w)),math.max(minH,math.floor(h)))
  refit(self)
end

local function observe(self)
  local name=self.popout.name
  self.event=self.hud.adapter:addEvent("sysUserWindowResizeEvent",function(_,_,_,which)
    if which==name then refit(self) end
  end)
  -- The operating system's Close button hides a user window without invoking
  -- our Close callback. Retire the view too so a new map can reuse its name.
  self.watch=tempTimer(.5,function()
    if active(self) and windowVisible(name)==false then self.hud:closeLargeMap() end
  end,true)
  refit(self)
end

local function grip(self,label,dx,dy,cursor)
  local start
  if label.setCursor then label:setCursor(cursor) end
  label:setClickCallback(function(e)
    start=nil
    if not active(self) or not e or not e.globalX or not e.globalY or (e.button and e.button~="LeftButton") then return end
    local w,h=getUserWindowSize(self.popout.name)
    if not w or not h then return end
    -- Absolute pointer coordinates keep working when the grip moves underneath
    -- the mouse and allow negative monitor coordinates.
    start={x=e.globalX,y=e.globalY,w=w,h=h}
    if dx==0 and dy==0 and type(getWindowGeometry)=="function" then
      local left,top=getWindowGeometry(self.popout.name)
      if type(left)=="number" and type(top)=="number" then start.left,start.top=left,top end
    end
  end)
  local function drag(e)
    if not start or not active(self) or not e or not e.globalX or not e.globalY then return end
    local x,y=e.globalX-start.x,e.globalY-start.y
    if x==0 and y==0 and not start.moved then return end
    start.moved=true
    self.restoreSize=nil
    if dx==0 and dy==0 then
      -- Older clients may not expose the native frame origin.
      if not start.left then
        start.left=e.globalX-(e.x or 0)-inset-5
        start.top=e.globalY-(e.y or 0)-inset-5-20
      end
      moveWindow(self.popout.name,start.left+x,start.top+y)
    else
      setSize(self,start.w+x*dx,start.h+y*dy)
    end
  end
  label:setMoveCallback(function(e)
    if not Embed.dragHeld(e) then start=nil end
    drag(e)
  end)
  label:setReleaseCallback(function(e) drag(e); start=nil end)
end

local function bindFloating(self)
  grip(self,self.header,0,0,"OpenHand")
  grip(self,self.rightEdge,1,0,"ResizeHorizontal")
  grip(self,self.bottomEdge,0,1,"ResizeVertical")
  grip(self,self.corner,1,1,"ResizeTopLeft")
  self.header:setDoubleClickCallback(function(e)
    if not active(self) or not Embed.leftButton(e) then return end
    local saved=self.restoreSize
    if saved then
      self.restoreSize=nil
      setSize(self,saved.w,saved.h)
      return
    end
    -- Resize in place, even on a different monitor. A user resize can
    -- precede the deferred layout, so read the current dimensions here.
    local w,h=getUserWindowSize(self.popout.name)
    local sw,sh=self.hud.adapter:getWindowSize()
    if not w or not h or sw<=0 or sh<=0 or (w>=sw and h>=sh) then return end
    self.restoreSize={w=w,h=h}
    setSize(self,math.max(w,sw),math.max(h,sh))
  end)
  local function change(delta)
    if not active(self) then return end
    self.restoreSize=nil
    local w,h=getUserWindowSize(self.popout.name)
    if w and h then setSize(self,w+delta*140,h+delta*90) end
  end
  self.smaller:setClickCallback(function() change(-1) end)
  self.larger:setClickCallback(function() change(1) end)
end

local function clamp(n,limit) return math.max(0,math.min(n,limit)) end

function Large:fit()
  if self.popout then
    local w,h=getUserWindowSize(self.popout.name)
    if not w or not h or w<2 or h<2 then return nil,"Map window is unavailable." end
    if w<minW or h<minH then
      w,h=math.max(w,minW),math.max(h,minH)
      resizeWindow(self.popout.name,w,h)
    end
    self.hud.large_map_size={w=w,h=h}
    self.x,self.y=inset,inset
    self.w,self.h=w-2*inset,h-2*inset
    self.compact=self.w<520 or self.h<265
  else
    local a=self.hud.adapter
    local w,h
    if a and a.getWindowSize then w,h=a:getWindowSize() else w,h=getMainWindowSize() end
    if w<2 or h<2 then return nil end -- minimized
    if w<240 or h<150 then return nil,"Enlarge the Mudlet window to show Large Map." end
    self.screenW,self.screenH=w,h
    self.w=self.maximized and w or math.min(w,math.max(560,math.floor(w*0.88)))
    self.h=self.maximized and h or math.min(h,math.max(380,math.floor(h*0.86)))
    self.x=self.maximized and 0 or clamp(self.left or math.floor((w-self.w)/2),w-self.w)
    self.y=self.maximized and 0 or clamp(self.top or math.floor((h-self.h)/2),h-self.h)
    self.compact=self.w<360 or self.h<240
  end
  self.side=self.compact and 0 or math.min(300,math.max(170,math.floor(self.w*.28)))
  self.width=self.w-(self.compact and 10 or self.side+16)
  self.height=self.h-96
  self.capacity=self.compact and 1 or math.min(32,math.floor((self.h-156)/38))
  return true
end

local function widget(self,key,background,input)
  local class=input and Geyser.CommandLine or Geyser.Label
  local obj=assert(class:new({name="DGHUD.LargeMap."..key,x=0,y=0,width=1,height=1,hidden=true},self.popout))
  self.widgets[#self.widgets+1]=obj
  obj:setStyleSheet("background:"..(background or "#20372f")..";color:#d5e9df;border:0px;border-radius:3px;")
  return obj
end

function Large:layoutInfo()
  local extra=self.showRemember and 112 or 0
  self:put(self.info,5,self.h-56,self.width-extra,22)
  if self.showRemember then self:put(self.remember,self.width-103,self.h-56,108,22)
  else self.remember:hide() end
end

function Large:layoutResults()
  if self.compact or not self.items then return end
  local x,side,h=self.w-self.side-5,self.side,self.h
  local stars=self.favorites and not self.menu
  local gutter=#self.items>self.capacity and 14 or 0
  local content=side-gutter
  local visible=math.min(self.capacity,math.max(1,#self.items))
  for i=1,self.capacity do
    local row=self.rows[i]
    if not row then
      row=widget(self,"Place"..i,i%2==1 and "#182e26" or "#13251f")
      self.rows[i]=row
      row.star=widget(self,"Pin"..i,"#1b342a")
      self:bindRow(row)
    end
    if i<=visible then
      local y=117+(i-1)*38
      if stars then self:put(row.star,x,y,25,36) else row.star:hide() end
      self:put(row,x+(stars and 27 or 0),y,content-(stars and 27 or 0),36)
    end
  end
  for i=visible+1,#self.rows do self.rows[i].item=nil; self.rows[i]:hide(); self.rows[i].star:hide() end
  local footerWidth=side-(self.corner and cornerGap or 0)
  local extra=self.favorites and 47 or 0
  self:put(self.count,x,h-34,footerWidth-extra-40,28)
  if self.favorites then
    self:put(self.only,x+footerWidth-extra-37,h-34,44,28)
    paint(self.only,self.onlyPins and "★ On" or "☆",self.onlyPins and "#ffdc87" or "#b7cebf","Show only favorites")
  else self.only:hide() end
  self:put(self.topButton,x+footerWidth-34,h-34,34,28)
  self.scroll:layout(#self.items,self.capacity,self.capacity*38-2,function(obj,y,height)
    self:put(obj,x+side-11,117+y,11,height)
  end)
end

function Large:layout(size)
  if self.closed then return end
  local w,h,side=self.w,self.h,self.side
  self:put(self.panel,0,0,w,h)
  if self.popout then
    local narrow=w<480
    local button=narrow and 47 or 66
    self:put(self.header,5,5,w-217-button*2,28)
    self:put(self.smaller,w-209-button*2,5,button,28)
    self:put(self.larger,w-206-button,5,button,28)
    paint(self.smaller,narrow and "Less" or "Smaller","#b6e9d9","Shrink the map window")
    paint(self.larger,narrow and "More" or "Larger","#b6e9d9","Enlarge the map window")
    paint(self.header,narrow and "✥" or (self.readOnly and "✥  Preview" or "✥  Large Map"),
      "#efdb9d","Drag to move the window · Double-click to enlarge or restore")
    self:put(self.rightEdge,w,-inset,inset,h+inset-cornerDepth)
    self:put(self.bottomEdge,-inset,h,w+inset-cornerDepth,inset)
    self:put(self.corner,w-cornerDepth,h-cornerDepth,inset+cornerDepth,inset+cornerDepth)
  else
    self:put(self.header,5,5,w-211,28)
  end
  self:put(self.zoomOut,w-203,5,32,28)
  self:put(self.zoomIn,w-168,5,32,28)
  self:put(self.center,w-133,5,65,28)
  self:put(self.close,w-65,5,60,28)
  self:put(self.image,5,38,self.width,self.height)
  if self.compact then
    for _,key in ipairs({"prompt","search","clear","legend","areas","topButton","count","only","track","thumb"}) do self[key]:hide() end
    for _,row in ipairs(self.rows) do row:hide(); row.star:hide() end
    self:layoutInfo()
    footer(self)
    self.visible=true
    return
  end
  local x=w-side-5
  self:put(self.prompt,x,37,side,20)
  self:put(self.search,x,57,side-47,26)
  self:put(self.clear,x+side-44,57,44,26)
  local half=math.floor(side/2)
  self:put(self.legend,x,87,half-2,26)
  self:put(self.areas,x+half+2,87,side-half-2,26)
  self:layoutResults()
  self:layoutInfo()
  footer(self)
  self.visible=true
end

function Large:resize()
  local v=active(self)
  if not v then return end
  local w,h=self.width,self.height
  local fits,why=self:fit()
  if not fits then
    -- Close an overlay that cannot fit its toolbar. Ignore minimized windows.
    if why and not self.popout then self.hud:closeLargeMap() end
    return
  end
  self:layout(self)
  if self.width~=w or self.height~=h then v:send({op="size",width=self.width,height=self.height}) end
end

function Large:bind()
  Embed.bind(self)
  self.retry:setClickCallback(function(e) self:retryRoute(e) end)
  -- The shared click bindings offer walking. In preview mode inspection must
  -- also work with no active mapper, walker, or current room.
  if self.readOnly then
    self.image:setDoubleClickCallback(function() self.drag=nil end)
    self.image:setReleaseCallback(function(e)
      local drag=self.drag
      self.drag=nil
      local v=active(self)
      if drag and not drag.moved and v and drag.frame==v.frame and Embed.leftButton(e) then
        self.selected=self:hit(e)
        v:send({op="preview",destination=self.selected})
        self:display()
      end
    end)
  end
  self.close:setClickCallback(function() if active(self) then self.hud:closeLargeMap() end end)
  if self.popout then
    bindFloating(self)
  else
    self.header:setClickCallback(function(e)
      self.grip=nil
      if e and Embed.leftButton(e) and active(self) then
        self.grip={x=e.x,y=e.y,gx=e.globalX,gy=e.globalY,x0=self.x,y0=self.y}
      end
    end)
    self.header:setMoveCallback(function(e)
      local g=self.grip
      if not g or not active(self) then return end
      if not Embed.dragHeld(e,g.left) then self.grip=nil; return end
      local x=g.gx and e.globalX and g.x0+e.globalX-g.gx or self.x+e.x-g.x
      local y=g.gy and e.globalY and g.y0+e.globalY-g.gy or self.y+e.y-g.y
      if self.maximized then
        if math.abs(x)+math.abs(y)<=3 then return end
        -- Restore on a deliberate title drag, preserving the grab point.
        -- Keep single and double clicks on the header free of movement.
        self.maximized=false
        self.left,self.top=x,y
        self:resize()
        return
      end
      self.left,self.top=clamp(x,self.screenW-self.w),clamp(y,self.screenH-self.h)
      if self.x==self.left and self.y==self.top then return end
      self.x,self.y=self.left,self.top
      self.draggingHeader=true
      self:layout(self)
      self.draggingHeader=nil
    end)
    self.header:setReleaseCallback(function() self.grip=nil end)
    self.header:setOnLeave(function() if self.grip then self.grip.left=true end end)
    self.header:setDoubleClickCallback(function(e)
      if not Embed.leftButton(e) then return end
      self.grip=nil
      self.maximized=not self.maximized
      self:resize()
    end)
  end
  for key,op in pairs({zoomIn="in",zoomOut="out",center="center"}) do
    self[key]:setClickCallback(function()
      local v=active(self)
      if v then v:send({op=op}) end
    end)
  end
  self.search:setAction(function(value)
    if active(self) then
      self.query=tostring(value or ""):match("^%s*(.-)%s*$")
      self.menu=nil
      self:filter()
    end
    return true
  end)
  self.clear:setClickCallback(function()
    if not active(self) then return end
    self.search:clear()
    self.query,self.icon,self.area,self.menu,self.onlyPins="",nil,nil,nil,false
    self:filter()
  end)
  for key,menu in pairs({legend="icons",areas="areas"}) do
    self[key]:setClickCallback(function()
      if self.menu==menu then self.menu=nil else self.menu=menu end
      self:filter()
    end)
  end
  self.scroll=require("map_list").new(self.track,self.thumb,
    function() return active(self) and not self.compact end,
    function(offset) self:showRows(offset) end)
  self.scroll:bind(self.count)
  self.topButton:setClickCallback(function() self.scroll:scroll(0) end)
  self.only:setClickCallback(function()
    if active(self) and self.favorites then
      self.onlyPins=not self.onlyPins
      self.menu=nil
      self:filter()
    end
  end)
  self.remember:setClickCallback(function(e)
    local v=active(self)
    if not v or not self.showRemember or self.readOnly or not Embed.leftButton(e) then return end
    local plan=v.preview
    if not plan or not plan.permission or plan.destination~=self.selected then return end
    if plan.permission.saved then
      if self.hud.map_review:observe("remember",plan,false) then v:receive("preview "..plan.destination.."\n")
      else paint(self.status,"Could not forget the route.","#ffb152") end
    else
      plan.remember=not plan.remember
      self:display()
    end
  end)
end

function Large:hide()
  if self.closed then return end
  self.closed,self.visible,self.drag,self.grip=true,false,nil,nil
  local hud=self.hud
  if self.window and hud.large_map_view_id==self.window then hud.large_map_view_id=nil end
  if self.event then pcall(hud.adapter.killEvent,hud.adapter,self.event) end
  if self.pendingSize then pcall(killTimer,self.pendingSize) end
  if self.watch then pcall(killTimer,self.watch) end
  -- Mudlet can retain the command-line action after deleting its widget.
  -- Unregister it while the search box still exists. The captured window
  -- owns the entire room graph, drawing and search index.
  if self.search then
    pcall(self.search.hide,self.search)
    if self.search.resetAction then pcall(self.search.resetAction,self.search) end
  end
  self.window,self.known,self.items,self.favorites=nil,nil,nil,nil
  for _,row in ipairs(self.rows) do row.item=nil end
  for _,obj in ipairs(self.widgets) do
    pcall(obj.hide,obj)
    if obj.delete then pcall(obj.delete,obj) end
  end
  if self.popout then
    pcall(self.popout.hide,self.popout)
    pcall(self.popout.delete,self.popout)
    self.popout=nil
  end
end

local function create(self,current,data)
  local hud=self.hud
  if hud.large_map_view_id then hud:closeLargeMap() end
  if self.floating then
    local made,reason=detach(self)
    if not made then return nil,reason end
  end
  local ok,why=self:fit()
  if not ok then return nil,why or "Map window is unavailable." end
  self.panel=widget(self,"Panel","#0c1713")
  self.image=widget(self,"Image","transparent")
  self.header=widget(self,"Header","#18342c")
  paint(self.header,self.readOnly and "World Map · Preview" or "Large Map","#efdb9d","Drag to move · Double-click to maximize or restore")
  if self.popout then
    self.smaller=widget(self,"smaller")
    self.larger=widget(self,"larger")
    self.rightEdge=widget(self,"rightEdge","#28493f")
    self.bottomEdge=widget(self,"bottomEdge","#28493f")
    self.corner=widget(self,"corner","#376956")
    paint(self.corner,"◢","#ffdc87","Drag to resize the window")
    self.rightEdge:setToolTip("Drag to change width")
    self.bottomEdge:setToolTip("Drag to change height")
  end

  self.track=widget(self,"Track","#11261e")
  self.thumb=widget(self,"Thumb","#68af91")
  self.search=widget(self,"Search","#253d33",true)
  for _,key in ipairs({"prompt","count","info","status"}) do self[key]=widget(self,key,"transparent") end
  for key,title in pairs({caption="",retry="Retry route",zoomOut="−",zoomIn="+",center="Recenter",close="Close",clear="Clear",
      legend="Icon legend",areas="Areas",topButton="↑",only="☆",remember=""}) do
    self[key]=widget(self,key)
    paint(self[key],title)
  end
  self.topButton:setToolTip("Back to top")
  self:reset()
  self:bind()
  if self.readOnly then current=nil end
  local v,err=require("world_window").open(hud,current,self,data)
  if not v then return nil,err or "No mapped rooms to show yet." end
  self.window=v
  hud.large_map_view_id=v
  if not self.visible then self:layout(self) end
  self:display()
  if self.popout then
    observe(self)
  elseif hud.adapter and hud.adapter.addEvent then
    self.event=hud.adapter:addEvent("sysWindowResizeEvent",function() self:resize() end)
  end
  return v
end

local function open(hud,current,previewData,floating)
  local self=setmetatable({hud=hud,large=true,floating=floating,readOnly=previewData~=nil,widgets={},rows={},query=""},Large)
  local ok,v,err=pcall(create,self,current,previewData)
  if ok and v then return v end
  if self.window then pcall(self.window.close,self.window) end
  self:hide()
  return nil,ok and err or "Could not open Large Map in Mudlet."
end

function Large.open(hud,current,previewData)
  if available() then
    local view,err=open(hud,current,previewData,true)
    if view then return view end
    if hud.reportMapTransfer then
      hud:reportMapTransfer("Separate window unavailable. Opening inside Mudlet. "..tostring(err),true)
    end
  end
  return open(hud,current,previewData,false)
end

return Large
