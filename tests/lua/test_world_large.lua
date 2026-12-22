local Large=require("world_large")
local Window=require("world_window")

local function widgetClass()
  local class={}
  class.__index=class
  function class:new(spec) return setmetatable(spec,self) end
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
  local ok,err=pcall(fn,h,data)
  Window.open,_G.Geyser=open,geyser
  assert(ok,err)
end

local function contains(label,s)
  assert(label.html:find(s,1,true),label.html)
end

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

test("Large Map pages icon filters and changes area without walking",function()
  fixture(function(h)
    local v=assert(Large.open(h,1))
    local e=v.embed
    e.legend.ClickCallback()
    e.next.ClickCallback(); eq(e.pageNumber,2)
    e.prev.ClickCallback(); eq(e.pageNumber,1)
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
