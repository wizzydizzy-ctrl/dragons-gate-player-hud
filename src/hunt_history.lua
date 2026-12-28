-- Insights owns opt-in and the live hunt. Only an explicit finish or clear
-- writes here. Never serialize the snapshot itself, targets or input lines.
local Storage=require("character_storage")
local Hunt=require("hunt")
local History={}
History.__index=History
local LIMIT,KEEP=96*1024,10
local MAX_COUNT,MAX_MONEY=999999999999,9007199254740991
local UNSAFE="Hunt history is unavailable. Check the profile data folder."
local DAMAGED="Invalid hunt history. The existing file was preserved."
local FAILED="Could not save hunt history. Check the profile data folder and try again."

local function integer(n,limit)
  return type(n)=="number" and n>=0 and n<=limit and n%1==0
end

local function decimal(n)
  return n==0 and "0" or ("%.0f"):format(n)
end

local function rate(total,seconds)
  return seconds>0 and total*3600/seconds or 0
end

-- Store the two integers behind each hourly record to avoid rounding on reload.
local function empty()
  return {entries={},bestKills=0,rateKills=0,killSeconds=0,rateSilver=0,silverSeconds=0}
end

local function report(data)
  return {entries=data.entries,bestKills=data.bestKills,bestRate=rate(data.rateKills,data.killSeconds),
    bestSilverRate=rate(data.rateSilver,data.silverSeconds)}
end

-- Only the starting room was stored in version 1. Keep those observations
-- separate from both known single-room hunts and multi-room routes.
local function entry(finished,seconds,kills,silver,spent,sold,room,name,kind)
  if not integer(finished,MAX_COUNT) or not integer(seconds,MAX_COUNT) or not integer(kills,MAX_COUNT)
    or not integer(silver,MAX_MONEY) or not integer(spent,MAX_MONEY) or not integer(sold,MAX_MONEY-silver)
    or not integer(room,2147483647) then return end
  if kind==nil then kind=room>0 and "start" or "unknown" end
  if kind~="unknown" and (room==0 or (kind~="start" and kind~="single" and kind~="mixed")) then return end
  return {finished=finished,locationKind=kind,seconds=seconds,kills=kills,silver=silver,spent=spent,sold=sold,
    net=silver+sold-spent,startRoom=room,startName=room>0 and Hunt.roomName(name) or ""}
end

local function zeroIfMissing(n)
  if n==nil then return 0 end
  return n
end

-- Version 3 adds only room IDs and confirmed numbers. Legacy hunts keep
-- their original summary without inferring a distribution from their start.
local fields={"room","kills","gross","spent","taken","dealt","aid","hands"}
local function locations(source)
  if source==nil then return {} end
  if type(source)~="table" or getmetatable(source) or #source>Hunt.maxLocations+1 then return end
  local result,last={},-1
  for i,item in ipairs(source) do
    if type(item)~="table" or getmetatable(item) then return end
    local row={}
    for _,k in ipairs(fields) do
      local limit=k=="room" and 2147483647 or (k=="gross" or k=="spent") and MAX_MONEY or MAX_COUNT
      if not integer(item[k],limit) then return end
      row[k]=item[k]
    end
    if row.room<=last then return end
    result[i],last=row,row.room
  end
  return result
end
local function encodeRooms(list)
  local rows={}
  for i,e in ipairs(list or {}) do
    local values={}
    for j,k in ipairs(fields) do values[j]=decimal(e[k]) end
    rows[i]=table.concat(values,",")
  end
  return table.concat(rows,";")
end
local function decodeRooms(text)
  local rows={}
  for part in text:gmatch("[^;]+") do
    local item,i={},0
    for digits in part:gmatch("%d+") do
      i=i+1
      if not fields[i] then return end
      item[fields[i]]=tonumber(digits)
    end
    rows[#rows+1]=item
  end
  return locations(rows)
end

local function summarize(snapshot,now)
  if type(snapshot)~="table" or getmetatable(snapshot)~=nil then return end
  local gold,silver=zeroIfMissing(snapshot.gold),zeroIfMissing(snapshot.silver)
  if not integer(gold,MAX_COUNT) or not integer(silver,MAX_MONEY) then return end
  local e=entry(now,snapshot.seconds,snapshot.kills,gold*100+silver,zeroIfMissing(snapshot.spent),
    zeroIfMissing(snapshot.sold),zeroIfMissing(snapshot.startRoom),snapshot.startName,snapshot.locationKind)
  if not e then return end
  if snapshot.skillUses~=nil or snapshot.gearChanges~=nil then
    if not integer(snapshot.skillUses,MAX_COUNT) or not integer(snapshot.gearChanges,MAX_COUNT) then return end
    e.skillUses,e.gearChanges=snapshot.skillUses,snapshot.gearChanges
  end
  if snapshot.deaths~=nil and not integer(snapshot.deaths,MAX_COUNT) then return end
  e.deaths=snapshot.deaths
  e.locations=locations(snapshot.locations)
  if e.locations then return e end
end

local function encode(data,version)
  version=version or "5"
  local rows={table.concat({decimal(data.bestKills),decimal(data.rateKills),decimal(data.killSeconds),
    decimal(data.rateSilver),decimal(data.silverSeconds)},"\t")}
  for _,e in ipairs(data.entries) do
    rows[#rows+1]=table.concat({decimal(e.finished),decimal(e.seconds),decimal(e.kills),decimal(e.silver),
      decimal(e.spent),decimal(e.sold),decimal(e.startRoom),e.startName,version~="1" and e.locationKind or nil,
      (version=="3" or version=="4" or version=="5") and encodeRooms(e.locations) or nil,
      (version=="4" or version=="5") and (e.skillUses and decimal(e.skillUses)..","..decimal(e.gearChanges) or "-") or nil,
      version=="5" and (e.deaths and decimal(e.deaths) or "-") or nil},"\t")
  end
  local body=table.concat(rows,"\n").."\n"
  return "DGHUD-Hunt-"..version.."\t"..Storage.checksum(body).."\n"..body
end

local function decode(bytes)
  local version,best,kills,ks,silver,ss,pos=bytes:match("^DGHUD%-Hunt%-([12345])\t%x%x%x%x%x%x%x%x\n(%d+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)\n()")
  if not pos or bytes:sub(-1)~="\n" then return end
  local data=empty()
  data.bestKills,data.rateKills,data.killSeconds=tonumber(best),tonumber(kills),tonumber(ks)
  data.rateSilver,data.silverSeconds=tonumber(silver),tonumber(ss)
  if not integer(data.bestKills,MAX_COUNT) or not integer(data.rateKills,data.bestKills)
    or not integer(data.killSeconds,MAX_COUNT) or (data.killSeconds==0)~=(data.rateKills==0)
    or not integer(data.rateSilver,MAX_MONEY) or not integer(data.silverSeconds,MAX_COUNT)
    or (data.silverSeconds==0)~=(data.rateSilver==0) then return end
  local previous=MAX_COUNT
  for row in bytes:sub(pos):gmatch("([^\n]*)\n") do
    if #row>9000 or #data.entries>=KEEP then return end
    local rooms,kind={}
    local uses,wear,deaths
    if version=="5" then
      local count
      row,count=row:match("^(.*)\t([%d%-]+)$")
      if not row then return end
      if count~="-" then
        deaths=tonumber(count)
        if not integer(deaths,MAX_COUNT) then return end
      end
    end
    if version=="4" or version=="5" then
      local extra
      row,extra=row:match("^(.*)\t([%d,%-]+)$")
      if not row then return end
      if extra~="-" then
        local a,b=extra:match("^(%d+),(%d+)$")
        uses,wear=tonumber(a),tonumber(b)
        if not integer(uses,MAX_COUNT) or not integer(wear,MAX_COUNT) then return end
      end
    end
    if version=="3" or version=="4" or version=="5" then
      local tail
      row,tail=row:match("^(.*)\t([%d,;]*)$")
      if not row then return end
      rooms=decodeRooms(tail)
      if not rooms then return end
    end
    if #row>192 then return end
    if version~="1" then
      row,kind=row:match("^(.*)\t(%a+)$")
      if not row then return end
    end
    local finished,elapsed,count,gross,spent,sold,room,name=
      row:match("^(%d+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)\t([^\t]*)$")
    if not finished then return end
    local e=entry(tonumber(finished),tonumber(elapsed),tonumber(count),tonumber(gross),
      tonumber(spent),tonumber(sold),tonumber(room),name,kind)
    if not e or e.finished>previous or e.kills>data.bestKills
      or rate(e.kills,e.seconds)>rate(data.rateKills,data.killSeconds)
      or rate(e.silver,e.seconds)>rate(data.rateSilver,data.silverSeconds) then return end
    e.locations,e.skillUses,e.gearChanges,e.deaths=rooms,uses,wear,deaths
    previous=e.finished
    data.entries[#data.entries+1]=e
  end
  -- Also rejects checksum errors, noncanonical numbers and unsafe labels.
  if encode(data,version)==bytes then return data end
end

-- The clipboard summary contains only numbers and fixed labels. Never
-- include a character name, targets, private room names, or room numbers.
function History.summary(e,showLayHands)
  local seconds=e.seconds or 0
  local net=(e.silver or 0)+(e.sold or 0)-(e.spent or 0)
  local lines={string.format("Hunt · %dh %02dm %02ds · %d kills",math.floor(seconds/3600),
    math.floor(seconds/60)%60,seconds%60,e.kills or 0),
    string.format("Loot %d sp + sales %d sp − expenses %d sp",e.silver or 0,e.sold or 0,e.spent or 0),
    string.format("Net %d sp",net)..(seconds>0 and string.format(" · %.1f sp/hour",rate(net,seconds)) or "")}
  if e.skillUses or e.locations and #e.locations>0 then
    local dealt,taken,aid,hands=0,0,0,0
    for _,r in ipairs(e.locations or {}) do
      dealt,taken=dealt+(r.dealt or 0),taken+(r.taken or 0)
      aid,hands=aid+(r.aid or 0),hands+(r.hands or 0)
    end
    lines[#lines+1]=string.format("Damage dealt %d · taken %d",dealt,taken)
    local heals=string.format("Successful heals · First Aid %d",aid)
    lines[#lines+1]=showLayHands and (heals..string.format(" · Lay Hands %d",hands)) or heals
  end
  if e.skillUses then
    lines[#lines+1]=string.format("Skill uses %d · gear condition drops %d",e.skillUses,e.gearChanges)
  end
  return table.concat(lines,"\n")
end

-- Aggregate before dividing. Never sort the saved entries themselves or
-- assign a route's earnings to an individual room.
function History.compare(entries,metric)
  local result={single={},mixed={},start={},unknown=0,untimed=0}
  local groups={}
  for i=1,math.min(KEEP,#entries) do
    local e=entries[i]
    local kind=e.locationKind or "start"
    if (e.seconds or 0)<=0 then result.untimed=result.untimed+1
    elseif (e.startRoom or 0)<=0 or kind=="unknown" then result.unknown=result.unknown+1
    else
      local key=kind..":"..e.startRoom
      local g=groups[key]
      if not g then
        g={startRoom=e.startRoom,startName="",hunts=0,seconds=0,kills=0,net=0}
        groups[key]=g
        table.insert(result[kind],g)
      end
      if g.startName=="" then g.startName=e.startName or "" end
      g.hunts,g.seconds=g.hunts+1,g.seconds+e.seconds
      g.kills=g.kills+e.kills
      g.net=g.net+e.net
    end
  end
  local field=metric=="net" and "net" or "kills"
  local function higher(a,b)
    local x,y=rate(a[field],a.seconds),rate(b[field],b.seconds)
    if x~=y then return x>y end
    if a.seconds~=b.seconds then return a.seconds>b.seconds end
    return a.startRoom<b.startRoom
  end
  table.sort(result.single,higher)
  table.sort(result.mixed,higher)
  table.sort(result.start,higher)
  return result
end

function History.new(options)
  return setmetatable({store=Storage.new(options)},History)
end

-- Read immediately before each update and require exactly those bytes on
-- replacement. A missing file is different from an unsafe or incomplete one.
local function read(self,key)
  local name=Storage.filename(key,"hunt-")
  if not name then return nil,UNSAFE end
  local bytes=self.store:readData(name,LIMIT)
  if bytes==false then return empty(),false,name end
  if not bytes then return nil,UNSAFE end
  local data=decode(bytes)
  if not data then return nil,DAMAGED end
  return data,bytes,name
end

local function save(self,name,expected,data)
  if not self.store:writeData(name,expected,encode(data),LIMIT) then return nil,FAILED end
  return report(data)
end

function History:load(key)
  local data,err=read(self,key)
  if not data then return nil,err end
  return report(data)
end

function History:finish(key,snapshot,now)
  local e=summarize(snapshot,now)
  if not e then return nil,"Invalid hunt totals or finish time. Hunt history was not saved." end
  local data,expected,name=read(self,key)
  if not data then return nil,expected end
  local index=1
  while data.entries[index] and data.entries[index].finished>now do index=index+1 end
  table.insert(data.entries,index,e)
  data.entries[KEEP+1]=nil
  data.bestKills=math.max(data.bestKills,e.kills)
  if rate(e.kills,e.seconds)>rate(data.rateKills,data.killSeconds) then
    data.rateKills,data.killSeconds=e.kills,e.seconds
  end
  if rate(e.silver,e.seconds)>rate(data.rateSilver,data.silverSeconds) then
    data.rateSilver,data.silverSeconds=e.silver,e.seconds
  end
  return save(self,name,expected,data)
end

function History:clear(key)
  local data,expected,name=read(self,key)
  if not data then return nil,expected end
  if expected==false then return report(data) end
  return save(self,name,expected,empty())
end

return History
