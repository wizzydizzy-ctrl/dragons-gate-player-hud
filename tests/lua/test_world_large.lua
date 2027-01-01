local Large=require("world_large")
local Window=require("world_window")

local function widgetClass()
  local class={}
  class.__index=class
  function class:new(spec,parent)
    spec.parent=parent
    return setmetatable(spec,self)
  end
  function class:move(x,y) self.x,self.y=x,y end
  function class:resize(w,h) assert(w>0 and h>0); self.width,self.height=w,h end
  function class:raise() end
  function class:show() self.hidden=false end
  function class:hide() self.hidden=true end
  function class:delete() self.deleted=true end
  function class:clear() self.cleared=true end
  function class:echo(html) self.html=html end
  for _,key in ipairs({"StyleSheet","ToolTip","ClickCallback","ReleaseCallback","DoubleClickCallback",
      "MoveCallback","OnLeave","WheelCallback","Action"}) do
    class["set"..key]=function(self,value) self[key]=value end
  end
  return class
end

local function fixture(fn)
  local geyser,open=_G.Geyser,Window.open
  local data={rooms={
    {id=1,name="Bridge",area=1,x=0,y=0,z=0},
    {id=2,name="<Gold & 'Silver'>",area=1,x=1,y=0,z=0,symbol="$",detail="Bank · Healer"},
    {id=20,name="North Gate",area=2,x=1,y=1,z=1,symbol="i",detail='Sign · "Marble fountain"'}
  },areas={["1"]="Spur",["2"]="<North>"},labels={}}
  local h={started=true,adapter={},walker={},world_mini={ready=true},w=1000,h=650}
  function h.adapter:getWindowSize() return h.w,h.h end
  function h.adapter:addEvent(name,fn) eq(name,"sysWindowResizeEvent"); h.event=fn; return 9 end
  function h.adapter:killEvent(id) eq(id,9); h.event=nil end
  function h.walker:active() return h.moving end
  function h:closeLargeMap()
    local v=self.large_map_view_id
    self.large_map_view_id=nil
    v:close()
  end
  _G.Geyser={Label=widgetClass(),CommandLine=widgetClass()}
  Window.open=function(hud,current,e,preview)
    eq(hud,h); eq(e.large,true)
    if h.fail then h.failed=e; return nil,"No drawing" end
    local v={known={},snapshot=preview or data,embed=e,ready=true,current=current,requests={},sent={}}
    function v:close() self.ready=false; self.embed:hide() end
    function v:receive(line) self.requests[#self.requests+1]=line end
    function v:send(m)
      self.sent[#self.sent+1]=m
      if m.op=="size" then self.frame.width,self.frame.height=m.width,m.height end
      if m.op=="focus" then
        local r=self.known[m.id]
        e:setFrame(self,{width=e.width,height=e.height,scale=20,x=r.x,y=r.y,area=r.area,z=r.z})
      end
      e:display()
      return true
    end
    for _,r in ipairs(v.snapshot.rooms) do v.known[r.id]=r end
    v.frame={width=e.width,height=e.height,area=1,z=0,x=0,y=0,scale=20}
    e.visible=true
    e:layout(e)
    e:display()
    return v
  end
  local ok,err=pcall(fn,h,data,open)
  Window.open,_G.Geyser=open,geyser
  assert(ok,err)
end

local function contains(label,s)
  assert(label.html:find(s,1,true),label.html)
end

-- Exercise both real cameras and the room-update path without a Mudlet profile.
local function maps(fn)
  fixture(function(h,data,open)
    Window.open=open
    local rooms={}
    for _,r in ipairs(data.rooms) do rooms[r.id]=r end
    h.map={listRooms=function() return {1,2,20} end,isOwned=function(_,id) return rooms[id]~=nil end,api={
      getRoomCoordinates=function(id) local r=rooms[id]; return r.x,r.y,r.z end,
      getRoomArea=function(id) return rooms[id].area end,
      getAreaTable=function() return {Spur=1,["<North>"]=2} end,
      getRoomUserData=function(id,key) return key=="dghud.room_name" and rooms[id].name or rooms[id].detail end,
      getRoomChar=function(id) return rooms[id].symbol end,
      getRoomExits=function() return {} end,getSpecialExits=function() return {} end,
      getMapLabels=function(area) if area==1 then return {"Market"} end end,
      getMapLabel=function() return {Text="Market",X=7,Y=9,Z=0,Width=2,Height=2} end,
      getAreaUserData=function() end}}
    h.mapperEnabled=function() return true end
    h.automapper={currentRoom=function() return 1 end}
    function h.map:route(from,to) return {rooms={from,to},commands={"e"}} end
    function h:routeShape(_,_,raw) return raw end
    function h:walkTo() error("browsing started a walk") end
    local home,image,file,remove,fs=getMudletHomeDir,setBackgroundImage,io.open,os.remove,lfs
    _G.getMudletHomeDir=function() return "/test" end
    _G.setBackgroundImage=function() return true end
    _G.lfs=nil
    io.open=function() return {write=function() return true end,close=function() return true end} end
    os.remove=function() return true end
    local ok,err=pcall(fn,h,data)
    _G.getMudletHomeDir,_G.setBackgroundImage,io.open,os.remove,_G.lfs=home,image,file,remove,fs
    assert(ok,err)
  end)
end

test("Large Map and embedded browsing stay independent through movement and Recenter",function()
  maps(function(h)
    local large=assert(Large.open(h,1))
    local e=large.embed
    local Embed=require("world_embed")
    local m=setmetatable({hud=h,width=92,height=80,top=0,
      image=Geyser.Label:new({name="mini"}),caption=Geyser.Label:new({})},Embed)
    m:bind()
    local mini=assert(Window.open(h,1,m))
    e.areas.ClickCallback()
    for _,row in ipairs(e.rows) do if row.item and row.item.area==2 then row.ClickCallback(); break end end
    eq(large.frame.area,2); eq(large.follow,false); contains(e.center,"Browsing")
    contains(e.center,"Recenter"); contains(e.info,"&lt;North&gt;")
    eq(mini.follow,true); contains(m.caption,"Bridge")
    m.image.ClickCallback({x=46,y=40}); m.image.MoveCallback({x=60,y=40}); m.image.ReleaseCallback({x=60,y=40})
    eq(mini.frame.x,-1); eq(mini.follow,false); contains(m.caption,"Browsing"); contains(m.caption,"◎")
    e.image.MoveCallback({x=e.width/2,y=e.height/2}); contains(e.info,"North Gate")
    m.image.MoveCallback({x=60,y=40}); contains(m.caption,"Bridge")
    assert(large:move(2)); assert(mini:move(2))
    eq(large.current,2); eq(large.frame.area,2); eq(large.frame.z,1)
    eq(mini.current,2); eq(mini.frame.x,-1); contains(m.caption,"Bridge")
    contains(e.info,"North Gate"); contains(e.center,"Browsing")
    m.image.OnLeave(); contains(m.caption,"Browsing")
    assert(m.caption.ToolTip:find("recenter",1,true)); assert(m.image.ToolTip:find("#2",1,true))
    e.center.ClickCallback()
    eq(large.follow,true); eq(large.frame.area,1); eq(large.frame.x,1); eq(e.hover,nil)
    assert(not e.center.html:find("Browsing")); contains(e.info,"#2")
    eq(mini.follow,false); assert(mini:send({op="center"}))
    eq(mini.follow,true); eq(mini.frame.x,1); contains(m.caption,"&lt;Gold")
    assert(large:move(20)); assert(mini:move(20))
    eq(large.frame.z,1); eq(mini.frame.z,1); eq(mini.frame.area,2)
    assert(mini:send({op="area",area=1})); eq(mini.follow,false); contains(m.caption,"Browsing")
    assert(mini:send({op="area",area=2})); eq(mini.follow,true); contains(m.caption,"North Gate")
  end)
end)

test("Large Map detaches the native search action before deleting its window",function()
  fixture(function(h)
    for i=1,4 do
      local v=assert(Large.open(h,1))
      local e=v.embed
      local native=e.search.Action
      function e.search:resetAction()
        assert(not self.deleted)
        self.Action=nil
        native=nil
      end
      native("Bridge")
      h:closeLargeMap()
      eq(native,nil);eq(e.items,nil);eq(e.known,nil);eq(e.window,nil)
    end
  end)
end)

test("Room and label search suspend following until returning to the current room",function()
  maps(function(h)
    local v=assert(Large.open(h,1))
    local e=v.embed
    e.search.Action("#2"); e.rows[1].ClickCallback()
    eq(v.follow,false); eq(v.frame.x,1); contains(e.center,"Browsing")
    contains(e.info,"#2"); contains(e.caption,"Walk"); contains(e.status,"1 step")
    e.image.WheelCallback({angleDeltaX=120})
    eq(v.frame.x,-1); eq(v.preview.destination,2); contains(e.caption,"Walk")
    assert(v:send({op="area",area=1}))
    eq(v.follow,true); eq(v.frame.x,0); eq(v.preview.destination,2); contains(e.caption,"Walk")
    e.image.WheelCallback({angleDeltaX=120}); eq(v.follow,false)
    e.search.Action("#1"); e.rows[1].ClickCallback()
    eq(v.follow,true); eq(v.preview,nil); eq(v.frame.x,0); assert(not e.center.html:find("Browsing"))
    e.search.Action("Market"); e.rows[1].ClickCallback()
    eq(v.frame.x,8); eq(v.frame.y,8); eq(v.follow,false); contains(e.center,"Browsing")
    eq(v.preview,nil); eq(e.action,nil); contains(e.status,"Viewing a label")
    e.center.ClickCallback()
    eq(v.follow,true); eq(v.frame.x,0); assert(not e.status.html:find("Viewing a label"))
    e.zoomIn.ClickCallback(); eq(v.follow,true)
    e.search.Action("#20"); e.rows[1].ClickCallback()
    eq(v.preview.destination,20); eq(v.frame.area,2)
    assert(v:move(2)); eq(v.current,2); eq(v.frame.area,2); eq(v.follow,false)
    eq(v.preview,nil); eq(e.action,nil); eq(v.highlights.route,nil)
    contains(e.status,"Recenter to follow"); contains(e.center,"Browsing")
  end)
end)

test("Compact Large Map keeps Recenter distinct from progress and interruption controls",function()
  maps(function(h)
    h.w,h.h=240,150
    local v=assert(Large.open(h,1))
    local e=v.embed
    h.moving=true
    v:notice({op="status",kind="paused",status="Paused for time"})
    e.image.WheelCallback({angleDeltaX=120})
    assert(e.compact and not e.center.hidden and e.center.x+e.center.width<e.close.x)
    contains(e.center,"Browsing"); contains(e.status,"Paused for time"); contains(e.caption,"Stop")
    assert(v:send({op="area",area=2})); e.center.ClickCallback()
    contains(e.status,"Paused for time"); contains(e.caption,"Stop"); eq(v.follow,true)
    h.moving=false
    h.walker.last_interruption={from=1,destination=2,command="e",requirement="stand"}
    v:notice({op="status",kind="stopped",blocked=2,status="Stand first"})
    e.image.WheelCallback({angleDeltaX=120})
    contains(e.center,"Browsing"); contains(e.info,"Stand up first")
    contains(e.retry,"Retry route"); contains(e.caption,"Find detour")
    e.center.ClickCallback()
    eq(v.follow,true); eq(e.interruption,h.walker.last_interruption); eq(e.action,"detour")
  end)
end)

test("Recenter without a current room resets the view and a preview never promises tracking",function()
  maps(function(h,data)
    local v=assert(Large.open(h,nil))
    local e=v.embed
    e.image.WheelCallback({angleDeltaX=120})
    assert(not e.center.html:find("Browsing")); assert(e.center.ToolTip:find("current room",1,true))
    contains(e.status,"No current room")
    e.center.ClickCallback(); eq(v.frame.x,v.initial.x); eq(v.current,nil)
    assert(v:move(2)); eq(v.frame.x,1); eq(v.follow,true)
    h.walker=nil
    local p=assert(Large.open(h,1,data))
    e=p.embed
    e.search.Action("#20"); e.rows[1].ClickCallback()
    eq(p.frame.area,2); contains(e.status,"Read-only"); contains(e.info,"North Gate")
    assert(not e.center.html:find("Browsing")); assert(not e.center.ToolTip:lower():find("follow"))
    e.center.ClickCallback(); eq(p.frame.area,1); eq(p.current,nil); eq(e.action,nil)
    assert(p:send({op="area",area=2})); eq(p.follow,false); contains(e.status,"Read-only")
    e.center.ClickCallback()
    p:move(2); eq(p.frame.x,0); eq(data.current,nil)
  end)
end)

test("Large Map searches all rooms by name, exact ID, area and secondary service",function()
  fixture(function(h)
    local v=assert(Large.open(h,1))
    local e=v.embed
    eq(h.large_map_view_id,v); eq(h.world_mini.ready,true)
    e.search.Action(" bRIDge "); eq(#e.items,1); eq(e.items[1].id,1)
    e.search.Action("2"); eq(#e.items,1); eq(e.items[1].id,2)
    e.search.Action("#20"); eq(#e.items,1); eq(e.items[1].id,20)
    contains(e.rows[1],"&lt;North&gt;"); contains(e.rows[1],"&quot;Marble fountain&quot;")
    e.search.Action("Spur healer")
    eq(#e.items,1); contains(e.rows[1],"&lt;Gold &amp; &#39;Silver&#39;&gt;")
    e.rows[1].ClickCallback()
    eq(v.sent[1].op,"focus"); eq(v.sent[1].id,2); eq(v.requests[1],"preview 2\n")
    e.search.Action("[<img>"); eq(#e.items,0); contains(e.prompt,"&lt;img&gt;")
    e.rows[1].ClickCallback(); eq(#v.requests,1)
    e.clear.ClickCallback(); eq(#e.items,3); eq(e.search.cleared,true)
  end)
end)

test("Large Map swimming search and legend include secondary swim details",function()
  fixture(function(h)
    local v=assert(Large.open(h,1))
    local e=v.embed
    v.known[1].symbol="≋"
    v.known[2].detail="Bank · Swimming (aqua)"
    for _,query in ipairs({"aqua","swim"}) do e.search.Action(query);eq(#e.items,2) end
    e.clear.ClickCallback();e.legend.ClickCallback()
    local found
    for _,item in ipairs(e.items) do if item.icon=="≋" then found=true end end
    assert(found);e.menu=nil;e.icon="≋";e:filter()
    eq(#e.items,2);eq(#v.requests,0)
  end)
end)

test("Large Map scrolls icon filters and changes area without walking",function()
  fixture(function(h)
    local v=assert(Large.open(h,1))
    local e=v.embed
    e.legend.ClickCallback()
    e.rows[1].WheelCallback({angleDeltaY=-120}); eq(e.scroll.offset,3)
    e.topButton.ClickCallback(); eq(e.scroll.offset,0)
    for _,row in ipairs(e.rows) do if row.item.icon=="+" then row.ClickCallback(); break end end
    eq(e.icon,"+"); eq(#e.items,1); eq(e.items[1].id,2)
    e.search.Action("gate"); eq(#e.items,0)
    e.clear.ClickCallback()
    e.areas.ClickCallback()
    for _,row in ipairs(e.rows) do if row.item and row.item.area==2 then row.ClickCallback(); break end end
    eq(e.area,2); eq(#e.items,1); eq(v.sent[1].area,2); eq(v.sent[1].op,"area")
    eq(#v.requests,0)
  end)
end)

test("Large Map shares map gestures and exposes distinct preview, warning, stop and detour actions",function()
  fixture(function(h)
    local v=assert(Large.open(h,1))
    local e=v.embed
    local image=e.image
    local hit={x=e.width/2+20,y=e.height/2,button="LeftButton"}
    image.ClickCallback(hit); image.MoveCallback({x=hit.x+9,y=hit.y}); image.ReleaseCallback(hit)
    eq(v.sent[1].op,"pan"); eq(#v.requests,0)
    image.WheelCallback({angleDeltaY=120}); eq(v.sent[2].op,"in")
    e.zoomOut.ClickCallback(); eq(v.sent[3].op,"out")
    e.center.ClickCallback(); eq(v.sent[4].op,"center")
    image.ClickCallback(hit); image.ReleaseCallback(hit); eq(v.requests[1],"preview 2\n")
    e:notice({op="preview",route={1,2},destination=2,status="1 step"})
    e.caption.ClickCallback(); eq(v.requests[2],"walk 2\n")
    e:notice({op="preview",route={1,2},destination=2,status="<No return>",warning=true})
    contains(e.status,"&lt;No return&gt;"); contains(e.caption,"Walk anyway?")
    e.caption.ClickCallback(); eq(v.requests[3],"confirm 2\n")
    e:setFrame(v,{area=2,z=1}); e.caption.ClickCallback(); eq(#v.requests,3)
    e:notice({kind="step",status="e & w"})
    e.caption.ClickCallback(); eq(v.requests[4],"stop\n")
    e:notice({kind="stopped",blocked=2,status="Blocked"})
    e.caption.ClickCallback(); eq(v.requests[5],"detour 2\n")
    h.moving=true; e:reset(); e:display(); contains(e.caption,"Stop")
  end)
end)

test("Large Map separates Retry route and Find detour and allows current-room cancellation",function()
  fixture(function(h)
    local v=assert(Large.open(h,1))
    local e=v.embed
    local b={destination=2,command="go 2nd lake",reason="It's closed!",from=1}
    h.walker.last_interruption=b
    e:notice({op="status",kind="stopped",blocked=2,status="It's closed!"})
    contains(e.retry,"Retry route"); contains(e.caption,"Find detour")
    for _,width in ipairs({1000,360,240}) do
      h.w=width; h.event()
      assert(not e.retry.hidden and not e.caption.hidden)
      assert(e.retry.x>=0 and e.retry.x+e.retry.width<e.caption.x)
      assert(e.caption.x+e.caption.width<=width)
    end
    e.retry.ClickCallback({button="RightButton"}); eq(#v.requests,0)
    e.retry.ClickCallback(); eq(v.requests[1],"preview 2\n")
    e.caption.ClickCallback(); eq(v.requests[2],"detour 2\n")
    h.walker.last_interruption=nil; h.moving=true
    e:notice({kind="walking",status="Walking"})
    eq(e.retry.hidden,true)
    e.retry.ClickCallback(); eq(#v.requests,2)
    local pos={x=e.width/2,y=e.height/2,button="LeftButton"}
    e.image.ClickCallback(pos); e.image.ReleaseCallback(pos)
    eq(v.requests[3],"stop\n")
  end)
end)

test("Large Map preview is inspection only, even on double clicks and live notices",function()
  fixture(function(h,data)
    h.walker=nil
    local v=assert(Large.open(h,1,data))
    local e=v.embed
    eq(v.current,nil); eq(v.snapshot,data); eq(data.current,nil)
    contains(e.header,"Preview"); eq(e.caption.hidden,true)
    local hit={x=e.width/2+20,y=e.height/2}
    e.image.ClickCallback(hit); e.image.ReleaseCallback(hit); eq(e.selected,2)
    e.image.DoubleClickCallback(hit)
    e:notice({kind="walking",status="Walking"})
    e.caption.ClickCallback(); contains(e.status,"Read-only")
    e.search.Action("#20"); e.rows[1].ClickCallback()
    eq(v.sent[1].op,"preview"); eq(v.sent[1].destination,2)
    eq(v.sent[2].op,"focus"); eq(v.sent[2].id,20); eq(e.selected,20)
    eq(v.sent[3].op,"preview"); eq(v.sent[3].destination,20)
    e.areas.ClickCallback()
    for _,row in ipairs(e.rows) do if row.item and row.item.area==1 then row.ClickCallback(); break end end
    eq(v.sent[4].op,"focus"); eq(v.sent[4].id,1)
    eq(#v.requests,0); eq(data.rooms[1].id,1)
  end)
end)

test("Large Map header drag, maximize, restore, resize and reopen clean up old controls",function()
  fixture(function(h)
    local v=assert(Large.open(h,1))
    local e=v.embed
    local start=e.x
    e.header.ClickCallback({x=20,y=10}); e.header.MoveCallback({x=30,y=10}); e.header.ReleaseCallback()
    eq(e.x,start+10); eq(#v.sent,0)
    e.header.DoubleClickCallback(); eq(e.x,0); eq(e.w,h.w); eq(v.sent[1].op,"size")
    e.header.DoubleClickCallback(); eq(e.x,start+10)
    h.w,h.h=0,0; h.event(); eq(v.ready,true)
    h.w,h.h=600,360; h.event()
    eq(e.image.width,v.frame.width); eq(e.image.height,v.frame.height)
    for _,obj in ipairs(e.widgets) do
      if not obj.hidden then assert(obj.x>=0 and obj.x+obj.width<=h.w and obj.y>=0 and obj.y+obj.height<=h.h,obj.name) end
    end
    local oldEvent=h.event
    local nextView=assert(Large.open(h,1))
    eq(e.closed,true); eq(e.search.deleted,true)
    oldEvent(); e.close.ClickCallback(); e.zoomIn.ClickCallback(); e.search.Action("bank")
    eq(h.large_map_view_id,nextView); eq(#nextView.sent,0)
    nextView.embed.close.ClickCallback()
    eq(h.large_map_view_id,nil); eq(h.event,nil); eq(nextView.ready,false)
    h.fail=true
    local result,err=Large.open(h,1)
    eq(result,nil); eq(err,"No drawing"); eq(h.failed.image.deleted,true)
    eq(h.event,nil); eq(h.large_map_view_id,nil)
  end)
end)

test("Large Map keeps route warnings visible and disables actions after selection changes",function()
  fixture(function(h)
    h.w,h.h=560,380
    local v=assert(Large.open(h,1))
    local e=v.embed
    v.preview={returnable=false}
    e:notice({op="preview",route={1,2},destination=2,warning=true,
      status="12 steps · 2 special · No mapped return! · <door>"})
    contains(e.status,"No mapped return!")
    assert(e.status.ToolTip:find("&lt;door&gt;",1,true))
    eq(e.caption.hidden,false)
    e.search.Action("#1"); e.rows[1].ClickCallback()
    eq(e.caption.hidden,true); eq(v.preview,nil)
    e.caption.ClickCallback(); eq(#v.requests,0)
    e.search.Action("Beacon"); eq(#e.items,0)
    local new={id=99,name="Beacon",symbol="T",x=1,y=1,z=0,area=1}
    v.known[99]=new
    table.insert(v.snapshot.rooms,new)
    e:display()
    eq(e.items[1].id,99)
    e.search.Action("trainer"); eq(e.items[1].id,99)
  end)
end)

-- Only these tests install the floating-window APIs. The other fixtures keep
-- exercising the main-window overlay, even when run after a failed assertion.
local function floating(fn)
  fixture(function(h,data)
    local saved,windows,timers,watches={},{},{},{}
    local serial=0
    local ui={resizes=0,moves=0,timers=timers}
    local function mock(name,value)
      saved[#saved+1]={name,_G[name]}
      _G[name]=value
    end
    mock("openUserWindow",function(name)
      windows[name]={w=840,h=540,visible=true}
      return true
    end)
    local user=widgetClass()
    function user:new(spec)
      openUserWindow(spec.name)
      local win=windows[spec.name]
      win.w,win.h=tonumber(spec.width) or win.w,tonumber(spec.height) or win.h
      ui.last=setmetatable(spec,self)
      return ui.last
    end
    function user:hide() windows[self.name].visible=false; self.hidden=true end
    function user:delete() windows[self.name].visible=false; self.deleted=true end
    Geyser.UserWindow=user
    mock("getUserWindowSize",function(name)
      local win=assert(windows[name],name)
      return win.w,win.h
    end)
    mock("windowVisible",function(name) return windows[name] and windows[name].visible or false end)
    mock("resizeWindow",function(name,w,height)
      local win=assert(windows[name],name)
      assert(w>0 and height>0)
      win.w,win.h=w,height
      ui.resizes=ui.resizes+1
      return true
    end)
    mock("moveWindow",function(name,x,y)
      assert(windows[name],name)
      assert(type(x)=="number" and type(y)=="number")
      ui.x,ui.y=x,y
      ui.moves=ui.moves+1
      return true
    end)
    mock("tempTimer",function(delay,callback,repeating)
      assert(delay>=0 and type(callback)=="function")
      serial=serial+1
      local slots=repeating and watches or timers
      slots[serial]=callback
      return serial
    end)
    mock("killTimer",function(id)
      local pending=timers[id] or watches[id]
      timers[id],watches[id]=nil,nil
      return pending~=nil
    end)
    local event="sysUserWindowResizeEvent"
    function h.adapter:addEvent(name,callback)
      eq(name,event); eq(h.event,nil)
      serial=serial+1
      h.event,ui.eventID=callback,serial
      return serial
    end
    function h.adapter:killEvent(id)
      eq(id,ui.eventID)
      h.event,ui.eventID=nil,nil
    end
    function ui:resize(name,w,height)
      local win=assert(windows[name])
      win.w,win.h=w,height
      h.event(event,w,height,name)
    end
    function ui:watch()
      local id,callback=next(watches)
      assert(id,"expected a visibility timer")
      eq(next(watches,id),nil)
      return callback
    end
    function ui:pending()
      local id,callback=next(timers)
      assert(id,"expected a deferred resize")
      eq(next(timers,id),nil)
      return callback,id
    end
    function ui:flush()
      local callback,id=self:pending()
      timers[id]=nil
      callback()
      eq(next(timers),nil)
    end
    function ui:open(preview)
      local v=assert(Large.open(h,1,preview))
      eq(assert(v.embed.popout,"expected a native Large Map"),self.last)
      if next(timers) then self:flush() end -- initial layout
      return v
    end
    function ui:closed(pop)
      eq(pop.deleted,true); eq(h.large_map_view_id,nil); eq(h.event,nil)
      eq(next(timers),nil); eq(next(watches),nil)
    end
    local ok,err=pcall(fn,h,ui,data)
    for _,entry in ipairs(saved) do _G[entry[1]]=entry[2] end
    assert(ok,err)
  end)
end

local function pointer(x,y)
  return {globalX=x,globalY=y,button="LeftButton",x=2,y=2}
end

test("Floating Large Map parents every control and coalesces only its own resize events",function()
  floating(function(h,ui)
    local v=ui:open()
    local e=v.embed
    local pop=e.popout
    assert(type(pop.name)=="string" and pop.name~="")
    eq(pop.autoDock,false); eq(pop.docked,false); eq(pop.restoreLayout,false)
    eq(e.search.parent,pop); eq(e.image.parent,pop)
    for _,obj in ipairs(e.widgets) do eq(obj.parent,pop) end
    local rows,sent=#e.rows,#v.sent
    h.event("sysUserWindowResizeEvent",720,410,"another window")
    eq(next(ui.timers),nil); eq(#v.sent,sent)
    ui:resize(pop.name,900,620)
    ui:resize(pop.name,1080,810)
    ui:resize(pop.name,1180,940)
    eq(#v.sent,sent)
    ui:flush()
    eq(#v.sent,sent+1); eq(v.sent[#v.sent].op,"size")
    eq(e.panel.width+2*e.panel.x,1180); eq(e.panel.height+2*e.panel.y,940)
    eq(e.image.width,v.frame.width); eq(e.image.height,v.frame.height)
    assert(#e.rows>rows,"growing the popout should allocate more search rows")
    for _,row in ipairs(e.rows) do eq(row.parent,pop) end
    e.search.Action("gate"); eq(e.rows[1].item.id,20)
    eq(#v.requests,0)
    e.close.ClickCallback(); ui:closed(pop)
  end)
end)

test("Floating Large Map buttons, corner and header use native window geometry",function()
  floating(function(h,ui)
    local v=ui:open()
    local e=v.embed
    local name=e.popout.name
    local w,height=getUserWindowSize(name)
    local calls=ui.resizes
    e.smaller.ClickCallback()
    local sw,sh=getUserWindowSize(name)
    assert(ui.resizes>calls and sw<w and sh<height,"smaller did not shrink the native window")
    ui:resize(name,sw,sh); ui:flush()
    calls=ui.resizes
    e.larger.ClickCallback()
    w,height=getUserWindowSize(name)
    assert(ui.resizes>calls and w>sw and height>sh,"larger did not grow the native window")
    ui:resize(name,w,height); ui:flush()

    -- Keep local coordinates fixed while the global pointer moves.
    e.corner.ClickCallback(pointer(700,500))
    e.corner.MoveCallback(pointer(730,520))
    local mw,mh=getUserWindowSize(name)
    eq(mw,w+30); eq(mh,height+20)
    e.corner.ReleaseCallback(pointer(743,531))
    local rw,rh=getUserWindowSize(name)
    eq(rw,w+43); eq(rh,height+31)
    calls=ui.resizes
    e.corner.MoveCallback(pointer(790,550)); eq(ui.resizes,calls)
    ui:flush()
    local moves=ui.moves
    e.header.ClickCallback(pointer(120,90))
    e.header.MoveCallback(pointer(146,109))
    assert(ui.moves>moves,"header drag did not move the native window")
    local x,y=ui.x,ui.y
    e.header.MoveCallback(pointer(158,102))
    eq(ui.x,x+12); eq(ui.y,y-7)
    e.header.ReleaseCallback(pointer(158,102))
    moves=ui.moves
    e.header.MoveCallback(pointer(200,140)); eq(ui.moves,moves)
    eq(ui.resizes,calls); eq(#v.requests,0); eq(next(ui.timers),nil)
    e.close.ClickCallback()
  end)
end)

test("Floating Large Map discards stale events, timers and controls after replacement",function()
  floating(function(h,ui)
    local v=ui:open()
    local e=v.embed
    local pop,event,watch=e.popout,h.event,ui:watch()
    ui:resize(pop.name,1010,760)
    local pending,id=ui:pending()
    local replacement=ui:open()
    local nextMap=replacement.embed
    local nextPop=nextMap.popout
    assert(nextPop~=pop and h.event and h.event~=event)
    eq(pop.deleted,true); eq(e.closed,true); eq(e.search.deleted,true)
    eq(ui.timers[id],nil); assert(ui:watch()~=watch)
    local resize,move,sent,registered=ui.resizes,ui.moves,#replacement.sent,h.event
    event("sysUserWindowResizeEvent",1110,810,pop.name)
    pending()
    e.smaller.ClickCallback(); e.larger.ClickCallback()
    for _,control in ipairs({e.corner,e.header}) do
      control.ClickCallback(pointer(120,90)); control.MoveCallback(pointer(140,100))
      control.ReleaseCallback(pointer(140,100))
    end
    e.close.ClickCallback(); e:hide()
    eq(h.large_map_view_id,replacement); eq(h.event,registered)
    eq(next(ui.timers),nil); eq(ui.resizes,resize); eq(ui.moves,move)
    eq(#replacement.sent,sent); eq(#replacement.requests,0); assert(not nextPop.deleted)

    ui:resize(nextPop.name,950,640); ui:pending()
    nextPop:hide()
    watch() -- A stale visibility check must not close the replacement by name.
    eq(h.large_map_view_id,replacement)
    nextMap.close.ClickCallback()
    ui:closed(nextPop); eq(replacement.ready,false)
  end)
end)

test("Floating Large Map releases a hidden native window, reopens and cleans up failed draws",function()
  floating(function(h,ui,data)
    local v=ui:open(data)
    local pop=v.embed.popout
    local watch=ui:watch()
    watch(); eq(h.large_map_view_id,v)
    ui:resize(pop.name,970,690); ui:pending()
    pop:hide() -- OS close hides the window without clicking the map's Close label.
    watch()
    ui:closed(pop); eq(v.ready,false)
    local reopened=ui:open()
    local native=reopened.embed.popout
    ui:resize(native.name,940,680); ui:pending()
    reopened.embed:hide()
    ui:closed(native)
    h.fail=true
    local failed,why=Large.open(h,1)
    eq(failed,nil); eq(why,"No drawing"); assert(ui.last~=native)
    ui:closed(ui.last)
  end)
end)

test("Floating Large Map keeps the other axis fixed when dragging each edge",function()
  floating(function(h,ui)
    local v=ui:open()
    local e=v.embed
    local name=e.popout.name
    local w,height=getUserWindowSize(name)
    for _,edge in ipairs({e.rightEdge,e.bottomEdge}) do
      edge.ClickCallback(pointer(740,532))
      edge.MoveCallback(pointer(620,450))
      edge.ReleaseCallback(pointer(600,430))
      ui:flush()
      if edge==e.rightEdge then w=w-140 else height=height-102 end
      local rw,rh=getUserWindowSize(name)
      eq(rw,w); eq(rh,height)
      eq(e.image.width,v.frame.width); eq(e.image.height,v.frame.height)
    end
    e.search.Action("gate")
    e.corner.ClickCallback(pointer(690,440))
    e.corner.ReleaseCallback(pointer(-730,-720))
    ui:flush()
    assert(e.compact and e.search.hidden and not e.larger.hidden and not e.close.hidden)
    assert(e.width>0 and e.height>0)
    e.larger.ClickCallback(); ui:flush()
    e.larger.ClickCallback(); ui:flush()
    assert(not e.compact and not e.search.hidden)
    eq(e.query,"gate"); eq(e.rows[1].item.id,20)
    eq(#v.requests,0)
    e.close.ClickCallback()
  end)
end)

test("Large Map rejects non-primary walks and confirmations without consuming the preview",function()
  fixture(function(h)
    local v=assert(Large.open(h,1))
    local e=v.embed
    for _,warning in ipairs({false,true}) do
      e:notice({op="preview",route={1,2},destination=2,warning=warning})
      local before=#v.requests
      for _,button in ipairs({"RightButton","MiddleButton"}) do
        local hit={x=e.width/2+20,y=e.height/2,button=button}
        e.image.DoubleClickCallback(hit)
        e.caption.ClickCallback(hit)
        eq(#v.requests,before)
      end
      e.caption.ClickCallback({button="LeftButton"})
      eq(v.requests[before+1],warning and "confirm 2\n" or "walk 2\n")
    end
  end)
end)

test("floating resize grip stays separate from the list and route buttons across compact transitions",function()
  floating(function(h,ui)
    local v=ui:open()
    local e=v.embed
    local function check()
      local control=e.compact and e.caption or e.topButton
      eq(control.hidden,false)
      assert(control.x+control.width<=e.corner.x,control.name)
      if e.compact then
        assert(e.status.x+e.status.width<=control.x)
      else
        assert(e.count.x+e.count.width<=control.x)
      end
    end
    for _,size in ipairs({{840,546},{538,283},{537,283},{538,282},{360,216},{1100,800}}) do
      ui:resize(e.popout.name,size[1],size[2]); ui:flush()
      e:notice({op="preview",route={1,2},destination=2,warning=true})
      check()
      e:notice({op="status",kind="walking"})
      ui:resize(e.popout.name,size[1],size[2]); ui:flush()
      check()
    end
    e.close.ClickCallback()
  end)
end)

test("floating enlarge uses current size, never shrinks either axis and restores in place",function()
  floating(function(h,ui)
    local e=ui:open().embed
    local name=e.popout.name
    for _,size in ipairs({{1200,850},{1200,500},{850,780},{840,546}}) do
      local w,height=size[1],size[2]
      ui:resize(name,w,height) -- double-click before the deferred layout runs
      e.header.DoubleClickCallback({button="LeftButton"})
      ui:flush()
      local newW,newH=getUserWindowSize(name)
      eq(newW,math.max(w,h.w)); eq(newH,math.max(height,h.h))
      if w<h.w or height<h.h then
        e.header.DoubleClickCallback({button="LeftButton"})
        ui:flush()
        local oldW,oldH=getUserWindowSize(name)
        eq(oldW,w); eq(oldH,height)
      else eq(e.restoreSize,nil) end
      eq(ui.moves,0)
    end
    e.close.ClickCallback()
  end)
end)

test("overlay keeps Close reachable after shrinking and preserves the search on restore",function()
  fixture(function(h)
    h.w,h.h=800,600
    local v=assert(Large.open(h,1))
    local e=v.embed
    e.search.Action("gate")
    for _,size in ipairs({{350,580},{600,220},{240,150}}) do
      h.w,h.h=size[1],size[2]; h.event()
      assert(e.compact and e.search.hidden and not e.close.hidden)
      assert(e.close.x>=0 and e.close.x+e.close.width<=h.w)
      assert(e.close.y>=0 and e.close.y+e.close.height<=h.h)
      eq(e.width,v.frame.width); eq(e.height,v.frame.height)
    end
    h.w,h.h=0,0; h.event(); eq(v.ready,true)
    h.w,h.h=800,600; h.event()
    assert(not e.compact and not e.search.hidden); eq(e.rows[1].item.id,20)
    h.w,h.h=350,580; h.event(); e.close.ClickCallback()
    eq(h.large_map_view_id,nil); eq(h.event,nil)
    local small=assert(Large.open(h,1))
    h.w,h.h=200,130; h.event()
    eq(small.ready,false); eq(h.event,nil); eq(h.large_map_view_id,nil)
  end)
end)

test("Label searches browse the requested floor without choosing a walk destination",function()
  fixture(function(h,data)
    data.labels={{text="Temple <East>",area=2,z=1,x=7,y=9,width=2,height=1},
      {text="Temple <East>",area=1,z=0,x=3,y=8,width=1,height=1}}
    local v=assert(Large.open(h,1))
    local e=v.embed
    e.search.Action("temple")
    eq(#e.items,2); contains(e.rows[1],"&lt;East&gt;")
    e.area=2; e:filter(); eq(#e.items,1)
    e.rows[1].ClickCallback()
    eq(v.sent[#v.sent].op,"landmark"); eq(v.sent[#v.sent].index,1)
    eq(#v.requests,0); eq(e.selected,nil)
    e.icon="$"; e:filter(); eq(#e.items,0)
    e.area=nil; e.icon=nil; e.search.Action("#20"); eq(#e.items,1); eq(e.items[1].id,20)
  end)
end)

test("Large Map overlay keeps a held drag across its title edge and drops a stale grip",function()
  fixture(function(h)
    local v=assert(Large.open(h,1))
    local e=v.embed
    local x,y=e.x,e.y
    e.header.ClickCallback(pointer(500,100))
    e.header.OnLeave()
    e.header.MoveCallback({globalX=544,globalY=132,x=46,y=34,buttons={"LeftButton"}})
    eq(e.x,x+44);eq(e.y,y+32)
    e.header.MoveCallback({globalX=510,globalY=108,x=-32,y=-22,buttons={}})
    eq(e.grip,nil);eq(e.x,x+44);eq(e.y,y+32);eq(#v.requests,0)
  end)
end)

test("floating header uses the actual frame origin on a second monitor and ignores other buttons",function()
  floating(function(h,ui)
    local v=ui:open()
    local e=v.embed
    local saved=getWindowGeometry
    _G.getWindowGeometry=function() return -1350,108,820,640 end
    e.header.ClickCallback(pointer(-1100,155))
    _G.getWindowGeometry=saved
    e.header.MoveCallback({globalX=-1060,globalY=145,x=100,y=28,buttons={"LeftButton"}})
    eq(ui.x,-1310);eq(ui.y,98)
    e.header.MoveCallback({globalX=-800,globalY=175,x=140,y=15,buttons={"RightButton"}})
    eq(ui.x,-1310);eq(ui.y,98)
    eq(#v.requests,0)
    e.close.ClickCallback()
  end)
end)

test("dragging the maximized overlay restores and moves it without interrupting the drag",function()
  fixture(function(h)
    local v=assert(Large.open(h,1))
    local e=v.embed
    e.header.DoubleClickCallback()
    e.header.ClickCallback(pointer(300,200))
    e.header.MoveCallback(pointer(301,201));eq(e.maximized,true)
    e.header.MoveCallback(pointer(327,214));eq(e.maximized,false)
    eq(e.x,27);eq(e.y,14);eq(v.frame.width,e.width)
    h.event()
    e.header.MoveCallback(pointer(347,228));eq(e.x,47);eq(e.y,28)
    e.header.ReleaseCallback()
    eq(e.grip,nil);eq(#v.requests,0)
  end)
end)

local function history(h,files)
  h.character_entry_started=true; h.character_entry_name="Dace"
  h.map_collections={active=function() return {id="local-1",created_at=1} end}
  h.adapter.mapCollectionMarker=function() return "local-1" end
  h.map_review=require("map_review").new(h,{
    readData=function(_,leaf) return files[leaf] or false end,
    writeData=function(_,leaf,expected,bytes)
      assert(expected==(files[leaf] or false));files[leaf]=bytes;return true
    end})
end

test("continuous results recycle rows and drag from the first room to the last, even after resize",function()
  fixture(function(h,data)
    for n=21,6161 do data.rooms[#data.rooms+1]={id=n,name="Alley",area=1,z=0} end
    local v=assert(Large.open(h,1));local e=v.embed
    assert(#e.rows<32 and #e.items==6144)
    local row=e.rows[1]
    row.WheelCallback({angleDeltaY=-20});eq(e.scroll.offset,0)
    row.WheelCallback({angleDeltaY=-20});eq(e.scroll.offset,1)
    eq(row.item,e.items[2])
    e.thumb.ClickCallback({globalY=30});e.thumb.MoveCallback({globalY=9999,buttons={"LeftButton"}})
    e.thumb.ReleaseCallback()
    eq(e.rows[e.capacity].item,e.items[6144])
    e.thumb.MoveCallback({globalY=30});eq(e.scroll.offset,e.scroll.limit)
    h.h=800;e:resize()
    eq(e.rows[e.capacity].item,e.items[6144])
    e.track.ClickCallback({y=0});eq(e.scroll.offset,0)
    row.WheelCallback({angleDeltaY=-120})
    e.search.Action("#20");eq(e.scroll.offset,0);eq(row.item.id,20);eq(e.thumb.hidden,true)
    eq(#v.requests,0)
  end)
end)

test("stars in results sort and filter without moving, and follow command favorites after reopening",function()
  maps(function(h,data)
    local files={}; history(h,files)
    local v=assert(Large.open(h,1));local e=v.embed
    e.areas.ClickCallback()
    assert(e:locate(2));eq(e.menu,nil);eq(e.selected,2)
    e.search.Action("Bridge");e.rows[1].star.ClickCallback()
    eq(e.rows[1].item.pin,true);eq(e.selected,2)
    e.clear.ClickCallback();eq(e.items[1].id,1)
    h.map_review:command("favorite 2")
    e.only.ClickCallback();eq(#e.items,2)
    e.search.Action("Gate");eq(#e.items,0)
    e.clear.ClickCallback()
    h:closeLargeMap();history(h,files)
    v=assert(Large.open(h,1));e=v.embed
    e.only.ClickCallback();eq(#e.items,2)
    e.rows[1].star.ClickCallback();eq(#e.items,1)
    local old=e.favorites.key
    h.character_entry_name="Muthulas";h.map_review:observe("character")
    assert(e.favorites.key~=old);eq(e.onlyPins,false);eq(next(e.favorites.pins),nil)
    h.character_entry_name="Dace";h.map_review:observe("character")
    eq(e.favorites.key,old);eq(e.items[1].pin,true)
    v=assert(Large.open(h,1,data));e=v.embed
    eq(e.only.hidden,true);eq(e.rows[1].star.hidden,true)
    e.rows[1].ClickCallback();e.rows[1].DoubleClickCallback();eq(v.preview,nil)
  end)
end)

test("results require a matching first click and ignore changed filters, labels, right clicks and movement",function()
  maps(function(h)
    local n=0; function h:walkTo(id) eq(id,20);n=n+1;return true end
    local v=assert(Large.open(h,1));local e=v.embed
    local r=e.rows[1]
    e.search.Action("#20");r.DoubleClickCallback();eq(n,0)
    r.ClickCallback();eq(n,0);eq(v.preview.destination,20)
    r.DoubleClickCallback({button="RightButton"});eq(n,0)
    r.ClickCallback();e.search.Action("#2");r.DoubleClickCallback();eq(n,0)
    e.search.Action("Market");r.ClickCallback();r.DoubleClickCallback();eq(n,0)
    e.search.Action("#20");r.ClickCallback();h.moving=true;r.DoubleClickCallback();eq(n,0)
    h.moving=false;r.ClickCallback();r.DoubleClickCallback();r.DoubleClickCallback();eq(n,1)
  end)
end)

test("Walk anyway can remember a validated return warning and forget it without reusing a changed path",function()
  maps(function(h)
    local files={};history(h,files)
    local n=0
    function h:walkTo(id) eq(id,2);n=n+1;return true end
    function h.map:route(from,to)
      if from==2 then return nil,"no route" end
      return {rooms={from,to},commands={h.cmd or "e"}}
    end
    local v=assert(Large.open(h,1));local e=v.embed
    e.search.Action("#2");local r=e.rows[1]
    r.ClickCallback()
    eq(n,0);eq(e.action,"confirm");assert(not e.remember.hidden)
    e.remember.ClickCallback();eq(n,0);assert(v.preview.remember)
    h.cmd="go gate";e.caption.ClickCallback();eq(n,0);eq(v.preview.remember,nil)
    e.remember.ClickCallback();e.caption.ClickCallback();eq(n,1)
    h:closeLargeMap();history(h,files)
    v=assert(Large.open(h,1));e=v.embed;e.search.Action("#2");r=e.rows[1]
    r.ClickCallback();eq(n,1);eq(e.action,"walk");contains(e.remember,"Forget")
    r.DoubleClickCallback();eq(n,2)
    r.ClickCallback();e.remember.ClickCallback();eq(e.action,"confirm");eq(n,2)
    r.ClickCallback();r.DoubleClickCallback();eq(n,3)
    r.ClickCallback();eq(e.action,"confirm");eq(n,3)
    v.known[2].detail="Fall risk"
    r.ClickCallback();eq(e.action,"confirm");eq(e.remember.hidden,true)
    r.DoubleClickCallback();eq(n,4)
  end)
end)
