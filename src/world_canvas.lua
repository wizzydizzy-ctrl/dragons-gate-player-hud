-- Portable renderer for Mudlet labels. The native mapper stays available for editing.
local Canvas={}
local function focus(v,r)
  local f=v.camera
  f.area,f.z,f.x,f.y=r.area,r.z,r.x,r.y
  v.embed.hover=nil
end
local function chooseArea(v,area)
  local ids,xs,ys={},{},{}
  for _,r in ipairs(v.snapshot.rooms) do
    if r.area==area then
      ids[#ids+1]=r
      xs[#xs+1]=r.x
      ys[#ys+1]=r.y
    end
  end
  if #ids==0 then return end
  table.sort(xs); table.sort(ys)
  local mid=math.ceil(#ids/2)
  local best,score
  for _,r in ipairs(ids) do
    local dist=math.abs(r.x-xs[mid])+math.abs(r.y-ys[mid])+(r.z==0 and 0 or 1000)
    if not score or dist<score then best,score=r,dist end
  end
  return best
end

-- Keep a single pending frame per view. Apply every gesture to the camera
-- immediately, but let a synchronous move, resize or recenter draw it first.
function Canvas.cancelFrame(v)
  local pending=v.pendingFrame
  v.pendingFrame=nil
  if pending and pending.timer then pcall(v.hud.adapter.cancelTimer,v.hud.adapter,pending.timer) end
end

local function installImage(v,e,svg)
  -- Never use map-supplied text in a filename. A fresh filename also prevents
  -- older Qt pixmap caches returning an image from before a zoom.
  local key=tostring({}):gsub("[^%w]","")
  local path=getMudletHomeDir().."/DGHUDData/.world-"..key.."-"..v.serial..".svg"
  v.serial=v.serial+1
  local lfs=require("character_storage").filesystem()
  if lfs and lfs.symlinkattributes and lfs.symlinkattributes(path,"mode") then return nil,"Busy map image." end
  local out=io.open(path,"wb")
  if not out then return nil,"Cannot save the map drawing." end
  local wrote=out:write(svg)
  local closed=out:close()
  local ok,set=false,false
  if wrote and closed then ok,set=pcall(setBackgroundImage,e.image.name,path) end
  os.remove(path)
  if not ok or not set then return nil,"Mudlet could not display the map image." end
  return true
end

local function paint(v,pointer)
  Canvas.cancelFrame(v)
  local f,e=v.camera,v.embed
  if f.width<1 or f.height<1 then return nil,"Map is too small." end
  local svg=v.drawing:render(v.snapshot,f,v.highlights)
  if type(svg)~="string" or #svg==0 or #svg>8388608 then return nil,"Map drawing unavailable." end
  -- Qt doesn't need to reopen a file for identical pixels. Still commit
  -- the frame and update labels, hover and click targets for every event.
  if not e.visible or v.installedSVG~=svg then
    local ok,err=installImage(v,e,svg)
    if not ok then return nil,err end
    v.installedSVG=svg
  end
  local frame={width=f.width,height=f.height,area=f.area,z=f.z,x=f.x,y=f.y,scale=f.scale}
  if e.setFrame then e:setFrame(v,frame) else v.frame=frame end
  -- Recheck a stationary wheel pointer against the frame just installed.
  -- Toolbar zoom has no pointer coordinates and clears the previous hover.
  if pointer and e.hit then e.hover=e:hit(pointer) end
  if not e.visible then e.visible=true; e:layout(e) end
  e:display()
  return true
end

local function gesture(v,m,pointer)
  local adapter=v.hud.adapter
  local reduced=v.hud.reduced_load and (m.op=="move" or m.op=="status" and m.kind=="walking")
  if not (m.gesture or reduced) or not adapter or not adapter.schedule then return paint(v,pointer) end
  if v.pendingFrame then v.pendingFrame.pointer=pointer; return true end
  local pending={pointer=pointer}
  v.pendingFrame=pending
  local ok,timer=pcall(adapter.schedule,adapter,reduced and 0.10 or 1/30,function()
    if v.pendingFrame~=pending then return end
    v.pendingFrame=nil
    if v.hud.started and v:isRunning() then v:send({op="redraw",pointer=pending.pointer}) end
  end)
  if not ok or not timer then v.pendingFrame=nil; return paint(v,pointer) end
  pending.timer=timer
  return true
end

local function update(v,m)
  local f,hl,op=v.camera,v.highlights,m.op
  if op=="redraw" then return paint(v,m.pointer) end
  if op=="in" or op=="out" then
    local scale=math.min(100,math.max(4,f.scale*(op=="in" and 1.25 or .8)^(m.steps or 1)))
    if scale==f.scale then
      if v.pendingFrame then v.pendingFrame.pointer=m end
      return true
    end
    f.scale=scale
    return gesture(v,m,m)
  elseif op=="size" then
    v.embed.hover=nil
    f.width,f.height=math.floor(m.width),math.floor(m.height)
  elseif op=="pan" then
    v.embed.hover=nil
    f.x,f.y=f.x-(m.dx or 0)/f.scale,f.y+(m.dy or 0)/f.scale
    v.follow=false
    return gesture(v,m)
  elseif op=="area" then
    local here=not v.readOnly and v.known[v.current]
    local home=here and here.area==m.area
    if f.area==m.area and (v.follow or not home) then return true end
    local match=home and here or chooseArea(v,m.area)
    if not match then return false end
    v.follow=match==here
    -- Returning to the current area after a pan keeps any route preview.
    if f.area~=m.area and (not v.hud.walker or not v.hud.walker:active()) then
      hl.selected,hl.route=nil,nil
      v.preview=nil
    end
    focus(v,match)
  elseif op=="center" then
    -- With no location yet, follow the next confirmed room after resetting.
    v.follow=not v.readOnly
    focus(v,v.known[v.current] or v.initial)
  elseif op=="landmark" then
    local l=v.snapshot.labels and v.snapshot.labels[m.index]
    if not l or not tonumber(l.x) or not tonumber(l.y) or not tonumber(l.area) or not tonumber(l.z) then return false end
    v.follow=false
    focus(v,{area=l.area,z=l.z,x=l.x+(tonumber(l.width) or 0)/2,y=l.y-(tonumber(l.height) or 0)/2})
    if not v.hud.walker or not v.hud.walker:active() then v.preview=nil; hl.selected,hl.route=nil,nil end
  elseif op=="focus" then
    if not v.known[m.id] then return false end
    v.follow=not v.readOnly and m.id==v.current
    focus(v,v.known[m.id])
  elseif op=="move" then
    if v.readOnly then return true end
    local data=v.snapshot
    local moved=data.current~=m.current
    data.current=m.current
    for _,r in ipairs(m.rooms or {}) do
      local i=v.byID[r.id] or (#data.rooms+1)
      v.byID[r.id]=i
      data.rooms[i]=r
    end
    data.revision=(data.revision or 0)+1
    if moved and not v.hud.walker:active() then hl.selected,hl.route=nil,nil end
    if v.follow and v.known[m.current] then focus(v,v.known[m.current]) end
  elseif op=="preview" then
    hl.selected,hl.route=m.destination,m.route
  elseif op=="status" then
    if m.kind=="walking" then
      hl.selected,hl.route=nil,m.route
      v.follow=true
      if v.known[v.current] then focus(v,v.known[v.current]) end
    elseif m.kind=="arrived" or m.kind=="stopped" then hl.selected,hl.route=nil,nil
    else return true end
  end
  return gesture(v,m)
end

function Canvas.send(v,m)
  if not v.ready then return nil,"Map closed." end
  local ok,success,err=pcall(update,v,m)
  if ok and success then return true end
  if ok and success==false then return false end
  local reason=ok and err or tostring(success)
  v.hud.last_mapper_error=reason
  v:close()
  return nil,reason
end

function Canvas.open(window,hud,current,embed,data,known,readOnly)
  local v=setmetatable({hud=hud,embed=embed,portable=true,ready=true,snapshot=data,
    readOnly=readOnly,current=data.current,known=known,areas=data.areas,serial=0,byID={},
    room_count=#data.rooms,label_count=#(data.labels or {}),drawing=require("world_drawing").new(),
    camera={width=math.floor(embed.width),height=math.floor(embed.height),scale=embed.large and 20 or 14},
    collection=hud.map_collections and (hud.map_collections:active() or {}).id,
    follow=not readOnly,highlights={}},window)
  for i,r in ipairs(data.rooms) do v.byID[r.id]=i end
  v.initial=known[data.current] or known[1431] or data.rooms[1]
  if not v.initial then return nil,"No mapped rooms to show yet." end
  focus(v,v.initial)
  local slot=embed.large and "large_map_view_id" or "world_mini"
  hud[slot]=v
  local ok,err=Canvas.send(v,{op="open"})
  if not ok then hud[slot]=nil;return nil,err end
  return v
end
return Canvas
