local Window=require("world_window")
local Embed=require("world_embed")

local function label(name)
  local obj={name=name}
  function obj:show() self.visible=true end
  function obj:hide() self.visible=false end
  function obj:raise() end
  function obj:move(x,y) self.x,self.y=x,y end
  function obj:resize(w,h) self.width,self.height=w,h end
  function obj:echo(html) self.html=html end
  function obj:setToolTip(tip) self.tip=tip end
  for _,key in ipairs({"ClickCallback","DoubleClickCallback","ReleaseCallback","MoveCallback","WheelCallback","OnLeave"}) do
    obj["set"..key]=function(self,fn) self[key]=fn end
  end
  return obj
end

local function surface(hud,large)
  local e=setmetatable({hud=hud,large=large,image=label(large and "large" or "mini"),
    caption=label("caption"),width=240,height=180,top=5},Embed)
  e:bind()
  return e
end

local function fixture(fn)
  local mock={started=true,settings={world_map=true},activeID="first",walks={},images={},map={api={}}}
  mock.adapter={reportCommandError=function(_,err) mock.error=err end}
  mock.map_collections={active=function() return {id=mock.activeID} end}
  mock.map.isOwned=function(_,id) return id==1 or (id==2 and not mock.foreign) end
  function mock.map:route(from,to)
    if from==2 and mock.noReturn then return nil,"no route" end
    return {rooms={from,to},commands={mock.command or "e"}}
  end
  function mock:routeShape(_,_,raw) return raw end
  mock.map.listRooms=function() return {1,2} end
  mock.map.api={
    getExitWeights=function() return {east=3} end,
    getExitStubs=function() return {[0]=6,[1]=1} end,
    getRoomCoordinates=function(id) return id,9,0 end,getRoomArea=function() return 3 end,
    getRoomExits=function() return {} end,getSpecialExits=function() return {[2]={["go door"]=1}} end,
    getRoomUserData=function(_,key) return key=="dghud.room_name" and "Bank" or "Shop" end,
    getRoomChar=function() return "$" end,getAreaTable=function() return {Spur=3} end,
    getMapLabels=function() return {[12]="label"} end,getAreaUserData=function() return "left" end,
    getMapLabel=function() return {Text="Bank",X=1,Y=10,Z=0,Width=2,Height=1} end}
  mock.mapperEnabled=function() return not mock.disabled end
  mock.automapper={currentRoom=function() return 1 end}
  mock.walker={active=function() return mock.moving end,stop=function() mock.moving=false end}
  function mock:walkTo(id,plan) self.walks[#self.walks+1]=id;self.plan=plan;self.moving=true;return true end

  -- Exercise real canvas rendering and frame installation with in-memory files.
  local home,image,open,remove,fs=getMudletHomeDir,setBackgroundImage,io.open,os.remove,lfs
  local files={}
  _G.getMudletHomeDir=function() return "/test" end
  _G.lfs=nil
  io.open=function(path,mode)
    assert(path:match("^/test/DGHUDData/%.world%-%w+%-%d+%.svg$"))
    eq(mode,"wb")
    if mock.failWrite then return nil end
    return {write=function(_,svg) files[path]=svg; return true end,close=function() return true end}
  end
  _G.setBackgroundImage=function(name,path)
    local svg=assert(files[path])
    assert(svg:match("^<svg .*</svg>$"))
    mock.images[#mock.images+1]={name=name,svg=svg}
    return not mock.failPaint
  end
  os.remove=function(path) assert(files[path]);files[path]=nil;return true end
  local ok,err=pcall(function()
    local v=assert(Window.open(mock,1,surface(mock,true)))
    fn(mock,v,v.embed)
    eq(next(files),nil)
  end)
  _G.getMudletHomeDir,_G.setBackgroundImage,io.open,os.remove,_G.lfs=home,image,open,remove,fs
  assert(ok,err)
end

test("portable map paints geometry and follows location without sending exit commands",function()
  fixture(function(h,v,e)
    local data=v.snapshot
    eq(data.rooms[1].special[1],2)
    eq(data.rooms[1].stubs[1],1);eq(data.rooms[1].stubs[2],6)
    eq(data.labels[1].align,"left");eq(data.areas["3"],"Spur");eq(data.rooms[1].name,"Bank")
    eq(h.large_map_view_id,v);eq(e.image.visible,true);eq(e.image.width,v.frame.width)
    eq(h.images[1].name,"large");assert(h.images[1].svg:find(">Bank</text>",1,true))
    local old=v.known[1]
    assert(v:move(2))
    eq(data.current,2);eq(v.frame.x,2);eq(#data.rooms,2);assert(data.rooms[1]~=old)
    eq(data.rooms[1],v.known[1]);eq(#h.images,2);eq(#h.walks,0)
  end)
end)

test("only a known owned destination in the active view can request a walk",function()
  fixture(function(h,v)
    for _,bad in ipairs({"walk 0\n","walk 1\n","walk 3\n","walk 2;west\n","look\n","walk 2\nwalk 1\n","../../map"}) do
      v:receive(bad)
    end
    h.foreign=true;v:receive("walk 2\n");h.foreign=false
    h.activeID="other";v:receive("walk 2\n");h.activeID="first"
    h.disabled=true;v:receive("walk 2\n");h.disabled=false
    h.started=false;v:receive("walk 2\n");h.started=true
    eq(#h.walks,0)
    v:receive("walk 2\n");v:receive("walk 2\n")
    eq(#h.walks,1);eq(h.walks[1],2)
    v:receive("stop\n");eq(h.moving,false)
    v:close();v:receive("walk 2\n")
    eq(#h.walks,1);eq(h.large_map_view_id,nil);eq(v:isRunning(),false)
  end)
end)

test("replaced views cannot paint, select, stop a walk or close another map",function()
  fixture(function(h,old,e)
    local mini=assert(Window.open(h,1,surface(h,false)))
    local v=assert(Window.open(h,1,surface(h,true)))
    local n=#h.images
    eq(old:isRunning(),false);eq(mini:isRunning(),true)
    old:receive("walk 2\n");old:move(2);old:send({op="out"})
    old:notice({op="status",kind="walking"});eq(e.action,nil)
    h.moving=true;old:receive("stop\n");eq(h.moving,true)
    old:close();eq(h.large_map_view_id,v);eq(#h.images,n);eq(#h.walks,0)
    v:close();eq(h.world_mini,mini);eq(mini.embed.image.visible,true)
  end)
end)

test("failed first paint and failed redraw close the affected view without walking",function()
  fixture(function(h,v,e)
    h.failPaint=true
    local old=v.frame
    local result,why=v:send({op="in"})
    eq(result,nil);eq(why,h.last_mapper_error);eq(v.frame,old);eq(e.image.visible,false)
    v:receive("walk 2\n");eq(h.large_map_view_id,nil)
    h.failPaint=false;h.failWrite=true
    local mini=surface(h,false)
    local view,err=Window.open(h,1,mini)
    eq(view,nil);assert(err);eq(h.world_mini,nil);eq(mini.visible,false);eq(#h.walks,0)
  end)
end)

test("room clicks preview routes and one-way walks require a fresh confirmation",function()
  fixture(function(h,v,e)
    h.noReturn=true
    local hit={x=140,y=90,button="LeftButton"}
    e.image.ClickCallback(hit);e.image.ReleaseCallback(hit)
    eq(#h.walks,0);eq(v.preview.steps,1);eq(e.warning,true);eq(e.selected,2)
    eq(v.highlights.selected,2);eq(v.highlights.route[2],2);eq(v.preview.inferred,1)
    e.image.DoubleClickCallback(hit);eq(#h.walks,0)
    h.command="go gate"
    e.caption.ClickCallback()
    eq(#h.walks,0);eq(v.preview.special,1);assert(e.note:find("Route changed",1,true))
    e.caption.ClickCallback()
    eq(#h.walks,1);eq(h.plan.commands[1],"go gate")
  end)
end)

test("confirmation cannot approve a route without preview or from a stale location",function()
  fixture(function(h,v)
    v:receive("confirm 2\n");eq(#h.walks,0)
    h.activeID="other";v:receive("confirm 2\n");h.activeID="first"
    v:move(2);eq(v.preview,nil);eq(v.highlights.route,nil)
    v:receive("walk 2\n");eq(#h.walks,0)
  end)
end)

test("a stopped walk can preview a validated alternate without retrying the blocked gate",function()
  fixture(function(h,v,e)
    h.map.api.getRoomExits=function() return {n=2} end
    h.map.validateRouteStep=function() return true end
    h.walker.last_interruption={from=1,command="go gate",destination=2}
    v:notice({op="status",kind="stopped",blocked=2})
    eq(e.action,"detour");e.caption.ClickCallback()
    eq(#h.walks,0);eq(v.preview.commands[1],"n")
    h.map.api.hasExitLock=function() return true end
    v:receive("walk 2\n")
    eq(v.preview,nil);eq(#h.walks,0)
    h.map.api.hasExitLock=nil;h.map.api.roomLocked=function() return true end
    v:receive("detour 2\n")
    eq(v.preview,nil);eq(#h.walks,0)
  end)
end)

test("read-only canvas can inspect rooms without live movement, progress or stop",function()
  fixture(function(h,v)
    v:close()
    local data={rooms=v.snapshot.rooms,areas=v.snapshot.areas,labels=v.snapshot.labels}
    local preview=assert(Window.open(h,nil,surface(h,true),data))
    h.moving=true
    preview:receive("preview 2\n");eq(preview.highlights.selected,2)
    for _,action in ipairs({"walk 2","confirm 2","stop","detour 2","preview 99"}) do preview:receive(action.."\n") end
    preview:progress({index=1,route={commands={"n"}},origin=1,expected=2},"n")
    preview:move(2)
    eq(preview.highlights.selected,2);eq(preview.embed.action,nil);eq(data.current,nil)
    eq(#h.walks,0);eq(h.moving,true)
  end)
end)

test("mixed maps default to the complete native view without disabling an explicit embedded choice",function()
  fixture(function(h,large)
    h.map.listRooms=function() return {1},nil,true end
    eq(Window.open(h,1,surface(h,false)),nil)
    eq(h.native_map,true); eq(h.world_mini,nil); eq(h.large_map_view_id,large)
    h.native_map=false
    local mini=assert(Window.open(h,1,surface(h,false)))
    assert(mini.known[1]); eq(mini.known[2],nil)
    mini:close()
  end)
end)

test("scheduled mini draws, selects, resizes, and exposes the native map when disabled",function()
  fixture(function(h,large)
    local nextTimer=0
    function h.adapter:schedule(_,fn) nextTimer=nextTimer+1;h.pending=fn;return nextTimer end
    function h.adapter:cancelTimer(id) h.cancelled=id end
    local image,caption=label("mini"),label("caption")
    h.view={world_size={width=200,height=140,top=12},chartLayers=function() return image,caption end}
    Embed.schedule(h);local stale=h.pending
    Embed.schedule(h,true);eq(h.cancelled,1)
    stale();eq(h.world_mini,nil);eq(h.world_timer,2)
    h.pending()
    local mini=assert(h.world_mini)
    eq(mini.frame.scale,14);eq(image.y,12);eq(caption.y,152)
    local hit={x=114,y=70}
    image.ClickCallback(hit);image.ReleaseCallback(hit)
    eq(mini.preview.destination,2);eq(large.preview,nil)
    h.view.world_size.width=250
    Embed.schedule(h);h.pending()
    eq(h.world_mini,mini);eq(mini.frame.width,250);eq(image.width,250)
    h.native_map=true;Embed.schedule(h)
    eq(h.world_mini,nil);eq(image.visible,false);eq(h.large_map_view_id,large)
  end)
end)
