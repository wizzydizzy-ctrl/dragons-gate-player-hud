-- Inventory is authoritative for wear. Only confirmed smithy receipts outlive it.
local Storage=require("character_storage")
local Server=require("server_time")
local Repairs={}
Repairs.__index=Repairs
local LIMIT,MAX_ORDERS=96*1024,256
local severity={slightly=true,lightly=true,moderately=true,heavily=true,badly=true,severely=true}

local function tidy(s)
  return (s:gsub("%s+"," "):gsub("^ ",""):gsub(" $",""))
end
function Repairs.condition(name)
  if type(name)~="string" then return end
  local label=tidy(name)
  local article=label:lower():match("^an? ") or label:lower():match("^some ")
  if article then label=label:sub(#article+1) end
  local text=label:lower():gsub("^pair of ","")
  local modifier,rest=text:match("^(%a+) (.+)$")
  if severity[modifier] then text=rest end
  local condition,base=text:match("^(%a+) (%a.*)$")
  if condition=="damaged" or condition=="broken" then
    return condition,label,base
  end
end

local units={day=86400,hour=3600,hr=3600,min=60,minute=60,sec=1,second=1}
local function duration(text)
  local total,previous=0,math.huge
  while true do
    local number,word,tail=text:match("^(%d+) (%a+)(.*)$")
    local scale=word and units[(word:gsub("s$",""))]
    if not scale or scale>=previous then return end
    total,previous=total+tonumber(number)*scale,scale
    if total>366*86400 then return end
    if tail=="" then return total>0 and total or nil end
    text=tail:match("^, and (.+)$") or tail:match("^, (.+)$") or tail:match("^ and (.+)$") or tail:match("^ (.+)$")
    if not text then return end
  end
end
local function validName(name)
  return type(name)=="string" and #name<=160 and name:match("^%a[%w '%-,/%.%(%)]+$")
    and name==tidy(name) and not name:find("%. ")
end
local function validShop(s)
  return type(s)=="string" and #s<=160 and not s:find("[%c<>]")
end
local function location(adapter)
  local data=adapter.getGMCP and adapter:getGMCP()
  local room=data and data.Room and data.Room.Info
  if type(room)~="table" then return 0,"" end
  local id=tonumber(room.num)
  local shop=validShop(room.name) and tidy(room.name) or ""
  return (id and id>0 and id<=2147483647 and id%1==0) and id or 0,shop
end
local prefix="The smithy accepts your "
local function receipt(line)
  local price,name,delay=line:match("^The smithy accepts your (%S+) and takes your (.-) to repair it%. Return in (.-) to pick it up%.$")
  if not price or not (price:match("^%d+gp%+%d+sp$") or price:match("^%d+[gs]p$")) or not validName(name) then return end
  local seconds=duration(delay)
  if seconds then return name,seconds end
end

-- Profile storage already provides guarded reads and compare-before-replace writes.
-- No raw game output, commands or character names are stored in the file.
local function encode(leaf,orders)
  local rows={}
  for i,o in ipairs(orders) do
    rows[i]=string.format("%s%.0f\t%d\t%s\t%s\n",o.pending and "?" or "",o.due,o.room,o.shop,o.name)
  end
  local body=table.concat(rows)
  return "DGHUD-Repairs-1\t"..Storage.checksum(leaf.."\n"..body).."\n"..body
end
local function decode(leaf,bytes)
  if bytes==false then return {} end
  if type(bytes)~="string" then return end
  local pos=bytes:find("\n",1,true)
  if not pos then return end
  local orders={}
  for row in bytes:sub(pos+1):gmatch("([^\n]*)\n") do
    local flag,due,room,shop,name=row:match("^(%??)(%d+)\t(%d+)\t([^\t]*)\t(.+)$")
    if not validName(name) or not validShop(shop) or #orders>=MAX_ORDERS
        or tonumber(due)>4133980800 or (flag=="" and tonumber(due)<1167609600) or tonumber(room)>2147483647 then return end
    orders[#orders+1]={due=tonumber(due),pending=flag=="?",room=tonumber(room),shop=shop,name=name}
  end
  if bytes==encode(leaf,orders) then return orders end
end
function Repairs.new(adapter,store,clock)
  return setmetatable({adapter=adapter,store=store or Storage.new(),clock=clock or Server.new(adapter),orders={}},Repairs)
end
function Repairs:reset()
  self.leaf,self.expected,self.unsaved,self.partial,self.nextDue=nil,nil,nil,nil,nil
  self.orders={}
end
function Repairs:start(name)
  local leaf=Storage.filename(Storage.key(name),"repairs-")
  if leaf==self.leaf then return end
  self:reset()
  if not leaf then return end
  self.leaf=leaf
  local bytes=self.store:readData(leaf,LIMIT)
  local orders=decode(leaf,bytes)
  if orders then self.orders,self.expected=orders,bytes else self.unsaved=true end
  if #self.orders>0 then self.nextDue=0; self:tick() end
end
local function save(self)
  if self.expected==nil then return end
  local bytes=encode(self.leaf,self.orders)
  if self.store:writeData(self.leaf,self.expected,bytes,LIMIT) then
    self.expected=bytes
    self.unsaved=nil
  else self.unsaved=true end
end
local function sooner(a,b) return a.due<b.due end
function Repairs:tick(resync)
  if #self.orders==0 or (not self.nextDue and not resync) then return false end
  local now=self.clock:now()
  if not now or (not resync and now<self.nextDue) then return false end
  local changed,rebased=false,false
  self.nextDue=nil
  -- A pre-TIME order stores a device timestamp only until the next sample.
  -- Rebase once, including elapsed time since the smithy took the item.
  for _,o in ipairs(self.orders) do
    if o.pending then
      o.due=self.clock:now(o.due)
      o.pending=false
      changed,rebased=true,true
    end
  end
  if rebased then table.sort(self.orders,sooner); save(self) end
  for _,o in ipairs(self.orders) do
    local ready=now>=o.due
    if o.ready~=ready then o.ready=ready; changed=true end
    if not ready and (not self.nextDue or o.due<self.nextDue) then self.nextDue=o.due end
  end
  return changed
end

-- Capture the shop and elapsed-time reference on the first line, including wrapped
-- receipts. Quotes, failed repairs and the player's command are not orders.
function Repairs:onLine(raw)
  if not self.leaf or type(raw)~="string" or #raw>512 then self.partial=nil; return end
  if not self.partial and not raw:find("smithy",1,true) then return end
  local line=tidy(raw:gsub("\27%[[0-?]*[ -/]*[@-~]",""):gsub("\7",""))
  local now=self.adapter:epoch()
  local part=self.partial
  self.partial=nil
  local first=line:gsub("^%[%d+%] %d+/%d+ hp, %d+/%d+ ftg *> *",""):gsub("^> *","")
  if first:sub(1,#prefix)==prefix then
    local room,shop=location(self.adapter)
    part={at=now,room=room,shop=shop,lines=1,text=first}
  elseif part and now-part.at<=3 and part.lines<5 and line~="" and first==line then
    part.text=part.text.." "..line
    part.lines=part.lines+1
  else return end
  if #part.text>384 or part.text:find('[<>":!?]') then return end
  local name,seconds=receipt(part.text)
  if not name then
    if not part.text:match("%.$") or part.text:match(" to repair it%.$") then self.partial=part end
    return
  end
  if #self.orders>=MAX_ORDERS then return end
  local accepted=self.clock:now(part.at)
  self.orders[#self.orders+1]={name=name,due=(accepted or part.at)+seconds,pending=not accepted,
    room=part.room,shop=part.shop}
  table.sort(self.orders,sooner)
  self.nextDue=0
  self:tick()
  save(self)
  return true
end

-- Identical items can be waiting at different shops. Only an explicit
-- acknowledgement removes a ready order, never an inventory refresh.
function Repairs:collected(order)
  for i,o in ipairs(self.orders) do
    if o==order and o.ready then
      table.remove(self.orders,i)
      save(self)
      return true
    end
  end
  return false
end
return Repairs
