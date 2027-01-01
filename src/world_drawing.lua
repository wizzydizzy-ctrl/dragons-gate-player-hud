-- One renderer per view. Geometry lives in map units until projection, so a
-- pan, zoom, step or new route doesn't need another obstacle search.
local Drawing={}
Drawing.__index=Drawing
local min,max,floor,sqrt=math.min,math.max,math.floor,math.sqrt
local ink,gold,mint,sky,amber="#0b1315","#f7c76e","#69e0bf","#87cfff","#ff9e33"
local services={["$"]=gold,["¤"]=gold,P=gold,G=gold,["+"]=mint,["≋"]="#34e0da"}
local compass={{0,-1},{1,-1},{-1,-1},{1,0},{-1,0},{0,1},{1,1},{-1,1}}

local function number(v)
  return type(v)=="number" and v>=-4294967296 and v<=4294967296
end

-- All markup and attributes are generated here. The only map strings we
-- emit are XML character data. Lua 5.1 has no utf8 library.
local entities={["&"]="&amp;",["<"]="&lt;",[">"]="&gt;",['"']="&quot;",["'"]="&apos;"}
local function escape(s)
  return (s:gsub([=[[&<>"']]=],entities))
end

local function clean(s,limit)
  if type(s)~="string" then return "" end
  s=s:sub(1,limit):gsub("\r\n?","\n"):gsub("\t"," "):gsub("[%z\1-\8\11\12\14-\31\127]","")
  -- Reject incomplete, overlong, surrogate and out-of-range sequences
  -- and the two non-characters forbidden by XML 1.0.
  return (s:gsub("[\128-\255][\128-\191]*",function(seq)
    local a,b=seq:byte(1,2)
    if #seq==2 and a>=194 and a<=223 then return seq end
    if #seq==3 and a>=224 and a<=239 and (a~=224 or b>=160) and (a~=237 or b<160)
        and seq~="\239\191\190" and seq~="\239\191\191" then return seq end
    if #seq==4 and a>=240 and a<=244 and (a~=240 or b>=144) and (a~=244 or b<144) then return seq end
    return ""
  end))
end

-- Uniform cells cover the usual short exits. Don't enumerate unbounded
-- cell ranges for unusually large labels or distant endpoints.
local function cell(x) return floor(x/6) end
local function indexBox(index,box)
  local x1,x2=cell(box.left),cell(box.right)
  local y1,y2=cell(box.bottom),cell(box.top)
  index.all[#index.all+1]=box
  if (x2-x1+1)*(y2-y1+1)>64 then
    index.wide[#index.wide+1]=box
    return
  end
  for x=x1,x2 do
    local col=index[x] or {}
    index[x]=col
    for y=y1,y2 do
      local bucket=col[y] or {}
      col[y]=bucket
      bucket[#bucket+1]=box
    end
  end
end

-- Clip a segment against open slabs. Touching a side or corner is fine.
local function entry(a,b,r)
  local dx,dy=b.x-a.x,b.y-a.y
  local lo,hi=0,1
  if dx==0 then
    if a.x<=r.left or a.x>=r.right then return end
  else
    local u,v=(r.left-a.x)/dx,(r.right-a.x)/dx
    if u>v then u,v=v,u end
    if u>lo then lo=u end
    if v<hi then hi=v end
    if lo>=hi then return end
  end
  if dy==0 then
    if a.y<=r.bottom or a.y>=r.top then return end
  else
    local u,v=(r.bottom-a.y)/dy,(r.top-a.y)/dy
    if u>v then u,v=v,u end
    if u>lo then lo=u end
    if v<hi then hi=v end
    if lo>=hi then return end
  end
  return lo,hi
end

-- Add both ends of a row of blockers in one pass. Exempt only the two
-- original rooms, even when testing later segments of a bent link.
local function blockers(index,a,b,from,to)
  local first,last,near,far=nil,nil,2,-1
  local function scan(list)
    for i=1,#list do
      local r=list[i]
      if r.room~=from and r.room~=to then
        local t=entry(a,b,r)
        if t then
          if t<near then near,first=t,r end
          if t>=far then far,last=t,r end
        end
      end
    end
  end
  local x1,x2=cell(min(a.x,b.x)),cell(max(a.x,b.x))
  local y1,y2=cell(min(a.y,b.y)),cell(max(a.y,b.y))
  if (x2-x1+1)*(y2-y1+1)>256 then
    scan(index.all)
  else
    for x=x1,x2 do
      local col=index[x]
      if col then
        for y=y1,y2 do if col[y] then scan(col[y]) end end
      end
    end
    scan(index.wide)
  end
  return first,last
end

local function distance(p,q)
  local x,y=p.x-q.x,p.y-q.y
  return sqrt(x*x+y*y)
end

local function visible(p,q,boxes)
  for i=1,#boxes do if entry(p,q,boxes[i]) then return false end end
  return true
end

-- A* over visible corners of just the blockers encountered so far.
local function shortest(a,b,obstacles,margin)
  local points,boxes={a,b},{}
  for i,r in ipairs(obstacles) do
    local l,h=r.left-margin,r.right+margin
    local low,top=r.bottom-margin,r.top+margin
    boxes[i]={left=l,right=h,bottom=low,top=top}
    points[#points+1]={x=l,y=low}
    points[#points+1]={x=l,y=top}
    points[#points+1]={x=h,y=low}
    points[#points+1]={x=h,y=top}
  end
  local cost,priority,parent,closed,remaining={0},{0},{},{},{}
  for i,p in ipairs(points) do remaining[i]=distance(p,b) end
  while true do
    local best,bound=nil,math.huge
    for i=1,#points do
      if priority[i] and priority[i]<bound then best,bound=i,priority[i] end
    end
    if not best then return end
    if best==2 then
      local path={}
      while best do
        table.insert(path,1,points[best])
        best=parent[best]
      end
      return path
    end
    closed[best],priority[best]=true,nil
    local p=points[best]
    for i,q in ipairs(points) do
      if not closed[i] then
        local d=cost[best]+distance(p,q)+(i==2 and 0 or 0.08)
        if d<(cost[i] or math.huge) and d+remaining[i]<(cost[2] or math.huge) and visible(p,q,boxes) then
          cost[i],priority[i],parent[i]=d,d+remaining[i],best
        end
      end
    end
  end
end

local function soften(index,path)
  local points={path[1]}
  for i=2,#path-1 do
    local a,p,b=path[i-1],path[i],path[i+1]
    local dx,dy,ex,ey=p.x-a.x,p.y-a.y,b.x-p.x,b.y-p.y
    local u,v=distance(a,p),distance(p,b)
    local trim=min(0.18,u/4,v/4)
    if trim>0 and dx*ex+dy*ey<0.7*u*v then
      points[#points+1]={x=p.x-trim*dx/u,y=p.y-trim*dy/u}
      points[#points+1]={x=p.x+trim*ex/v,y=p.y+trim*ey/v}
    else
      points[#points+1]=p
    end
  end
  points[#points+1]=path[#path]
  if #points==#path then return path end
  for i=2,#points do
    if blockers(index,points[i-1],points[i],path[1],path[#path]) then return path end
  end
  return points
end

local function linkPath(index,a,b)
  if a.x>b.x or (a.x==b.x and a.y>b.y) then a,b=b,a end
  local path={a,b}
  local obstacles,seen,margin={},nil,0.125
  while path do
    local previous,clear=#obstacles,true
    for i=2,#path do
      local first,last=blockers(index,path[i-1],path[i],a,b)
      if first then
        clear=false
        seen=seen or {}
        if not seen[first] then obstacles[#obstacles+1]=first; seen[first]=true end
        if not seen[last] then obstacles[#obstacles+1]=last; seen[last]=true end
      end
    end
    if clear then
      if #path>2 and margin>0 then return soften(index,path) end
      return path
    end
    -- No straight-line fallback through a building on exhausted search.
    if #obstacles==previous or #obstacles>64 then return end
    path=shortest(a,b,obstacles,margin)
    if not path and margin>0 then
      margin=0
      path=shortest(a,b,obstacles,margin)
    end
  end
end

local empty={}
local function rows(t)
  if type(t)=="table" then return t end
  return empty
end

local function labelBox(l)
  if not (number(l.width) and number(l.height) and l.width>0 and l.height>0) then return end
  local text=clean(l.text,4096)
  if text=="" then return end
  local lines,widest={},1
  for line in (text.."\n"):gmatch("([^\n]*)\n") do
    -- Estimate advances in ems before escaping. Leave space for fallback fonts.
    local width=0
    for c in line:gmatch("[\1-\127\194-\244]") do
      if c:byte()>=194 or c:find("[MWmw@%%&]") then width=width+1.1
      elseif c:find("[ ilI.,!]") then width=width+0.38
      else width=width+0.72 end
    end
    widest=max(widest,width)
    lines[#lines+1]=escape(line)
  end
  local anchor=l.align=="left" and "start" or l.align=="right" and "end" or "middle"
  return {left=l.x,top=l.y,right=l.x+l.width,bottom=l.y-l.height,text=l.text,align=l.align,
    lines=lines,anchor=anchor,em=min(l.height/#lines*0.8,l.width/widest)}
end

local function onPage(r,f)
  return type(r)=="table" and r.area==f.area and r.z==f.z and number(r.x) and number(r.y)
end

local function copyList(list)
  if type(list)~="table" or #list==0 then return empty end
  local copy={}
  for i=1,#list do copy[i]=list[i] end
  return copy
end

local function sameList(old,list)
  list=rows(list)
  if #old~=#list then return false end
  for i=1,#old do if old[i]~=list[i] then return false end end
  return true
end

-- Movement can refresh a pair of room records and bump the revision even
-- when no geometry changed. Compare saved values, not mutable references.
local function refreshPage(page,snapshot)
  local n=0
  for _,r in ipairs(snapshot.rooms) do
    if onPage(r,page) then
      n=n+1
      local old=page.rooms[n]
      if not old or old.id~=r.id or old.x~=r.x or old.y~=r.y or old.symbol~=r.symbol
          or not sameList(old.exits,r.exits) or not sameList(old.special,r.special) or not sameList(old.falls,r.falls) then return false end
      old.stubs,old.flight=r.stubs,r.flight
    end
  end
  if n~=#page.rooms then return false end
  n=0
  for _,l in ipairs(rows(snapshot.labels)) do
    if onPage(l,page) then
      n=n+1
      local old=page.labels[n]
      if not old or l.x~=old.left or l.y~=old.top or not number(l.width) or not number(l.height)
          or l.x+l.width~=old.right or l.y-l.height~=old.bottom
          or l.text~=old.text or l.align~=old.align then return false end
    end
  end
  return n==#page.labels
end

local function buildPage(snapshot,f)
  local page={area=f.area,z=f.z,rooms={},labels={},edges={},byID={}}
  local index={all={},wide={}}
  for _,r in ipairs(snapshot.rooms) do
    if onPage(r,f) and number(r.id) and not page.byID[r.id] then
      local symbol=clean(r.symbol,64):gsub("\n","")
      local _,chars=symbol:gsub("[^\128-\191]","")
      local room={x=r.x,y=r.y,id=r.id,edges={},symbol=r.symbol,stubs=r.stubs,flight=r.flight,
        exits=copyList(r.exits),special=copyList(r.special),falls=copyList(r.falls),
        glyph=escape(symbol),font=min(0.66,0.9/max(1,chars)),
        fill=symbol=="" and "#456966" or services[symbol] or sky}
      page.rooms[#page.rooms+1]=room
      page.byID[r.id]=room
      indexBox(index,{left=r.x-0.5,right=r.x+0.5,bottom=r.y-0.5,top=r.y+0.5,room=room})
    end
  end
  for _,l in ipairs(rows(snapshot.labels)) do
    if onPage(l,f) then
      local box=labelBox(l)
      if box then
        page.labels[#page.labels+1]=box
        indexBox(index,box)
      end
    end
  end
  local function add(room,ids,special,fall)
    for _,id in ipairs(rows(ids)) do
      local other=page.byID[id]
      if other and other~=room and (other.x~=room.x or other.y~=room.y) then
        local edge=room.edges[id]
        if not edge then
          edge={points=linkPath(index,room,other)}
          room.edges[id],other.edges[room.id]=edge,edge
          if edge.points then
            local left,right,bottom,top=room.x,room.x,room.y,room.y
            for _,p in ipairs(edge.points) do
              left,right=min(left,p.x),max(right,p.x)
              bottom,top=min(bottom,p.y),max(top,p.y)
            end
            edge.left,edge.right,edge.bottom,edge.top=left,right,bottom,top
            page.edges[#page.edges+1]=edge
          end
        end
        if special then edge.special=true end
        if fall then edge.fall=true end
      end
    end
  end
  for _,room in ipairs(page.rooms) do
    add(room,room.exits,false)
    add(room,room.special,true)
    add(room,room.falls,false,true)
  end
  return page
end

-- Format only internal numbers with this helper. SVG always requires a
-- decimal point, including on hosts with a decimal-comma locale.
local fmt=string.format
if fmt("%.1f",1.5)~="1.5" then
  fmt=function(...) return (string.format(...):gsub(",",".")) end
end

local function intersects(r,view)
  return r.left<=view.right and r.right>=view.left and r.bottom<=view.top and r.top>=view.bottom
end

-- Clip distant endpoints before Qt expands a dashed stroke. Leave enough
-- margin that small pans don't change the dash phase of nearby links.
local function appendLink(group,e,view,clip)
  local s=view.scale
  if e.left>=clip.left and e.right<=clip.right and e.bottom>=clip.bottom and e.top<=clip.top then
    for i,p in ipairs(e.points) do
      group[#group+1]=fmt(i==1 and "M%.3f %.3f" or "L%.3f %.3f",view.cx+p.x*s,view.cy-p.y*s)
    end
    return
  end
  local joined=false
  for i=2,#e.points do
    local a,b=e.points[i-1],e.points[i]
    local lo,hi=entry(a,b,clip)
    if lo then
      local x,y=view.cx+a.x*s,view.cy-a.y*s
      local dx,dy=(b.x-a.x)*s,(a.y-b.y)*s
      if not joined then group[#group+1]=fmt("M%.3f %.3f",x+lo*dx,y+lo*dy) end
      group[#group+1]=fmt("L%.3f %.3f",x+hi*dx,y+hi*dy)
    end
    joined=hi==1
  end
end

local function drawLinks(out,page,view,active)
  local groups={{},{},{},{},{}}
  local s=view.scale
  local clip={left=view.left-64/s,right=view.right+64/s,bottom=view.bottom-64/s,top=view.top+64/s}
  for _,e in ipairs(page.edges) do
    if intersects(e,view) then
      local group=groups[e.fall and not active[e] and 5 or (active[e] and 3 or 1)+(e.special and 1 or 0)]
      appendLink(group,e,view,clip)
    end
  end
  local function stroke(group,color,width,style)
    if #group==0 then return end
    out[#out+1]='<path fill="none" stroke="'..color..'" stroke-width="'..width..
      '" stroke-linejoin="round"'..style..' d="'..table.concat(group)..'"/>'
  end
  stroke(groups[1],"#878787","1.3",' stroke-opacity="0.8"')
  stroke(groups[5],amber,"1.8",' stroke-dasharray="5 3"')
  stroke(groups[2],mint,"1.6",' stroke-dasharray="2 4"')
  local width=fmt("%.2f",min(3.5,s*0.4))
  stroke(groups[3],gold,width,"")
  stroke(groups[4],gold,width,' stroke-dasharray="4 4"')
end

local function drawLabels(out,page,view)
  local s=view.scale
  for _,l in ipairs(page.labels) do
    local step=(l.top-l.bottom)*s/#l.lines
    local size=min(32,l.em*s)
    -- Qt rounds to integral pixels and can fall back to a full-size
    -- default font when a very narrow label rounds down to zero.
    if step>=5 and size>=1 and intersects(l,view) then
      local x=l.anchor=="start" and l.left or l.anchor=="end" and l.right or (l.left+l.right)/2
      for i,line in ipairs(l.lines) do
        if line~="" then
          local y=view.cy-l.top*s+(i-0.5)*step+size*0.35
          out[#out+1]=fmt('<text x="%.3f" y="%.3f" font-size="%.2f"',view.cx+x*s,y,size)..
            ' text-anchor="'..l.anchor..'" fill="'..gold..'">'..line..'</text>'
        end
      end
    end
  end
end

local function stubs(out,list,x,y,half,size)
  local dot=false
  for _,d in ipairs(list) do
    local v=compass[d]
    if v then
      local dx,dy=v[1],v[2]
      local qx,qy=x+dx*(half+size/2),y+dy*(half+size/2)
      out[#out+1]=fmt('<path d="M%.3f %.3fL%.3f %.3fL%.3f %.3fZ"',
        qx+dx*size*1.5,qy+dy*size*1.5,qx-dy*size,qy+dx*size,qx+dy*size,qy-dx*size)..
        ' fill="'..amber..'"/>'
    elseif d==9 or d==10 or d==11 or d==12 then
      dot=true
    end
  end
  if dot then
    out[#out+1]=fmt('<circle cx="%.3f" cy="%.3f" r="%.3f"',x+half,y-half,size)..' fill="'..amber..'"/>'
  end
end

local function rect(x,y,side,radius)
  return fmt('<rect x="%.3f" y="%.3f" width="%.3f" height="%.3f" rx="%.3f"',
    x-side/2,y-side/2,side,side,radius)
end

local function drawRooms(out,page,view,active,current,selected,avoid)
  local s=view.scale
  local side,size=s*0.92,min(5,max(1.6,s*0.17))
  local radius=min(side/6,4)
  local margin=side/2+max(4.25,2*size)
  for _,r in ipairs(page.rooms) do
    local x,y=view.cx+r.x*s,view.cy-r.y*s
    if x>=-margin and x<=view.width+margin and y>=-margin and y<=view.height+margin then
      local here,pinned=r.id==current,r.id==selected
      local stroke=here and mint or "#ffffff"
      out[#out+1]=rect(x,y,side,radius)..' fill="'..r.fill..'" stroke="'..stroke..
        '" stroke-width="'..(pinned and "2" or "0.8")..'"'..
        ((here or pinned) and "" or ' stroke-opacity="0.3"')..'/>'
      local font=side*r.font
      if r.flight and side>=9 then
        -- Draw a small pair of wings without depending on emoji fonts.
        local cy=y+(r.symbol=="↟" and 0 or -side*.45)
        out[#out+1]=fmt('<path transform="translate(%.3f %.3f) scale(%.3f)"',x,cy,side/24)..
          ' d="M0 4 Q-1 -4 -11 -6 Q-10 0 -5 0 L-8 0 Q-6 4 0 4 Q6 4 8 0 L5 0 Q10 0 11 -6 Q1 -4 0 4Z" fill="#fff4bd" stroke="#142d31" stroke-width="1"/>'
      end
      if r.glyph~="" and (not r.flight or r.symbol~="↟") and side>=9 and font>=1 then
        out[#out+1]=fmt('<text x="%.3f" y="%.3f" font-size="%.2f"',x,y+font*0.35,font)..
          ' font-weight="bold" text-anchor="middle" fill="'..ink..'">'..r.glyph..'</text>'
      end
      if here then
        out[#out+1]=rect(x,y,side+6,5)..' fill="none" stroke="'..mint..'" stroke-width="2.5"/>'
        if r.glyph=="" then
          out[#out+1]=fmt('<circle cx="%.3f" cy="%.3f" r="%.3f"',x,y,side/4)..' fill="'..mint..'"/>'
        end
      elseif active[r] then
        out[#out+1]=rect(x,y,side+4,4)..' fill="none" stroke="'..gold..'" stroke-width="2"/>'
      end
      if type(r.stubs)=="table" then stubs(out,r.stubs,x,y,side/2,size) end
      if avoid and avoid[r.id] then
        out[#out+1]=rect(x,y,side,radius)..' fill="none" stroke="#ff786a" stroke-width="2"/>'
        out[#out+1]=fmt('<path d="M%.3f %.3fL%.3f %.3f"',x-side*.4,y+side*.4,x+side*.4,y-side*.4)..
          ' stroke="#ff786a" stroke-width="2"/>'
      end
    end
  end
end

local function sameImage(last,f,current,selected,route)
  if not last or last.current~=current or last.selected~=selected or #last.route~=#route or
      last.width~=f.width or last.height~=f.height or last.scale~=f.scale or last.x~=f.x or last.y~=f.y then
    return false
  end
  for i,id in ipairs(route) do if last.route[i]~=id then return false end end
  return true
end

function Drawing.new()
  return setmetatable({},Drawing)
end

-- Returns standalone SVG text or nil for an invalid frame/snapshot. Replace
-- snapshot or increment snapshot.revision after editing rooms or labels.
function Drawing:render(snapshot,f,highlights)
  if type(snapshot)~="table" or type(snapshot.rooms)~="table" or type(f)~="table"
      or not (number(f.x) and number(f.y) and number(f.area) and number(f.z)
      and number(f.width) and f.width>=1 and f.width<=8192 and number(f.height)
      and f.height>=1 and f.height<=8192 and number(f.scale) and f.scale>0 and f.scale<=140) then
    return nil
  end
  local page=self.page
  if not page or self.snapshot~=snapshot or page.area~=f.area or page.z~=f.z then
    page=buildPage(snapshot,f)
  elseif self.revision~=snapshot.revision then
    if not refreshPage(page,snapshot) then page=buildPage(snapshot,f) end
    page.last=nil
  end
  self.snapshot,self.revision,self.page=snapshot,snapshot.revision,page
  highlights=rows(highlights)
  local route,selected=rows(highlights.route),highlights.selected
  if sameImage(page.last,f,snapshot.current,selected,route) then return page.last.svg end

  local w,h,s=floor(f.width),floor(f.height),f.scale
  local view={width=w,height=h,x=f.x,y=f.y,scale=s,cx=w/2-f.x*s,cy=h/2+f.y*s,
    left=f.x-(w/2+2)/s,right=f.x+(w/2+2)/s,bottom=f.y-(h/2+2)/s,top=f.y+(h/2+2)/s,
    current=snapshot.current,selected=selected,route={}}
  local active,previous={}
  for i,id in ipairs(route) do
    view.route[i]=id
    local r=page.byID[id]
    if r then
      active[r]=true
      if previous and previous.edges[id] then active[previous.edges[id]]=true end
    end
    previous=r
  end
  local out={
    fmt('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" font-family="Arial">',w,h,w,h),
    fmt('<rect width="%d" height="%d"',w,h)..' fill="'..ink..'"/>'
  }
  drawLinks(out,page,view,active)
  drawLabels(out,page,view)
  drawRooms(out,page,view,active,snapshot.current,selected,snapshot.avoid)
  out[#out+1]="</svg>"
  view.svg=table.concat(out)
  page.last=view
  return view.svg
end

return Drawing
