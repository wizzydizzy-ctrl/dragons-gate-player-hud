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

-- "Your ... knight's shield" is a named piece of gear. Preserve the
-- ownership check for a companion's equipment and other third parties.
local function personalItem(item)
  return not item:find("'s ",1,true)
    or item:match("^[%w %-]+ knight's shield$")~=nil
end

-- Older staff output can interrupt the result with a wrapped use calculation.
-- The result itself doesn't say how much was blocked. Pair only a personal
-- defense with its immediately following percentage, never a standalone roll.
local function legacyDefense(self,line,t)
  local old=self.legacy
  self.legacy=nil
  if old and old.left>0 and (not t or not old.at or (t>=old.at and t-old.at<=3)) then
    local percent=line:match("^%[dodge: %d+%% %(%a+%), parry: %d+%% %(yes%) blocked: (%d+)%%%]$")
    local n=tonumber(percent)
    if n and n>0 and n<=100 then
      return {shieldHits=1,[n==100 and "shieldFull" or "shieldPartial"]=1}
    end
    if line:match("^%[new use calc : att or %d+ targ dr ") or line:match("^%d+%]$")
        or line:match("^use %d+%]$") or line:match("^use %d+ new use %d+%]$") then
      old.left=old.left-1
      self.legacy=old
      return
    end
  end
  local roll,what,part,action,item=line:match(
    "^the (%a+) is an? [a-z %-]+ (%a+) to the ([a-z ]+), but (%a+) by your ([%w '%-]+)%[new use calc : att or %d+ targ dr ")
  if roll~="swing" and roll~="attack" and roll~="shot" then return end
  local gear=item:match("([^ ]+)$")
  if blows[what] and parts[part] and defenses[action] and personalItem(item)
      and (gear=="shield" or gear=="buckler") then
    self.legacy={left=4,at=t}
  end
end

local function increment(t,key,n)
  t[key]=(t[key] or 0)+(n or 1)
end

-- Reject oversized measurements before number conversion, including inline rolls.
local function measurement(digits)
  if digits and #digits<=6 then return tonumber(digits) end
end

-- Only the two bounded summaries survive a package handoff. Never transfer a
-- pending result, a clock baseline or a GMCP reading.
function Combat.new(previous,reset)
  return setmetatable({session=previous and previous.session or {},
    interval=not reset and previous and previous.interval or {}},Combat)
end

function Combat:weapons(scope)
  local rows={}
  for name,stats in pairs(self[scope]) do
    local row={name=name}
    for key,n in pairs(stats) do row[key]=n end
    rows[#rows+1]=row
  end
  table.sort(rows,function(a,b) return a.name<b.name end)
  return rows
end

local function tally(a,key,n)
  increment(a.session,key,n)
  increment(a.interval,key,n)
end

function Combat:interrupt(breakTiming)
  self.reading=nil
  if self.attack then
    self.attack.before,self.attack.drop=nil,nil
    if breakTiming then self.attack.at=nil end
  end
end

-- GMCP supplies no cause. Count at most one observed drop bracketing a
-- confirmed action, even if its packet arrives before the result text.
local function sample(a)
  if a.drop and a.session then
    tally(a,"fatigue",a.drop)
    tally(a,"drops")
    a.sampled,a.drop=a.drop,nil
  end
end

function Combat:vitals(v,t)
  local n,cap
  if type(v)=="table" then n,cap=tonumber(v.fatigue),tonumber(v.fatigue_max) end
  if not t or not n or not cap or n%1~=0 or cap%1~=0 or n<0 or n>cap or cap<1 or cap>999999 then
    self:interrupt()
    return
  end
  local a=self.attack
  local before=a and a.before
  if before then
    if t<a.at or t-a.at>2 or cap~=before.cap or n>before.n then self:interrupt()
    elseif n<before.n then
      a.before,a.drop=nil,before.n-n
      sample(a)
    end
  end
  self.reading={n=n,cap=cap,at=t}
end

local function beginAttack(self,name,t)
  local a=self.attack
  -- Close only a short, same-weapon attack-to-attack interval. A miss uses
  -- time too. A descriptive hit has no measured amount and invalidates it.
  if a and a.session and a.name==name and a.at and t and t-a.at>=1 and t-a.at<=10
      and a.hits==a.measured and not a.fumble then
    tally(a,"seconds",t-a.at)
    tally(a,"timedDamage",a.damage)
    tally(a,"timedHits",a.measured)
  end
  local before=self.reading
  self.attack,self.reading=nil,nil
  if not name or #name>64 then return end
  if not self.session[name] then
    local count=0
    for _ in pairs(self.session) do count=count+1 end
    if count>=32 then return end
  end
  if before and (not t or t<before.at or t-before.at>8) then before=nil end
  self.attack={name=name,at=t,before=before,hits=0,measured=0,damage=0}
end

local function outcome(self,kind,n)
  local a=self.attack
  if not a then return end
  if not a.session then
    self.session[a.name]=self.session[a.name] or {}
    self.interval[a.name]=self.interval[a.name] or {}
    a.session,a.interval=self.session[a.name],self.interval[a.name]
  end
  if kind then tally(a,kind) end
  if kind=="hits" then a.hits=a.hits+1 end
  if n then
    a.measured,a.damage=a.measured+1,a.damage+n
    tally(a,"measured")
    tally(a,"damage",n)
  end
  sample(a)
end

local natural={claw=true,bite=true,punch=true,kick=true}
local function opener(s)
  local verb,rest=s:match("^you (%a+) ([%w '%-]+)!$")
  if outgoing[verb] then
    local target=(" "..rest):match(" at (.+)$") or (" "..rest):match(" towards (.+)$")
    if target and target~="you" and target~="yourself" then
      local name
      if outgoing[verb]=="swing" or outgoing[verb]=="shot" then
        name=rest:match("^your (.-) at ") or rest:match("^your (.-) towards ")
      elseif natural[verb] and rest:match("^at ") then name=verb end
      return outgoing[verb],target,name
    end
  end
  local target=s:match("^you try to bite ([%w '%-]+)!$")
  if target then return "attack",target,"bite" end

  local actor=s:match("^([%w '%-]+) at you!$") or s:match("^([%w '%-]+) towards you!$")
  if actor and not actor:find("^you ") and not actor:find(" depicts ")
      and not actor:find(" says ") and not actor:find(" reads ") and not actor:find(" shows ") then
    if actor:match(" vomits bile$") or actor:match(" grabs$") or actor:match(" breathes a blast of ice$") then
      return "incoming"
    end
    for word in actor:gmatch("%a+") do
      if incoming[word] then return "incoming" end
    end
  end
end

-- Reuse the same ownership rules for scheduling when Insights is disabled.
function Combat.isAttack(line)
  return type(line)=="string" and #line<=4096 and line:sub(-1)=="!" and opener(line:lower())~=nil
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
  if not alreadyHit then
    increment(e,hit)
    if inbound then increment(e,"shieldHits") end
  end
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

local function consume(self,s,e,bundle,t)
  local kind,target,name=opener(s)
  if kind then
    if kind=="incoming" then self:interrupt()
    else
      beginAttack(self,name,t)
      if self.attack then self.attack.opponent=target end
    end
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
  if s:match("^you ") then self:interrupt(true) end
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
    outcome(self,not a.part and "hits" or nil,n)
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
    if a and not inbound and self.attack then self.attack.fumble=true; self:interrupt() end
  elseif misses[result] then
    if a then increment(e,inbound and "takenMisses" or "misses") end
    if a and not inbound then outcome(self,"misses") end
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
      if (a and not inbound) or not personalItem(item) then return end
      local equipment=item:match("([^ ]+)$")
      if defenses[action] and shields[degree] and (equipment=="shield" or equipment=="buckler") then
        local block=shields[degree]
        increment(e,block)
        -- Full blocks are avoided attacks in the normal hit/miss report.
        -- Partial blocks with an opener already count once in record().
        -- An isolated personal shield result also proves contact.
        if block=="shieldFull" or not a then increment(e,"shieldHits") end
        if not a then return nil,true end
      end
    elseif inbound and tail~="" then return end
    if not a then return end
    if tail:find(" totally ",1,true) then
      increment(e,inbound and "takenMisses" or "misses")
      if not inbound then outcome(self,"misses") end
    else
      record(e,inbound,value,false,part,dtype)
      if not inbound then outcome(self,"hits",value) end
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

function Combat:line(raw,t)
  if type(raw)~="string" or #raw>4096 then self.pending,self.legacy=nil,nil; return end
  local line=raw:gsub("\27%[[%d;]*m",""):gsub("\7",""):lower():gsub("%s+"," ")
    :gsub("^ ",""):gsub(" $",""):gsub("^%[%d+%] %d+/%d+ hp, %d+/%d+ ftg *> *","")
    :gsub("^prompt> *",""):gsub("^> *","")
  if self.legacy or line:find("[new use calc",1,true) then
    local defense=legacyDefense(self,line,t)
    if defense then return defense end
  end
  local field
  if line=="you must move closer to your opponent's rank to engage in combat." then
    self.closingAt=tonumber(t)
    field="closing"
  elseif line=="you must advance to that target." then
    -- A failed retreat can immediately follow the original range warning.
    -- Show the new cue, but count that engagement only once.
    local before=self.closingAt
    self.closingAt=nil
    if before and type(t)=="number" and t>=before and t-before<=6 then
      self:interrupt(true);self.pending=nil;return
    end
    field="closing"
  elseif line=="you must retreat to that target." then self.closingAt=nil;field="retreats"
  elseif line=="you try, but find you don't have enough energy to do that!" then field="noEnergy"
  elseif line:match("^%*%* warning: current fatigue below %d+%%!$") then field="lowFatigue" end
  if field then
    if field~="lowFatigue" then self:interrupt(true) end
    self.pending=nil
    return {[field]=1}
  end
  if line=="" and raw:find(">",1,true) then self.pending=nil; return end
  if self.pending then
    self.pending.left=self.pending.left-1
    if self.pending.left<0 then self.pending=nil end
  end
  if line:find('["():]') or line:find("^%[") and not line:match("^%[%d+ sec%. delay%]$") then
    self.pending=nil
    return
  end
  if self.closingAt and (line:match("^you advance ") or line:match("^you retreat ") or opener(line)) then
    self.closingAt=nil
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
    bundle,notice=consume(self,s,e,bundle,t)
    if e.hits~=before and bundle then hitTarget=bundle.target end
    if not self.pending and not bundle and not notice then break end
  end
  if next(e) then return e,hitTarget end
end

-- Show a short cue only on explicit feedback from a personal action.
function Combat.cue(raw)
  if type(raw)~="string" or #raw>512 or not raw:find("You ",1,true) then return end
  local line=raw:gsub("\27%[[%d;]*m",""):gsub("^%[%d+%] %d+/%d+ hp, %d+/%d+ ftg *> *",""):gsub("^%s*>?%s*",""):gsub("%s+$","")
  if line=="You must move closer to your opponent's rank to engage in combat." or line=="You must advance to that target." then return "ADVANCE" end
  if line=="You must retreat to that target." then return "RETREAT" end
  if line=="You try, but find you don't have enough energy to do that!" then return "LOW ENERGY" end
  if line:sub(1,4)=="You " and opener(line:lower()) then return "IN RANGE" end
end

return Combat
