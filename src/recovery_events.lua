-- Personal recovery only. Keep a bounded wait for a treatment result, never
-- a character name, wound list or HP reading.
local Recovery={}
Recovery.__index=Recovery

local tend="you tend your wounds."
local outcomes={
  ["you feel a little better."]="aidSuccess",
  ["the bandage you applied comes loose and falls off."]="aidFailures",
  ["your first aid teacher would be most disappointed."]="aidFailures",
  ["you're not certain if that helped or hurt."]="aidFailures",
  ["you drop your bandages and have to start again."]="aidFailures",
  ["more bandages down the drain..."]="aidFailures",
  ["you don't think you succeeded in treating the injury."]="aidFailures",
  ["you were unable to find the source of the injury."]="aidFailures",
}

local prayer="you place your hands upon your chest and pray for a moment."
local deity="you feel the healing power of your deity channel through you!"
local better="you suddenly feel better."
local rejected={
  ["target is not injured."]=true,
  ["target must be sitting or lying upon the ground to be healed."]=true,
  ["your order does not have the ability to lay on hands. try treat or pray heal instead."]=true,
}
local restores={
  ["you are granted restored health and vitality!"]=true,
  ["you are healed and restored to full vitality!"]=true,
  ["you feel healthier!"]=true,
  ["you feel healthier."]=true,
}

function Recovery.new()
  return setmetatable({},Recovery)
end

local function echo(s)
  return s=="" or s=="q c" or s=="stand" or s=="look" or s=="treat"
    or s:match("^treat [%a'%-]+$") or s:match("^%[%d+ sec%. delay%]$")
end

-- Only an explicit HP unit and direction can supply an amount.
local function points(s)
  local who,n,unit=s:match("^(.+) for (%d+) ([a-z ]+)[.!]$")
  if not n or (unit~="hp" and unit~="hit points" and unit~="hit point") then return nil end
  n=tonumber(n)
  if n<=0 or n>999999 then return nil end
  if who=="you heal yourself" then
    return {healingDone=n,doneAmounts=1,healingReceived=n,receivedAmounts=1,restored=1}
  elseif who=="you are healed" or who:match("^%a[%a'%-]* heals you$") then
    return {healingReceived=n,receivedAmounts=1,restored=1}
  elseif who:match("^you heal %a[%a'%-]*$") and who~="you heal you" then
    return {healingDone=n,doneAmounts=1}
  end
  return nil
end

-- Only use a recent self-directed command for a refusal that precedes
-- the prayer. Queued commands and aliases are not themselves attempts.
function Recovery:outgoing(command,key,t)
  if type(command)~="string" or not t then return end
  local target=command:lower():match("^%s*lay%s+hands%s+on%s+([%a'%-]+)%s*$")
  if target then
    self.request=(target=="self" or target=="me" or key:sub(1,#target)==target) and t or nil
  end
end

local function finish(self,kind,t)
  self.wounds={kind=kind,at=t,left=12}
  return {[kind.."Success"]=1}
end

local function wound(s)
  return s:match("^an? [a-z %-]+ wound in your [a-z %-]+ is healed%.$")
    or s:match("^the [a-z %-]+ wound in your [a-z %-]+ is healed%.$")
    or s:match("^the [a-z %-]+ across your [a-z %-]+ is healed%.$")
    or s:match("^a[n]? [a-z %-]+ across your [a-z %-]+ is healed%.$")
    or s:match("^the [a-z %-]+ on your [a-z %-]+ is healed%.$")
    or s:match("^a[n]? [a-z %-]+ on your [a-z %-]+ is healed%.$")
end

function Recovery:line(raw,t)
  t=t or os.time()
  if type(raw)~="string" or #raw>4096 then
    self.pending,self.request,self.wounds=nil,nil,nil
    return nil,true
  end
  local s=raw:gsub("\27%[[%d;]*m",""):gsub("\7",""):lower():gsub("%s+"," ")
    :gsub("^ ",""):gsub(" $",""):gsub("^%[%d+%] %d+/%d+ hp, %d+/%d+ ftg *> *","")
    :gsub("^prompt> *",""):gsub("^> *","")
  local w=self.wounds
  if w and t>=w.at and t-w.at<=2 and w.left>0 and wound(s) then
    w.left=w.left-1
    local part=s:match(" your ([a-z %-]+) is healed%.$")
    return {[w.kind.."Wounds"]=1},nil,part
  end
  self.wounds=nil
  if self.request and (t<self.request or t-self.request>3) then self.request=nil end
  local p=self.pending
  self.pending=nil
  if p and (t<p.at or t-p.at>3) then p=nil end
  if s==tend or s==prayer then
    self.request=nil
    local kind=s==tend and "aid" or "hands"
    self.pending={kind=kind,at=t,left=6}
    return {[kind.."Attempts"]=1}
  end
  if s:sub(1,#tend+1)==tend.." " then
    local outcome=outcomes[s:sub(#tend+2)]
    if outcome then
      if outcome=="aidSuccess" then finish(self,"aid",t) end
      return {aidAttempts=1,[outcome]=1}
    end
  end
  if s:match("^you kneel briefly and place your hands upon .+%.$") then
    self.request=nil
    return nil,true
  end
  if p and p.left>0 and not (s=="" and raw:find(">",1,true)) and
      (echo(s) or s=="healself" or (p.kind=="hands" and (s=="sit" or s:match("^lay hands on [%a'%-]+$")))) then
    p.left=p.left-1
    self.pending=p
    return
  end
  if p and p.kind=="aid" and outcomes[s] then
    if outcomes[s]=="aidSuccess" then return finish(self,"aid",t) end
    return {aidFailures=1}
  end
  if p and p.kind=="hands" then
    if s==deity and not p.channel then p.channel=true; self.pending=p; return end
    -- A successful prayer can mend wounds without restoring any HP.
    if p.channel and wound(s) then
      local event=finish(self,"hands",t)
      event.handsWounds=1
      self.wounds.left=self.wounds.left-1
      return event,nil,s:match(" your ([a-z %-]+) is healed%.$")
    end
    if (p.channel and s==better) or s==deity.." "..better then
      self.request=nil
      return finish(self,"hands",t)
    end
    if rejected[s] or s=="nothing happens." or s:match("^[%a'%-]+ does not require healing%.$") then
      self.request=nil
      return {handsFailures=1}
    end
  end
  if self.request and rejected[s] then
    self.request=nil
    return {handsAttempts=1,handsFailures=1}
  end
  -- The channel line alone can precede "does not require healing".
  if s==deity then return nil,true end
  if s==better or s==deity.." "..better or restores[s] then return {restored=1} end
  if s:match("^you take %d+ points? of .-damage[.!]$") or s=="you die!" or s=="you have died!" then return nil,true end
  if s:find("heal",1,true) then return points(s) end
end

return Recovery
