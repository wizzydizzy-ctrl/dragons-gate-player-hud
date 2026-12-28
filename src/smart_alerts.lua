-- Only user choices go to disk. Collector observations belong to this character session.
local Storage=require("character_storage")
local SkillSort=require("skill_sort")
local Runes=require("rune_variables")
local Smart={}
Smart.__index=Smart

local FILE,LIMIT="alerts.tsv",128*1024
local keys={"hp","fatigue","gear","runes","hunger","thirst","ready","recovery"}
local nextMode={off="visual",visual="sound",sound="off"}
local percentages={10,15,20,25,30,40,50}
local presets={hp=percentages,fatigue=percentages,runes={5,10,15,20,25,30,50}}
local unavailable="Could not read alert settings and training pins safely. Check this profile's DGHUDData folder."
local failed="Could not save alert settings and training pins. Check this profile's DGHUDData folder and reload."

local function nextThreshold(key,value)
  local choices=presets[key]
  for i,n in ipairs(choices or {}) do
    if n==value then return choices[i%#choices+1] end
  end
end

local function defaults()
  local data={modes={},thresholds={hp=25,fatigue=25,runes=20},pins={}}
  for _,key in ipairs(keys) do data.modes[key]="off" end
  return data
end

local function copy(t)
  local result={}
  for k,v in pairs(t or {}) do result[k]=v end
  return result
end

local function skillName(name)
  if Storage.skill(name) then return SkillSort.canonicalName(name) or name end
end

-- Fixed order and a checksum let us reject truncated or altered preferences.
-- Character keys and skill names are validated before being put in TSV fields.
local function encode(data)
  local rows,pins={},{}
  for _,key in ipairs(keys) do
    rows[#rows+1]=key.."\t"..data.modes[key].."\t"..(data.thresholds[key] or "-")
  end
  for character,names in pairs(data.pins) do
    for name in pairs(names) do pins[#pins+1]="pin\t"..character.."\t"..name end
  end
  table.sort(pins)
  for _,line in ipairs(pins) do rows[#rows+1]=line end
  local body=table.concat(rows,"\n").."\n"
  return "DGHUD-Alerts-1\t"..Storage.checksum(body).."\n"..body
end

local function decode(bytes)
  local data=defaults()
  if bytes==false then return data end
  if type(bytes)~="string" or #bytes>LIMIT or bytes:sub(-1)~="\n" then return end
  local pos=bytes:match("^DGHUD%-Alerts%-1\t%x%x%x%x%x%x%x%x\n()")
  if not pos then return end
  local i=0
  for line in bytes:sub(pos):gmatch("([^\n]*)\n") do
    if #line>120 then return end
    i=i+1
    if keys[i] then
      local key,mode,value=line:match("^(%a+)\t(%a+)\t([%d%-]+)$")
      if key~=keys[i] or not nextMode[mode] then return end
      data.modes[key]=mode
      if presets[key] then
        if not nextThreshold(key,tonumber(value)) then return end
        data.thresholds[key]=tonumber(value)
      elseif value~="-" then return end
    else
      local character,name=line:match("^pin\t([^\t]+)\t([^\t]+)$")
      if not character or Storage.key(character)~=character or skillName(name)~=name then return end
      data.pins[character]=data.pins[character] or {}
      data.pins[character][name]=true
    end
  end
  if i>=#keys and encode(data)==bytes then return data end
end

function Smart.new(options)
  options=options or {}
  local store=Storage.new(options)
  local bytes=store:readData(FILE,LIMIT)
  local data=decode(bytes)
  local self=setmetatable({store=store,notify=options.notify,data=data or defaults(),
    expected=bytes,readable=data~=nil},Smart)
  self:reset()
  return self
end

function Smart:retry()
  if self.readable or self.expected~=nil then return end
  local bytes=self.store:readData(FILE,LIMIT)
  local data=decode(bytes)
  if not data then return end
  self.data,self.expected,self.readable=data,bytes,true
  self:reset()
  return true
end

function Smart:snapshot()
  return {modes=copy(self.data.modes),thresholds=copy(self.data.thresholds),
    error=not self.readable and unavailable or nil}
end

-- Copy on write. Never replace unreadable data or publish a failed change.
local function save(self,data)
  if not self.readable then return nil,unavailable end
  data.pins=data.pins or self.data.pins
  local bytes=encode(data)
  if #bytes>LIMIT then return nil,"Training pins are full. Remove a pin first." end
  if not self.store:writeData(FILE,self.expected,bytes,LIMIT) then return nil,failed end
  self.data,self.expected=data,bytes
  return true
end

function Smart:cycle(key)
  self:retry()
  local data=self:snapshot()
  local mode=nextMode[data.modes[key]]
  if not mode then return nil,"Unknown alert." end
  data.modes[key]=mode
  return save(self,data)
end

function Smart:threshold(key)
  self:retry()
  local data=self:snapshot()
  local value=nextThreshold(key,data.thresholds[key])
  if not value then return nil,"This alert has no threshold." end
  data.thresholds[key]=value
  return save(self,data)
end

function Smart:pins(characterKey)
  return copy(self.data.pins[Storage.key(characterKey)])
end

function Smart:pin(characterKey,name)
  self:retry()
  local character=Storage.key(characterKey)
  name=skillName(name)
  if not character or not name then return nil,"Choose a character and a valid skill to pin." end
  local data=self:snapshot()
  data.pins=copy(self.data.pins)
  local names=self:pins(character)
  if SkillSort.skillId(name)==SkillSort.DODGING and not names[name] then
    return nil,"Dodging cannot be trained yet and stays last."
  end
  if names[name] then names[name]=nil else names[name]=true end
  data.pins[character]=next(names) and names or nil
  return save(self,data)
end

function Smart:reset()
  self.last={}
  return true
end

local function notify(self,key,message)
  local mode=self.data.modes[key]
  if mode~="off" and type(self.notify)=="function" then
    pcall(self.notify,message,mode=="sound")
  end
end

-- One notice per changed list, even when several rows cross together.
local function announce(self,key,label,names)
  if #names==0 then return end
  table.sort(names)
  if key=="ready" then names=SkillSort.prioritize(names) end
  local text=table.concat(names,", ",1,math.min(#names,3))
  if #names>3 then text=text.." and "..(#names-3).." more" end
  notify(self,key,label.." "..text..".")
end

local function plain(t) return type(t)=="table" and getmetatable(t)==nil end
local function count(n,limit)
  return type(n)=="number" and n>=0 and n<=limit and n%1==0
end
local function array(items,limit)
  if not plain(items) then return false end
  local n,highest=0,0
  for k in pairs(items) do
    if not count(k,limit) or k==0 then return false end
    n,highest=n+1,math.max(highest,k)
  end
  return n==highest
end

local function vital(value)
  if type(value)=="string" and #value<=6 and value:match("^%d+$") then value=tonumber(value) end
  if count(value,999999) then return value end
end

-- Compare actual readings at the current threshold. Editing a preset or
-- switching on a mode cannot turn an unchanged reading into a new crossing.
local function resource(self,v,key,label)
  local n,cap=vital(v[key]),vital(v[key.."_max"])
  if not n or not cap or cap==0 or n>cap then return end
  local previous=self.last[key]
  local pct=100*n/cap
  self.last[key]=pct
  local limit=self.data.thresholds[key]
  if previous and previous>limit and pct<=limit then
    notify(self,key,("Low %s at %d/%d (%d%%)."):format(label,n,cap,math.floor(pct)))
  end
  return n,cap
end

function Smart:vitals(v)
  if not plain(v) then return end
  local hp,hmax=resource(self,v,"hp","HP")
  local ft,fmax=resource(self,v,"fatigue","fatigue")
  -- Never combine partial packets or treat a smaller maximum as healing.
  if not hp or not ft then return end
  local previous=self.last.recovery
  local full=hp==hmax and ft==fmax
  self.last.recovery={full=full,hmax=hmax,fmax=fmax}
  if full and previous and not previous.full and previous.hmax==hmax and previous.fmax==fmax then
    notify(self,"recovery","Fully recovered (HP and fatigue).")
  end
end

local hunger={ok=false,full=false,satiated=false,hungry=true,ravenous=true,starving=true}
local thirst={ok=false,quenched=false,sloshing=false,thirsty=true,very_thirsty=true,parched=true,dehydrated=true}
local function need(self,key,value,known)
  if plain(value) then
    -- The tracker also sees ordinary output. A quoted sentence or channel
    -- message must neither trigger a warning nor rearm a previous one.
    local raw=value.raw
    if raw~=nil and (type(raw)~="string" or #raw>16384 or raw:find('[":]')
        or raw:find("%[%a+%]") or raw:find(" '") or raw:find("“",1,true)) then return end
    value=value.status
  end
  local active=known[value]
  if active==nil then return end
  local previous=self.last[key]
  self.last[key]=active
  if previous==false and active then notify(self,key,"You are "..value:gsub("_"," ")..".") end
end

function Smart:needs(food,water)
  need(self,"hunger",food,hunger)
  need(self,"thirst",water,thirst)
end

function Smart:skills(items)
  if not array(items,Storage.maxSkills) or #items==0 then return end
  local previous,current,ready=self.last.skills or {},{},{}
  for _,row in ipairs(items) do
    if not plain(row) or not count(row.level,999999999) or not count(row.remain,999999999) then return end
    local name=skillName(row.name)
    if not name then return end
    local key=name:lower()
    if current[key] then return end
    current[key]={level=row.level,remain=row.remain}
    local old=previous[key]
    if old and old.level==row.level and old.remain>0 and row.remain==0 then ready[#ready+1]=name end
  end
  self.last.skills=current
  announce(self,"ready","Ready to train",ready)
end

function Smart:runes(items)
  local rows=Runes.snapshot(items)
  if not rows or #rows==0 then return end
  -- Do not join separate lines into a valid name during whitespace folding.
  for _,item in ipairs(items) do if item.name:find("[%z%c]") then return end end
  local previous,current,low=self.last.runes or {},{},{}
  local limit=self.data.thresholds.runes
  for _,row in ipairs(rows) do
    local key=row.name:lower()
    current[key]=row.remaining
    -- Match the rune sidebar and renewal cutoff (strictly fewer weaves).
    if previous[key] and previous[key]>=limit and row.remaining<limit then
      low[#low+1]=row.name.." ("..row.remaining..")"
    end
  end
  self.last.runes=current
  announce(self,"runes","Low rune weaves for",low)
end

local Repairs=require("repairs")

function Smart:equipment(items)
  -- An empty list has no source and can also mean an unreadable STAT section.
  if not array(items,1024) or #items==0 then return end
  -- STAT can omit gear that INVENTORY reports. Compare like lists and also
  -- check the latest report to coalesce damage observed by both collectors.
  local stat=type(items[1])=="string"
  local source=stat and "stat" or "inventory"
  local previous,current,changes=self.last[source],{},{}
  for _,row in ipairs(items) do
    if stat and type(row)~="string" then return end
    if not stat and (not plain(row) or (row.section~="equipped" and row.section~="carried")) then return end
    if stat or row.section=="equipped" then
      local name=stat and row or row.name
      if type(name)~="string" or #name>160 or name:find("[%z\1-\31\127<>]") or not name:find("%a") then return end
      local kind,_,key=Repairs.condition(name)
      if kind=="damaged" and not current[key] then
        current[key]=true
        if previous and not previous[key] and not self.last.gear[key] then changes[#changes+1]=name end
      end
    end
  end
  self.last[source],self.last.gear=current,current
  announce(self,"gear","Equipped gear needs repair —",changes)
end

function Smart:repairReady(name)
  notify(self,"gear","Ready for pickup — "..name..".")
end
return Smart
