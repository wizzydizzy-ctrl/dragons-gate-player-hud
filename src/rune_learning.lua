-- A remaining count alone is never proof of a maximum. Associate a shop
-- receipt with its request, then use only a report begun after that receipt.
local Limits=require("rune_limits")
local Storage=require("character_storage")
local Runes=require("rune_variables")
local Learning={}; Learning.__index=Learning

function Learning.new(hud,store)
  return setmetatable({hud=hud,store=store or Limits.new(),generation=0,unverified={}},Learning)
end

function Learning:identity()
  local h=self.hud
  if not h.character_entry_started or not h.insight_identity then return end
  local data=h.adapter:getGMCP()
  local status=data and data.Char and data.Char.Status
  local first=Storage.key(status and status.name)
  local class=Storage.key(status and status.class)
  -- Dragons have no profession. Only a confirmed Dragon may use this
  -- fallback, never a missing class on an ordinary character during login.
  if not class and Storage.key(status and status.race)=="dragon" then class="dragon" end
  if not first or not class or first~=h.insight_identity:lower() then return end
  return first..":"..class,first,class
end

function Learning:stored()
  local owner,first,class=self:identity()
  if not owner then return end
  if owner~=self.owner then
    local values=self.store:load(first,class)
    if not values then return end
    self.owner,self.values=owner,values
  end
  return self.values,owner
end

-- A failed update may have left a higher, stale maximum on disk. Omit
-- the affected runes until another confirmed transaction verifies them.
function Learning:limits()
  local values,owner=self:stored()
  local blocked=self.unverified[owner]
  if not values or not blocked then return values,owner end
  local safe={}
  for name,n in pairs(values) do if not blocked[name] then safe[name]=n end end
  return safe,owner
end

function Learning:reset()
  self.generation=self.generation+1
  self.pending,self.owner,self.values,self.implants=nil,nil,nil,nil
end

function Learning:context()
  local owner=self:identity()
  if owner then return {owner=owner,generation=self.generation} end
end

-- Between the shop and the read a cast (including a custom spell shortcut)
-- could consume weaves. Discard that sample without cancelling any purchases.
local safe={shop=true,info=true,look=true,l=true,skill=true,skills=true,
  tac=true,inventory=true,inv=true,delay=true,stat=true,status=true,time=true,who=true}
function Learning:outgoing(command)
  local verb=type(command)=="string" and command:lower():match("^%s*(%S+)")
  local rune=verb=="shop" and command:lower():match("^%s*shop%s+implant%s+(.-)%s*$")
  if Runes.validName(rune) then
    local context=self:context()
    if not context then return end
    local now=self.hud.adapter:epoch()
    self.implants=self.implants or {}
    for name,item in pairs(self.implants) do
      if now-item.time>30 then self.implants[name]=nil end
    end
    context.time=now
    self.implants[rune]=context
  elseif verb and not safe[verb] then
    self.generation=self.generation+1
    self.pending,self.implants=nil,nil
  end
end

function Learning:implantReceipt(line)
  if not self.implants or type(line)~="string" or #line>512 then return end
  local name=line:gsub("\27%[[%d;]*m",""):match("^%s*The ([A-Za-z %-]+) rune has been implanted as requested%.%s*$")
  local context=name and self.implants[name:lower()]
  if not context then return end
  self.implants[name:lower()]=nil
  if not next(self.implants) then self.implants=nil end
  local elapsed=self.hud.adapter:epoch()-context.time
  if elapsed>=0 and elapsed<=30 then self:confirmed(name,context) end
end

function Learning:valid(check)
  return check and check.generation==self.generation and check.owner==self:identity()
end

function Learning:confirmed(name,context)
  if not Runes.validName(name) or not self:valid(context) then return end
  if not self:valid(self.pending) then
    self.pending={owner=context.owner,generation=context.generation,names={}}
  end
  self.pending.names[name:lower()]=true
  self.pending.last=self.hud.adapter:epoch()
end

-- Claim each receipt once. An ordinary fresh self report can serve as the
-- verification read, without hiding player-issued commands or their replies.
function Learning:take()
  local check=self.pending
  self.pending=nil
  if self:valid(check) then
    local age=self.hud.adapter:epoch()-check.last
    if age>=0 and age<=15 then return check end
  end
end

function Learning:tick()
  local check,h=self.pending,self.hud
  if not check then return end
  local age=h.adapter:epoch()-check.last
  if not self:valid(check) or age>15 or age<0 then self.pending=nil; return end
  local quiet=h.quiet_refresh
  if age<1 or not quiet or quiet.loginPending or quiet:busy() then return end
  local queued=quiet.pending and quiet.pending["info magick"]
  if queued and queued.renewal then return end
  if h.adapter.isCharacterActive and not h.adapter:isCharacterActive() then return end
  quiet:request(false,false,false,true)
end

function Learning:observe(check,report)
  if not self:valid(check) or not report or type(report.items)~="table" then return end
  local owner,first,class=self:identity()
  local values=self:stored()
  local updated,changed={},{}
  local blocked=self.unverified[owner] or {}
  for name,count in pairs(values or {}) do updated[name]=count end
  for _,item in ipairs(report.items) do
    if not Runes.validName(item.name) then return end
    local name,n=item.name:lower(),item.remaining
    if check.names[name] and type(n)=="number" and n>=1 and n<=999999 and n%1==0 then
      if updated[name]~=n then
        updated[name]=n
        changed[name]=true
      else blocked[name]=nil end
    end
  end
  if not next(changed) then return end
  if values and self.store:save(first,class,updated) then
    for name in pairs(changed) do blocked[name]=nil end
    self.values=updated
    return true
  end
  for name in pairs(changed) do blocked[name]=true end
  self.unverified[owner]=blocked
  self.owner,self.values=nil,nil
  local adapter=self.hud.adapter
  if adapter.reportQuickAction then adapter:reportQuickAction("Could not save rune maximums. Affected runes will be skipped this session.") end
end
return Learning
