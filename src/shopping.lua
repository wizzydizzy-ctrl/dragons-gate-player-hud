-- One controller per confirmed character. Only structured purchases and totals
-- can leave memory. No game commands, timers or raw command history live here.
local Storage=require("character_storage")
local Parser=require("shop_parser")
local Shopping={}
Shopping.__index=Shopping
local function clean(value,limit)
  if type(value)~="string" or #value>limit or value:find("[%c<>]") then return "" end
  return value:match("^%s*(.-)%s*$")
end
local function key(name)
  return clean(name,128):lower():gsub("%s+"," "):gsub("^an? ",""):gsub("^the ","")
end
local function totals() return Storage.emptyShopping().totals end
local function add(t,row)
  local item=t[row.kind]
  item.count=item.count+row.quantity
  if row.silver==nil then item.unknown=item.unknown+row.quantity
  else
    item.silver=item.silver+row.silver
    item.gold=item.gold+row.gold
  end
end
local function push(t,row,n)
  if #t>=n then table.remove(t,1) end
  t[#t+1]=row
end
local function record(row)
  return {kind=row.kind,name=row.name,quantity=row.quantity,gold=row.gold,silver=row.silver}
end
local function known(value)
  return type(value)=="number" and value>=0 and value<=999999999999 and value%1==0
end
local function receipt(v)
  local copy={time=v.time,room=v.room,shop=v.shop,area=v.area,rows={}}
  for _,row in ipairs(v.rows) do copy.rows[#copy.rows+1]=record(row) end
  return copy
end
local function textMoney(g,s)
  if g==0 then return s.."sp" end
  return g.."gp"..(s>0 and (" "..s.."sp") or "")
end
Shopping.money=textMoney

function Shopping.new(insights,notify)
  local run=insights.run
  local self=setmetatable({clock=insights.clock,owner=insights,run=run,
    notify=notify,parser=Parser.new()},Shopping)
  if not run.shopping then
    run.shopping={totals=totals(),wanted={},recent={},room=0,shop="",area=""}
  end
  self.s=run.shopping
  if self.s.enabled~=insights.enabled then self:syncSaving() end
  return self
end
function Shopping:live()
  return self.owner.running and self.owner.run==self.run and self.run.lease==self.owner.lease
end
-- Reattach session receipts to their serialized counterparts when character
-- history is re-enabled. Two identical purchases during one second are legal.
local function sameVisit(a,b)
  if a.time~=b.time or a.room~=b.room or a.area~=b.area or a.shop~=b.shop or #a.rows~=#b.rows then return false end
  for i,x in ipairs(a.rows) do
    local y=b.rows[i]
    if x.kind~=y.kind or x.name~=y.name or x.gold~=y.gold or x.silver~=y.silver or x.quantity~=y.quantity then return false end
  end
  return true
end
function Shopping:syncSaving()
  local s=self.s
  if s.visit then s.visit.keep=false end
  if not self.owner.enabled and s.dirty and s.saved then
    -- A failed final write must not enable background saving during opt-out.
    -- Retain it only in this session, and retry only on explicit re-enable.
    s.unsaved={data=s.saved,expected=s.expected,error=s.error}
  end
  s.enabled=self.owner.enabled
  s.saved,s.expected,s.error,s.dirty=nil,nil,nil,false
  if s.enabled then
    local data,bytes=self.owner.store:loadShopping(self.run.key)
    if data then
      if s.unsaved then
        if s.unsaved.expected~=bytes then
          s.error="Saved shopping history changed. Previous unsaved totals remain in this session."
          return
        end
        data,s.dirty,s.error=s.unsaved.data,true,s.unsaved.error
        s.unsaved=nil
      end
      s.saved,s.expected=data,bytes
      local pos=#data.visits
      for i=#s.recent,1,-1 do
        local v=s.recent[i]
        if v.saved and pos>0 and sameVisit(v,data.visits[pos]) then
          v.saved=data.visits[pos]
          pos=pos-1
        end
      end
    else s.error=bytes end
  end
end
function Shopping:checkpoint()
  local s=self.s
  if not self:live() or not s.dirty or not s.saved or not self.owner.enabled then return true end
  local bytes,err=self.owner.store:saveShopping(self.run.key,s.saved,s.expected)
  if not bytes then
    if s.error~=err then self.notify("Shopping history could not be saved. Changes may be lost on logout.") end
    s.error=err
    return nil,err
  end
  s.error,s.expected,s.dirty=nil,bytes,false
  return true
end
function Shopping:history(enabled)
  local s=self.s
  if not self:live() or not s.saved then return nil,s.error or "Turn on character history first." end
  if not enabled and s.visit then s.visit.keep=false end
  s.saved.history=enabled==true
  if not s.saved.history then
    s.saved.visits={}
    for _,v in ipairs(s.recent) do v.saved=nil end
  end
  s.dirty=true
  local ok,err=self:checkpoint()
  if not ok and enabled then s.saved.history=false end
  return ok,err
end
function Shopping:location(info,area)
  if not self:live() or type(info)~="table" then return end
  local room=tonumber(info.num)
  if not known(room) or room<1 or room>2147483647 then return end
  local s=self.s
  if s.room~=room then
    if s.room~=0 then self:close() end
    s.room,s.shop,s.area=room,"",""
  end
  local title=clean(info.name,96)
  if title~="" then s.shop=title end
  if area or s.area=="" then s.area=clean(tostring(area or info.area or ""),96) end
  if s.visit then s.visit.room,s.visit.shop,s.visit.area=s.room,s.shop,s.area end
end

-- The ledger can have unanswered requests without a purchase or a receipt.
function Shopping:requested(rune)
  if not self:live() then return end
  self.parser=Parser.new()
  local s=self.s
  if not s.batch then s.batch={requested=0,confirmed=0,refused=0,pending={},results={}} end
  local b=s.batch
  b.requested=b.requested+1
  local name=key(rune)
  if not name:match("^[a-z][a-z' %-]*$") or #name>80 then name="" end
  local item={name=name,result="Unanswered",time=self.clock()}
  if self.runeLearning then item.context=self.runeLearning:context() end
  push(b.pending,item,256)
  push(b.results,item,256)
  s.last=self.clock()
end
function Shopping:outgoing(command)
  if not self:live() or type(command)~="string" or command=="" then return end
  local p=self.parser
  if (p.payment or (p.partial and p.partial:match("^The RuneMage "))) and not p.gap then
    if not p.sent and command=="info runespell" then p.sent=1; return end
    if p.sent==1 and command=="info magic" then p.sent=2; return end
  end
  if p.partial or p.payment then self.parser=Parser.new() end
  local rune=command:lower():match("^%s*shop%s+renew%s+(.+)$")
  if rune then self:requested(rune)
  elseif self.s.batch then
    -- After interleaving, only a named confirmation can identify an old reply.
    for _,item in ipairs(self.s.batch.pending) do item.ambiguous=true end
  end
end
local function settle(s,event,now)
  local b=s.batch
  if not b then return end
  local name=key(event.name)
  local found
  for i,item in ipairs(b.pending) do
    if now>=item.time and now-item.time<=30 then
      if name~="" and item.name==name then found=i; break end
      if name=="" and not item.ambiguous and #b.pending==1 then found=i end
    end
  end
  if not found then return end
  local item=table.remove(b.pending,found)
  if event.kind=="renew" then
    b.confirmed=b.confirmed+1; item.result="Confirmed"
  else
    b.refused=b.refused+1; item.result="Refused"
  end
  s.last=now
  return item.name,item.context
end

local function samePrice(a,b)
  if a.kind~=b.kind or a.name~=b.name then return false end
  if not a.gold or not b.gold then return a.gold==b.gold end
  return a.gold*b.quantity==b.gold*a.quantity and a.silver*b.quantity==b.silver*a.quantity
end
function Shopping:onEvent(event)
  if not self:live() or not event then return end
  local s,now=self.s,self.clock()
  local kind=event.kind
  local name=clean(event.name,128)
  if kind=="refusal" and not event.renewal then return end
  if kind=="refusal" or kind=="renew" then
    local matched,context=settle(s,event,now)
    if kind=="refusal" then return "refusal" end
    if not matched then return end
    if self.runeLearning then self.runeLearning:confirmed(matched,context) end
    if name=="" then name=matched end
  elseif kind~="buy" and kind~="sell" then return end
  if name=="" then name=kind=="renew" and "Rune" or "Item" end
  local row={kind=kind,name=name,quantity=event.quantity or 1}
  if not known(row.quantity) or row.quantity<1 or row.quantity>999999 then return end
  if event.gold~=nil or event.silver~=nil then
    row.gold,row.silver=event.gold or 0,event.silver or 0
    if not known(row.gold) or not known(row.silver) then return end
  end
  if not s.visit then
    s.visit={time=now,room=s.room,area=s.area,shop=s.shop,rows={},totals=totals(),
      keep=s.saved and s.saved.history}
  end
  s.last=now
  local v=s.visit
  add(v.totals,row); add(s.totals,row)
  if s.saved then add(s.saved.totals,row); s.dirty=true end
  if kind=="buy" then s.wanted[key(name)]=nil end
  local previous=v.rows[#v.rows]
  if previous and samePrice(previous,row) and previous.quantity+row.quantity<=999999 then
    previous.quantity=previous.quantity+row.quantity
    if row.gold then previous.gold=previous.gold+row.gold; previous.silver=previous.silver+row.silver end
  elseif #v.rows<64 then v.rows[#v.rows+1]=row
  else v.overflow=true end
  if s.budget and not v.warned then
    local unit=s.budget.unit
    if v.totals.buy[unit]+v.totals.renew[unit]>=s.budget.amount then
      v.warned=true
      self.notify("Visit budget reached ("..s.budget.amount..(unit=="gold" and "gp" or "sp")..").")
    end
  end
  return kind,row.gold,row.silver
end
function Shopping:feed(line)
  if self:live() then
    if self.parser.sent==1 then self.parser=Parser.new() end
    return self:onEvent(self.parser:feed(line))
  end
end
function Shopping:tick()
  local last=self.s.last
  if last and self.clock()-last>=120 then return self:close() end
end
function Shopping:close()
  if not self:live() then return end
  local s=self.s
  local v,b=s.visit,s.batch
  s.visit,s.batch,s.last=nil,nil,nil
  self.parser=Parser.new()
  if not v and not b then return self:checkpoint() end
  s.lastBatch=not v and b or nil
  local parts={}
  if v then
    v.batch=b
    push(s.recent,v,30)
    if v.keep and s.saved and s.saved.history and not v.overflow then
      local saved=receipt(v)
      push(s.saved.visits,saved,30); s.dirty=true
      v.saved=saved
    end
    local t=v.totals
    if t.buy.count+t.renew.count>t.buy.unknown+t.renew.unknown then
      parts[#parts+1]="Paid "..textMoney(t.buy.gold+t.renew.gold,t.buy.silver+t.renew.silver)
    end
    if t.sell.count>t.sell.unknown then parts[#parts+1]="Received "..textMoney(t.sell.gold,t.sell.silver) end
    local unknown=t.buy.unknown+t.renew.unknown+t.sell.unknown
    if unknown>0 then parts[#parts+1]=unknown.." unpriced" end
  end
  if b then
    parts[#parts+1]=b.confirmed.."/"..b.requested.." renewals confirmed, "..b.refused.." refused, "
      ..(b.requested-b.confirmed-b.refused).." unanswered"
  end
  self.notify(table.concat(parts," · ")..". See dghud shop.")
  return self:checkpoint()
end

-- Newest first. A just-saved visit is present in both lists until logout.
local function visits(s)
  local list,seen={},{}
  if s.visit then list[1]=s.visit end
  for i=#s.recent,1,-1 do
    local v=s.recent[i]
    list[#list+1]=v
    if v.saved then seen[v.saved]=true end
  end
  local saved=s.saved and s.saved.visits or {}
  for i=#saved,1,-1 do if not seen[saved[i]] then list[#list+1]=saved[i] end end
  return list
end
function Shopping:forget(visit)
  if not self:live() then return nil,"Enter the world first." end
  local s=self.s
  if not visit then
    if not s.saved then return nil,s.error or "Enable character history to clear saved shopping totals." end
    s.saved=Storage.emptyShopping()
    s.recent,s.lastBatch,s.totals,s.visit,s.batch,s.last={},nil,totals(),nil,nil,nil
    s.wanted,s.query,s.budget={},nil,nil
    self.parser=Parser.new()
  else
    if visit==s.visit then return nil,"Close this visit first." end
    if visit.saved and not s.saved then return nil,"Enable character history to forget this saved receipt." end
    local function drop(t,target)
      for i,v in ipairs(t) do if v==target then table.remove(t,i); return true end end
    end
    local removed=drop(s.recent,visit)
    if not s.saved or not drop(s.saved.visits,visit.saved or visit) then
      if removed then return true end
      return nil,"That receipt is no longer available."
    end
  end
  s.dirty=true
  return self:checkpoint()
end

function Shopping:command(action,argument)
  if not self:live() then return nil,"Enter the world first." end
  local s=self.s
  local arg=clean(argument,128)
  if action=="budget" then
    if arg=="off" then s.budget=nil; return true end
    local n,coin=arg:lower():match("^(%d+)%s*([gs]p)$")
    n=tonumber(n)
    if not known(n) or n<1 then return nil,"Use dghud shop budget 500sp, 5gp or off." end
    s.budget={amount=n,unit=coin=="gp" and "gold" or "silver"}
  elseif action=="want" or action=="remove" or action=="find" then
    local item=key(arg)
    if #item<1 or not item:find("%a") then return nil,"Enter an item name." end
    if action=="find" then s.query=item; return true end
    local count=0
    for _ in pairs(s.wanted) do count=count+1 end
    if action=="remove" then s.wanted[item]=nil
    elseif count>=32 then return nil,"Shopping list full. Remove an item first."
    else s.wanted[item]=arg end
  elseif action=="clear" and arg=="confirm" then return self:forget()
  elseif action=="clear" then return nil,"Clear shopping history for this character with dghud shop clear confirm."
  elseif action~="" then return nil,"Use dghud shop, find, want, remove, budget or clear." end
  s.query=nil
  return true
end

local function prices(list,query)
  local result,seen={},{}
  for _,v in ipairs(list) do
    for i=#v.rows,1,-1 do
      local row=v.rows[i]
      local name=key(row.name)
      if row.kind=="buy" and row.silver~=nil and name:find(query,1,true) then
        local id=v.room.."|"..v.shop.."|"..name
        if not seen[id] then
          seen[id]=true
          result[#result+1]={visit=v,item=row}
          if #result>=50 then return result end
        end
      end
    end
  end
  return result
end
function Shopping:report()
  if not self:live() then return end
  local s=self.s
  local list=visits(s)
  local wanted={}
  for _,name in pairs(s.wanted) do wanted[#wanted+1]=name end
  table.sort(wanted)
  local b=s.batch or (not s.visit and (s.lastBatch or (list[1] and list[1].batch)))
  return {visits=list,current=s.visit,batch=b,open=s.visit~=nil or s.batch~=nil,
    totals=s.totals,lifetime=s.saved and s.saved.totals,history=s.saved and s.saved.history,
    error=s.error,budget=s.budget,wanted=wanted,query=s.query,
    prices=s.query and prices(list,s.query) or nil}
end
return Shopping
