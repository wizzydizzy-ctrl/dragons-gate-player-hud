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
local blows={blow=true,gouge=true,kick=true,punch=true,shot=true,slash=true}
local parts={head=true,torso=true,["left arm"]=true,["right arm"]=true,
  ["left leg"]=true,["right leg"]=true,["left rear leg"]=true,["right rear leg"]=true}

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
    or s:match("^your [%w '%-]+ absorbs [a-z ]+ of the damage[.!]$")
    or s=="you are startled out of your rest!" or s=="you are knocked back!"
    or s=="you stumble and fall down!" or s:match("^you now feel prepared to train further in [a-z ]+%.$")
    or (#s<=48 and s:match("^[a-z][a-z%d ]*$"))
end

local function amount(s,attack)
  local subject,n=s:match("^([%w '%-]+) takes (%d+) points? of [a-z %-]+ damage[.!]$")
  if not n then subject,n=s:match("^([%w '%-]+) takes (%d+) points? of damage[.!]$") end
  if not n then return end
  local owner,part=subject:match("^(.+)'s ([a-z ]+)$")
  if attack.kind=="incoming" then
    part=subject:match("^your ([a-z ]+)$")
    if not parts[part] then return end
  elseif subject~=attack.target and (owner~=attack.target or not parts[part]) then
    return
  end
  if not attack.part or attack.part==part or subject==attack.target then return tonumber(n) end
end

local function record(e,inbound,n,alreadyHit)
  local hit=inbound and "takenHits" or "hits"
  local damage=inbound and "takenDamage" or "damage"
  local amounts=inbound and "takenAmounts" or "damagingHits"
  if not alreadyHit then e[hit]=(e[hit] or 0)+1 end
  if n then
    e[damage]=(e[damage] or 0)+n
    e[amounts]=(e[amounts] or 0)+1
  end
end

local function consume(self,s,e,bundle)
  local kind,target=opener(s)
  if kind then
    self.pending={kind=kind,target=target,left=10}
    return
  end
  local a=self.pending
  if not a and bundle and s:match("^the %a+ ") then a=bundle end
  if not a then return end
  if bridge(s) then return end
  local inbound=a.kind=="incoming"
  local n=self.pending and amount(s,a)
  self.pending=nil
  if n then
    record(e,inbound,n,a.part)
    return a
  end
  local roll,result=s:match("^the (%a+) (.+)[.!]$")
  if roll~="attack" and roll~="shot" and roll~="swing" then return end
  -- Successive rolls in one bundle may share an opener, never across lines.
  if a.part and a~=bundle then return end
  if not inbound and roll~=a.kind then return end
  if result=="fumbles" or result=="badly fumbles" then
    if not inbound then e.fumbles=(e.fumbles or 0)+1 end
  elseif misses[result] then
    local key=inbound and "takenMisses" or "misses"
    e[key]=(e[key] or 0)+1
  else
    local value=result:match(" for (%d+) damage$") or result:match(" for (%d+) points? of damage$")
      or result:match(" for (%d+) points? of [a-z %-]+ damage$")
    if value then result=result:gsub(" for %d+ .+$","") end
    local what,part,tail=result:match("^is an? [a-z %-]+ (%a+) to the ([a-z ]+)(.*)$")
    if not blows[what] or not parts[part] then return end
    if tail~="" and not tail:match("^, but is [a-z ]+ by [%w '%-]+$") then return end
    if tail:find(" by your ",1,true) and not inbound then return end
    if tail:find(" totally ",1,true) then
      local key=inbound and "takenMisses" or "misses"
      e[key]=(e[key] or 0)+1
    else
      record(e,inbound,tonumber(value))
      if not value then
        a.part=part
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
  if not self.pending and not line:match("^you ") and not line:find(" you!",1,true) then return end
  local e,bundle={},nil
  -- Never scan through a chat or narrative prefix looking for an attack.
  for s in line:gmatch("([^.!]+[.!]?)") do
    s=s:gsub("^ +","")
    bundle=consume(self,s,e,bundle)
    if not self.pending and not bundle then break end
  end
  if next(e) then return e end
end

return Combat
