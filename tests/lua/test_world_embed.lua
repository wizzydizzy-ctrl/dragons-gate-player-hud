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
  l.setDoubleClickCallbackValue(hit);eq(v.request,"walk 2\n")
  e.caption.setClickCallbackValue();eq(v.request,"confirm 2\n")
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

test("mini ignores missing, out-of-bounds and stale frame coordinates",function()
  local e,v=fixture()
  eq(e:hit({}),nil);eq(e:hit({x="145",y=70}),nil)
  v.frame.x=-5
  eq(e:hit({x=265,y=70}),nil)
  v.frame.x=1;v.frame.height=181
  eq(e:hit({x=145,y=70}),nil)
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
