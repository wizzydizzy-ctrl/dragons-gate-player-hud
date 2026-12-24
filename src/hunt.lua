-- One voluntary hunt per character session. Only totals and known creature
-- labels cross a HUD reload. Never infer earnings from the wallet balance.
local Hunt={}
Hunt.__index=Hunt
local fields={"seconds","kills","inferred","practiceTargets","gold","silver","bagGold","bagSilver",
  "loot","hits","misses","takenDamage","deaths","rooms","aidSuccess","handsSuccess"}

local function clearContext(self)
  self.pending,self.recent=nil,nil
  self.bags={}
end

function Hunt.new(previous)
  local self=setmetatable({running=previous and previous.running or false,targets={}},Hunt)
  for _,k in ipairs(fields) do self[k]=previous and previous[k] or 0 end
  if previous then for name,n in pairs(previous.targets) do self.targets[name]=n end end
  clearContext(self)
  return self
end

function Hunt:snapshot()
  local data={running=self.running,targets={}}
  for _,k in ipairs(fields) do data[k]=self[k] end
  for name,n in pairs(self.targets) do data.targets[name]=n end
  return data
end

function Hunt:control(action)
  if action=="reset" then
    for _,k in ipairs(fields) do self[k]=0 end
    self.targets={}
  elseif action=="on" or action=="off" then
    if self.running==(action=="on") then return true end
    self.running=action=="on"
  else return nil,"Choose on, off or reset." end
  clearContext(self)
  return true
end

function Hunt:room()
  if not self.running then return end
  self.rooms=self.rooms+1
  self.pending,self.recent=nil,nil
end

-- Only a completed pickup creates a claim on a container. Match the full
-- description, allowing the state to change when it is opened or broken.
local containers={pouch=true,bag=true,sack=true,box=true,chest=true,coffer=true}
local function bagName(item)
  if not item or #item>100 then return end
  local name=item:gsub("^closed ",""):gsub("^open ",""):gsub("^broken ","")
  if containers[name:match("(%a+)$")] then return name end
end

local function coins(self,quantity,unit,bag)
  if not quantity or #quantity>9 or (unit~="silver" and unit~="gold") then return end
  local n=tonumber(quantity)
  if n==0 then return end
  if bag then
    if bag[unit] then return end
    bag[unit]=true
    local key=unit=="gold" and "bagGold" or "bagSilver"
    self[key]=self[key]+n
  end
  self[unit]=self[unit]+n
end

local function loot(self,line)
  if line:match("^you strip the [a-z '%-]+'s body%.$") then self.loot=self.loot+1; return end
  local item=line:match("^you pick up (.+)%.$")
  if item then
    local qty,unit=item:match("^(%d+) (%a+) coins?$")
    if qty then coins(self,qty,unit); return end
    local name=bagName(item:match("^an? (.+)$"))
    if name then
      if #self.bags>=64 then table.remove(self.bags,1) end
      self.bags[#self.bags+1]={name=name}
    end
    return
  end
  local qty,unit,source=line:match("^you remove (%d+) (%a+) coins? from your (.+)%.$")
  local discard=line:match("^you drop an? (.+)%.$") or line:match("^you drop your (.+)%.$")
    or line:match("^you give your (.+) to .+%.$") or line:match("^you put .- coins? in your (.+)%.$")
  local name=bagName(source or discard)
  if not name then return end
  if discard then
    -- With identical descriptions there is no reliable item ID to match.
    for i=#self.bags,1,-1 do
      if self.bags[i].name==name then table.remove(self.bags,i) end
    end
  else
    for _,bag in ipairs(self.bags) do
      if bag.name==name and not bag[unit] then coins(self,qty,unit,bag); return end
    end
  end
end

-- Match the terminal message to the exact target of a recent personal hit.
-- Seeing a corpse, loot spilling, an enemy falling over or someone else's
-- attack is insufficient. Keep the breakdown to known NPCs only.
local endings={
  ["practice target"]={"falls into several pieces."},
  ork={"scrabbles at the ground and squeals before becoming still."},
  ["mindless convert"]={"calls out the name of taath and falls to the ground in a heap.",
    "sags forward, its vacant gaze fixed on nothing as its body falls still."},
  ["evil drudge"]={"moans and dies in a puddle of red."},
  ["dark hound"]={"howls out and explodes into hundreds of tiny points of darkness.",
    "yelps as its dark form shatters into a cloud of fading sparks."},
  ["unholy acolyte"]={"mutters the name of taath and traces a symbol in the air.",
    "whispers a broken prayer as its flesh crumbles into drifting black ash.",
    "mutters taath's name, traces a dark sigil in the air, and dissolves into a wisp of black smoke."},
  ["dark minion"]={"cries out in agony and is sucked back into the world of darkness from which it came.",
    "cries out in agony and is sucked back into the worlds of darkness it came from.",
    "claws desperately at the air before vanishing into a tear of shadow."},
  ["dark clad warrior"]={"collapses in a pool of its own blood."},
  ["massive blood-lusting torturer"]={"curses loudly before he collapses to the ground a final time with a massive thud.",
    "bellows in fury, stumbles to his knees, and crashes heavily to the ground."},
  ["novice gladiator"]={"takes his death blow honorably and falls to the ground, quickly departing to the house of the dead."},
  ["academy bully"]={"glares and lunges at you as he suddenly falls to the ground in a heap, but he departs to the house of the dead before you can torment his ghost."},
  heckler={"manages to whisper a final insult. 'my granny hits harder than that'.",
    "struggles to draw one more breath, then smiles and says, 'you suck'."},
  ["rabid squirrel"]={"lunges at you one final time, its tiny teeth snapping at your throat, then dies."},
  skeleton={"falls apart."},
  ["life-like clay statue"]={"falls over inanimate, as whatever force caused it to move flees to possess something else."},
  ["fighting puppet"]={"shudders from the damage sustained and slumps over lifeless.",
    "shudders from the damage sustained and then flies into pieces."},
  ["petty thief"]={"curses and lunges for your coinpouch before falling to the ground in a heap."},
  ["loitering bum"]={"drops a bottle of whiskey to the ground which shatters as he falls back dead."},
  ["pesky gopher"]={},zombie={},ghoul={},haunt={},["flesh-eating zombie"]={},["lesser spirit"]={},["lesser wight"]={},
}

local function creature(name)
  return (name:gsub("^the ",""):gsub("^an? ",""))
end

-- Keep ordinals while matching (the 2nd ork is distinct from the 1st).
-- Group them by species only after the exact attacker/target check.
local function species(name)
  return (name:gsub("^%d+%a%a ",""))
end

local function count(self,name,inferred)
  name=species(name)
  if name=="practice target" then self.practiceTargets=self.practiceTargets+1; return end
  local label=endings[name] and name or "other"
  self.targets[label]=(self.targets[label] or 0)+1
  self.kills=self.kills+1
  if inferred then self.inferred=self.inferred+1 end
end

local function valid(context,t)
  if not context or not t or t<context.time or t-context.time>3 then return end
  context.left=context.left-1
  if context.left>=0 then return context end
end

local function deathMessage(p,line)
  if p.remainder then return line==p.remainder end
  local prefix="the "..p.name.." "
  if line:sub(1,#prefix)~=prefix then return false end
  local text=line:sub(#prefix+1)
  if p.turn then return text=="writhes in great agony and is turned to dust!" end
  if text=="dies." or text=="just died." then return true end
  for _,ending in ipairs(endings[species(p.name)] or {}) do
    if text==ending then return true end
    -- A long message can wrap at the game width. Only accept a complete
    -- known ending, with the exact rest of the sentence on the next line.
    if #text>=64 and ending:sub(1,#text+1)==text.." " then
      p.remainder=ending:sub(#text+2)
      return false
    end
  end
  return false
end

function Hunt:line(line,t,event,target,confirmed)
  if not self.running then return end
  if event then
    self.hits=self.hits+(event.hits or 0)
    self.misses=self.misses+(event.misses or 0)
    self.takenDamage=self.takenDamage+(event.takenDamage or 0)
    self.aidSuccess=self.aidSuccess+(event.aidSuccess or 0)
    self.handsSuccess=self.handsSuccess+(event.handsSuccess or 0)
  end
  self.recent=valid(self.recent,t)
  if confirmed then
    local name=creature(confirmed)
    if self.recent and self.recent.name==name then
      if species(name)~="practice target" then self.inferred=self.inferred-1 end
    else count(self,name,false) end
    self.pending,self.recent=nil,nil
    return
  end
  if not line then self.pending=nil; return end
  local turn=line:match("^you call out the name of your deity and point to the ([a-z %-]+)!$")
  if t and (target or turn) then
    self.pending={name=creature(target or turn),time=t,left=10,turn=turn~=nil}
    self.recent=nil
    return
  end
  if line:find("^you ") then loot(self,line) end
  local p=valid(self.pending,t)
  self.pending=nil
  if not p then return end
  local continuation=p.remainder
  if deathMessage(p,line) then
    count(self,p.name,true)
    self.recent={name=p.name,time=t,left=5}
  elseif continuation then return
  elseif p.remainder or line=="" or line=="it stumbles and falls down!" or line:match("^the [a-z '%-]+ is knocked back!$")
      or line:match("^the [a-z '%-]+ is severed and falls off!$")
      or line:match("^the [a-z '%-]+ takes %d+ points? of [a-z %-]*damage[.!]$")
      or line:match("^the webs entangling .+ suddenly fade away!$") then
    self.pending=p
  end
end

return Hunt
