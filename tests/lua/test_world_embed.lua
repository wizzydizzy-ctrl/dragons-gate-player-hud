local Embed=require("world_embed")

local function fixture()
  local label=setmetatable({name="mini"},{__index=function(_,k) return function(self,fn) self[k.."Value"]=fn end end})
  local hud={started=true,walker={active=function() return false end}}
  local e=setmetatable({image=label,caption=setmetatable({},getmetatable(label)),width=210,height=180,hud=hud},Embed)
  local v={embed=e,ready=true,known={[1]={id=1,area=1,z=0,x=1,y=1},[2]={id=2,area=1,z=0,x=3,y=2,stubs={1},name="<bank>"},[3]={id=3,area=1,z=1,x=3,y=2}},
    frame={area=1,z=0,x=1,y=1,width=210,height=180,scale=20},current=1}
  function v:receive(s) self.request=s end
  function v:send(s) self.sent=s end
  hud.world_mini=v
  e:bind()
  return e,v,label
end

test("mini uses the drawn frame including axis, floor and box edges",function()
  local e,v=fixture()
  eq(e:hit({x=145,y=70}),2)
  eq(e:hit({x=156,y=70}),nil)
  v.frame.z=1;eq(e:hit({x=145,y=70}),3)
  v.frame.area=2;eq(e:hit({x=145,y=70}),nil)
  v.frame.area=1;v.frame.width=212;eq(e:hit({x=145,y=70}),nil)
end)

test("mini pan, inspect, preview, walk and confirmation have distinct callbacks",function()
  local e,v,l=fixture()
  local hit={x=145,y=70,button="LeftButton"}
  l.setMoveCallbackValue(hit);eq(e.hover,2)
  assert(l.setToolTipValue:find("&lt;bank&gt;",1,true))
  assert(l.setToolTipValue:find("Unexplored: N",1,true))
  l.setClickCallbackValue(hit);l.setMoveCallbackValue({x=155,y=75});l.setReleaseCallbackValue(hit)
  eq(v.sent.op,"pan");eq(v.request,nil)
  l.setClickCallbackValue(hit);l.setReleaseCallbackValue(hit)
  eq(v.request,"preview 2\n")
  v.preview={returnable=false,steps=2}
  e:notice({op="preview",route={1,2},destination=2,warning=true})
  l.setDoubleClickCallbackValue(hit);eq(v.request,"confirm 2\n")
  e.caption.setClickCallbackValue();eq(v.request,"confirm 2\n")
  l.setWheelCallbackValue({angleDeltaX=-120,angleDeltaY=3});eq(v.sent.op,"pan");eq(v.sent.dx,-40)
  l.setWheelCallbackValue({angleDeltaY=-120});eq(v.sent.op,"out")
  e.hud.world_mini=nil;eq(e:hit(hit),nil)
end)

test("mini drops old walk confirmations across floors and areas but retains Stop",function()
  local e,v=fixture()
  v.preview={returnable=false,steps=2}
  e:notice({op="preview",route={1,2},destination=2,warning=true})
  e:setFrame(v,{area=1,z=0})
  eq(e.action,"confirm")
  e:setFrame(v,{area=2,z=0})
  eq(e.action,nil);eq(e.selected,nil);eq(v.preview,nil)
  e.hud.walker.active=function() return true end
  e:setFrame(v,{area=2,z=1})
  e.caption.setClickCallbackValue();eq(v.request,"stop\n")
end)

test("embedded browsing keeps inspected room details and the Large Map shortcut",function()
  local e,v,image=fixture()
  function e.hud:mapToolbarAction(action) self.toolbar=action end
  v.follow=false
  e:display()
  assert(e.caption.echoValue:find("Browsing",1,true))
  assert(e.caption.echoValue:find("◎ to recenter",1,true))
  e.caption.setClickCallbackValue()
  eq(e.hud.toolbar,"large"); eq(v.request,nil); eq(v.sent,nil)
  image.setMoveCallbackValue({x=145,y=70})
  assert(e.caption.echoValue:find("&lt;bank&gt;",1,true))
  assert(image.setToolTipValue:find("Unexplored: N",1,true))
  assert(image.setToolTipValue:find("Browsing",1,true))
  assert(image.setToolTipValue:find("◎ above to recenter",1,true))
  image.setOnLeaveValue()
  assert(e.caption.echoValue:find("Browsing",1,true))
  v.current=nil; e:display()
  assert(not e.caption.echoValue:find("Browsing"))
  assert(not image.setToolTipValue:find("follow"))
end)

test("embedded browsing never replaces route warnings, progress or retry actions",function()
  local e,v=fixture()
  v.follow=false
  v.preview={returnable=false,steps=2}
  e:notice({op="preview",route={1,2},destination=2,warning=true,status="No mapped return!"})
  assert(e.caption.echoValue:find("Walk anyway?",1,true))
  assert(e.caption.setToolTipValue:find("No mapped return!",1,true))
  assert(e.caption.setToolTipValue:find("recenter",1,true))
  e.hud.walker.active=function() return true end
  e:notice({kind="step",short="2/3 · n",status="Step 2/3"})
  e:setFrame(v,{area=2,z=1}); e:display()
  assert(e.caption.echoValue:find("2/3 · n · Stop",1,true))
  eq(v.preview,nil)
  e.hud.walker.active=function() return false end
  e.hud.walker.last_interruption={destination=2,from=1,command="n",reason="Locked"}
  e:notice({kind="stopped",blocked=2,status="Locked"})
  assert(e.caption.echoValue:find("Retry route",1,true))
  assert(e.caption.echoValue:find("Find detour",1,true))
  assert(e.caption.setToolTipValue:find("Locked",1,true))
  assert(e.caption.setToolTipValue:find("recenter",1,true))
  eq(v.request,nil); eq(v.sent,nil)
end)

test("mini ignores missing, out-of-bounds and stale frame coordinates",function()
  local e,v=fixture()
  eq(e:hit({}),nil);eq(e:hit({x="145",y=70}),nil)
  v.frame.x=-5
  eq(e:hit({x=265,y=70}),nil)
  v.frame.x=1;v.frame.height=181
  eq(e:hit({x=145,y=70}),nil)
end)

test("clicking the current room stops only the active walk, never on drag or stale arrival",function()
  local e,v,image=fixture()
  local walking=true
  function e.hud.walker:active() return walking end
  local here={x=105,y=90,button="LeftButton"}
  local other={x=145,y=70,button="LeftButton"}
  image.setClickCallbackValue(other); image.setReleaseCallbackValue(here)
  image.setClickCallbackValue(here); image.setReleaseCallbackValue(other)
  image.setClickCallbackValue(here); image.setMoveCallbackValue({x=111,y=90})
  image.setReleaseCallbackValue(here)
  image.setClickCallbackValue(here); v.current=2; image.setReleaseCallbackValue(here)
  v.current=1; image.setClickCallbackValue(here); walking=false; image.setReleaseCallbackValue(other)
  eq(v.request,nil)
  walking=true
  image.setClickCallbackValue(here); image.setReleaseCallbackValue(here)
  eq(v.request,"stop\n")
end)

test("mini Retry route uses a fresh confirmed room, checks map identity and requires a new Walk",function()
  local e,v=fixture()
  local h=e.hud
  local room,collection,command=1,"a","go 2nd lake"
  local goal={from=1,destination=2,command="go 2 door",reason="It's locked!"}
  h.walker.last_interruption=goal
  h.mapperEnabled=function() return true end
  h.map_collections={active=function() return {id=collection} end}
  h.automapper={currentRoom=function() return room end,expirePending=function(self) return self.pending end}
  h.map={isOwned=function() return true end}
  function h.map:route(from,to)
    if from==2 then return {rooms={from,to},commands={"w"}} end
    h.origin=from
    return {rooms={from,to},commands={command}}
  end
  function h:routeShape(_,_,plan) return plan end
  function h:walkTo(id,plan) self.walked=id; self.plan=plan; return true end
  v.collection,v.hud="a",h
  v.receive=nil
  setmetatable(v,require("world_window"))
  function v:notice(data) e:notice(data) end
  e:notice({kind="stopped",blocked=2,status=goal.reason})
  assert(e.caption.echoValue:find("Retry route",1,true))
  assert(e.caption.echoValue:find("Find detour",1,true))
  local left={x=34,button="LeftButton"}
  local click=e.caption.setClickCallbackValue
  click({x=34,button="RightButton"})
  h.automapper.pending={}; click(left); h.automapper.pending=nil
  goal.awaiting_room=true; click(left); goal.awaiting_room=nil
  goal.requirement="stand"; click(left); goal.requirement=nil
  collection="b"; click(left); collection="a"
  eq(h.origin,nil); eq(h.walked,nil)
  room=3; v.current=3
  e:reset(); e:display(); click(left)
  eq(h.origin,3); eq(h.walked,nil); eq(e.action,"walk")
  eq(v.preview.commands[1],"go 2nd lake")
  command="go 3 door"
  click(left); eq(h.walked,nil); eq(v.preview.commands[1],command)
  click(left); eq(h.walked,2); eq(h.plan.rooms[1],3); eq(h.plan.commands[1],command)
end)

test("mini offers detour on the right and a stale retry click never walks",function()
  local e,v=fixture()
  local block={destination=2,command="go 2 door",from=1,reason="It's closed!"}
  e.hud.walker.last_interruption=block
  e:notice({kind="stopped",blocked=2})
  e.caption.setClickCallbackValue({x=185})
  eq(v.request,"detour 2\n"); v.request=nil
  e.hud.walker.last_interruption=nil
  e.caption.setClickCallbackValue({x=23}); eq(v.request,nil)
end)

test("shared gestures only affect the view currently owning their labels",function()
  local e,v,l=fixture()
  local hit={x=145,y=70,button="LeftButton"}
  e.large=true
  eq(e:hit(hit),nil)
  e.hud.large_map_view_id=v
  eq(e:hit(hit),2)
  l.setClickCallbackValue(hit)
  e.hud.large_map_view_id={ready=true,embed={}}
  l.setReleaseCallbackValue(hit);l.setDoubleClickCallbackValue(hit)
  l.setWheelCallbackValue({angleDeltaY=120});e.caption.setClickCallbackValue()
  eq(v.request,nil);eq(v.sent,nil)
end)

test("mini only accepts primary-button room and route actions",function()
  local e,v,image=fixture()
  local left={x=145,y=70,button="LeftButton"}
  e.selected=2
  v.preview={returnable=false,steps=2}
  e:notice({op="preview",route={1,2},destination=2,warning=true})
  for _,button in ipairs({"RightButton","MiddleButton"}) do
    local other={x=145,y=70,button=button}
    image.setClickCallbackValue(left)
    image.setReleaseCallbackValue(other)
    image.setDoubleClickCallbackValue(other)
    e.caption.setClickCallbackValue(other)
    eq(v.request,nil); eq(e.action,"confirm")
  end
  e.caption.setClickCallbackValue(left); eq(v.request,"confirm 2\n")
  image.setDoubleClickCallbackValue(left); eq(v.request,"confirm 2\n")
end)

test("wheel hover follows the new hitbox in both maps and other camera changes clear it",function()
  local Canvas,Window=require("world_canvas"),require("world_window")
  -- Keep canvas output in memory while exercising its real frame updates.
  local home,image,open,remove,fs=getMudletHomeDir,setBackgroundImage,io.open,os.remove,lfs
  _G.getMudletHomeDir=function() return "/test" end
  _G.setBackgroundImage=function() return true end
  _G.lfs=nil
  io.open=function(_,mode)
    eq(mode,"wb")
    return {write=function() return true end,close=function() return true end}
  end
  os.remove=function() return true end
  local ok,err=pcall(function()
    for _,large in ipairs({false,true}) do
      local e,_,l=fixture()
      e.large,e.visible=large,true
      local a={id=1,area=1,z=0,x=0,y=0,name="Origin"}
      local b={id=2,area=1,z=0,x=1,y=0,name="East"}
      local data={current=1,rooms={a,b},areas={["1"]="Town"}}
      local v=assert(Canvas.open(Window,e.hud,1,e,data,{a,b},false))
      local scale=large and 20 or 14
      eq(v.frame.scale,scale)
      local pointer={x=e.width/2+scale,y=e.height/2,angleDeltaY=120}
      l.setMoveCallbackValue(pointer); eq(e.hover,2)
      for i=1,4 do
        l.setWheelCallbackValue(pointer)
        eq(e.hover,e:hit(pointer))
      end
      eq(v.frame.scale,scale*1.25^4)
      eq(e.hover,1); assert(l.setToolTipValue:find("Origin",1,true))
      assert(v:send({op="out"})); eq(e.hover,nil)
      pointer.x=e.width/2
      l.setMoveCallbackValue(pointer); eq(e.hover,1)
      assert(v:send({op="pan",dx=40,dy=0})); eq(e.hover,nil)
      pointer.x=pointer.x+40
      l.setMoveCallbackValue(pointer); eq(e.hover,1)
      e.width=e.width+20
      assert(v:send({op="size",width=e.width,height=e.height})); eq(e.hover,nil)
      v:close()
    end
  end)
  _G.getMudletHomeDir,_G.setBackgroundImage,io.open,os.remove,_G.lfs=home,image,open,remove,fs
  assert(ok,err)
end)

test("a pan followed immediately by a double click cannot activate a previous room",function()
  local e,v,img=fixture()
  local hit={x=145,y=70,button="LeftButton"}
  e.selected=2
  img.setClickCallbackValue(hit)
  img.setMoveCallbackValue({x=149,y=70,buttons={"LeftButton"}})
  img.setReleaseCallbackValue(hit)
  img.setDoubleClickCallbackValue(hit);eq(v.request,nil)
  img.setClickCallbackValue(hit);img.setReleaseCallbackValue(hit)
  v.pendingFrame={}
  img.setDoubleClickCallbackValue(hit);eq(v.request,"preview 2\n")
  v.pendingFrame=nil
  img.setDoubleClickCallbackValue(hit);eq(v.request,"walk 2\n")
end)

test("right-click toggles the hit room without walking and ignores unavailable surfaces",function()
  local e,v,image=fixture()
  local count=0
  e.hud.map_review={observe=function(_,event,action,id)
    eq(event,"travelEdit");eq(action,"danger");eq(id,2);count=count+1
    return "Flag changed."
  end}
  local hit={x=145,y=70,button="RightButton"}
  local function press()
    image.setClickCallbackValue(hit)
    image.setReleaseCallbackValue(hit)
    image.setDoubleClickCallbackValue(hit)
    eq(v.request,nil);eq(e.drag,nil)
  end
  press();eq(count,1)
  v.pendingFrame={};press();v.pendingFrame=nil
  v.readOnly=true;press();v.readOnly=nil
  hit.x=1;press();hit.x=145
  e.hud.walker.active=function() return true end;press();eq(count,1)
  e.hud.walker.active=function() return false end
  e.large=true;e.hud.large_map_view_id=v
  press();eq(count,2)
end)
