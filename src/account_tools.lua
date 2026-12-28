-- Profile tools only read character observations. No game commands or identity changes.
local Storage=require("character_storage")
local Repairs=require("repairs")
local Tools={}
Tools.__index=Tools
local LIMIT=16384
local modes={off="visual",visual="sound",sound="off"}
local notices="account-notices.tsv"
local function validItem(s)
  return type(s)=="string" and #s<=96 and s:match("^%a[%a%d '%-]*$") and not s:find("  ")
end
local function room(s)
  return type(s)=="string" and #s<=9 and s:match("^[1-9]%d*$")
end
local function encode(key,p)
  local lines={}
  for id,group in pairs(p.groups) do lines[#lines+1]="B\t"..id.."\t"..group.."\n" end
  for name in pairs(p.items) do lines[#lines+1]="I\t"..name.."\n" end
  if p.silver then lines[#lines+1]="S\t"..p.silver.."\n" end
  table.sort(lines)
  local body=table.concat(lines)
  return "DGHUD-Plans-1\t"..Storage.checksum(key.."\n"..body).."\n"..body
end
local function decode(key,bytes)
  local p={groups={},items={}}
  if bytes==false then return p end
  if type(bytes)~="string" or #bytes>LIMIT then return end
  for row in bytes:gmatch("\n([^\n]+)") do
    local id,g=row:match("^B\t(%d+)\t(%d+)$")
    local name=row:match("^I\t(.+)$")
    local silver=row:match("^S\t(%d+)$")
    if room(id) and room(g) then p.groups[id]=g
    elseif validItem(name) then p.items[name]=true
    elseif silver and #silver<=12 then p.silver=tonumber(silver)
    else return end
  end
  if encode(key,p)==bytes then return p end
end
function Tools.new(h)
  local store=h.insights.store
  local bytes=store:readData(notices,16)
  local mode=bytes==false and "off" or bytes
  return setmetatable({h=h,store=store,plans={},orders={},seen={},mode=modes[mode] and mode or "off",
    pref=modes[mode] and bytes or nil,missing=bytes==false,after=h.training_returns:now()},Tools)
end
function Tools:plan(key)
  if not key or Storage.key(key)~=key then return end
  if not self.plans[key] then
    local name=Storage.filename(key,"plans-")
    local bytes=self.store:readData(name,LIMIT)
    local p=decode(key,bytes) or {bad=true,groups={},items={}}
    p.bytes,p.name=bytes,name
    self.plans[key]=p
  end
  return self.plans[key]
end
function Tools:edit(key,action,a,b)
  local p=self:plan(key)
  if not p or p.bad then return nil,"Unable to read saved settings." end
  local changes=decode(key,p.bytes)
  if action=="box" and room(a) and (not b or room(b)) then
    local parts=self.h.sheets:read(key).parts
    local function known(id) return parts["box"..id] or parts["balance"..id] or parts["moves"..id] end
    if not known(a) or b and not known(b) then return nil,"Unknown branch." end
    -- Group membership belongs to just this character. Never combine balances.
    local groups=changes.groups
    if b and b~=a then
      local target=groups[b] or b
      groups[b],groups[a]=target,target
    else groups[a]=nil end
    local members={}
    for id,g in pairs(groups) do
      members[g]=members[g] or {}
      table.insert(members[g],id)
    end
    for _,ids in pairs(members) do
      table.sort(ids)
      for _,id in ipairs(ids) do groups[id]=#ids>1 and ids[1] or nil end
    end
  elseif action=="silver" and type(a)=="string" and #a<=12 and a:match("^%d+$") then
    changes.silver=tonumber(a)>0 and tonumber(a) or nil
  elseif action=="item" and validItem(a) then
    local count=0
    for _ in pairs(changes.items) do count=count+1 end
    if count>=20 and not changes.items[a] then return nil,"Remove an item goal first." end
    changes.items[a]=true
  elseif action=="remove" and changes.items[a] then changes.items[a]=nil
  else return nil,"Use silver 5000 or item leather mail." end
  local bytes=encode(key,changes)
  if #bytes>LIMIT or not self.store:writeData(p.name,p.bytes,bytes,LIMIT) then
    return nil,"Could not save changes. Your previous settings were kept."
  end
  changes.bytes,changes.name=bytes,p.name
  self.plans[key]=changes
  return true
end
function Tools:retry()
  local changed
  if not self.missing and self.pref==nil then
    local bytes=self.store:readData(notices,16)
    if bytes==false or modes[bytes] then
      self.missing,self.pref,self.mode=bytes==false,bytes,bytes or "off"
      self.after=self:now()
      changed=true
    end
  end
  for key,value in pairs(self.orders) do
    if value==false then self.orders[key]=nil;changed=true end
  end
  for key,plan in pairs(self.plans) do
    if plan.bad and plan.bytes==nil then self.plans[key]=nil;changed=true end
  end
  return changed
end

function Tools:cycle()
  self:retry()
  local nextMode=modes[self.mode]
  local expected=self.pref
  if self.missing then expected=false end
  if expected==nil or not self.store:writeData(notices,expected,nextMode,16) then return nil,"Alert settings could not be saved." end
  if self.mode=="off" then self.after=self.h.training_returns:now();self.seen={} end
  self.missing,self.pref,self.mode=false,nextMode,nextMode
  return true
end
function Tools:handlesRepairs() return self.mode~="off" end
function Tools:ordersFor(key)
  local h=self.h
  if h.sheets.active and h.sheets.active.key==key then
    self.orders[key]=nil
    return h.repairs.orders,h.repairs.unsaved
  end
  local pending=h.repairs and h.repairs.pendingFor and h.repairs:pendingFor(key)
  if pending then self.orders[key]=nil;return pending,true end
  if self.orders[key]==nil then self.orders[key]=Repairs.saved(self.store,key) or false end
  return self.orders[key] or {},self.orders[key]==false
end
function Tools:now() return self.h.training_returns:now() end
function Tools:tick()
  local h=self.h
  if self.mode=="off" or not h.started or h.quiet_refresh and h.quiet_refresh.active then return end
  local now=self:now()
  if self.checked and now>=self.checked and now-self.checked<1 then return end
  self.checked=now
  local rows=h.roster:report(h.training_returns,h.insight_identity)
  local messages={}
  for id,due in pairs(self.seen) do
    if now-due>86400 then self.after=math.max(self.after,due);self.seen[id]=nil end
  end
  local function check(r,due,what)
    if not due or due>now or due<=self.after then return end
    local id=r.key.."\t"..due.."\t"..what
    if self.seen[id] then return end
    self.seen[id]=due
    messages[#messages+1]=r.name.." · "..what
  end
  -- Warm at most one offline repair file per tick. The selected character's
  -- live orders supersede that cache, including changed pickup estimates.
  local loaded=false
  for _,r in ipairs(rows) do
    check(r,r.due,r.kind=="timeout" and "Timeout ended" or r.kind=="death" and "Death timeout ended" or (r.skill and r.skill~="Training" and r.skill.." training complete" or "Training complete"))
    if r.active or self.orders[r.key]~=nil or not loaded then
      if not r.active and self.orders[r.key]==nil then loaded=true end
      for _,o in ipairs(self:ordersFor(r.key)) do
        if not o.pending then check(r,o.due,"Pickup due · "..o.name) end
      end
    end
  end
  if #messages==0 then return end
  if h.adapter.reportSmartAlert then
    for _,msg in ipairs(messages) do pcall(h.adapter.reportSmartAlert,h.adapter,msg) end
  end
  if self.mode=="sound" and h.chat_sounds then pcall(h.chat_sounds.play,h.chat_sounds,"combat") end
end
function Tools:active(key)
  local h=self.h
  local run=h.insights.run
  return run and run.key==key and h.sheets.active and h.sheets.active.key==key and h.character_entry_started and run or nil
end
function Tools:route(key,place)
  if not self:active(key) then return nil,"Preview is available for the character you are playing." end
  return self.h:shopAction("preview",{room=place.room,shop=place.shop})
end
function Tools:practice(key,name,action)
  if not self:active(key) then return nil,"Open this character to adjust skill goals." end
  return self.h.insights:practiceAction(action,name)
end
function Tools:book(key)
  local run=self:active(key)
  if run then return run.book end
  if not self.h.insights.enabled then return end
  local tmp={key=key,lifetime={}}
  require("practice_records").open(tmp,self.store)
  return tmp.book
end
function Tools:hunts(key)
  if not self.h.insights.enabled then return end
  local run=self:active(key)
  local data=run and run.huntHistory or self.h.insights.history:load(key)
  if data and not data.error then return data.entries end
end
function Tools:visits(key)
  local shop=self.h.shopping
  if self:active(key) and shop and shop:live() then return shop:report().visits end
  if not self.h.insights.enabled then return end
  local saved=self.store:loadShopping(key)
  if not saved then return end
  local out={}
  for i=#saved.visits,1,-1 do out[#out+1]=saved.visits[i] end
  return out
end
return Tools
