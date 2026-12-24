-- Results are anonymous. Only an aimed attack can give the next roll an owner.
local Combat={}
Combat.__index=Combat

local outgoing={
  swing="swing",fire="shot",shoot="shot",throw="shot",attack="attack",
  claw="attack",punch="attack",kick="attack",bite="attack",strike="attack",
  stab="attack",slash="attack",gouge="attack",charge="attack",pounce="attack",
}
local incoming={
  swings=true,hacks=true,smashes=true,lashes=true,snaps=true,scratches=true,
  attacks=true,claws=true,punches=true,kicks=true,bites=true,strikes=true,
  stabs=true,slashes=true,charges=true,pounces=true,shoots=true,fires=true,throws=true,
}
local misses={
  ["misses"]=true,["barely misses"]=true,["misses its target"]=true,
  ["misses by a slim margin"]=true,["goes wild"]=true,["nearly fumbles"]=true,
}
function Combat.missResult(text)
  return misses[text:match("^(.+)[.!]$") or ""]==true
end
local blows={blow=true,gouge=true,kick=true,punch=true,shot=true,slash=true}
Combat.locations={"head","torso","left arm","right arm","left leg","right leg","left rear leg","right rear leg"}
Combat.types={"slash","impact","impale","burn","crushing"}
local parts,types={},{}
for _,name in ipairs(Combat.locations) do parts[name]=true end
for _,name in ipairs(Combat.types) do types[name]=true end

local absorption={all="absorbedFull",["a bit"]="absorbedPartial",some="absorbedPartial",
  ["about half"]="absorbedPartial",most="absorbedPartial",["nearly all"]="absorbedPartial"}
local shields={totally="shieldFull",barely="shieldPartial",partially="shieldPartial",
  ["almost completely"]="shieldPartial"}
local defenses={blocked=true,deflected=true,parried=true,stopped=true}

local function increment(t,key,n)
  t[key]=(t[key] or 0)+(n or 1)
end

-- Reject oversized measurements before number conversion, including inline rolls.
local function measurement(digits)
  if digits and #digits<=6 then return tonumber(digits) end
end

function Combat.new()
  return setmetatable({},Combat)
end

local function opener(s)
  local verb,rest=s:match("^you (%a+) ([%w '%-]+)!$")
  if outgoing[verb] then
    local target=(" "..rest):match(" at (.+)$") or (" "..rest):match(" towards (.+)$")
    if target and target~="you" and target~="yourself" then return outgoing[verb],target end
  end
  local target=s:match("^you try to bite ([%w '%-]+)!$")
  if target then return "attack",target end

  local actor=s:match("^([%w '%-]+) at you!$") or s:match("^([%w '%-]+) towards you!$")
  if actor and not actor:find("^you ") and not actor:find(" depicts ")
      and not actor:find(" says ") and not actor:find(" reads ") and not actor:find(" shows ") then
    for word in actor:gmatch("%a+") do
      if incoming[word] then return "incoming" end
    end
  end
end

local function bridge(s)
  -- Command echoes, roundtime and armor can intervene before the next message.
  return s=="" or s:match("^%[%d+ sec%. delay%]$")
    or s:match("^you get a bonus of %d+ or because you are focusing your blows!$")
    or s=="you are startled out of your rest!" or s=="you are knocked back!"
    or s=="you stumble and fall down!" or s:match("^you now feel prepared to train further in [a-z ]+%.$")
    or (#s<=48 and s:match("^[a-z][a-z%d ]*$"))
end

local function amount(s)
  local subject,digits,dtype=s:match("^([%w '%-]+) takes (%d+) points? of ([a-z %-]+) damage[.!]$")
  if not digits then subject,digits=s:match("^([%w '%-]+) takes (%d+) points? of damage[.!]$") end
  return subject,measurement(digits),dtype
end

local function record(e,inbound,n,alreadyHit,part,dtype)
  local hit=inbound and "takenHits" or "hits"
  if not alreadyHit then increment(e,hit) end
  if not n then return end
  increment(e,inbound and "takenDamage" or "damage",n)
  increment(e,inbound and "takenAmounts" or "damagingHits")
  local peak=inbound and "takenPeak" or "peakDamage"
  e[peak]=math.max(e[peak] or 0,n)
  if inbound then
    e.locations=e.locations or {}
    increment(e.locations,part,n)
    if types[dtype] then
      e.types=e.types or {}
      increment(e.types,dtype,n)
    end
  end
end

local function consume(self,s,e,bundle)
  local kind,target=opener(s)
  if kind then
    self.pending={kind=kind,target=target,left=10}
    return
  end
  local a=self.pending
  local armor,absorbed=s:match("^your ([%w '%-]+) absorbs ([a-z ]+) of the damage[.!]$")
  if absorbed and not armor:find("'s ",1,true) and (absorption[absorbed] or absorbed=="none") then
    if absorption[absorbed] then increment(e,absorption[absorbed]) end
    return bundle,true
  end
  if bridge(s) then return end
  self.pending=nil
  local subject,n,dtype=amount(s)
  if n then
    local part=subject:match("^your ([a-z ]+)$")
    if parts[part] then
      -- Personal amounts are authoritative even if their opener was lost.
      -- Only an unresolved incoming opener can also establish a new hit.
      local inbound=a and a.kind=="incoming"
      local duplicate=inbound and a.inline==n and a.part==part
        and (not dtype or not a.dtype or dtype==a.dtype)
      if not duplicate then
        record(e,true,n,not inbound or a.part,part,dtype)
      end
      return inbound and a or nil,true
    end
    if not a or a.kind=="incoming" then return end
    local owner,limb=subject:match("^(.+)'s ([a-z ]+)$")
    if subject~=a.target and (owner~=a.target or not parts[limb] or a.part and a.part~=limb) then return end
    record(e,false,n,a.part)
    return a
  end

  local roll,result=s:match("^the (%a+) (.+)[.!]$")
  if roll~="attack" and roll~="shot" and roll~="swing" then return end
  -- Successive rolls in one bundle may share an opener, never across lines.
  if not a or a.part then
    a=bundle and {kind=bundle.kind,target=bundle.target}
  end
  local inbound=a and a.kind=="incoming"
  if a and not inbound and roll~=a.kind then return end
  if result=="fumbles" or result=="badly fumbles" then
    if a then increment(e,inbound and "takenFumbles" or "fumbles") end
  elseif misses[result] then
    if a then increment(e,inbound and "takenMisses" or "misses") end
  else
    local digits,dtype=result:match(" for (%d+) points? of ([a-z %-]+) damage$")
    digits=digits or result:match(" for (%d+) damage$") or result:match(" for (%d+) points? of damage$")
    local value=measurement(digits)
    if digits and not value then return end
    if value then result=result:gsub(" for %d+ .+$","") end
    local what,part,tail=result:match("^is an? [a-z %-]+ (%a+) to the ([a-z ]+)(.*)$")
    if not blows[what] or not parts[part] then return end
    if tail~="" and not tail:match("^, but is [a-z ]+ by [%w '%-]+$") then return end
    local degree,action,item=tail:match("^, but is ([a-z ]+) (%a+) by your ([%w '%-]+)$")
    if degree then
      if (a and not inbound) or item:find("'s ",1,true) then return end
      if defenses[action] and shields[degree] and (item=="shield" or item:match(" shield$")) then
        increment(e,shields[degree])
        if not a then return nil,true end
      end
    elseif inbound and tail~="" then return end
    if not a then return end
    if tail:find(" totally ",1,true) then
      increment(e,inbound and "takenMisses" or "misses")
    else
      record(e,inbound,value,false,part,dtype)
      if not value or inbound then
        a.part=part
        a.inline,a.dtype=value,dtype
        a.left=5
        self.pending=a
      end
    end
  end
  return a
end

function Combat:line(raw)
  if type(raw)~="string" or #raw>4096 then self.pending=nil; return end
  local line=raw:gsub("\27%[[%d;]*m",""):gsub("\7",""):lower():gsub("%s+"," ")
    :gsub("^ ",""):gsub(" $",""):gsub("^%[%d+%] %d+/%d+ hp, %d+/%d+ ftg *> *","")
    :gsub("^prompt> *",""):gsub("^> *","")
  local field
  if line=="you must move closer to your opponent's rank to engage in combat." then field="closing"
  elseif line=="you must retreat to that target." then field="retreats"
  elseif line=="you try, but find you don't have enough energy to do that!" then field="noEnergy"
  elseif line:match("^%*%* warning: current fatigue below %d+%%!$") then field="lowFatigue" end
  if field then self.pending=nil; return {[field]=1} end
  if line=="" and raw:find(">",1,true) then self.pending=nil; return end
  if self.pending then
    self.pending.left=self.pending.left-1
    if self.pending.left<0 then self.pending=nil end
  end
  if line:find('["():]') or line:find("^%[") and not line:match("^%[%d+ sec%. delay%]$") then
    self.pending=nil
    return
  end
  if bridge(line) then return end
  if not self.pending and not line:match("^you ") and not line:match("^your ")
      and not line:find(" you!",1,true) and not line:find(" by your ",1,true) then return end
  local e,bundle,hitTarget={},nil,nil
  -- Never scan through a chat or narrative prefix looking for an attack.
  for s in line:gmatch("([^.!]+[.!]?)") do
    s=s:gsub("^ +","")
    local notice
    local before=e.hits
    bundle,notice=consume(self,s,e,bundle)
    if e.hits~=before and bundle then hitTarget=bundle.target end
    if not self.pending and not bundle and not notice then break end
  end
  if next(e) then return e,hitTarget end
end

return Combat
