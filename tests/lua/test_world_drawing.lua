local Drawing=require("world_drawing")

local function room(id,x,y,symbol)
  return {area=1,z=0,id=id,x=x,y=y,symbol=symbol}
end
local function label(x,y,width,height,text,align)
  return {area=1,z=0,x=x,y=y,width=width,height=height,text=text or "Label",align=align}
end
local function frame()
  return {area=1,z=0,x=0,y=0,width=240,height=200,scale=20}
end
local function has(svg,part)
  return svg:find(part,1,true)~=nil
end
local function count(svg,pattern)
  return select(2,svg:gsub(pattern,""))
end

test("World Map projects north up, respects area and floor, and culls outside the view",function()
  local f=frame()
  f.x,f.y=10,5
  local a,b,c,d=room(1,11,7,"G"),room(2,11,7,"P"),room(3,11,7,"R"),room(4,-100,20,"X")
  b.z,c.area=1,2
  a.exits={2,3,99,1}
  local l=label(10,6,2,1,"Hidden")
  l.z=1
  local data={rooms={a,b,c,d},labels={l,label(100,500,2,1,"Far")}}
  local draw=Drawing.new()
  local svg=draw:render(data,f)
  eq(has(svg,'width="240" height="200" viewBox="0 0 240 200"'),true)
  eq(has(svg,'fill="#0b1315"'),true)
  eq(has(svg,'x="130.800" y="50.800" width="18.400" height="18.400"'),true)
  eq(has(svg,">G</text>"),true)
  eq(count(svg,"<text "),1)
  eq(count(svg,"<path "),0)
  f.z=1
  svg=draw:render(data,f)
  eq(has(svg,">P</text>"),true)
  eq(has(svg,">Hidden</text>"),true)
  f.area,f.z=2,0
  eq(has(draw:render(data,f),">R</text>"),true)
end)

test("World Map uses service tints, glyphs, directional stubs and one vertical marker",function()
  local rooms={}
  for i,symbol in ipairs({"$","¤","G","P","+","π"}) do rooms[i]=room(i,i-3,0,symbol) end
  rooms[3].stubs={1,2,3,4,5,6,7,8,9,10,11,12,0,13}
  local draw,data,f=Drawing.new(),{rooms=rooms},frame()
  local svg=draw:render(data,f)
  eq(count(svg,'fill="#f7c76e"'),4)
  eq(count(svg,'fill="#69e0bf"'),1)
  eq(count(svg,'fill="#87cfff"'),1)
  eq(has(svg,">π</text>"),true)
  eq(count(svg,'fill="#ff9e33"'),9)
  eq(has(svg,'M120.000 84.000L'),true)
  eq(has(svg,'M136.000 116.000L'),true)
  eq(has(svg,'<circle cx="129.200" cy="90.800"'),true)
  f.scale=8
  svg=draw:render(data,f)
  eq(count(svg,"<text "),0)
  eq(count(svg,'fill="#ff9e33"'),9)
end)

test("World Map confines UTF-8 map text to escaped XML content and aligns multiline labels",function()
  local r=room(1,0,0,'<&>"'.."'")
  r.name,r.detail="PRIVATE","HIDDEN"
  local data={rooms={r},labels={
    label(-4,4,5,2,'</text><script>&"\'\r\nΩ\0\1\255\192\128\237\160\128\239\191\191🌙',"left"),
    label(1,-1,3,1,"Right","right"),
    label(-1,-3,2,1,"Center",'"><image href="bad'),
    label(0,0,3,0.2,"Tiny"),label(0,0,0.01,1,"Narrow")}}
  local svg=Drawing.new():render(data,frame())
  eq(has(svg,">&lt;&amp;&gt;&quot;&apos;</text>"),true)
  eq(has(svg,"&lt;/text&gt;&lt;script&gt;&amp;&quot;&apos;"),true)
  eq(has(svg,">Ω🌙</text>"),true)
  eq(count(svg,'<text x="40.000"[^>]*text%-anchor="start"'),2)
  eq(has(svg,'<text x="200.000"'),true)
  eq(has(svg,'text-anchor="end"'),true)
  eq(has(svg,'text-anchor="middle" fill="#f7c76e">Center'),true)
  for _,token in ipairs({"<script","<image","PRIVATE","HIDDEN","Tiny","Narrow"}) do eq(has(svg,token),false) end
end)

test("World Map coalesces reciprocal exits, highlights only consecutive edges and refreshes mutable state",function()
  local a,b,c=room(1,-3,0),room(2,0,0),room(3,3,0,"+")
  a.exits,b.exits,b.special,c.exits={2,2},{1,3},{1},{2}
  local data={current=1,rooms={a,b,c}}
  local draw,f,hl=Drawing.new(),frame(),{selected=3,route={3,2,1}}
  local svg=draw:render(data,f,hl)
  eq(count(svg,'<path fill="none" stroke="#f7c76e"'),2)
  eq(count(svg,'stroke%-dasharray="4 4"'),1)
  eq(count(svg,'fill="none" stroke="#f7c76e" stroke%-width="2"'),2)
  eq(has(svg,'stroke="#ffffff" stroke-width="2"'),true)
  eq(has(svg,'<circle cx="60.000" cy="100.000"'),true)
  eq(draw:render(data,f,hl),svg)
  hl.route[2]=99
  svg=draw:render(data,f,hl)
  eq(count(svg,'<path fill="none" stroke="#f7c76e"'),0)
  eq(count(svg,'stroke%-dasharray="2 4"'),1)
  eq(count(svg,'<path fill="none" stroke="#878787"'),1)
  data.current,hl.selected=3,nil
  svg=draw:render(data,f,hl)
  eq(count(svg,"<circle "),0)
  eq(has(svg,'stroke="#ffffff" stroke-width="2"'),false)
  eq(has(svg,'stroke="#69e0bf" stroke-width="2.5"'),true)
  eq(count(draw:render(data,f), 'stroke="#f7c76e"'),0)
  eq(a.exits[2],2)
end)

-- Independent separating-axis check on the emitted pixel coordinates.
local function checkClear(svg,boxes)
  local d=assert(svg:match('<path [^>]* d="([^"]+)"'))
  local ax,ay,n=nil,nil,0
  for x,y in d:gmatch("[ML]([%d%.%-]+) ([%d%.%-]+)") do
    local bx,by=(tonumber(x)-120)/20,(100-tonumber(y))/20
    if ax then
      for _,r in ipairs(boxes) do
        local l,b,h,t=r[1],r[2],r[3],r[4]
        if math.max(ax,bx)>l and math.min(ax,bx)<h and math.max(ay,by)>b and math.min(ay,by)<t then
          local u,v=(bx-ax)*(b-ay),(bx-ax)*(t-ay)
          local s,q=(by-ay)*(l-ax),(by-ay)*(h-ax)
          eq(math.min(u,v)<math.max(s,q) and math.max(u,v)>math.min(s,q),false)
        end
      end
    end
    ax,ay,n=bx,by,n+1
  end
  return n,d
end

test("World Map bends offscreen links around rooms and fractional labels, including new blockers",function()
  local a,b,c=room(1,-8,0),room(2,8,0),room(3,0,0)
  a.exits={2}
  local draw,f=Drawing.new(),frame()
  local data={rooms={a,b,c},labels={label(-4,0.25,2.625,5.5),label(-3,1.75,0.75,1.4)}}
  local n,d=checkClear(draw:render(data,f),{
    {-0.5,-0.5,0.5,0.5},{-4,-5.25,-1.375,0.25},{-3,0.35,-2.25,1.75}})
  eq(n>2,true)
  eq(has(d,"M-40.000 100.000"),true)
  eq(has(d,"L280.000 100.000"),true)
  a.exits,b.exits=nil,{1}
  local _,reverse=checkClear(draw:render({rooms={c,b,a},labels=data.labels},f),{})
  eq(reverse,d)
end)

test("World Map allows tangencies and tight gaps but omits enclosed or covered links",function()
  local a,b=room(1,-3,0),room(2,3,0)
  a.exits={2}
  local data={rooms={a,b},labels={label(-2,2,3,2)}}
  local draw,f=Drawing.new(),frame()
  eq(checkClear(draw:render(data,f),{{-2,0,1,2}}),2)
  data.labels={label(-5,2,1,4),label(-2,2,1,4),label(-5,-1,4,1),label(-5,2,4,1)}
  data.revision=1
  eq(count(draw:render(data,f,{route={1,2}}),"<path "),0)
  data.labels[4],data.labels[5]=label(-5,2,1.96,1),label(-2.96,2,1.96,1)
  data.revision=2
  local n=checkClear(draw:render(data,f),{{-5,-2,-4,2},{-2,-2,-1,2},{-5,-2,-1,-1},{-5,1,-3.04,2},{-2.96,1,-1,2}})
  eq(n>2,true)
  data.labels={label(-3.5,0.5,1,1)}
  data.revision=3
  eq(count(draw:render(data,f),"<path "),0)
end)

test("World Map reprojects cached geometry and rebuilds for a revision or replacement snapshot",function()
  local a,b=room(1,-3,0),room(2,3,0)
  a.exits={2}
  local draw,f,data=Drawing.new(),frame(),{rooms={a,b},revision=1}
  eq(has(draw:render(data,f),"M60.000 100.000L180.000 100.000"),true)
  local page=draw.page
  f.x,f.y,f.scale=1,1,25
  eq(has(draw:render(data,f),"M20.000 125.000L170.000 125.000"),true)
  eq(draw.page,page)
  data.rooms[3]=room(3,0,0)
  data.revision=2
  eq(count(draw:render(data,f),"L[%d%.]+ "),3)
  eq(count(draw:render({rooms={},revision=2},f),"<rect "),1)
end)

test("World Map refreshes stubs on a step and detects in-place exit edits",function()
  local a,b=room(1,-3,0),room(2,3,0)
  a.exits={2}
  local data,f,draw={rooms={a,b},current=1},frame(),Drawing.new()
  local svg=draw:render(data,f)
  local page=draw.page
  eq(count(svg,"<path "),1)
  data.current,data.revision,b.stubs=2,1,{9}
  svg=draw:render(data,f)
  eq(draw.page,page)
  eq(has(svg,'fill="#ff9e33"'),true)
  eq(has(svg,'<circle cx="180.000" cy="100.000"'),true)
  data.revision,a.exits[1]=2,99
  eq(count(draw:render(data,f),"<path "),0)
  data.revision,b.special,b.symbol=3,{1},"P"
  svg=draw:render(data,f)
  eq(has(svg,'stroke-dasharray="2 4"'),true)
  eq(has(svg,">P</text>"),true)
end)

test("World Map clips very long dashed links before drawing",function()
  local a,b=room(1,-999999,0),room(2,999999,0)
  a.special={2}
  local svg=Drawing.new():render({rooms={a,b}},frame())
  eq(has(svg,'stroke-dasharray="2 4"'),true)
  eq(has(svg,"M-66.000 100.000L306.000 100.000"),true)
end)

test("World Map rejects malformed frames and ignores non-finite geometry",function()
  local f,draw=frame(),Drawing.new()
  local data={rooms={room(1,0/0,1),room(2,1,math.huge)},labels={label(0,0,math.huge,1)}}
  eq(count(draw:render(data,f),"<rect "),1)
  for _,bad in ipairs({0,-1,0/0,math.huge,'"><image/>'}) do
    f.scale=bad
    eq(draw:render(data,f),nil)
  end
  eq(draw:render(nil,frame()),nil)
end)

test("a drop uses its own dashed line and updates without adding a native exit",function()
  local a,b=room(1,-2,0),room(2,2,0)
  local data={rooms={a,b},revision=1}
  local d=Drawing.new()
  local style='stroke-dasharray="5 3"'
  assert(not has(d:render(data,frame()),style))
  a.falls={2};data.revision=2
  assert(has(d:render(data,frame()),style))
  eq(a.special,nil);eq(a.exits,nil)
  a.falls=nil;data.revision=3
  assert(not has(d:render(data,frame()),style))
end)

test("coincident one-way exits draw safely and update wings and avoidance on a cached page",function()
  local a,b=room(1,0,0),room(2,0,0)
  a.special={2}
  local d=Drawing.new()
  local view={rooms={a,b}}
  local svg=assert(d:render(view,frame()))
  assert(not has(svg,"nan") and not has(svg,"#fff4bd") and not has(svg,"#ff786a"))
  a.flight="fly up 20"; b.x=3;view.avoid={[1]=true};view.revision=1
  svg=assert(d:render(view,frame()))
  assert(has(svg,"#fff4bd") and has(svg,"#ff786a"))
  a.flight=nil;view.avoid=nil;view.revision=2
  svg=assert(d:render(view,frame()))
  assert(not has(svg,"#fff4bd") and not has(svg,"#ff786a"))
end)
