-- Inventory is authoritative for wear. Confirmed repair and claim times outlive it.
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
local claimPrefix="You can claim your "
local pickupPrefix="You claim your "
local proprietor="You step forward and speak with the proprietor..."
local emptyShop="You have nothing waiting to be claimed at this shop."
local function receipt(line)
  local price,name,delay=line:match("^The smithy accepts your (%S+) and takes your (.-) to repair it%. Return in (.-) to pick it up%.$")
  if not price or not (price:match("^%d+gp%+%d+sp$") or price:match("^%d+[gs]p$")) or not validName(name) then return end
  local seconds=Server.parseDuration(delay)
  local cost=(tonumber(price:match("(%d+)gp")) or 0)*100+(tonumber(price:match("(%d+)sp")) or 0)
  if seconds and cost<=999999999 then return name,seconds,cost end
end

local function claim(line)
  local name,remaining=line:match("^You can claim your (.-) in (%d+ .-)%.$")
  if not validName(name) then return end
  local seconds=Server.parseDuration(remaining)
  if seconds then return name,seconds end
end

-- A claim is a new reading of the remaining time, not a new handoff.
-- The shop gives no item ID. Keep separate copies and use the closest
-- estimated pickup at the same shop when several have the same name.
local function matchingOrder(orders,name,part,due)
  local best,distance
  for _,order in ipairs(orders) do
    local sameShop
    if part.room>0 and order.room>0 then
      sameShop=part.room==order.room
    else
      sameShop=part.shop:lower()==order.shop:lower() and (part.shop~="" or part.room==order.room)
    end
    -- One shop reply can list several copies, even one second apart, with
    -- successful claims interleaved. Don't reuse a row or retime a pickup.
    local report=part.report
    local available=not report or (not report.used[order] and
      (order.pending or not report.now or order.due>report.now))
    if sameShop and available and order.name:lower()==name:lower() then
      local delta=math.abs(order.due-due)
      if not distance or delta<distance then best,distance=order,delta end
    end
  end
  return best
end

-- Profile storage already provides guarded reads and compare-before-replace writes.
-- No raw game output, commands or character names are stored in the file.
local function history()
  return {spent=0,count=0,items={},distinct=0}
end
-- Preserve receipt order in the existing file, independently of the
-- pickup-time sort used for display. Older files only have saved row order.
local function recordedFirst(a,b) return a.sequence<b.sequence end
local function sooner(a,b)
  if a.due==b.due then return recordedFirst(a,b) end
  return a.due<b.due
end
local function inReceiptOrder(orders)
  local copy={}
  for i,o in ipairs(orders) do copy[i]=o end
  table.sort(copy,recordedFirst)
  return copy
end
local function appendOrder(orders,order)
  local last=0
  for _,o in ipairs(orders) do last=math.max(last,o.sequence) end
  order.sequence=last+1
  orders[#orders+1]=order
end
local function encode(leaf,orders,h)
  local rows={}
  if h then
    for name,n in pairs(h.items) do rows[#rows+1]=("I\t%d\t%s\n"):format(n,name) end
    table.sort(rows)
    table.insert(rows,1,("T\t%.0f\t%d\n"):format(h.spent,h.count))
  end
  for _,o in ipairs(inReceiptOrder(orders)) do
    local details=h and ("O\t%s\t%d\t%d\t"):format(o.fee or "-",o.charged and 1 or 0,o.notified and 1 or 0) or ""
    rows[#rows+1]=details..string.format("%s%.0f\t%d\t%s\t%s\n",o.pending and "?" or "",o.due,o.room,o.shop,o.name)
  end
  local body=table.concat(rows)
  return "DGHUD-Repairs-"..(h and "2" or "1").."\t"..Storage.checksum(leaf.."\n"..body).."\n"..body
end
local function decode(leaf,bytes)
  if bytes==false then return {},history() end
  if type(bytes)~="string" then return end
  local pos=bytes:find("\n",1,true)
  if not pos then return end
  local orders,h={},nil
  for row in bytes:sub(pos+1):gmatch("([^\n]*)\n") do
    if row:sub(1,2)=="T\t" then
      local spent,count=row:match("^T\t(%d+)\t(%d+)$")
      if not count or #count>9 or #spent>15 then return end
      h=history()
      h.spent,h.count=tonumber(spent),tonumber(count)
    elseif h and row:sub(1,2)=="I\t" then
      local n,name=row:match("^I\t(%d+)\t(.+)$")
      if not validName(name) or tonumber(n)>h.count or h.distinct>=128 then return end
      h.distinct=h.distinct+1
      h.items[name]=tonumber(n)
    else
      local fee,charged,notified
      if h then
        fee,charged,notified,row=row:match("^O\t([%d%-]+)\t([01])\t([01])\t(.+)$")
        if not row or #fee>9 then return end
      end
      local flag,due,room,shop,name=row:match("^(%??)(%d+)\t(%d+)\t([^\t]*)\t(.+)$")
      if not validName(name) or not validShop(shop) or #orders>=MAX_ORDERS
          or tonumber(due)>4133980800 or (flag=="" and tonumber(due)<1167609600) or tonumber(room)>2147483647 then return end
      orders[#orders+1]={sequence=#orders+1,due=tonumber(due),pending=flag=="?",room=tonumber(room),shop=shop,name=name,
        fee=tonumber(fee),charged=charged=="1",notified=notified=="1"}
    end
  end
  if bytes==encode(leaf,orders,h) then
    table.sort(orders,sooner)
    return orders,h or history()
  end
end
function Repairs.new(adapter,store,clock)
  return setmetatable({adapter=adapter,store=store or Storage.new(),clock=clock or Server.new(adapter),orders={},history=history(),waiting={}},Repairs)
end
function Repairs:reset()
  if self.leaf and self.unsaved and (self.expected~=nil or self.retryRead) then
    self.waiting[self.leaf]={leaf=self.leaf,store=self.store,expected=self.expected,
      orders=self.orders,history=self.history,unsaved=true,retryRead=self.retryRead,clearedRooms=self.clearedRooms}
  end
  self.retryRead,self.report,self.clearedRooms=nil,nil,nil
  self.leaf,self.expected,self.unsaved,self.partial,self.nextDue=nil,nil,nil,nil,nil
  self.orders,self.history={},history()
end
-- Reading another character must never start a timer or consume a notice.
function Repairs.saved(store,key)
  local leaf=Storage.filename(key,"repairs-")
  if not leaf then return end
  local bytes=store:readData(leaf,LIMIT)
  local orders=decode(leaf,bytes)
  return orders,bytes~=false
end
function Repairs:start(name)
  local leaf=Storage.filename(Storage.key(name),"repairs-")
  if leaf==self.leaf then return end
  self:reset()
  if not leaf then return end
  self.leaf=leaf
  local pending=self.waiting[leaf]
  if pending and pending.expected~=nil then
    local current=self.store:readData(leaf,LIMIT)
    if current~=nil and current~=pending.expected then
      -- An external replacement wins on reopen. Never attach a stale queue.
      self.waiting[leaf],pending=nil,nil
    end
  end
  if pending then
    self.orders,self.history,self.expected=pending.orders,pending.history,pending.expected
    self.retryRead,self.unsaved,self.waiting[leaf]=pending.retryRead,true,nil
    self.clearedRooms=pending.clearedRooms
  else
    local bytes=self.store:readData(leaf,LIMIT)
    local orders,h=decode(leaf,bytes)
    if orders then self.orders,self.history,self.expected=orders,h,bytes
    else self.unsaved,self.retryRead=true,bytes==nil end
  end
  if #self.orders>0 then self.nextDue=0; self:tick() end
end
local function save(self)
  if self.expected==nil then return end
  local bytes=encode(self.leaf,self.orders,self.history)
  if self.expected==bytes or (#bytes<=LIMIT and decode(self.leaf,bytes)
      and self.store:writeData(self.leaf,self.expected,bytes,LIMIT)) then
    self.expected=bytes
    self.unsaved=nil
  else self.unsaved=true end
end

function Repairs:pendingFor(key)
  local pending=self.waiting[Storage.filename(key,"repairs-")]
  return pending and pending.orders
end

-- An explicit empty-shop reply supersedes estimates, including ones
-- waiting on TIME. Never match a shop by name or by an unknown room.
local function clearRoom(orders,room)
  local count=#orders
  for i=count,1,-1 do
    if orders[i].room==room then table.remove(orders,i) end
  end
  return #orders~=count
end

local function recover(record)
  if not record.unsaved then return end
  if record.retryRead then
    local bytes=record.store:readData(record.leaf,LIMIT)
    local saved,h=decode(record.leaf,bytes)
    if not saved then return end
    local changed=#record.orders>0 or record.history.count>0
    -- Apply empties to previously unread data before adding newer receipts.
    for room in pairs(record.clearedRooms or {}) do
      if clearRoom(saved,room) then changed=true end
    end
    for _,o in ipairs(inReceiptOrder(record.orders)) do
      -- A claim is a correction. Two paid receipts can be identical.
      local prior=o.claimOnly and matchingOrder(saved,o.name,o,o.due)
      if prior then
        prior.due,prior.pending=o.due,o.pending
        prior.notified=o.notified or prior.notified
      else
        if #saved>=MAX_ORDERS then return end
        appendOrder(saved,o)
      end
    end
    h.spent,h.count=h.spent+record.history.spent,h.count+record.history.count
    for name,count in pairs(record.history.items) do
      if not h.items[name] and h.distinct<128 then h.items[name]=0;h.distinct=h.distinct+1 end
      if h.items[name] then h.items[name]=h.items[name]+count end
    end
    table.sort(saved,sooner)
    record.orders,record.history,record.expected,record.retryRead=saved,h,bytes,nil
    record.clearedRooms=nil
    record.nextDue=0
    if not changed then record.unsaved=nil;return true end
  end
  if record.expected~=nil then save(record) end
  return not record.unsaved
end

function Repairs:retry()
  local changed=recover(self)
  for leaf,record in pairs(self.waiting) do
    if recover(record) then self.waiting[leaf]=nil;changed=true end
  end
  return changed
end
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
  if rebased then table.sort(self.orders,sooner) end
  for _,o in ipairs(self.orders) do
    local ready=now>=o.due
    if o.ready~=ready then o.ready=ready; changed=true end
    local minutes=math.max(0,math.ceil((o.due-now)/60))
    if o.minutes~=minutes then o.minutes=minutes; changed=true end
    if not ready then
      self.nextDue=math.min(self.nextDue or o.due,o.due-(minutes-1)*60)
    elseif not o.notified and self.onReady then
      local ok,result=pcall(self.onReady,o.name)
      if ok and result~=false then o.notified=true; rebased=true
      else self.nextDue=math.min(self.nextDue or now+5,now+5) end
    end
  end
  if rebased then save(self) end
  return changed
end

local function removeOrder(self,index)
  table.remove(self.orders,index)
  save(self)
  return true
end

-- A successful claim has no item ID. Match exactly one due ticket in
-- the confirmed room. Use the reply time even between two display ticks.
local function pickup(self,part)
  local name=part.text:match("^You claim your (.-)%.$")
  if not validName(name) or part.room==0 or location(self.adapter)~=part.room then return end
  local now=self.clock:now(part.at)
  if not now then return end
  local best
  for i,o in ipairs(self.orders) do
    if o.room==part.room and not o.pending and o.due<=now and o.name:lower()==name:lower()
        and (not best or recordedFirst(o,self.orders[best])) then best=i end
  end
  if best then return removeOrder(self,best) end
end

-- Capture the shop and time on the first line of each reply.
-- Quotes, failed repairs and the player's command are not orders.
function Repairs:onLine(raw)
  if not self.leaf or type(raw)~="string" or #raw>512 then self.partial,self.report=nil,nil; return end
  if not self.partial and not self.report and not raw:find("smithy",1,true)
      and not raw:find("claim your",1,true) and not raw:find("proprietor",1,true) then return end
  local line=tidy(raw:gsub("\27%[[0-?]*[ -/]*[@-~]",""):gsub("\7",""))
  local now=self.adapter:epoch()
  local part=self.partial
  self.partial=nil
  local first=line:gsub("^%[%d+%] %d+/%d+ hp, %d+/%d+ ftg *> *",""):gsub("^> *","")
  local isClaim=first:sub(1,#claimPrefix)==claimPrefix
  local isPickup=first:sub(1,#pickupPrefix)==pickupPrefix
  local promptRoom=tonumber(line:match("^%[(%d+)%]"))
  if first==proprietor then
    local room=location(self.adapter)
    self.report={at=now,room=room,now=self.clock:now(now),used={},
      canClear=room>0 and (not promptRoom or promptRoom==room)}
    return
  end
  local report=self.report
  if report and now-report.at>3 then report,self.report=nil,nil end
  if report and report.canClear and first:find("You have nothing",1,true)==1 then
    self.report=nil
    if promptRoom and promptRoom~=report.room then return end
    part={at=report.at,room=report.room,text=first,lines=1,empty=true}
  elseif isClaim or isPickup or first:sub(1,#prefix)==prefix then
    if not isClaim and not isPickup then report,self.report=nil,nil end
    if report then report.canClear=false end
    local room,shop=location(self.adapter)
    if isPickup and ((promptRoom and promptRoom~=room) or (report and report.room~=room)) then return end
    part={at=now,room=room,shop=shop,lines=1,text=first,claim=isClaim,pickup=isPickup,report=report}
  elseif part and now-part.at<=3 and part.lines<5 and line~="" and first==line then
    part.text=part.text.." "..line
    part.lines=part.lines+1
  else
    if line~="" then self.report=nil end
    return
  end
  if part.empty then
    if part.text~=emptyShop then
      if emptyShop:sub(1,#part.text+1)==part.text.." " then self.partial=part end
      return
    end
    if location(self.adapter)~=part.room then return end
    if self.retryRead then
      self.clearedRooms=self.clearedRooms or {}
      self.clearedRooms[part.room]=true
    end
    if not clearRoom(self.orders,part.room) then return end
    self.nextDue=#self.orders>0 and 0 or nil
    save(self)
    return true
  end
  if #part.text>384 or part.text:find('[<>":!?]') then return end
  if part.pickup then
    if not part.text:match("%.$") then self.partial=part;return end
    return pickup(self,part)
  end
  local parse=part.claim and claim or receipt
  local name,seconds,fee=parse(part.text)
  if not name then
    if not part.text:match("%.$") or part.text:match(" to repair it%.$") then self.partial=part end
    return
  end
  local observed=self.clock:now(part.at)
  local due=(observed or part.at)+seconds
  local order=part.claim and matchingOrder(self.orders,name,part,due)
  if not order then
    if #self.orders>=MAX_ORDERS then return end
    order={name=name,room=part.room,shop=part.shop,fee=fee,claimOnly=part.claim}
    if fee then
      local h,key=self.history,name:lower()
      h.count,h.spent=h.count+1,h.spent+fee
      if not h.items[key] and h.distinct<128 then h.items[key]=0; h.distinct=h.distinct+1 end
      if h.items[key] then h.items[key]=h.items[key]+1 end
    end
    appendOrder(self.orders,order)
  else
    if part.room==0 then part.room=order.room end
    if part.shop=="" then part.shop=order.shop end
  end
  if part.claim and part.report then part.report.used[order]=true end
  if order.due==due and order.pending==(not observed) and order.room==part.room and order.shop==part.shop then return end
  order.room,order.shop=part.room,part.shop
  order.due,order.pending=due,not observed
  table.sort(self.orders,sooner)
  self.nextDue=0
  self:tick()
  save(self)
  return true,fee~=nil,order
end

-- Inventory refreshes never remove orders. Only the matching shop
-- confirmation or a manual pickup can dismiss a reminder.
function Repairs:has(order)
  for _,o in ipairs(self.orders) do if o==order then return true end end
  return false
end
function Repairs:charge(order,hunt)
  if not self:has(order) or order.charged or not order.fee or order.fee<=0 or not hunt or not hunt.running then return false end
  local before=hunt.spent
  hunt:transaction("buy",0,order.fee,order.room or 0)
  if hunt.spent==before then return false end
  order.charged=true
  save(self)
  return true
end
function Repairs:collected(order)
  for i,o in ipairs(self.orders) do
    if o==order and o.ready then return removeOrder(self,i) end
  end
  return false
end
return Repairs
