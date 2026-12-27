-- Character-local observations only. Never persist commands, raw game lines,
-- a running clock, or an unconfirmed estimate of an item's remaining life.
local Storage=require("character_storage")
local Repairs=require("repairs")
local Records={}
local LIMIT,KEEP=65536,10
local metrics={"at","seconds","takenHits","takenMisses","takenFumbles","takenDamage",
  "shieldFull","shieldPartial","aidAttempts","aidSuccess","aidFailures","handsAttempts","handsSuccess","handsFailures","upkeep","healed"}
local function copy(value)
  if type(value)~="table" then return value end
  local result={}
  for k,v in pairs(value) do result[k]=copy(v) end
  return result
end
local function empty()
  return {goals={},wear={},saved={}}
end
local function label(s)
  return type(s)=="string" and #s<=96 and s:find("%a") and not s:find("[%c<>%z]")
end
local function number(s)
  if s and #s<=12 and s:match("^%d+$") then return tonumber(s) end
end
local function encode(book)
  local lines,names={},{}
  for name in pairs(book.goals) do names[#names+1]=name end
  table.sort(names)
  for _,name in ipairs(names) do
    lines[#lines+1]="G\t"..name.."\t"..book.goals[name]
  end
  for _,e in ipairs(book.wear) do
    lines[#lines+1]=table.concat({"W",e.at,e.seconds,e.slot,e.name,e.from,e.to},"\t")
  end
  for _,e in ipairs(book.saved) do
    local row={"P",e.armor,e.shield,e.scope}
    for _,k in ipairs(metrics) do row[#row+1]=e[k] end
    if e.blockHits then
      row[#row+1]=e.blockHits
      row[#row+1]=e.blocks
    end
    lines[#lines+1]=table.concat(row,"\t")
  end
  local body=table.concat(lines,"\n").."\n"
  return "DGHUD-Practice-1\t"..Storage.checksum(body).."\n"..body
end
local function decode(bytes)
  local data,goals=empty(),0
  local body=bytes:match("^DGHUD%-Practice%-1\t%x+\n(.*)$")
  if not body then return end
  for line in body:gmatch("([^\n]+)\n") do
    local a={}
    for part in line:gmatch("[^\t]+") do a[#a+1]=part end
    if a[1]=="G" and #a==3 and Storage.skill(a[2]) then
      goals=goals+1
      local goal=number(a[3])
      if goals>Storage.maxSkills or not goal or goal<1 or goal>=1e9 then return end
      data.goals[a[2]]=goal
    elseif a[1]=="W" and #a==7 and #data.wear<20 then
      local at,seconds=number(a[2]),number(a[3])
      if not at or not seconds or not label(a[4]) or not label(a[5]) then return end
      if not (a[6]=="intact" or a[6]=="damaged") or not (a[7]=="damaged" or a[7]=="broken") or a[6]==a[7] then return end
      data.wear[#data.wear+1]={at=at,seconds=seconds,slot=a[4],name=a[5],from=a[6],to=a[7]}
    elseif a[1]=="P" and (#a==4+#metrics or #a==6+#metrics) and #data.saved<KEEP then
      if not label(a[2]) or not label(a[3]) or (a[4]~="interval" and a[4]~="session") then return end
      local e={armor=a[2],shield=a[3],scope=a[4]}
      for i,k in ipairs(metrics) do e[k]=number(a[i+4]); if not e[k] then return end end
      if #a==6+#metrics then
        e.blockHits,e.blocks=number(a[#a-1]),number(a[#a])
        if not e.blockHits or not e.blocks or e.blocks>e.blockHits then return end
      end
      data.saved[#data.saved+1]=e
    else return end
  end
  if encode(data)==bytes then return data end
end

function Records.open(run,store)
  run.book=empty()
  run.gear=nil
  if not run.lifetime then return end
  local name=Storage.filename(run.key,"practice-")
  local bytes=store:readData(name,LIMIT)
  local book
  if bytes==false then book=empty() elseif bytes then book=decode(bytes) end
  if not book then run.book.error="Cannot read practice history. Original file preserved."; return end
  book.file,book.expected=name,bytes
  run.book=book
end

function Records.flush(run,store)
  local book=run.book
  if not book or not book.dirty or not book.file or not run.lifetime then return true end
  local bytes=encode(book)
  if #bytes>LIMIT or not decode(bytes) or store:preference()~=true
      or not store:writeData(book.file,book.expected,bytes,LIMIT) then
    book.error="Could not save practice history. Check the profile folder."
    return nil,book.error
  end
  book.expected,book.dirty,book.error=bytes,nil,nil
  return true
end

function Records.restart(run)
  run.intervalUpkeep={}
  run.intervalKit=copy(run.currentKit)
end

-- Count explicit fatigue payments only. A tick does not imply a duration.
function Records.upkeep(run,line)
  local n,spell=line:match("^you expend (%d+) fatigue keeping up the ([a-z][a-z '%-]*) on yourself%.$")
  if not spell or #spell>64 or #n>6 or tonumber(n)==0 then return end
  for _,scope in ipairs({run.upkeep,run.intervalUpkeep}) do
    local name=spell
    if not scope[name] then
      local count=0
      for _ in pairs(scope) do count=count+1 end
      if count>=32 then name="other" end
    end
    local row=scope[name] or {cost=0,ticks=0}
    row.cost=row.cost+tonumber(n);row.ticks=row.ticks+1
    scope[name]=row
  end
  return true
end

local function mergeKit(old,kit)
  if not old then return copy(kit) end
  for k,v in pairs(kit) do if old[k]~=v then old[k]="Mixed" end end
  return old
end
local rank={intact=1,damaged=2,broken=3}
function Records.inventory(run,items,t)
  if not t or type(items)~="table" or #items>1024 then return end
  local gear,seen={},{}
  for _,item in ipairs(items) do
    if type(item)~="table" then return end
    if item.section=="equipped" and label(item.location) and label(item.name) then
      local slot=item.location:lower()
      if seen[slot] then gear[slot]=nil -- matching two copies would invent a wear cycle
      else
        local condition,_,base=Repairs.condition(item.name)
        local name=base or item.name:lower():gsub("^an? ",""):gsub("^some ",""):gsub("^pair of ","")
        gear[slot]={name=name,at=run.session.seconds,condition=condition or "intact",seconds=0}
        seen[slot]=true
      end
    end
  end
  for slot,row in pairs(gear) do
    local old=run.gear and run.gear[slot]
    if old and old.name==row.name and row.at>=old.at and row.at-old.at<=300 then
      if row.condition==old.condition then row.seconds=old.seconds+row.at-old.at
      elseif rank[row.condition]>rank[old.condition] then
        if run.hunt and run.hunt.running and run.hunt.observedGear then
          run.hunt.gearChanges=run.hunt.gearChanges+1
        end
        local history=run.book.wear
        table.insert(history,1,{at=t,seconds=old.seconds+row.at-old.at,slot=slot,
          name=row.name,from=old.condition,to=row.condition})
        history[21]=nil
        run.book.dirty=true
      end
    end
  end
  if run.hunt and run.hunt.running then run.hunt.observedGear=true end
  run.gear=gear
  local function item(slot)
    local g=gear[slot]
    return g and g.name or "Unknown"
  end
  run.currentKit={armor=item("body armor"),shield=item("shield arm")}
  run.sessionKit=mergeKit(run.sessionKit,run.currentKit)
  run.intervalKit=mergeKit(run.intervalKit,run.currentKit)
end

local function summary(run,scope,t)
  local interval=scope=="interval"
  local stats=interval and run.interval or run.session.practice
  local kit=(interval and run.intervalKit or run.sessionKit) or {}
  local row={scope=scope,armor=kit.armor or "Unknown",shield=kit.shield or "Unknown"}
  for _,key in ipairs(metrics) do row[key]=stats[key] or 0 end
  -- Older comparisons have no reliable count of contacts without openers.
  local outcomes=run.levelStats and run.levelStats[scope]
  row.blockHits,row.blocks=0,0
  for _,sample in pairs(outcomes and outcomes.shield or {}) do
    row.blockHits=row.blockHits+sample.hits
    row.blocks=row.blocks+sample.full+sample.partial
  end
  row.at=t
  for _,r in pairs(interval and run.intervalUpkeep or run.upkeep) do row.upkeep=row.upkeep+r.cost end
  row.healed=stats.aidTotal+stats.aidCappedHP+stats.handsTotal+stats.handsCappedHP
  return row
end
function Records.change(run,store,action,key,t)
  local book=run.book
  if book.error and not book.file then return nil,book.error end
  local previous=copy(book)
  if action=="practice_save" and (key=="session" or key=="interval") then
    local row=summary(run,key,t)
    local observations=row.takenHits+row.takenMisses+row.takenFumbles+row.aidAttempts+row.handsAttempts
      +row.takenDamage+row.shieldPartial+row.shieldFull+row.upkeep
    if not t or row.seconds<1 or observations==0 then
      return nil,"Record some practice first."
    end
    table.insert(book.saved,1,row)
    book.saved[KEEP+1]=nil
  elseif action=="goal_up" or action=="goal_down" then
    local level=run.lastLevels and run.lastLevels[key]
    if not level or not Storage.skill(key) then return nil,"Refresh your skills first." end
    local target=book.goals[key] or level
    if action=="goal_up" then target=math.max(level,target)+1 else target=target-1 end
    if target>=1e9 then return nil,"Level is too high." end
    book.goals[key]=target>level and target or nil
  else return nil,"Unknown practice action." end
  book.dirty=true
  local ok,why=Records.flush(run,store)
  if not ok then run.book=previous; return nil,why end
  return true
end

function Records.snapshot(run)
  local book=run.book
  return {session=summary(run,"session"),interval=summary(run,"interval"),
    details=run.details and {session=copy(run.details.session),interval=copy(run.details.interval)},
    sessionCosts=copy(run.upkeep),intervalCosts=copy(run.intervalUpkeep),
    goals=copy(book.goals),wear=copy(book.wear),saved=copy(book.saved),error=book.error}
end
return Records
