-- Manual positions apply within two bands: pins first, then everything else.
-- A row without a position stays live as its level, uses or charges change.
local Storage=require("character_storage")
local Skills=require("skill_sort")
local Magic=require("magic_pins")
local Order={}
Order.__index=Order
Order.keys={
  skills={"level","uses","name","number","ready","category"},
  runes={"remaining","name"},
  spells={"casts","name","number","alias","alignment"}
}
Order.fields={"primary","secondary","tertiary"}
Order.directions={"direction","secondary_direction","tertiary_direction"}
local kinds={"skills","runes","spells"}
local limit=160*1024

function Order.key(kind,name)
  if kind=="skills" then name=Skills.canonicalName(name) or name end
  return name:lower()
end
local function validName(kind,key)
  if type(key)~="string" or key~=key:lower() then return false end
  if kind=="skills" then return Storage.skill(key) and Order.key(kind,key)==key end
  return Magic.validName(kind,key)
end
local function empty()
  return {top={},slots={}}
end
function Order.defaults()
  return {skills=empty(),runes=empty(),spells=empty()}
end
function Order.rules()
  return {primary="none",direction="asc",secondary="none",secondary_direction="asc",
    tertiary="none",tertiary_direction="asc"}
end

local function allows(kind,value)
  if value=="none" then return true end
  for _,key in ipairs(Order.keys[kind]) do if value==key then return true end end
  return false
end

-- Change only one criterion at a time. Choosing an existing key swaps it
-- into the requested place instead of wasting a second tie-break on it.
function Order.rule(kind,current,field,choice)
  local sort={}
  for k,v in pairs(current) do sort[k]=v end
  for i,key in ipairs(Order.fields) do
    local direction=Order.directions[i]
    if field==direction then
      if sort[key]=="none" then return end
      sort[field]=sort[field]=="asc" and "desc" or "asc"
      return sort
    elseif field==key then
      if i>1 and sort[Order.fields[i-1]]=="none" then return end
      if not allows(kind,choice) or (kind=="skills" and i==1 and choice=="none") then return end
      if choice=="none" then
        for j=i,3 do sort[Order.fields[j]]="none" end
      else
        for _,other in ipairs(Order.fields) do
          if other~=key and sort[other]==choice then
            if sort[key]=="none" then return end
            sort[other]=sort[key]
          end
        end
        sort[key]=choice
      end
      return sort
    end
  end
end

-- Use stable full spell names, never aliases or temporary corridor numbers.
-- Each entry is data, verified against the character-specific file on read.
local function encode(leaf,layouts)
  local lines={}
  for _,kind in ipairs(kinds) do
    local layout=layouts[kind]
    for _,group in ipairs({"top","slots"}) do
      local count,seen=0,{}
      for key,slot in pairs(layout[group]) do
        count=count+1
        if count>256 or not validName(kind,key) or type(slot)~="number" or slot%1~=0
            or slot<1 or slot>256 or seen[slot] then return end
        seen[slot]=true
        lines[#lines+1]=table.concat({kind,group,slot,key},"\t").."\n"
      end
    end
    if layout.sort then
      if kind=="skills" then return end
      for i,field in ipairs(Order.fields) do
        local value,dir=layout.sort[field],layout.sort[Order.directions[i]]
        if not allows(kind,value) or (dir~="asc" and dir~="desc") then return end
        lines[#lines+1]=table.concat({kind,"sort",i,value,dir},"\t").."\n"
      end
    end
  end
  table.sort(lines)
  local body=table.concat(lines)
  return "DGHUD-ListOrder-1\t"..Storage.checksum(leaf.."\n"..body).."\n"..body
end
local function decode(leaf,bytes)
  local layouts=Order.defaults()
  if bytes==false then return layouts end
  if type(bytes)~="string" then return end
  local pos=bytes:match("^DGHUD%-ListOrder%-1\t%x%x%x%x%x%x%x%x\n()")
  if not pos then return end
  for line in bytes:sub(pos):gmatch("([^\n]+)\n") do
    local kind,group,n,tail=line:match("^(%a+)\t(%a+)\t(%d+)\t(.+)$")
    local layout=layouts[kind]
    n=tonumber(n)
    if not layout or not n then return end
    if group=="sort" and Order.fields[n] then
      layout.sort=layout.sort or {}
      layout.sort[Order.fields[n]],layout.sort[Order.directions[n]]=tail:match("^(%a+)\t(%a+)$")
    elseif group=="top" or group=="slots" then layout[group][tail]=n
    else return end
  end
  if encode(leaf,layouts)==bytes then return layouts end
end
function Order.new(options)
  return setmetatable({store=Storage.new(options)},Order)
end
function Order:load(owner)
  local leaf=Storage.filename(Storage.key(owner),"list-order-")
  self.owner,self.expected=nil,nil
  if not leaf then return nil,"Select a character first." end
  local bytes=self.store:readData(leaf,limit)
  local layouts=decode(leaf,bytes)
  if not layouts then return nil,"Cannot read list order. Check DGHUDData." end
  self.owner,self.expected=owner,bytes
  return layouts
end
function Order:save(owner,kind,layout)
  if self.owner~=owner or not Order.keys[kind] then return nil,"Reopen List Order & Pins." end
  local leaf=Storage.filename(owner,"list-order-")
  local layouts=decode(leaf,self.expected)
  if not layouts then return nil,"Reload list order first." end
  layouts[kind]=layout
  local bytes=encode(leaf,layouts)
  if not bytes then return nil,"Invalid list order. Try clearing positions." end
  if bytes~=self.expected and not self.store:writeData(leaf,self.expected,bytes,limit) then
    return nil,"Order not saved. Reopen List Order & Pins and retry."
  end
  self.expected=bytes
  return layouts
end

-- Called only for display copies, never by the game command queues.
local function place(rows,slots,result)
  local fixed,rest={},{}
  for _,row in ipairs(rows) do
    if slots[row.key] then fixed[#fixed+1]=row else rest[#rest+1]=row end
  end
  table.sort(fixed,function(a,b)
    local x,y=slots[a.key],slots[b.key]
    if x==y then return a.index<b.index end
    return x<y
  end)
  local at,free=1,1
  for i=1,#rows do
    local pinned=fixed[at]
    if pinned and (slots[pinned.key]<=i or not rest[free]) then
      result[#result+1]=pinned.item;at=at+1
    else result[#result+1]=rest[free].item;free=free+1 end
  end
end
local function value(row,key)
  if key=="name" then return row.key end
  if key=="alias" or key=="alignment" then return (row.item[key] or ""):lower() end
  return tonumber(row.item[key]) or 0
end
local function sortMagic(kind,rows,sort)
  table.sort(rows,function(a,b)
    for i,field in ipairs(Order.fields) do
      local key=sort[field]
      if key~="none" then
        local x,y=value(a,key),value(b,key)
        if x~=y then
          if sort[Order.directions[i]]=="desc" then return x>y end
          return x<y
        end
      end
    end
    if kind=="runes" and a.key~=b.key then return a.key<b.key end
    return a.index<b.index
  end)
end
function Order.custom(layout)
  return layout and (next(layout.top) or next(layout.slots) or layout.sort)~=nil
end
function Order.sorted(kind,items,pins,layout,skillSort)
  local base=items or {}
  if kind=="skills" and skillSort then
    if not Order.custom(layout) then return Skills.sorted(base,skillSort,pins) end
    base=Skills.sorted(base,skillSort)
  end
  if not Order.custom(layout) then return Skills.prioritize(base,pins,kind~="skills") end
  local top,rest,result={},{},{}
  for i,item in ipairs(base) do
    local key=Order.key(kind,item.name)
    local group=pins and pins[key] and (kind~="skills" or key~="dodging") and top or rest
    group[#group+1]={key=key,item=item,index=i}
  end
  local sort=layout.sort
  if not sort and kind=="runes" then
    -- INFO MAGICK can list runes in a different order than the collector.
    -- Keep automatic rows consistent in both views when fixing a position.
    sort=Order.rules()
    sort.primary="remaining"
  end
  if sort then sortMagic(kind,top,sort);sortMagic(kind,rest,sort) end
  place(top,layout.top,result)
  place(rest,layout.slots,result)
  return result
end

-- Move just the selected row. Retain earlier manual choices but leave
-- every other row free to sort. A missing entry never creates a blank row.
function Order.edit(layout,rows,action)
  local function copy(src)
    local dest={}
    for k,v in pairs(src) do dest[k]=v end
    return dest
  end
  local new={top=copy(layout.top),slots=copy(layout.slots),sort=layout.sort}
  if action.op=="reset" then new.top,new.slots={},{};return new end
  local groups={top={},slots={}}
  local source,target
  for _,row in ipairs(rows) do
    if not row.missing then
      local group=row.pinned and "top" or "slots"
      local band=groups[group]
      band[#band+1]=row.key
      if row.key==action.key then source={group=group,index=#band} end
      if row.key==action.target then target={group=group,index=#band} end
    end
  end
  if action.op=="freeze" then
    for group,band in pairs(groups) do
      new[group]={}
      for i,key in ipairs(band) do new[group][key]=i end
    end
    return new
  end
  if not source then return nil,"The list changed. Select a row again." end
  local positions=new[source.group]
  if action.op=="auto" then positions[action.key]=nil;return new end
  if action.op~="move" or not target or source.group~=target.group then
    return nil,"Move within the same group, or change the pin first."
  end
  local band=groups[source.group]
  table.insert(band,target.index,table.remove(band,source.index))
  local assigned={}
  for i,key in ipairs(band) do
    if key==action.key or positions[key] then assigned[key]=i end
  end
  -- Keep a temporarily absent entry if its previous place is still free.
  local occupied={}
  for _,i in pairs(assigned) do occupied[i]=true end
  for key,i in pairs(positions) do
    if not assigned[key] and not occupied[i] then assigned[key]=i end
  end
  new[source.group]=assigned
  return new
end
return Order
