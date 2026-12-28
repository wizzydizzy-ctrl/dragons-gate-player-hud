-- One voluntary hunt per character session. Only totals, bounded room results
-- and known creature labels cross a HUD reload. Never use wallet changes.
local Hunt={}
Hunt.__index=Hunt
local fields={"seconds","kills","inferred","practiceTargets","gold","silver","bagGold","bagSilver",
  "loot","hits","misses","takenDamage","deaths","rooms","aidSuccess","handsSuccess","spent","sold","skillUses","gearChanges"}

-- Assign events to the room where they were observed. Avoid allocating a
-- row for every pass-through room or keeping any enemy names.
Hunt.maxLocations=64
local function locationRow(self,room)
  local id=room or self.currentRoom or 0
  if type(id)~="number" or id%1~=0 or id<0 or id>2147483647 then id=0 end
  if not self.byRoom[id] then
    if id~=0 and self.roomCount>=Hunt.maxLocations then id=0 end
    if not self.byRoom[id] then
      self.byRoom[id]={room=id,kills=0,gross=0,spent=0,taken=0,dealt=0,aid=0,hands=0}
      if id~=0 then self.roomCount=self.roomCount+1 end
    end
  end
  if id==self.currentRoom and self.currentName~="" then self.byRoom[id].name=self.currentName end
  return self.byRoom[id]
end

local function copyLocations(self)
  local list={}
  for _,row in pairs(self.byRoom) do
    local entry={}
    for key,n in pairs(row) do entry[key]=n end
    list[#list+1]=entry
  end
  table.sort(list,function(a,b) return a.room<b.room end)
  return list
end

local function clearContext(self)
  self.pending,self.recent=nil,{}
  self.bags={}
end

-- Only Room.Info supplies this label. Keep it short and safe for TSV and HUD text.
function Hunt.roomName(name)
  if type(name)~="string" or #name>512 or name:find("[^A-Za-z0-9 .,'&()/#%-]") then return "" end
  return (name:gsub(" +"," "):gsub("^ ",""):sub(1,64):gsub(" $",""))
end

local function captureStart(self)
  if not self.running then return end
  -- Once tracking has run without a room, a later arrival cannot establish
  -- where the hunt began. Paused travel only matters upon resuming.
  if not self.currentRoom then self.locationKind="unknown"; return end
  if self.startRoom==0 then
    self.startRoom=self.currentRoom
    self.locationKind=self.locationKind or "single"
  elseif self.startRoom~=self.currentRoom and self.locationKind~="unknown" then
    self.locationKind="mixed"
  end
  if self.startRoom==self.currentRoom and self.startName=="" then self.startName=self.currentName end
end

function Hunt:location(num,name)
  if type(num)=="string" and #num<=10 and num:match("^%d+$") then num=tonumber(num) end
  if type(num)~="number" or num<1 or num>2147483647 or num%1~=0 then return end
  local label=Hunt.roomName(name)
  if num~=self.currentRoom or label~="" then self.currentRoom,self.currentName=num,label end
  captureStart(self)
end

-- The caller supplies only settled receipts. Unpriced transactions and
-- refusals have no effect. Pickups remain separate from sales.
local receiptFields={buy="spent",renew="spent",sell="sold"}
local function amount(n)
  return type(n)=="number" and n>=0 and n<=999999999999 and n%1==0
end
function Hunt:transaction(kind,gold,silver,room)
  local field=receiptFields[kind]
  if not self.running or not field or (gold==nil and silver==nil) then return end
  if gold==nil then gold=0 end
  if silver==nil then silver=0 end
  if not amount(gold) or not amount(silver) then return end
  local value=gold*100+silver
  if value>0 and value<=9007199254740991-self[field] then
    self[field]=self[field]+value
    local row=locationRow(self,room)
    local column=field=="sold" and "gross" or "spent"
    row[column]=row[column]+value
  end
end

function Hunt.new(previous)
  local self=setmetatable({running=previous and previous.running or false,targets={}},Hunt)
  for _,k in ipairs(fields) do self[k]=previous and previous[k] or 0 end
  self.byRoom,self.roomCount={},0
  for _,prior in ipairs(previous and previous.locations or {}) do
    local row={}
    for key,n in pairs(prior) do row[key]=n end
    self.byRoom[row.room]=row
    if row.room~=0 then self.roomCount=self.roomCount+1 end
  end
  self.startRoom=previous and previous.startRoom or 0
  self.startName=Hunt.roomName(previous and previous.startName)
  self.locationKind=previous and previous.locationKind
  if not self.locationKind then
    if self.startRoom>0 then self.locationKind="start"
    elseif self.running or self.seconds>0 then self.locationKind="unknown" end
  end
  for name,n in pairs(previous and previous.targets or {}) do self.targets[name]=n end
  clearContext(self)
  return self
end

function Hunt:snapshot()
  local data={running=self.running,targets={},startRoom=self.startRoom,startName=self.startName,locationKind=self.locationKind}
  for _,k in ipairs(fields) do data[k]=self[k] end
  data.locations=copyLocations(self)
  data.net=data.gold*100+data.silver+data.sold-data.spent
  for name,n in pairs(self.targets) do data.targets[name]=n end
  return data
end

function Hunt:control(action)
  if action=="reset" then
    for _,k in ipairs(fields) do self[k]=0 end
    self.targets={}
    self.byRoom,self.roomCount={},0
    self.startRoom,self.startName,self.locationKind=0,"",nil
  elseif action=="on" or action=="off" then
    if self.running==(action=="on") then return true end
    self.running=action=="on"
  else return nil,"Choose on, off or reset." end
  self.skillSample,self.observedGear=nil,nil
  captureStart(self)
  clearContext(self)
  return true
end

function Hunt:skills(current)
  if not self.running then return end
  for name,row in pairs(current) do
    local old=self.skillSample and self.skillSample[name]
    if old and old.level==row.level and old.remain>row.remain then
      self.skillUses=self.skillUses+old.remain-row.remain
    end
  end
  self.skillSample=current
end

function Hunt:room()
  if not self.running then return end
  self.rooms=self.rooms+1
  self.pending,self.recent=nil,{}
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
  local row=locationRow(self)
  row.gross=row.gross+n*(unit=="gold" and 100 or 1)
end

local function loot(self,line)
  if line:match("^you strip the [a-z%d '%-]+'s body%.$") then self.loot=self.loot+1; return end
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

-- The quiet TAC reader can recognize an exact NPC label without an active hunt.
function Hunt.isKnownCreature(name)
  return endings[name] ~= nil
end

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
  local row=locationRow(self)
  row.kills=row.kills+1
  if inferred then self.inferred=self.inferred+1 end
end

local function valid(context,t,seconds)
  if not context or not t or t<context.time or t-context.time>(seconds or 3) then return end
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

-- A confirmation can arrive after the next target's hit or death. Keep a
-- short, room-local list, including the ordinal until the match is resolved.
-- At most one record is added per line. Repeats never extend the window.
local function remember(self,name,t,inferred)
  if t then self.recent[#self.recent+1]={name=name,time=t,left=24,inferred=inferred} end
end

local function ageKills(self,t)
  for i=#self.recent,1,-1 do
    if not valid(self.recent[i],t,6) then table.remove(self.recent,i) end
  end
end

local function confirm(self,name,t)
  local p=valid(self.pending,t)
  self.pending=p
  -- Resolve one estimate first, even if we have hit another creature with
  -- the same label. Its pending hit can still yield its own death message.
  local duplicate=false
  for _,r in ipairs(self.recent) do
    if r.name==name then
      if r.inferred then
        r.inferred=false
        if species(name)~="practice target" then self.inferred=self.inferred-1 end
        return
      end
      duplicate=true
    end
  end
  if p and p.name==name then self.pending=nil
  elseif duplicate then return end
  count(self,name,false)
  remember(self,name,t,false)
end

local function followup(p,line)
  if line=="" or line=="it stumbles and falls down!" or line=="the "..p.name.." is knocked back!" then return true end
  local trapped=line:match("^the webs entangling (.+) suddenly fade away!$")
  if trapped then return trapped=="it" or creature(trapped)==p.name end
  local limb=line:match("^the ([a-z%d '%-]+) is severed and falls off!$")
  if limb and limb:match("^[a-z %-]+$") then return true end
  local subject=limb or line:match("^the ([a-z%d '%-]+) takes %d+ points? of [a-z %-]*damage[.!]$")
  return subject and (subject:match("^(.+)'s [a-z %-]+$") or subject)==p.name
end

function Hunt:line(line,t,event,target,confirmed)
  if not self.running then return end
  if event then
    self.hits=self.hits+(event.hits or 0)
    self.misses=self.misses+(event.misses or 0)
    if event.takenDamage or event.damage or event.aidSuccess or event.handsSuccess then
      local row=locationRow(self)
      row.taken=row.taken+(event.takenDamage or 0)
      row.dealt=row.dealt+(event.damage or 0)
      row.aid=row.aid+(event.aidSuccess or 0)
      row.hands=row.hands+(event.handsSuccess or 0)
    end
    self.takenDamage=self.takenDamage+(event.takenDamage or 0)
    self.aidSuccess=self.aidSuccess+(event.aidSuccess or 0)
    self.handsSuccess=self.handsSuccess+(event.handsSuccess or 0)
  end
  ageKills(self,t)
  if confirmed then
    confirm(self,creature(confirmed),t)
    return
  end
  if not line then self.pending=nil; return end
  local turn=line:match("^you call out the name of your deity and point to the ([a-z%d %-]+)!$")
  if t and (target or turn) then
    self.pending={name=creature(target or turn),time=t,left=10,turn=turn~=nil}
    return
  end
  if line:find("^you ") then loot(self,line) end
  local p=valid(self.pending,t)
  self.pending=nil
  if not p then return end
  local continuation=p.remainder
  if deathMessage(p,line) then
    count(self,p.name,true)
    remember(self,p.name,t,true)
  elseif continuation then return
  elseif p.remainder or followup(p,line) then
    self.pending=p
  end
end

Hunt.observeLoot=loot
return Hunt
