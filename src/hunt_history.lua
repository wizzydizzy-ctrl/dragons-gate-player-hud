-- Insights owns opt-in and the live hunt. Only an explicit finish or clear
-- writes here. Never serialize the snapshot itself, targets or input lines.
local Storage=require("character_storage")
local Hunt=require("hunt")
local History={}
History.__index=History
local LIMIT,KEEP=4096,10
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

local function entry(finished,seconds,kills,silver,spent,sold,room,name)
  if not integer(finished,MAX_COUNT) or not integer(seconds,MAX_COUNT) or not integer(kills,MAX_COUNT)
    or not integer(silver,MAX_MONEY) or not integer(spent,MAX_MONEY) or not integer(sold,MAX_MONEY-silver)
    or not integer(room,2147483647) then return end
  return {finished=finished,seconds=seconds,kills=kills,silver=silver,spent=spent,sold=sold,
    net=silver+sold-spent,startRoom=room,startName=room>0 and Hunt.roomName(name) or ""}
end

local function zeroIfMissing(n)
  if n==nil then return 0 end
  return n
end

local function summarize(snapshot,now)
  if type(snapshot)~="table" or getmetatable(snapshot)~=nil then return end
  local gold,silver=zeroIfMissing(snapshot.gold),zeroIfMissing(snapshot.silver)
  if not integer(gold,MAX_COUNT) or not integer(silver,MAX_MONEY) then return end
  return entry(now,snapshot.seconds,snapshot.kills,gold*100+silver,zeroIfMissing(snapshot.spent),
    zeroIfMissing(snapshot.sold),zeroIfMissing(snapshot.startRoom),snapshot.startName)
end

local function encode(data)
  local rows={table.concat({decimal(data.bestKills),decimal(data.rateKills),decimal(data.killSeconds),
    decimal(data.rateSilver),decimal(data.silverSeconds)},"\t")}
  for _,e in ipairs(data.entries) do
    rows[#rows+1]=table.concat({decimal(e.finished),decimal(e.seconds),decimal(e.kills),decimal(e.silver),
      decimal(e.spent),decimal(e.sold),decimal(e.startRoom),e.startName},"\t")
  end
  local body=table.concat(rows,"\n").."\n"
  return "DGHUD-Hunt-1\t"..Storage.checksum(body).."\n"..body
end

local function decode(bytes)
  local best,kills,ks,silver,ss,pos=bytes:match("^DGHUD%-Hunt%-1\t%x%x%x%x%x%x%x%x\n(%d+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)\n()")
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
    if #row>192 or #data.entries>=KEEP then return end
    local finished,elapsed,count,gross,spent,sold,room,name=
      row:match("^(%d+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)\t([^\t]*)$")
    if not finished then return end
    local e=entry(tonumber(finished),tonumber(elapsed),tonumber(count),tonumber(gross),
      tonumber(spent),tonumber(sold),tonumber(room),name)
    if not e or e.finished>previous or e.kills>data.bestKills
      or rate(e.kills,e.seconds)>rate(data.rateKills,data.killSeconds)
      or rate(e.silver,e.seconds)>rate(data.rateSilver,data.silverSeconds) then return end
    previous=e.finished
    data.entries[#data.entries+1]=e
  end
  -- Also rejects checksum errors, noncanonical numbers and unsafe labels.
  if encode(data)==bytes then return data end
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
